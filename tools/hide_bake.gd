extends SceneTree
## Simulates the cloth the Skinner pulls off an outlaw and saves it as a picture of positions (HideCloth.FILE), so the
## game only plays it back. Run it after changing HideCloth or the numbers here (about a minute):
##   GODOT --headless --path . --script res://tools/hide_bake.gd
## pull: the sheets let go front first and are sucked into a point REACH m away. drop: they burst out of a point (the
## breech), unfold in the air and land in a heap.

const SUB := 8          # steps per saved frame
const ITER := 10
const TRIM := [[1.378, 0.13, 0.12, 0.0], [1.362, 0.27, 0.16, 0.0], [1.338, 0.43, 0.185, 0.0], [1.28, 0.476, 0.22, -0.002], [1.2, 0.452, 0.24, -0.008],
	[1.1, 0.395, 0.226, -0.005], [1.0, 0.345, 0.208, 0.0], [0.93, 0.35, 0.212, 0.0], [0.87, 0.365, 0.222, 0.002]]     # as in Cowboy
const HEAD := [[1.668, 0.07, 0.08, 0.008], [1.615, 0.2, 0.218, 0.004], [1.57, 0.215, 0.24, 0.0], [1.48, 0.206, 0.226, 0.002], [1.4, 0.142, 0.146, -0.03]]

var n := 0
var rest := PackedVector3Array()
var rel := PackedFloat32Array()
var ca := PackedInt32Array()      # the threads: from, to, length, stiffness
var cb := PackedInt32Array()
var cl := PackedFloat32Array()
var ck := PackedFloat32Array()
var bytes := PackedByteArray()
var frame := 0
var noise := FastNoiseLite.new()


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var d := HideCloth.points(TRIM, HEAD)
	n = d.rel.size()
	rel = d.rel
	for i in n:
		rest.append(d.axis[i] + d.radial[i])
	_threads()
	var rows := HideCloth.PULL_TAKES * HideCloth.PULL_FRAMES + HideCloth.DROP_TAKES * HideCloth.DROP_FRAMES
	bytes.resize(n * 2 * rows * 8)
	noise.frequency = 0.9
	for k in HideCloth.PULL_TAKES:
		_pull(k)
	for k in HideCloth.DROP_TAKES:
		_drop(k, d)
	var im := Image.create_from_data(n * 2, rows, false, Image.FORMAT_RGBAH, bytes)
	print("saved: ", error_string(ResourceSaver.save(im, HideCloth.FILE, ResourceSaver.FLAG_COMPRESS)), "  points ", n, " threads ", ca.size(), "  ", Time.get_ticks_msec() - t0, " ms")
	quit()


func _thread(a: int, b: int, k: float) -> void:
	ca.append(a)
	cb.append(b)
	cl.append(rest[a].distance_to(rest[b]))
	ck.append(k)


func _threads() -> void:
	var o := 0
	for s: Array in HideCloth.SHEETS:
		var w: int = s[1]
		var h: int = s[2]
		for r in h:
			for c in w:
				var i := o + r * w + c
				if c < w - 1:
					_thread(i, i + 1, 0.5)
				if r < h - 1:
					_thread(i, i + w, 0.5)
				if c < w - 1 and r < h - 1:
					_thread(i, i + w + 1, 0.25)
					_thread(i + 1, i + w, 0.25)
				if c < w - 2:
					_thread(i, i + 2, 0.04)
				if r < h - 2:
					_thread(i, i + w * 2, 0.04)
		o += w * h


func _gust(p: Vector3, t: float, sd: int) -> Vector3:
	var q := p * 1.6
	return Vector3(noise.get_noise_3d(q.x + sd * 31.0, q.y, q.z + t * 5.0), noise.get_noise_3d(q.x, q.y + 57.0 + sd * 17.0, q.z + t * 5.0), noise.get_noise_3d(q.x + 91.0, q.y, q.z - t * 5.0 + sd * 13.0))


## Pulls the threads back to their length. held: points that do not move. most: the furthest one correction may go.
func _tighten(p: PackedVector3Array, held: PackedByteArray, most: float) -> PackedVector3Array:
	for it in ITER:
		for k in ca.size():
			var a := ca[k]
			var b := cb[k]
			var wa := 0.0 if held[a] else 1.0
			var wb := 0.0 if held[b] else 1.0
			if wa + wb == 0.0:
				continue
			var d := p[b] - p[a]
			var l := d.length()
			if l < 0.0005:
				continue
			var m := d * (clampf((l - cl[k]) * ck[k], -most, most) / (l * (wa + wb)))
			p[a] += m * wa
			p[b] -= m * wb
	return p


