extends RefCounted
## Set piece "graveyard" (features.gd): a fenced boot hill beside the road in one section, with wooden
## crosses and stone headstones (low cover), dirt mounds and a dead tree. Its dead rise when you come
## near: zombie cowboys (enemy_zombie.gd) climb out of the graves and shamble at you to claw you.
##
## Generator: the plot is a block of "+" cells (solid to the route check, so the 2-wide route goes past
## it) beside the 3-wide path, a free cell between them, on the side the path is not. In the game the
## plot is open ground inside a low picket fence with a gate gap facing the road.
## Zombies are section markers (so the section only clears once they are dead), spawned buried
## when the section starts; their marker y is below ground so the spawn swirl doesn't show.

const WOOD := Color(0.46, 0.38, 0.3)        # sun-bleached grey-brown boards
const DARK_WOOD := Color(0.3, 0.24, 0.18)
const STONE := Color(0.6, 0.58, 0.54)
const DIRT := Color(0.52, 0.37, 0.24)
const TREE := Color(0.3, 0.25, 0.21)
const FENCE_IN := 0.15                       # the fence stands this far inside the plot's cells
const GATE := 1.3                            # gap in the fence facing the road (m)
const COL_W := 1.15                          # grave spacing across (x) and along (z)
const ROW_L := 2.2
const OK_CELLS := [".", "^", "C", "O", "X", "1", "2", "F", "W"]   # what the plot may be laid over (no buildings)


## Generator side: a 5-7 x 5-7 cell plot next to the path in any section.
static func place(gen: LevelGen) -> Dictionary:
	var rng := gen.rng
	for t in 300:
		var k := rng.randi_range(0, 4)
		var w := rng.randi_range(5, 7) if t < 200 else 5
		var h := rng.randi_range(5, 7) if t < 200 else 5
		var r0: int = gen.seg[k][0] + 1
		var r1: int = gen.seg[k][1] - h - (4 if k == 0 else 1)   # (the outskirts: not on the start)
		if r1 < r0:
			continue
		var z0 := rng.randi_range(r0, r1)
		var lo := LevelGen.W
		var hi := 0
		for j in range(z0, z0 + h):
			lo = mini(lo, int(gen.spine.get(j, LevelGen.W / 2)))
			hi = maxi(hi, int(gen.spine.get(j, LevelGen.W / 2)))
		var east := rng.randf() < 0.5
		# the path is 3 wide (spine +-1); the fence right beside it or a cell further out
		var x0 := hi + 2 + rng.randi_range(0, 2) if east else lo - 2 - rng.randi_range(0, 2) - (w - 1)
		if x0 < 1 or x0 + w - 1 > LevelGen.W - 2:
			continue
		# every cell open ground, canyon rock or a loose prop (the plot may cut back into the canyon wall and
		# clear crates, barrels, cacti: they are solid to the route anyway, and the route is checked again), none
		# on the reserved path, at least half of it open ground
		var cells := []
		var open := 0
		for j in range(z0, z0 + h):
			for i in range(x0, x0 + w):
				var c: String = gen.g[j][i]
				if gen.res.has(Vector2i(i, j)) or not (c in OK_CELLS):
					cells.clear()
					break
				open += 0 if c == "^" else 1
				cells.append([Vector2i(i, j), "+"])
			if cells.is_empty():
				break
		if cells.is_empty() or open * 2 < w * h:
			continue
		# the gate (middle of the road-side fence) opens onto ground that leads to the path: loose props
		# there are cleared away (solid to open never hurts the route), rock or a building there: no
		var gate_x := x0 - 1 if east else x0 + w
		var front := []
		var path_x: int = hi + 1 if east else lo - 1
		for j in range(z0 + h / 2 - 1, z0 + (h + 1) / 2 + 1):
			for i in range(mini(gate_x, path_x), maxi(gate_x, path_x) + 1):
				var c: String = gen.g[j][i]
				if c == "^" or not (c in OK_CELLS):
					front = [null]
				elif c != "." and c != "W":
					front.append(Vector2i(i, j))
		if front.has(null) or not _claim(gen, cells):
			continue
		for p: Vector2i in front:
			gen.g[p.y][p.x] = "."
			if not gen.walk.is_empty():
				gen.walk[p.y * LevelGen.W + p.x] = 1
		return {"rect": Rect2i(x0, z0, w, h), "gate": -1 if east else 1, "seed": rng.randi(), "n": rng.randi_range(4, 7)}
	return {}


## Writes the cells, keeps them only if the 2-wide route to the tower survives (like gen._try, but rock
## and crowded neighbours are allowed: the plot only ever turns open ground or rock into solid).
static func _claim(gen: LevelGen, cells: Array) -> bool:
	var was := []
	for c in cells:
		var p: Vector2i = c[0]
		was.append(gen.g[p.y][p.x])
		gen.g[p.y][p.x] = c[1]
		if not gen.walk.is_empty():
			gen.walk[p.y * LevelGen.W + p.x] = 0
	if gen._route_ok():
		return true
	for n in cells.size():
		var p: Vector2i = cells[n][0]
		gen.g[p.y][p.x] = was[n]
		if not gen.walk.is_empty():
			gen.walk[p.y * LevelGen.W + p.x] = 1 if String(was[n]) in LevelGen.WALK else 0
	return false


