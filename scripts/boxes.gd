class_name Boxes extends RefCounted
## Builds one ArrayMesh out of many coloured boxes (one draw call, one material).
## Box list format used everywhere: [cx, cy, cz,  sx, sy, sz,  color,  mat?,  rx?, ry?, rz?]
## The material id (see shaders/world.gdshader) is packed into UV.x as mat * 10 + u.

const PLAIN := 0
const SIDING := 1
const ADOBE := 2
const SAND := 3
const CRATE := 4
const GUNWOOD := 5
const PLANKS := 6
const CACTUS := 7
const SHINGLES := 8
const METAL := 9
const ROCK := 10
const CASEHARD := 13   # colour case-hardened steel (11 and 12 are siding and adobe, see the shader)
const CHECKER := 14    # checkered gun wood

const FACES := [
	[Vector3(1, 0, 0), [Vector3(0.5, -0.5, -0.5), Vector3(0.5, 0.5, -0.5), Vector3(0.5, 0.5, 0.5), Vector3(0.5, -0.5, 0.5)]],
	[Vector3(-1, 0, 0), [Vector3(-0.5, -0.5, 0.5), Vector3(-0.5, 0.5, 0.5), Vector3(-0.5, 0.5, -0.5), Vector3(-0.5, -0.5, -0.5)]],
	[Vector3(0, 0, 1), [Vector3(0.5, -0.5, 0.5), Vector3(0.5, 0.5, 0.5), Vector3(-0.5, 0.5, 0.5), Vector3(-0.5, -0.5, 0.5)]],
	[Vector3(0, 0, -1), [Vector3(-0.5, -0.5, -0.5), Vector3(-0.5, 0.5, -0.5), Vector3(0.5, 0.5, -0.5), Vector3(0.5, -0.5, -0.5)]],
	[Vector3(0, 1, 0), [Vector3(-0.5, 0.5, -0.5), Vector3(-0.5, 0.5, 0.5), Vector3(0.5, 0.5, 0.5), Vector3(0.5, 0.5, -0.5)]],
	[Vector3(0, -1, 0), [Vector3(-0.5, -0.5, -0.5), Vector3(0.5, -0.5, -0.5), Vector3(0.5, -0.5, 0.5), Vector3(-0.5, -0.5, 0.5)]],
]
const UVS := [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)]

var st := SurfaceTool.new()
var keep := false      # remember every box (the level does, so tests can check for overlapping faces)
var kept: Array = []   # Transform3D of each box (unit cube -> box)
var lift := 0.0        # added to every box's height (Level.lifted: things built at y = 0 on higher ground)


func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)


static func rot_basis(r: Vector3) -> Basis:
	return Basis(Vector3.RIGHT, r.x) * Basis(Vector3.UP, r.y) * Basis(Vector3.BACK, r.z)


func add(c: Vector3, s: Vector3, col: Color, mat := 0, rot := Vector3.ZERO) -> void:
	add_xf(Transform3D(rot_basis(rot) * Basis.from_scale(s), c), col, mat)


func add_xf(xf: Transform3D, col: Color, mat := 0) -> void:
	xf.origin.y += lift
	if keep:
		kept.append(xf)
	for f in FACES:
		var n: Vector3 = (xf.basis * f[0]).normalized()
		var p := []
		for k in 4:
			p.append(xf * f[1][k])
		var order := [0, 1, 2, 0, 2, 3]
		# Godot front faces are clockwise: flip the triangles if they wind the other way.
		if (p[1] - p[0]).cross(p[2] - p[0]).dot(n) > 0.0:
			order = [0, 2, 1, 0, 3, 2]
		for k in order:
			st.set_color(col)
			st.set_normal(n)
			st.set_uv(Vector2(UVS[k].x + mat * 10, UVS[k].y))
			st.add_vertex(p[k])


func commit() -> ArrayMesh:
	return st.commit()


