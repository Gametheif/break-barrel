extends SceneTree
## Audio area tool (not part of the game): builds the player's gun sounds by layering raw recordings.
##   GODOT --headless --path . --script res://tools/gun_bake.gd -- bake SRC_DIR OUT_DIR [gun+gun]
##   GODOT --headless --path . --script res://tools/gun_bake.gd -- measure FOLDER...   (res:// or disk folders of WAVs)
##   GODOT --headless --path . --script res://tools/gun_bake.gd -- preview OUT.wav      (all guns in order, at game level)
## Every gun is: a sharp crack (a shotgun close up, high-passed), a body (shotguns at mid distance, pitched down),
## a big bolt-action rifle under it, a sub thump (a falling sine) and a tail (a rifle's echo, pitched down and
## compressed so it stays). Then some get their own thing on top: scrap metal, a splash, a match strike.
## The near recordings have hardly any low end; the weight is all in the mid-distance and rifle ones.
## SRC_DIR holds raw files under the names in SHOTS, hit_NN.ogg, and for the Kindling Coach wet_towel_on_body-08,
## 15, 17, 18, 23, 30, impactsplat01, 06 and ignition (.wav). See sounds/CREDITS.txt.

const R := 48000.0
const SHOTS := {   # file -> start of each shot, seconds
	"sg_cd_near": [0.464, 3.075], "sg_m12_near": [0.842, 7.445], "sg_mos_near": [1.697, 4.961], "sg_nova_near": [0.431, 3.465],
	"sg_cd_mid": [0.607, 4.118], "sg_m12_mid": [0.908, 7.058], "sg_mos_mid": [0.787, 4.575, 7.949], "sg_nova_mid": [0.695, 3.709],
	"r_tikka_near": [0.579, 5.667], "r_tikka_mid": [0.755, 5.377], "r_mosin_mid": [1.138, 6.105, 10.743],
	"r_1917_mid": [0.607, 5.972], "r_aris_mid": [0.360, 4.487],
}
## The guns. crack/body/rifle/tail: [file, pitch, gain]; sub: [start Hz, end Hz, seconds, gain].
## len: seconds. shape [bang, tail, fall]: the bang dies away with time constant `bang` s; under it a tail that
## starts at `tail` (1 = as loud as the bang) and falls 60 dB over `fall` s.
## snap [Hz, s]: the crack is cut below that and dies away that fast. ceiling: how hard the peaks are pushed into the soft
## ceiling at the end; more = denser and louder for the same peak. cut: nothing below this, Hz.
const GUNS := {
	"gun_quake": {"crack": ["sg_nova_near", 0.80, 1.0], "body": [["sg_nova_mid", 0.66, 0.9], ["sg_cd_mid", 0.62, 0.8, 0.018]],
		"rifle": [["r_tikka_near", 0.55, 1.0], ["r_mosin_mid", 0.50, 0.7, 0.03]], "tail": ["r_1917_mid", 0.50, 1.3],
		"sub": [[66.0, 27.0, 1.15, 1.25], [48.0, 25.0, 1.3, 0.8, 0.07]], "len": 3.0, "shape": [0.21, 0.50, 3.4], "drive": 1.7, "takes": 4},
	"gun_coach": {"crack": ["sg_cd_near", 0.88, 1.05], "body": [["sg_cd_mid", 0.80, 1.0], ["sg_mos_mid", 0.76, 0.85, 0.011]],
		"rifle": [["r_tikka_mid", 0.66, 0.8]], "tail": ["r_mosin_mid", 0.62, 1.3],
		"sub": [[78.0, 34.0, 0.62, 1.0]], "len": 2.2, "shape": [0.18, 0.42, 2.8], "drive": 1.6, "takes": 4},
	"gun_scrap": {"crack": ["sg_mos_near", 0.95, 0.9], "body": [["sg_nova_mid", 0.84, 1.0]],
		"rifle": [["r_aris_mid", 0.74, 0.7]], "tail": ["r_aris_mid", 0.66, 0.2],
		"sub": [[88.0, 40.0, 0.42, 0.85]], "len": 1.7, "shape": [0.13, 0.26, 1.9], "drive": 1.6, "takes": 4, "extra": "scrap", "extra_gain": 0.36},
	"gun_quad": {"crack": ["sg_m12_near", 0.95, 1.5], "snap": [600.0, 0.045], "body": [["sg_m12_mid", 0.90, 1.2], ["sg_nova_mid", 0.95, 0.9, 0.006]],
		"rifle": [["r_tikka_mid", 0.80, 0.6]], "tail": [],
		"sub": [[110.0, 54.0, 0.22, 0.56]], "len": 1.0, "shape": [0.075, 0.20, 1.2], "drive": 2.3, "ceiling": 2.0, "cut": 45.0, "takes": 5},
	"gun_oil": {"crack": ["sg_cd_near", 1.0, 0.8], "body": [["sg_cd_mid", 0.88, 1.0]],
		"rifle": [["r_tikka_mid", 0.80, 0.4]], "tail": [],
		"sub": [[92.0, 42.0, 0.28, 0.8]], "len": 1.1, "shape": [0.11, 0.17, 1.2], "drive": 1.5, "takes": 4, "extra": "splash", "extra_gain": 0.54},
	"gun_match": {"crack": ["sg_nova_near", 1.0, 0.9], "body": [["sg_mos_mid", 0.88, 1.0]],
		"rifle": [["r_tikka_mid", 0.80, 0.4]], "tail": [],
		"sub": [[92.0, 42.0, 0.28, 0.8]], "len": 1.4, "shape": [0.11, 0.17, 1.2], "drive": 1.5, "takes": 4, "extra": "strike", "extra_gain": 0.36},
}

