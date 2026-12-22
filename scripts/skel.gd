class_name Skel
## The outlaws' skeleton, shared by the living animation (cowboy.gd) and the physics body (ragdoll.gd).
## Body space: feet at y = 0, facing -Z, metres before the outlaw's scale. Limbs hang down (-Y) at rest.
##
## The outfits are still written as one torso and four straight limbs (Cowboy._build_meshes); cut() saws those lists
## through at the waist, elbows, knees and ankles, so every enemy type gets the same joints. Lists hold boxes, the shapes
## of Boxes (loft, rod, lathe, blob) and the cloth made here: sheet() and what is built on it (robe, strap, strip).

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


## Which mesh of cut() a bone wears ("foot_l" -> "foot"). The thighs differ: a long coat's tails ride on them.
static func mesh_key(bone: String) -> String:
	return bone.get_slice("_", 0) if bone.begins_with("shin") or bone.begins_with("foot") else bone


## Lists {body, head, hat, leg, arm_l, arm_r} -> one mesh per bone, plus "hat" and "gun" (what the right hand
## holds, in the arm's space; null for bare hands). tail_l, tail_r (optional): the coat tails, in the space of each leg.
static func cut(d: Dictionary) -> Dictionary:
	var n: int = (d.arm_l as Array).size()
	var body := _saw(d.body, WAIST)
	var al := _saw(d.arm_l, -ELBOW)
	var ar := _saw((d.arm_r as Array).slice(0, n), -ELBOW)
	var leg := _saw(d.leg, -KNEE)
	var low := _saw(leg[1], -ANKLE)
	var out := {"chest": body[0], "pelvis": body[1], "head": d.head, "hat": d.hat, "arm_l": al[0], "fore_l": al[1],
		"arm_r": ar[0], "fore_r": ar[1], "leg_l": leg[0], "shin": low[0], "foot": low[1], "gun": (d.arm_r as Array).slice(n)}
	for k: String in out.keys():
		out[k] = mesh(out[k]) if not (out[k] as Array).is_empty() else null
	out["leg_r"] = out.leg_l
	if d.has("tail_l"):
		out["leg_l"] = mesh(leg[0] + d.tail_l)
		out["leg_r"] = mesh(leg[0] + d.tail_r)
	return out


## [what is above y, what is below]. A box or a shape across the cut becomes two that overlap inside the joint, so no
## gap opens on the outside when it bends.
static func _saw(list: Array, y: float) -> Array:
	var up := []
	var low := []
	for b: Array in list:
		if b[3] is Array:
			_saw_loft(b, y, up, low)
			continue
		if b[3] is String:
			if b[3] == "sheet":
				_saw_sheet(b, y, up, low)
			else:
				(up if float(b[1]) >= y else low).append(b)
			continue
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


## A loft that runs up and down through y: a new ring there, and both ends rounded off like a ball about the joint.
static func _saw_loft(e: Array, y: float, up: Array, low: Array) -> void:
	var rings: Array = e[3]
	var first: Array = rings[0]
	var last: Array = rings[-1]
	if float(first[1]) < float(last[1]):
		rings = rings.duplicate()
		rings.reverse()
	var top := float(rings[0][1]) + float(e[1])
	var bot := float(rings[-1][1]) + float(e[1])
	var flat := Vector2(float(last[0]) - float(first[0]), float(last[2]) - float(first[2])).length()
	if bot >= y - 0.012 or top <= y + 0.012 or flat > top - bot:
		(up if (top + bot) * 0.5 >= y else low).append(e)
		return
	var cy := y - float(e[1])
	var a := []
	var b := []
	var ring := []
	for i in rings.size():
		var r: Array = rings[i]
		if float(r[1]) > cy + 0.004:
			a.append(r)
		elif float(r[1]) < cy - 0.004:
			b.append(r)
		if i > 0 and ring.is_empty() and float(r[1]) <= cy:
			var q: Array = rings[i - 1]
			var k := (float(q[1]) - cy) / maxf(float(q[1]) - float(r[1]), 0.0001)
			for j in 5:
				ring.append(lerpf(float(q[j]), float(r[j]), k))
	var rad := minf(float(ring[3]), float(ring[4])) * 0.5
	a.append(ring)
	a.append([ring[0], cy - rad * 0.55, ring[2], float(ring[3]) - rad * 0.33, float(ring[4]) - rad * 0.33])
	a.append([ring[0], cy - rad * 0.95, ring[2], float(ring[3]) - rad * 1.35, float(ring[4]) - rad * 1.35])
	var c := [[ring[0], cy + rad * 0.9, ring[2], float(ring[3]) - rad * 1.4, float(ring[4]) - rad * 1.4],
		[ring[0], cy + rad * 0.52, ring[2], float(ring[3]) - rad * 0.38, float(ring[4]) - rad * 0.38], ring]
	c.append_array(b)
	for q in [[a, up], [c, low]]:
		var part := e.duplicate()
		part[3] = q[0]
		(q[1] as Array).append(part)