func _pull(take: int) -> void:
	var gun := HideCloth.MID + Vector3(0, 0, -HideCloth.REACH)
	var x := rest.duplicate()
	var v := PackedVector3Array()
	v.resize(n)
	var held := PackedByteArray()
	held.resize(n)
	held.fill(1)
	var inside := PackedByteArray()
	inside.resize(n)
	_save(x)
	var steps := (HideCloth.PULL_FRAMES - 1) * SUB
	var dt := HideCloth.PULL_SECS / steps
	for st in steps:
		var tn := (st + 1.0) / steps
		var p := x.duplicate()
		for i in n:
			held[i] = 1 if tn < rel[i] or inside[i] else 0
			if held[i]:
				continue
			var to := gun - x[i]
			var d := to.length()
			var wind := to / maxf(d, 0.01) * lerpf(9.0, 19.0, tn) + _gust(x[i], tn, take) * 11.0 * minf(1.0, d)
			v[i] += (wind - v[i]) * minf(1.0, 13.0 * dt)
			p[i] = x[i] + v[i] * dt
		p = _tighten(p, held, 1.0)
		var last := smoothstep(0.8, 0.99, tn)
		for i in n:
			if held[i]:
				continue
			# the funnel: everything narrows to the width of the bore
			var off := p[i] - gun
			var room := lerpf(0.02, 0.9, clampf(off.z / 1.5, 0.0, 1.0))
			var side := Vector2(off.x, off.y).limit_length(room)
			p[i] = gun + Vector3(side.x, side.y, maxf(off.z, 0.0))
			if last > 0.0:
				p[i] = p[i].lerp(gun, last * 0.12)
			v[i] = (p[i] - x[i]) / dt
			if p[i].distance_to(gun) < 0.05:
				inside[i] = 1
				p[i] = gun
		x = p
		if (st + 1) % SUB == 0:
			if st == steps - 1:
				x.fill(gun)
			_save(x)


func _drop(take: int, d: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + take
	var x := PackedVector3Array()
	x.resize(n)
	var v := x.duplicate()
	var held := PackedByteArray()
	held.resize(n)
	held.fill(1)
	var out_at := PackedFloat32Array()
	var bump := PackedFloat32Array()
	for i in n:
		var uv: Vector2 = d.uv[i]
		out_at.append(0.01 + 0.13 * uv.y + 0.05 * absf(uv.x - 0.5) + 0.012 * d.sheet[i])
		bump.append(0.012 + 0.075 * absf(noise.get_noise_2d(i * 7.0, take * 50.0)) + 0.01 * d.sheet[i])
	_save(x)
	var steps := (HideCloth.DROP_FRAMES - 1) * SUB
	var dt := HideCloth.DROP_SECS / steps
	for st in steps:
		var t := (st + 1.0) * dt
		var p := x.duplicate()
		for i in n:
			if held[i]:
				if t < out_at[i]:
					continue
				held[i] = 0
				v[i] = Vector3(1.55, 2.7, 0.75) * rng.randf_range(0.8, 1.2) + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.7
			v[i] += (Vector3.DOWN * 9.8 + (_gust(x[i], t, take) * 3.0 - v[i]) * 1.1) * dt
			p[i] = x[i] + v[i] * dt
		p = _tighten(p, held, 0.012)
		for i in n:
			if held[i]:
				continue
			var low := -HideCloth.FLOOR + bump[i]
			if p[i].y < low:
				p[i] = Vector3(lerpf(p[i].x, x[i].x, 0.7), low, lerpf(p[i].z, x[i].z, 0.7))
			v[i] = ((p[i] - x[i]) / dt).limit_length(7.0)
		x = p
		if (st + 1) % SUB == 0:
			_save(x)
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for q in x:
		lo = lo.min(q)
		hi = hi.max(q)
	print("drop ", take, " lies from ", lo, " to ", hi)


func _save(x: PackedVector3Array) -> void:
	var row := frame * n * 2 * 8
	frame += 1
	var o := 0
	for s: Array in HideCloth.SHEETS:
		var w: int = s[1]
		var h: int = s[2]
		for r in h:
			for c in w:
				var i := o + r * w + c
				var du := x[o + r * w + mini(c + 1, w - 1)] - x[o + r * w + maxi(c - 1, 0)]
				var dv := x[o + mini(r + 1, h - 1) * w + c] - x[o + maxi(r - 1, 0) * w + c]
				var nn := dv.cross(du).normalized()
				if nn.length() < 0.5:
					nn = Vector3.UP
				for q: Array in [[row + i * 8, x[i]], [row + (n + i) * 8, nn]]:
					bytes.encode_half(q[0], q[1].x)
					bytes.encode_half(int(q[0]) + 2, q[1].y)
					bytes.encode_half(int(q[0]) + 4, q[1].z)
					bytes.encode_half(int(q[0]) + 6, 1.0)
		o += w * h