var src := ""
var cache := {}
var rng := RandomNumberGenerator.new()


func _initialize() -> void:   # (not _init: the autoloads exist only by now)
	var a := OS.get_cmdline_user_args()
	if a.size() >= 3 and a[0] == "bake":
		src = a[1]
		for g: String in (a[3].split("+") if a.size() > 3 else PackedStringArray(GUNS.keys())):
			for k in int(GUNS[g].takes):
				bake(g, k, a[2])
	elif a.size() >= 2 and a[0] == "measure":
		for i in range(1, a.size()):
			for f in sorted_wavs(a[i]):
				print("%-14s %s" % [f.get_base_dir().get_file() + "/" + f.get_file().get_basename().right(2), report(stats(load_wav(f)))])
	elif a.size() >= 2 and a[0] == "preview":
		preview(a[1])
	quit()


# ---- building a shot

func bake(gun: String, take: int, out: String) -> void:
	var g: Dictionary = GUNS[gun]
	rng.seed = hash(gun) + take * 7919
	var n := int(float(g.len) * R)
	var ch: Array = []
	var extra: Array = []
	var snap: Array = g.get("snap", [900.0, 0.03])
	var ceiling: float = g.get("ceiling", 1.25)
	if g.has("extra"):   # [left, right]
		extra = call("_" + str(g.extra), n)
	var tw := rng.randf_range(-0.035, 0.035)   # each take a little higher or lower, and other layers a touch apart
	var shift := rng.randf_range(0.0, 0.004)
	var sub := silence(n)
	for s: Array in g.sub:
		add(sub, _thump(float(s[0]) * (1.0 + tw), float(s[1]) * (1.0 + tw), float(s[2])), float(s[3]), float(s[4]) if s.size() > 4 else 0.0)
	for c in 2:
		# the noise of the blast: body and rifle, squeezed so the quiet part after the bang comes up
		var b := silence(n)
		for l: Array in g.body:
			add(b, shot(l[0], take, c, float(l[1]) * (1.0 + tw), n), float(l[2]), (float(l[3]) if l.size() > 3 else 0.0) + shift)
		for l: Array in g.rifle:
			add(b, lowpass(shot(l[0], take + 1, c, float(l[1]) * (1.0 - tw), n), 4500.0), float(l[2]), (float(l[3]) if l.size() > 3 else 0.0) + shift * 0.5)
		b = squeeze(b, 0.16, 3.0, 0.004, 0.16)
		# the crack: only the first instant, only the highs
		var k := highpass(shot(g.crack[0], take, c, float(g.crack[1]) * (1.0 + tw), int(float(snap[1]) * 3.0 * R)), float(snap[0]))
		for i in k.size():
			k[i] *= exp(-i / R / float(snap[1]))
		# the sweetener pushes the blast's own highs down behind it, so it is heard over the bang
		if not extra.is_empty():
			var low := lowpass(b, 900.0)
			for i in n:
				var d := clampf((i / R - 0.05) / 0.08, 0.0, 1.0) * 0.6
				b[i] = lerpf(b[i], low[i], d)
		add(b, sub, 0.62, 0.002)
		b = highpass(b, float(g.get("cut", 24.0)))
		var drive: float = g.drive
		for i in n:   # saturation: density, and harmonics of the sub that small speakers can play
			var at := i / R
			var e := (1.0 - float(g.shape[1])) * exp(-at / float(g.shape[0])) + float(g.shape[1]) * exp(-6.9 * at / float(g.shape[2]))
			b[i] = tanh(b[i] * drive) * e
		# the echo rolling away, past the bang: squeezed hard so it stays, and then fading on its own
		var t: Array = g.tail
		if not t.is_empty():
			var tail := squeeze(lowpass(shot(t[0], take + 1, c, float(t[1]) * (1.0 + tw), n), 2000.0), 0.03, 5.0, 0.01, 0.35)
			for i in n:
				tail[i] *= minf(i / R / 0.12, 1.0) * exp(-6.9 * i / R / (float(g.shape[2]) * 1.5))
			add(b, tail, float(t[2]), 0.02)
		add(b, k, float(g.crack[2]), 0.0)   # on top of the saturation, so the snap stays sharp
		if not extra.is_empty():
			add(b, extra[c], float(g.extra_gain), 0.0)
		for i in n:   # a soft ceiling: the peaks of the crack give way a little, the rest comes up
			b[i] = tanh(b[i] * ceiling)
		var fade := int(0.12 * R)
		for i in fade:
			b[n - 1 - i] *= float(i) / fade
		for i in 24:   # (half a millisecond: no click, still instant)
			b[i] *= i / 24.0
		ch.append(b)
	save(out.path_join(gun), "%s_%d.wav" % [gun, take + 1], ch[0], ch[1])