static func mesh(list: Array) -> ArrayMesh:
	var b := Boxes.new()
	for e in list:
		if e[3] is Array:   # a loft()
			b.add_loft(e)
			continue
		var rot := Vector3(e[8], e[9], e[10]) if e.size() > 8 else Vector3.ZERO
		b.add(Vector3(e[0], e[1], e[2]), Vector3(e[3], e[4], e[5]), e[6], e[7] if e.size() > 7 else 0, rot)
	return b.commit()


## A smooth shape for box lists: a cross-section swept along a path. rings: [x, y, z, width, height] each, in order;
## the width is across (x), the height square to the path. (On a path along x the width lies along z.)
## square: 2 = round, 4 = rounded box, 8 = nearly a box. The ends are closed flat.
static func loft(rings: Array, col: Color, mat := 0, square := 2.0, sides := 14) -> Array:
	return [0.0, 0.0, 0.0, rings, col, mat, square, sides]


func add_loft(e: Array) -> void:
	var at := Vector3(e[0], e[1] + lift, e[2])
	var rings: Array = e[3]
	var n: int = e[7]
	var pw: float = 2.0 / float(e[6])
	var mid := []
	for r: Array in rings:
		mid.append(at + Vector3(r[0], r[1], r[2]))
	var grid := []
	var last := rings.size() - 1
	for i in rings.size():
		var t: Vector3 = ((mid[mini(i + 1, last)] as Vector3) - (mid[maxi(i - 1, 0)] as Vector3)).normalized()
		var wx := Vector3.BACK if absf(t.x) > 0.9 else Vector3.RIGHT
		wx = (wx - t * wx.dot(t)).normalized()
		var hy := t.cross(wx)
		var row := []
		for k in n:
			var a := TAU * (k + 0.5) / n
			row.append((mid[i] as Vector3) + wx * (signf(cos(a)) * pow(absf(cos(a)), pw) * float(rings[i][3]) * 0.5)
				+ hy * (signf(sin(a)) * pow(absf(sin(a)), pw) * float(rings[i][4]) * 0.5))
		grid.append(row)
	var nrm := []
	for i in rings.size():
		var row := []
		for k in n:
			var along: Vector3 = grid[mini(i + 1, last)][k] - grid[maxi(i - 1, 0)][k]
			var round_: Vector3 = grid[i][(k + 1) % n] - grid[i][(k + n - 1) % n]
			var nn := along.cross(round_).normalized()
			if nn.dot(grid[i][k] - mid[i]) < 0.0:
				nn = -nn
			row.append(nn)
		nrm.append(row)
	for i in last:
		for k in n:
			var k2 := (k + 1) % n
			var q := [[i, k], [i, k2], [i + 1, k2], [i, k], [i + 1, k2], [i + 1, k]]
			for t3 in [0, 3]:
				_tri(q.slice(t3, t3 + 3).map(func(c: Array) -> Vector3: return grid[c[0]][c[1]]),
					q.slice(t3, t3 + 3).map(func(c: Array) -> Vector3: return nrm[c[0]][c[1]]), e[4], e[5])
	for end in [[0, 1], [last, last - 1]]:
		var out := ((mid[end[0]] as Vector3) - (mid[end[1]] as Vector3)).normalized()
		for k in n:
			_tri([mid[end[0]], grid[end[0]][k], grid[end[0]][(k + 1) % n]], [out, out, out], e[4], e[5])


func _tri(p: Array, nn: Array, col: Color, mat: int) -> void:
	var order := [0, 1, 2]   # (clockwise from outside)
	if ((p[1] as Vector3) - p[0]).cross(p[2] - p[0]).dot(nn[0] + nn[1] + nn[2]) > 0.0:
		order = [0, 2, 1]
	for k: int in order:
		st.set_color(col)
		st.set_normal(nn[k])
		st.set_uv(Vector2(mat * 10 + 0.5, 0.5))
		st.add_vertex(p[k])


static func jit(c: Color, amt: float) -> Color:
	var k := 1.0 + randf_range(-amt, amt)
	return Color(c.r * k, c.g * k, c.b * k)


static func dark(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k)
