extends Node
## Sound effects (autoload "Sfx"): real CC0 recordings from sounds/ where they fit (see SAMPLED), the rest
## synthesised. A synth sound is a recipe of noise bursts and tone sweeps, rendered once at startup:
##   ["n", dur, freq, filter("lp"/"hp"/"bp"), gain, q = 0.8, delay = 0]
##   ["t", dur, f0, f1, wave("sine"/"square"/"sawtooth"/"triangle"), gain, delay = 0]
## Play with Sfx.play("name", volume, min_gap_seconds).

const RATE := 22050
const TINKLE_CHANCE := 0.8   # chance that a glass shard hitting something makes a sound
## Real recordings (CC0, in sounds/, see sounds/CREDITS.txt). A name listed here plays a random take
## from its folder instead of the synth recipe: [folder, gain, pitch, gain of the synth recipe on top].
## Everything not listed (explosions, parry, UI chimes, handling clicks, the ambience) stays synthesised.
const SAMPLED := {
	"quad": ["shotgun", 1.0, 1.04, 0.0],
	"double": ["shotgun", 1.0, 0.92, 0.25],    # the coach gun: deeper, with a little of the old boom
	"quake": ["shotgun", 0.9, 0.85, 0.8],      # special guns: a real blast under their own sound
	"fireball": ["shotgun", 0.8, 0.95, 0.6],
	"spray": ["shotgun", 0.55, 1.1, 0.8],
	"match": ["shotgun", 0.8, 1.0, 0.5],
	"eshot": ["outlaw_gun", 0.8, 1.0, 0.0],    # outlaws: lever-action rifles and revolvers, mid distance
	"glass": ["glass", 0.8, 1.0, 0.0],
	"tinkle": ["glass_shard", 0.55, 1.0, 0.0],
	"crack": ["wood_break", 0.9, 1.0, 0.0],
	"hurt": ["player_hurt", 0.7, 1.0, 0.0],    # the player is one voice the outlaws never use
}
## Outlaw voice kinds with recorded takes (the others, e.g. gasp and moan, stay synthesised).
const SAMPLED_VOICES := {"grunt": "voice_grunt", "death": "voice_death", "burn": "voice_burn"}
const RECIPES := {
	"pump": [["n", 0.35, 2600, "lp", 1.0], ["n", 0.06, 7000, "hp", 0.4], ["t", 0.2, 150, 40, "sine", 1.0],
		["n", 0.05, 3000, "bp", 0.5, 4, 0.3], ["n", 0.06, 2000, "bp", 0.5, 4, 0.44]],
	# the Quad Barrel: one barrel of four, a tighter, drier crack than the coach gun
	"quad": [["n", 0.35, 2600, "lp", 1.0], ["n", 0.06, 7000, "hp", 0.4], ["t", 0.2, 150, 40, "sine", 1.0]],
	# break-action handling: the lever's click and the barrels dropping on the hinge; fired hulls
	# tinkling out; a shell pushed into a chamber; the action snapping shut (hammers are drawn back with "cock")
	"break_open": [["n", 0.025, 3400, "bp", 0.5, 6], ["n", 0.07, 900, "bp", 0.55, 2, 0.07], ["t", 0.05, 420, 300, "triangle", 0.12, 0.07]],
	"hull": [["n", 0.02, 4200, "bp", 0.3, 6], ["t", 0.06, 2700, 2500, "sine", 0.05], ["n", 0.02, 3600, "bp", 0.25, 6, 0.08], ["t", 0.05, 2400, 2300, "sine", 0.04, 0.08]],
	"shell_in": [["n", 0.045, 1300, "bp", 0.45, 3], ["n", 0.02, 2600, "bp", 0.22, 5, 0.035]],
	"break_close": [["n", 0.05, 1100, "bp", 0.85, 2], ["n", 0.02, 3800, "bp", 0.5, 5], ["t", 0.06, 240, 170, "sine", 0.3]],
	"double": [["n", 0.55, 1900, "lp", 1.3], ["n", 0.09, 6000, "hp", 0.55], ["t", 0.3, 110, 30, "sine", 1.2]],
	"quake": [["t", 1.0, 90, 22, "sine", 1.5], ["n", 1.1, 420, "lp", 1.2], ["n", 0.18, 2600, "lp", 0.8], ["t", 0.6, 300, 60, "triangle", 0.25, 0.02]],
	"fireball": [["n", 0.6, 1400, "lp", 1.3], ["t", 0.35, 110, 35, "sine", 1.2], ["n", 0.08, 5000, "hp", 0.45], ["n", 0.9, 500, "lp", 0.5, 0.8, 0.05]],
	"burst": [["n", 0.06, 5000, "hp", 0.9], ["n", 0.5, 1200, "lp", 1.2], ["t", 0.35, 120, 35, "sine", 1.1], ["n", 0.04, 2600, "bp", 0.6, 5, 0.02]],
	"boom": [["n", 1.3, 900, "lp", 1.6], ["t", 1.0, 85, 22, "sine", 1.6], ["n", 0.2, 3000, "lp", 0.9], ["n", 0.9, 300, "lp", 0.8, 0.8, 0.1]],
	# ricochet: a sharp metal tick, then a falling whine
	"ricochet0": [["n", 0.03, 3500, "bp", 0.6, 3], ["t", 0.35, 3200, 1400, "sine", 0.12, 0.01], ["t", 0.3, 3260, 1450, "triangle", 0.05, 0.01]],
	"ricochet1": [["n", 0.03, 3000, "bp", 0.6, 3], ["t", 0.4, 2600, 1100, "sine", 0.12, 0.01], ["t", 0.35, 2650, 1150, "triangle", 0.05, 0.01]],
	"ricochet2": [["n", 0.03, 4200, "bp", 0.6, 3], ["t", 0.3, 3800, 1900, "sine", 0.1, 0.01], ["t", 0.28, 3870, 1950, "triangle", 0.05, 0.01]],
	"frag": [["n", 0.04, 1800, "bp", 0.45, 4], ["n", 0.02, 4000, "hp", 0.2]],   # fragment thudding into something
	"reload": [["n", 0.05, 2500, "bp", 0.4, 5], ["n", 0.05, 1800, "bp", 0.4, 5, 0.25]],
	"empty": [["n", 0.03, 3000, "bp", 0.35, 6]],
	"hit": [["t", 0.05, 1400, 900, "square", 0.08]],
	"kill": [["n", 0.25, 500, "lp", 0.6], ["t", 0.3, 220, 90, "sawtooth", 0.12]],
	"hurt": [["t", 0.25, 200, 80, "sawtooth", 0.3], ["n", 0.15, 500, "lp", 0.4]],
	"water": [["t", 0.12, 520, 900, "sine", 0.3], ["t", 0.16, 900, 1400, "sine", 0.25, 0.08]],
	"wave": [["t", 0.25, 392, 392, "triangle", 0.22], ["t", 0.25, 523, 523, "triangle", 0.22, 0.22], ["t", 0.6, 659, 640, "triangle", 0.25, 0.44]],
	"clear": [["t", 0.3, 523, 523, "triangle", 0.2], ["t", 0.3, 659, 659, "triangle", 0.2, 0.18], ["t", 0.7, 784, 780, "triangle", 0.22, 0.36]],
	"land": [["n", 0.12, 400, "lp", 0.4]],
	"spawn": [["n", 0.6, 300, "bp", 0.25, 2]],
	"cock": [["n", 0.03, 3200, "bp", 0.6, 5], ["n", 0.03, 2200, "bp", 0.5, 5, 0.06],
		["t", 0.4, 2700, 2650, "sine", 0.2, 0.04], ["t", 0.35, 4050, 4000, "sine", 0.07, 0.04]],
	"eshot": [["n", 0.35, 1700, "lp", 1.0], ["t", 0.2, 170, 50, "sine", 0.8], ["n", 0.05, 6000, "hp", 0.35]],
	"parry": [["t", 0.7, 1250, 1180, "triangle", 0.4], ["t", 0.6, 1875, 1800, "sine", 0.25], ["t", 0.5, 2650, 2600, "sine", 0.14],
		["n", 0.25, 4500, "hp", 0.6], ["t", 0.35, 220, 50, "sine", 1.0]],
	"gore": [["n", 0.3, 650, "lp", 1.1], ["n", 0.05, 1700, "bp", 0.7, 3], ["n", 0.06, 1100, "bp", 0.6, 3, 0.06], ["t", 0.18, 130, 45, "sine", 0.8]],
	"swing": [["n", 0.16, 1300, "bp", 0.35, 1.5]],
	"kick": [["n", 0.15, 500, "lp", 0.9], ["t", 0.15, 140, 55, "sine", 0.9]],
	"thunk": [["t", 0.12, 180, 90, "sine", 0.6], ["n", 0.08, 900, "bp", 0.4, 2]],
	# Kindling Coach and fire
	"spray": [["n", 0.4, 1500, "lp", 1.0], ["n", 0.5, 700, "bp", 0.7, 0.9, 0.04], ["t", 0.22, 120, 40, "sine", 0.8], ["n", 0.25, 3000, "bp", 0.25, 1.5, 0.1]],
	"match": [["n", 0.45, 1700, "lp", 1.0], ["t", 0.25, 130, 40, "sine", 0.9], ["n", 0.12, 5000, "hp", 0.45], ["n", 0.3, 2400, "bp", 0.3, 2, 0.06]],
	# catching fire: a soft low whoomp that swells in (staggered layers) rather than a hard hit
	"ignite": [["n", 0.9, 180, "lp", 0.35], ["n", 0.85, 260, "lp", 0.45, 0.8, 0.06], ["n", 0.75, 380, "lp", 0.4, 0.8, 0.13],
		["n", 0.6, 700, "bp", 0.12, 0.7, 0.2], ["t", 0.6, 55, 40, "sine", 0.25, 0.05]],
	"crackle": [["n", 0.04, 3200, "bp", 0.35, 4], ["n", 0.04, 2100, "bp", 0.3, 4, 0.08], ["n", 0.03, 4200, "bp", 0.25, 5, 0.15], ["n", 0.35, 500, "lp", 0.35]],
	# window glass: a bright crash with ringing pieces; tinkles are single shards landing
	"glass": [["n", 0.06, 5500, "hp", 1.0], ["n", 0.3, 3600, "bp", 0.55, 1.1], ["t", 0.2, 4200, 3950, "sine", 0.12, 0.02],
		["t", 0.25, 5600, 5300, "sine", 0.08, 0.06], ["t", 0.16, 3300, 3120, "sine", 0.1, 0.1], ["t", 0.28, 6400, 6150, "sine", 0.06, 0.15],
		["n", 0.05, 7000, "hp", 0.35, 0.8, 0.2], ["t", 0.14, 4800, 4620, "sine", 0.07, 0.26], ["t", 0.12, 5900, 5750, "sine", 0.05, 0.34]],
	"tinkle0": [["t", 0.1, 5200, 5050, "sine", 0.12], ["t", 0.07, 7300, 7150, "sine", 0.05, 0.01], ["n", 0.02, 6000, "hp", 0.12]],
	"tinkle1": [["t", 0.12, 4300, 4180, "sine", 0.12], ["t", 0.08, 6100, 5990, "sine", 0.05, 0.01], ["n", 0.02, 5000, "hp", 0.12]],
	"tinkle2": [["t", 0.08, 6200, 6050, "sine", 0.1], ["t", 0.06, 8100, 7950, "sine", 0.04, 0.008], ["n", 0.02, 7000, "hp", 0.12]],
	"crack": [["n", 0.35, 1400, "bp", 0.9, 1.2], ["n", 0.04, 1600, "bp", 0.5, 6, 0.0], ["n", 0.04, 2800, "bp", 0.5, 6, 0.04],
		["n", 0.04, 2100, "bp", 0.5, 6, 0.08], ["n", 0.04, 3400, "bp", 0.5, 6, 0.12], ["t", 0.2, 160, 70, "sine", 0.5]],
}