## A sheet (cloth) through y: the upper part goes on a little further down, over the lower part, which goes on up inside it.
static func _saw_sheet(e: Array, y: float, up: Array, low: Array) -> void:
	var rows: Array = e[4]
	var mean := PackedFloat32Array()
	for r: PackedVector3Array in rows:
		var m := 0.0
		for p in r:
			m += p.y
		mean.append(m / r.size())
	if mean[0] < mean[-1]:
		rows = rows.duplicate()
		rows.reverse()
		mean.reverse()
	if mean[-1] >= y - 0.02 or mean[0] <= y + 0.02:
		(up if (mean[0] + mean[-1]) * 0.5 >= y else low).append(e)
		return
	const OVER := 0.055
	var a := []
	var b := [_row_at(rows, mean, y + OVER, 0.93), _row_at(rows, mean, y, 0.965)]
	for i in rows.size():
		if mean[i] > y + 0.01:
			a.append(rows[i])
		elif mean[i] < y - 0.03:
			b.append(rows[i])
	a.append(_row_at(rows, mean, y, 1.0))
	a.append(_row_at(rows, mean, y - OVER, 1.03))
	for q in [[a, up], [b, low]]:
		var part := e.duplicate()
		part[4] = q[0]
		(q[1] as Array).append(part)


static func _row_at(rows: Array, mean: PackedFloat32Array, y: float, wide: float) -> PackedVector3Array:
	var i := 0
	while i < rows.size() - 2 and mean[i + 1] > y:
		i += 1
	var k := clampf((mean[i] - y) / maxf(mean[i] - mean[i + 1], 0.0001), 0.0, 1.0)
	var out := PackedVector3Array()
	for j in (rows[i] as PackedVector3Array).size():
		var p: Vector3 = (rows[i][j] as Vector3).lerp(rows[i + 1][j], k)
		out.append(Vector3(p.x * wide, p.y, p.z * wide))
	return out


# ------------------------------------------------------------------------------------- shapes for the outfits

## As Boxes.mesh(), for lists that may hold sheets too.
static func mesh(list: Array) -> ArrayMesh:
	var b := Boxes.new()
	for e: Array in list:
		if e[3] is String and e[3] == "sheet":
			_add_sheet(b, e)
		else:
			b.add_list([e])
	return b.commit()


## A curved surface through a grid of points: rows (PackedVector3Array, all as long), facing away from the body's
## middle line. wrap: each row is a closed loop. thick: turned-in edges this deep (0: none). lined: the inside shows.
static func sheet(rows: Array, col: Color, mat := Boxes.CLOTH, wrap := false, thick := 0.0, lined := false) -> Array:
	return [0.0, float(rows[0][0].y), 0.0, "sheet", rows, col, mat, wrap, thick, lined]


static func _add_sheet(b: Boxes, e: Array) -> void:
	var rows: Array = e[4]
	var col: Color = e[5]
	var uv := Vector2(int(e[6]) * 10 + 0.5, 0.5)
	var wrap: bool = e[7]
	var thick: float = e[8]
	var m := rows.size()
	var n: int = (rows[0] as PackedVector3Array).size()
	var p := PackedVector3Array()
	for r: PackedVector3Array in rows:
		p.append_array(r)
	var nn := PackedVector3Array()
	var side := 0.0
	for i in m:
		for j in n:
			var l := (j + n - 1) % n if wrap else maxi(j - 1, 0)
			var r := (j + 1) % n if wrap else mini(j + 1, n - 1)
			var v := (p[i * n + r] - p[i * n + l]).cross(p[mini(i + 1, m - 1) * n + j] - p[maxi(i - 1, 0) * n + j])
			side += v.x * p[i * n + j].x + v.z * p[i * n + j].z
			nn.append(v.normalized() if v.length_squared() > 1e-14 else Vector3.UP)
	var sg := -1.0 if side < 0.0 else 1.0
	var base := b.P.size()
	for i in p.size():
		b._point(p[i], nn[i] * sg, col, uv)
	var cols := n if wrap else n - 1
	var lined: bool = e[9]
	var dk := Boxes.dark(col, 0.72)
	if lined:
		for i in p.size():
			b._point(p[i] - nn[i] * sg * thick, -nn[i] * sg, dk, uv)
	for s in (2 if lined else 1):
		var o := base + s * p.size()
		for i in m - 1:
			for j in cols:
				var a := o + i * n + j
				var c := o + i * n + (j + 1) % n
				b._side(a, c, c + n)
				b._side(a, c + n, a + n)
	if thick <= 0.0:
		return
	var rims := [[0, 1, n, cols, n], [(m - 1) * n, 1, -n, cols, n]]      # [first point, step along, step inwards, how many, points]
	if not wrap:
		rims.append_array([[0, n, 1, m - 1, m], [n - 1, n, -1, m - 1, m]])
	for q: Array in rims:
		var o := b.P.size()
		for k: int in q[4]:
			var i: int = q[0] + q[1] * k
			var v := (p[i] - p[i + int(q[2])]).normalized()
			b._point(p[i], v, col, uv)
			b._point(p[i] - nn[i] * sg * thick, v, dk, uv)
		for k: int in q[3]:
			var c: int = o + k * 2
			var d: int = o + ((k + 1) % int(q[4])) * 2
			b._side(c, d, d + 1)
			b._side(c, d + 1, c + 1)


