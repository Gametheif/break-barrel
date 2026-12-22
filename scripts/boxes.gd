class_name Boxes extends RefCounted
## Builds one ArrayMesh out of many coloured boxes (one draw call, one material).
## Box list format used everywhere: [cx, cy, cz,  sx, sy, sz,  color,  mat?,  rx?, ry?, rz?]
## The material id (see shaders/world.gdshader) is packed into UV.x as mat * 10 + u.

const PLAIN := 0
const SIDING := 1
const ADOBE := 2
const SAND := 3
const CRATE := 4
const GUNWOOD := 5
const PLANKS := 6
const CACTUS := 7
const SHINGLES := 8
const METAL := 9
const ROCK := 10
const CASEHARD := 13   # colour case-hardened steel (11 and 12 are siding and adobe, see the shader)
const CHECKER := 14    # checkered gun wood

const CLOTH := 15      # woven cloth
const LEATHER := 16
const SKIN := 17
const BRASS := 18      # polished, for gun parts
const OLDWOOD := 19    # weathered timber, the grain along the longest side
const PLASTER := 20
const STONE := 21      # loose rock and boulders
const PLANT := 22

const HARD := [SIDING, ADOBE, SAND, SHINGLES, ROCK, 11, 12]   # walls and ground meet flush: their edges stay sharp
const ROUND := 0.22    # how much of a box's thinnest side its rounded edge takes ...
const ROUND_MAX := 0.035   # ... and at most this many metres

static var soft_edges := true   # off: every box is drawn with sharp edges (12 triangles, not 44)
static var _soft := PackedInt32Array()   # triangles of a box over its 24 corners (corner * 3 + axis), clockwise
static var _hard := PackedInt32Array()   # only its six sides

var P := PackedVector3Array()
var N := PackedVector3Array()
var C := PackedColorArray()
var U := PackedVector2Array()
var I := PackedInt32Array()
var keep := false      # remember every box (the level does, so tests can check for overlapping faces)
var kept: Array = []   # Transform3D of each box (unit cube -> box)
var lift := 0.0        # added to every box's height (Level.lifted: things built at y = 0 on higher ground)
var sharp := false     # true: the boxes added from now on keep sharp edges (parts that must meet without a groove)


static func rot_basis(r: Vector3) -> Basis:
	return Basis(Vector3.RIGHT, r.x) * Basis(Vector3.UP, r.y) * Basis(Vector3.BACK, r.z)


static func _sign(corner: int) -> Vector3:
	return Vector3(1 if corner & 1 else -1, 1 if corner & 2 else -1, 1 if corner & 4 else -1)


## Works out the triangle lists once. Each corner of the box is three points, one on each side that meets there.
static func _tables() -> void:
	var at := PackedVector3Array()
	for k in 8:
		for ax in 3:
			var v := _sign(k) * 0.4
			v[ax] = _sign(k)[ax] * 0.5
			at.append(v)
	var quads := []
	for ax in 3:
		var a := 1 << ((ax + 1) % 3)
		var b := 1 << ((ax + 2) % 3)
		for s in [0, 1 << ax]:                    # a side
			quads.append([s * 3 + ax, (s + a) * 3 + ax, (s + a + b) * 3 + ax, (s + b) * 3 + ax])
		for m in [0, a, b, a + b]:                # an edge along ax, between the sides of the other two axes
			var o1 := (ax + 1) % 3
			var o2 := (ax + 2) % 3
			var hi: int = m + (1 << ax)
			quads.append([m * 3 + o1, hi * 3 + o1, hi * 3 + o2, m * 3 + o2])
	var soft := PackedInt32Array()
	var hard := PackedInt32Array()
	for i in quads.size():
		var q: Array = quads[i]
		for t in [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]:
			_wind(at, t, soft)
			if i % 6 < 2:
				_wind(at, t, hard)
	for k in 8:
		_wind(at, [k * 3, k * 3 + 1, k * 3 + 2], soft)
	_hard = hard
	_soft = soft


static func _wind(at: PackedVector3Array, t: Array, out: PackedInt32Array) -> void:
	var mid := at[t[0]] + at[t[1]] + at[t[2]]
	if (at[t[1]] - at[t[0]]).cross(at[t[2]] - at[t[0]]).dot(mid) > 0.0:
		t = [t[0], t[2], t[1]]
	for k: int in t:
		out.append(k)


func add(c: Vector3, s: Vector3, col: Color, mat := 0, rot := Vector3.ZERO) -> void:
	add_xf(Transform3D(rot_basis(rot) * Basis.from_scale(s), c), col, mat)


