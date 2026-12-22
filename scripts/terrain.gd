class_name Terrain extends RefCounted
## The ground of a procedural canyon: a height for every cell corner, so the road climbs and dips, banks
## rise towards the canyon walls, a dry wash winds along the road and knolls stand in the open.
## (The hand-made classic map has none: Level.terrain is null and the ground is y = 0.)
##
## What stands on the ground stays level: every building, set piece, wall, crate, barricade and barrel gets
## a flat pad (cells that touch share one). Level builds each of them as if the ground were y = 0 and then
## lifts it to its pad (Level.lifted).
##
## Always walkable: two neighbouring corners never differ by more than STEP, so no slope is over about 36
## degrees (a CharacterBody3D climbs 45). The generator's route guarantee is about cells, so it still holds.

const STEP := 0.52               # most a height changes from one cell corner to the next (m)
const SOFT := ".WSgrbC^"         # cells whose ground may slope; everything else stands on a flat pad

var w := 0                       # cells
var h := 0
var y := PackedFloat32Array()    # (w + 1) * (h + 1) corner heights
var top := 0.0                   # the highest corner


## rows: the finished map. rects: cells of the set pieces (Rect2i), flat too.
func _init(rows: Array, spine: Dictionary, sections: Array, rects: Array, map_seed: int) -> void:
	h = rows.size()
	w = String(rows[0]).length()
	y.resize((w + 1) * (h + 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed * 6151 + 29
	_shape(rng, spine, sections, map_seed)
	_settle(_pads(rows, rects))
	var low := INF
	for v in y:
		low = minf(low, v)
	for i in y.size():
		y[i] -= low
		top = maxf(top, y[i])


# ------------------------------------------------------------------------------------- shape

func _shape(rng: RandomNumberGenerator, spine: Dictionary, sections: Array, map_seed: int) -> void:
	# the road's height at each section's ends: a walk that always goes somewhere (2.5-4.5 m a time)
	var marks := [[float(h), 0.0]]
	var at := 0.0
	var dir := 1.0 if rng.randf() < 0.7 else -1.0
	var stops := []
	for k in range(1, sections.size()):
		stops.append(float(sections[k][1]))
		var next: float = sections[k + 1][1] if k + 1 < sections.size() else 0.0
		stops.append((float(sections[k][1]) + next) / 2.0)   # and halfway through each section
	for z: float in stops:
		at += dir * rng.randf_range(2.5, 4.5)
		if at > 8.0 or (at > -2.0 and rng.randf() < 0.45):
			dir = -1.0
		if at < -2.0 or (dir < 0.0 and rng.randf() < 0.45):
			dir = 1.0
		marks.append([z, at])
	var noise := FastNoiseLite.new()
	noise.seed = map_seed
	noise.frequency = 0.07
	noise.fractal_octaves = 2
	var bank := rng.randf_range(1.0, 3.2)       # how much the ground rises towards the canyon walls
	var rough := rng.randf_range(1.6, 2.8)
	# a dry wash: a gully that wanders from one side of the road to the other
	var wash := rng.randf_range(1.0, 2.0) if rng.randf() < 0.7 else 0.0
	var phase := rng.randf() * TAU
	var bend := rng.randf_range(0.09, 0.16)
	# knolls and hollows: [x, z, radius, height]
	var knolls := []
	for n in rng.randi_range(9, 15):
		var kz := rng.randf_range(4.0, h - 8.0)
		var kx := float(spine.get(int(kz), w / 2)) + rng.randf_range(3.0, 9.0) * (1.0 if rng.randf() < 0.5 else -1.0)
		knolls.append([kx, kz, rng.randf_range(3.0, 5.5), rng.randf_range(1.8, 3.6) * (1.0 if rng.randf() < 0.75 else -0.7)])
	for j in h + 1:
		var road := _along(marks, float(j))
		var sx := float(spine.get(clampi(j, 1, h - 2), w / 2)) + 0.5
		for i in w + 1:
			var v := road + noise.get_noise_2d(i, j) * rough
			var off := absf(i - sx)
			v += bank * smoothstep(3.0, 10.0, off)
			if wash > 0.0:
				var g := (i - sx - sin(j * bend + phase) * 5.0) / 1.9
				v -= wash * exp(-g * g)
			for k: Array in knolls:
				var d := Vector2(i - k[0], j - k[1]).length() / float(k[2])
				if d < 1.0:
					v += float(k[3]) * (0.5 + 0.5 * cos(d * PI))
			y[j * (w + 1) + i] = v


## The height at z along [z, height] marks (z falling), eased between them.
static func _along(marks: Array, z: float) -> float:
	for n in marks.size() - 1:
		if z <= marks[n][0] and z > marks[n + 1][0]:
			return lerpf(marks[n][1], marks[n + 1][1], smoothstep(0.0, 1.0, (marks[n][0] - z) / (marks[n][0] - marks[n + 1][0])))
	return marks[-1][1] if z <= marks[-1][0] else marks[0][1]


## Groups of corners that must be level: the corners of flat cells that touch.
func _pads(rows: Array, rects: Array) -> Array:
	var flat := PackedByteArray()
	flat.resize(w * h)
	for j in range(1, h - 1):
		for i in range(1, w - 1):
			flat[j * w + i] = 0 if String(rows[j])[i] in SOFT else 1
	for r: Rect2i in rects:
		for j in range(maxi(r.position.y, 0), mini(r.end.y, h)):
			for i in range(maxi(r.position.x, 0), mini(r.end.x, w)):
				flat[j * w + i] = 1
	var seen := PackedByteArray()
	seen.resize(w * h)
	var out := []
	for c0 in w * h:
		if flat[c0] == 0 or seen[c0] == 1:
			continue
		var corners := {}
		var q := PackedInt32Array([c0])
		seen[c0] = 1
		while not q.is_empty():
			var c := q[q.size() - 1]
			q.resize(q.size() - 1)
			var ci := c % w
			var cj := c / w
			for dj in 2:
				for di in 2:
					corners[(cj + dj) * (w + 1) + ci + di] = true
			for dj in range(-1, 2):
				for di in range(-1, 2):
					var ni := ci + di
					var nj := cj + dj
					if ni < 0 or nj < 0 or ni >= w or nj >= h:
						continue
					var n := nj * w + ni
					if flat[n] == 1 and seen[n] == 0:
						seen[n] = 1
						q.append(n)
		out.append(PackedInt32Array(corners.keys()))
	return out


## Levels the pads, then lowers whatever is more than STEP above a neighbour until nothing is.
func _settle(pads: Array) -> void:
	for p: PackedInt32Array in pads:
		var sum := 0.0
		for v in p:
			sum += y[v]
		for v in p:
			y[v] = sum / p.size()
	var n := w + 1
	for pass_ in 60:
		var moved := false
		for j in h + 1:
			for i in n:
				var c := j * n + i
				var m := y[c]
				if i > 0:
					m = minf(m, y[c - 1] + STEP)
				if j > 0:
					m = minf(m, y[c - n] + STEP)
				if m < y[c] - 0.0001:
					y[c] = m
					moved = true
		for j in range(h, -1, -1):
			for i in range(n - 1, -1, -1):
				var c := j * n + i
				var m := y[c]
				if i < w:
					m = minf(m, y[c + 1] + STEP)
				if j < h:
					m = minf(m, y[c + n] + STEP)
				if m < y[c] - 0.0001:
					y[c] = m
					moved = true
		for p: PackedInt32Array in pads:
			var low := INF
			for v in p:
				low = minf(low, y[v])
			for v in p:
				if y[v] > low + 0.0001:
					moved = true
				y[v] = low
		if not moved:
			return


# ------------------------------------------------------------------------------------- use

## Ground height at (x, z), exactly as the mesh and its collision have it.
func at(x: float, z: float) -> float:
	var i := clampi(floori(x), 0, w - 1)
	var j := clampi(floori(z), 0, h - 1)
	var fx := clampf(x - i, 0.0, 1.0)
	var fz := clampf(z - j, 0.0, 1.0)
	var c := j * (w + 1) + i
	var a := y[c]
	var d := y[c + w + 2]
	if fx >= fz:
		var b := y[c + 1]
		return a + (b - a) * fx + (d - b) * fz
	var e := y[c + w + 1]
	return a + (e - a) * fz + (d - e) * fx


## Which way is up out of the ground at (x, z), over about a metre.
func normal(x: float, z: float) -> Vector3:
	return Vector3(at(x - 0.6, z) - at(x + 0.6, z), 1.2, at(x, z - 0.6) - at(x, z + 0.6)).normalized()


func _corner(i: int, j: int) -> Vector3:
	return Vector3(i, y[j * (w + 1) + i], j)


## Triangles, clockwise seen from above (Godot's front side).
func faces() -> PackedVector3Array:
	var out := PackedVector3Array()
	for j in h:
		for i in w:
			var a := _corner(i, j)
			var b := _corner(i + 1, j)
			var d := _corner(i + 1, j + 1)
			var e := _corner(i, j + 1)
			out.append_array([a, b, d, a, d, e])
	return out


## The sand's colour where the ground's normal is n.
static func tone(n: Vector3, sand: Color, rock: Color) -> Color:
	return sand.lerp(rock, clampf((1.0 - n.y) * 2.6, 0.0, 0.45))


## The sand, one smooth mesh in the level's own material; steeper ground is a little darker and redder.
func mesh(sand: Color, rock: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in faces():
		var n := normal(v.x, v.z)
		st.set_normal(n)
		st.set_color(tone(n, sand, rock))
		st.set_uv(Vector2(Boxes.SAND * 10 + 0.5, 0.5))
		st.add_vertex(v)
	return st.commit()
