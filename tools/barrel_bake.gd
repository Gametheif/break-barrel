extends "res://tools/hit_bake.gd"
## Audio area tool (not part of the game): the exploding powder barrel.
##   GODOT --headless --path . --script res://tools/barrel_bake.gd -- bake SRC_DIR OUT_DIR
##   GODOT --headless --path . --script res://tools/barrel_bake.gd -- preview OLD_BOOM.wav OUT.wav
## SRC_DIR: blast_15_pipe_bomb, blast_16_high_to_low (.mp3), bfh1_wood_breaking_01-04, bfh1_wood_hit_01-03 and
## ignition (.wav). See sounds/CREDITS.txt.
## Layers: one of the two blasts the user picked, loudest and whole; the staves bursting inside its first 0.08 s; the
## powder burning (black powder burns, it does not detonate: a whoosh after the bang); then splinters and planks
## landing all around, sparser and quieter until about 1.5 s.

const BLASTS := ["blast_15_pipe_bomb", "blast_16_high_to_low"]
## Five of each, only slightly different: [pitch, brightness (above 2 kHz, added), tail (1 = as recorded), burst level,
## fire level, pieces landing, sub level]
const TAKES := [
	[1.0, 0.0, 1.0, 1.0, 0.35, 12, 0.45],
	[0.93, 0.15, 1.15, 0.85, 0.45, 15, 0.55],
	[1.08, 0.1, 0.85, 1.15, 0.25, 10, 0.40],
	[0.97, 0.3, 0.75, 1.25, 0.30, 17, 0.45],
	[1.04, -0.2, 1.1, 0.9, 0.55, 13, 0.60],
]
const BREAKS := ["bfh1_wood_breaking_01", "bfh1_wood_breaking_03", "bfh1_wood_breaking_04", "bfh1_wood_breaking_02"]
const KNOCKS := ["bfh1_wood_hit_01", "bfh1_wood_hit_02", "bfh1_wood_hit_03", "bfh1_wood_breaking_01", "bfh1_wood_breaking_04"]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() >= 3 and a[0] == "bake":
		src = a[1]
		for b in 2:
			for k in TAKES.size():
				bake_barrel(b, k, a[2])
	elif a.size() >= 3 and a[0] == "preview":
		chain_preview(a[1], a[2])
	quit()


func bake_barrel(blast: int, take: int, out: String) -> void:
	var v: Array = TAKES[take]
	rng.seed = 100 * (blast + 1) + take
	var secs := 2.3 if blast == 0 else 1.9
	var n := int(secs * R)
	# what breaks and lands, the same on both sides but placed left or right: [file, pitch, gain, at, pan, highpass]
	var wood: Array = []
	for k in 3:
		wood.append([BREAKS[(take + k + blast * 2) % 4], rng.randf_range(0.75, 1.15), float(v[3]) * [1.2, 1.1, 1.0][k],
			0.006 + k * rng.randf_range(0.026, 0.036), rng.randf_range(0.3, 0.7), 500.0])
	for k in int(v[5]):
		var t := 0.27 + 1.25 * pow((k + rng.randf()) / float(v[5]), 1.5)
		wood.append([KNOCKS[rng.randi() % KNOCKS.size()], rng.randf_range(0.8, 1.6), rng.randf_range(0.6, 1.0) * pow(1.0 - t / 1.75, 0.8),
			t, rng.randf(), 350.0])
	var ch: Array = []
	for c in 2:
		var x := clip(BLASTS[blast], c, float(v[0]), n, -1.0)
		var high := highpass(x, 2000.0)
		for i in n:
			# the pipe bomb rumbles on for five seconds: held back after the blast, so the wood is heard and chains stay clear
			var t := maxf(i / R - 0.3, 0.0) / float(v[2])
			var e := lerpf(1.0, 0.32, minf(t / 0.3, 1.0)) * exp(-maxf(t - 0.5, 0.0) / 0.55) if blast == 0 else exp(-t * (1.0 / float(v[2]) - 0.8))
			x[i] = (x[i] + high[i] * float(v[1])) * e
		add(x, lowpass(x.duplicate(), 110.0), 1.3, 0.0)   # weight: the blast's own low end brought up ...
		add(x, _thump(78.0, 34.0, 0.5), float(v[6]) * 1.6, 0.0)   # ... and a short punch on the instant
		ch.append(highpass(x, 25.0))
	var drive := level(ch, -8.0, int(0.25 * R))
	for c in 2:
		var x: PackedFloat32Array = ch[c]
		var fire := lowpass(raw("ignition", c, 0.75, int(0.9 * R)), 1800.0)
		for i in fire.size():
			fire[i] *= minf(i / R / 0.06, 1.0) * exp(-maxf(i / R - 0.15, 0.0) / 0.22)
		add(x, fire, float(v[4]), 0.05)
		for w: Array in wood:
			var side: float = w[4] if c == 1 else 1.0 - float(w[4])
			add(x, highpass(clip(str(w[0]), 0, float(w[1]), int(0.35 * R), -1.0), float(w[5])), float(w[2]) * (0.45 + 0.75 * side), float(w[3]))
		# the top is left to the windows that blow out with it: glass lives up there, a barrel doesn't need it
		var dull := lowpass(lowpass(x, 4000.0), 4000.0)
		for i in n:
			x[i] = lerpf(x[i], dull[i], clampf((i / R - 0.02) / 0.06, 0.0, 1.0))   # (but the crack keeps its edge)
		for i in n:
			x[i] = tanh(x[i] * 1.05) * minf((n - 1 - i) / (R * 0.3), 1.0)
		ch[c] = x
	save_at(out.path_join("barrel_boom"), "barrel_boom_%d%s.wav" % [15 + blast, "abcde"[take]], ch[0], ch[1], 0.891, drive)


