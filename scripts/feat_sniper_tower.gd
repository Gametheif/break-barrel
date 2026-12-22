extends RefCounted
## Sniper tower set piece (features.gd): a tall wooden lookout tower beside the road in one section, with
## four round legs, X bracing, a small platform with a shin-high rail, a shade roof, a ladder up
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
const CUT := Color(0.64, 0.48, 0.32)       # end grain, new wood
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
	# What is seen is built in a frame of its own, x towards the road, and lies inside the collision of the same part.
	var o := Transform3D(Basis(Vector3(s, 0, 0), Vector3.UP, Vector3(0, 0, 1)), c)
	var g := RandomNumberGenerator.new()
	g.seed = hash(cell)
	# legs: four round posts on footing stones, thinner upwards, into the floor joists
	var leg_h := H - 0.3
	var low := Boxes.new()
	for l in [Vector2(-0.85, -0.85), Vector2(0.85, -0.85), Vector2(-0.85, 0.85), Vector2(0.85, 0.85)]:
		var at := Vector3(l.x, 0, l.y)
		low.add_bar(at - Vector3.UP * 0.15, at + Vector3.UP * leg_h, 0.122, 0.092, _tone(g, WOOD, 0.08), Boxes.OLDWOOD, 10, 0)
		low.add_bar(at - Vector3.UP * 0.15, at + Vector3.UP * 0.12, 0.2, 0.17, _tone(g, Color(0.6, 0.52, 0.44), 0.08), Boxes.STONE, 8, 2)
		_col(lv, c + Vector3(l.x, leg_h / 2.0, l.y), Vector3(0.2, leg_h, 0.2))
	# logs across between the legs at each tier (the two directions 11 cm apart in height), notched over them
	var tiers := 3
	var th := (H - 0.6) / tiers
	for n in range(1, tiers):
		var y := 0.3 + th * n
		for k in [-0.945, 0.945]:
			low.add_bar(Vector3(-1.13, y, k), Vector3(1.13, y + 0.02, k), 0.057, 0.05, _tone(g, DARK, 0.1), Boxes.OLDWOOD, 7, 3, CUT)
			low.add_bar(Vector3(k, y + 0.11, 1.12), Vector3(k, y + 0.1, -1.14), 0.057, 0.05, _tone(g, DARK, 0.1), Boxes.OLDWOOD, 7, 3, CUT)
	# crossed poles on every face but the ladder's (the two of an X lie one before the other), an iron bolt in each leg
	for n in tiers:
		var y0 := 0.3 + th * n + 0.12
		var y1 := 0.3 + th * (n + 1) - 0.08
		for k in 6:
			var out := 1.0 if k % 2 == 0 else 1.055
			var lean := 1.0 if k % 2 == 0 else -1.0
			var p := Vector3(-0.92 * lean, y0, out)
			var q := Vector3(0.92 * lean, y1, out)
			if k >= 4:
				p = Vector3(-out, y0, -0.92 * lean)
				q = Vector3(-out, y1, 0.92 * lean)
			elif k >= 2:
				p.z = -out
				q.z = -out
			low.add_bar(p, q, 0.034, 0.028, _tone(g, DARK, 0.12), Boxes.OLDWOOD, 6, 3, CUT)
	Boxes.put_in(bx, low, o)
	# The top is kept open on purpose: the sniper looks steeply down, so whatever stands at the platform's
	# edge hides a whole ring of ground from it. It stands on a shooting box (TOP) in the middle of a small
	# floor, the rail is shin-high, and the roof hangs on two posts on the side away from the road; its
	# struts start above eye level. Every board up here has collision of its own shape and nothing more
	# (one invisible box per railing used to wall the sniper in). Tests: sniper_tower_open_view*.
	# (_board: that collision, and the same box told to the tests; `up` is what is drawn, never bigger than it)
	var up := Boxes.new()
	# joists under the floor, bearers across them
	for xx in [-0.85, 0.85]:
		up.add(Vector3(xx, H - 0.24, 0), Vector3(0.15, 0.195, 2.34), _tone(g, DARK, 0.06), Boxes.OLDWOOD)
	for z in [-1.04, -0.45, 0.45, 1.04]:
		up.add(Vector3(0, H - 0.1, z), Vector3(2.28, 0.085, 0.09), Boxes.dark(DARK, 0.92), Boxes.OLDWOOD)
	# the floor, with a notch over the ladder (the last 0.48 m on the ladder side, z -0.32..0.32)
	var fy := H - 0.07
	_board(lv, bx, c + Vector3(-s * 0.24, fy, 0), Vector3(1.92, 0.14, P * 2.0))
	for zs in [-1.0, 1.0]:
		_board(lv, bx, c + Vector3(s * 0.96, fy, zs * 0.76), Vector3(0.48, 0.14, 0.88))
	for k in 8:
		up.add(Vector3(-1.08 + k * 0.24, H - 0.03 - k % 2 * 0.007, 0), Vector3(0.228, 0.055, P * 2.0 - g.randf_range(0.0, 0.07)), _tone(g, PLANK, 0.13), Boxes.OLDWOOD)
	for k in 2:
		for zs in [-1.0, 1.0]:
			up.add(Vector3(0.84 + k * 0.24, H - 0.03 - k % 2 * 0.007, zs * 0.758), Vector3(0.228, 0.055, 0.87), _tone(g, PLANK, 0.13), Boxes.OLDWOOD)
	# the shooting box the sniper stands on: boards between corner posts, a lid of four planks
	_board(lv, bx, c + Vector3(0, H + (TOP - H) / 2.0, 0), Vector3(0.84, TOP - H, 0.84))
	up.add(Vector3(0, H + 0.32, 0), Vector3(0.76, 0.64, 0.76), Boxes.dark(DARK, 0.6), Boxes.OLDWOOD)
	for sd in 4:
		var turn := Transform3D(Basis(Vector3.UP, sd * PI / 2.0), Vector3(0, H, 0))
		for k in 3:
			up.add_xf(turn * Transform3D(Basis.from_scale(Vector3(0.72, 0.198, 0.03)), Vector3(0, 0.112 + k * 0.212, 0.392)), _tone(g, WOOD, 0.12), Boxes.OLDWOOD)
		up.add_xf(turn * Transform3D(Basis.from_scale(Vector3(0.065, 0.655, 0.065)), Vector3(0.382, 0.328, 0.382)), _tone(g, DARK, 0.08), Boxes.OLDWOOD)
	for k in 4:
		up.add(Vector3(-0.3135 + k * 0.209, TOP - 0.022 - k % 2 * 0.004, 0), Vector3(0.2, 0.042, 0.84 - g.randf_range(0.0, 0.02)), _tone(g, PLANK, 0.1), Boxes.OLDWOOD)
	# shin-high railing: short posts and one thin rail (the two directions 1.5 cm apart in height)
	var e := P - 0.07
	for m in [Vector2(e, -e), Vector2(e, e), Vector2(0, -e), Vector2(0, e)]:
		_board(lv, bx, c + Vector3(s * m.x, H + 0.1, m.y), Vector3(0.07, 0.3, 0.07))
		up.add_bar(Vector3(m.x, H - 0.02, m.y), Vector3(m.x, H + 0.25, m.y), 0.037, 0.03, _tone(g, WOOD, 0.08), Boxes.OLDWOOD, 7, 2, CUT)
	for k in [-1.0, 1.0]:
		_board(lv, bx, c + Vector3(0, H + 0.22, k * e), Vector3(P * 2.0 - 0.05, 0.045, 0.045))
		_board(lv, bx, c + Vector3(k * e, H + 0.235, 0), Vector3(0.045, 0.045, P * 2.0 - 0.05))
		up.add_bar(Vector3(-P + 0.02, H + 0.22, k * e), Vector3(P - 0.02, H + 0.22, k * e), 0.023, 0.02, _tone(g, DARK, 0.1), Boxes.OLDWOOD, 6, 3, CUT)
		up.add_bar(Vector3(k * e, H + 0.235, -P + 0.02), Vector3(k * e, H + 0.235, P - 0.02), 0.023, 0.02, _tone(g, DARK, 0.1), Boxes.OLDWOOD, 6, 3, CUT)
	# shade roof, rising towards the road, on two posts with struts
	var tilt := 0.1
	var ry := H + 3.05
	var post := ry - e * sin(tilt)   # (into the middle of the tipped roof board)
	_board(lv, bx, c + Vector3(0, ry, 0), Vector3(2.9, 0.08, 2.9), Vector3(0, 0, s * tilt))
	_roof(bx, g, o * Transform3D(Basis(Vector3.BACK, tilt), Vector3(0, ry, 0)))
	for zs in [-1.0, 1.0]:
		_board(lv, bx, c + Vector3(-s * e, (H - 0.1 + post) / 2.0, zs * e), Vector3(0.1, post - H + 0.1, 0.1))
		_board(lv, bx, c + Vector3(0, ry - 0.07, zs * e), Vector3(2.7, 0.08, 0.08), Vector3(0, 0, s * tilt))
		_board(lv, bx, c + Vector3(-s * 0.63, H + 2.59, zs * e), Vector3(1.2, 0.06, 0.05), Vector3(0, 0, s * 0.6))
		up.add_bar(Vector3(-e, H - 0.1, zs * e), Vector3(-e, post - 0.05, zs * e), 0.054, 0.045, _tone(g, WOOD, 0.08), Boxes.OLDWOOD, 8, 0)
		var along := Vector3(cos(tilt), sin(tilt), 0) * 1.35
		up.add_bar(Vector3(0, ry - 0.075, zs * e) - along, Vector3(0, ry - 0.075, zs * e) + along, 0.04, 0.036, _tone(g, DARK, 0.08), Boxes.OLDWOOD, 7, 3, CUT)
		along = Vector3(cos(0.6), sin(0.6), 0) * 0.6
		up.add_bar(Vector3(-0.63, H + 2.59, zs * e) - along, Vector3(-0.63, H + 2.59, zs * e) + along, 0.029, 0.026, _tone(g, DARK, 0.08), Boxes.OLDWOOD, 6, 0)
	# a red rag on a pole: the sniper's nest is marked from far off
	up.add_bar(Vector3(-e, H + 2.9, -e), Vector3(-e, H + 4.12, -e), 0.026, 0.017, _tone(g, DARK, 0.05), Boxes.OLDWOOD, 6, 2)
	_rag(up, Vector3(-e + 0.012, H + 4.04, -e))
	# ladder up the road-side face, through the notch, ending at the rail
	var lh := H + 0.3
	for zs in [-1.0, 1.0]:
		_board(lv, bx, c + Vector3(s * 1.0, lh / 2.0, zs * 0.24), Vector3(0.06, lh, 0.06))
		up.add_bar(Vector3(1.0, -0.1, zs * 0.24), Vector3(1.0, lh, zs * 0.24), 0.033, 0.027, _tone(g, WOOD, 0.06), Boxes.OLDWOOD, 7, 2, CUT)
	var y := 0.3
	while y < H - 0.1:
		up.add_bar(Vector3(1.0, y + g.randf_range(-0.012, 0.012), -0.275), Vector3(1.0, y + g.randf_range(-0.012, 0.012), 0.275), 0.018, 0.018, _tone(g, CUT, 0.1), Boxes.OLDWOOD, 6, 3)
		y += 0.32
	Boxes.put_in(bx, up, o)
	_lantern(bx, glow, c + Vector3(-s * 0.8, H + 2.6, 0.85))
	_col(lv, c + Vector3(s * 1.0, H / 2.0, 0), Vector3(0.04, H, 0.42))   # (the rungs: too close together to walk through)
	lv.markers.append({"pos": c + Vector3(0, TOP + 0.05, 0), "type": "sniper", "sec": Level.section_of_row(cell.y + 1.0), "roof": true, "tower": c})


