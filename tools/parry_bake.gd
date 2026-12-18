extends "res://tools/hit_bake.gd"
## Audio area tool (not part of the game): the pan parry, from three recordings the user picked by ear.
##   GODOT --headless --path . --script res://tools/parry_bake.gd -- bake SRC_DIR OUT_DIR
##   GODOT --headless --path . --script res://tools/parry_bake.gd -- preview OUT.wav
## SRC_DIR holds pan_1_hit_with_frying_pan, pan_3_skillet_hit and ricochet_9_flyby_x4 (.mp3), see sounds/CREDITS.txt.
## A parry is a ricochet and then at once the pan: sounds/parry_ricochet and sounds/parry_hit, put together with the
## gap between them (Sfx.PARRY_GAP) by Sfx. The files themselves start on the instant, with no silence.

## The pan: [recording, pitch, rings away over (s), brightness (level of what is above 2.5 kHz, added), attack (added on
## the first 12 ms), grit (drive), punch (low thump under it), second knock: [at (s), level, pitch] or none]
const PANS := [
	["pan_1_hit_with_frying_pan", 1.0, 0.30, 0.3, 0.6, 1.2, 0.30, []],                       # as recorded, a bit sharper
	["pan_1_hit_with_frying_pan", 0.76, 0.40, 0.2, 0.9, 1.0, 0.45, []],                      # a bigger, heavier pan
	["pan_1_hit_with_frying_pan", 1.30, 0.22, 0.0, 0.8, 1.0, 0.35, []],                      # small, tinny, short
	["pan_1_hit_with_frying_pan", 0.89, 0.12, 1.3, 1.4, 2.2, 0.40, []],                      # a hard, dry crack of tin
	["pan_1_hit_with_frying_pan", 1.13, 0.34, 0.6, 0.5, 1.2, 0.30, [0.035, 0.9, 0.72]],     # rattles against the hand
	["pan_3_skillet_hit", 1.0, 0.55, 0.8, 0.3, 2.0, 0.35, []],                               # as recorded, ring brought up
	["pan_3_skillet_hit", 0.72, 0.75, 1.2, 0.3, 2.6, 0.45, []],                              # deep, long ring
	["pan_3_skillet_hit", 1.34, 0.45, 0.4, 0.3, 2.4, 0.35, []],                              # a high ping
	["pan_3_skillet_hit", 1.12, 0.16, 1.6, 0.8, 3.5, 0.45, []],                              # clipped short, harsh
	["pan_3_skillet_hit", 0.88, 0.50, 2.0, 0.3, 2.6, 0.30, [0.04, 1.1, 1.55]],              # two edges ring
]
## The four ricochets in the one recording: [starts, ends] (s), the slow swell before each left out.
const CUTS := [[0.082, 0.62], [1.212, 1.74], [2.092, 2.59], [2.653, 3.36]]
## Three of each: [pitch at the start, at the end (it falls as the bullet flies off), fades over (s), brightness, grit]
const FLIGHTS := [
	[[1.0, 0.92, 0.30, 0.5, 1.0], [1.36, 0.95, 0.22, 0.9, 1.4], [0.74, 0.58, 0.45, 0.3, 1.6]],
	[[1.05, 0.95, 0.30, 0.4, 1.0], [1.5, 1.1, 0.20, 0.5, 1.2], [0.82, 0.55, 0.40, 1.0, 1.8]],
	[[0.96, 0.9, 0.30, 0.6, 1.0], [1.65, 1.2, 0.18, 1.1, 1.6], [0.7, 0.62, 0.40, 0.2, 1.4]],
	[[1.0, 0.85, 0.40, 0.4, 1.0], [1.42, 1.2, 0.25, 0.8, 1.2], [0.78, 0.5, 0.50, 0.7, 2.0]],
]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() >= 3 and a[0] == "bake":
		src = a[1]
		for k in PANS.size():
			bake_pan(k, a[2])
		for c in CUTS.size():
			for v in 3:
				bake_ricochet(c, v, a[2])
	elif a.size() >= 2 and a[0] == "preview":
		preview(a[1])
	quit()


func bake_pan(k: int, out: String) -> void:
	var v: Array = PANS[k]
	var n := int(minf(0.12 + float(v[2]) * 2.2, 1.3) * R)
	var ch: Array = []
	for c in 2:
		var x := clip(str(v[0]), c, float(v[1]), n, -1.0)
		if not (v[7] as Array).is_empty():
			add(x, clip(str(v[0]), c, float(v[1]) * float(v[7][2]), n, -1.0), float(v[7][1]), float(v[7][0]))
		var high := highpass(x, 2500.0)
		for i in n:
			var t := i / R
			x[i] = tanh((x[i] + high[i] * (float(v[3]) + float(v[4]) * exp(-t / 0.012))) * float(v[5])) * exp(-t / float(v[2]))
		x = highpass(x, 180.0)   # (the rumble of the room; the punch below is cleaner)
		add(x, _thump(230.0, 95.0, 0.11), float(v[6]), 0.0)
		ch.append(x)
	var drive := level(ch, -9.5, int(0.15 * R))
	save_at(out.path_join("parry_hit"), "parry_hit_%02d.wav" % (k + 1), ch[0], ch[1], 0.891, drive)