## Pieces of wood heard after a blast: how many knocks stand at least 6 dB out of what is around them, from 1.2 to 6 kHz,
## between 0.28 and 1.5 s.
static func knocks(w: AudioStreamWAV) -> int:
	var d := w.data
	var ch := 2 if w.stereo else 1
	var r := float(w.mix_rate)
	var x := PackedFloat32Array()
	x.resize(d.size() / (2 * ch))
	for i in x.size():
		x[i] = d.decode_s16(i * 2 * ch) / 32768.0 * 0.5 + d.decode_s16(i * 2 * ch + 2 * (ch - 1)) / 32768.0 * 0.5
	x = biquad(biquad(x, 1200.0, true, r), 6000.0, false, r)
	var step := int(r * 0.01)
	var env: Array[float] = []
	for s in range(0, mini(int(1.6 * r), x.size() - step), step):
		env.append(_db(_power(x, s, s + step) / step))
	var count := 0
	for k in range(28, mini(150, env.size() - 10)):
		var around := env.slice(k - 10, k + 11)
		if env[k] >= around.max() and env[k] > -50.0:
			around.sort()
			count += int(env[k] > around[10] + 6.0)
	return count


## The old boom, the ten takes, then a chain of three barrels as the game mixes them (Sfx._boom).
func chain_preview(old: String, out: String) -> void:
	var sfx: Script = load("res://scripts/sfx.gd")
	var g := float(sfx.SAMPLED["boom"][1]) * db_to_linear(-4.0)
	var files := sorted_wavs("res://sounds/barrel_boom")
	var all := PackedFloat32Array()
	var parts: Array = [[[old, 0.0]]]
	for f: String in files:
		parts.append([[f, 0.0]])
	parts.append([[files[0], 0.0], [files[6], 0.2], [files[3], 0.42]])
	for part: Array in parts:
		var start := all.size()
		var names := ""
		for k in part.size():
			var f: String = part[k][0]
			names += " " + f.get_file()
			var w := load_wav(f)
			var d := w.data
			var ch := 2 if w.stereo else 1
			var at := start + int(float(part[k][1]) * R) * 2
			var n := int(d.size() / (2 * ch) * R / w.mix_rate)
			if all.size() < at + n * 2:
				all.resize(at + n * 2)
			for i in n:
				var t := i / R
				var gg := g if k > 0 or part.size() > 1 or start > 0 else db_to_linear(-4.0)
				for later in range(k + 1, part.size()):
					var since := t - float(part[later][1]) + float(part[k][1])
					gg *= db_to_linear(float(sfx.BOOM_DUCK) * clampf(since / 0.06, 0.0, 1.0))
				var q := int(i * w.mix_rate / R)
				for c in 2:
					all[at + i * 2 + c] += d.decode_s16((q * ch + c * (ch - 1)) * 2) / 32768.0 * gg
		print("%6.2f s %s" % [start / 2 / R, names])
		all.resize(all.size() + int(0.5 * R) * 2)
	var b := PackedByteArray()
	b.resize(all.size() * 2)
	for i in all.size():
		b.encode_s16(i * 2, int(clampf(all[i], -0.944, 0.944) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(R)
	w.stereo = true
	w.data = b
	w.save_to_wav(out)
	print("wrote %s, %.1f s" % [out, all.size() / 2 / R])
