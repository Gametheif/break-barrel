class_name Tumbleweed extends RigidBody3D
## Rolls and hops with the wind. Blasts and shockwaves knock it around.
## When it drifts far from the player it reappears somewhere near them.

static var mesh: ArrayMesh


func _ready() -> void:
	add_to_group("tumbles")
	var s := randf_range(0.8, 1.2)
	collision_layer = G.L_DEBRIS
	collision_mask = G.L_WORLD | G.L_PROP
	mass = 0.5
	gravity_scale = 0.6
	linear_damp = 0.3
	angular_damp = 0.3
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.5
	physics_material_override = pm
	if mesh == null:
		var b := Boxes.new()
		for k in 18:
			var basis := Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU))
			b.add_xf(Transform3D(basis * Basis.from_scale(Vector3(randf_range(0.45, 0.65), 0.025, 0.025)), Vector3.ZERO), Boxes.jit(Color(0.62, 0.47, 0.28), 0.15))
		mesh = b.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = G.mat
	mi.scale = Vector3.ONE * s
	add_child(mi)
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.3 * s
	cs.shape = sp
	add_child(cs)


func _physics_process(delta: float) -> void:
	var w := Vector3(cos(G.wind), 0, sin(G.wind)) * 2.2
	apply_central_force((w - Vector3(linear_velocity.x, 0, linear_velocity.z)) * mass * 1.5)
	if randf() < delta * 1.5 and absf(linear_velocity.y) < 0.3:
		apply_central_impulse(Vector3.UP * randf_range(1.5, 3.2) * mass)
	if G.state == "play" and global_position.distance_to(G.player.global_position) > 40.0:
		var p := G.level.random_floor_near(G.player.global_position.z - 8.0, 12.0)
		global_position = p + Vector3.UP * 0.5
		linear_velocity = Vector3.ZERO
