class_name Barrel extends RigidBody3D
## Wooden or explosive (red) barrel. Kick it (F) into outlaws to ragdoll them.
## Red barrels explode when shot, caught in a blast, or slammed into something hard.

const WOOD := Color(0.55, 0.36, 0.2)
const RED := Color(0.72, 0.16, 0.1)
const IRON := Color(0.25, 0.24, 0.24)
static var meshes := {}

var explosive := false
var hp := 30.0
var fuse := 0.0
var dead := false
var prev_vel := Vector3.ZERO   # velocity before this frame's contacts (impacts use it)
var mi: MeshInstance3D


func _ready() -> void:
	add_to_group("barrels")
	hp = 12.0 if explosive else 30.0
	mass = 15.0
	collision_layer = G.L_PROP
	collision_mask = G.L_WORLD | G.L_PLAYER | G.L_ENEMY | G.L_PROP | G.L_RAG
	contact_monitor = true
	max_contacts_reported = 4
	continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	pm.bounce = 0.25
	physics_material_override = pm
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.3
	cyl.height = 0.9
	cs.shape = cyl
	add_child(cs)
	mi = MeshInstance3D.new()
	mi.mesh = _mesh(explosive)
	mi.material_override = G.mat
	mi.rotation.y = randf() * TAU
	add_child(mi)
	body_entered.connect(_on_body)


## Bulging staves in iron hoops, the heads sunk into the ends. The explosive one is painted red with a yellow band, and has a
## fuse in its bung.
static func _mesh(red: bool) -> ArrayMesh:
	if not meshes.has(red):
		var b := Boxes.new()
		var col := RED if red else WOOD
		var side := [[-0.45, 0.236], [-0.29, 0.272], [-0.08, 0.293], [0.08, 0.293], [0.29, 0.272], [0.45, 0.236]]
		b.add_staves(Vector3.ZERO, side, 14, col, Boxes.OLDWOOD, 0.09 if red else 0.14, 3)
		for sd in [-1.0, 1.0]:
			b.add_hoop(Vector3.ZERO, sd * 0.4 - 0.025, 0.2415 if sd < 0.0 else 0.253, sd * 0.4 + 0.025, 0.253 if sd < 0.0 else 0.2415, 0.012, 14, IRON)
			b.add_hoop(Vector3.ZERO, sd * 0.2 - 0.022, 0.279 if sd < 0.0 else 0.2835, sd * 0.2 + 0.022, 0.2835 if sd < 0.0 else 0.279, 0.012, 14, IRON)
			var rim := []   # the staves' ends, standing round the sunk head
			for k in 15:
				rim.append([Vector3.ZERO, Vector3(cos(TAU * k / 14.0), 0, sin(TAU * k / 14.0)), Vector3.UP * sd])
			b.add_sweep(rim, PackedVector2Array([Vector2(0.236, 0.45), Vector2(0.206, 0.45), Vector2(0.2, 0.41)]), Boxes.dark(col, 1.15), Boxes.OLDWOOD)
			b.add_bar(Vector3.UP * sd * 0.4, Vector3.UP * sd * 0.417, 0.21, 0.21, Boxes.dark(col, 0.72), Boxes.PLANKS, 14, 2)
		if red:
			b.add_hoop(Vector3.ZERO, -0.078, 0.2915, 0.078, 0.2915, 0.006, 14, Color(0.95, 0.78, 0.2), Boxes.PLASTER)
			b.add_bar(Vector3(0.09, 0.41, 0.04), Vector3(0.09, 0.45, 0.04), 0.034, 0.03, IRON, Boxes.METAL, 7, 2)
			b.add_bar(Vector3(0.09, 0.44, 0.04), Vector3(0.115, 0.5, 0.05), 0.011, 0.009, Color(0.75, 0.68, 0.5), Boxes.CLOTH, 5, 0)
			b.add_bar(Vector3(0.115, 0.5, 0.05), Vector3(0.155, 0.515, 0.04), 0.009, 0.008, Color(0.75, 0.68, 0.5), Boxes.CLOTH, 5, 2)
		else:
			b.add_bar(Vector3(0.08, 0.41, 0.05), Vector3(0.08, 0.436, 0.05), 0.034, 0.03, Color(0.68, 0.52, 0.34), Boxes.OLDWOOD, 7, 2)
		meshes[red] = b.commit()
	return meshes[red]

func _physics_process(delta: float) -> void:
	if fuse > 0.0:
		fuse -= delta
		mi.set_instance_shader_parameter("tint", Color(1, 0.8, 0.3, 0.5 + 0.5 * sin(G.time * 60.0)))
		if fuse <= 0.0:
			destroy()
			return
	var sp := Vector2(linear_velocity.x, linear_velocity.z).length()
	if sp > 3.0 and randf() < delta * 10.0:
		G.dust.push(global_position - Vector3(0, 0.45, 0), 0.7, 1.5, 1.0)
	prev_vel = linear_velocity


func _on_body(other: Node) -> void:
	var sp := prev_vel.length()
	if other is Cowboy and not other.dead and other.rag == null and sp > 4.5:
		var w: float = 0.7 / sqrt(other.s)
		other.ragdoll(Vector3(prev_vel.x * w, 4.0 + sp * 0.15, prev_vel.z * w))
		other.hurt(30.0, prev_vel / sp, 0.0)
		Sfx.play("thunk")
		G.shake(0.1)
		if explosive:
			destroy()
		else:
			hit(12.0, Vector3.ZERO, global_position, 0.0)
	elif explosive and sp > 7.0 and not (other is Player):
		destroy()
	elif sp > 3.0:
		Sfx.play("thunk", 0.7, 0.08)


func kicked(v: Vector3) -> void:
	linear_velocity = v
	# tip forward along the kick (a sideways spin would make it curve off when it lands)
	angular_velocity = Vector3(v.z, 0, -v.x).normalized() * -5.0 + Vector3.UP * randf_range(-3, 3)
	prev_vel = v
	G.dust.push(global_position, 1.2, 2.5, 1.5)


func hit(dmg: float, dir: Vector3, _pos: Vector3, force: float) -> void:
	if dead:
		return
	hp -= dmg
	if force > 0.0:
		apply_central_impulse(dir * force * 2.0 * mass * 0.1)
	if hp <= 0.0:
		destroy()


func ignite(t: float) -> void:
	if fuse <= 0.0:
		fuse = t


func destroy() -> void:
	if dead:
		return
	dead = true
	remove_from_group("barrels")
	if explosive:
		G.explode(global_position)
	else:
		Sfx.play("crack")
		Fx.splinters(global_position, 12, WOOD, 4.0)
		Fx.splinters(global_position, 2, IRON, 3.0, true)
	queue_free()
