extends Node
## Desert ambience (a child of the Sfx autoload; audio area). Synthesised, no audio files.
## Only natural sound: wind, sand and bugs. No animals, bells, knocks or creaks.
##
## Built like Balatro's music. Balatro plays separate stems of one piece and crossfades between
## versions of it by game state (main, shop, packs, boss). Here the "piece" is six long stems that
## always run together:
##   rumble   low wind, the bed under everything          whoosh  the wind's body, rushing in gusts
##   air      high wind over rock and brush               sand    sand and dry grass hissing, grains ticking
##   cicadas  cicadas swelling up near and far            chorus  a distant shimmer of many insects
## and each game state is a mix of them ("menu", "play", "fight", "over", "won"; "paused" muffles the
## current one), crossfaded over a few seconds when the state changes. In a fight the bugs fall silent
## and the wind picks up; dead, it is just the low wind through a muffling filter.
##
## Procedural, so never the same: the stems are rendered fresh at every launch from random seeds, each
## is a different prime number of seconds long (73-101 s), so together they never line up the same
## way twice, and on top of them gusts and bug swells are live random walks that drive the levels and a
## filter on the wind. Every start - a new game or a retry from a checkpoint after dying - rolls a new
## "day" (wind strength, heat), starts every stem from a new random point and fades it all back in.

const RATE := 22050
const BUS := "Ambience"         # everything ambient; its low-pass muffles it when dead or paused
const WIND_BUS := "AmbWind"     # the wind stems; its low-pass opens up in a gust
## Stems: length (s, all different primes), sample rate, bus, base gain, wind or bugs.
const STEMS := {
	"rumble": {"secs": 97, "rate": 11025, "bus": WIND_BUS, "gain": 0.5, "kind": "wind"},
	"whoosh": {"secs": 89, "rate": 22050, "bus": WIND_BUS, "gain": 0.4, "kind": "wind"},
	"air": {"secs": 83, "rate": 22050, "bus": WIND_BUS, "gain": 0.16, "kind": "wind"},
	"sand": {"secs": 79, "rate": 22050, "bus": BUS, "gain": 0.12, "kind": "sand"},
	"cicadas": {"secs": 101, "rate": 22050, "bus": BUS, "gain": 0.2, "kind": "bugs"},
	"chorus": {"secs": 73, "rate": 22050, "bus": BUS, "gain": 0.09, "kind": "bugs"},
}
## The versions: how loud each stem is, the muffling filter (Hz) and how windy, per game state.
const MIXES := {
	"menu": {"rumble": 0.8, "whoosh": 0.5, "air": 0.3, "sand": 0.5, "cicadas": 0.9, "chorus": 1.0, "lp": 9000.0, "wind": 0.6},
	"play": {"rumble": 1.0, "whoosh": 0.8, "air": 0.6, "sand": 0.8, "cicadas": 1.0, "chorus": 0.9, "lp": 20000.0, "wind": 1.0},
	"fight": {"rumble": 1.0, "whoosh": 1.0, "air": 0.9, "sand": 1.0, "cicadas": 0.2, "chorus": 0.3, "lp": 20000.0, "wind": 1.25},
	"over": {"rumble": 0.9, "whoosh": 0.35, "air": 0.1, "sand": 0.2, "cicadas": 0.0, "chorus": 0.1, "lp": 700.0, "wind": 0.6},
	"won": {"rumble": 0.6, "whoosh": 0.5, "air": 0.4, "sand": 0.5, "cicadas": 1.0, "chorus": 1.0, "lp": 20000.0, "wind": 0.7},
}
const XFADE := 2.5      # seconds for a crossfade between versions (time constant)
const VOLUME := 0.5     # overall level (-6 dB; the user found 1.0, then 0.8, too loud)

static var stop := false   # quitting: the render threads give up

var stems := {}         # name -> AudioStreamWAV (looping), filled in as each render finishes
var tasks := []
var players := {}
var wind_lpf: AudioEffectLowPassFilter
var bus_lpf: AudioEffectLowPassFilter

var rng := RandomNumberGenerator.new()
var seed_used := 0
var restarts := 0
var mood := {}          # wind, heat: 0..1, rolled per start
var starts := {}        # stem -> where it started (s), for the tests
var cur := {}           # stem -> current mix level (crossfading toward the version's)
var cur_lp := 20000.0
var cur_wind := 1.0
var ctx := "menu"
var force_ctx := ""     # for the preview