## A falling sine with a fast start: the punch in the chest. The pitch falls quickly, then settles.
func _thump(f0: float, f1: float, secs: float) -> PackedFloat32Array:
	var o := silence(int(secs * R))
	var ph := 0.0
	for i in o.size():
		var t := i / R
		ph += TAU * (f1 + (f0 - f1) * exp(-t / (secs * 0.16))) / R
		var e := minf(t / 0.003, 1.0) * exp(-t / (secs * 0.36)) * minf((secs - t) / 0.03, 1.0)
		o[i] = tanh(sin(ph) * 1.6) * e
	return o


## Scrap metal: torn sheet, then bits of iron clattering and ringing. Struck pieces ring at several
## unrelated pitches at once (that is what makes metal sound like metal); real clacks from the hit pack among them.
func _scrap(n: int) -> Array:
	var l := silence(n)
	var r := silence(n)
	var tear := silence(int(0.3 * R))   # the rip: noise cut into ragged strips
	var gate := 0.0
	for i in tear.size():
		if i % 300 == 0:
			gate = rng.randf_range(0.0, 1.0) if rng.randf() < 0.75 else 0.1
		tear[i] = (rng.randf() * 2.0 - 1.0) * gate * exp(-i / R / 0.085)
	tear = highpass(lowpass(tear, 5200.0), 1700.0)
	add(l, tear, 0.9, 0.004)
	add(r, tear, 0.9, 0.006)
	for k in 34:
		var t := 0.012 + pow(rng.randf(), 2.2) * 0.62   # dense at first, then stragglers
		var size := rng.randf()
		var ring := silence(int(lerpf(0.07, 0.34, size) * R))
		var f0 := lerpf(2500.0, 620.0, size) * rng.randf_range(0.85, 1.2)
		for m: float in [1.0, 1.48, 2.11, 2.63, 3.47, 4.29]:
			var f := f0 * m * rng.randf_range(0.97, 1.03)
			if f > 9500.0:
				continue
			var tau := lerpf(0.014, 0.07, size) / (0.6 + 0.4 * m) * rng.randf_range(0.7, 1.4)
			var amp := rng.randf_range(0.3, 1.0) / sqrt(m)
			var ph := rng.randf() * TAU
			for i in ring.size():
				var tt := i / R
				ring[i] += sin(ph + TAU * f * tt) * exp(-tt / tau) * amp * 0.3
		for i in mini(120, ring.size()):   # the tick of the hit
			ring[i] += (rng.randf() * 2.0 - 1.0) * (1.0 - i / 120.0) * 0.5
		var g := rng.randf_range(0.35, 1.0) * lerpf(1.0, 0.3, t / 0.63)
		var pan := rng.randf()
		add(l, ring, g * sqrt(1.0 - pan), t)
		add(r, ring, g * sqrt(pan), t)
	for k in 7:
		var h := hit([1, 3, 4, 9, 10, 11, 12][k], rng.randf_range(0.7, 1.25))
		var t := 0.03 + pow(rng.randf(), 1.5) * 0.4
		var pan := rng.randf()
		add(l, h, 1.3 * sqrt(1.0 - pan), t)
		add(r, h, 1.3 * sqrt(pan), t)
	for i in n:
		l[i] = tanh(l[i] * 1.5)
		r[i] = tanh(r[i] * 1.5)
	return [highpass(l, 500.0), highpass(r, 500.0)]


