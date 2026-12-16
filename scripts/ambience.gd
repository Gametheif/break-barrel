extends Node
## Desert ambience (a child of the Sfx autoload; audio area). Synthesised, no audio files.
##
## What a western desert sounds like (field recordings, western sound design): a constant wind bed that
## gusts and dies down, whistling through boards and canyon gaps, dry sand/grass hissing in the gusts;
## midday cicadas swelling and fading; sparse distant birds (a red-tailed hawk's screech echoing off the
## canyon, a cactus wren's harsh chug, a mourning dove's soft "hoo-OO-hoo hoo hoo"); and the town: a sign
## or shutter creaking and banging in a strong gust, a windmill, a horse snorting or whinnying far off, a
## distant church bell. Rarely a coyote far away or a rattlesnake close by. Mostly it is the "sound of
## silence": wind, with things happening far apart.
##
## Never the same twice: the wind loops start at random points, gusts are a live random walk that drives
## the loops' volume and a low-pass filter on their bus, every event sound has several random takes, and
## events come at random times from random directions. Each start - a new game, a reload of the scene,
## or a retry from a checkpoint after dying - rolls a new "day" (wind strength, heat, bird and town
## activity) and a new random seed, and fades the ambience back in.

const RATE := 22050
const BUS := "Ambience"         # everything ambient; its volume fades in, and ducks on death / pause
const WIND_BUS := "AmbWind"     # the wind loops; its low-pass opens up in a gust
## Events: takes rendered, mean seconds between them (at activity 1), volume, which activity drives it,
## how far away it sounds (m).
const EVENTS := {
	"hawk": {"takes": 4, "every": 45.0, "vol": 0.45, "mood": "birds", "dist": 30.0},
	"wren": {"takes": 3, "every": 38.0, "vol": 0.3, "mood": "birds", "dist": 18.0},
	"dove": {"takes": 3, "every": 42.0, "vol": 0.35, "mood": "birds", "dist": 20.0},
	"cicada": {"takes": 3, "every": 26.0, "vol": 0.22, "mood": "heat", "dist": 12.0},
	"creak": {"takes": 5, "every": 22.0, "vol": 0.3, "mood": "town", "dist": 12.0},
	"shutter": {"takes": 3, "every": 55.0, "vol": 0.35, "mood": "town", "dist": 16.0},
	"windmill": {"takes": 2, "every": 80.0, "vol": 0.22, "mood": "town", "dist": 30.0},
	"snort": {"takes": 3, "every": 70.0, "vol": 0.3, "mood": "town", "dist": 18.0},
	"whinny": {"takes": 2, "every": 130.0, "vol": 0.25, "mood": "town", "dist": 35.0},
	"bell": {"takes": 2, "every": 170.0, "vol": 0.25, "mood": "town", "dist": 60.0},
	"coyote": {"takes": 2, "every": 160.0, "vol": 0.28, "mood": "wild", "dist": 60.0},
	"rattle": {"takes": 2, "every": 210.0, "vol": 0.16, "mood": "wild", "dist": 5.0},
}
const LOOPS := ["rumble", "whoosh", "whistle", "hiss"]

var loops := {}        # name -> AudioStreamWAV (looping)
var takes := {}        # event kind -> Array of AudioStreamWAV
var ready_loops := false
var ready_events := false
var task := -1
var stop := false

var rng := RandomNumberGenerator.new()
var seed_used := 0
var restarts := 0
var mood := {}         # wind, heat, birds, town, wild: 0..1, rolled per start
var nexts := {}        # kind -> seconds until it next sounds
var last_take := {}
var starts := {}       # loop name -> where its player started (s), for the tests
var loop_players := {}
var ev_players: Array[AudioStreamPlayer3D] = []
var ev_next := 0
var lpf: AudioEffectLowPassFilter

var gust := 0.3
var gust_target := 0.3
var gust_tau := 2.0
var gust_timer := 0.0
var gust_was_high := false
var flutter := 0.0
var fade := 0.0        # 0..1 after each start
var duck := 1.0
var main_id := 0
var last_state := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_buses()
	for n: String in LOOPS:
		var p := AudioStreamPlayer.new()
		p.bus = WIND_BUS if n != "hiss" else BUS
		p.volume_db = -80.0
		add_child(p)
		loop_players[n] = p
	for i in 8:
		var p := AudioStreamPlayer3D.new()
		p.bus = BUS
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED   # far things: direction only
		p.attenuation_filter_db = 0.0
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		p.top_level = true
		add_child(p)
		ev_players.append(p)
	rng.randomize()
	_roll(rng.randi())
	task = WorkerThreadPool.add_task(_render_all)