## Level side. data: rect (cells), gate (-1: the gate is on the west side, 1: east), seed, n (zombies).
static func build(lv: Level, data: Dictionary, bx: ChunkBoxes, _glow: ChunkBoxes) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.seed)
	var r: Rect2i = data.rect
	var gd: int = data.gate
	var x0 := r.position.x + FENCE_IN
	var x1 := r.end.x - FENCE_IN
	var z0 := r.position.y + FENCE_IN
	var z1 := r.end.y - FENCE_IN
	var gx := x0 if gd < 0 else x1                       # the fence line with the gate in it
	var gz := (z0 + z1) / 2.0 + rng.randf_range(-0.3, 0.3)
	# trodden dirt inside the fence (a little darker than the sand)
	bx.add(Vector3((x0 + x1) / 2.0, 0.012, (z0 + z1) / 2.0), Vector3(x1 - x0 - 0.1, 0.024, z1 - z0 - 0.1), _tone(_dice(Vector3(x0, 0, z0)), Color(0.78, 0.6, 0.42), 0.03), Boxes.SAND)
	_fence(lv, bx, rng, Vector3(x0, 0, z0), Vector3(x1, 0, z0), -1.0)
	_fence(lv, bx, rng, Vector3(x0, 0, z1), Vector3(x1, 0, z1), -1.0)
	var gate_side := Vector3(gx, 0, 0)
	var far_x := x1 if gd < 0 else x0
	_fence(lv, bx, rng, Vector3(far_x, 0, z0), Vector3(far_x, 0, z1), -1.0)
	_fence(lv, bx, rng, Vector3(gx, 0, z0), Vector3(gx, 0, gz - GATE / 2.0), -1.0)
	_fence(lv, bx, rng, Vector3(gx, 0, gz + GATE / 2.0), Vector3(gx, 0, z1), -1.0)
	_gate_posts(bx, rng, gate_side.x, gz, gd)
	# graves in columns (x) and rows (z), the headstone at the north end; an aisle along the gate side
	var ax0 := x0 + (1.05 if gd < 0 else 0.45)
	var ax1 := x1 - (0.45 if gd < 0 else 1.05)
	var cols := maxi(1, int((ax1 - ax0) / COL_W + 0.01))
	var rows := maxi(1, int((z1 - z0 - 0.3) / ROW_L + 0.01))
	var slots := []
	var sx := (ax1 - ax0) / cols
	var sz := (z1 - z0 - 0.3) / rows
	for ri in rows:
		for ci in cols:
			slots.append(Vector3(ax0 + sx * (ci + 0.5), 0, z0 + 0.15 + sz * ri + (sz - 1.75) / 2.0))
	# the dead tree: in the aisle along the gate side, in the corner furthest from the gate
	var tz := z0 + 0.5 if gz - z0 > z1 - gz else z1 - 0.5
	_tree(lv, bx, rng, Vector3(gx - gd * 0.5, 0, tz))
	var graves := []
	for s: Vector3 in slots:
		var head := s + Vector3(rng.randf_range(-0.05, 0.05), 0, 0.12)
		if rng.randf() < 0.5:
			_headstone(lv, bx, rng, head)
		else:
			_cross(lv, bx, rng, head)
		var mound := s + Vector3(rng.randf_range(-0.04, 0.04), 0, 0.95)
		_mound(bx, rng, mound)
		graves.append(mound)
	# the dead: on n of the graves (the rest stay quiet)
	var idx := range(graves.size())
	for i in range(idx.size() - 1, 0, -1):   # shuffle with this graveyard's own rng
		var j := rng.randi_range(0, i)
		var tmp: int = idx[i]
		idx[i] = idx[j]
		idx[j] = tmp
	var n := mini(int(data.n), graves.size())
	var raised := []
	for i in n:
		var g: Vector3 = graves[idx[i]]
		raised.append(g)
		lv.markers.append({"pos": Vector3(g.x, -2.0, g.z), "type": "zombie", "sec": Level.section_of_row(g.z),
			"roof": true, "feat": "graveyard"})   # (roof: not a g/r/b map cell; the zombie ignores it)
	data["graves"] = graves
	data["raised"] = raised
	data["gate_pos"] = Vector3(gx, 0, gz)
	data["gate_out"] = Vector3(gx + gd * 0.9, 0, gz)   # just outside the gap, on the road side


# ------------------------------------------------------------------------------------- what it is made of
# `rng` decides sizes, places and who rises: its calls stay as they are. Everything that is only looks rolls `_dice`.

static func _dice(p: Vector3) -> RandomNumberGenerator:
	var g := RandomNumberGenerator.new()
	g.seed = hash(Vector3i(p * 100.0))
	return g


static func _made() -> Boxes:
	var b := Boxes.new()
	b.keep = true
	return b


static func _tone(g: RandomNumberGenerator, col: Color, amt: float) -> Color:
	return Boxes.dark(col, 1.0 + g.randf_range(-amt, amt))