## Each take of the oil throws it differently: [spray from Hz, to Hz, level, dies away over (s), between slaps (s),
## slaps' pitch, slaps' level, squish's level].
const SLOSH := [
	[1900.0, 8500.0, 2.1, 0.07, 0.018, 1.0, 1.0, 0.9],    # even
	[3200.0, 12000.0, 2.6, 0.05, 0.010, 1.35, 0.8, 0.5],  # thin, sharp, quickest
	[1300.0, 5500.0, 1.9, 0.08, 0.026, 0.75, 1.3, 1.3],   # heavy, thick
	[2300.0, 10000.0, 1.7, 0.06, 0.038, 1.1, 1.5, 0.6],   # ragged: the slaps just apart
]
var sloshes := 0


## Oil thrown out of the barrel: one fast, harsh slap of liquid, over in a third of a second. Only noise and the hard
## first instant of wet slaps, never anything that bubbles or has a pitch (no drops, no water poured: the user heard
## a toy water gun in that).
func _splash(n: int) -> Array:
	var slaps := ["wet_towel_on_body-23", "wet_towel_on_body-17", "wet_towel_on_body-08", "wet_towel_on_body-15",
		"wet_towel_on_body-18", "wet_towel_on_body-30"]
	var wet := ["impactsplat01", "impactsplat06"]
	var z: Array = SLOSH[sloshes % SLOSH.size()]
	var first := sloshes * 2 + int(sloshes >= 3)
	sloshes += 1
	var picks: Array = []   # [file, pitch, gain, at, dies away over, highpass]: the same on both sides
	for k in 3:   # three slaps almost on top of each other: a sheet of liquid, not one clap
		picks.append([slaps[(first + k * 2 + int(k == 2)) % slaps.size()], rng.randf_range(0.93, 1.07) * float(z[5]), [1.0, 0.85, 0.7][k] * float(z[6]),
			0.004 + k * rng.randf_range(0.9, 1.1) * float(z[4]), 0.05, 500.0])
	picks.append([wet[sloshes % 2], rng.randf_range(1.05, 1.3), float(z[7]), 0.01, 0.055, 900.0])
	var fall := float(z[3])
	var patter: Array = []   # at most a few dry drops landing after it: ticks, no tone
	for k in rng.randi_range(2, 4):
		patter.append([rng.randf_range(0.24, 0.42), rng.randf_range(0.1, 0.2)])
	var out: Array = []
	for c in 2:
		var o := silence(n)
		var x := silence(int(0.42 * R))   # the spray: wide hiss torn into fine grains
		var grain := 0.0
		for i in x.size():
			var t := i / R
			if rng.randf() < 0.03:
				grain = rng.randf_range(0.3, 1.0)
			grain *= 0.996
			x[i] = (rng.randf() * 2.0 - 1.0) * (0.35 + grain) * minf(t / 0.012, 1.0) * exp(-maxf(t - 0.055, 0.0) / fall)
		add(o, highpass(lowpass(x, float(z[1])), float(z[0])), float(z[2]), 0.005)
		for q: Array in picks:
			var y := highpass(onset(str(q[0]), c, float(q[1]), int(0.3 * R)), float(q[5]))
			for i in y.size():
				y[i] *= exp(-i / R / float(q[4]))
			add(o, y, float(q[2]), float(q[3]))
		for q: Array in patter:
			var tick := silence(int(0.006 * R))
			for i in tick.size():
				tick[i] = (rng.randf() * 2.0 - 1.0) * exp(-i / R / 0.0015)
			add(o, highpass(tick, 2500.0), float(q[1]), float(q[0]))
		for i in n:
			o[i] = tanh(o[i] * 1.3)
		out.append(o)
	return out


