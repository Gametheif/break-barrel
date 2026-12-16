extends RefCounted
## Sniper tower set piece (features.gd): a tall wooden lookout tower beside the road in one section, with
## splayed-free square legs, X bracing, a railed platform with a low plank wall, a shade roof, a ladder up
## one face through a floor hatch, and one sniper (enemy_sniper.gd) on top.
##
## Map: the tower's 2x2 footprint is "K" (solid to the generator, so the 2-wide route goes around it; on
## the ground the legs stand open). It is 3-7 cells off the spine (the reserved 3-wide lane is never touched).

const H := 7.6                    # top of the platform floor (m)
const WOOD := Color(0.5, 0.36, 0.22)
const DARK := Color(0.38, 0.26, 0.15)
const PLANK := Color(0.56, 0.41, 0.26)
const FLAG := Color(0.72, 0.1, 0.08)


static func place(gen: LevelGen) -> Dictionary:
	var secs := [1, 2, 3, 0, 4]
	for i in range(secs.size() - 2, 0, -1):   # (the tower section stays last: only if nothing else fits)   # (shuffle with the generator's rng: same seed, same map)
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
	# joists under the floor
	for xx in [-0.85, 0.85]:
		bx.add(c + Vector3(xx, H - 0.24, 0), Vector3(0.16, 0.2, 2.9), DARK, Boxes.PLANKS)
	# the floor, with a hatch over the ladder (x 0.72..1.28 on the ladder side, z -0.32..0.32)
	var fy := H - 0.07
	bx.add(c + Vector3(-s * 0.39, fy, 0), Vector3(2.22, 0.14, 3.0), PLANK, Boxes.PLANKS)
	bx.add(c + Vector3(s * 1.39, fy, 0), Vector3(0.22, 0.14, 3.0), PLANK, Boxes.PLANKS)
	for zs in [-1.0, 1.0]:
		bx.add(c + Vector3(s * 1.0, fy, zs * 0.91), Vector3(0.56, 0.14, 1.18), PLANK, Boxes.PLANKS)
	_col(lv, c + Vector3(0, fy, 0), Vector3(3.0, 0.14, 3.0))
	# railing: corner posts (up to the roof), middle posts, a low plank wall and a top rail
	for cx in [-1.42, 1.42]:
		for cz in [-1.42, 1.42]:
			var top: float = H + 2.43 - cz * sin(0.1)   # (into the middle of the tipped roof board)
			bx.add(c + Vector3(cx, (H - 0.1 + top) / 2.0, cz), Vector3(0.1, top - H + 0.1, 0.1), WOOD, Boxes.PLANKS)
	for m in [Vector2(0, -1.42), Vector2(0, 1.42), Vector2(-1.42, 0), Vector2(1.42, 0)]:
		bx.add(c + Vector3(m.x, H + 0.475, m.y), Vector3(0.09, 1.15, 0.09), WOOD, Boxes.PLANKS)
	for zs in [-1.0, 1.0]:
		bx.add(c + Vector3(0, H + 0.3, zs * 1.44), Vector3(2.72, 0.6, 0.04), PLANK, Boxes.PLANKS)
		bx.add(c + Vector3(0, H + 1.08, zs * 1.42), Vector3(2.96, 0.06, 0.06), DARK, Boxes.PLANKS)
		_col(lv, c + Vector3(0, H + 0.55, zs * 1.44), Vector3(3.0, 1.1, 0.1))
	for xs in [-1.0, 1.0]:
		bx.add(c + Vector3(xs * 1.44, H + 0.31, 0), Vector3(0.04, 0.6, 2.72), PLANK, Boxes.PLANKS)
		bx.add(c + Vector3(xs * 1.42, H + 1.095, 0), Vector3(0.06, 0.06, 2.96), DARK, Boxes.PLANKS)
		_col(lv, c + Vector3(xs * 1.44, H + 0.55, 0), Vector3(0.1, 1.1, 3.0))
	# shade roof, tipped a little towards the back
	bx.add(c + Vector3(0, H + 2.43, 0), Vector3(3.5, 0.08, 3.5), Color(0.42, 0.29, 0.18), Boxes.SHINGLES, Vector3(0.1, 0, 0))
	# a red rag on a pole: the sniper's nest is marked from far off
	bx.add(c + Vector3(1.42, H + 3.05, -1.42), Vector3(0.05, 1.2, 0.05), DARK, Boxes.PLANKS)
	bx.add(c + Vector3(1.42 + 0.33, H + 3.42, -1.42), Vector3(0.6, 0.34, 0.02), FLAG, Boxes.PLAIN, Vector3(0, 0, -0.08))
	# lantern hanging under the roof
	bx.add(c + Vector3(-1.2, H + 2.18, 1.2), Vector3(0.015, 0.36, 0.015), Level.IRON, Boxes.METAL)
	glow.add(c + Vector3(-1.2, H + 1.92, 1.2), Vector3(0.13, 0.17, 0.13), Color(1.0, 0.7, 0.35))
	# ladder up the road-side face, through the hatch, ending above the floor as a handhold
	var lh := H + 1.0
	for zs in [-1.0, 1.0]:
		bx.add(c + Vector3(s * 1.0, lh / 2.0, zs * 0.24), Vector3(0.06, lh, 0.06), WOOD, Boxes.PLANKS)
	var y := 0.3
	while y < H - 0.3:
		bx.add(c + Vector3(s * 1.0, y, 0), Vector3(0.04, 0.04, 0.42), DARK, Boxes.PLANKS)
		y += 0.32
	_col(lv, c + Vector3(s * 1.0, lh / 2.0, 0), Vector3(0.08, lh, 0.6))
	lv.markers.append({"pos": c + Vector3(0, H + 0.05, 0), "type": "sniper", "sec": Level.section_of_row(cell.y + 1.0), "roof": true, "tower": c})


static func _col(lv: Level, pos: Vector3, size: Vector3) -> void:
	var bs := BoxShape3D.new()
	bs.size = size
	lv._shape(bs, pos)