## Outlaw voices, made by a small voice synth (see _voice). Built on what makes real pain sounds
## sound real: a breathy, soft-edged throat pulse (not a buzz), "roughness" (a fast 30-150 Hz flutter
## in loudness, which is what makes a scream a scream), cracks, subharmonics and creaky vocal fry, and
## mouth resonances (vowels) that move. Every kind is generated as many random takes at startup,
## so no two sound alike. Kinds: grunt (shot), death (a short groan that deflates, Souls-style),
## burn (agonised scream), moan (sobbing groan), gasp (ragged breath in).
const VOWELS := {   # formant frequencies and bandwidths, adult male
	"a": [[730, 1090, 2440, 3400], [90, 110, 170, 250]],
	"aa": [[850, 1350, 2600, 3600], [120, 140, 200, 280]],
	"ae": [[680, 1700, 2450, 3500], [100, 120, 180, 250]],
	"uh": [[620, 1180, 2390, 3400], [90, 110, 170, 250]],
	"o": [[540, 850, 2400, 3400], [90, 100, 170, 250]],
	"hm": [[280, 1100, 2300, 3400], [70, 200, 300, 400]],   # mouth nearly shut: "hnn", "mmh"
}
const VRATE := 22050
const VOICE_TAKES := {"grunt": 14, "death": 9, "burn": 7, "moan": 6, "gasp": 6}
const VOICE_GAIN := {"grunt": 0.55, "death": 0.8, "burn": 0.85, "moan": 0.7, "gasp": 0.45}