func _buses() -> void:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var b := AudioServer.bus_count - 1
		AudioServer.set_bus_name(b, BUS)
		AudioServer.set_bus_send(b, "Master")
	if AudioServer.get_bus_index(WIND_BUS) < 0:
		AudioServer.add_bus()
		var w := AudioServer.bus_count - 1
		AudioServer.set_bus_name(w, WIND_BUS)
		AudioServer.set_bus_send(w, BUS)
		lpf = AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = 900.0
		AudioServer.add_bus_effect(w, lpf)
	else:
		lpf = AudioServer.get_bus_effect(AudioServer.get_bus_index(WIND_BUS), 0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS), -60.0)


func _exit_tree() -> void:
	stop = true
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)


# ---------------------------------------------------------------- live

## A new "day": new seed, new mood, loops from new random points, new event timing, fade in.
func restart(s := -1) -> void:
	_roll(rng.randi() if s < 0 else s)
	restarts += 1
	fade = 0.0
	for p in ev_players:
		p.stop()
	if not ready_loops:
		return
	for n: String in LOOPS:
		var w: AudioStreamWAV = loops[n]
		var p: AudioStreamPlayer = loop_players[n]
		p.stream = w
		starts[n] = rng.randf() * w.get_length()
		p.pitch_scale = rng.randf_range(0.94, 1.06)
		p.play(starts[n])


func _roll(s: int) -> void:
	seed_used = s
	rng.seed = s
	# some days are windy and empty, some hot and buzzing, some full of town noise
	mood = {"wind": rng.randf_range(0.35, 1.0), "heat": rng.randf() ** 0.7, "birds": rng.randf_range(0.25, 1.0),
		"town": rng.randf_range(0.2, 1.0), "wild": rng.randf_range(0.3, 1.0)}
	for k: String in EVENTS:
		nexts[k] = _wait(k) * rng.randf_range(0.15, 1.0)   # the first one comes sooner
	gust = rng.randf_range(0.1, 0.6) * float(mood.wind)
	gust_target = gust
	gust_timer = 0.0
	flutter = rng.randf() * 100.0


func _wait(kind: String) -> float:
	var e: Dictionary = EVENTS[kind]
	var act := maxf(float(mood[e.mood]), 0.05)
	return maxf(4.0, -float(e.every) / act * log(1.0 - rng.randf() * 0.999))


func _process(delta: float) -> void:
	var dt := minf(delta / maxf(Engine.time_scale, 0.01), 0.1)   # real time: slow motion keeps the wind going
	if not ready_loops:
		return
	# a new game (scene loaded or reloaded) or a retry from a checkpoint: start a new day
	var mid := G.main.get_instance_id() if is_instance_valid(G.main) else 0
	if mid != main_id:
		main_id = mid
		if mid != 0:
			restart()
	if G.state == "play" and last_state == "over":
		restart()
	last_state = G.state
	if main_id == 0:
		return
	fade = minf(fade + dt / 3.0, 1.0)
	var want := 0.45 if G.state == "over" else (0.6 if G.state == "paused" else 1.0)
	duck = move_toward(duck, want, dt * 0.6)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS), linear_to_db(maxf(fade * fade * duck, 0.0001)) - 4.0)
	_wind(dt)
	for k in tick(dt):
		fire(k)


## Gusts: a smoothed random walk (plus a little flutter) drives the wind loops and their filter.
func _wind(dt: float) -> void:
	var w: float = mood.wind
	gust_timer -= dt
	if gust_timer <= 0.0:
		if rng.randf() < 0.18 * w:   # a big gust that rushes in
			gust_target = rng.randf_range(0.8, 1.0)
			gust_tau = rng.randf_range(0.6, 1.2)
			gust_timer = rng.randf_range(1.5, 3.5)
		else:
			gust_target = w * rng.randf() ** 1.4
			gust_tau = rng.randf_range(1.5, 4.0)
			gust_timer = rng.randf_range(2.5, 8.0)
	gust += (gust_target - gust) * (1.0 - exp(-dt / gust_tau))
	flutter += dt
	var g := clampf(gust + 0.06 * sin(flutter * 2.3) * sin(flutter * 0.71), 0.0, 1.0)
	_set_loop("rumble", w * (0.55 + 0.45 * g) * 0.5)
	_set_loop("whoosh", w * (0.15 + 0.85 * g) * 0.42)
	_set_loop("whistle", w * pow(g, 2.2) * 0.16)
	_set_loop("hiss", (0.25 + 0.75 * g) * (0.4 + 0.6 * w) * 0.12)
	if lpf:
		lpf.cutoff_hz = 380.0 + 3200.0 * pow(g, 1.5)
	# a strong gust sets a sign creaking or a shutter banging
	if g > 0.72 and not gust_was_high and rng.randf() < float(mood.town):
		var k := "shutter" if rng.randf() < 0.3 else "creak"
		nexts[k] = minf(float(nexts[k]), rng.randf_range(0.1, 0.9))
	gust_was_high = g > 0.6 if gust_was_high else g > 0.72


