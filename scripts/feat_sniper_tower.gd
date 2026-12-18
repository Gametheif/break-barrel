extends RefCounted
## Sniper tower set piece (features.gd): a tall wooden lookout tower beside the road in one section, with
## four square legs, X bracing, a small platform with a shin-high rail, a shade roof, a ladder up
## one face through a floor hatch, and one sniper (enemy_sniper.gd) on top.
##
## Map: the tower's 2x2 footprint is "K" (solid to the generator, so the 2-wide route goes around it; on
## the ground the legs stand open). It is 3-7 cells off the spine (the reserved 3-wide lane is never touched).

const H := 6.9                    # top of the platform floor (m)
const TOP := 7.6                  # top of the shooting box in its middle: where the sniper stands
const P := 1.2                    # half the width of the platform
const WOOD := Color(0.5, 0.36, 0.22)
const DARK := Color(0.38, 0.26, 0.15)
const PLANK := Color(0.56, 0.41, 0.26)
const FLAG := Color(0.72, 0.1, 0.08)


static func place(gen: LevelGen) -> Dictionary:
	var secs := [1, 2, 3, 0, 4]
	for i in range(secs.size() - 2, 0, -1):   # (the generator's rng: same seed, same map; 4 stays last)
		var k := gen.rng.randi_range(0, i)
		var tmp: int = secs[i]
		secs[i] = secs[k]
		secs[k] = tmp
	for k: int in secs:
		var r0: int = gen.seg[k][0] + 2
		var r1: int = gen.seg[k][1] - (6 if k == 0 else 3)
		if r1 - r0 < 2:
			continue
		for t in 50:
			var z := gen.rng.randi_range(r0, r1 - 1)
			var sx: int = gen.spine.get(z, LevelGen.W / 2)
			var side := -1 if gen.rng.randf() < 0.5 else 1
			var off := gen.rng.randi_range(3, 8)
			var x := sx + off if side > 0 else sx - off - 1
			var cells := []
			var clear := true
			for dz in 2:
				for dx in 2:
					var p := Vector2i(x + dx, z + dz)
					if gen.res.has(p) or absi(p.x - int(gen.spine.get(p.y, sx))) < 3:
						clear = false
					cells.append([p, "K"])
			if clear and _claim(gen, cells):
				return {"cell": Vector2i(x, z), "side": side}
	return {}


## Like gen._try, but the tower may stand right against canyon rock or props (only not touching a
## building or the start): its cells must be open ground and the 2-wide route to the tower must survive.
static func _claim(gen: LevelGen, cells: Array) -> bool:
	var mine := {}
	for c in cells:
		mine[c[0]] = true
	for c in cells:
		var p: Vector2i = c[0]
		if p.x < 2 or p.x > LevelGen.W - 3 or p.y < 2 or p.y > gen.mh - 3 or gen.g[p.y][p.x] != ".":
			return false
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var n := p + Vector2i(dx, dz)
				if not mine.has(n) and gen.g[n.y][n.x] in ["#", "R", "S", "T", "K"]:
					return false
	for c in cells:
		gen.g[c[0].y][c[0].x] = c[1]
		if not gen.walk.is_empty():
			gen.walk[c[0].y * LevelGen.W + c[0].x] = 0
	if gen._route_ok():
		return true
	for c in cells:
		gen.g[c[0].y][c[0].x] = "."
		gen.walk[c[0].y * LevelGen.W + c[0].x] = 1
	return false


