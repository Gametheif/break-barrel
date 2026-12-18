extends "res://tools/gun_bake.gd"
## Audio area tool (not part of the game): builds the bullet hits and the bursting heads from recordings.
##   GODOT --headless --path . --script res://tools/hit_bake.gd -- bake SRC_DIR OUT_DIR [hit|hit_big|head]
##   GODOT --headless --path . --script res://tools/hit_bake.gd -- preview OUT.wav
## A hit is a tight slap on the instant, a punch for weight and something wet or bony behind it. Every take is
## made from different recordings, not one sound at many pitches. A head is one of the user's chosen
## recordings in front, with some weight under it and a little crunch; a few join a hard hit to another's wet tail.
## Layers: [file, gain, pitch, starts at (s), dies away over (s), highpass Hz (0 = none), starts in the file at (s; -1 = its onset)]

const HITS := [   # each its own character
	[["wet_towel_on_body-01", 0.9], ["hit02", 1.0, 1.05]],                                             # wet slap, deep punch
	[["hit21", 1.1], ["wet_towel_on_body-25", 0.5, 0.9]],                                              # dull, heavy thud
	[["impactsplat03", 1.0, 1.1, 0.0, 0.16], ["hit09", 0.7, 1.1]],                                     # wet smack
	[["impactcrunch03", 0.8, 1.15, 0.006, 0.1, 400.0], ["hit23", 1.0], ["wet_towel_on_body-23", 0.5]], # bone, dry crack
	[["hit19", 0.9, 1.15], ["impactsplat04", 0.8, 1.0, 0.01, 0.15]],                                   # meaty
	[["wet_towel_on_body-34", 1.0, 1.1], ["hit14", 0.9]],                                              # hard smack
	[["impactsplat01", 0.7, 1.0, 0.0, 0.13], ["hit34", 1.0]],                                          # squish
	[["impactcrunch01", 0.9, 0.9, 0.01, 0.12, 300.0], ["hit37", 1.0, 0.95]],                           # rib
	[["wet_towel_on_body-36", 0.9, 0.85], ["hit20", 1.0]],                                             # double slap (entry, then cloth)
	[["impactsplat06", 1.0, 0.72, 0.0, 0.15], ["hit29", 0.8, 1.2]],                                    # gut
	[["impactcrunch04", 1.0, 1.2, 0.004, 0.1], ["hit10", 0.9, 1.1], ["impactsplat08", 0.4, 1.2, 0.03, 0.1]],   # snap and spatter
	[["wet_towel_on_body-05", 1.0, 0.8], ["hit33", 0.9], ["impactsplat06", 0.35, 1.1, 0.02, 0.12]],    # thick, wet
	[["hit12", 1.0, 1.2], ["wet_towel_on_body-08", 0.7]],                                              # tight and sharp
	[["impactsplat05", 0.9, 0.95, 0.0, 0.2], ["hit35", 0.8, 1.1], ["impactcrunch02", 0.8, 1.0, 0.03, 0.1, 600.0]],  # wet with grit
]
## The snap on the very first instant of each hit (punches alone start softly): a different wet towel every time.
const SNAPS := [18, 19, 20, 21, 22, 27, 28, 30, 33, 37, 38, 40, 26, 12]
const BIG := [   # added under a hit when many pellets land at once
	[["hit02", 1.0, 0.72], ["impactsplat04", 0.5, 0.7, 0.02, 0.22]],
	[["hit35", 1.0, 0.75], ["wet_towel_on_body-34", 0.6, 0.6], ["impactcrunch04", 0.4, 0.8, 0.02, 0.15]],
	[["hit33", 1.0, 0.7], ["impactsplat05", 0.5, 0.7, 0.015, 0.25]],
	[["hit22", 1.0, 0.7], ["impactcrunch01", 0.4, 0.7, 0.02, 0.16], ["wet_towel_on_body-05", 0.5, 0.6]],
]
const HEADS := [
	# the user's picks, one in front of each
	[["headshot_2", 1.0], ["hit35", 0.3, 0.75, 0.0, 0.2]],
	[["headshot_pablobd", 1.0], ["impactcrunch03", 0.3, 0.8, 0.02, 0.2, 300.0]],
	[["platzender_kopf", 1.0], ["hit22", 0.6, 0.75, 0.0, 0.22]],
	[["headshot_1", 1.0], ["hit33", 0.35, 0.72, 0.0, 0.2], ["impactcrunch01", 0.22, 0.8, 0.03, 0.25, 300.0]],
	[["very_loud_splat", 1.0], ["hit02", 0.5, 0.7, 0.0, 0.22]],
	[["platzender_kopf_nachschlag", 1.0, 0.72, 0.02], ["impactcrunch04", 0.9, 0.9, 0.0, 0.12], ["hit21", 0.5, 0.65, 0.0, 0.25]],   # (the same burst as the third, with an after-blow: slower, cracked open first)
	[["skull_split_1", 1.0], ["impactsplat05", 0.25, 0.8, 0.05, 0.4]],
	[["skull_split_2", 1.0]],
	[["massive_hammer_hit", 1.0], ["impactsplat01", 0.3, 0.75, 0.04, 0.35], ["impactcrunch05", 0.3, 0.8, 0.02, 0.2, 300.0]],
	# a hard hit from one, the wet rest from another
	[["massive_hammer_hit", 0.9, 1.0, 0.0, 0.22], ["platzender_kopf", 0.85, 0.94, 0.045]],
	[["skull_split_1", 1.0, 0.95, 0.0, 0.2], ["very_loud_splat", 0.7, 0.88, 0.05]],
	[["headshot_pablobd", 1.0, 0.95, 0.0, 0.25], ["headshot_2", 0.8, 0.9, 0.05]],
]
## name: [takes, seconds, sub thump [Hz from, to, s, gain], loudness of the first 0.2 s (dB)]
const SETS := {
	"hit": [HITS, 0.4, [140.0, 62.0, 0.1, 0.35], -11.0],
	"hit_big": [BIG, 0.55, [105.0, 44.0, 0.22, 0.7], -10.0],
	"head": [HEADS, 1.4, [92.0, 36.0, 0.3, 0.45], -10.5],
}


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() >= 3 and a[0] == "bake":
		src = a[1]
		for s: String in SETS:
			if a.size() < 4 or a[3] == s:
				for k in (SETS[s][0] as Array).size():
					bake_set(s, k, a[2])
	elif a.size() >= 2 and a[0] == "preview":
		preview(a[1])
	quit()