func _set_loop(n: String, v: float) -> void:
	var p: AudioStreamPlayer = loop_players[n]
	p.volume_db = linear_to_db(maxf(v, 0.0001))


## Advances the event timers; returns the kinds due now. (Also used by the tests to simulate time.)
func tick(dt: float) -> Array:
	var due := []
	for k: String in EVENTS:
		nexts[k] = float(nexts[k]) - dt
		if float(nexts[k]) <= 0.0:
			nexts[k] = _wait(k)
			due.append(k)
	return due


## Plays a random take of an event kind from a random direction around the listener.
func fire(kind: String) -> void:
	var list: Array = takes.get(kind, [])
	if list.is_empty():
		return
	var e: Dictionary = EVENTS[kind]
	var i := rng.randi() % list.size()
	if list.size() > 1 and i == int(last_take.get(kind, -1)):
		i = (i + 1) % list.size()
	last_take[kind] = i
	var p := ev_players[ev_next]
	ev_next = (ev_next + 1) % ev_players.size()
	var cam := get_viewport().get_camera_3d()
	var at := cam.global_position if cam else Vector3.ZERO
	var a := rng.randf() * TAU
	p.global_position = at + Vector3(cos(a), rng.randf_range(0.0, 0.35), sin(a)).normalized() * float(e.dist)
	p.stream = list[i]
	p.volume_db = linear_to_db(float(e.vol) * rng.randf_range(0.6, 1.0))
	p.pitch_scale = rng.randf_range(0.94, 1.06)
	p.play()