var gust := 0.3
var gust_target := 0.3
var gust_tau := 2.0
var gust_timer := 0.0
var bugs := 0.8
var bugs_target := 0.8
var bugs_timer := 0.0
var flutter := 0.0
var fade := 0.0         # 0..1 after each start
var main_id := 0
var last_state := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	stop = false
	_buses()
	for n: String in STEMS:
		var p := AudioStreamPlayer.new()
		p.bus = STEMS[n].bus
		p.volume_db = -80.0
		add_child(p)
		players[n] = p
		cur[n] = 0.0
	rng.randomize()
	_roll(rng.randi())
	Gfx.start()
	if Gfx.mode == Gfx.HIGH:
		for n: String in STEMS:   # one render per stem, in parallel
			var s := rng.randi()
			tasks.append(WorkerThreadPool.add_task(func() -> void: _render(n, s)))
	else:   # slow computers: one after another, or they take every core for the first minute of play
		var s := rng.randi()
		tasks.append(WorkerThreadPool.add_task(func() -> void:
			for n: String in STEMS:
				_render(n, s + hash(n))))

func _buses() -> void:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var b := AudioServer.bus_count - 1
		AudioServer.set_bus_name(b, BUS)
		AudioServer.set_bus_send(b, "Master")
		AudioServer.add_bus_effect(b, AudioEffectLowPassFilter.new())
		AudioServer.add_bus_effect(b, _ducker())
	if AudioServer.get_bus_index(WIND_BUS) < 0:
		AudioServer.add_bus()
		var w := AudioServer.bus_count - 1
		AudioServer.set_bus_name(w, WIND_BUS)
		AudioServer.set_bus_send(w, BUS)
		AudioServer.add_bus_effect(w, AudioEffectLowPassFilter.new())
	bus_lpf = AudioServer.get_bus_effect(AudioServer.get_bus_index(BUS), 0)
	wind_lpf = AudioServer.get_bus_effect(AudioServer.get_bus_index(WIND_BUS), 0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS), -60.0)


## Dips the ambience a few dB while an enemy voice sounds (keyed by the "Voice" bus, which Sfx makes).
## The gentle ratio keeps it subtle: a scream takes about 3-4 dB off, a far grunt next to nothing.
static func _ducker() -> AudioEffectCompressor:
	var c := AudioEffectCompressor.new()
	c.sidechain = "Voice"
	c.threshold = -30.0
	c.ratio = 1.2
	c.attack_us = 30000.0
	c.release_ms = 400.0
	return c


func _exit_tree() -> void:
	stop = true
	for n: String in players:   # quitting: or the audio thread still holds the stems (see Sfx._notification)
		(players[n] as AudioStreamPlayer).stop()
	for t: int in tasks:
		WorkerThreadPool.wait_for_task_completion(t)


func _render(n: String, s: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = s
	var w := _stem(n, r)
	if w:
		call_deferred("_stem_ready", n, w)


func _stem_ready(n: String, w: AudioStreamWAV) -> void:
	stems[n] = w
	cur[n] = 0.0   # fades in through the mix
	_start(n)


func ready_all() -> bool:
	return stems.size() == STEMS.size()


# ---------------------------------------------------------------- live

## A new "day": new seed and mood, every stem from a new random point, fade in.
func restart(s := -1) -> void:
	_roll(rng.randi() if s < 0 else s)
	restarts += 1
	fade = 0.0
	for n: String in stems:
		_start(n)


func _start(n: String) -> void:
	var w: AudioStreamWAV = stems[n]
	var p: AudioStreamPlayer = players[n]
	p.stream = w
	starts[n] = rng.randf() * w.get_length()
	p.play(starts[n])


func _roll(s: int) -> void:
	seed_used = s
	rng.seed = s
	mood = {"wind": rng.randf_range(0.4, 1.0), "heat": rng.randf_range(0.35, 1.0)}
	gust = rng.randf_range(0.1, 0.6) * float(mood.wind)
	gust_target = gust
	gust_timer = 0.0
	bugs = rng.randf_range(0.4, 1.0)
	bugs_target = bugs
	bugs_timer = 0.0
	flutter = rng.randf() * 100.0


func _process(delta: float) -> void:
	var dt := minf(delta / maxf(Engine.time_scale, 0.01), 0.1)   # real time: slow motion keeps the wind going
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
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS), -60.0)
		return
	ctx = force_ctx if force_ctx != "" else _context()
	step(dt, G.state == "paused")


