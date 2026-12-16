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
	bx.add(Vector3((x0 + x1) / 2.0, 0.012, (z0 + z1) / 2.0), Vector3(x1 - x0 - 0.1, 0.024, z1 - z0 - 0.1), Boxes.jit(Color(0.78, 0.6, 0.42), 0.03), Boxes.SAND)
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


## A run of weathered picket fence from a to b (straight along x or z), with collision.
static func _fence(lv: Level, bx: ChunkBoxes, rng: RandomNumberGenerator, a: Vector3, b: Vector3, _unused: float) -> void:
	var d := b - a
	var len := d.length()
	if len < 0.2:
		return
	var u := d / len
	var along_x := absf(u.x) > 0.5
	var mid := (a + b) / 2.0
	var ry := 0.0 if along_x else PI / 2.0
	var lift := 0.0 if along_x else 0.016   # rails meeting at a corner never share a top face
	for rail_y in [0.34, 0.74]:
		bx.add(mid + Vector3(0, rail_y + lift + rng.randf_range(-0.02, 0.02), 0), Vector3(len, 0.06, 0.045), Boxes.jit(WOOD, 0.05), Boxes.PLANKS,
				Vector3(0, ry + rng.randf_range(-0.006, 0.006), rng.randf_range(-0.012, 0.012)))
	var posts := maxi(1, int(len / 1.6))
	for k in posts + 1:
		var p := a + u * (len * k / posts)
		var ph := rng.randf_range(0.95, 1.08)
		bx.add(p + Vector3(0, ph / 2.0, 0), Vector3(0.1, ph, 0.1), Boxes.jit(DARK_WOOD, 0.06), Boxes.PLANKS,
				Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.2, 0.2), rng.randf_range(-0.05, 0.05)))
	# pickets: some missing, some leaning or snapped short
	var n := int(len / 0.2)
	var side := Vector3(-u.z, 0, u.x) * 0.045
	for k in n:
		if rng.randf() < 0.14:
			continue
		var p := a + u * ((k + 0.5) * len / n) + side
		var ph := rng.randf_range(0.82, 0.92) * (0.55 if rng.randf() < 0.1 else 1.0)
		bx.add(p + Vector3(0, ph / 2.0, 0), Vector3(0.09, ph, 0.025), Boxes.jit(WOOD, 0.08), Boxes.PLANKS,
				Vector3(rng.randf_range(-0.06, 0.06), ry + rng.randf_range(-0.05, 0.05), rng.randf_range(-0.09, 0.09)))
	var bs := BoxShape3D.new()
	bs.size = Vector3(len if along_x else 0.12, 1.0, 0.12 if along_x else len)
	lv._shape(bs, mid + Vector3(0, 0.5, 0))


## Two taller posts at the gap with a crossbar, and the gate leaf hanging open outwards.
static func _gate_posts(bx: ChunkBoxes, rng: RandomNumberGenerator, x: float, z: float, gd: int) -> void:
	for s in [-1.0, 1.0]:
		bx.add(Vector3(x, 0.8, z + s * GATE / 2.0), Vector3(0.13, 1.6, 0.13), Boxes.jit(DARK_WOOD, 0.05), Boxes.PLANKS,
				Vector3(rng.randf_range(-0.03, 0.03), rng.randf_range(-0.1, 0.1), rng.randf_range(-0.03, 0.03)))
	bx.add(Vector3(x, 1.63, z), Vector3(0.1, 0.09, GATE + 0.4), Boxes.jit(DARK_WOOD, 0.05), Boxes.PLANKS, Vector3(0.05, 0, 0.012))
	# the leaf: hinged on the south post, swung out towards the road
	var hinge := Vector3(x, 0, z + GATE / 2.0)
	var a := 1.1 + rng.randf_range(0.0, 0.3)
	var dir := Vector3(gd * sin(a), 0, -cos(a))
	var leaf := GATE * 0.9
	var c := hinge + dir * (leaf / 2.0 + 0.08)
	var ry := atan2(dir.x, dir.z) + PI / 2.0
	for y in [0.3, 0.75]:
		bx.add(c + Vector3(0, y, 0), Vector3(leaf, 0.07, 0.04), Boxes.jit(WOOD, 0.05), Boxes.PLANKS, Vector3(0, ry, 0.02))
	for k in 5:
		var p := hinge + dir * (0.15 + k * (leaf - 0.1) / 4.0)
		bx.add(p + Vector3(0, 0.45, 0), Vector3(0.09, 0.85, 0.025), Boxes.jit(WOOD, 0.08), Boxes.PLANKS, Vector3(0.03, ry, rng.randf_range(-0.04, 0.04)))


## A stone headstone (low cover): a slab with a narrower rounded-off top, set a little crooked.
static func _headstone(lv: Level, bx: ChunkBoxes, rng: RandomNumberGenerator, p: Vector3) -> void:
	var w := rng.randf_range(0.46, 0.58)
	var h := rng.randf_range(0.6, 0.78)
	var col := Boxes.jit(STONE, 0.06)
	var rot := Vector3(rng.randf_range(-0.12, 0.1), rng.randf_range(-0.15, 0.15), rng.randf_range(-0.08, 0.08))
	var b := Basis.from_euler(rot)
	var base := Transform3D(b, p)
	bx.add_xf(base * Transform3D(Basis.from_scale(Vector3(w, h - 0.08, 0.13)), Vector3(0, (h - 0.08) / 2.0, 0)), col, Boxes.ROCK)
	bx.add_xf(base * Transform3D(Basis.from_scale(Vector3(w * 0.72, 0.09, 0.128)), Vector3(0, h - 0.04, 0)), col, Boxes.ROCK)
	bx.add_xf(base * Transform3D(Basis.from_scale(Vector3(w * 0.4, 0.05, 0.126)), Vector3(0, h + 0.02, 0)), col, Boxes.ROCK)
	# a dark carved panel on its face (to the south, facing the mound)
	bx.add_xf(base * Transform3D(Basis.from_scale(Vector3(w * 0.6, h * 0.35, 0.01)), Vector3(0, h * 0.5, 0.07)), Boxes.dark(col, 0.75), Boxes.PLAIN)
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, h, 0.16)
	lv._shape(bs, p + Vector3(0, h / 2.0, 0))