## For listening outside the game: mixes `secs` of one random "day" (wind with its gusts and filter,
## and the events as the game would schedule them) to a mono WAV, plus every loop and take on its own.
## Run: tests/run.ps1 -GodotArgs '--headless','--path','.','--','--autotest','--area=audio','--amb-preview=C:/dir'
func preview(dir: String, secs := 90.0, s := -1) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for n: String in LOOPS:
		(loops[n] as AudioStreamWAV).save_to_wav(dir + "/loop_%s.wav" % n)
	for k: String in EVENTS:
		for i in (takes[k] as Array).size():
			(takes[k][i] as AudioStreamWAV).save_to_wav(dir + "/%s_%d.wav" % [k, i + 1])
	_roll(rng.randi() if s < 0 else s)
	var n := int(secs * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var pcm := {}
	var pos := {}
	for l: String in LOOPS:
		pcm[l] = _pcm(loops[l])
		pos[l] = rng.randi() % (pcm[l] as PackedFloat32Array).size()
	var lp := 0.0
	var vols := {}
	var block := 256   # update the gusts every block, like the game does every frame
	for b0 in range(0, n, block):
		_wind(float(block) / RATE)   # (sets the players' volumes and the filter; read them back)
		for l: String in LOOPS:
			vols[l] = db_to_linear((loop_players[l] as AudioStreamPlayer).volume_db)
		var k := 1.0 - exp(-TAU * (lpf.cutoff_hz if lpf else 1500.0) / RATE)
		for i in range(b0, mini(b0 + block, n)):
			var wind := 0.0
			for l: String in LOOPS:
				var a: PackedFloat32Array = pcm[l]
				var v: float = a[(int(pos[l]) + i) % a.size()] * float(vols[l])
				if l == "hiss":
					out[i] += v
				else:
					wind += v
			lp += (wind - lp) * k
			out[i] += lp
		for e: String in tick(float(block) / RATE):
			var list: Array = takes[e]
			out = _mix(out, _pcm(list[rng.randi() % list.size()]), b0, float(EVENTS[e].vol) * rng.randf_range(0.6, 1.0))
	out.resize(n)
	for i in n:
		out[i] = tanh(out[i] * 1.2)
	var w := _wav(out, 0.7)
	w.save_to_wav(dir + "/ambience_mix.wav")


static func _pcm(w: AudioStreamWAV) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(w.data.size() / 2)
	for i in a.size():
		a[i] = w.data.decode_s16(i * 2) / 32000.0
	return a


# ---------------------------------------------------------------- rendering (worker thread)

func _render_all() -> void:
	var r := RandomNumberGenerator.new()
	r.randomize()
	var out := {}
	for n: String in LOOPS:
		if stop:
			return
		out[n] = _loop(n, r)
	call_deferred("_loops_ready", out)
	var ev := {}
	for k: String in EVENTS:
		var list := []
		for i in int(EVENTS[k].takes):
			if stop:
				return
			list.append(_event(k, r))
		ev[k] = list
	call_deferred("_events_ready", ev)


func _loops_ready(out: Dictionary) -> void:
	loops = out
	ready_loops = true
	main_id = 0   # (re)start on the next frame if a game is running


func _events_ready(ev: Dictionary) -> void:
	takes = ev
	ready_events = true


## A seamless looping wind layer. Its slow swells are periodic over the loop, and the end is
## cross-faded into the start, so the loop point can't be heard.
static func _loop(n: String, r: RandomNumberGenerator) -> AudioStreamWAV:
	var secs: float = {"rumble": 23.0, "whoosh": 17.0, "whistle": 13.0, "hiss": 11.0}[n] * r.randf_range(0.9, 1.15)
	var len := int(secs * RATE)
	var xf := RATE
	var total := len + xf
	var buf := PackedFloat32Array()
	buf.resize(total)
	var swell := _smooth(r, secs, 1.6 if n != "hiss" else 0.35)
	var band := _smooth(r, secs, 2.5)
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var c := []
	var brown := 0.0
	for i in total:
		var t := float(i % len) / RATE
		var x := r.randf() * 2.0 - 1.0
		var v := 0.0
		if i % 32 == 0:
			var b := _sm(band, t, secs)
			match n:
				"rumble": c = _bq("lp", 160.0 + 140.0 * b, 0.7)
				"whoosh": c = _bq("bp", 320.0 + 650.0 * b, 0.6)
				"whistle": c = _bq("bp", 650.0 + 1100.0 * b, 14.0)
				_: c = _bq("hp", 3200.0 + 1500.0 * b, 0.7)
		if n == "rumble":
			brown = brown * 0.985 + x * 0.12
			x = brown
		v = c[0] * x + c[1] * x1 + c[2] * x2 - c[3] * y1 - c[4] * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = v
		var s := _sm(swell, t, secs)
		match n:
			"whistle": v *= pow(s, 3.0)                # comes and goes
			"hiss": v *= 0.25 + 0.75 * s * s           # grains of sand and grass rattling
			_: v *= 0.35 + 0.65 * s
		buf[i] = v
	for i in xf:   # cross-fade the tail into the head (equal power: the noise is uncorrelated)
		var k := float(i) / xf
		buf[i] = buf[i] * sin(k * PI * 0.5) + buf[len + i] * cos(k * PI * 0.5)
	buf.resize(len)
	var w := _wav(buf, 0.9)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = len
	return w


## Random points every `step` seconds over a loop of `secs`, read back smoothly (and periodically).
static func _smooth(r: RandomNumberGenerator, secs: float, step: float) -> PackedFloat32Array:
	var pts := PackedFloat32Array()
	pts.resize(maxi(2, int(ceil(secs / step))))
	for i in pts.size():
		pts[i] = r.randf()
	return pts


static func _sm(pts: PackedFloat32Array, t: float, secs: float) -> float:
	var m := pts.size()
	var u := t / secs * m   # stretch the points to fit the loop exactly
	var k := int(u) % m
	var f := u - floorf(u)
	return lerpf(pts[k], pts[(k + 1) % m], 0.5 - 0.5 * cos(f * PI))


static func _event(k: String, r: RandomNumberGenerator) -> AudioStreamWAV:
	var b := PackedFloat32Array()
	match k:
		"hawk":
			b = _hawk(r)
			if r.randf() < 0.45:   # hawks often scream twice
				b = _mix(b, _hawk(r), b.size() + int(r.randf_range(0.6, 1.6) * RATE), 1.0)
			b = _lp(b, 3800.0)
			b = _echo(b, [[0.42, 0.3], [0.95, 0.15], [1.6, 0.07]])
		"wren": b = _echo(_lp(_wren(r), 6000.0), [[0.3, 0.15]])
		"dove": b = _echo(_lp(_dove(r), 1800.0), [[0.35, 0.12]])
		"cicada": b = _cicada(r)
		"creak": b = _creak(r, r.randf_range(0.7, 1.6))
		"shutter": b = _echo(_shutter(r), [[0.28, 0.18], [0.7, 0.07]])
		"windmill": b = _echo(_lp(_windmill(r), 3000.0), [[0.5, 0.2]])
		"snort": b = _lp(_snort(r), 3500.0)
		"whinny": b = _echo(_lp(_whinny(r), 3000.0), [[0.45, 0.25], [1.0, 0.1]])
		"bell": b = _echo(_lp(_bell(r), 2600.0), [[0.6, 0.3], [1.3, 0.12]])
		"coyote": b = _echo(_lp(_coyote(r), 2200.0), [[0.5, 0.35], [1.1, 0.2], [1.9, 0.1]])
		_: b = _rattle(r)
	return _wav(b, 0.9)


# ---------------------------------------------------------------- event voices

## Red-tailed hawk: a raspy, descending "kee-eeee-arr".
static func _hawk(r: RandomNumberGenerator) -> PackedFloat32Array:
	var d := r.randf_range(1.3, 2.1)
	var n := int(d * RATE)
	var f0 := r.randf_range(2500.0, 3100.0)
	var b := PackedFloat32Array()
	b.resize(n)
	var ph := 0.0
	var rasp := r.randf_range(70.0, 110.0)
	var nl := 0.0
	for i in n:
		var t := float(i) / n
		var f := f0 * (1.0 + 0.1 * sin(minf(t / 0.15, 1.0) * PI * 0.5)) * (1.0 - 0.42 * t * t)
		ph += f / RATE
		var v := 0.0
		for h in [1, 2, 3]:
			if f * h < RATE * 0.45:
				v += sin(TAU * ph * h) / pow(h, 0.9)
		nl += (r.randf() * 2.0 - 1.0 - nl) * 0.3
		v *= 0.55 + 0.45 * sin(TAU * rasp * i / RATE) + 0.4 * nl
		var env := minf(t / 0.06, 1.0) * (1.0 if t < 0.55 else pow(1.0 - (t - 0.55) / 0.45, 1.5))
		b[i] = v * env
	return b


## Cactus wren: a run of harsh, even "cha-cha-cha" chugs.
static func _wren(r: RandomNumberGenerator) -> PackedFloat32Array:
	var notes := r.randi_range(7, 14)
	var gap := r.randf_range(0.11, 0.15)
	var fc := r.randf_range(2400.0, 3200.0)
	var b := PackedFloat32Array()
	b.resize(int((notes * gap + 0.2) * RATE))
	var c := _bq("bp", fc, 2.0)
	for k in notes:
		var s := int(k * gap * RATE)
		var len := int(r.randf_range(0.06, 0.08) * RATE)
		var x1 := 0.0
		var x2 := 0.0
		var y1 := 0.0
		var y2 := 0.0
		var fs := fc * r.randf_range(0.4, 0.5)
		var amp := (0.6 + 0.4 * sin(float(k) / notes * PI)) * r.randf_range(0.85, 1.0)
		for i in len:
			var x := r.randf() * 2.0 - 1.0
			var y: float = c[0] * x + c[1] * x1 + c[2] * x2 - c[3] * y1 - c[4] * y2
			x2 = x1
			x1 = x
			y2 = y1
			y1 = y
			var t := float(i) / RATE
			var saw := 2.0 * fmod(t * fs, 1.0) - 1.0
			var env := minf(float(i) / 60.0, 1.0) * pow(1.0 - float(i) / len, 1.2)
			b[s + i] += (y * 1.6 + saw * 0.35) * (0.6 + 0.4 * sin(TAU * 310.0 * t)) * env * amp
	return b


## Mourning dove: "hoo-OO-oo, hoo, hoo, hoo", soft and low.
static func _dove(r: RandomNumberGenerator) -> PackedFloat32Array:
	var f0 := r.randf_range(430.0, 520.0)
	var notes := [[0.0, 0.6, 0.9, 1.16, 0.85], [0.85, 0.45, 0.97, 0.95, 1.0], [1.5, 0.45, 0.97, 0.95, 0.9], [2.15, 0.45, 0.96, 0.94, 0.8]]
	var b := PackedFloat32Array()
	b.resize(int(2.8 * RATE))
	for nt: Array in notes:
		var s := int(float(nt[0]) * RATE)
		var len := int(float(nt[1]) * RATE)
		var ph := 0.0
		for i in len:
			var t := float(i) / len
			var f: float = f0 * lerpf(nt[2], nt[3], sin(t * PI * 0.5)) * (1.0 - 0.08 * maxf(t - 0.8, 0.0) * 5.0)
			ph += f / RATE
			var env := sin(PI * pow(t, 0.7))
			b[s + i] += (sin(TAU * ph) + 0.15 * sin(TAU * ph * 2.0) + 0.05 * (r.randf() - 0.5)) * env * float(nt[4])
	return b


## Cicada: a high, pulsing buzz that swells up, holds and winds down.
static func _cicada(r: RandomNumberGenerator) -> PackedFloat32Array:
	var d := r.randf_range(5.0, 10.0)
	var n := int(d * RATE)
	var b := PackedFloat32Array()
	b.resize(n)
	var buzz := r.randf() < 0.5
	var rate := r.randf_range(320.0, 420.0) if buzz else r.randf_range(130.0, 230.0)
	var c := _bq("bp", r.randf_range(4200.0, 6000.0), 4.0)
	var c2 := _bq("bp", r.randf_range(4200.0, 6000.0), 5.0)
	var z := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var ph := 0.0
	var ph2 := 0.0
	var trem := r.randf_range(3.0, 7.0)
	for i in n:
		var t := float(i) / n
		var x := r.randf() * 2.0 - 1.0
		var y: float = c[0] * x + c[1] * z[0] + c[2] * z[1] - c[3] * z[2] - c[4] * z[3]
		z[1] = z[0]
		z[0] = x
		z[3] = z[2]
		z[2] = y
		var y2: float = c2[0] * x + c2[1] * z[4] + c2[2] * z[5] - c2[3] * z[6] - c2[4] * z[7]
		z[5] = z[4]
		z[4] = x
		z[7] = z[6]
		z[6] = y2
		var slow := 1.0 - 0.4 * maxf(t - 0.75, 0.0) / 0.25   # pulses slow as it winds down
		ph += rate * slow / RATE
		ph2 += rate * 1.013 * slow / RATE
		var p1 := pow(maxf(sin(TAU * ph), 0.0), 4.0)
		var p2 := pow(maxf(sin(TAU * ph2), 0.0), 4.0)
		var env := smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.75, 1.0, t))
		b[i] = (y * p1 + y2 * p2 * 0.7) * env * (0.75 + 0.25 * sin(TAU * trem * i / RATE))
	return b