## Which version the game is in.
func _context() -> String:
	match G.state:
		"menu", "over", "won":
			return G.state
		"paused":
			return ctx if ctx in ["play", "fight"] else "play"
	var pending: Array = G.main.get("pending") if G.main.get("pending") != null else []
	return "fight" if G.cowboys().size() > 0 or not pending.is_empty() else "play"


## Moves the gusts, the bugs and the crossfade on by dt and sets the levels and filters.
func step(dt: float, paused := false) -> void:
	var mx: Dictionary = MIXES[ctx]
	var k := 1.0 - exp(-dt / XFADE)
	for n: String in STEMS:
		cur[n] = lerpf(float(cur[n]), float(mx[n]), k)
	cur_lp = exp(lerpf(log(cur_lp), log(float(mx.lp) if not paused else 2500.0), k))
	cur_wind = lerpf(cur_wind, float(mx.wind), k)
	fade = minf(fade + dt / 3.0, 1.0)
	# gusts: a smoothed random walk, now and then a big one rushing in
	var w := clampf(float(mood.wind) * cur_wind, 0.0, 1.0)
	gust_timer -= dt
	if gust_timer <= 0.0:
		if rng.randf() < 0.18 * w:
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
	# bugs: slow swells in how many are singing; they hush in strong wind
	bugs_timer -= dt
	if bugs_timer <= 0.0:
		bugs_target = rng.randf_range(0.3, 1.0)
		bugs_timer = rng.randf_range(6.0, 18.0)
	bugs += (bugs_target - bugs) * (1.0 - exp(-dt / 6.0))
	var b := float(mood.heat) * bugs * (1.0 - 0.5 * g * g)
	var lv := {"rumble": w * (0.55 + 0.45 * g), "whoosh": w * (0.15 + 0.85 * g), "air": w * pow(g, 1.8),
		"sand": (0.25 + 0.75 * g) * (0.4 + 0.6 * w), "cicadas": b, "chorus": 0.5 + 0.5 * b}
	for n: String in STEMS:
		var v := float(STEMS[n].gain) * float(cur[n]) * float(lv[n])
		(players[n] as AudioStreamPlayer).volume_db = linear_to_db(maxf(v, 0.0001))
	wind_lpf.cutoff_hz = 380.0 + 3200.0 * pow(g, 1.5)
	bus_lpf.cutoff_hz = minf(cur_lp, 20000.0)
	var duck := 0.6 if paused else 1.0
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS), linear_to_db(maxf(fade * fade * duck * VOLUME, 0.0001)) - 4.0)