## A wooden cross, leaning.
static func _cross(lv: Level, bx: ChunkBoxes, rng: RandomNumberGenerator, p: Vector3) -> void:
	var h := rng.randf_range(0.95, 1.15)
	var col := Boxes.jit(WOOD, 0.07)
	var b := Basis.from_euler(Vector3(rng.randf_range(-0.14, 0.12), rng.randf_range(-0.25, 0.25), rng.randf_range(-0.16, 0.16)))
	var base := Transform3D(b, p)
	bx.add_xf(base * Transform3D(Basis.from_scale(Vector3(0.08, h, 0.06)), Vector3(0, h / 2.0, 0)), col, Boxes.PLANKS)
	bx.add_xf(base * Transform3D(Basis.from_scale(Vector3(0.48, 0.075, 0.055)), Vector3(0, h * 0.72, 0.012)), col, Boxes.PLANKS)
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.12, h, 0.1)
	lv._shape(bs, p + Vector3(0, h / 2.0, 0))


## A heaped dirt mound over a grave (no collision: you walk over it), with a few clods.
static func _mound(bx: ChunkBoxes, rng: RandomNumberGenerator, p: Vector3) -> void:
	var col := Boxes.jit(DIRT, 0.06)
	var ry := rng.randf_range(-0.06, 0.06)
	bx.add(p + Vector3(0, 0.08, 0), Vector3(0.66, 0.2, 1.3), col, Boxes.SAND, Vector3(0.015, ry, 0.01))
	bx.add(p + Vector3(0, 0.17, 0.02), Vector3(0.46, 0.12, 1.05), Boxes.dark(col, 0.93), Boxes.SAND, Vector3(-0.012, ry + 0.03, 0.02))
	for k in rng.randi_range(2, 4):
		var o := Vector3(rng.randf_range(-0.45, 0.45), 0.04, rng.randf_range(-0.7, 0.7))
		var s := rng.randf_range(0.08, 0.15)
		bx.add(p + o, Vector3(s, s * 0.7, s), Boxes.dark(col, rng.randf_range(0.85, 1.0)), Boxes.SAND,
				Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))


## A dead tree: a leaning, kinked trunk and a few bare crooked branches.
static func _tree(lv: Level, bx: ChunkBoxes, rng: RandomNumberGenerator, p: Vector3) -> void:
	var col := Boxes.jit(TREE, 0.04)
	var xf := Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), rng.randf() * TAU, rng.randf_range(-0.08, 0.08))), p)
	var segs := [[0.0, 1.3, 0.26, 0.05], [1.2, 1.0, 0.2, -0.12], [2.1, 0.9, 0.14, 0.1]]
	var top := Transform3D.IDENTITY
	for sg in segs:
		var y0: float = sg[0]
		var l: float = sg[1]
		var th: float = sg[2]
		var lean: float = sg[3]
		var s := Transform3D(Basis.from_euler(Vector3(lean, 0, lean * 0.6)), Vector3(0, y0, 0))
		bx.add_xf(xf * s * Transform3D(Basis.from_scale(Vector3(th, l, th)), Vector3(0, l / 2.0, 0)), Boxes.dark(col, rng.randf_range(0.9, 1.0)), Boxes.PLANKS)
		top = s * Transform3D(Basis.IDENTITY, Vector3(0, l, 0))
	# branches: crooked arms, each with a twig
	for k in 5:
		var y := rng.randf_range(1.3, 2.8)
		var a := rng.randf() * TAU
		var up := rng.randf_range(0.5, 1.0)
		var l := rng.randf_range(0.6, 1.1)
		var b := Basis.from_euler(Vector3(0, a, 0)) * Basis.from_euler(Vector3(0, 0, -up))
		var root := Transform3D(b, Vector3(0, y, 0))
		bx.add_xf(xf * root * Transform3D(Basis.from_scale(Vector3(l, 0.07, 0.07)), Vector3(l / 2.0, 0, 0)), col, Boxes.PLANKS)
		var tw := root * Transform3D(Basis.from_euler(Vector3(0, rng.randf_range(-0.8, 0.8), rng.randf_range(-0.7, 0.5))), Vector3(l, 0, 0))
		var tl := rng.randf_range(0.3, 0.5)
		bx.add_xf(xf * tw * Transform3D(Basis.from_scale(Vector3(tl, 0.04, 0.04)), Vector3(tl / 2.0, 0, 0)), col, Boxes.PLANKS)
	# roots flaring at the foot
	for k in 3:
		var a := k * TAU / 3.0 + rng.randf_range(-0.4, 0.4)
		bx.add_xf(xf * Transform3D(Basis.from_euler(Vector3(0, a, 0.35)), Vector3(cos(a) * 0.18, 0.05, -sin(a) * 0.18)) * Transform3D(Basis.from_scale(Vector3(0.4, 0.09, 0.12)), Vector3.ZERO), Boxes.dark(col, 0.9), Boxes.PLANKS)
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.16
	cyl.height = 2.4
	lv._shape(cyl, p + Vector3(0, 1.2, 0))