## A sign or hinge creaking: stick-slip clicks through wooden resonances.
static func _creak(r: RandomNumberGenerator, d: float) -> PackedFloat32Array:
	var n := int(d * RATE)
	var b := PackedFloat32Array()
	b.resize(n)
	var c1 := _bq("bp", r.randf_range(650.0, 1400.0), 9.0)
	var c2 := _bq("bp", r.randf_range(1500.0, 2600.0), 7.0)
	var z := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var ra := r.randf_range(35.0, 80.0)
	var rb := r.randf_range(90.0, 190.0)
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		ph += lerpf(ra, rb, sin(t * PI)) * r.randf_range(0.85, 1.15) / RATE
		var x := 0.0
		if ph >= 1.0:
			ph -= 1.0
			x = r.randf_range(0.6, 1.0) * 8.0
		x += (r.randf() - 0.5) * 0.05
		var y: float = c1[0] * x + c1[1] * z[0] + c1[2] * z[1] - c1[3] * z[2] - c1[4] * z[3]
		z[1] = z[0]
		z[0] = x
		z[3] = z[2]
		z[2] = y
		var y2: float = c2[0] * x + c2[1] * z[4] + c2[2] * z[5] - c2[3] * z[6] - c2[4] * z[7]
		z[5] = z[4]
		z[4] = x
		z[7] = z[6]
		z[6] = y2
		b[i] = (y + y2 * 0.5) * sin(PI * pow(t, 0.8))
	return b


