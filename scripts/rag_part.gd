class_name RagPart extends RigidBody3D
## One body part of a Ragdoll. Shooting it pushes the part and hurts its cowboy if still alive.

var rag: Ragdoll


func hit(dmg: float, dir: Vector3, pos: Vector3, force: float) -> void:
	apply_impulse(dir * (force + 1.0) * mass * 0.6, pos - global_position)
	if rag and is_instance_valid(rag.cb) and not rag.cb.dead:
		# the head is part of the torso body here: above the neck in the torso's own space
		var head := self == rag.torso and rag.head_mi.visible and (global_transform.affine_inverse() * pos).y > 0.19 * rag.s
		rag.cb.hurt(dmg * (1.8 if head else 1.0), dir, 0.0, head, pos)
	else:   # a corpse still bleeds when shot
		Fx.blood(pos, dir + Vector3.UP * 0.2, 6, 3.5, 35.0, 0.5)
		if randf() < 0.5:
			Fx.splat_ray(pos, dir, 3.0, 0.5)
