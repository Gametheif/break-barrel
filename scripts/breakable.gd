class_name Breakable extends StaticBody3D
## A crate (one cube of a stack) or a plank barricade. Shots, buckshot, kicks and blasts break it.
## Damage always goes to the top crate of a stack, through Level.hit_cell().

const CRATE_C := Color(0.74, 0.54, 0.32)
const FENCE_C := Color(0.58, 0.41, 0.27)
static var crate_meshes := []
static var fence_mesh: ArrayMesh

var kind := "crate"
var cell := Vector2i.ZERO
var hp := 40.0
var shake := 0.0
var mi: MeshInstance3D
var base_yaw := 0.0


func setup(kind_: String, cell_: Vector2i, y: int) -> void:
	kind = kind_
	cell = cell_
	if crate_meshes.is_empty():
		for k in 4:
			crate_meshes.append(crate_mesh(k))
		var fb := Boxes.new()
		fb.add_list(fence_boxes())
		_fence_poles(fb)
		fence_mesh = fb.commit()
	collision_layer = G.L_PROP
	collision_mask = 0
	mi = MeshInstance3D.new()
	mi.material_override = G.mat
	add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	if kind == "crate":
		hp = 40.0
		mi.mesh = crate_meshes.pick_random()
		# turned a little, at least 1.5 degrees, so its sides are never in a plane with a neighbour's
		mi.rotation.y = randf_range(0.026, 0.06) * (1.0 if randf() < 0.5 else -1.0)
		base_yaw = mi.rotation.y
		bs.size = Vector3.ONE
		position = Vector3(cell.x + 0.5, y + 0.5, cell.y + 0.5)
	else:
		hp = 70.0
		mi.mesh = fence_mesh
		bs.size = Vector3(1.0, 1.4, 0.5)
		cs.position.y = 0.7
		position = Vector3(cell.x + 0.5, 0, cell.y + 0.5)
	cs.shape = bs
	add_child(cs)


func hit(dmg: float, _dir: Vector3, _pos: Vector3, _force: float) -> void:
	G.level.hit_cell(cell, dmg)


func take(dmg: float) -> void:
	hp -= dmg
	shake = 0.15
	if hp <= 0.0:
		G.level.broken(self)


## A hit makes it wobble: a small turn, not a slide (sliding sideways put a barricade's planks in the
## same plane as its neighbour's, and the overlap flickered).
func _process(delta: float) -> void:
	if shake > 0.0:
		shake -= delta
		mi.rotation.y = base_yaw + (randf_range(-0.035, 0.035) if shake > 0.0 else 0.0)


## A crate: boards inside a frame of battens, a brace across each side. Fits just inside its metre cube.
static func crate_mesh(k: int) -> ArrayMesh:
	var b := Boxes.new()
	var col := Boxes.jit(CRATE_C, 0.07)
	var bat := Boxes.dark(col, 1.1)
	b.sharp = true
	b.add(Vector3.ZERO, Vector3(0.93, 0.93, 0.93), Boxes.dark(col, 0.84), Boxes.PLANKS)
	b.sharp = false
	var w := 0.125
	var e := 0.5 - w / 2.0
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			b.add(Vector3(x * e, 0, z * e), Vector3(w, 1.0, w), Boxes.jit(bat, 0.05), Boxes.OLDWOOD)
	# (the battens across end between the corner ones and lie 1 cm deeper: no two faces in one plane)
	for y in [-1.0, 1.0]:
		b.sharp = y < 0.0
		for sd in [-1.0, 1.0]:
			b.add(Vector3(0, y * (e - 0.01), sd * (e - 0.01)), Vector3(1.0 - 2.0 * w, w, w), Boxes.jit(bat, 0.05), Boxes.OLDWOOD)
			b.add(Vector3(sd * (e - 0.012), y * (e - 0.012), 0), Vector3(w, w, 1.0 - 2.0 * w), Boxes.jit(bat, 0.05), Boxes.OLDWOOD)
	b.sharp = false
	for s in 4:
		var turn := Transform3D(Basis(Vector3.UP, s * PI / 2.0), Vector3.ZERO)
		if k < 3:   # a brace corner to corner, or (one kind) an upright in the middle
			var a := PI / 4.0 * (1.0 if (k + s) % 2 == 0 else -1.0)
			b.add_xf(turn * Transform3D(Basis(Vector3.BACK, a) * Basis.from_scale(Vector3(0.115, 1.0, 0.03)), Vector3(0, 0, 0.468)), Boxes.jit(Boxes.dark(bat, 0.93), 0.04), Boxes.OLDWOOD)
		else:
			b.add_xf(turn * Transform3D(Basis.from_scale(Vector3(0.13, 0.76, 0.03)), Vector3(0, 0, 0.468)), Boxes.jit(bat, 0.04), Boxes.OLDWOOD)
		for x in [-e, e]:   # nail heads
			for y in [-0.44, 0.44]:
				_nail(b, turn * Vector3(x, y, 0.5), turn.basis.z, 0.014)
	return b.commit()


## A nail head: a low four-sided point on a face.
static func _nail(b: Boxes, p: Vector3, n: Vector3, r: float) -> void:
	var u := n.cross(Vector3.UP).normalized() * r
	var v := Vector3.UP * r
	for q in [[u + v, u - v], [u - v, -u - v], [-u - v, -u + v], [-u + v, u + v]]:
		var c: Vector3 = p + n * r * 0.45
		b.add_quad(p + q[0], p + q[1], c, c, n, Color(0.22, 0.2, 0.19), Vector2(Boxes.METAL * 10 + 0.5, 0.5))


## The barricade's flat parts (Boxes list format), the fence standing in its cell around (0, 0, 0): planks nailed up on both
## sides of a dark core, none of them quite level. They end short of a neighbouring barricade's, and no face of
## one lies in the plane of another's.
static func fence_boxes() -> Array:
	var out := [[0, 0.68, 0, 0.8, 1.3, 0.36, Boxes.dark(FENCE_C, 0.42), Boxes.PLANKS]]
	var tilt := [0.012, -0.02, 0.016, -0.012, -0.014, 0.018, -0.02, 0.01]
	var tone := [1.0, 0.86, 1.08, 0.93, 0.9, 1.05, 0.84, 1.0]
	for k in 8:
		var row := k % 4
		out.append([(k * 5 % 3 - 1) * 0.006, 0.19 + row * 0.345, -0.215 if k < 4 else 0.215, 0.955, 0.31, 0.055, Boxes.dark(FENCE_C, tone[k]), Boxes.OLDWOOD, 0, 0, tilt[k]])
	return out


## Its round parts: hewn posts in front of the planks and a pole nailed across each side.
static func _fence_poles(b: Boxes) -> void:
	var post := Color(0.42, 0.29, 0.18)
	var cut := Color(0.64, 0.48, 0.31)
	for x in [-0.4, 0.4]:
		for z in [-0.265, 0.265]:
			b.add_bar(Vector3(x, -0.05, z), Vector3(x * 0.99, 1.47, z), 0.068, 0.058, post, Boxes.OLDWOOD, 8, 0)
			b.add_bar(Vector3(x * 0.99, 1.465, z), Vector3(x * 0.985, 1.56, z), 0.058, 0.014, cut, Boxes.OLDWOOD, 8, 0)
	for sd in [-1.0, 1.0]:
		b.add_bar(Vector3(-0.43 * sd, 0.2, sd * 0.335), Vector3(0.43 * sd, 1.2, sd * 0.33), 0.042, 0.036, Boxes.dark(post, 1.25), Boxes.OLDWOOD, 8, 3, cut)