var voices := {}   # kind -> Array of AudioStreamWAV, filled in by a background thread
var last_voice := {}
var voice_gap := {}
var voice_task := -1
var stop_voices := false

var streams := {}
var players: Array[AudioStreamPlayer] = []
var next := 0
var last := {}
var takes := {}      # sounds/ folder -> Array of recorded AudioStreams
var last_take := {}
var tinkles := 0     # shard sounds that got through TINKLE_CHANCE (for the tests)
var ambience: Node   # ambience.gd; restarts by itself on a new game and on a checkpoint retry


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for name in RECIPES:
		streams[name] = _render(RECIPES[name])
	streams["waterfall"] = waterfall()   # (~0.2 s; ready before the level is built)
	_load_takes()
	voice_task = WorkerThreadPool.add_task(_render_voices)
	for i in 24:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	if not "--gentest" in OS.get_cmdline_user_args():   # desert wind, birds, town: see ambience.gd
		ambience = preload("res://scripts/ambience.gd").new()
		add_child(ambience)


func play(name: String, vol := 1.0, gap := 0.0, pitch := 1.0) -> void:
	if name == "tinkle":
		if randf() >= TINKLE_CHANCE:   # many shards landing at once got jarring
			return
		tinkles += 1
	var now := Time.get_ticks_msec()
	if gap > 0.0 and now - int(last.get(name, -100000)) < gap * 1000.0:
		return
	last[name] = now
	var s: Array = SAMPLED.get(name, [])
	if not s.is_empty() and not (takes.get(s[0], []) as Array).is_empty():   # a real recording
		_start(_take(s[0]), vol * float(s[1]), pitch * float(s[2]), 0.04)
		if float(s[3]) > 0.0:   # with a little of the synth on top (the special guns keep their character)
			_start(streams[name], vol * float(s[3]), pitch, 0.05)
		return
	if name == "ricochet" or name == "tinkle":
		name = "%s%d" % [name, randi() % 3]
	_start(streams[name], vol, pitch, 0.05)