static func _tone(g: RandomNumberGenerator, col: Color, amt: float) -> Color:
	return Boxes.dark(col, 1.0 + g.randf_range(-amt, amt))


## Shingles in courses, each lapping over the one below, on boards; xf: the middle of the roof, x up its slope.
static func _roof(bx: ChunkBoxes, g: RandomNumberGenerator, xf: Transform3D) -> void:
	var b := Boxes.new()
	for k in 8:
		b.add(Vector3(-1.26 + k * 0.36, -0.018 - k % 2 * 0.004, 0), Vector3(0.35, 0.03, 2.8), _tone(g, PLANK, 0.12), Boxes.OLDWOOD)
	const ROWS := 9
	var run := 2.96 / ROWS
	for part in 2:       # (two lengths of it, so the rows do not run dead straight)
		var line := PackedVector2Array()
		var vs := PackedFloat32Array()
		for k in ROWS:
			var a0 := 1.49 - k * run
			var j := g.randf_range(-0.012, 0.012)
			line.append(Vector2(a0 + 0.03 + j, 0.004 + k * 0.0004))
			line.append(Vector2(a0 + 0.03 + j, 0.046 + k * 0.0004))
			vs.append_array([2.0 + k, 2.05 + k, 2.0 + k, 2.98 + k])
		line.append(Vector2(-1.47, 0.02))
		line.append(Vector2(-1.47, 0.0))
		vs.append_array([0.5, 0.5])
		var z0 := -1.44 + part * 1.44
		b.add_sweep([[Vector3(0, part * 0.003, z0), Vector3.LEFT, Vector3.UP], [Vector3(0, part * 0.003, z0 + 1.44), Vector3.LEFT, Vector3.UP]], line,
				Color(0.47, 0.33, 0.22), Boxes.SHINGLES, false, false, vs)
	for zs in [-1.0, 1.0]:
		b.add(Vector3(0, 0.0, zs * 1.46), Vector3(2.96, 0.115, 0.035), _tone(g, DARK, 0.08), Boxes.OLDWOOD)
	b.add(Vector3(1.485, 0.006, 0), Vector3(0.03, 0.09, 2.88), _tone(g, DARK, 0.08), Boxes.OLDWOOD)
	Boxes.put_in(bx, b, xf)