func bake_ricochet(cut: int, flight: int, out: String) -> void:
	var v: Array = FLIGHTS[cut][flight]
	var from: float = CUTS[cut][0]
	var secs: float = float(CUTS[cut][1]) - from
	var n := int(minf(secs / float(v[1]), 0.75) * R)
	var ch: Array = []
	for c in 2:
		clip("ricochet_9_flyby_x4", c, 1.0, 1, 0.0)   # (into the cache)
		var e: Array = cache["ricochet_9_flyby_x4"]
		var s: PackedFloat32Array = e[0][c]
		var rate: float = e[1]
		var x := silence(n)
		var end := float(CUTS[cut][1]) * rate
		var p := attack(e[0], int(from * rate), int(end)) - 0.001 * rate
		for i in n:
			var t := i / R
			if p >= end - 1.0:
				break
			var q := int(p)
			x[i] = lerpf(s[q], s[q + 1], p - q) * minf((end - p) / (0.05 * rate), 1.0)
			p += rate / R * lerpf(float(v[1]), float(v[0]), exp(-t / 0.15))
		var high := highpass(x, 2000.0)
		for i in n:
			x[i] = tanh((x[i] + high[i] * float(v[3])) * float(v[4]) * 2.0) * exp(-i / R / float(v[2]))
		ch.append(highpass(x, 250.0))   # (its low whoosh would only blur the pan)
	var drive := level(ch, -12.0, int(0.2 * R))
	save_at(out.path_join("parry_ricochet"), "parry_ricochet_%d%s.wav" % [cut + 1, "abc"[flight]], ch[0], ch[1], 0.891, drive)


## Where a ricochet really begins: the first sample, on either side, at 40% of the loudest.
func attack(sides: Array, a: int, b: int) -> int:
	var pk := 0.0
	for i in range(a, b):
		pk = maxf(pk, maxf(absf(sides[0][i]), absf(sides[1][i])))
	while a < b and maxf(absf(sides[0][a]), absf(sides[1][a])) < pk * 0.4:
		a += 1
	return a


## The 12 ricochets, the 10 hits, 8 finished parries, then one parry at three gaps, at the level the game plays them.
func preview(out: String) -> void:
	var sfx: Script = load("res://scripts/sfx.gd")
	var ric := sorted_wavs("res://sounds/parry_ricochet")
	var pan := sorted_wavs("res://sounds/parry_hit")
	var gap: float = sfx.PARRY_GAP
	var list: Array = []   # [ricochet or "", hit or "", gap]
	for f: String in ric:
		list.append([f, "", 0.0])
	for f: String in pan:
		list.append(["", f, 0.0])
	for k in 8:
		list.append([ric[(k * 5 + 1) % 12], pan[[0, 5, 2, 7, 1, 6, 3, 9][k]], gap])
	for g: float in [gap * 0.5, gap, gap * 2.0]:
		list.append([ric[0], pan[0], g])
	var all := PackedByteArray()
	for k in list.size():
		var e: Array = list[k]
		print("%6.2f s  %s %s  gap %d ms" % [all.size() / 4 / R, str(e[0]).get_file(), str(e[1]).get_file(), roundi(float(e[2]) * 1000.0)])
		var m := PackedFloat32Array()
		m.resize(int(1.5 * R) * 2)
		for part in 2:
			if e[part] == "":
				continue
			var d := load_wav(e[part]).data
			var g := float(sfx.SAMPLED[["parry_ricochet", "parry_hit"][part]][1]) * db_to_linear(-4.0) / 32768.0
			var at := int(float(e[2]) * R) * 2 * part
			for i in mini(d.size() / 2, m.size() - at):
				m[at + i] += d.decode_s16(i * 2) * g
		var b := PackedByteArray()
		b.resize(int((1.2 if k < 22 else 1.5) * R) * 4)
		for i in b.size() / 2:
			b.encode_s16(i * 2, int(clampf(m[i], -0.944, 0.944) * 32767.0))   # (the game's limiter stops there too)
		all.append_array(b)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(R)
	w.stereo = true
	w.data = all
	w.save_to_wav(out)
	print("wrote %s, %.1f s" % [out, all.size() / 4 / R])
