extends SceneTree
## Audio area tool (not part of the game): analyses and cuts downloaded recordings into game-ready takes.
##   GODOT --headless --script res://tools/sample_prep.gd -- analyse FILE...
##       prints format, length, peak and the loud segments (split at silences) of each WAV
##   GODOT --headless --script res://tools/sample_prep.gd -- cut SRC OUT START END [MONO=0|1] [FADE_MS=40]
##       writes OUT: the part START..END s of SRC, 16-bit, peak-normalised to -1 dBFS, short fade in, fade out


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.is_empty():
		quit()
		return
	if a[0] == "analyse":
		for i in range(1, a.size()):
			analyse(a[i])
	elif a[0] == "cut":
		cut(a[1], a[2], float(a[3]), float(a[4]), a.size() > 5 and a[5] == "1", float(a[6]) if a.size() > 6 else 40.0)
	elif a[0] == "batch":   # a list file, one cut per line: SRC|OUT|START|END|MONO|FADE_MS  (# comments)
		for line in FileAccess.get_file_as_string(a[1]).split("\n"):
			var p := line.strip_edges().split("|")
			if p.size() >= 4 and not line.begins_with("#"):
				cut(p[0], p[1], float(p[2]), float(p[3]), p.size() > 4 and p[4] == "1", float(p[5]) if p.size() > 5 else 40.0)
	elif a[0] == "ogg":   # lengths of OGG files
		for i in range(1, a.size()):
			var o := AudioStreamOggVorbis.load_from_file(a[i])
			print("OGG %s %.2f s" % [a[i].get_file(), o.get_length() if o else -1.0])
	quit()


## -> [frames as PackedFloat32Array per channel, rate]
static func decode(path: String) -> Array:
	var w := AudioStreamWAV.load_from_file(path)
	if w == null:
		return []
	var ch := 2 if w.stereo else 1
	var d := w.data
	# (filled as locals: a packed array put in an Array is a copy, writes to it would be lost)
	var l := PackedFloat32Array()
	var r := PackedFloat32Array()
	var bps := 2 if w.format == AudioStreamWAV.FORMAT_16_BITS else 1
	if w.format != AudioStreamWAV.FORMAT_16_BITS and w.format != AudioStreamWAV.FORMAT_8_BITS:
		push_error("unsupported format %d in %s" % [w.format, path])
		return []
	var n := d.size() / (bps * ch)
	l.resize(n)
	if ch == 2:
		r.resize(n)
	for i in n:
		for c in ch:
			var v := d.decode_s16((i * ch + c) * 2) / 32768.0 if bps == 2 else d.decode_s8(i * ch + c) / 128.0
			if c == 0:
				l[i] = v
			else:
				r[i] = v
	return [[l, r] if ch == 2 else [l], w.mix_rate]


func analyse(path: String) -> void:
	var r := decode(path)
	if r.is_empty():
		print("FILE %s: cannot decode" % path)
		return
	var chans: Array = r[0]
	var rate: int = r[1]
	var x: PackedFloat32Array = chans[0]
	var n := x.size()
	var peak := 0.0
	for c in chans:
		for v in (c as PackedFloat32Array):
			peak = maxf(peak, absf(v))
	# 10 ms windows of RMS (all channels)
	var win := rate / 100
	var env := PackedFloat32Array()
	for s in range(0, n, win):
		var acc := 0.0
		for c in chans:
			var cc: PackedFloat32Array = c
			for i in range(s, mini(s + win, n)):
				acc += cc[i] * cc[i]
		env.append(sqrt(acc / (win * chans.size())))
	var thr := peak * 0.02   # -34 dB below peak
	var segs := []
	var on := -1
	var quiet := 0
	for k in env.size():
		if env[k] > thr:
			if on < 0:
				on = k
			quiet = 0
		elif on >= 0:
			quiet += 1
			if quiet >= 25:   # 250 ms of quiet ends a segment
				segs.append([on, k - quiet + 1])
				on = -1
				quiet = 0
	if on >= 0:
		segs.append([on, env.size()])
	var desc := []
	for sg: Array in segs:
		var m := 0.0
		for k in range(sg[0], sg[1]):
			m = maxf(m, env[k])
		desc.append("%.2f-%.2f(%ddB)" % [sg[0] * 0.01, sg[1] * 0.01, roundi(linear_to_db(m / maxf(peak, 0.0001)))])
	print("FILE %s | %d Hz %d ch %.2f s peak %.2f | %d segs: %s" % [path.get_file(), rate, chans.size(), float(n) / rate, peak, segs.size(), " ".join(desc)])


func cut(src: String, out: String, t0: float, t1: float, mono: bool, fade_ms: float) -> void:
	var r := decode(src)
	var chans: Array = r[0]
	var rate: int = r[1]
	var a := clampi(int(t0 * rate), 0, (chans[0] as PackedFloat32Array).size())
	var b := clampi(int(t1 * rate), a, (chans[0] as PackedFloat32Array).size())
	var outc: Array = []
	if mono and chans.size() > 1:
		var m := PackedFloat32Array()
		m.resize(b - a)
		for i in b - a:
			var s := 0.0
			for c in chans:
				s += (c as PackedFloat32Array)[a + i]
			m[i] = s / chans.size()
		outc.append(m)
	else:
		for c in chans:
			outc.append((c as PackedFloat32Array).slice(a, b))
	if rate > 50000:   # 96 kHz recordings: halve (average pairs, a gentle low-pass) to keep the files small
		for c in outc.size():
			var src_c: PackedFloat32Array = outc[c]
			var h := PackedFloat32Array()
			h.resize(src_c.size() / 2)
			for i in h.size():
				h[i] = 0.5 * (src_c[i * 2] + src_c[i * 2 + 1])
			outc[c] = h
		rate /= 2
	var n: int = (outc[0] as PackedFloat32Array).size()
	var peak := 0.0001
	for c in outc:
		for v in (c as PackedFloat32Array):
			peak = maxf(peak, absf(v))
	var g := db_to_linear(-1.0) / peak
	var fi := int(0.002 * rate)
	var fo := int(fade_ms / 1000.0 * rate)
	var ch := outc.size()
	var bytes := PackedByteArray()
	bytes.resize(n * ch * 2)
	for i in n:
		var e := minf(1.0, float(i) / maxf(fi, 1)) * minf(1.0, float(n - 1 - i) / maxf(fo, 1))
		for c in ch:
			bytes.encode_s16((i * ch + c) * 2, int(clampf((outc[c] as PackedFloat32Array)[i] * g * e, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = ch == 2
	w.data = bytes
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	w.save_to_wav(out)
	print("CUT %s %.2f-%.2f -> %s (%.2f s, %d ch, gain %.1f dB)" % [src.get_file(), t0, t1, out, float(n) / rate, ch, linear_to_db(g)])
