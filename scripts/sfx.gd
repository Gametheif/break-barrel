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
## Everything not listed (UI chimes, handling clicks, the ambience) stays synthesised.
const SAMPLED := {
	# the player's guns, built by tools/gun_bake.gd from shotguns and big rifles; the heaviest first
	"quake": ["gun_quake", 1.0, 1.0, 0.0],      # Tremor Single: the deepest, longest
	"double": ["gun_coach", 0.95, 1.0, 0.0],    # Coach Gun
	"fireball": ["gun_scrap", 0.95, 1.0, 0.0],  # Cinder Burst: a blast full of rattling scrap metal
	"quad": ["gun_quad", 1.0, 1.0, 0.0],        # Quad Barrel: hard, dense and short, it fires every 0.42 s
	"spray": ["gun_oil", 1.0, 1.0, 0.0],        # Kindling Coach, oil barrel: a blast and a slap of oil
	"match": ["gun_match", 0.9, 1.0, 0.0],      # ... and the match barrel: a blast, then a match struck
	"sniper": ["shotgun", 1.0, 0.92, 0.25],     # the sniper's shot, under "eshot"
	"eshot": ["outlaw_gun", 0.8, 1.0, 0.0],    # outlaws: lever-action rifles and revolvers, mid distance
	"hit": ["hit", 1.9, 1.0, 0.0],             # bullets in flesh, see _land_hits(); built by tools/hit_bake.gd
	"hit_big": ["hit_big", 1.2, 1.0, 0.0],     # ... more weight under it when many pellets land at once
	"gore": ["head", 1.5, 1.0, 0.0],           # a head bursting: the user's picks in front; tools/hit_bake.gd
	"boom": ["barrel_boom", 1.5, 1.0, 0.0],    # a powder barrel: the user's two blasts, bursting staves, planks landing
	"parry_ricochet": ["parry_ricochet", 1.0, 1.0, 0.0],   # a parry: the bullet glances off and whines away ...
	"parry_hit": ["parry_hit", 1.35, 1.0, 0.0],             # ... and at once the pan clangs; see PARRY_GAP and _parry()
	"glass": ["glass", 0.8, 1.0, 0.0],
	"tinkle": ["glass_shard", 0.55, 1.0, 0.0],
	"crack": ["wood_break", 0.9, 1.0, 0.0],
	"hurt": ["player_hurt", 0.7, 1.0, 0.0],    # the player only: never an enemy voice
	"player_death": ["player_death", 0.9, 1.0, 0.0],   # see PLAYER_DEATH; silences "hurt"
}
## Barrels set each other off: every new explosion turns the ones still sounding down by this much (dB), so the newest
## is always the loudest and the limiter never has to squash the pile.
const BOOM_DUCK := -8.0
## How long after the ricochet the pan is hit, seconds. It is put in front of the hits as silence when they are loaded,
## so both start together and slow motion or a slow frame can't stretch it.
const PARRY_GAP := 0.08
## The player's death: four long, low takes of the user's own recordings, shared with the enemies' hurt pool.
const PLAYER_DEATH := [
	"res://audio/vo/regular_enemy/hurt/vo_enemy_hurt_06.wav",
	"res://audio/vo/regular_enemy/hurt/vo_enemy_hurt_17.wav",
	"res://audio/vo/regular_enemy/hurt/vo_enemy_hurt_18.wav",
	"res://audio/vo/regular_enemy/hurt/vo_enemy_hurt_22.wav",
]
const RECIPES := {
	"pump": [["n", 0.35, 2600, "lp", 1.0], ["n", 0.06, 7000, "hp", 0.4], ["t", 0.2, 150, 40, "sine", 1.0],
		["n", 0.05, 3000, "bp", 0.5, 4, 0.3], ["n", 0.06, 2000, "bp", 0.5, 4, 0.44]],
	# break-action handling: the lever's click and the barrels dropping on the hinge; fired hulls
	# tinkling out; a shell pushed into a chamber; the action snapping shut (hammers are drawn back with "cock")
	"break_open": [["n", 0.025, 3400, "bp", 0.5, 6], ["n", 0.07, 900, "bp", 0.55, 2, 0.07], ["t", 0.05, 420, 300, "triangle", 0.12, 0.07]],
	"hull": [["n", 0.02, 4200, "bp", 0.3, 6], ["t", 0.06, 2700, 2500, "sine", 0.05], ["n", 0.02, 3600, "bp", 0.25, 6, 0.08], ["t", 0.05, 2400, 2300, "sine", 0.04, 0.08]],
	"shell_in": [["n", 0.045, 1300, "bp", 0.45, 3], ["n", 0.02, 2600, "bp", 0.22, 5, 0.035]],
	"break_close": [["n", 0.05, 1100, "bp", 0.85, 2], ["n", 0.02, 3800, "bp", 0.5, 5], ["t", 0.06, 240, 170, "sine", 0.3]],
	"sniper": [["n", 0.55, 1900, "lp", 1.3], ["n", 0.09, 6000, "hp", 0.55], ["t", 0.3, 110, 30, "sine", 1.2]],
	"burst": [["n", 0.06, 5000, "hp", 0.9], ["n", 0.5, 1200, "lp", 1.2], ["t", 0.35, 120, 35, "sine", 1.1], ["n", 0.04, 2600, "bp", 0.6, 5, 0.02]],
	# ricochet: a sharp metal tick, then a falling whine
	"ricochet0": [["n", 0.03, 3500, "bp", 0.6, 3], ["t", 0.35, 3200, 1400, "sine", 0.12, 0.01], ["t", 0.3, 3260, 1450, "triangle", 0.05, 0.01]],
	"ricochet1": [["n", 0.03, 3000, "bp", 0.6, 3], ["t", 0.4, 2600, 1100, "sine", 0.12, 0.01], ["t", 0.35, 2650, 1150, "triangle", 0.05, 0.01]],
	"ricochet2": [["n", 0.03, 4200, "bp", 0.6, 3], ["t", 0.3, 3800, 1900, "sine", 0.1, 0.01], ["t", 0.28, 3870, 1950, "triangle", 0.05, 0.01]],
	"frag": [["n", 0.04, 1800, "bp", 0.45, 4], ["n", 0.02, 4000, "hp", 0.2]],   # fragment thudding into something
	"reload": [["n", 0.05, 2500, "bp", 0.4, 5], ["n", 0.05, 1800, "bp", 0.4, 5, 0.25]],
	"empty": [["n", 0.03, 3000, "bp", 0.35, 6]],
	# the Skinner: a dull thump, then air rushing in, rising until the breech gulps it shut; and cloth and hide tearing
	"vacuum": [["t", 0.14, 120, 45, "sine", 1.0], ["n", 0.04, 1500, "bp", 0.7, 2], ["n", 0.25, 420, "bp", 0.9, 0.9, 0.01], ["n", 0.23, 750, "bp", 1.0, 1.1, 0.06],
		["n", 0.2, 1250, "bp", 1.1, 1.3, 0.11], ["n", 0.16, 2000, "bp", 1.1, 1.5, 0.16], ["t", 0.3, 90, 330, "sine", 0.3, 0.025], ["t", 0.12, 260, 70, "sine", 0.9, 0.3], ["n", 0.06, 900, "bp", 0.7, 2, 0.3]],
	"flay": [["n", 0.025, 2600, "bp", 0.9, 1.5], ["n", 0.025, 2100, "bp", 0.8, 1.5, 0.025], ["n", 0.03, 3000, "bp", 0.9, 1.5, 0.045], ["n", 0.025, 1800, "bp", 0.8, 1.6, 0.075],
		["n", 0.04, 2400, "bp", 0.9, 1.4, 0.1], ["n", 0.13, 600, "lp", 0.7, 0.8, 0.02], ["n", 0.035, 1500, "bp", 0.7, 1.6, 0.14]],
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
	"swing": [["n", 0.16, 1300, "bp", 0.35, 1.5]],
	"kick": [["n", 0.15, 500, "lp", 0.9], ["t", 0.15, 140, 55, "sine", 0.9]],
	"thunk": [["t", 0.12, 180, 90, "sine", 0.6], ["n", 0.08, 900, "bp", 0.4, 2]],
	# Kindling Coach and fire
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

## Enemy voices are the user's own recordings only (audio/vo, CharacterVoice), on this bus. They are
## mastered to -16 LUFS. At -6 dB a scream 10 m away (about -20 dBFS) stays clear of the ambience (about -23),
## and even close up its peaks stay under a gun blast's.
const VOICE_BUS := "Voice"
const VOICE_DB := -6.0

var streams := {}
var players: Array[AudioStreamPlayer] = []
var next := 0
var last := {}
var takes := {}      # sounds/ folder -> Array of recorded AudioStreams
var last_take := {}
var pellets := 0     # hits landed so far this frame, not heard yet
var hit_vol := 0.0
var tinkles := 0     # shard sounds that got through TINKLE_CHANCE (for the tests)
var ambience: Node   # ambience.gd; restarts by itself on a new game and on a checkpoint retry


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for name in RECIPES:
		streams[name] = _render(RECIPES[name])
	streams["waterfall"] = waterfall()   # (~0.2 s; ready before the level is built)
	_load_takes()
	for i in 24:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	if not "--gentest" in OS.get_cmdline_user_args():   # desert wind, sand and bugs: see ambience.gd
		ambience = preload("res://scripts/ambience.gd").new()
		add_child(ambience)
	_voice_bus()   # after the ambience buses: see there
	_master_limiter()


func play(name: String, vol := 1.0, gap := 0.0, pitch := 1.0) -> void:
	if name == "tinkle":
		if randf() >= TINKLE_CHANCE:   # many shards landing at once got jarring
			return
		tinkles += 1
	if name == "hit":   # a shotgun lands many pellets in one frame: count them, then make one sound of them
		if pellets == 0:
			_land_hits.call_deferred(gap)
		pellets += 1
		hit_vol = maxf(hit_vol, vol)
		return
	if name == "boom":
		_duck_booms()
	if name == "parry":
		_parry(vol, pitch)
		return
	var now := Time.get_ticks_msec()
	if gap > 0.0 and now - int(last.get(name, -100000)) < gap * 1000.0:
		return
	last[name] = now
	if name == "player_death":   # the killing blow also said "hurt": one mouth, so the death wins
		for p in players:
			if p.playing and (takes["player_hurt"] as Array).has(p.stream):
				p.stop()
	var s: Array = SAMPLED.get(name, [])
	if not s.is_empty() and not (takes.get(s[0], []) as Array).is_empty():   # a real recording
		_start(_take(s[0]), vol * float(s[1]), pitch * float(s[2]), 0.04)
		if float(s[3]) > 0.0:   # with a little of the synth on top (the special guns keep their character)
			_start(streams[name], vol * float(s[3]), pitch, 0.05)
		return
	if name == "ricochet" or name == "tinkle":
		name = "%s%d" % [name, randi() % 3]
	_start(streams[name], vol, pitch, 0.05)


func _duck_booms() -> void:
	for p in players:
		if p.playing and (takes["barrel_boom"] as Array).has(p.stream):
			var st := p.stream
			var from := p.volume_db
			var tw := create_tween().set_ignore_time_scale(true)
			tw.tween_method(func(k: float) -> void:
				if p.stream == st and p.playing:   # (not if the player has gone on to another sound)
					p.volume_db = from + BOOM_DUCK * k, 0.0, 1.0, 0.06)


## A successful parry: one of the ricochets, and PARRY_GAP later (see _after) one of the pan hits.
func _parry(vol: float, pitch: float) -> void:
	for nm: String in ["parry_ricochet", "parry_hit"]:
		var s: Array = SAMPLED[nm]
		_start(_take(s[0]), vol * float(s[1]), pitch * float(s[2]), 0.02)


## The same sound with silence before it.
func _after(st: AudioStream, secs: float) -> AudioStreamWAV:
	var rate := AudioServer.get_mix_rate()
	var pb := st.instantiate_playback()
	pb.start()
	var x := pb.mix_audio(1.0, int(st.get_length() * rate))
	var lead := int(secs * rate)
	var d := PackedByteArray()
	d.resize((lead + x.size()) * 4)
	for i in x.size():
		d.encode_s16((lead + i) * 4, int(clampf(x[i].x, -1.0, 1.0) * 32767.0))
		d.encode_s16((lead + i) * 4 + 2, int(clampf(x[i].y, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(rate)
	w.stereo = true
	w.data = d
	return w


## The hits of one frame as one impact: a stray pellet is a small smack, a full blast up close a deeper, louder one
## with extra weight under it.
func _land_hits(gap: float) -> void:
	var n := pellets
	var vol := hit_vol
	pellets = 0
	hit_vol = 0.0
	var now := Time.get_ticks_msec()
	if now - int(last.get("hit", -100000)) < gap * 1000.0:
		return
	last["hit"] = now
	var k := clampf((n - 1) / 7.0, 0.0, 1.0)   # 1 pellet .. 8 or more
	var s: Array = SAMPLED["hit"]
	_start(_take(s[0]), vol * float(s[1]) * lerpf(0.6, 1.0, k), lerpf(1.08, 0.94, k), 0.05)
	if n >= 4:
		s = SAMPLED["hit_big"]
		_start(_take(s[0]), vol * float(s[1]) * lerpf(0.5, 1.0, k), 1.0, 0.05)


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
	folders.erase("player_death")   # (not a folder of its own)
	takes["player_death"] = PLAYER_DEATH.map(func(f: String) -> AudioStream: return load(f))
	for f: String in folders:
		var dir := "res://sounds/" + f
		var names := Array(ResourceLoader.list_directory(dir))   # (works in exported games too)
		names.sort()
		var list: Array = []
		for n: String in names:
			if n.get_extension() in ["wav", "ogg"]:
				var st: AudioStream = load(dir + "/" + n)
				if st:
					list.append(_after(st, PARRY_GAP) if f == "parry_hit" else st)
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


## The bus the enemies' CharacterVoice players use. Made after "Ambience" on purpose: buses are mixed from
## the last to the first, so the ambience's ducking compressor hears this frame's voices, not silence.
func _voice_bus() -> void:
	if AudioServer.get_bus_index(VOICE_BUS) >= 0:
		return
	AudioServer.add_bus()
	var b := AudioServer.bus_count - 1
	AudioServer.set_bus_name(b, VOICE_BUS)
	AudioServer.set_bus_send(b, "Master")
	AudioServer.set_bus_volume_db(b, VOICE_DB)


## Catches the peaks when several guns, an explosion and voices land together, so they never clip. It does
## nothing to a single shot (those peak at about -4 dB).
func _master_limiter() -> void:
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter:
			return
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.5
	lim.release = 0.15
	AudioServer.add_bus_effect(0, lim)


func _exit_tree() -> void:
	takes.clear()   # quitting: let go of the recordings, so none is reported as still in use
	for p in players:
		p.stop()
		p.stream = null


## Quitting, part two. By now the level is deleted (autoloads go last), so all its players have stopped (3D ones
## only stop when deleted, not when they leave the tree). But the audio thread lets go of a stopped sound only
## after its next mix or two: without this short wait, sounds playing at the moment of quitting were reported
## as "resources still in use at exit".
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		OS.delay_msec(100)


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
	var k_deep := 1.0 - exp(-TAU * 45.0 / RATE)
	var k_lo := 1.0 - exp(-TAU * 550.0 / RATE)
	var k_hi := 1.0 - exp(-TAU * 1900.0 / RATE)
	var k_sp := 1.0 - exp(-TAU * 3200.0 / RATE)
	var k_turb := 1.0 - exp(-TAU * 14.0 / RATE)
	var brown := 0.0
	var roar := 0.0
	var roar2 := 0.0
	var deep := 0.0   # what is below the roar: only makes the level lurch, so it is taken out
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
		deep += (roar2 - deep) * k_deep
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
		buf[i] = ((roar2 - deep) * 5.0 + body * 1.1 + spray * 0.3) * (0.9 + 0.1 * s)
	for i in xf:
		var f := float(i) / xf
		buf[i] = buf[i] * sin(f * PI * 0.5) + buf[len + i] * cos(f * PI * 0.5)
	# Even level: falling water is steady. A gain curve (one point per block, wrapping round the loop, so it has
	# no seam of its own) evens out most of the lurches, and every render comes out equally loud.
	var blocks := int(secs * 16.0)
	var rms := PackedFloat32Array()
	rms.resize(blocks)
	for b in blocks:
		var e := 0.0
		var from := b * len / blocks
		var to := (b + 1) * len / blocks
		for i in range(from, to):
			e += buf[i] * buf[i]
		rms[b] = sqrt(e / (to - from)) + 0.00001
	var bytes := PackedByteArray()
	bytes.resize(len * 2)
	for i in len:
		var bf := float(i) / len * blocks - 0.5 + blocks   # (points sit mid-block)
		var b0 := int(bf)
		var level := lerpf(rms[b0 % blocks], rms[(b0 + 1) % blocks], bf - b0)
		bytes.encode_s16(i * 2, clampi(int(buf[i] / level * 3100.0), -32000, 32000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = len
	return w