## A run of weathered picket fence from a to b (straight along x or z), with collision.
static func _fence(lv: Level, bx: ChunkBoxes, rng: RandomNumberGenerator, a: Vector3, b: Vector3, _unused: float) -> void:
	var d := b - a
	var len := d.length()
	if len < 0.2:
		return
	var u := d / len
	var along_x := absf(u.x) > 0.5
	var mid := (a + b) / 2.0
	var side := Vector3(-u.z, 0, u.x) * 0.045
	var g := _dice(mid)
	var posts := maxi(1, int(len / 1.6))
	for rail_y in [0.34, 0.74]:      # split rails, sagging a little from post to post
		var y: float = rail_y + rng.randf_range(-0.02, 0.02)
		rng.randf_range(0, 1)
		rng.randf_range(0, 1)
		var col := _tone(g, WOOD, 0.08)
		for k in posts:
			var p := a + u * (len * k / posts) + Vector3.UP * (y + g.randf_range(-0.02, 0.02))
			var q := a + u * (len * (k + 1) / posts) + Vector3.UP * (y + g.randf_range(-0.02, 0.02))
			Houses._bar(bx, p, q, g.randf_range(0.028, 0.036), g.randf_range(0.024, 0.032), col, Boxes.OLDWOOD, 5, 0)
	for k in posts + 1:
		var p := a + u * (len * k / posts)
		var ph := rng.randf_range(0.95, 1.08)
		var lean := Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.05, 0.05))
		rng.randf_range(0, 1)
		_post(bx, g, p, p + (lean + Vector3.UP) * ph, 0.062)
	# pickets: some missing, some leaning or snapped short
	var n := int(len / 0.2)
	for k in n:
		if rng.randf() < 0.14:
			continue
		var p := a + u * ((k + 0.5) * len / n) + side
		var ph := rng.randf_range(0.82, 0.92)
		var whole := rng.randf() >= 0.1
		var rot := Vector3(rng.randf_range(-0.06, 0.06), (0.0 if along_x else PI / 2.0) + rng.randf_range(-0.05, 0.05), rng.randf_range(-0.09, 0.09))
		_picket(bx, g, Transform3D(Boxes.rot_basis(rot), p), ph if whole else ph * 0.55, whole)
	var bs := BoxShape3D.new()
	bs.size = Vector3(len if along_x else 0.12, 1.0, 0.12 if along_x else len)
	lv._shape(bs, mid + Vector3(0, 0.5, 0))


## A round post with a weathered, sloping head.
static func _post(bx: ChunkBoxes, g: RandomNumberGenerator, foot: Vector3, top: Vector3, r: float) -> void:
	var col := _tone(g, Boxes.dark(DARK_WOOD, 1.25), 0.12)
	var up := (top - foot).normalized()
	Houses._bar(bx, foot - up * 0.08, top - up * r * 0.8, r * 1.08, r * 0.94, col, Boxes.OLDWOOD, 7, 0)
	Houses._bar(bx, top - up * r * 0.8, top, r * 0.94, r * 0.35, Boxes.dark(col, 1.25), Boxes.OLDWOOD, 7, 2)


## One picket, sawn to a point; or snapped off, splintered.
static func _picket(bx: ChunkBoxes, g: RandomNumberGenerator, xf: Transform3D, h: float, whole: bool) -> void:
	var w := g.randf_range(0.038, 0.048)
	var top := PackedVector2Array([Vector2(-w, h - 0.075), Vector2(g.randf_range(-0.006, 0.006), h), Vector2(w, h - 0.075)])
	if not whole:
		top = PackedVector2Array([Vector2(-w, h - 0.02), Vector2(-w * 0.2, h - 0.1), Vector2(w, h + 0.03)])
	var b := Boxes.new()
	b.add_slab(top, PackedVector2Array([Vector2(-w, -0.05), Vector2(0, -0.05), Vector2(w, -0.05)]), Vector3(0, 0, 0.012), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.024, _tone(g, Boxes.dark(WOOD, 1.18), 0.14))
	Boxes.put_in(bx, b, xf)


