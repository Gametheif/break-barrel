extends SceneTree
## World area tool (not part of the game): draws the dirt on the window glass, textures/glass_dirt.webp.
##   GODOT --headless --path . --script res://tools/glass_bake.gd [-- preview.png]   (then --import)
## One tile is Glass.DIRT_SIZE (2.4 m) across, about 50 panes' worth, and repeats without a seam; every pane shows
## its own part of it. Red: smudges (rag wipes, fingers, haze). Green: hairline scratches. Blue: dust, dried drops, runs.

const N := 2048
const PPM := N / 2.4   # pixels per metre

var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	rng.seed = 1874
	var red := _field()
	var green := _field()
	var blue := _field()
	_haze(red, blue)
	for k in 120:
		_wipe(red, green)
	for k in 75:
		_fingers(red)
	for k in 45:
		_smear(red)
	for k in 800:
		_scratch(green, _any(), rng.randf() * TAU, rng.randf_range(0.01, 0.07), pow(rng.randf(), 2.5) * 0.65 + 0.12)
	for k in 45:   # a few long deep ones
		_scratch(green, _any(), rng.randf() * TAU, rng.randf_range(0.08, 0.22), rng.randf_range(0.5, 1.0))
	for k in 260:
		_drop(blue)
	for k in 70:
		_run(blue)
	for k in 5000:
		var c := _any()
		_dot(blue, c, rng.randf_range(0.5, 1.5), rng.randf_range(0.15, 0.7))
	var d := PackedByteArray()
	d.resize(N * N * 3)
	for i in N * N:
		d[i * 3] = int(clampf(red[i], 0.0, 1.0) * 255.0)
		d[i * 3 + 1] = int(clampf(green[i], 0.0, 1.0) * 255.0)
		d[i * 3 + 2] = int(clampf(blue[i], 0.0, 1.0) * 255.0)
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RGB8, d)
	img.save_webp("res://textures/glass_dirt.webp", true, 0.92)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		img.save_png(a[0])
	var m := [0.0, 0.0, 0.0]
	for i in range(0, N * N, 7):
		for c in 3:
			m[c] += d[i * 3 + c] / 255.0 / (N * N / 7.0)
	print("GLASS DIRT mean smudge %.3f scratch %.3f dust %.3f" % m)
	quit()


func _field() -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(N * N)
	return o


func _any() -> Vector2:
	return Vector2(rng.randf(), rng.randf()) * N


## Lays `a` over what is there (never past 1), wrapping round the edges.
func _put(f: PackedFloat32Array, x: int, y: int, a: float) -> void:
	var i := posmod(y, N) * N + posmod(x, N)
	f[i] = 1.0 - (1.0 - f[i]) * (1.0 - clampf(a, 0.0, 1.0))


func _dot(f: PackedFloat32Array, c: Vector2, r: float, a: float) -> void:
	var k := ceili(r) + 1
	for y in range(-k, k + 1):
		for x in range(-k, k + 1):
			var p := Vector2(floorf(c.x) + x, floorf(c.y) + y)
			var v := clampf(r + 0.5 - p.distance_to(c), 0.0, 1.0)
			if v > 0.0:
				_put(f, int(p.x), int(p.y), a * v)


func _noise(freq: float, oct: int, s: int) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.seed = s
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = oct
	var img := n.get_seamless_image(N, N)
	img.convert(Image.FORMAT_L8)
	return img.get_data()


## Uneven greasy film and settled dust, in soft patches.
func _haze(red: PackedFloat32Array, blue: PackedFloat32Array) -> void:
	var a := _noise(0.004, 4, 3)
	var b := _noise(0.02, 4, 8)
	var c := _noise(0.0025, 3, 21)
	for i in N * N:
		var p := smoothstep(0.42, 0.85, a[i] / 255.0)
		red[i] = p * (0.12 + 0.3 * b[i] / 255.0)
		blue[i] = smoothstep(0.4, 0.9, c[i] / 255.0) * 0.22 * (0.5 + b[i] / 255.0)


## A rag dragged in an arc: fine parallel streaks, fading in and out, and now and then grit in it that scratches.
func _wipe(red: PackedFloat32Array, green: PackedFloat32Array) -> void:
	var w := int(rng.randf_range(0.025, 0.06) * PPM)
	var length := int(rng.randf_range(0.12, 0.38) * PPM)
	var r := rng.randf_range(0.12, 0.5) * PPM * (1.0 if rng.randf() < 0.5 else -1.0)
	var c := _any()
	var a0 := rng.randf() * TAU
	var gain := rng.randf_range(0.12, 0.42)
	var lanes := PackedFloat32Array()   # each thread of the rag leaves more or less
	var v := rng.randf()
	for k in w * 2:
		v = lerpf(v, rng.randf(), 0.45)
		lanes.append(pow(v, 1.8) * 1.7)
	var wob := rng.randf() * 10.0
	for s in length * 2:
		var t := s / (length * 2.0)
		var ang := a0 + s * 0.5 / r
		var e := smoothstep(0.0, 0.12, t) * smoothstep(1.0, 0.45, t) * (0.75 + 0.25 * sin(t * 17.0 + wob))
		var dir := Vector2(cos(ang), sin(ang))
		for k in w * 2:
			var u := k / (w * 2.0)
			var edge := smoothstep(0.0, 0.18, u) * smoothstep(1.0, 0.82, u)
			var p := c + dir * (absf(r) + (k - w) * 0.5)
			_put(red, int(p.x), int(p.y), gain * 0.28 * e * edge * lanes[k])   # (half steps: each pixel is laid about four times)
	if rng.randf() < 0.45:
		for k in rng.randi_range(3, 8):
			var ang2 := a0 + rng.randf_range(0.0, 0.5) * length / r
			var p2 := c + Vector2(cos(ang2), sin(ang2)) * (absf(r) + rng.randf_range(-0.4, 0.4) * w)
			_scratch(green, p2, ang2 + PI / 2.0 * signf(r), rng.randf_range(0.02, 0.09), rng.randf_range(0.15, 0.5), 1.0 / absf(r) * signf(r))