## A match: the head dragged over the striker (gritty, rising), a tiny gap, then it catches: a hiss that blooms,
## sputters and settles. It starts just after the bang, when there is room for it.
func _strike(n: int) -> Array:
	var out: Array = []
	var at := 0.1 + rng.randf_range(-0.01, 0.012)
	var drag := rng.randf_range(0.14, 0.18)
	var s := silence(int(drag * R))
	var grit := 0.0
	for i in s.size():
		if rng.randf() < 0.022:   # grains of the striker
			grit = rng.randf_range(0.5, 1.0)
		grit *= 0.992
		var p := float(i) / s.size()
		s[i] = (rng.randf() * 2.0 - 1.0) * (0.12 + grit) * (0.45 + 0.75 * p) * minf(p / 0.06, 1.0) * minf((1.0 - p) / 0.05, 1.0)
	s = highpass(lowpass(s, 8500.0), 2600.0)
	for c in 2:
		var o := silence(n)
		add(o, s, 3.4, at + c * 0.0003)
		var fl := silence(int(0.95 * R))
		var sput := 1.0
		var to := 1.0
		for i in fl.size():
			var t := i / R
			if i % 700 == 0:
				to = rng.randf_range(0.45, 1.15)
			sput += (to - sput) * 0.004
			var e := minf(t / 0.035, 1.0) * (0.75 * exp(-t / 0.11) + 0.4 * exp(-t / 0.32))
			fl[i] = (rng.randf() * 2.0 - 1.0) * e * sput
			if rng.randf() < 0.0005:   # a spit of the burning head
				fl[i] += rng.randf_range(-1.0, 1.0) * 1.6 * e
		add(o, highpass(lowpass(fl, 6500.0), 900.0), 0.9, at + drag + 0.012)
		add(o, highpass(raw("ignition", c, 1.45, int(0.85 * R)), 300.0), 1.0, at + drag - 0.02)   # a real flare catching
		for i in n:
			o[i] = tanh(o[i] * 1.2)
		out.append(o)
	return out


# ---- pieces

func silence(n: int) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(n)
	return o


## Adds x into o (o is changed in place: packed arrays are passed by reference to functions).
func add(o: PackedFloat32Array, x: PackedFloat32Array, gain: float, at: float) -> void:
	var s := int(at * R)
	for i in mini(x.size(), o.size() - s):
		o[s + i] += x[i] * gain


## One raw shot from its first instant, at another pitch (and so longer or shorter), peak 1.
func shot(file: String, take: int, channel: int, pitch: float, n: int) -> PackedFloat32Array:
	if not cache.has(file):
		cache[file] = load("res://tools/sample_prep.gd").decode(src.path_join(file + ".wav"))
	var d: Array = cache[file]
	var x: PackedFloat32Array = d[0][mini(channel, d[0].size() - 1)]
	var at: Array = SHOTS[file]
	var start: float = float(at[take % at.size()]) - 0.0005
	return resample(x, start * float(d[1]), float(d[1]) / R * pitch, n, 3.2 * float(d[1]))


## A whole recording from its start, peak 1.
func raw(file: String, channel: int, pitch: float, n: int) -> PackedFloat32Array:
	if not cache.has(file):
		cache[file] = load("res://tools/sample_prep.gd").decode(src.path_join(file + ".wav"))
	var d: Array = cache[file]
	return resample(d[0][mini(channel, d[0].size() - 1)], 0.0, float(d[1]) / R * pitch, n, 1e9)


## A recording from its first loud instant, peak 1.
func onset(file: String, channel: int, pitch: float, n: int) -> PackedFloat32Array:
	raw(file, 0, 1.0, 1)   # (into the cache)
	var d: Array = cache[file]
	var x: PackedFloat32Array = d[0][mini(channel, d[0].size() - 1)]
	var pk := 0.0
	for v in x:
		pk = maxf(pk, absf(v))
	var on := 0
	while absf(x[on]) < pk * 0.25:
		on += 1
	return resample(x, maxf(on - 0.001 * float(d[1]), 0.0), float(d[1]) / R * pitch, n, 1e9)