## Two tall posts at the gap, a log across them with the yard's name hung from it, and the gate leaf standing open outwards.
static func _gate_posts(bx: ChunkBoxes, rng: RandomNumberGenerator, x: float, z: float, gd: int) -> void:
	var g := _dice(Vector3(x, 0, z))
	const HIGH := 2.42
	for s in [-1.0, 1.0]:
		for k in 3:
			rng.randf_range(0, 1)
		var foot := Vector3(x, 0, z + s * GATE / 2.0)
		_post(bx, g, foot, foot + Vector3(g.randf_range(-0.04, 0.04), HIGH, 0), 0.085)
		for k in 4:      # stones packed round its foot
			var a := k * TAU / 4.0 + g.randf()
			_clod(bx, g, foot + Vector3(cos(a) * 0.13, 0.03, sin(a) * 0.13), g.randf_range(0.05, 0.08), Boxes.dark(STONE, 0.85), Boxes.STONE)
	Houses._bar(bx, Vector3(x, HIGH - 0.17, z - GATE / 2.0 - 0.34), Vector3(x, HIGH - 0.12, z + GATE / 2.0 + 0.36), 0.066, 0.055, _tone(g, DARK_WOOD, 0.08), Boxes.OLDWOOD, 8, 3, Color(0.58, 0.45, 0.31))
	# the board, a little askew, on two short chains
	var sign := _made()
	var tilt := g.randf_range(-0.035, 0.035)
	sign.add(Vector3.ZERO, Vector3(1.06, 0.25, 0.035), _tone(g, WOOD, 0.05), Boxes.OLDWOOD)
	for s in [-1.0, 1.0]:
		sign.add_bar(Vector3(s * 0.43, 0.1, 0.024), Vector3(s * 0.43, 0.25 - s * tilt * 0.4, 0.024), 0.009, 0.009, Level.IRON, Boxes.METAL, 4, 0)
	for n: float in [1.0, -1.0]:
		Houses._text(sign, {"c": Vector3.ZERO, "t": Vector3(n, 0, 0), "n": Vector3(0, 0, n)}, "BOOT HILL", 0, 0, 0.0225, 0.9, 0.15, Color(0.16, 0.12, 0.09))
	Boxes.put_in(bx, sign, Transform3D(Basis(Vector3.UP, gd * PI / 2.0) * Basis(Vector3.BACK, tilt), Vector3(x, HIGH - 0.44, z)))
	# the leaf: hinged on the south post, swung out towards the road
	var hinge := Vector3(x, 0, z + GATE / 2.0)
	var a := 1.1 + rng.randf_range(0.0, 0.3)
	for k in 5:
		rng.randf_range(0, 1)
	var leaf := GATE * 0.9
	var xf := Transform3D(Basis(Vector3(gd * sin(a), 0, -cos(a)), Vector3.UP, Vector3(gd * sin(a), 0, -cos(a)).cross(Vector3.UP)), hinge)
	var f := _made()
	for y in [0.3, 0.75]:
		f.add(Vector3(leaf / 2.0 + 0.08, y, 0), Vector3(leaf, 0.07, 0.035), _tone(g, WOOD, 0.06), Boxes.OLDWOOD, Vector3(0, 0, -0.02))
		f.add_bar(Vector3(0.02, y, 0.024), Vector3(0.34, y - 0.006, 0.026), 0.016, 0.008, Level.IRON, Boxes.METAL, 4, 3)     # strap hinges
	f.add(Vector3(leaf / 2.0 + 0.08, 0.52, -0.004), Vector3(1.16, 0.06, 0.024), _tone(g, WOOD, 0.06), Boxes.OLDWOOD, Vector3(0, 0, 0.36))
	Boxes.put_in(bx, f, xf)
	for k in 6:
		_picket(bx, g, xf * Transform3D(Basis(Vector3.BACK, g.randf_range(-0.03, 0.03)), Vector3(0.14 + k * (leaf - 0.12) / 5.0, 0.07, -0.034)), g.randf_range(0.82, 0.88), k != 3)


## A chipped lump of earth or stone.
static func _clod(bx: ChunkBoxes, g: RandomNumberGenerator, p: Vector3, r: float, col: Color, mat: int) -> void:
	var s := Rocks.Soup.new()
	Rocks.stone(s, Vector3.ZERO, Vector3(r, r * 0.75, r * 0.9), _tone(g, col, 0.1), g)
	var b := Boxes.new()
	s.put(b, mat)
	Boxes.put_in(bx, b, Transform3D(Basis.IDENTITY, p))


## A slab cut from stone or board: its outline (going round it once, the middle in sight of every point), `thick` through at
## z, with a bevelled edge on the front (+z).
static func _cut(b: Boxes, line: PackedVector2Array, z: float, thick: float, bevel: float, col: Color, mat: int) -> void:
	var mid := Vector2.ZERO
	for v in line:
		mid += v / line.size()
	var uv := Vector2(mat * 10 + 0.5, 3.0 if mat == Boxes.OLDWOOD else 0.5)
	var zf := z + thick / 2.0
	var zb := z - thick / 2.0
	var n := line.size()
	for k in n:
		var p := line[k]
		var q := line[(k + 1) % n]
		var pi := p.move_toward(mid, bevel)
		var qi := q.move_toward(mid, bevel)
		var o := Vector3((p + q).x / 2.0 - mid.x, (p + q).y / 2.0 - mid.y, 0)
		var nn := Vector3((q - p).y, -(q - p).x, 0)
		nn = nn if nn.dot(o) > 0.0 else -nn
		var h0 := Vector3(mid.x, mid.y, zf)
		b.add_quad(h0, Vector3(pi.x, pi.y, zf), Vector3(qi.x, qi.y, zf), h0, Vector3.BACK, col, uv)
		b.add_quad(Vector3(p.x, p.y, zf - bevel), Vector3(q.x, q.y, zf - bevel), Vector3(qi.x, qi.y, zf), Vector3(pi.x, pi.y, zf), nn.normalized() + Vector3.BACK, Boxes.dark(col, 1.06), uv)
		b.add_quad(Vector3(p.x, p.y, zb), Vector3(q.x, q.y, zb), Vector3(q.x, q.y, zf - bevel), Vector3(p.x, p.y, zf - bevel), nn, Boxes.dark(col, 0.95), uv)
		h0.z = zb
		b.add_quad(h0, Vector3(p.x, p.y, zb), Vector3(q.x, q.y, zb), h0, Vector3.FORWARD, Boxes.dark(col, 0.9), uv)