## Two to four fingertips: ovals that are greasier at the rim, crossed by blurred ridges.
func _fingers(red: PackedFloat32Array) -> void:
	var c := _any()
	var ang := rng.randf_range(-0.6, 0.6)
	var gain := rng.randf_range(0.3, 0.75)
	for k in rng.randi_range(1, 4):
		var rx := rng.randf_range(0.0055, 0.0075) * PPM
		var ry := rx * rng.randf_range(1.25, 1.6)
		var at := c + Vector2((k - 1) * 0.019 * PPM, -absf(1.3 - k) * -0.006 * PPM + rng.randf_range(-3, 3)).rotated(ang)
		var tilt := ang + (k - 1.5) * 0.12
		var ph := rng.randf() * 9.0
		for y in range(-12, 13):
			for x in range(-12, 13):
				var q := Vector2(x, y).rotated(-tilt)
				var d := Vector2(q.x / rx, q.y / ry).length()
				if d < 1.15:
					var ridge := 0.62 + 0.38 * sin(Vector2(q.x, q.y + ry * 0.5).length() * 2.3 + ph)
					_put(red, int(at.x) + x, int(at.y) + y, gain * ridge * smoothstep(1.15, 0.85, d) * (0.6 + 0.4 * d) * rng.randf_range(0.8, 1.0))


## Fingers dragged over the glass: one to three soft tracks that run dry.
func _smear(red: PackedFloat32Array) -> void:
	var c := _any()
	var ang := rng.randf() * TAU
	var dir := Vector2.from_angle(ang)
	var side := dir.orthogonal()
	var length := rng.randf_range(0.03, 0.11) * PPM
	var bend := rng.randf_range(-0.25, 0.25)
	for k in rng.randi_range(1, 3):
		var w := rng.randf_range(0.004, 0.007) * PPM
		var gain := rng.randf_range(0.12, 0.3)
		var o := c + side * k * 0.018 * PPM
		for s in int(length):
			var t := s / length
			var p := o + dir * s + side * bend * t * t * length
			for j in range(-ceili(w), ceili(w) + 1):
				var q := p + side * j
				_put(red, int(q.x), int(q.y), gain * (1.0 - t) * smoothstep(w, w * 0.5, absf(j)) * (0.7 + 0.3 * sin(j * 1.9 + k)))


## A hairline: a little bent, thinning out at both ends, skipping here and there.
func _scratch(green: PackedFloat32Array, at: Vector2, ang: float, metres: float, gain: float, bend := 0.0) -> void:
	var length := metres * PPM
	if bend == 0.0:
		bend = rng.randf_range(-1.0, 1.0) * 0.5 / length
	var p := at
	var skip := 1.0
	var s := 0.0
	while s < length:
		var t := s / length
		if rng.randf() < 0.04:
			skip = rng.randf_range(0.25, 1.0)
		var a := gain * skip * smoothstep(0.0, 0.15, t) * smoothstep(1.0, 0.7, t)
		var f := p.floor()
		var r := p - f   # spread over the four pixels it passes between, so it has no steps
		for o: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			_put(green, int(f.x + o.x), int(f.y + o.y), a * 0.6 * absf(1.0 - o.x - r.x) * absf(1.0 - o.y - r.y))
		p += Vector2.from_angle(ang) * 0.6
		ang += bend * 0.6
		s += 0.6


## A raindrop dried on dusty glass: a faint spot with a chalky rim.
func _drop(blue: PackedFloat32Array) -> void:
	var c := _any()
	var r := rng.randf_range(0.0015, 0.0055) * PPM
	var gain := rng.randf_range(0.2, 0.6)
	var k := ceili(r) + 2
	var squash := rng.randf_range(0.8, 1.2)
	for y in range(-k, k + 1):
		for x in range(-k, k + 1):
			var d := Vector2(x * squash, y).length()
			_put(blue, int(c.x) + x, int(c.y) + y, gain * (smoothstep(1.4, 0.0, absf(d - r)) + 0.18 * float(d < r)))


## Where a drop ran down: a thin wandering line of dirt, straight down (the texture's v runs down the pane).
func _run(blue: PackedFloat32Array) -> void:
	var p := _any()
	var length := rng.randf_range(0.04, 0.25) * PPM
	var gain := rng.randf_range(0.08, 0.28)
	var w := rng.randf_range(1.0, 2.4)
	for s in int(length):
		p += Vector2(rng.randf_range(-0.35, 0.35), 1.0)
		var t := s / length
		for j in range(-3, 4):
			_put(blue, int(p.x) + j, int(p.y), gain * smoothstep(0.0, 0.1, t) * (0.45 + 0.55 * t) * smoothstep(w + 1.0, w - 0.5, absf(j)))