## A loose shutter or door banging in the wind (sometimes twice).
static func _shutter(r: RandomNumberGenerator) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(0.9 * RATE))
	var hits := [[0.0, 1.0]]
	if r.randf() < 0.45:
		hits.append([r.randf_range(0.14, 0.3), r.randf_range(0.4, 0.7)])
	hits.append([hits[-1][0] + 0.06, 0.2])   # a small rattle as it settles
	for h: Array in hits:
		var s := int(float(h[0]) * RATE)
		var c := _bq("lp", r.randf_range(600.0, 1100.0), 0.9)
		var x1 := 0.0
		var x2 := 0.0
		var y1 := 0.0
		var y2 := 0.0
		var f := r.randf_range(110.0, 170.0)
		var len := int(0.22 * RATE)
		for i in len:
			var x := r.randf() * 2.0 - 1.0
			var y: float = c[0] * x + c[1] * x1 + c[2] * x2 - c[3] * y1 - c[4] * y2
			x2 = x1
			x1 = x
			y2 = y1
			y1 = y
			var t := float(i) / RATE
			var k := exp(-t * 28.0)
			b[s + i] += (y * 2.0 * exp(-t * 60.0) + sin(TAU * f * t * (1.0 - t)) * k) * float(h[1])
	return b


## A windmill turning: a slow creak each turn and the clank of the pump rod.
static func _windmill(r: RandomNumberGenerator) -> PackedFloat32Array:
	var turns := r.randi_range(4, 6)
	var per := r.randf_range(1.4, 2.0)
	var b := PackedFloat32Array()
	b.resize(int((turns * per + 1.0) * RATE))
	var ring := r.randf_range(700.0, 1000.0)
	for k in turns:
		var s := int(k * per * RATE)
		b = _mix(b, _creak(r, r.randf_range(0.5, 0.8)), s, 0.6)
		var cs := s + int(per * 0.55 * RATE)
		for i in int(0.4 * RATE):
			var t := float(i) / RATE
			if cs + i < b.size():
				b[cs + i] += (sin(TAU * ring * t) + 0.6 * sin(TAU * ring * 1.47 * t) + 0.3 * sin(TAU * ring * 2.09 * t)) * exp(-t * 12.0) * 0.5
	return b