## The outline of a stone or board of half width w, h high: round-topped, with shoulders, pointed, or broken off.
static func _outline(g: RandomNumberGenerator, kind: int, w: float, h: float) -> PackedVector2Array:
	var line := PackedVector2Array([Vector2(-w * 1.02, -0.12), Vector2(-w * 1.02, h * 0.3)])
	match kind:
		0:
			var ry := minf(w, h * 0.42)
			for k in 9:
				var a := PI - PI * k / 8.0
				line.append(Vector2(cos(a) * w, h - ry + sin(a) * ry))
		1:
			var r := w * 0.72
			line.append(Vector2(-w, h - r * 0.62 - 0.05))
			for k in 7:
				var a := PI - PI * k / 6.0
				line.append(Vector2(cos(a) * r, h - r * 0.62 + sin(a) * r * 0.62))
			line.append(Vector2(w, h - r * 0.62 - 0.05))
		2:
			for q in [[1.0, 0.36], [0.9, 0.22], [0.6, 0.085], [0.0, 0.0], [-0.6, 0.085], [-0.9, 0.22], [-1.0, 0.36]]:
				line.append(Vector2(-w * float(q[0]), h - float(q[1]) * w * 1.5))
		3:
			for q in [[1.0, 0.04], [0.55, 0.0], [0.3, 0.05], [0.05, 0.09], [-0.2, 0.2], [-0.55, 0.22], [-0.7, 0.3], [-1.0, 0.33]]:
				line.append(Vector2(-w * float(q[0]), h - float(q[1]) + g.randf_range(-0.012, 0.012)))
	line.append(Vector2(w * 1.02, h * 0.3))
	line.append(Vector2(w * 1.02, -0.12))
	return line


## A name cut into the front of it: RIP, and lines too worn to read.
static func _writing(b: Boxes, g: RandomNumberGenerator, y: float, z: float, w: float, col: Color) -> void:
	Houses._text(b, {"c": Vector3.ZERO, "t": Vector3.RIGHT, "n": Vector3.BACK}, "RIP", 0, y, z, w * 1.05, 0.13, col)
	var uv := Vector2(0.5, 0.5)
	for k in 3:
		var u := w * g.randf_range(0.35, 0.62)
		var v := y - 0.125 - k * 0.05
		b.add_quad(Vector3(-u, v, z), Vector3(u, v, z), Vector3(u, v + 0.013, z), Vector3(-u, v + 0.013, z), Vector3.BACK, col, uv)


## A square block standing on the ground, narrowing: [[height, half as wide, half as deep], ...] from the bottom up.
static func _block(b: Boxes, prof: Array, col: Color) -> void:
	var uv := Vector2(Boxes.STONE * 10 + 0.5, 0.5)
	for n in prof.size() - 1:
		var q: Array = prof[n]
		var r: Array = prof[n + 1]
		for k in 4:
			var o := Vector3(0, 0, 1).rotated(Vector3.UP, k * PI / 2.0)
			var t := Vector3(1, 0, 0).rotated(Vector3.UP, k * PI / 2.0)
			var s0 := Vector3(q[1], 0, q[2])
			var s1 := Vector3(r[1], 0, r[2])
			var up := o + Vector3.UP * (3.0 if float(r[0]) - float(q[0]) < 0.005 else (float(q[1]) - float(r[1])) / (float(r[0]) - float(q[0])))
			b.add_quad((o - t) * s0 + Vector3.UP * q[0], (o + t) * s0 + Vector3.UP * q[0], (o + t) * s1 + Vector3.UP * r[0], (o - t) * s1 + Vector3.UP * r[0], up, col, uv)
	var e: Array = prof[prof.size() - 1]
	b.add_quad(Vector3(-e[1], e[0], -e[2]), Vector3(e[1], e[0], -e[2]), Vector3(e[1], e[0], e[2]), Vector3(-e[1], e[0], e[2]), Vector3.UP, col, uv)