## A body's outline: profile [[y, width, depth, z], ...] from the top down -> [width, depth, z] at height y.
static func girth(prof: Array, y: float) -> Vector3:
	var a: Array = prof[0]
	for b: Array in prof:
		if y >= float(b[0]):
			var k := clampf((float(a[0]) - y) / maxf(float(a[0]) - float(b[0]), 0.0001), 0.0, 1.0)
			return Vector3(lerpf(a[1], b[1], k), lerpf(a[2], b[2], k), lerpf(a[3], b[3], k))
		a = b
	return Vector3(a[1], a[2], a[3])


## The point `out` off the outline at height y, a = 0 in front (-Z), PI / 2 at the right side (+X).
static func spot(prof: Array, y: float, a: float, out := 0.0, sq := 2.6) -> Vector3:
	var g := girth(prof, y)
	var sx := sin(a)
	var cx := -cos(a)
	var rise := 0.0
	if out != 0.0:      # square to the surface: on the shoulders that is mostly up
		var d := (girth(prof, y + 0.012) - girth(prof, y - 0.012)) / 0.048
		var tilt := atan(-(d.x + d.y) * 0.5)
		rise = out * sin(tilt)
		out *= cos(tilt)
	return Vector3(signf(sx) * pow(absf(sx), 2.0 / sq) * (g.x * 0.5 + out), y + rise, signf(cx) * pow(absf(cx), 2.0 / sq) * (g.y * 0.5 + out) + g.z)


## The angle for spot() at which the front of the outline is x from the middle.
static func angle_at(prof: Array, y: float, x: float, sq := 2.6) -> float:
	return signf(x) * asin(pow(clampf(absf(x) * 2.0 / girth(prof, y).x, 0.0, 1.0), sq * 0.5))


## The body itself.
static func trunk(prof: Array, col: Color, mat := Boxes.CLOTH, sides := 14, sq := 2.6) -> Array:
	var rings := []
	for r: Array in prof:
		rings.append([0.0, r[0], r[3], r[1], r[2]])
	return Boxes.loft(rings, col, mat, sq, sides)


## Cloth round the body, open in front: rows [y, half the opening, how far off the body]. half: 1 / -1 only the right / left
## half, from the opening to the middle of the back. ragged: how uneven the hem hangs.
static func robe(prof: Array, rows: Array, cols: int, col: Color, thick := 0.01, lined := false, half := 0, mat := Boxes.CLOTH, ragged := 0.0) -> Array:
	var out := []
	for i in rows.size():
		var r: Array = rows[i]
		var g := angle_at(prof, r[0], r[1])
		var a0 := g * half if half != 0 else g
		var a1 := (PI - 0.02) * half if half != 0 else TAU - g
		var row := PackedVector3Array()
		for j in cols + 1:
			var p := spot(prof, r[0], lerpf(a0, a1, float(j) / cols), r[2])
			if ragged > 0.0 and i == rows.size() - 1:
				p.y += randf_range(-ragged, ragged)
			row.append(p)
		out.append(row)
	return sheet(out, col, mat, false, thick, lined)


## A belt round the body, h high; tilt: how much higher it lies at the right side, lean: in front.
static func strap(prof: Array, y: float, h: float, off: float, col: Color, tilt := 0.0, lean := 0.0, sides := 14, mat := Boxes.LEATHER, thick := 0.01) -> Array:
	var rows := [PackedVector3Array(), PackedVector3Array()]
	for j in sides:
		var a := PI * 0.5 - TAU * (j + 0.5) / sides      # (the same corners as trunk())
		var at := y + tilt * sin(a) + lean * cos(a)
		for i in 2:
			var p := spot(prof, at, a, off)
			p.y += h * (0.5 - i)
			rows[i].append(p)
	return sheet(rows, col, mat, true, thick)


## A strip lying on the front (or back) of the body: path [[y, x, half its width], ...] from the top down.
static func strip(prof: Array, path: Array, off: float, col: Color, mat := Boxes.CLOTH, back := false, thick := 0.008) -> Array:
	var rows := []
	var fine := [path[0]]
	for i in range(1, path.size()):      # often enough to follow the body
		var n := maxi(1, roundi((float(path[i - 1][0]) - float(path[i][0])) / 0.05))
		for k in n:
			var w := (k + 1.0) / n
			fine.append([lerpf(path[i - 1][0], path[i][0], w), lerpf(path[i - 1][1], path[i][1], w), lerpf(path[i - 1][2], path[i][2], w)])
	for r: Array in fine:
		var row := PackedVector3Array()
		for k in 2:
			var a := angle_at(prof, r[0], float(r[1]) + float(r[2]) * (k * 2 - 1))
			row.append(spot(prof, r[0], PI - a if back else a, off))
		rows.append(row)
	return sheet(rows, col, mat, false, thick)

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