## A horse blowing out through its lips.
static func _snort(r: RandomNumberGenerator) -> PackedFloat32Array:
	var d := r.randf_range(0.5, 0.9)
	var n := int(d * RATE)
	var b := PackedFloat32Array()
	b.resize(n)
	var c := _bq("bp", r.randf_range(500.0, 900.0), 1.0)
	var c2 := _bq("lp", 300.0, 0.7)
	var z := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var fl := r.randf_range(22.0, 34.0)
	for i in n:
		var t := float(i) / n
		var x := r.randf() * 2.0 - 1.0
		var y: float = c[0] * x + c[1] * z[0] + c[2] * z[1] - c[3] * z[2] - c[4] * z[3]
		z[1] = z[0]
		z[0] = x
		z[3] = z[2]
		z[2] = y
		var y2: float = c2[0] * x + c2[1] * z[4] + c2[2] * z[5] - c2[3] * z[6] - c2[4] * z[7]
		z[5] = z[4]
		z[4] = x
		z[7] = z[6]
		z[6] = y2
		var lips := pow(0.5 + 0.5 * sin(TAU * fl * i / RATE), 2.0)
		b[i] = (y * (0.4 + 0.6 * lips) + y2 * 0.8) * minf(t / 0.06, 1.0) * pow(1.0 - t, 1.3)
	return b


## A horse whinnying far off: a high quavering call that falls away.
static func _whinny(r: RandomNumberGenerator) -> PackedFloat32Array:
	var d := r.randf_range(1.2, 1.7)
	var n := int(d * RATE)
	var b := PackedFloat32Array()
	b.resize(n)
	var f0 := r.randf_range(800.0, 1050.0)
	var q := r.randf_range(9.0, 14.0)
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		var f := f0 * (1.0 + 0.15 * sin(minf(t / 0.12, 1.0) * PI * 0.5)) * (1.0 - 0.5 * t) * (1.0 + 0.06 * t * sin(TAU * q * i / RATE))
		ph += f / RATE
		var v := 0.0
		for h in [1, 2, 3, 4]:
			if f * h < RATE * 0.45:
				v += sin(TAU * ph * h) * [1.0, 0.6, 0.45, 0.25][h - 1]
		b[i] = v * minf(t / 0.05, 1.0) * pow(1.0 - t, 0.8)
	return _mix(b, _snort(r), n - int(0.1 * RATE), 0.5)


## A church bell tolling in the distance: inharmonic partials that ring and fade.
static func _bell(r: RandomNumberGenerator) -> PackedFloat32Array:
	var f := r.randf_range(260.0, 420.0)
	var strikes := r.randi_range(3, 5)
	var gap := r.randf_range(2.3, 3.0)
	var ratios := [0.5, 1.0, 1.19, 1.5, 2.0, 2.52, 3.0]
	var amps := [0.5, 1.0, 0.5, 0.35, 0.3, 0.18, 0.12]
	var decays := [3.5, 2.6, 2.0, 1.6, 1.2, 0.9, 0.7]
	var b := PackedFloat32Array()
	b.resize(int((strikes * gap + 3.5) * RATE))
	for k in strikes:
		var s := int(k * gap * RATE)
		var g := 1.0 - 0.1 * k
		for i in int(3.5 * RATE):
			var t := float(i) / RATE
			var v := 0.0
			for p in ratios.size():
				v += sin(TAU * f * float(ratios[p]) * t) * float(amps[p]) * exp(-t / float(decays[p]))
			b[s + i] += v * g * minf(t / 0.004, 1.0)
	return b