## A stone headstone (low cover), set a little crooked: a slab with one of four tops, a stone cross or a stubby obelisk.
static func _headstone(lv: Level, bx: ChunkBoxes, rng: RandomNumberGenerator, p: Vector3) -> void:
	var w := rng.randf_range(0.46, 0.58)
	var h := rng.randf_range(0.6, 0.78)
	var rot := Vector3(rng.randf_range(-0.12, 0.1), rng.randf_range(-0.15, 0.15), rng.randf_range(-0.08, 0.08))
	var g := _dice(p)
	var col := _tone(g, STONE.lerp([Color(0.66, 0.62, 0.55), Color(0.52, 0.52, 0.52), Color(0.68, 0.55, 0.44)][g.randi_range(0, 2)], 0.6), 0.06)
	var ink := Boxes.dark(col, 0.5)
	var b := _made()
	var kind := g.randi_range(0, 6)
	if kind <= 4:
		_cut(b, _outline(g, kind % 4, w / 2.0, h + 0.03), 0.0, 0.13, 0.02, col, Boxes.STONE)
		_writing(b, g, h * 0.62 if kind != 3 else h * 0.5, 0.0705, w / 2.0, ink)
		if kind < 3 and g.randf() < 0.6:
			_block(b, [[-0.1, w * 0.58, 0.13], [0.07, w * 0.58, 0.13], [0.1, w * 0.54, 0.1]], Boxes.dark(col, 0.9))
	elif kind == 5:      # a cross on two steps
		_block(b, [[-0.1, w * 0.5, 0.15], [0.09, w * 0.5, 0.15], [0.092, w * 0.36, 0.115], [0.2, w * 0.35, 0.11]], Boxes.dark(col, 0.93))
		var top := h + 0.05
		_cut(b, PackedVector2Array([Vector2(-0.085, 0.15), Vector2(-0.055, top - 0.22), Vector2(-0.08, top), Vector2(0.08, top), Vector2(0.055, top - 0.22), Vector2(0.085, 0.15)]), 0.0, 0.12, 0.014, col, Boxes.STONE)
		_cut(b, PackedVector2Array([Vector2(-w * 0.42, top - 0.27), Vector2(-w * 0.42, top - 0.11), Vector2(0, top - 0.145), Vector2(w * 0.42, top - 0.11), Vector2(w * 0.42, top - 0.27), Vector2(0, top - 0.235)]), 0.003, 0.102, 0.012, Boxes.dark(col, 1.04), Boxes.STONE)
	else:                # an obelisk
		var top := h + 0.12
		_block(b, [[-0.1, w * 0.5, 0.17], [0.09, w * 0.5, 0.17], [0.12, w * 0.45, 0.15], [0.122, 0.16, 0.13], [0.2, 0.155, 0.125], [0.202, 0.13, 0.105], [top - 0.1, 0.09, 0.075], [top, 0.008, 0.008]], col)
		var uv := Vector2(0.5, 0.5)
		for k in 3:
			var y := 0.42 - k * 0.055
			var z := lerpf(0.105, 0.075, (y - 0.2) / (top - 0.3)) + 0.006
			b.add_quad(Vector3(-0.06, y, z), Vector3(0.06, y, z), Vector3(0.06, y + 0.014, z - 0.001), Vector3(-0.06, y + 0.014, z - 0.001), Vector3.BACK, ink, uv)
	Boxes.put_in(bx, b, Transform3D(Basis.from_euler(rot), p))
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, h, 0.16)
	lv._shape(bs, p + Vector3(0, h / 2.0, 0))


## A wooden marker, leaning: a sawn cross, one of two lashed branches, or a painted board.
static func _cross(lv: Level, bx: ChunkBoxes, rng: RandomNumberGenerator, p: Vector3) -> void:
	var h := rng.randf_range(0.95, 1.15)
	var rot := Vector3(rng.randf_range(-0.14, 0.12), rng.randf_range(-0.25, 0.25), rng.randf_range(-0.16, 0.16))
	var g := _dice(p)
	var col := _tone(g, WOOD, 0.12)
	var b := _made()
	var y := h * 0.72
	match g.randi_range(0, 2):
		0:
			b.add(Vector3(0, h / 2.0 - 0.05, 0), Vector3(0.095, h + 0.1, 0.055), col, Boxes.OLDWOOD)
			b.add(Vector3(0, y, 0.034), Vector3(0.52, 0.09, 0.04), Boxes.dark(col, 1.12), Boxes.OLDWOOD, Vector3(0, 0, g.randf_range(-0.07, 0.07)))
			for q in [Vector2(-0.02, 0.018), Vector2(0.02, -0.018)]:
				b.add_bar(Vector3(q.x, y + q.y, 0.045), Vector3(q.x, y + q.y, 0.06), 0.008, 0.008, Level.IRON, Boxes.METAL, 5, 2)
		1:
			b.add_bar(Vector3(0.01, -0.1, 0), Vector3(-0.012, h * 0.55, 0.006), 0.042, 0.037, col, Boxes.OLDWOOD, 7, 0)
			b.add_bar(Vector3(-0.012, h * 0.55, 0.006), Vector3(0.012, h, 0), 0.037, 0.03, col, Boxes.OLDWOOD, 7, 2, Color(0.62, 0.5, 0.36))
			b.add_bar(Vector3(-0.27, y - 0.02, 0.05), Vector3(0.25, y + 0.025, 0.055), 0.031, 0.025, Boxes.dark(col, 0.9), Boxes.OLDWOOD, 7, 3, Color(0.62, 0.5, 0.36))
			for sd in [-1.0, 1.0]:
				for k in 2:
					var o := Vector3(0, (k - 0.5) * 0.024, 0)
					b.add_bar(Vector3(-0.045 * sd, y - 0.042, 0.066) + o, Vector3(0.045 * sd, y + 0.046, 0.092) + o, 0.011, 0.011, Color(0.68, 0.56, 0.38), Boxes.CLOTH, 5, 3)
		2:
			var tall := h * 0.93
			_cut(b, _outline(g, 0 if g.randf() < 0.6 else 2, 0.16, tall), 0.0, 0.045, 0.01, col, Boxes.OLDWOOD)
			_writing(b, g, tall * 0.74, 0.0275, 0.15, Color(0.17, 0.13, 0.1))
	Boxes.put_in(bx, b, Transform3D(Basis.from_euler(rot), p))
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.12, h, 0.1)
	lv._shape(bs, p + Vector3(0, h / 2.0, 0))