func _start(stream: AudioStream, vol: float, pitch: float, jitter: float) -> AudioStreamPlayer:
	var p := players[next]
	next = (next + 1) % players.size()
	p.stream = stream
	p.volume_db = linear_to_db(maxf(vol, 0.001)) - 4.0
	p.pitch_scale = pitch * randf_range(1.0 - jitter, 1.0 + jitter)
	p.play()
	return p


## A random recorded take from a folder of sounds/, never the same one twice in a row.
func _take(folder: String) -> AudioStream:
	var list: Array = takes[folder]
	var i := randi() % list.size()
	if list.size() > 1 and i == int(last_take.get(folder, -1)):
		i = (i + 1) % list.size()
	last_take[folder] = i
	return list[i]


func _load_takes() -> void:
	var folders := {}
	for k: String in SAMPLED:
		folders[SAMPLED[k][0]] = true
	for k: String in SAMPLED_VOICES:
		folders[SAMPLED_VOICES[k]] = true
	for f: String in folders:
		var dir := "res://sounds/" + f
		var names := Array(ResourceLoader.list_directory(dir))   # (works in exported games too)
		names.sort()
		var list: Array = []
		for n: String in names:
			if n.get_extension() in ["wav", "ogg"]:
				var st: AudioStream = load(dir + "/" + n)
				if st:
					list.append(st)
		takes[f] = list