func bake_set(name: String, take: int, out: String) -> void:
	var st: Array = SETS[name]
	var n := int(float(st[1]) * R)
	var ch: Array = []
	for c in 2:
		var o := silence(n)
		for l: Array in st[0][take]:
			var x := clip(str(l[0]), c, float(l[2]) if l.size() > 2 else 1.0, n, float(l[6]) if l.size() > 6 else -1.0)
			if l.size() > 5 and float(l[5]) > 0.0:
				x = highpass(x, float(l[5]))
			if l.size() > 4:
				for i in n:
					x[i] *= exp(-i / R / float(l[4]))
			add(o, x, float(l[1]), float(l[3]) if l.size() > 3 else 0.0)
		if name == "hit":
			var snap := highpass(clip("wet_towel_on_body-%02d" % SNAPS[take], c, 1.0, int(0.05 * R), -1.0), 1200.0)
			for i in snap.size():
				snap[i] *= exp(-i / R / 0.009)
			add(o, snap, 1.1, 0.0)
		add(o, _thump(float(st[2][0]), float(st[2][1]), float(st[2][2])), float(st[2][3]), 0.001)
		if name == "hit":   # the part that is heard through the player's own gun, which is mostly low
			add(o, highpass(o, 700.0), 0.9, 0.0)
		ch.append(highpass(o, 30.0))
	var drive := level(ch, float(st[3]), int(0.2 * R))
	save_at(out.path_join(name), "%s_%02d.wav" % [name, take + 1], ch[0], ch[1], 0.891, drive)


## Makes every take equally loud: driven into a soft ceiling until its first m samples reach the target (dB). Returns
## how hard that was.
func level(ch: Array, target: float, m: int) -> float:
	var lo := 0.2
	var hi := 12.0
	for step in 14:
		var d := sqrt(lo * hi)
		var p := 0.0
		for i in range(0, m, 3):
			p += pow(tanh(ch[0][i] * d), 2.0) + pow(tanh(ch[1][i] * d), 2.0)
		if _db(p / (2.0 * m / 3.0)) < target:
			lo = d
		else:
			hi = d
	for c in 2:
		var x: PackedFloat32Array = ch[c]
		var n := x.size()
		for i in n:
			var f := minf(i / 24.0, 1.0) * minf((n - 1 - i) / (R * 0.06), 1.0)
			x[i] = tanh(x[i] * lo) * f
		ch[c] = x
	return lo


