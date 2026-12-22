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
	var ends: int = e[8] if e.size() > 8 else 3
	if float(first[1]) < float(last[1]):
		rings = rings.duplicate()
		rings.reverse()
		ends = (ends & 1) * 2 + ends / 2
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
	var wide: bool = float(ring[3]) > 0.25      # the waist: straight on a little first, so no shadow line shows
	if wide:
		a.append([ring[0], cy - 0.02, ring[2], ring[3], ring[4]])
	a.append([ring[0], cy - rad * 0.7, ring[2], float(ring[3]) - rad * 0.6, float(ring[4]) - rad * 0.6])
	var c := [[ring[0], cy + rad * 0.68, ring[2], float(ring[3]) - rad * 0.64, float(ring[4]) - rad * 0.64], ring]
	if wide:
		c.insert(1, [ring[0], cy + 0.02, ring[2], float(ring[3]) * 0.985, float(ring[4]) * 0.985])
	c.append_array(b)
	for q in [[a, up, ends & 1], [c, low, ends & 2]]:      # (the ends inside the joint stay open)
		var part := e.slice(0, 8)
		part[3] = q[0]
		part.append(q[2])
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
	for q in [[a, up, 4], [b, low, 6]]:
		var part := e.duplicate()
		part[4] = q[0]
		part[10] = int(e[10]) & int(q[2])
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

## As Boxes.mesh(), for lists that may hold sheets too. (Lofts are done here, faster: an outfit is made while you play.)
static func mesh(list: Array) -> ArrayMesh:
	var b := Boxes.new()
	for e: Array in list:
		if e[3] is Array:
			_add_tube(b, e)
		elif e[3] is String and e[3] == "sheet":
			_add_sheet(b, e)
		else:
			b.add_list([e])
	return b.commit()


## A loft with only some of its ends closed. ends: 0 none, 1 the first, 2 the last (3: both, as usual).
static func open(loft: Array, ends := 0) -> Array:
	loft.append(ends)
	return loft


## A small flat-faced block (16 triangles) lying across z.
static func slab(c: Vector3, sz: Vector3, col: Color, mat := Boxes.PLAIN) -> Array:
	return Boxes.loft([[c.x, c.y, c.z + sz.z * 0.5, sz.x, sz.y], [c.x, c.y, c.z - sz.z * 0.5, sz.x, sz.y]], col, mat, 40.0, 4)


static var _rounds := {}      # Vector2(sides, square) -> the outline, 1 m wide


static func _fill(b: Boxes, n: int, col: Color, uv: Vector2) -> void:
	var c := PackedColorArray()
	c.resize(n)
	c.fill(col)
	b.C.append_array(c)
	var u := PackedVector2Array()
	u.resize(n)
	u.fill(uv)
	b.U.append_array(u)


## A Boxes.loft(): the same shape and shading.
static func _add_tube(b: Boxes, e: Array) -> void:
	var rings: Array = e[3]
	var n: int = e[7]
	var m := rings.size()
	var ends: int = e[8] if e.size() > 8 else 3
	var key := Vector2(n, e[6])
	if not _rounds.has(key):
		var o := PackedVector2Array()
		var pw := 2.0 / float(e[6])
		for k in n:
			var a := TAU * (k + 0.5) / n
			o.append(Vector2(signf(cos(a)) * pow(absf(cos(a)), pw), signf(sin(a)) * pow(absf(sin(a)), pw)) * 0.5)
		_rounds[key] = o
	var out: PackedVector2Array = _rounds[key]
	var mid := PackedVector3Array()
	for r: Array in rings:
		mid.append(Vector3(e[0] + r[0], e[1] + r[1], e[2] + r[2]))
	var g := PackedVector3Array()
	g.resize(n * m)
	for i in m:
		var t := (mid[mini(i + 1, m - 1)] - mid[maxi(i - 1, 0)]).normalized()
		var wx := Vector3.BACK if absf(t.x) > 0.9 else Vector3.RIGHT
		wx = (wx - t * wx.dot(t)).normalized()
		var hy := t.cross(wx) * float(rings[i][4])
		wx *= float(rings[i][3])
		var c := mid[i]
		for k in n:
			g[i * n + k] = c + wx * out[k].x + hy * out[k].y
	var base := b.P.size()
	var nn := PackedVector3Array()
	nn.resize(n * m)
	var ix := PackedInt32Array()
	ix.resize(n * (m - 1) * 6)
	var q := 0
	for i in m:
		var up := maxi(i - 1, 0) * n
		var dn := mini(i + 1, m - 1) * n
		var at := i * n
		for k in n:
			var k1 := k + 1 if k < n - 1 else 0
			nn[at + k] = (g[at + k1] - g[at + (k - 1 if k > 0 else n - 1)]).cross(g[dn + k] - g[up + k]).normalized()
			if i < m - 1:
				var a := base + at + k
				var c := base + at + k1
				ix[q] = a
				ix[q + 1] = c + n
				ix[q + 2] = c
				ix[q + 3] = a
				ix[q + 4] = a + n
				ix[q + 5] = c + n
				q += 6
	b.P.append_array(g)
	b.N.append_array(nn)
	b.I.append_array(ix)
	var pts := n * m
	for end in 2:
		if ends & (1 << end) == 0:
			continue
		var dir := (mid[0] - mid[1] if end == 0 else mid[-1] - mid[-2]).normalized()
		var o := base + pts
		for k in n:
			b.P.append(g[(0 if end == 0 else (m - 1) * n) + k])
			b.N.append(dir)
		for k in range(1, n - 1):
			b.I.append(o)
			b.I.append(o + (k if end == 0 else k + 1))
			b.I.append(o + (k + 1 if end == 0 else k))
		pts += n
	_fill(b, pts, e[4], Vector2(int(e[5]) * 10 + 0.5, 0.5))