func _render(ops: Array) -> AudioStreamWAV:
	var total := 0.0
	for o in ops:
		total = maxf(total, float(o[1]) + (float(o[6]) if o.size() > 6 else 0.0))
	var n := int((total + 0.02) * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for o in ops:
		var len := int(float(o[1]) * RATE)
		var d0 := int((float(o[6]) if o.size() > 6 else 0.0) * RATE)
		var decay := pow(0.001, 1.0 / maxf(len, 1))   # exponential ramp down to 0.001 like Web Audio
		if o[0] == "n":
			var g: float = o[4]
			var c := _biquad(o[3], float(o[2]), float(o[5]) if o.size() > 5 else 0.8)
			var x1 := 0.0
			var x2 := 0.0
			var y1 := 0.0
			var y2 := 0.0
			for i in len:
				var x := randf() * 2.0 - 1.0
				var y: float = c[0] * x + c[1] * x1 + c[2] * x2 - c[3] * y1 - c[4] * y2
				x2 = x1
				x1 = x
				y2 = y1
				y1 = y
				if d0 + i < n:
					buf[d0 + i] += y * g
				g *= decay
		else:
			var g: float = o[5]
			var f: float = o[2]
			var k := pow(float(o[3]) / f, 1.0 / maxf(len, 1))
			var ph := 0.0
			for i in len:
				ph += f / RATE
				f *= k
				var w := ph - floorf(ph)
				var v := 0.0
				match o[4]:
					"sine": v = sin(TAU * w)
					"square": v = 1.0 if w < 0.5 else -1.0
					"sawtooth": v = 2.0 * w - 1.0
					_: v = 4.0 * absf(w - 0.5) - 1.0
				if d0 + i < n:
					buf[d0 + i] += v * g
				g *= decay
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(tanh(buf[i] * 0.7) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = bytes
	return s


## Plays a random take of a voice kind (never the same one twice in a row). Returns its length.
func voice(kind: String, vol := 1.0, pitch := 1.0) -> float:
	var rec: Array = takes.get(SAMPLED_VOICES.get(kind, ""), [])
	if not rec.is_empty():   # a recorded voice
		var now0 := Time.get_ticks_msec()
		if now0 - int(voice_gap.get(kind, -100000)) < 90:
			return 0.0
		voice_gap[kind] = now0
		var st := _take(SAMPLED_VOICES[kind])
		var pl := _start(st, vol * float(VOICE_GAIN.get(kind, 0.7)), pitch, 0.03)
		return st.get_length() / pl.pitch_scale
	var list: Array = voices.get(kind, [])
	if list.is_empty():
		return 0.0
	var now := Time.get_ticks_msec()
	if now - int(voice_gap.get(kind, -100000)) < 90:
		return 0.0
	voice_gap[kind] = now
	var i := randi() % list.size()
	if list.size() > 1 and i == int(last_voice.get(kind, -1)):
		i = (i + 1) % list.size()
	last_voice[kind] = i
	var p := players[next]
	next = (next + 1) % players.size()
	var w: AudioStreamWAV = list[i]
	p.stream = w
	p.volume_db = linear_to_db(maxf(vol, 0.001)) - 4.0
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.play()
	return w.get_length() / p.pitch_scale


func _render_voices() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var out := {}
	for kind: String in VOICE_TAKES:
		var list: Array = []
		for k in int(VOICE_TAKES[kind]):
			if stop_voices:
				return
			list.append(_voice(voice_spec(kind, rng), rng, float(VOICE_GAIN[kind])))
		out[kind] = list
	call_deferred("_voices_ready", out)


func _exit_tree() -> void:
	takes.clear()   # quitting: let go of the recordings, so none is reported as still in use
	for p in players:
		p.stream = null
	stop_voices = true   # quitting: let the voice thread stop before this node is freed
	if voice_task >= 0:
		WorkerThreadPool.wait_for_task_completion(voice_task)


func _voices_ready(out: Dictionary) -> void:
	voices = out


## One random take of a voice kind, as envelopes ([time, value] lists).
static func voice_spec(kind: String, rng: RandomNumberGenerator) -> Dictionary:
	var r := func(a: float, b: float) -> float: return rng.randf_range(a, b)
	var pick := func(a: Array) -> Variant: return a[rng.randi() % a.size()]
	match kind:
		"grunt":   # "uh!", "hnf", "ugh", or a mostly breathed "hhuh" when the air is knocked out
			var d: float = r.call(0.13, 0.3)
			var f: float = r.call(95.0, 150.0)
			var airy := rng.randf() < 0.35
			return {"dur": d, "pitch": [[0, f * r.call(0.9, 1.0)], [d * 0.2, f * r.call(1.05, 1.3)], [d, f * r.call(0.6, 0.8)]],
				"amp": [[0, 0], [r.call(0.006, 0.02), 0.3 if airy else 1.0], [d * 0.45, 0.2 if airy else r.call(0.6, 0.9)], [d, 0]],
				"hiss": [[0, r.call(0.3, 0.7)], [d * 0.3, 0.9 if airy else r.call(0.1, 0.25)], [d, r.call(0.05, 0.2)]],
				"vowel": [[0, pick.call(["uh", "a", "o", "hm", "uh"])], [d, pick.call(["uh", "o", "hm"])]],
				"rough": r.call(0.2, 0.5), "am": [r.call(45.0, 80.0), r.call(0.1, 0.3)], "tilt": r.call(0.55, 0.8),
				"fry": [[0, 0], [d * 0.5, 0], [d, r.call(0.3, 0.9)]], "form": r.call(0.92, 1.08)}
		"death":   # a short cry that deflates into a breathy, creaking groan as the air goes out
			var d: float = r.call(0.6, 1.2)
			var f: float = r.call(140.0, 200.0)
			var g0 := 0.14 if rng.randf() < 0.35 else 0.0   # some catch a sharp breath first
			return {"dur": d + g0, "pitch": [[0, f], [g0 + 0.04, f * r.call(1.05, 1.25)], [g0 + d * 0.35, f * r.call(0.8, 0.95)], [g0 + d, f * r.call(0.35, 0.5)]],
				"amp": [[0, 0], [g0, 0], [g0 + 0.02, 1], [g0 + d * r.call(0.2, 0.35), r.call(0.7, 0.9)], [g0 + d * 0.8, 0.25], [g0 + d, 0]],
				"hiss": [[0, 0.8 if g0 > 0 else 0.2], [g0 + 0.01, 0.15], [g0 + d * 0.6, 0.3], [g0 + d * 0.9, 0.5], [g0 + d, 0]],
				"vowel": [[0, "ae"], [g0, pick.call(["a", "uh", "ae"])], [g0 + d * 0.4, "uh"], [g0 + d, pick.call(["o", "hm"])]],
				"rough": r.call(0.3, 0.6), "am": [r.call(40.0, 70.0), r.call(0.15, 0.35)], "tilt": r.call(0.45, 0.7),
				"fry": [[0, 0], [g0 + d * 0.45, 0], [g0 + d, 1.0]], "form": r.call(0.92, 1.08)}
		"burn":   # an agonised scream: rough, wavering, cracking, then failing
			var d: float = r.call(1.3, 2.2)
			var f: float = r.call(210.0, 280.0)
			var top: float = f * r.call(1.3, 1.6)
			var pitch: Array = [[0, f], [0.15, top]]
			var amp: Array = [[0, 0], [0.07, 0.9]]
			var t := 0.15
			while t < d * 0.8:
				t += r.call(0.18, 0.35)
				if rng.randf() < 0.25:   # the voice cracks
					pitch.append([t, top * r.call(0.95, 1.05)])
					pitch.append([t + 0.03, top * 0.68])
					pitch.append([t + 0.1, top * r.call(0.95, 1.08)])
					t += 0.1
				else:
					pitch.append([t, top * r.call(0.88, 1.08)])
				amp.append([t, r.call(0.7, 1.0)])
			pitch.append([d, f * 0.6])
			amp.append([d, 0])
			return {"dur": d, "pitch": pitch, "amp": amp, "hiss": [[0, 0.3], [d, 0.45]],
				"vowel": [[0, pick.call(["ae", "a"])], [0.2, "aa"], [d * 0.7, "a"], [d, "uh"]],
				"rough": r.call(0.55, 0.8), "am": [r.call(60.0, 110.0), r.call(0.3, 0.5)], "tilt": r.call(0.2, 0.4),
				"fry": [[0, 0], [d * 0.85, 0], [d, 0.5]], "vib": 0.03, "form": r.call(0.94, 1.06)}
		"moan":   # sobbing groan: pulses of pitch and loudness, sinking into a creak
			var d: float = r.call(0.9, 1.6)
			var f: float = r.call(130.0, 190.0)
			var pitch: Array = [[0, f * 0.9]]
			var amp: Array = [[0, 0]]
			var t := 0.0
			while t < d * 0.75:
				t += r.call(0.22, 0.38)
				pitch.append([t, f * r.call(1.1, 1.25)])
				amp.append([t, 1.0])
				pitch.append([t + 0.12, f * 0.95])
				amp.append([t + 0.12, r.call(0.4, 0.6)])
				t += 0.12
			pitch.append([d, f * 0.6])
			amp.append([d, 0])
			return {"dur": d, "pitch": pitch, "amp": amp, "hiss": [[0, 0.35], [d, 0.4]],
				"vowel": [[0, pick.call(["uh", "o"])], [d, pick.call(["hm", "o"])]],
				"rough": r.call(0.3, 0.5), "am": [r.call(35.0, 60.0), r.call(0.15, 0.3)], "tilt": r.call(0.6, 0.8),
				"fry": [[0, 0], [d * 0.6, 0], [d, 0.8]], "form": r.call(0.92, 1.08)}
		_:   # gasp: a ragged breath in through the mouth, with a faint squeak in the throat
			var d: float = r.call(0.3, 0.55)
			return {"dur": d, "pitch": [[0, r.call(350.0, 550.0)], [d, r.call(450.0, 700.0)]],
				"amp": [[0, 0], [d * 0.3, r.call(0.04, 0.15)], [d, 0]], "hiss": [[0, 0], [d * 0.2, 1], [d * 0.8, 0.8], [d, 0]],
				"vowel": [[0, "a"], [d, "ae"]], "rough": 0.2, "am": [30.0, 0.1], "tilt": 0.3, "bright": 0.8,
				"fry": [[0, 0], [d, 0]], "form": r.call(0.92, 1.08)}


## Voice synth: a soft glottal pulse train (with jitter, shimmer, subharmonics, roughness flutter and
## vocal fry) plus breath noise, through a cascade of four moving vowel resonators. No distortion.
static func _voice(v: Dictionary, rng: RandomNumberGenerator, gain: float) -> AudioStreamWAV:
	var dur: float = v.dur
	var n := int(dur * VRATE)
	var rough: float = v.get("rough", 0.3)
	var vib: float = v.get("vib", 0.008)
	var tilt: float = v.get("tilt", 0.5)
	var bright: float = v.get("bright", 0.3)
	var form: float = v.get("form", 1.0)
	var am: Array = v.get("am", [50.0, 0.0])
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph := 0.0
	var gprev := 0.0
	var jit := 1.0
	var cyc_amp := 1.0
	var cyc := 0
	var y1 := [0.0, 0.0, 0.0, 0.0]
	var y2 := [0.0, 0.0, 0.0, 0.0]
	var co := []
	var wander := 0.0
	var am_ph := 0.0
	var src_lp := 0.0
	var n_lp := 0.0
	var peak := 0.0
	for i in n:
		var t := float(i) / VRATE
		if i % 32 == 0:
			co = _formants(v.vowel, t, form)
		var fry := _env(v.fry, t)
		var a := _env(v.amp, t)
		wander += rng.randf_range(-1.0, 1.0) * 0.003 - wander * 0.003   # slow unsteady drift
		var f0 := _env(v.pitch, t)
		f0 = lerpf(f0, maxf(f0 * 0.35, 38.0), fry)   # creak: the voice drops into slow, ragged pulses
		f0 *= jit * (1.0 + vib * sin(TAU * 5.5 * t) + wander)
		ph += f0 / VRATE
		if ph >= 1.0:
			ph -= 1.0
			cyc += 1
			jit = 1.0 + rng.randf_range(-1.0, 1.0) * (0.008 + 0.03 * rough + 0.12 * fry)
			cyc_amp = 1.0 - rng.randf() * (0.25 * rough + 0.6 * fry)
			if cyc % 2 == 1:
				cyc_amp *= 1.0 - 0.3 * rough   # subharmonic: every other pulse weaker
		# glottal pulse: opens slowly, closes faster; creaky pulses are short
		var oq := lerpf(0.65, 0.3, fry)
		var g := 0.0
		if ph < oq * 0.7:
			g = 0.5 * (1.0 - cos(PI * ph / (oq * 0.7)))
		elif ph < oq:
			g = cos(0.5 * PI * (ph - oq * 0.7) / (oq * 0.3))
		var src := (g - gprev) * cyc_amp * 10.0
		gprev = g
		src_lp += (src - src_lp) * (1.0 - tilt * 0.85)   # soft, not buzzy
		# roughness: a fast flutter in loudness
		am_ph += am[0] * (1.0 + wander * 4.0) / VRATE
		var flutter := 1.0 - float(am[1]) * (0.5 + 0.5 * sin(TAU * am_ph))
		var voiced := src_lp * a * flutter
		var w := rng.randf_range(-1.0, 1.0)
		n_lp += (w - n_lp) * lerpf(0.35, 0.95, bright)
		var noise := n_lp * (_env(v.hiss, t) * 0.3 + 0.1 * rough * g * a)
		var x := voiced + noise
		for k in 4:
			var c: Array = co[k]
			var y: float = c[0] * x + c[1] * y1[k] - c[2] * y2[k]
			y2[k] = y1[k]
			y1[k] = y
			x = y
		buf[i] = x
		peak = maxf(peak, absf(x))
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var norm := 0.9 / maxf(peak, 0.0001)
	for i in n:
		var edge := clampf(minf(i, n - 1 - i) / 64.0, 0.0, 1.0)
		bytes.encode_s16(i * 2, int(tanh(buf[i] * norm) * gain * edge * 30000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = VRATE
	out.data = bytes
	return out


## Linear interpolation through [time, value] points.
static func _env(pts: Array, t: float) -> float:
	if t <= float(pts[0][0]):
		return float(pts[0][1])
	for k in range(1, pts.size()):
		if t <= float(pts[k][0]):
			var a: Array = pts[k - 1]
			var b: Array = pts[k]
			return lerpf(float(a[1]), float(b[1]), (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001))
	return float(pts[-1][1])


## Resonator coefficients for the vowel at time t (blending between vowel points), unity gain at 0 Hz.
static func _formants(pts: Array, t: float, scale: float) -> Array:
	var a: Array = pts[0]
	var b: Array = pts[0]
	for k in range(1, pts.size()):
		b = pts[k]
		if t <= float(b[0]):
			break
		a = b
	var mix := clampf((t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001), 0.0, 1.0)
	var va: Array = VOWELS[a[1]]
	var vb: Array = VOWELS[b[1]]
	var out := []
	for k in 4:
		var f := lerpf(float(va[0][k]), float(vb[0][k]), mix) * scale
		var bw := lerpf(float(va[1][k]), float(vb[1][k]), mix)
		var r := exp(-PI * bw / VRATE)
		var c1 := 2.0 * r * cos(TAU * minf(f, VRATE * 0.45) / VRATE)
		var c2 := r * r
		out.append([1.0 - c1 + c2, c1, c2])
	return out

func _biquad(type: String, f0: float, q: float) -> Array:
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


## A waterfall: water dropping a few metres onto rock into a small pool, as a seamless 9 s loop
## (Sfx.streams["waterfall"], played positionally at each waterfall). Only noise, shaped like the real
## thing: a deep thudding roar where the water hits (brown noise), the churning body of the pool
## (mid band with fast turbulent wobble), and spray hissing in fine bursts of droplets. Cheap one-pole
## filters so it renders in a fraction of a second at startup; the tail is cross-faded into the head.
static func waterfall(secs := 9.0, seed_ := 0) -> AudioStreamWAV:
	var r := RandomNumberGenerator.new()
	if seed_ != 0:
		r.seed = seed_
	else:
		r.randomize()
	var len := int(secs * RATE)
	var xf := int(0.75 * RATE)
	var total := len + xf
	var buf := PackedFloat32Array()
	buf.resize(total)
	var k_roar := 1.0 - exp(-TAU * 420.0 / RATE)
	var k_lo := 1.0 - exp(-TAU * 550.0 / RATE)
	var k_hi := 1.0 - exp(-TAU * 1900.0 / RATE)
	var k_sp := 1.0 - exp(-TAU * 3200.0 / RATE)
	var k_turb := 1.0 - exp(-TAU * 14.0 / RATE)
	var brown := 0.0
	var roar := 0.0
	var roar2 := 0.0
	var lo := 0.0
	var hi := 0.0
	var sp := 0.0
	var turb := 0.0
	var turb_to := 0.5
	var drops := 0.0
	var surge := [r.randf(), r.randf(), r.randf(), r.randf()]   # a gentle swell, periodic over the loop
	for i in total:
		var x := r.randf() * 2.0 - 1.0
		brown = brown * 0.996 + x * 0.06
		roar += (brown - roar) * k_roar
		roar2 += (roar - roar2) * k_roar
		lo += (x - lo) * k_lo
		hi += (x - hi) * k_hi
		sp += (x - sp) * k_sp
		if i % 300 == 0:
			turb_to = r.randf()
		turb += (turb_to - turb) * k_turb
		drops *= 0.9985
		if r.randf() < 0.004:
			drops = maxf(drops, r.randf_range(0.3, 1.0))
		var u := float(i % len) / len * 4.0
		var k := int(u) % 4
		var s := lerpf(surge[k], surge[(k + 1) % 4], 0.5 - 0.5 * cos((u - floorf(u)) * PI))
		var body := (hi - lo) * (0.65 + 0.35 * turb)
		var spray := (x - sp) * (0.35 + 0.65 * drops)
		buf[i] = (roar2 * 5.0 + body * 1.1 + spray * 0.3) * (0.9 + 0.1 * s)
	for i in xf:
		var f := float(i) / xf
		buf[i] = buf[i] * sin(f * PI * 0.5) + buf[len + i] * cos(f * PI * 0.5)
	var peak := 0.0001
	for i in len:
		peak = maxf(peak, absf(buf[i]))
	var bytes := PackedByteArray()
	bytes.resize(len * 2)
	for i in len:
		bytes.encode_s16(i * 2, int(buf[i] / peak * 0.9 * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = len
	return w