static func build(lv: Level, data: Dictionary, bx: ChunkBoxes, glow: ChunkBoxes) -> void:
	var cell: Vector2i = data.cell
	var c := Vector3(cell.x + 1, 0, cell.y + 1)
	var s := -float(data.get("side", 1))   # the ladder is on the face towards the road (x side s)
	for dz in 2:
		for dx in 2:
			lv.floor_cells.erase(Vector2i(cell.x + dx, cell.y + dz))
	# legs: four square posts, up into the floor joists
	var leg_h := H - 0.3
	for l in [Vector2(-0.85, -0.85), Vector2(0.85, -0.85), Vector2(-0.85, 0.85), Vector2(0.85, 0.85)]:
		bx.add(c + Vector3(l.x, leg_h / 2.0, l.y), Vector3(0.2, leg_h, 0.2), WOOD, Boxes.PLANKS)
		_col(lv, c + Vector3(l.x, leg_h / 2.0, l.y), Vector3(0.2, leg_h, 0.2))
	# girts between the legs at each tier (the two directions 1.5 cm apart in height: no shared faces)
	var tiers := 3
	var th := (H - 0.6) / tiers
	for n in range(1, tiers):
		var y := 0.3 + th * n
		for zz in [-0.905, 0.905]:
			bx.add(c + Vector3(0, y, zz), Vector3(1.88, 0.12, 0.07), DARK, Boxes.PLANKS)
		for xx in [-0.905, 0.905]:
			bx.add(c + Vector3(xx, y + 0.015, 0), Vector3(0.07, 0.12, 1.86), DARK, Boxes.PLANKS)
	# X bracing on every face but the ladder's (the two boards of an X 5 cm apart)
	var a := atan2(1.7, th)
	var blen := sqrt(1.7 * 1.7 + th * th)
	for n in tiers:
		var y := 0.3 + th * (n + 0.5)
		for zs in [-1.0, 1.0]:
			bx.add(c + Vector3(0, y, zs * 0.99), Vector3(0.08, blen, 0.04), DARK, Boxes.PLANKS, Vector3(0, 0, a))
			bx.add(c + Vector3(0, y, zs * 1.04), Vector3(0.08, blen, 0.04), DARK, Boxes.PLANKS, Vector3(0, 0, -a))
		bx.add(c + Vector3(-s * 0.99, y, 0), Vector3(0.04, blen, 0.08), DARK, Boxes.PLANKS, Vector3(a, 0, 0))
		bx.add(c + Vector3(-s * 1.04, y, 0), Vector3(0.04, blen, 0.08), DARK, Boxes.PLANKS, Vector3(-a, 0, 0))
	# The top is kept open on purpose: the sniper looks steeply down, so whatever stands at the platform's
	# edge hides a whole ring of ground from it. It stands on a shooting box (TOP) in the middle of a small
	# floor, the rail is shin-high, and the roof hangs on two posts on the side away from the road; its
	# struts start above eye level. Every board up here has collision of its own shape and nothing more
	# (one invisible box per railing used to wall the sniper in). Tests: sniper_tower_open_view*.
	# joists under the floor
	for xx in [-0.85, 0.85]:
		bx.add(c + Vector3(xx, H - 0.24, 0), Vector3(0.16, 0.2, 2.3), DARK, Boxes.PLANKS)
	# the floor, with a notch over the ladder (the last 0.48 m on the ladder side, z -0.32..0.32)
	var fy := H - 0.07
	_board(lv, bx, c + Vector3(-s * 0.24, fy, 0), Vector3(1.92, 0.14, P * 2.0), PLANK)
	for zs in [-1.0, 1.0]:
		_board(lv, bx, c + Vector3(s * 0.96, fy, zs * 0.76), Vector3(0.48, 0.14, 0.88), PLANK)
	# the shooting box the sniper stands on
	_board(lv, bx, c + Vector3(0, H + (TOP - H) / 2.0, 0), Vector3(0.84, TOP - H, 0.84), WOOD)
	# shin-high railing: short posts and one thin rail (the two directions 1.5 cm apart in height)
	var e := P - 0.07
	for m in [Vector2(s * e, -e), Vector2(s * e, e), Vector2(0, -e), Vector2(0, e)]:
		_board(lv, bx, c + Vector3(m.x, H + 0.1, m.y), Vector3(0.07, 0.3, 0.07), WOOD)
	for k in [-1.0, 1.0]:
		_board(lv, bx, c + Vector3(0, H + 0.22, k * e), Vector3(P * 2.0 - 0.05, 0.045, 0.045), DARK)
		_board(lv, bx, c + Vector3(k * e, H + 0.235, 0), Vector3(0.045, 0.045, P * 2.0 - 0.05), DARK)
	# shade roof, rising towards the road, on two posts with struts
	var tilt := 0.1
	var ry := H + 3.05
	var post := ry - e * sin(tilt)   # (into the middle of the tipped roof board)
	_board(lv, bx, c + Vector3(0, ry, 0), Vector3(2.9, 0.08, 2.9), Color(0.42, 0.29, 0.18), Boxes.SHINGLES, Vector3(0, 0, s * tilt))
	for zs in [-1.0, 1.0]:
		_board(lv, bx, c + Vector3(-s * e, (H - 0.1 + post) / 2.0, zs * e), Vector3(0.1, post - H + 0.1, 0.1), WOOD)
		_board(lv, bx, c + Vector3(0, ry - 0.07, zs * e), Vector3(2.7, 0.08, 0.08), DARK, Boxes.PLANKS, Vector3(0, 0, s * tilt))
		_board(lv, bx, c + Vector3(-s * 0.63, H + 2.59, zs * e), Vector3(1.2, 0.06, 0.05), DARK, Boxes.PLANKS, Vector3(0, 0, s * 0.6))
	# a red rag on a pole: the sniper's nest is marked from far off
	bx.add(c + Vector3(-s * e, H + 3.5, -e), Vector3(0.05, 1.2, 0.05), DARK, Boxes.PLANKS)
	bx.add(c + Vector3(-s * e + 0.33, H + 3.87, -e), Vector3(0.6, 0.34, 0.02), FLAG, Boxes.PLAIN, Vector3(0, 0, -0.08))
	# lantern hanging under the roof, over the sniper's head
	bx.add(c + Vector3(-s * 0.8, H + 2.82, 0.85), Vector3(0.015, 0.3, 0.015), Level.IRON, Boxes.METAL)
	glow.add(c + Vector3(-s * 0.8, H + 2.6, 0.85), Vector3(0.13, 0.17, 0.13), Color(1.0, 0.7, 0.35))
	# ladder up the road-side face, through the notch, ending at the rail
	var lh := H + 0.3
	for zs in [-1.0, 1.0]:
		_board(lv, bx, c + Vector3(s * 1.0, lh / 2.0, zs * 0.24), Vector3(0.06, lh, 0.06), WOOD)
	var y := 0.3
	while y < H - 0.1:
		bx.add(c + Vector3(s * 1.0, y, 0), Vector3(0.04, 0.04, 0.42), DARK, Boxes.PLANKS)
		y += 0.32
	_col(lv, c + Vector3(s * 1.0, H / 2.0, 0), Vector3(0.04, H, 0.42))   # (the rungs: too close together to walk through)
	lv.markers.append({"pos": c + Vector3(0, TOP + 0.05, 0), "type": "sniper", "sec": Level.section_of_row(cell.y + 1.0), "roof": true, "tower": c})


## A board with collision of exactly its own shape.
static func _board(lv: Level, bx: ChunkBoxes, pos: Vector3, size: Vector3, col: Color, mat := Boxes.PLANKS, rot := Vector3.ZERO) -> void:
	bx.add(pos, size, col, mat, rot)
	_col(lv, pos, size, rot)


static func _col(lv: Level, pos: Vector3, size: Vector3, rot := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = Transform3D(Boxes.rot_basis(rot), pos)
	lv.body.add_child(cs)