## One box. Its edges are rounded off a little unless `sharp`, or its material is one of HARD.
func add_xf(xf: Transform3D, col: Color, mat := 0) -> void:
	xf.origin.y += lift
	if keep:
		kept.append(xf)
	if _soft.is_empty():
		_tables()
	var b := xf.basis
	var sz := Vector3(b.x.length(), b.y.length(), b.z.length())
	var small := minf(sz.x, minf(sz.y, sz.z))
	var r := 0.0
	if soft_edges and not sharp and small > 0.004 and not mat in HARD:
		r = minf(small * ROUND, ROUND_MAX)
	var ins := Vector3(0.5 - r / maxf(sz.x, 1e-6), 0.5 - r / maxf(sz.y, 1e-6), 0.5 - r / maxf(sz.z, 1e-6))
	var nx := b.x / maxf(sz.x, 1e-6)
	var ny := b.y / maxf(sz.y, 1e-6)
	var nz := b.z / maxf(sz.z, 1e-6)
	var base := P.size()
	var m := mat * 10.0
	for k in 8:
		var sx := 1.0 if k & 1 else -1.0
		var sy := 1.0 if k & 2 else -1.0
		var sz_ := 1.0 if k & 4 else -1.0
		var x := sx * ins.x
		var y := sy * ins.y
		var z := sz_ * ins.z
		P.append(xf * Vector3(sx * 0.5, y, z))
		N.append(nx * sx)
		U.append(Vector2(m + 0.5 + z * sx, 0.5 + y))
		P.append(xf * Vector3(x, sy * 0.5, z))
		N.append(ny * sy)
		U.append(Vector2(m + 0.5 + (x if sy > 0.0 else z), 0.5 + (z if sy > 0.0 else x)))
		P.append(xf * Vector3(x, y, sz_ * 0.5))
		N.append(nz * sz_)
		U.append(Vector2(m + 0.5 - x * sz_, 0.5 + y))
		for j in 3:
			C.append(col)
	var tris := _soft if r > 0.0 else _hard
	if b.determinant() < 0.0:   # mirrored: the triangles wind the other way
		for i in range(0, tris.size(), 3):
			I.append(base + tris[i])
			I.append(base + tris[i + 2])
			I.append(base + tris[i + 1])
	else:
		for i in tris:
			I.append(base + i)


func commit() -> ArrayMesh:
	var am := ArrayMesh.new()
	if P.is_empty():
		return am
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = P
	arr[Mesh.ARRAY_NORMAL] = N
	arr[Mesh.ARRAY_COLOR] = C
	arr[Mesh.ARRAY_TEX_UV] = U
	arr[Mesh.ARRAY_INDEX] = I
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

## A list may hold boxes, loft() / rod() / lathe() shapes and blob() stones, in any order.
static func mesh(list: Array) -> ArrayMesh:
	var b := Boxes.new()
	b.add_list(list)
	return b.commit()


## Adds a whole list, moved and turned by xf.
func add_list(list: Array, xf := Transform3D.IDENTITY) -> void:
	for e: Array in list:
		if e[3] is Array:
			add_loft(e, xf)
		elif e[3] is String:
			add_blob(xf * Vector3(e[0], e[1], e[2]), e[4], e[5], e[6], e[7], e[8], e[9])
		else:
			var rot := Vector3(e[8], e[9], e[10]) if e.size() > 8 else Vector3.ZERO
			add_xf(xf * Transform3D(rot_basis(rot) * Basis.from_scale(Vector3(e[3], e[4], e[5])), Vector3(e[0], e[1], e[2])),
				e[6], e[7] if e.size() > 7 else 0)


## A smooth shape for box lists: a cross-section swept along a path. rings: [x, y, z, width, height] each, in order;
## the width is across (x), the height square to the path. (On a path along x the width lies along z.)
## square: 2 = round, 4 = rounded box, 8 = nearly a box. The ends are closed flat.
static func loft(rings: Array, col: Color, mat := 0, square := 2.0, sides := 14) -> Array:
	return [0.0, 0.0, 0.0, rings, col, mat, square, sides]


## A round bar from a to b (a log, post, pipe, rail), its ends rounded off a little.
static func rod(a: Vector3, b: Vector3, r0: float, r1: float, col: Color, mat := 0, sides := 10, square := 2.0) -> Array:
	var d := (b - a).normalized()
	var e := minf(minf(r0, r1) * 0.3, a.distance_to(b) * 0.2)
	var rings := []
	for q in [[a, r0 - e * 0.7], [a + d * e, r0], [b - d * e, r1], [b, r1 - e * 0.7]]:
		var v: Vector3 = q[0]
		rings.append([v.x, v.y, v.z, q[1] * 2.0, q[1] * 2.0])
	return loft(rings, col, mat, square, sides)


