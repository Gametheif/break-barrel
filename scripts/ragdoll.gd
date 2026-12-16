class_name Ragdoll extends Node3D
## Physics ragdoll: torso + 4 limbs as rigid bodies pinned at hips and shoulders.
## Built from the cowboy's current pose. A living cowboy gets back up after ~1.7 s once it settles;
## a dead one becomes a corpse that sinks into the sand.

var cb: Cowboy                # owner while alive, null once dead
var torso: RagPart
var parts: Array[RagPart] = []
var hat_mi: MeshInstance3D
var head_mi: MeshInstance3D
var t := 0.0
var corpse := false
var s := 1.0


func setup(c: Cowboy, imp: Vector3) -> void:
	cb = c
	s = c.s
	torso = _part(c.vis.global_transform, c.meshes.body, Vector3(0, 1.2, 0), Vector3(0.42, 0.95, 0.26), 8.0)
	hat_mi = MeshInstance3D.new()
	hat_mi.mesh = c.meshes.hat
	hat_mi.material_override = G.mat
	hat_mi.position = Vector3(0, 1.695, 0)
	torso.get_child(0).add_child(hat_mi)
	head_mi = MeshInstance3D.new()
	head_mi.mesh = c.meshes.head
	head_mi.material_override = G.mat
	head_mi.layers = 2
	torso.get_child(0).add_child(head_mi)
	for l in [[c.leg_l, c.meshes.leg, 0.42, Vector3(0.15, 0.84, 0.18)], [c.leg_r, c.meshes.leg, 0.42, Vector3(0.15, 0.84, 0.18)],
			[c.arm_l, c.meshes.arm_l, 0.26, Vector3(0.13, 0.55, 0.13)], [c.arm_r, c.meshes.arm_r, 0.26, Vector3(0.13, 0.55, 0.13)]]:
		var pivot: Node3D = l[0]
		var p := _part(pivot.global_transform, l[1], Vector3(0, -l[2], 0), l[3], 3.0)
		var j := PinJoint3D.new()
		add_child(j)
		j.global_position = pivot.global_position
		j.node_a = j.get_path_to(torso)
		j.node_b = j.get_path_to(p)
	for p in parts:
		p.linear_velocity = imp * randf_range(0.8, 1.2) + c.velocity * 0.5
	torso.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-2, 2), randf_range(-3, 3))


## ref: the pose transform (with the cowboy's scale). c: part centre in mesh space.
func _part(ref: Transform3D, mesh: Mesh, c: Vector3, size: Vector3, m: float) -> RagPart:
	var b := RagPart.new()
	b.rag = self
	b.mass = m
	b.collision_layer = G.L_RAG
	b.collision_mask = G.L_WORLD | G.L_PROP | G.L_RAG
	b.angular_damp = 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = G.mat
	mi.layers = 2
	mi.transform = Transform3D(Basis.from_scale(Vector3.ONE * s), -c * s)
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size * s
	cs.shape = bs
	b.add_child(cs)
	add_child(b)
	b.global_transform = Transform3D(ref.basis.orthonormalized(), ref * c)
	parts.append(b)
	return b


func push(v: Vector3) -> void:
	for p in parts:
		p.linear_velocity += v


## The head bursts: a big spray and mist, small gibs, stains all around, the hat flies off, and the
## neck spurts a few more times.
func burst_head(imp: Vector3) -> void:
	if head_mi == null or not head_mi.visible:
		return
	var body_mi: Node3D = torso.get_child(0)
	var hp := body_mi.global_transform * Vector3(0, 1.5, 0)
	var d := imp.normalized() if imp.length() > 0.1 else Vector3.UP
	head_mi.visible = false
	Sfx.play("gore")
	Fx.blood(hp, d + Vector3.UP * 0.5, 60, 7.0, 60.0, 2.5)
	Fx.blood(hp, Vector3.UP, 30, 4.5, 180.0, 0.0)
	Fx.gibs(hp, 7, d)
	for i in 8:
		var r := d + Vector3(randf_range(-0.9, 0.9), randf_range(-0.5, 0.7), randf_range(-0.9, 0.9))
		Fx.splat_ray(hp, r, 4.5, randf_range(0.7, 1.4))
	Fx.splat_ray(hp, Vector3.DOWN, 3.0, 1.5)
	if hat_mi.visible:
		hat_mi.visible = false
		Fx.loose_hat(hat_mi.mesh, hat_mi.global_transform, d * 3.0 + Vector3.UP * 5.0)
	# the neck pumps blood in pulses for a few seconds, a jet that follows the body as it falls
	Liquid.stream(func() -> Vector3:
			if not is_instance_valid(torso):
				return Vector3.INF
			return (torso.get_child(0) as Node3D).global_transform * Vector3(0, 1.4, 0),
		func() -> Vector3:
			return torso.global_basis.y if is_instance_valid(torso) else Vector3.UP,
		3.2, 2.6)


func make_corpse() -> void:
	corpse = true
	t = 0.0
	cb = null
	for p in parts:
		p.add_to_group("ragparts")
	if hat_mi.visible:   # the hat flies off
		var xf := hat_mi.global_transform
		hat_mi.visible = false
		var h := RigidBody3D.new()
		h.collision_layer = G.L_DEBRIS
		h.collision_mask = G.L_WORLD | G.L_PROP
		h.mass = 0.3
		var mi := MeshInstance3D.new()
		mi.mesh = hat_mi.mesh
		mi.material_override = G.mat
		mi.scale = Vector3.ONE * s
		h.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.46, 0.18, 0.42) * s
		cs.shape = bs
		h.add_child(cs)
		G.main.add_child(h)
		h.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
		h.linear_velocity = torso.linear_velocity * 0.4 + Vector3(randf_range(-1, 1), randf_range(4, 6.5), randf_range(-1, 1))
		h.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
		G.main.get_tree().create_timer(8.0, false).timeout.connect(h.queue_free)


func _physics_process(delta: float) -> void:
	t += delta
	if corpse:
		if t > 5.0:
			for p in parts:
				p.freeze = true
				p.global_position.y -= 0.35 * delta
		if t > 7.0:
			queue_free()
	elif t > 1.7 and torso.linear_velocity.length() < 1.5:
		if is_instance_valid(cb) and not cb.dead:
			cb.stand_up(torso.global_position)
		queue_free()
