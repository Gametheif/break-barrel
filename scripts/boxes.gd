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
		var rot := Vector3(e[8], e[9], e[10]) if e.size() > 8 else Vector3.ZERO
		b.add(Vector3(e[0], e[1], e[2]), Vector3(e[3], e[4], e[5]), e[6], e[7] if e.size() > 7 else 0, rot)
	return b.commit()


static func jit(c: Color, amt: float) -> Color:
	var k := 1.0 + randf_range(-amt, amt)
	return Color(c.r * k, c.g * k, c.b * k)


static func dark(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k)