## For listening outside the game: mixes a walk through the versions (menu, play, a fight, play, dead)
## to a mono WAV, plus every stem on its own.
## Run: tests/run.ps1 -GodotArgs '--headless','--path','.','--','--autotest','--area=audio','--amb-preview=C:/dir'
func preview(dir: String, s := -1) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for n: String in STEMS:
		(stems[n] as AudioStreamWAV).save_to_wav(dir + "/stem_%s.wav" % n)
	var plan := [["menu", 25.0], ["play", 55.0], ["fight", 45.0], ["play", 40.0], ["over", 15.0]]
	var secs := 0.0
	for pl: Array in plan:
		secs += float(pl[1])
	_roll(rng.randi() if s < 0 else s)
	fade = 0.0
	var n := int(secs * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var pcm := {}
	var pos := {}
	for l: String in STEMS:
		pcm[l] = _pcm(stems[l])
		pos[l] = rng.randf() * float(STEMS[l].secs)
		cur[l] = 0.0
	var vols := {}
	var wl := 0.0
	var bl := 0.0
	var block := 256
	var t_end := 0.0
	var pi := 0
	for b0 in range(0, n, block):
		var t := float(b0) / RATE
		if t >= t_end + float(plan[pi][1]) and pi < plan.size() - 1:
			t_end += float(plan[pi][1])
			pi += 1
		ctx = plan[pi][0]
		step(float(block) / RATE)
		for l: String in STEMS:
			vols[l] = db_to_linear((players[l] as AudioStreamPlayer).volume_db)
		var kw := 1.0 - exp(-TAU * wind_lpf.cutoff_hz / RATE)
		var kb := 1.0 - exp(-TAU * minf(bus_lpf.cutoff_hz, 9000.0) / RATE)
		var fd := fade * fade
		var e := mini(b0 + block, n)
		var wind := PackedFloat32Array()
		wind.resize(block)
		var rest := PackedFloat32Array()
		rest.resize(block)
		for l: String in STEMS:   # one stem at a time over the block
			var a: PackedFloat32Array = pcm[l]
			var sr := float(STEMS[l].rate) / RATE
			var p0 := float(pos[l]) * float(STEMS[l].rate)
			var vl := float(vols[l])
			var to_wind: bool = STEMS[l].bus == WIND_BUS
			var sz := a.size()
			for i in range(b0, e):
				var v: float = a[int(p0 + i * sr) % sz] * vl
				if to_wind:
					wind[i - b0] += v
				else:
					rest[i - b0] += v
		var muffle := bus_lpf.cutoff_hz < 9000.0
		for i in range(b0, e):
			wl += (wind[i - b0] - wl) * kw
			var x := wl + rest[i - b0]
			bl += (x - bl) * kb
			out[i] = (bl if muffle else x) * fd
	for i in n:
		out[i] = tanh(out[i] * 1.2)
	_wav(out, 0.7, RATE).save_to_wav(dir + "/ambience_mix.wav")
	ctx = "menu"


static func _pcm(w: AudioStreamWAV) -> PackedFloat32Array:
	var d := w.data   # (read once: each read of .data is a copy)
	var a := PackedFloat32Array()
	a.resize(d.size() / 2)
	for i in a.size():
		a[i] = d.decode_s16(i * 2) / 32000.0
	return a


# ---------------------------------------------------------------- rendering (worker threads)

## One stem: a seamless loop. Its slow swells are periodic over the loop and the end is cross-faded
## into the start (noise stems), or its cicadas wrap around the end (so the loop point can't be heard).
static func _stem(n: String, r: RandomNumberGenerator) -> AudioStreamWAV:
	var rate: int = STEMS[n].rate
	var secs := float(STEMS[n].secs)
	if Gfx.mode == Gfx.ULTRA:   # shorter loops: a third of the work and the memory
		secs = float({"rumble": 31, "whoosh": 29, "air": 27, "sand": 25, "cicadas": 37, "chorus": 23}[n])
	var len := int(secs * rate)
	var buf := _cicadas(r, len, rate) if n == "cicadas" else _noise_stem(n, r, len, rate)
	if buf.is_empty():
		return null
	var w := _wav(buf, 0.9, rate)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = len
	return w


static func _noise_stem(n: String, r: RandomNumberGenerator, len: int, rate: int) -> PackedFloat32Array:
	var secs := float(len) / rate
	var xf := rate
	var total := len + xf
	var buf := PackedFloat32Array()
	buf.resize(total)
	var swell := _smooth(r, secs, {"rumble": 1.8, "whoosh": 1.6, "air": 1.4, "sand": 0.35, "chorus": 3.0}[n])
	var band := _smooth(r, secs, 2.5)
	# the chorus: three far-off groups of insects, each a narrow band trilling at its own rate
	var cf := [r.randf_range(3600.0, 4400.0), r.randf_range(4800.0, 5600.0), r.randf_range(6000.0, 7200.0)]
	var tr := [r.randf_range(25.0, 40.0), r.randf_range(40.0, 60.0), r.randf_range(18.0, 30.0)]
	var cs := [_smooth(r, secs, 4.0), _smooth(r, secs, 5.0), _smooth(r, secs, 3.5)]
	var cc := []
	for f in cf:
		cc.append(_bq("bp", f, 9.0, rate))
	var z := PackedFloat32Array()
	z.resize(12)
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var c := []
	var brown := 0.0
	for i in total:
		if (i & 8191) == 0 and stop:
			return PackedFloat32Array()
		var t := float(i % len) / rate
		var x := r.randf() * 2.0 - 1.0
		var s := _sm(swell, t, secs)
		if n == "chorus":
			var v := 0.0
			for k in 3:
				var q: Array = cc[k]
				var y: float = q[0] * x + q[1] * z[k * 4] + q[2] * z[k * 4 + 1] - q[3] * z[k * 4 + 2] - q[4] * z[k * 4 + 3]
				z[k * 4 + 1] = z[k * 4]
				z[k * 4] = x
				z[k * 4 + 3] = z[k * 4 + 2]
				z[k * 4 + 2] = y
				var trill := 0.5 + 0.5 * sin(TAU * float(tr[k]) * t)
				v += y * trill * trill * _sm(cs[k], t, secs)
			buf[i] = v * (0.5 + 0.5 * s)
			continue
		if i % 32 == 0:
			var b := _sm(band, t, secs)
			match n:
				"rumble": c = _bq("lp", 150.0 + 150.0 * b, 0.7, rate)
				"whoosh": c = _bq("bp", 320.0 + 650.0 * b, 0.6, rate)
				"air": c = _bq("bp", 1300.0 + 1500.0 * b, 2.0, rate)
				_: c = _bq("hp", 3200.0 + 1500.0 * b, 0.7, rate)
		if n == "rumble":
			brown = brown * 0.985 + x * 0.12
			x = brown
		elif n == "sand" and r.randf() < 0.0015 * s:   # single grains ticking against rock
			x += r.randf_range(-6.0, 6.0)
		var v: float = c[0] * x + c[1] * x1 + c[2] * x2 - c[3] * y1 - c[4] * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = v
		match n:
			"air": v *= s * s
			"sand": v *= 0.25 + 0.75 * s * s
			_: v *= 0.35 + 0.65 * s
		buf[i] = v
	for i in xf:   # cross-fade the tail into the head (equal power: the noise is uncorrelated)
		var k := float(i) / xf
		buf[i] = buf[i] * sin(k * PI * 0.5) + buf[len + i] * cos(k * PI * 0.5)
	buf.resize(len)
	return buf


## Cicadas near and far, each swelling up, holding and winding down, scattered over the loop and
## wrapping around its end.
static func _cicadas(r: RandomNumberGenerator, len: int, rate: int) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(len)
	var count := int(float(len) / rate / 8.0)
	for j in count:
		if stop:
			return PackedFloat32Array()
		var one := _cicada(r, r.randf_range(6.0, 14.0), rate)
		var far := r.randf() < 0.5
		if far:
			one = _lp(one, r.randf_range(2500.0, 4000.0), rate)
		var g := r.randf_range(0.25, 0.5) if far else r.randf_range(0.6, 1.0)
		var at := r.randi() % len
		for i in one.size():
			buf[(at + i) % len] += one[i] * g
	return buf


## One cicada: a high pulsing buzz (two tymbals, slightly apart) that swells up, holds and winds down.
static func _cicada(r: RandomNumberGenerator, d: float, rate: int) -> PackedFloat32Array:
	var n := int(d * rate)
	var b := PackedFloat32Array()
	b.resize(n)
	var buzz := r.randf() < 0.5
	var pr := r.randf_range(320.0, 420.0) if buzz else r.randf_range(130.0, 230.0)
	var c := _bq("bp", r.randf_range(4200.0, 6000.0), 4.0, rate)
	var c2 := _bq("bp", r.randf_range(4200.0, 6000.0), 5.0, rate)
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
		ph += pr * slow / rate
		ph2 += pr * 1.013 * slow / rate
		var p1 := pow(maxf(sin(TAU * ph), 0.0), 4.0)
		var p2 := pow(maxf(sin(TAU * ph2), 0.0), 4.0)
		var env := smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.75, 1.0, t))
		b[i] = (y * p1 + y2 * p2 * 0.7) * env * (0.75 + 0.25 * sin(TAU * trem * i / rate))
	return b


