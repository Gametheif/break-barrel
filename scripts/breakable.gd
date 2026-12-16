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
			crate_meshes.append(Boxes.mesh([[0, 0, 0, 1, 1, 1, Boxes.jit(CRATE_C, 0.07), Boxes.CRATE]]))
		fence_mesh = Boxes.mesh(fence_boxes())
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


## The barricade's boxes (Boxes list format), the fence standing in its cell around (0, 0, 0).
## Planks end inside the posts and never touch each other or a neighbouring barricade, and no face of
## one box lies in the plane of another's: the top plank's ends used to sit exactly in the posts'
## outer faces and flickered.
static func fence_boxes() -> Array:
	var post := Color(0.4, 0.27, 0.16)
	var brace := Color(0.45, 0.3, 0.17)
	return [
		[0, 0.2, 0, 0.96, 0.32, 0.5, FENCE_C, Boxes.SIDING], [0, 0.55, 0, 0.96, 0.32, 0.49, Boxes.dark(FENCE_C, 0.92), Boxes.SIDING],
		[0, 0.9, 0, 0.96, 0.32, 0.5, FENCE_C, Boxes.SIDING], [0, 1.24, 0, 0.94, 0.32, 0.48, Boxes.dark(FENCE_C, 0.88), Boxes.SIDING],
		[-0.42, 0.75, 0, 0.14, 1.55, 0.56, post, Boxes.PLANKS], [0.42, 0.75, 0, 0.14, 1.55, 0.56, post, Boxes.PLANKS],
		[0, 0.7, -0.29, 1.15, 0.12, 0.06, brace, 0, 0, 0, 0.9], [0, 0.7, 0.29, 1.15, 0.12, 0.06, brace, 0, 0, 0, -0.9]]