## A heaped mound over a grave (no collision: you walk over it), with a few clods; some are ringed with stones.
static func _mound(bx: ChunkBoxes, rng: RandomNumberGenerator, p: Vector3) -> void:
	var ry := rng.randf_range(-0.06, 0.06)
	var g := _dice(p)
	var col := _tone(g, DIRT, 0.08)
	var s := Rocks.Soup.new()
	const SIDES := 14
	var rings := []
	for q in [[1.0, -0.05, 0.92], [0.86, 0.085, 0.95], [0.6, 0.175, 1.03], [0.28, 0.21, 1.1]]:
		var ring := []
		for k in SIDES:
			var a := TAU * k / SIDES
			var ca := signf(cos(a)) * pow(absf(cos(a)), 0.75)
			var sa := signf(sin(a)) * pow(absf(sin(a)), 0.75)
			var r: float = float(q[0]) * g.randf_range(0.94, 1.06)
			ring.append([Vector3(ca * 0.36 * r, float(q[1]) + g.randf_range(-0.016, 0.016), sa * 0.69 * r), Vector3(ca * 0.8, 0.7, sa * 0.5) * 0.8, Boxes.dark(col, float(q[2]) * g.randf_range(0.95, 1.05))])
		rings.append(ring)
	for n in 3:
		for k in SIDES:
			var a: Array = rings[n][k]
			var b: Array = rings[n][(k + 1) % SIDES]
			var c: Array = rings[n + 1][(k + 1) % SIDES]
			var e: Array = rings[n + 1][k]
			s.tri(a[0], b[0], c[0], a[2], b[2], c[2], a[1], b[1], c[1])
			s.tri(a[0], c[0], e[0], a[2], c[2], e[2], a[1], c[1], e[1])
	for k in SIDES:
		var a: Array = rings[3][k]
		var b: Array = rings[3][(k + 1) % SIDES]
		s.tri(a[0], b[0], Vector3(0.02, 0.215, 0), a[2], b[2], Boxes.dark(col, 1.1), a[1], b[1], Vector3.UP)
	var m := Boxes.new()
	s.put(m, Boxes.SAND)
	Boxes.put_in(bx, m, Transform3D(Basis(Vector3.UP, ry), p))
	for k in rng.randi_range(2, 4):
		var o := Vector3(rng.randf_range(-0.45, 0.45), 0.03, rng.randf_range(-0.7, 0.7))
		_clod(bx, g, p + o, rng.randf_range(0.08, 0.15) * 0.5, Boxes.dark(col, 0.92), Boxes.SAND)
		for q in 4:
			rng.randf()
	if g.randf() < 0.45:
		for k in 13:
			var a := TAU * k / 13.0 + g.randf_range(-0.1, 0.1)
			if g.randf() < 0.85:
				_clod(bx, g, p + Vector3(cos(a) * 0.38, 0.04, sin(a) * 0.72), g.randf_range(0.055, 0.095), STONE.lerp(Rocks.LAYERS[0], g.randf_range(0.2, 0.7)), Boxes.STONE)
	elif g.randf() < 0.4:      # the shovel is still in it
		var foot := p + Vector3(g.randf_range(-0.1, 0.1), 0.12, g.randf_range(-0.3, 0.3))
		var b := Boxes.new()
		b.add_bar(Vector3(0, 0.12, 0), Vector3(0, 1.05, 0.02), 0.017, 0.015, Color(0.52, 0.39, 0.25), Boxes.OLDWOOD, 6, 0)
		b.add_bar(Vector3(-0.06, 1.05, 0.02), Vector3(0.06, 1.05, 0.02), 0.016, 0.016, Color(0.44, 0.32, 0.2), Boxes.OLDWOOD, 6, 3)
		b.add_slab(PackedVector2Array([Vector2(-0.09, 0.17), Vector2(0, 0.2), Vector2(0.09, 0.17)]), PackedVector2Array([Vector2(-0.085, -0.06), Vector2(0, -0.14), Vector2(0.085, -0.06)]), Vector3(0, 0, 0.012), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.012, Color(0.33, 0.3, 0.28), Boxes.METAL)
		Boxes.put_in(bx, b, Transform3D(Basis.from_euler(Vector3(g.randf_range(-0.25, 0.25), g.randf() * TAU, g.randf_range(-0.2, 0.2))), foot))


## A limb of the tree through the points: round, but ridged like dead wood, the ridges winding round it.
static func _limb(s: Rocks.Soup, pts: Array, r0: float, r1: float, sides: int, ridge: float, wind: float, col: Color) -> void:
	var last := pts.size() - 1
	var before := []
	var u := Vector3.RIGHT
	for n in pts.size():
		var d: Vector3 = (pts[mini(n + 1, last)] - pts[maxi(n - 1, 0)]).normalized()
		u = (u - d * u.dot(d)).normalized() if absf(u.dot(d)) < 0.98 else d.cross(Vector3.FORWARD).normalized()
		var v := d.cross(u)
		var r := lerpf(r0, r1, pow(float(n) / last, 0.8))
		var ring := []
		for k in sides:
			var a := TAU * k / sides
			var o := u * cos(a) + v * sin(a)
			var up := sin(a * 3.0 + n * wind) * ridge
			ring.append([pts[n] + o * r * (1.0 + up), o, Boxes.dark(col, 1.0 + up * 1.3)])
		if n > 0:
			for k in sides:
				var j := (k + 1) % sides
				var a: Array = before[k]
				var b: Array = before[j]
				var c: Array = ring[j]
				var e: Array = ring[k]
				s.tri(a[0], e[0], c[0], a[2], e[2], c[2], a[1], e[1], c[1])
				s.tri(a[0], c[0], b[0], a[2], c[2], b[2], a[1], c[1], b[1])
		before = ring
	var end: Vector3 = (pts[last] - pts[last - 1]).normalized()
	for k in range(1, sides - 1):
		s.facet(before[0][0], before[k][0], before[k + 1][0], col, col, col, end)
		s.facet(before[0][0], before[k + 1][0], before[k][0], col, col, col, end)