## The torn red cloth, blown out along x from p (its upper corner at the pole).
static func _rag(b: Boxes, p: Vector3) -> void:
	const N := 7
	var uv := Vector2(Boxes.CLOTH * 10 + 0.5, 0.5)
	var rows := []
	for k in N + 1:
		var u := float(k) / N
		var at := p + Vector3(u * 0.62, -0.05 * u - 0.03 * sin(u * 4.0), sin(u * 7.5) * 0.055 * (0.3 + u))
		var h := 0.34 - 0.07 * u
		rows.append([at, at - Vector3(0.02 * u, h * 0.5, -0.02 * u), at - Vector3(0.05 * u, h + (0.045 if k == 5 else 0.0), 0)])
	rows[N][1] -= Vector3(0.13, 0, 0)         # (a swallow tail)
	for k in N:
		for m in 2:
			var tone := Boxes.dark(FLAG, 1.0 + 0.16 * cos(k * 7.5 / N + 0.6))
			for sd in [-1.0, 1.0]:
				b.add_quad(rows[k][m], rows[k + 1][m], rows[k + 1][m + 1], rows[k][m + 1], Vector3(0, 0, sd), tone, uv)


## The lantern under the roof, over the sniper's head: a glass globe in an iron cage, its flame at p.
static func _lantern(bx: ChunkBoxes, glow: ChunkBoxes, p: Vector3) -> void:
	var iron := Level.IRON
	Houses._turn(glow, p, [[-0.075, 0.034], [-0.03, 0.06], [0.03, 0.056], [0.085, 0.032]], Color(1.0, 0.7, 0.35), 0, 10)
	Houses._turn(bx, p, [[-0.155, 0.055], [-0.145, 0.068], [-0.1, 0.066], [-0.08, 0.04], [-0.07, 0.034]], iron, Boxes.METAL, 10)
	Houses._turn(bx, p, [[0.078, 0.036], [0.086, 0.07], [0.115, 0.045], [0.15, 0.028], [0.165, 0.032], [0.175, 0.012]], iron, Boxes.METAL, 10)
	for k in 4:
		var d := Vector3(cos(k * PI / 2 + 0.4), 0, sin(k * PI / 2 + 0.4)) * 0.066
		Houses._bar(bx, p + d - Vector3.UP * 0.1, p + d + Vector3.UP * 0.092, 0.005, 0.005, iron, Boxes.METAL, 4, 0)
	Houses._bar(bx, p + Vector3.UP * 0.17, p + Vector3.UP * 0.38, 0.006, 0.006, iron, Boxes.METAL, 4, 0)


## Collision of exactly a board's own shape; the tests that look for what blocks the sniper's view get the same box.
static func _board(lv: Level, bx: ChunkBoxes, pos: Vector3, size: Vector3, rot := Vector3.ZERO) -> void:
	if bx.keep:
		bx.kept.append(Transform3D(Boxes.rot_basis(rot) * Basis.from_scale(size), pos + Vector3.UP * bx.lift))
	_col(lv, pos, size, rot)

static func _col(lv: Level, pos: Vector3, size: Vector3, rot := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = Transform3D(Boxes.rot_basis(rot), pos)
	lv.body.add_child(cs)