func hit(k: int, pitch: float) -> PackedFloat32Array:
	var st := AudioStreamOggVorbis.load_from_file(src.path_join("hit_%02d.ogg" % k))
	var pb := st.instantiate_playback()
	pb.start()
	var rate := AudioServer.get_mix_rate()
	var fr := pb.mix_audio(1.0, int(st.get_length() * rate))
	var x := silence(fr.size())
	for i in fr.size():
		x[i] = (fr[i].x + fr[i].y) * 0.5
	return resample(x, 0.0, rate / R * pitch, int(x.size() * R / rate / pitch), x.size())


func resample(x: PackedFloat32Array, from: float, step: float, n: int, most: float) -> PackedFloat32Array:
	var o := silence(n)
	var pk := 0.0001
	for i in n:
		var p := from + i * step
		var j := int(p)
		if i * step > most or j + 1 >= x.size():
			break
		o[i] = lerpf(x[j], x[j + 1], p - j)
		pk = maxf(pk, absf(o[i]))
	for i in n:
		o[i] /= pk
	return o


## Compressor: above `thr` the level is squeezed by `ratio`, and the whole is turned up to make up for it.
func squeeze(x: PackedFloat32Array, thr: float, ratio: float, attack: float, release: float) -> PackedFloat32Array:
	var o := silence(x.size())
	var lev := 0.0
	var ka := 1.0 - exp(-1.0 / (attack * R))
	var kr := 1.0 - exp(-1.0 / (release * R))
	var up := pow(1.0 / thr, (1.0 - 1.0 / ratio) * 0.6)
	for i in x.size():
		var a := absf(x[i])
		lev += (a - lev) * (ka if a > lev else kr)
		o[i] = x[i] * up * (pow(thr / lev, 1.0 - 1.0 / ratio) if lev > thr else 1.0)
	return o


static func lowpass(x: PackedFloat32Array, f: float) -> PackedFloat32Array:
	return biquad(x, f, false)


static func highpass(x: PackedFloat32Array, f: float) -> PackedFloat32Array:
	return biquad(x, f, true)


static func biquad(x: PackedFloat32Array, f: float, high: bool, rate := R) -> PackedFloat32Array:
	var w := TAU * f / rate
	var al := sin(w) / (2.0 * 0.7071)
	var c := cos(w)
	var a0 := 1.0 + al
	var b1 := (-(1.0 + c) if high else 1.0 - c) / a0
	var b0 := absf(b1) * 0.5
	var a1 := -2.0 * c / a0
	var a2 := (1.0 - al) / a0
	var o := PackedFloat32Array()
	o.resize(x.size())
	var z1 := 0.0
	var z2 := 0.0
	for i in x.size():
		var v := x[i]
		var y := b0 * v + z1
		z1 = b1 * v - a1 * y + z2
		z2 = b0 * v - a2 * y
		o[i] = y
	return o


func save(dir: String, name: String, l: PackedFloat32Array, r: PackedFloat32Array) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var pk := 0.0001
	for i in l.size():
		pk = maxf(pk, maxf(absf(l[i]), absf(r[i])))
	var g := 0.891 / pk * 32767.0   # -1 dBFS
	var d := PackedByteArray()
	d.resize(l.size() * 4)
	for i in l.size():
		d.encode_s16(i * 4, int(l[i] * g))
		d.encode_s16(i * 4 + 2, int(r[i] * g))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(R)
	w.stereo = true
	w.data = d
	w.save_to_wav(dir.path_join(name))
	var f := dir.path_join(name)
	print("%-12s %s" % [name.get_basename(), report(stats(load_wav(f)))])


# ---- measuring (tests/areas/audio.gd uses these too)

static func sorted_wavs(dir: String) -> Array:
	var out: Array = []
	for f in ResourceLoader.list_directory(dir) if dir.begins_with("res://") else DirAccess.get_files_at(dir):
		if f.ends_with(".wav"):
			out.append(dir.path_join(f))
	out.sort()
	return out


static func load_wav(f: String) -> AudioStreamWAV:
	return AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(f))