## A dead tree: a twisted, leaning trunk on spread roots and a few bare crooked branches.
static func _tree(lv: Level, bx: ChunkBoxes, rng: RandomNumberGenerator, p: Vector3) -> void:
	var g := _dice(p)
	var col := _tone(g, TREE.lerp(Color(0.42, 0.35, 0.29), 0.5), 0.05)
	var xf := Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), rng.randf() * TAU, rng.randf_range(-0.08, 0.08))), p)
	for k in 3:
		rng.randf_range(0, 1)
	var s := Rocks.Soup.new()
	# the trunk leans one way, then back
	var trunk := [Vector3(0, -0.12, 0), Vector3(0, 0.14, 0), Vector3(0.02, 0.45, 0.03), Vector3(0.0, 0.85, 0.09), Vector3(-0.06, 1.25, 0.1), Vector3(-0.07, 1.65, 0.03), Vector3(0.0, 2.05, -0.07), Vector3(0.07, 2.4, -0.09), Vector3(0.06, 2.75, 0.0), Vector3(-0.03, 3.05, 0.08)]
	_limb(s, trunk, 0.2, 0.05, 10, 0.17, 0.55, col)
	for q in [[1.0, 0.26], [0.4, 0.6]]:       # the top forks
		var out := Vector3(cos(g.randf() * TAU), 0, sin(g.randf() * TAU)) * float(q[0])
		_limb(s, [trunk[8], trunk[9] + out * 0.08 + Vector3.UP * 0.12, trunk[9] + out * 0.32 + Vector3.UP * (0.2 + float(q[1]) * 0.3), trunk[9] + out * 0.36 + Vector3.UP * (0.4 + float(q[1]) * 0.4)], 0.045, 0.01, 5, 0.1, 0.5, col)
	for k in 5:
		var y := rng.randf_range(1.3, 2.8)
		var a := rng.randf() * TAU
		var up := rng.randf_range(0.5, 1.0)
		var l := rng.randf_range(0.6, 1.1)
		var bend := rng.randf_range(-0.8, 0.8)
		rng.randf_range(0, 1)
		var tl := rng.randf_range(0.3, 0.5)
		var root := Vector3.ZERO
		for n in trunk.size() - 1:
			if y >= trunk[n].y and y < trunk[n + 1].y:
				root = (trunk[n] as Vector3).lerp(trunk[n + 1], (y - trunk[n].y) / (trunk[n + 1].y - trunk[n].y))
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x)
		var r := lerpf(0.075, 0.042, (y - 1.3) / 1.5)
		# it sets out low, turns up at a knee and splits
		var knee := root + (out * cos(up * 0.6) + Vector3.UP * sin(up * 0.6)) * l * 0.42 + side * bend * 0.1
		var arm := [root, root.lerp(knee, 0.5) - Vector3.UP * 0.03, knee, knee + (out * 0.45 + side * bend * 0.4 + Vector3.UP * up) * l * 0.38, knee + (out * 0.95 + side * bend * 0.35 + Vector3.UP * up * 0.95) * l * 0.62]
		_limb(s, arm, r, 0.016, 6, 0.14, 0.7, col)
		var tip: Vector3 = arm[4]
		for q in 3:
			var from: Vector3 = [knee, arm[3], tip][q]
			var d := (out.rotated(Vector3.UP, (q - 1.0) * 1.0 + bend * 0.5) + Vector3.UP * g.randf_range(-0.1, 0.8)).normalized()
			_limb(s, [from, from + d * tl * 0.5 + Vector3.UP * 0.04, from + d * tl * 0.8 + side * g.randf_range(-0.12, 0.12) + Vector3.UP * 0.1], 0.021 if q == 0 else 0.017, 0.005, 4, 0.0, 0.0, col)
	for k in 5:                # roots
		var a := k * TAU / 5.0 + (rng.randf_range(-0.4, 0.4) if k < 3 else g.randf_range(-0.3, 0.3))
		var out := Vector3(cos(a), 0, -sin(a))
		var side := Vector3(-out.z, 0, out.x) * g.randf_range(-0.12, 0.12)
		_limb(s, [out * 0.06 + Vector3.UP * 0.32, out * 0.19 + Vector3.UP * 0.12, out * 0.36 + side + Vector3.UP * 0.03, out * 0.55 + side * 2.2 - Vector3.UP * 0.05], 0.085, 0.025, 6, 0.12, 0.6, Boxes.dark(col, 0.92))
	var b := Boxes.new()
	s.put(b, Boxes.PLANT)
	Boxes.put_in(bx, b, xf)
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.16
	cyl.height = 2.4
	lv._shape(cyl, p + Vector3(0, 1.2, 0))