## A curved surface through a grid of points: rows (PackedVector3Array, all as long), facing away from the body's
## middle line. wrap: each row is a closed loop. thick: turned-in edges this deep, on the sides in `rims` (1 the first
## row, 2 the last, 4 the two ends of the rows). lined: the inside shows.
static func sheet(rows: Array, col: Color, mat := Boxes.CLOTH, wrap := false, thick := 0.0, lined := false, rims := 6) -> Array:
	return [0.0, float(rows[0][0].y), 0.0, "sheet", rows, col, mat, wrap, thick, lined, rims]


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
	nn.resize(p.size())
	var side := 0.0
	for i in m:
		var up := maxi(i - 1, 0) * n
		var dn := mini(i + 1, m - 1) * n
		for j in n:
			var l := (j + n - 1) % n if wrap else maxi(j - 1, 0)
			var r := (j + 1) % n if wrap else mini(j + 1, n - 1)
			var k := i * n + j
			var v := (p[i * n + r] - p[i * n + l]).cross(p[dn + j] - p[up + j])
			side += v.x * p[k].x + v.z * p[k].z
			nn[k] = v.normalized() if v.length_squared() > 1e-14 else Vector3.UP
	if side < 0.0:
		for k in nn.size():
			nn[k] = -nn[k]
	var cols := n if wrap else n - 1
	var lined: bool = e[9]
	var dk := Boxes.dark(col, 0.72)
	var inner := PackedVector3Array()
	if thick > 0.0:
		inner.resize(p.size())
		for k in p.size():
			inner[k] = p[k] - nn[k] * thick
	for s in (2 if lined else 1):
		var o := b.P.size()
		b.P.append_array(p if s == 0 else inner)
		if s == 1:
			for k in nn.size():
				nn[k] = -nn[k]
		b.N.append_array(nn)
		_fill(b, p.size(), col if s == 0 else dk, uv)
		var flip := (side < 0.0) != (s == 1)
		for i in m - 1:
			for j in cols:
				var a := o + i * n + j
				var c := o + i * n + (j + 1) % n
				if flip:
					b.I.append_array(PackedInt32Array([a, c, c + n, a, c + n, a + n]))
				else:
					b.I.append_array(PackedInt32Array([a, c + n, c, a, a + n, c + n]))
	if thick <= 0.0:
		return
	var bits: int = e[10]
	for q: Array in [[1, 0, 1, n, cols, n], [2, (m - 1) * n, 1, -n, cols, n], [4, 0, n, 1, m - 1, m], [4, n - 1, n, -1, m - 1, m]]:   # [which, first point, step along, step inwards, how many, points]
		if bits & int(q[0]) == 0 or (wrap and q[0] == 4):
			continue
		var o := b.P.size()
		for k: int in q[5]:
			var i: int = q[1] + q[2] * k
			var v := (p[i] - p[i + int(q[3])]).normalized()
			b.P.append(p[i])
			b.P.append(inner[i])
			b.N.append(v)
			b.N.append(v)
		_fill(b, int(q[5]) * 2, col.lerp(dk, 0.5), uv)
		for k: int in q[4]:
			var c: int = o + k * 2
			var d: int = o + ((k + 1) % int(q[5])) * 2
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
static func trunk(prof: Array, col: Color, mat := Boxes.CLOTH, sides := 12, sq := 2.6) -> Array:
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
static func strap(prof: Array, y: float, h: float, off: float, col: Color, tilt := 0.0, lean := 0.0, sides := 12, mat := Boxes.LEATHER, thick := 0.01) -> Array:
	var rows := [PackedVector3Array(), PackedVector3Array()]
	for j in sides:
		var a := PI * 0.5 - TAU * (j + 0.5) / sides      # (the same corners as trunk())
		var at := y + tilt * sin(a) + lean * cos(a)
		for i in 2:
			var p := spot(prof, at, a, off)
			p.y += h * (0.5 - i)
			rows[i].append(p)
	return sheet(rows, col, mat, true, thick, false, 3)


## A strip lying on the front (or back) of the body: path [[y, x, half its width], ...] from the top down.
static func strip(prof: Array, path: Array, off: float, col: Color, mat := Boxes.CLOTH, back := false, thick := 0.008) -> Array:
	var rows := []
	var cols := 2
	for r: Array in path:
		if float(r[2]) > 0.045:      # a broad one bends with the body
			cols = 4
	var fine := [path[0]]
	for i in range(1, path.size()):      # often enough to follow the body
		var n := maxi(1, roundi((float(path[i - 1][0]) - float(path[i][0])) / 0.075))
		for k in n:
			var w := (k + 1.0) / n
			fine.append([lerpf(path[i - 1][0], path[i][0], w), lerpf(path[i - 1][1], path[i][1], w), lerpf(path[i - 1][2], path[i][2], w)])
	for r: Array in fine:
		var row := PackedVector3Array()
		for k in cols:
			var a := angle_at(prof, r[0], float(r[1]) + float(r[2]) * (k * 2.0 / (cols - 1) - 1.0))
			row.append(spot(prof, r[0], PI - a if back else a, off))
		rows.append(row)
	return sheet(rows, col, mat, false, thick, false, 4)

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