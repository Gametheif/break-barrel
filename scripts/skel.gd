class_name Skel
## The outlaws' skeleton, shared by the living animation (cowboy.gd) and the physics body (ragdoll.gd).
## Body space: feet at y = 0, facing -Z, metres before the outlaw's scale. Limbs hang down (-Y) at rest.
##
## The outfits are still written as one torso and four straight limbs (Cowboy._build_meshes); cut() saws those box
## lists through at the waist, elbows, knees and ankles, so every enemy type gets the same joints.

const WAIST := 1.0
const NECK := 1.37
const ELBOW := 0.25       # below the shoulder
const KNEE := 0.37        # below the hip
const ANKLE := 0.7
const HAND := 0.5
const HIP_Y := 0.84
const SHOULDER_Y := 1.32

## bone -> [parent, joint position (body space)], parents first
const BONES := {
	"pelvis": ["", Vector3(0, 0.9, 0)],
	"chest": ["pelvis", Vector3(0, WAIST, 0)],
	"head": ["chest", Vector3(0, NECK, 0)],
	"arm_l": ["chest", Vector3(-0.26, SHOULDER_Y, 0)], "fore_l": ["arm_l", Vector3(-0.26, SHOULDER_Y - ELBOW, 0)],
	"arm_r": ["chest", Vector3(0.26, SHOULDER_Y, 0)], "fore_r": ["arm_r", Vector3(0.26, SHOULDER_Y - ELBOW, 0)],
	"leg_l": ["pelvis", Vector3(-0.1, HIP_Y, 0)], "shin_l": ["leg_l", Vector3(-0.1, HIP_Y - KNEE, 0)],
	"leg_r": ["pelvis", Vector3(0.1, HIP_Y, 0)], "shin_r": ["leg_r", Vector3(0.1, HIP_Y - KNEE, 0)],
	"foot_l": ["shin_l", Vector3(-0.1, HIP_Y - ANKLE, 0)], "foot_r": ["shin_r", Vector3(0.1, HIP_Y - ANKLE, 0)],
}


## Where a bone's mesh sits in the bone: torso and head meshes are in body space, limb meshes in the space of their
## whole limb (from the shoulder or hip down).
static func mesh_at(bone: String) -> Vector3:
	match bone:
		"pelvis", "chest", "head":
			return -(BONES[bone][1] as Vector3)
		"fore_l", "fore_r":
			return Vector3(0, ELBOW, 0)
		"shin_l", "shin_r":
			return Vector3(0, KNEE, 0)
		"foot_l", "foot_r":
			return Vector3(0, ANKLE, 0)
	return Vector3.ZERO


## Which mesh of cut() a bone wears ("leg_l" -> "leg").
static func mesh_key(bone: String) -> String:
	return bone.get_slice("_", 0) if bone.begins_with("leg") or bone.begins_with("shin") or bone.begins_with("foot") else bone


## Box lists {body, head, hat, leg, arm_l, arm_r} -> one mesh per bone, plus "hat" and "gun" (what the right hand
## holds, in the arm's space; null for bare hands).
static func cut(d: Dictionary) -> Dictionary:
	var n: int = (d.arm_l as Array).size()
	var body := _saw(d.body, WAIST)
	var al := _saw(d.arm_l, -ELBOW)
	var ar := _saw((d.arm_r as Array).slice(0, n), -ELBOW)
	var leg := _saw(d.leg, -KNEE)
	var low := _saw(leg[1], -ANKLE)
	var out := {"chest": body[0], "pelvis": body[1], "head": d.head, "hat": d.hat, "arm_l": al[0], "fore_l": al[1],
		"arm_r": ar[0], "fore_r": ar[1], "leg": leg[0], "shin": low[0], "foot": low[1], "gun": (d.arm_r as Array).slice(n)}
	for k: String in out.keys():
		out[k] = Boxes.mesh(out[k]) if not (out[k] as Array).is_empty() else null
	return out


## [what is above y, what is below]. A box across the cut becomes two, with a slightly thinner block inside the joint
## so no gap opens on the outside when it bends.
static func _saw(list: Array, y: float) -> Array:
	var up := []
	var low := []
	for b: Array in list:
		var top := float(b[1]) + float(b[4]) * 0.5
		var bot := float(b[1]) - float(b[4]) * 0.5
		if b.size() > 8 or bot >= y - 0.012 or top <= y + 0.012:
			(up if float(b[1]) >= y else low).append(b)
			continue
		var a := b.duplicate()
		a[1] = (top + y) * 0.5
		a[4] = top - y
		up.append(a)
		var c := b.duplicate()
		c[1] = (bot + y) * 0.5
		c[4] = y - bot
		low.append(c)
		if float(b[4]) > 0.25 and float(b[3]) > 0.08 and float(b[5]) > 0.08:
			var f := b.duplicate()
			f[1] = y
			f[3] = float(b[3]) * 0.95
			f[4] = float(b[5]) * 0.8
			f[5] = float(b[5]) * 0.95
			low.append(f)
	return [up, low]


## Two-bone reach, for legs and arms: from the joint `from` to `to`, bones l1 and l2 long. right: the body's right (+X).
## bend +1: a knee (the middle joint comes forward), -1: an elbow (it goes back).
## Returns [rotation of the upper bone (Quaternion), angle of the lower one about its X axis].
static func reach(from: Vector3, to: Vector3, l1: float, l2: float, right: Vector3, bend: float) -> Array:
	var v := to - from
	var d := clampf(v.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.999)
	var y := -v.normalized() if v.length() > 0.001 else Vector3.UP
	var x := right - y * right.dot(y)
	x = x.normalized() if x.length() > 0.05 else y.cross(Vector3.FORWARD).normalized()
	var a1 := acos(clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0))
	var a2 := PI - acos(clampf((l1 * l1 + l2 * l2 - d * d) / (2.0 * l1 * l2), -1.0, 1.0))
	return [Quaternion(Basis(x, y, x.cross(y)).orthonormalized()) * Quaternion(Vector3.RIGHT, a1 * bend), -a2 * bend]


## The turn from a to b as axis x angle (the short way round).
static func turn(a: Quaternion, b: Quaternion) -> Vector3:
	var q := b * a.inverse()
	if q.w < 0.0:
		q = -q
	var v := Vector3(q.x, q.y, q.z)
	var l := v.length()
	return v * 2.0 if l < 0.0001 else v / l * 2.0 * atan2(l, q.w)