# ---------------------------------------------------------------- buffer helpers

## Random points spread over a loop of `secs`, about one per `step` seconds.
static func _smooth(r: RandomNumberGenerator, secs: float, step: float) -> PackedFloat32Array:
	var pts := PackedFloat32Array()
	pts.resize(maxi(2, int(ceil(secs / step))))
	for i in pts.size():
		pts[i] = r.randf()
	return pts


## Reads the points back smoothly at time t, wrapping at the loop's end.
static func _sm(pts: PackedFloat32Array, t: float, secs: float) -> float:
	var m := pts.size()
	var u := t / secs * m
	var k := int(u) % m
	var f := u - floorf(u)
	return lerpf(pts[k], pts[(k + 1) % m], 0.5 - 0.5 * cos(f * PI))


static func _lp(b: PackedFloat32Array, f: float, rate: int) -> PackedFloat32Array:   # distance: highs fade first
	var k := 1.0 - exp(-TAU * f / rate)
	var y := 0.0
	var y2 := 0.0
	for i in b.size():
		y += (b[i] - y) * k
		y2 += (y - y2) * k
		b[i] = y2
	return b


static func _bq(type: String, f0: float, q: float, rate: int) -> Array:
	var w0 := TAU * minf(f0, rate * 0.45) / rate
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
static func _wav(b: PackedFloat32Array, peak: float, rate: int) -> AudioStreamWAV:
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
	w.mix_rate = rate
	w.data = bytes
	return w