## What a take measures at full volume (dB; energies are summed over the whole sound, so length counts):
## low = energy under 120 Hz, mid = 120-1500 Hz, high = 1.5-6 kHz, late = 1.5-6 kHz from 0.12 to 0.5 s only,
## length = until it stays under -40 dBFS (in 50 ms steps), peak = largest sample (1 = full scale).
static func stats(w: AudioStreamWAV) -> Dictionary:
	var d := w.data
	var ch := 2 if w.stereo else 1
	var n := d.size() / (2 * ch)
	var rate := float(w.mix_rate)
	var x := PackedFloat32Array()
	x.resize(n)
	var pk := 0.0
	for i in n:
		var a := d.decode_s16(i * 2 * ch) / 32768.0
		var b := d.decode_s16(i * 2 * ch + 2 * (ch - 1)) / 32768.0
		pk = maxf(pk, maxf(absf(a), absf(b)))
		x[i] = (a + b) * 0.5
	var low := biquad(biquad(x, 120.0, false, rate), 120.0, false, rate)
	var mid := biquad(biquad(x, 120.0, true, rate), 1500.0, false, rate)
	var high := biquad(biquad(x, 1500.0, true, rate), 6000.0, false, rate)
	var win := int(rate * 0.05)
	var env: Array[float] = []
	for s in range(0, n - win + 1, win):
		env.append(_power(x, s, s + win) / win)
	var length := 0.0
	for k in env.size():
		if env[k] > 0.0001:
			length = (k + 1) * 0.05
	return {"low": _db(_power(low, 0, n) / rate), "mid": _db(_power(mid, 0, n) / rate), "high": _db(_power(high, 0, n) / rate),
		"late": _db(_power(high, int(0.12 * rate), int(0.5 * rate)) / rate), "length": length, "peak": pk}


## How a splash sounds, dB. "spray": level of 2-8 kHz from 0.03 to 0.2 s, the slap itself. "gurgle": energy from 300 to
## 2500 Hz after 0.3 s, where bubbles, drips and poured water go on. "lasts": until 1.5-8 kHz stays under -45 dBFS, s.
static func splash_stats(w: AudioStreamWAV) -> Dictionary:
	var d := w.data
	var ch := 2 if w.stereo else 1
	var rate := float(w.mix_rate)
	var x := PackedFloat32Array()
	x.resize(d.size() / (2 * ch))
	for i in x.size():
		x[i] = d.decode_s16(i * 2 * ch) / 32768.0
	var water := biquad(biquad(x, 2500.0, false, rate), 300.0, true, rate)
	var sp := biquad(biquad(x, 2000.0, true, rate), 8000.0, false, rate)
	var h := biquad(biquad(x, 1500.0, true, rate), 8000.0, false, rate)
	var lasts := 0.0
	var step := int(rate * 0.02)
	for s in range(0, h.size() - step, step):
		if _db(_power(h, s, s + step) / step) > -45.0:
			lasts = (s + step) / rate
	return {"spray": _db(_power(sp, int(0.03 * rate), int(0.2 * rate)) / (0.17 * rate)),
		"gurgle": _db(_power(water, int(0.3 * rate), water.size()) / rate), "lasts": lasts}


static func _power(x: PackedFloat32Array, a: int, b: int) -> float:
	var s := 0.0
	for i in range(a, mini(b, x.size())):
		s += x[i] * x[i]
	return s


static func _db(p: float) -> float:
	return 10.0 * log(p + 1e-12) / log(10.0)


static func report(s: Dictionary) -> String:
	return "low %6.1f  mid %6.1f  high %6.1f  late high %6.1f dB   length %.2f s  peak %.3f" % [s.low, s.mid, s.high, s.late, s.length, s.peak]


## Two shots of every gun, heaviest first, at the level the game plays them.
func preview(out: String) -> void:
	var sfx: Script = load("res://scripts/sfx.gd")
	var all := PackedByteArray()
	var gap := PackedByteArray()
	gap.resize(int(0.9 * R) * 4)
	for name in ["quake", "double", "fireball", "quad", "spray", "match"]:
		var s: Array = sfx.SAMPLED[name]
		var files := sorted_wavs("res://sounds/" + str(s[0]))
		for k in 2:
			var d := load_wav(files[k]).data
			var g := float(s[1]) * db_to_linear(-4.0)
			for i in d.size() / 2:
				d.encode_s16(i * 2, int(d.decode_s16(i * 2) * g))
			print("%6.2f s  %s" % [all.size() / 4 / R, name])
			all.append_array(d)
			all.append_array(gap)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(R)
	w.stereo = true
	w.data = all
	w.save_to_wav(out)
	print("wrote %s, %.1f s" % [out, all.size() / 4 / R])
