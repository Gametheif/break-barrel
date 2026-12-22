class_name HideCloth
## The clothes and skin the Skinner pulls off an outlaw, as six sheets of cloth: trunk, head, arms and legs. This file says
## where their points sit on the body; tools/hide_bake.gd simulates them once, and flay.gd plays that back in the game.
## (No autoloads in here: the bake tool runs without them.)
##
## The sheets lie in the "gun frame": feet at y = 0, the gun towards -Z. Each is wrapped round its part with the seam on
## the far side, so it comes off towards the gun.

const SHEETS := [["body", 12, 14], ["head", 10, 8], ["arm_l", 6, 9], ["arm_r", 6, 9], ["leg_l", 7, 11], ["leg_r", 7, 11]]   # [name, columns, rows]
const BONES := ["pelvis", "chest", "head", "arm_l", "fore_l", "arm_r", "fore_r", "leg_l", "shin_l", "foot_l", "leg_r", "shin_r", "foot_r"]
const FILE := "res://textures/hide_peel.res"

# the clips in the saved picture: one row per frame, positions in the left half, directions in the right half
const PULL_TAKES := 3
const PULL_FRAMES := 36
const PULL_SECS := 0.8
const DROP_TAKES := 2
const DROP_FRAMES := 48
const DROP_SECS := 1.6
const MID := Vector3(0, 1.1, 0)      # the pull is about this point of the body ...
const REACH := 3.0                   # ... and the gun is this far from it
const FLOOR := 1.3                   # the ground this far under the breech when a hide is thrown out

const ARM := [[-0.03, 0.05], [0.03, 0.078], [0.1, 0.076], [0.2, 0.064], [0.3, 0.058], [0.42, 0.05], [0.5, 0.054], [0.59, 0.03]]      # [below the joint, radius]
const LEG := [[0.0, 0.098], [0.12, 0.098], [0.25, 0.086], [0.37, 0.076], [0.5, 0.076], [0.68, 0.06], [0.76, 0.072], [0.82, 0.07]]


static func _at(tab: Array, l: float) -> float:
	for i in range(1, tab.size()):
		if l <= float(tab[i][0]):
			return lerpf(tab[i - 1][1], tab[i][1], clampf((l - float(tab[i - 1][0])) / (float(tab[i][0]) - float(tab[i - 1][0])), 0.0, 1.0))
	return tab[-1][1]


## Every point: "axis" (the middle of its part at that height), "radial" (from there to the cloth), "bone" (index in BONES),
## "sheet", "uv" (0..1 across and down the sheet), "rel" (when it lets go, as a share of the pull).
static func points(prof: Array, head: Array) -> Dictionary:
	var out := {"axis": PackedVector3Array(), "radial": PackedVector3Array(), "bone": PackedInt32Array(), "sheet": PackedInt32Array(),
		"uv": PackedVector2Array(), "rel": PackedFloat32Array()}
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for s in SHEETS.size():
		var nm: String = SHEETS[s][0]
		var cols: int = SHEETS[s][1]
		var rows: int = SHEETS[s][2]
		var sd := -1.0 if nm.ends_with("_l") else 1.0
		for r in rows:
			var v := float(r) / (rows - 1)
			for c in cols:
				var u := float(c) / (cols - 1)
				var a := (u * 2.0 - 1.0) * (PI - 0.12)       # 0 towards the gun
				var ax := Vector3.ZERO
				var rad := Vector3.ZERO
				var bone := ""
				if nm == "body":
					ax.y = lerpf(1.385, 0.74, v)
					var p := Skel.spot(prof, maxf(ax.y, 0.87), a, 0.02)
					rad = Vector3(p.x, 0, p.z)
					if ax.y < 0.87:
						rad *= lerpf(1.0, 0.86, (0.87 - ax.y) / 0.13)
					bone = "chest" if ax.y >= Skel.WAIST else "pelvis"
				elif nm == "head":
					ax.y = lerpf(1.695, 1.37, v)
					var p := Skel.spot(head, clampf(ax.y, 1.4, 1.66), a, 0.012)
					rad = Vector3(p.x, 0, p.z) * (0.15 if r == 0 else (0.75 if r == 1 else 1.0))
					bone = "head"
				elif nm.begins_with("arm"):
					var l := lerpf(-0.03, 0.59, v)
					ax = Vector3(0.26 * sd, Skel.SHOULDER_Y - l, 0)
					rad = Vector3(sin(a), 0, -cos(a)) * _at(ARM, l)
					bone = ("arm" if l < Skel.ELBOW else "fore") + nm.substr(3)
				else:
					var l := lerpf(0.0, 0.82, v)
					ax = Vector3(0.1 * sd, Skel.HIP_Y - l, 0)
					rad = Vector3(sin(a), 0, -cos(a)) * _at(LEG, l)
					if l > 0.72:      # round the foot
						rad.z = rad.z * 1.7 - 0.035
					bone = ("leg" if l < Skel.KNEE else ("shin" if l < Skel.ANKLE else "foot")) + nm.substr(3)
				out.axis.append(ax)
				out.radial.append(rad)
				out.bone.append(BONES.find(bone))
				out.sheet.append(s)
				out.uv.append(Vector2(u, v))
				out.rel.append(0.03 + 0.25 * absf(a) / PI + 0.1 * absf(ax.y - 1.15) + rng.randf() * 0.03)
	return out


## Triangles of the sheets, the outside facing out.
static func triangles() -> PackedInt32Array:
	var ix := PackedInt32Array()
	var o := 0
	for s: Array in SHEETS:
		var n: int = s[1]
		for r in int(s[2]) - 1:
			for c in n - 1:
				var a := o + r * n + c
				ix.append_array([a, a + 1, a + n + 1, a, a + n + 1, a + n])
		o += n * int(s[2])
	return ix


static func count() -> int:
	var n := 0
	for s: Array in SHEETS:
		n += int(s[1]) * int(s[2])
	return n