## Like save(), but at a fixed level instead of peak-normalised, so the matched loudness stays matched.
func save_at(dir: String, name: String, l: PackedFloat32Array, r: PackedFloat32Array, g: float, drive: float) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var d := PackedByteArray()
	d.resize(l.size() * 4)
	for i in l.size():
		d.encode_s16(i * 4, int(l[i] * g * 32767.0))
		d.encode_s16(i * 4 + 2, int(r[i] * g * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(R)
	w.stereo = true
	w.data = d
	w.save_to_wav(dir.path_join(name))
	print("%-12s %s  drive %.1f" % [name.get_basename(), report(stats(w)), drive])


## A recording from its first instant (the silence before it is cut), peak 1.
func clip(file: String, channel: int, pitch: float, n: int, from: float) -> PackedFloat32Array:
	if not cache.has(file):
		var l := PackedFloat32Array()
		var r := PackedFloat32Array()
		var rate := 0.0
		var wav := src.path_join(file + ".wav")
		if FileAccess.file_exists(wav):
			var d: Array = load("res://tools/sample_prep.gd").decode(wav)
			l = d[0][0]
			r = d[0][d[0].size() - 1]
			rate = d[1]
		else:
			var st := AudioStreamMP3.load_from_file(src.path_join(file + ".mp3"))
			var pb := st.instantiate_playback()
			pb.start()
			rate = AudioServer.get_mix_rate()
			for v: Vector2 in pb.mix_audio(1.0, int(st.get_length() * rate)):
				l.append(v.x)
				r.append(v.y)
		var pk := 0.0001
		for i in l.size():
			pk = maxf(pk, maxf(absf(l[i]), absf(r[i])))
		var on := 0
		while on < l.size() - 1 and maxf(absf(l[on]), absf(r[on])) < pk * 0.2:
			on += 1
		cache[file] = [[l, r], rate, maxf(on / rate - 0.002, 0.0)]
	var e: Array = cache[file]
	return resample(e[0][channel], (float(e[2]) if from < 0.0 else from) * float(e[1]), float(e[1]) / R * pitch, n, 1e9)


# ---- are two takes really different sounds?

## A take's fingerprint: its level in 7 bands over 10 slices of time (dB, its own mean taken out), so neither
## loudness nor a little pitch makes two takes "different"; another recording does.
static func fingerprint(w: AudioStreamWAV, secs: float) -> PackedFloat32Array:
	var d := w.data
	var ch := 2 if w.stereo else 1
	var rate := float(w.mix_rate)
	var n := mini(int(secs * rate), d.size() / (2 * ch))
	var x := PackedFloat32Array()
	x.resize(n)
	for i in n:
		x[i] = d.decode_s16(i * 2 * ch) / 32768.0
	var out := PackedFloat32Array()
	var edges := [60.0, 150.0, 350.0, 800.0, 1800.0, 4000.0, 8000.0, 14000.0]
	for b in edges.size() - 1:
		var y := biquad(biquad(x, edges[b], true, rate), edges[b + 1], false, rate)
		for k in 10:
			out.append(maxf(_db(_power(y, n * k / 10, n * (k + 1) / 10) / (n / 10.0)), -70.0))
	var mean := 0.0
	for v in out:
		mean += v / out.size()
	for i in out.size():
		out[i] -= mean
	return out


## Mean difference of two fingerprints, dB.
static func unlike(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var s := 0.0
	for i in a.size():
		s += absf(a[i] - b[i])
	return s / a.size()


## All the hits, then all the heads, at the level the game plays them.
func preview(out: String) -> void:
	var sfx: Script = load("res://scripts/sfx.gd")
	var all := PackedByteArray()
	var list: Array = []
	for f: String in sorted_wavs("res://sounds/hit"):
		list.append([f, "hit", 0.35])
	list[-1][2] = 1.2
	for f: String in sorted_wavs("res://sounds/head"):
		list.append([f, "gore", 0.5])
	for e: Array in list:
		var d := load_wav(e[0]).data
		var g := float(sfx.SAMPLED[e[1]][1]) * db_to_linear(-4.0)
		for i in d.size() / 2:
			d.encode_s16(i * 2, int(d.decode_s16(i * 2) * g))
		print("%6.2f s  %s" % [all.size() / 4 / R, str(e[0]).get_file()])
		all.append_array(d)
		var gap := PackedByteArray()
		gap.resize(int(float(e[2]) * R) * 4)
		all.append_array(gap)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(R)
	w.stereo = true
	w.data = all
	w.save_to_wav(out)
	print("wrote %s, %.1f s" % [out, all.size() / 4 / R])
