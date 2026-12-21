class_name Ragdoll extends Node3D
## Physics ragdoll: 11 rigid bodies (Skel.BONES, the feet fixed to the shins) pinned at the joints.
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


## name -> [centre (body space), size, mass kg]
const SHAPES := {
	"pelvis": [Vector3(0, 0.92, 0), Vector3(0.36, 0.18, 0.2), 10.0],
	"chest": [Vector3(0, 1.18, 0), Vector3(0.4, 0.36, 0.24), 14.0],
	"head": [Vector3(0, 1.52, 0), Vector3(0.22, 0.24, 0.22), 4.0],
	"arm_l": [Vector3(-0.26, 1.2, 0), Vector3(0.12, 0.25, 0.13), 2.5], "fore_l": [Vector3(-0.26, 0.92, 0), Vector3(0.1, 0.3, 0.1), 2.0],
	"arm_r": [Vector3(0.26, 1.2, 0), Vector3(0.12, 0.25, 0.13), 2.5], "fore_r": [Vector3(0.26, 0.92, 0), Vector3(0.1, 0.3, 0.1), 2.0],
	"leg_l": [Vector3(-0.1, 0.65, 0), Vector3(0.14, 0.34, 0.15), 6.0], "shin_l": [Vector3(-0.1, 0.235, -0.01), Vector3(0.13, 0.45, 0.19), 4.0],
	"leg_r": [Vector3(0.1, 0.65, 0), Vector3(0.14, 0.34, 0.15), 6.0], "shin_r": [Vector3(0.1, 0.235, -0.01), Vector3(0.13, 0.45, 0.19), 4.0],
}

var part := {}                # name -> RagPart


func setup(c: Cowboy, imp: Vector3) -> void:
	cb = c
	s = c.s
	for n: String in SHAPES:
		_part(n, c)
	torso = part.chest
	head_mi = (part.head as RagPart).get_child(0)
	hat_mi = MeshInstance3D.new()
	hat_mi.mesh = c.meshes.hat
	hat_mi.material_override = G.mat
	hat_mi.position = Vector3(0, 1.695, 0)
	hat_mi.layers = 2
	head_mi.add_child(hat_mi)
	for n: String in part:
		var up: String = Skel.BONES[n][0]
		for o: String in part:
			if o != n:
				(part[n] as RagPart).add_collision_exception_with(part[o])
		if up == "":
			continue
		var j := PinJoint3D.new()
		add_child(j)
		j.global_position = (c.bones[n] as Node3D).global_position
		j.node_a = j.get_path_to(part[up])
		j.node_b = j.get_path_to(part[n])
	for p in parts:
		p.linear_velocity = imp * randf_range(0.8, 1.2) + c.velocity * 0.5
	torso.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-2, 2), randf_range(-3, 3))


## One body part, posed like the bone it takes over. Its first child is the bone's mesh, which keeps its own space.
func _part(n: String, c: Cowboy) -> void:
	var b := RagPart.new()
	b.rag = self
	b.bone = n
	b.mass = SHAPES[n][2]
	b.collision_layer = G.L_RAG
	b.collision_mask = G.L_WORLD | G.L_PROP | G.L_RAG
	b.angular_damp = 2.0
	var ctr: Vector3 = (SHAPES[n][0] as Vector3) - (Skel.BONES[n][1] as Vector3)   # in the bone's space
	var mi := MeshInstance3D.new()
	mi.mesh = c.meshes[Skel.mesh_key(n)]
	mi.material_override = G.mat
	mi.layers = 2
	mi.transform = Transform3D(Basis.from_scale(Vector3.ONE * s), (Skel.mesh_at(n) - ctr) * s)
	b.add_child(mi)
	var extra: Mesh = c.meshes.foot if n.begins_with("shin") else (c.meshes.gun if n == "fore_r" else null)
	if extra:
		var e := MeshInstance3D.new()
		e.mesh = extra
		e.material_override = G.mat
		e.layers = 2
		mi.add_child(e)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = (SHAPES[n][1] as Vector3) * s
	cs.shape = bs
	b.add_child(cs)
	add_child(b)
	var ref: Transform3D = (c.bones[n] as Node3D).global_transform
	b.global_transform = Transform3D(ref.basis.orthonormalized(), ref * ctr)
	parts.append(b)
	part[n] = b

func push(v: Vector3) -> void:
	for p in parts:
		p.linear_velocity += v


## The head bursts: a big spray and mist, small gibs, stains all around, the hat flies off, and the
## neck spurts a few more times.
func burst_head(imp: Vector3) -> void:
	if head_mi == null or not head_mi.visible:
		return
	var hp := head_mi.global_transform * Vector3(0, 1.5, 0)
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