## A turned shape standing at c: profile [[height, radius], ...] from the bottom up (barrels, bottles, hat crowns).
static func lathe(c: Vector3, profile: Array, col: Color, mat := 0, sides := 14, square := 2.0) -> Array:
	var rings := []
	for q: Array in profile:
		rings.append([c.x, c.y + q[0], c.z, q[1] * 2.0, q[1] * 2.0])
	return loft(rings, col, mat, square, sides)


## A lump of stone of this size: rough 0 = an egg .. 0.4 = craggy. flat: chipped faces, else smooth.
static func blob(c: Vector3, size: Vector3, col: Color, mat := STONE, sd := 0, rough := 0.18, flat := true) -> Array:
	return [c.x, c.y, c.z, "blob", size, col, mat, sd, rough, flat]


static var _ball: Array = []   # [points, triangles] of a 42-point ball


static func _make_ball() -> void:
	var g := (1.0 + sqrt(5.0)) / 2.0
	var pts := PackedVector3Array()
	for v: Vector3 in [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g), Vector3(0, 1, g),
			Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]:
		pts.append(v.normalized())
	var tri := [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	var mids := {}
	var out := PackedInt32Array()
	for i in range(0, tri.size(), 3):
		var m := []
		for j in 3:
			var a: int = tri[i + j]
			var b: int = tri[i + (j + 1) % 3]
			var k := Vector2i(mini(a, b), maxi(a, b))
			if not mids.has(k):
				mids[k] = pts.size()
				pts.append((pts[a] + pts[b]).normalized())
			m.append(mids[k])
		for t in [[tri[i], m[0], m[2]], [tri[i + 1], m[1], m[0]], [tri[i + 2], m[2], m[1]], m]:
			_wind(pts, t, out)
	_ball = [pts, out]


func add_blob(c: Vector3, size: Vector3, col: Color, mat := STONE, sd := 0, rough := 0.18, flat := true) -> void:
	if _ball.is_empty():
		_make_ball()
	c.y += lift
	var rng := RandomNumberGenerator.new()
	rng.seed = sd * 7919 + 17
	var turn := Basis(Vector3.UP, rng.randf() * TAU)
	var pts := PackedVector3Array()
	for v: Vector3 in _ball[0]:
		var w := (turn * v) * (1.0 + rng.randf_range(-rough, rough))
		pts.append(c + w * size * 0.5)
	var tri: PackedInt32Array = _ball[1]
	var uv := Vector2(mat * 10 + 0.5, 0.5)
	if flat:
		for i in range(0, tri.size(), 3):
			var n := (pts[tri[i + 2]] - pts[tri[i]]).cross(pts[tri[i + 1]] - pts[tri[i]]).normalized()
			for j in 3:
				_point(pts[tri[i + j]], n, col, uv)
				I.append(P.size() - 1)
		return
	var nn := PackedVector3Array()
	nn.resize(pts.size())
	for i in range(0, tri.size(), 3):
		var n := (pts[tri[i + 2]] - pts[tri[i]]).cross(pts[tri[i + 1]] - pts[tri[i]])
		for j in 3:
			nn[tri[i + j]] += n
	var base := P.size()
	for i in pts.size():
		_point(pts[i], nn[i].normalized(), col, uv)
	for i in tri:
		I.append(base + i)


func _point(p: Vector3, n: Vector3, col: Color, uv: Vector2) -> void:
	P.append(p)
	N.append(n)
	C.append(col)
	U.append(uv)

func add_loft(e: Array, xf := Transform3D.IDENTITY) -> void:
	var rings: Array = e[3]
	var n: int = e[7]
	var pw: float = 2.0 / float(e[6])
	var uv := Vector2(int(e[5]) * 10 + 0.5, 0.5)
	var up := Vector3(0, lift, 0)
	var nb := xf.basis.inverse().transposed()
	var last := rings.size() - 1
	var mid := PackedVector3Array()
	for r: Array in rings:
		mid.append(Vector3(e[0] + r[0], e[1] + r[1], e[2] + r[2]))
	var round_x := PackedFloat32Array()
	var round_y := PackedFloat32Array()
	for k in n:
		var a := TAU * (k + 0.5) / n
		round_x.append(signf(cos(a)) * pow(absf(cos(a)), pw) * 0.5)
		round_y.append(signf(sin(a)) * pow(absf(sin(a)), pw) * 0.5)
	var g := PackedVector3Array()
	for i in rings.size():
		var t := (mid[mini(i + 1, last)] - mid[maxi(i - 1, 0)]).normalized()
		var wx := Vector3.BACK if absf(t.x) > 0.9 else Vector3.RIGHT
		wx = (wx - t * wx.dot(t)).normalized()
		var hy := t.cross(wx)
		for k in n:
			g.append(mid[i] + wx * (round_x[k] * float(rings[i][3])) + hy * (round_y[k] * float(rings[i][4])))
	var base := P.size()
	for i in rings.size():
		for k in n:
			var along := g[mini(i + 1, last) * n + k] - g[maxi(i - 1, 0) * n + k]
			var nn := along.cross(g[i * n + (k + 1) % n] - g[i * n + (k + n - 1) % n])
			if nn.dot(g[i * n + k] - mid[i]) < 0.0:
				nn = -nn
			_point(xf * g[i * n + k] + up, (nb * nn).normalized(), e[4], uv)
	for i in last:
		for k in n:
			var a := i * n + k
			var b := i * n + (k + 1) % n
			_side(base + a, base + b, base + b + n)
			_side(base + a, base + b + n, base + a + n)
	for end in [[0, 1], [last, last - 1]]:
		var out := (nb * (mid[end[0]] - mid[end[1]])).normalized()
		var c := P.size()
		_point(xf * mid[end[0]] + up, out, e[4], uv)
		for k in n:
			_point(xf * g[end[0] * n + k] + up, out, e[4], uv)
		for k in n:
			_side(c, c + 1 + k, c + 1 + (k + 1) % n)


## A triangle of points already added, wound to face the way their normals point.
func _side(a: int, b: int, c: int) -> void:
	if (P[b] - P[a]).cross(P[c] - P[a]).dot(N[a] + N[b] + N[c]) > 0.0:
		var t := b
		b = c
		c = t
	I.append(a)
	I.append(b)
	I.append(c)

static func jit(c: Color, amt: float) -> Color:
	var k := 1.0 + randf_range(-amt, amt)
	return Color(c.r * k, c.g * k, c.b * k)


static func dark(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k)


# ---------------------------------------------------------------- hollow turned shapes (added for the player's guns)

## A turned shape with a real inside (gun barrels, bells, pans): the profile [[along, radius, colour?], ...] goes round the
## axis from c. Walk it so that the outside is passed going along the axis and the inside coming back. A colour on a point
## paints the stretch that starts there. facet: flat sides (sides = 8 is an octagon with a flat on top).
## Not for box lists: add_turned() it.
func add_turned(c: Vector3, axis: Vector3, prof: Array, col: Color, mat := 0, sides := 16, facet := false, xf := Transform3D.IDENTITY) -> void:
	axis = axis.normalized()
	var u := Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.BACK
	u = (u - axis * u.dot(axis)).normalized()
	var v := axis.cross(u)
	var uv := Vector2(mat * 10 + 0.5, 0.5)
	var up := Vector3(0, lift, 0)
	var nb := xf.basis.inverse().transposed()
	var segs := []   # normal of each stretch: x = outwards, y = along the axis
	for i in prof.size() - 1:
		segs.append(Vector2(float(prof[i + 1][0]) - float(prof[i][0]), float(prof[i][1]) - float(prof[i + 1][1])).normalized())
	for i in segs.size():
		var n0: Vector2 = segs[i]
		var n1: Vector2 = segs[i]
		if i > 0 and n0.dot(segs[i - 1]) > 0.75:    # shallow bends are smooth, sharp ones keep their edge
			n0 = (n0 + segs[i - 1]).normalized()
		if i < segs.size() - 1 and n1.dot(segs[i + 1]) > 0.75:
			n1 = (n1 + segs[i + 1]).normalized()
		var cc: Color = prof[i][2] if (prof[i] as Array).size() > 2 else col
		var base := P.size()
		for k in sides:
			for j in 2:
				var a := TAU * (k + j + 0.5) / sides
				var an := TAU * (k + 1.0) / sides if facet else a
				var d := u * cos(a) + v * sin(a)
				var dn := u * cos(an) + v * sin(an)
				_point(xf * (c + axis * float(prof[i][0]) + d * float(prof[i][1])) + up, (nb * (dn * n0.x + axis * n0.y)).normalized(), cc, uv)
				_point(xf * (c + axis * float(prof[i + 1][0]) + d * float(prof[i + 1][1])) + up, (nb * (dn * n1.x + axis * n1.y)).normalized(), cc, uv)
			var q := base + k * 4
			if float(prof[i][1]) > 1e-5:
				_side(q, q + 2, q + 1)
			if float(prof[i + 1][1]) > 1e-5:
				_side(q + 1, q + 2, q + 3)
