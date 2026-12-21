class_name RagPart extends RigidBody3D
## One body part of a Ragdoll. Shooting it pushes the part and hurts its cowboy if still alive.

var rag: Ragdoll
var bone := ""          # Skel.BONES name


func hit(dmg: float, dir: Vector3, pos: Vector3, force: float) -> void:
	apply_impulse(dir * (force + 1.0) * mass * 0.6, pos - global_position)
	if rag:
		rag.struck(bone, pos)
	if rag and is_instance_valid(rag.cb) and not rag.cb.dead:
		var head := bone == "head" and rag.head_mi.visible
		rag.cb.hurt(dmg * (1.8 if head else 1.0), dir, 0.0, head, pos)
	else:   # a corpse still bleeds when shot
		Fx.blood(pos, dir + Vector3.UP * 0.2, 6, 3.5, 35.0, 0.5)
		if randf() < 0.5:
			Fx.splat_ray(pos, dir, 3.0, 0.5)