## Coyotes far off: a few yips, then one or two wavering howls.
static func _coyote(r: RandomNumberGenerator) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(4.5 * RATE))
	var t0 := 0.0
	for k in r.randi_range(2, 5):
		b = _mix(b, _howl(r, r.randf_range(0.08, 0.15), r.randf_range(700.0, 900.0), 1.5), int(t0 * RATE), 0.7)
		t0 += r.randf_range(0.15, 0.3)
	b = _mix(b, _howl(r, r.randf_range(1.4, 2.2), r.randf_range(430.0, 520.0), 1.8), int(t0 * RATE), 1.0)
	if r.randf() < 0.6:   # a second coyote joins in
		b = _mix(b, _howl(r, r.randf_range(1.2, 1.8), r.randf_range(480.0, 580.0), 1.7), int((t0 + r.randf_range(0.4, 0.9)) * RATE), 0.7)
	return b


static func _howl(r: RandomNumberGenerator, d: float, f0: float, rise: float) -> PackedFloat32Array:
	var n := int(d * RATE)
	var b := PackedFloat32Array()
	b.resize(n)
	var ph := 0.0
	var vib := r.randf_range(5.0, 6.5)
	for i in n:
		var t := float(i) / n
		var f := f0 * lerpf(1.0, rise, sin(minf(t / 0.35, 1.0) * PI * 0.5)) * (1.0 - 0.3 * maxf(t - 0.7, 0.0) / 0.3)
		f *= 1.0 + 0.025 * sin(TAU * vib * i / RATE) * minf(t * 3.0, 1.0)
		ph += f / RATE
		var v := sin(TAU * ph) + 0.35 * sin(TAU * ph * 2.0) + 0.15 * sin(TAU * ph * 3.0) + 0.06 * (r.randf() - 0.5)
		b[i] = v * minf(t / 0.08, 1.0) * minf((1.0 - t) / 0.25, 1.0)
	return b


## A rattlesnake close by in the brush: a dry, fast buzz of clicks.
static func _rattle(r: RandomNumberGenerator) -> PackedFloat32Array:
	var d := r.randf_range(1.2, 2.6)
	var n := int(d * RATE)
	var b := PackedFloat32Array()
	b.resize(n)
	var c := _bq("hp", r.randf_range(4500.0, 6500.0), 0.8)
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var rate := r.randf_range(42.0, 60.0)
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		ph += rate * r.randf_range(0.9, 1.1) / RATE
		ph -= floorf(ph)
		var x := r.randf() * 2.0 - 1.0
		var y: float = c[0] * x + c[1] * x1 + c[2] * x2 - c[3] * y1 - c[4] * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		b[i] = y * exp(-ph * 9.0) * minf(t / 0.08, 1.0) * minf((1.0 - t) / 0.3, 1.0)
	return b


# ---------------------------------------------------------------- buffer helpers

static func _mix(a: PackedFloat32Array, b: PackedFloat32Array, at: int, g: float) -> PackedFloat32Array:
	if a.size() < at + b.size():
		a.resize(at + b.size())
	for i in b.size():
		a[at + i] += b[i] * g
	return a


static func _lp(b: PackedFloat32Array, f: float) -> PackedFloat32Array:   # distance: highs fade first
	var k := 1.0 - exp(-TAU * f / RATE)
	var y := 0.0
	var y2 := 0.0
	for i in b.size():
		y += (b[i] - y) * k
		y2 += (y - y2) * k
		b[i] = y2
	return b


static func _echo(b: PackedFloat32Array, taps: Array) -> PackedFloat32Array:   # off the canyon walls
	var src := _lp(b.duplicate(), 2000.0)
	var out := b
	for tp: Array in taps:
		out = _mix(out, src, int(float(tp[0]) * RATE), float(tp[1]))
	return out


static func _bq(type: String, f0: float, q: float) -> Array:
	var w0 := TAU * minf(f0, RATE * 0.45) / RATE
	var a := sin(w0) / (2.0 * q)
	var c := cos(w0)
	var b := [a, 0.0, -a]
	if type == "lp":
		b = [(1.0 - c) / 2.0, 1.0 - c, (1.0 - c) / 2.0]
	elif type == "hp":
		b = [(1.0 + c) / 2.0, -(1.0 + c), (1.0 + c) / 2.0]
	var a0 := 1.0 + a
	return [b[0] / a0, b[1] / a0, b[2] / a0, -2.0 * c / a0, (1.0 - a) / a0]


## Normalises to a peak and packs as 16-bit.
static func _wav(b: PackedFloat32Array, peak: float) -> AudioStreamWAV:
	var m := 0.0001
	for v in b:
		m = maxf(m, absf(v))
	var g := peak / m
	var n := b.size()
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(b[i] * g, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	return w
