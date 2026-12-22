extends RefCounted
## The bank (set piece, see features.gd): a big stone bank beside the road in one section, its front facing the
## road. A portico of columns under an entablature and a stepped false front with a gold "BANK" sign; behind the
## columns a rusticated stone front with double doors (standing open) and barred glass windows, brick side and
## back walls with stone courses. Inside: a marble floor, a teller counter with brass bars and two teller
## windows (a gap at one end lets you behind it), a round vault door on the back wall, a safe, money bags, gold
## bars and hanging lamps. 3-5 armoured guards (enemy_guard.gd) stand at the door and inside.
##
## Map: the footprint (6x8 down to 5x6 cells) is "$", solid to the route check; Level draws nothing for it, so
## this script builds it all (walls with collision, occluders, glass). It stands 1-2 cells off the 3-wide path
## with every cell between its front and the path open ground, so the doors always open onto the road.
## Every box stands E inside its cells, and no two boxes share a face plane (the z-fighting check).
## build() writes "door_out", "lobby", "behind", "vault" (world points) into the data, for the tests.

const CH := "$"
const E := 0.06          # walls stand this far inside the cells (never flush with rock or a neighbour's face)
const WT := 0.3          # wall thickness
const WB := 0.45         # side and back walls: thicker (canyon boulders at their feet never poke through)
const H := 4.2           # wall height (houses: 3)
const PF := 0.85         # portico depth: the front wall stands this far back behind the line of columns
const DOOR := 0.9        # half width of the double door
const DOOR_H := 2.7
const SIZES := [[6, 8], [6, 7], [5, 7], [5, 6]]   # [depth away from the road, length along it]

const STONE := Color(0.84, 0.74, 0.6)
const STONE_DK := Color(0.68, 0.57, 0.45)
const BRICK := Color(0.6, 0.3, 0.21)
const GRANITE := Color(0.45, 0.43, 0.42)
const MARBLE := Color(0.88, 0.86, 0.82)
const MARBLE_DK := Color(0.28, 0.3, 0.29)
const MAHOGANY := Color(0.38, 0.18, 0.1)
const BRASS := Color(0.86, 0.66, 0.28)
const GOLD := Color(1.0, 0.8, 0.32)
const STEEL := Color(0.44, 0.46, 0.48)
const DARK_STEEL := Color(0.22, 0.23, 0.24)
const SAFE_GREEN := Color(0.17, 0.27, 0.2)
const BURLAP := Color(0.64, 0.52, 0.34)
const DOOR_C := Color(0.15, 0.22, 0.17)
const SIGN_C := Color(0.1, 0.16, 0.12)
const TAR := Color(0.24, 0.22, 0.21)
const PLASTER := Color(0.83, 0.74, 0.58)
const PAPER := Color(0.86, 0.79, 0.62)

# ------------------------------------------------------------------------------------- generator

static func place(gen: LevelGen) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.map_seed * 7919 + 331
	var order := [1, 2, 3]   # main street, plaza, alleys first (in a random order), then the ends
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: int = order[i]
		order[i] = order[j]
		order[j] = tmp
	order.append_array([0, 4])
	for demolish: bool in [false, true]:   # first where nothing has to go, then taking small houses down
		for sz: Array in SIZES:
			var dep: int = sz[0]
			var ln: int = sz[1]
			for k: int in order:
				var r0: int = gen.seg[k][0] + 1
				var r1: int = gen.seg[k][1] - ln     # (a free row all round it, inside the section)
				if k == 0:
					r1 = mini(r1, gen.start.y - 3 - ln)
				if r1 < r0:
					continue
				for t in 70:
					var z0 := rng.randi_range(r0, r1)
					var side := rng.randi() % 2       # 0: west of the road (front faces east), 1: east of it
					var lo := LevelGen.W
					var hi := 0
					for j in range(z0, z0 + ln):
						var c: int = gen.spine.get(j, LevelGen.W / 2)
						lo = mini(lo, c - 1)
						hi = maxi(hi, c + 1)
					var gap := rng.randi_range(1, 3)
					var x0 := lo - gap - dep if side == 0 else hi + gap + 1
					var r := Rect2i(x0, z0, dep, ln)
					if _claim(gen, r, side, demolish):
						return {"rect": r, "face": 3 if side == 0 else 2, "sec": k, "seed": rng.randi()}
	return {}


## Claims the footprint if it is off the path and the 2-wide route survives. Loose props (crates, barrels,
## fences, cacti) in it or between its front and the path are cleared, and it may be dug back into the canyon
## rock (walls facing rock are thick enough that the boulders at the rock's foot never poke through). With
## `demolish`, whole small buildings standing in it, right round it or in front of it are taken down too. All
## of that only takes obstacles away. The cells between its front and the path end up open ground, so the
## doors always open onto the road.
static func _claim(gen: LevelGen, r: Rect2i, side: int, demolish: bool) -> bool:
	const LOOSE := ["1", "2", "O", "X", "F", "C"]
	var W := LevelGen.W
	if r.position.x < 1 or r.end.x > W - 1 or r.position.y < 2 or r.end.y > gen.mh - 2:
		return false
	var gone := {}      # cells of buildings to take down
	var open := 0
	for j in range(r.position.y - 1, r.end.y + 1):
		if gen.gates.has(j):
			return false
		for i in range(r.position.x - 1, r.end.x + 1):
			var p := Vector2i(i, j)
			var c: String = gen.g[j][i]
			if c in ["#", "R"] and i > 0 and i < W - 1 and not gone.has(p):
				if not demolish or not _take_down(gen, p, gone):
					return false
			var inside := r.has_point(p)
			if inside and gen.res.has(p):
				return false
			if gone.has(p):
				open += 1 if inside else 0
			elif inside:
				if not (c == "." or c == "^" or c in LOOSE):
					return false
				open += 0 if c == "^" else 1
			elif not (c in [".", "W", "S", "^"] or c in LOOSE or (c == "#" and (i == 0 or i == W - 1))):
				return false
	if open < r.size.x * r.size.y / 2:   # mostly in the open, not a cave in the cliff
		return false
	var changed := {}   # cell -> old char
	for j in range(r.position.y, r.end.y):
		var sc: int = gen.spine.get(j, W / 2)
		var a := r.end.x if side == 0 else sc + 2
		var b := sc - 2 if side == 0 else r.position.x - 1
		for i in range(a, b + 1):
			var p := Vector2i(i, j)
			var c: String = gen.g[j][i]
			if c in ["#", "R"] and not gone.has(p) and not (demolish and _take_down(gen, p, gone)):
				return false
			if c in LOOSE:
				changed[p] = c
			elif not (c in [".", "W"] or gone.has(p)):
				return false
		for i in range(r.position.x, r.end.x):
			changed[Vector2i(i, j)] = gen.g[j][i]
	for p: Vector2i in gone:
		changed[p] = gen.g[p.y][p.x]
	for p: Vector2i in changed:
		var inside := r.has_point(p)
		gen.g[p.y][p.x] = CH if inside else "."
		if not gen.walk.is_empty():
			gen.walk[p.y * W + p.x] = 0 if inside else 1
	if gen._route_ok():
		return true
	for p: Vector2i in changed:
		gen.g[p.y][p.x] = changed[p]
		gen.walk[p.y * W + p.x] = 1 if String(changed[p]) in LevelGen.WALK else 0
	return false


## Adds the building (connected "#"/"R" cells) at p to `gone`, unless it is big (over 30 cells, at most 45 in
## all) or part of a town wall or the map's edge.
static func _take_down(gen: LevelGen, p: Vector2i, gone: Dictionary) -> bool:
	var W := LevelGen.W
	var comp := {p: true}
	var q: Array[Vector2i] = [p]
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		if gen.gates.has(c.y) or c.x <= 0 or c.x >= W - 1 or c.y <= 0 or c.y >= gen.mh - 1 or comp.size() > 30:
			return false
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if not comp.has(n) and gen.g[n.y][n.x] in ["#", "R"]:
				comp[n] = true
				q.append(n)
	if gone.size() + comp.size() > 45:
		return false
	gone.merge(comp)
	return true


# ------------------------------------------------------------------------------------- frame

## The bank's own frame: c is the middle of its front line at the ground, t runs along the front (to the
## right as you face the bank from the road), n points out of the front; d (depth) is measured inwards.
static func frame(data: Dictionary) -> Dictionary:
	var r: Rect2i = data.rect
	var n := Vector3.RIGHT if int(data.face) == 3 else Vector3.LEFT
	var fx := float(r.end.x) if int(data.face) == 3 else float(r.position.x)
	return {"c": Vector3(fx, 0, r.position.y + r.size.y / 2.0), "t": Vector3.UP.cross(n), "n": n,
			"L": float(r.size.y), "D": float(r.size.x)}


static func _p(fr: Dictionary, u: float, y: float, d: float) -> Vector3:
	return (fr.c as Vector3) + (fr.t as Vector3) * u + Vector3.UP * y - (fr.n as Vector3) * d


static func _size(fr: Dictionary, su: float, sy: float, sd: float) -> Vector3:
	var t: Vector3 = fr.t
	return Vector3(absf(t.x) * su + absf(t.z) * sd, sy, absf(t.z) * su + absf(t.x) * sd)


## Box in the bank frame: centre (u, y, d), sizes along u, y, d.
static func _box(bx: Boxes, fr: Dictionary, u: float, y: float, d: float, su: float, sy: float, sd: float, col: Color, m := 0) -> Vector3:
	var pos := _p(fr, u, y, d)
	bx.add(pos, _size(fr, su, sy, sd), col, m)
	return pos


## Same, between two corners (u0..u1, y0..y1, d0..d1), with collision when `solid`.
static func _span(lv: Level, bx: Boxes, fr: Dictionary, u0: float, u1: float, y0: float, y1: float, d0: float, d1: float, col: Color, m := 0, solid := false) -> void:
	var pos := _box(bx, fr, (u0 + u1) / 2.0, (y0 + y1) / 2.0, (d0 + d1) / 2.0, u1 - u0, y1 - y0, d1 - d0, col, m)
	if solid:
		Houses._col_box(lv, pos, _size(fr, u1 - u0, y1 - y0, d1 - d0))


## A box in the frame turned by `a` about the depth axis (vault door, clock) or about y (`about_y`).
static func _turned(bx: Boxes, fr: Dictionary, u: float, y: float, d: float, su: float, sy: float, sd: float, a: float, col: Color, m := 0, about_y := false) -> void:
	var t: Vector3 = fr.t
	var n: Vector3 = fr.n
	var basis := Basis(t, Vector3.UP, n)   # local x along the front, z out of it
	var rot := Basis(Vector3.UP, a) if about_y else Basis(Vector3.BACK, a)
	bx.add_xf(Transform3D(basis * rot * Basis.from_scale(Vector3(su, sy, sd)), _p(fr, u, y, d)), col, m)


# ------------------------------------------------------------------------------------- building

static func build(lv: Level, data: Dictionary, bx: ChunkBoxes, glow: ChunkBoxes) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.seed)
	var fr := frame(data)
	var r: Rect2i = data.rect
	# nothing random lands inside (tumbleweeds, test spots)
	lv.floor_cells = lv.floor_cells.filter(func(c: Vector2i) -> bool: return not r.has_point(c))
	var L: float = fr.L
	var D: float = fr.D
	var uL := L / 2.0 - E        # outer half width
	var dB := D - E              # outer back
	var uI := uL - WB            # inner half width
	var dI0 := PF + WT           # inside, front wall
	var dI1 := dB - WB           # inside, back wall
	var gs := 1.0 if rng.randf() < 0.5 else -1.0   # the end of the counter with the gate behind it
	var lob := clampf((dI1 - dI0) * 0.42, 1.4, 2.0)
	var dC := dI0 + lob          # the counter's lobby face
	var t: Vector3 = fr.t
	var n: Vector3 = fr.n
	var wu := (DOOR + uI) / 2.0                 # front windows
	var dw := dI0 + minf(0.9, lob * 0.5)        # side windows (in the lobby)

	# walls: [face frame at the wall's start, length, openings [p0, p1, y0, y1], colour, course colour]
	var walls := [
		[{"c": _p(fr, -uI, 0, PF), "t": t, "n": n}, 2 * uI, [[uI - DOOR, uI + DOOR, 0.0, DOOR_H],
			[uI - wu - 0.42, uI - wu + 0.42, 1.0, 2.65], [uI + wu - 0.42, uI + wu + 0.42, 1.0, 2.65]], STONE, STONE_DK],
		[{"c": _p(fr, -uI, 0, dB), "t": t, "n": -n, "th": WB}, 2 * uI, [], BRICK, STONE],
		[{"c": _p(fr, uL, 0, E), "t": -n, "n": t, "th": WB}, dB - E, [[dw - E - 0.42, dw - E + 0.42, 1.0, 2.65]], BRICK, STONE],
		[{"c": _p(fr, -uL, 0, E), "t": -n, "n": -t, "th": WB}, dB - E, [[dw - E - 0.42, dw - E + 0.42, 1.0, 2.65]], BRICK, STONE],
	]
	for w: Array in walls:
		_wall(lv, bx, w[0], w[1], w[2], w[3], w[4])
		var f0: Dictionary = w[0]
		for o: Array in w[2]:
			if float(o[2]) > 0.0:   # a window
				var mid := (float(o[0]) + float(o[1])) / 2.0
				var f := {"c": (f0.c as Vector3) + (f0.t as Vector3) * mid, "t": f0.t, "n": f0.n, "th": f0.get("th", WT)}
				_window(lv, bx, f)

	_inside(bx, walls, dI1)
	# floors: portico paving, the threshold, marble inside with dark squares
	bx.sharp = true
	_span(lv, bx, fr, -uI, uI, 0.0, 0.04, E, PF, Color(0.56, 0.51, 0.45), Boxes.STONE)
	_span(lv, bx, fr, -DOOR, DOOR, 0.0, 0.035, PF, dI0, GRANITE, Boxes.STONE)
	_span(lv, bx, fr, -uI, uI, 0.0, 0.03, dI0, dI1, MARBLE, Boxes.PLAIN)
	var tile := 0.6
	var a := 0
	var uu := -uI + 0.03
	while uu < uI - 0.06:
		var b := 0
		var dd := dI0 + 0.05   # (tile edges clear of the counter faces)
		while dd < dI1 - 0.06:
			if (a + b) % 2 == 0:
				_span(lv, bx, fr, uu, minf(uu + tile, uI - 0.03), 0.02, 0.042, dd, minf(dd + tile, dI1 - 0.03), MARBLE_DK, Boxes.PLAIN)
			dd += tile
			b += 1
		uu += tile
		a += 1
	bx.sharp = false

	# roof: a flat tarred slab, a moulded cornice right round, a boarded ceiling with beams under it
	var rs := _p(fr, 0, H + 0.09, (E + dB) / 2.0)
	var rsz := _size(fr, 2 * uL - 0.06, 0.3, dB - E - 0.06)
	bx.add(rs, rsz, TAR, Boxes.ADOBE + 10)
	Houses._col_box(lv, rs, rsz)
	lv.occluder(rs, rsz)
	Houses._sweep(bx, _run(fr, [Vector2(-uL, dB), Vector2(-uL, E), Vector2(uL, E), Vector2(uL, dB), Vector2(-uL, dB)], 0.0, true),
		PackedVector2Array([Vector2(-0.02, 4.13), Vector2(0.05, 4.14), Vector2(0.065, 4.2), Vector2(0.15, 4.24), Vector2(0.155, 4.29), Vector2(0.19, 4.33), Vector2(0.205, 4.39), Vector2(0.0, 4.43),
		Vector2(-0.12, 4.455), Vector2(-0.12, 4.42)]), STONE, Boxes.STONE)
	_quad(bx, fr, -uI, uI, dI0, dI1, H - 0.075, Vector3.DOWN, Boxes.dark(PLASTER, 0.9), Boxes.ADOBE + 10)
	for bu: float in [-uI / 2.0, 0.0, uI / 2.0]:
		_span(lv, bx, fr, bu - 0.08, bu + 0.08, H - 0.22, H - 0.06, dI0, dI1, MAHOGANY, Boxes.GUNWOOD)
	# portico: entablature over the columns, false front with the sign, a pediment
	bx.sharp = true
	_span(lv, bx, fr, -uL - 0.04, uL + 0.04, 3.85, H + 0.06, E - 0.04, PF, STONE, Boxes.STONE, true)
	_span(lv, bx, fr, -uL + 0.2, uL - 0.2, H + 0.06, H + 1.25, E - 0.02, E + 0.28, STONE, Boxes.STONE, true)
	_span(lv, bx, fr, -1.7, 1.7, H + 1.25, H + 1.75, E - 0.01, E + 0.27, STONE, Boxes.STONE, true)
	bx.sharp = false
	lv.occluder(_p(fr, 0, H + 0.65, E + 0.13), _size(fr, 2 * uL - 0.4, 1.19, 0.3))
	_crown(bx, fr, uL)
	var cols := [-1.3, 1.3, -(uI - 0.3), uI - 0.3]
	if uI - 0.3 - 1.3 > 1.6:
		cols.append_array([-(1.3 + uI - 0.3) / 2.0, (1.3 + uI - 0.3) / 2.0])
	for cu: float in cols:
		_column(lv, bx, fr, cu, (E + PF) / 2.0)
	_clock(bx, fr, Vector3(0, 3.33, PF))
	_doorway(bx, fr)
	# the double doors, swung open outwards against the jambs (into the portico, out of the small lobby's way)
	for sgn: float in [-1.0, 1.0]:
		var u := sgn * (DOOR - 0.04)
		Houses._col_box(lv, _p(fr, u, 1.32, PF - 0.39), _size(fr, 0.05, 2.6, 0.78))
		_door_leaf(bx, fr, u, sgn)
	# teller counter: a gap at the gs end lets you behind it
	var lo := minf(-gs * uI, gs * (uI - 1.05))
	var hi := maxf(-gs * uI, gs * (uI - 1.05))
	var ct := 0.04 * gs
	Houses._col_box(lv, _p(fr, (lo + hi) / 2.0 + ct / 2.0, 0.54, dC + 0.25), _size(fr, hi - lo + 0.04, 1.08, 0.58))
	_counter(bx, fr, lo, hi, dC, gs, rng.randf() * TAU)
	# the vault door on the back wall, the safe in the far corner, money and gold by the gate
	var vu := -gs * 0.15
	_vault(lv, bx, fr, vu, dI1, gs)
	_safe(lv, bx, fr, -gs * (uI - 0.45), dI1 - 0.42)
	var bu := gs * 1.25
	while absf(bu) < uI - 0.25:
		_bag(bx, fr, bu + rng.randf_range(-0.05, 0.05), 0.03, dI1 - 0.25 - rng.randf_range(0.0, 0.15), rng.randf() * TAU, rng.randf_range(0.9, 1.1))
		bu += gs * 0.42
	_gold(bx, fr, gs * 1.5, dI1 - 0.62, rng.randf() * TAU)

	# lamps: one over the lobby, one behind the counter
	_lamp(lv, bx, glow, fr, 0.0, (dI0 + dC) / 2.0, L)
	_lamp(lv, bx, glow, fr, gs * 0.9, (dC + 0.54 + dI1) / 2.0, L)

	# guards: two out front either side of the steps, the rest inside
	var behind := (dC + 0.54 + dI1) / 2.0
	var spots := [Vector2(-1.0, -0.45), Vector2(1.0, -0.45), Vector2(-gs * 1.4, behind - 0.1),
			Vector2(-gs * 1.6, dI0 + lob * 0.45), Vector2(gs * 0.5, behind)]
	# always 3-5, however busy the section is
	var sec := Level.section_of_row(fr.c.z)
	var ng := rng.randi_range(3, 5)
	for k in ng:
		var sp: Vector2 = spots[k]
		var pos := _p(fr, sp.x, 0, sp.y)
		# ("roof": true keeps these off the check that every ground outlaw stands on a g/r/b map cell; guards
		# walk and take cover like the rest: enemy_guard.gd ignores the flag)
		lv.markers.append({"pos": pos, "type": "guard", "sec": sec, "roof": true, "bank": true})
	data["door_out"] = _p(fr, 0, 0, -0.5)
	data["portico"] = _p(fr, 0, 0, (E + PF) / 2.0)
	data["lobby"] = _p(fr, 0, 0, dI0 + lob * 0.5)
	data["behind"] = _p(fr, gs * (uI - 0.5), 0, behind)
	data["lobby_side"] = _p(fr, gs * (uI - 0.5), 0, dI0 + lob * 0.5)
	data["gate"] = _p(fr, gs * (uI - 0.5), 0, dC + 0.25)
	data["vault"] = _p(fr, vu, 1.2, dI1 - 0.3)
	data["guards"] = ng


## A wall along f.t from f.c (on its outer face, at the ground), with openings [p0, p1, y0, y1]. Outside: a granite
## plinth, then cut stone (the front) or brick with a stone band (the sides and the back).
static func _wall(lv: Level, bx: Boxes, f: Dictionary, length: float, ops: Array, col: Color, course: Color) -> void:
	var th: float = f.get("th", WT)
	var t: Vector3 = f.t
	var nn: Vector3 = f.n
	var brick := col == BRICK
	var pieces := _pieces(length, ops)
	for pc: Array in pieces:
		var su: float = pc[1] - pc[0]
		var sy: float = pc[3] - pc[2]
		var m: float = (pc[0] + pc[1]) / 2.0
		var pos := Houses._fb(bx, f, m, (pc[2] + pc[3]) / 2.0, -th / 2.0, su, sy, th, Boxes.dark(col, 0.62), Boxes.ADOBE + 10)
		var size := Vector3(absf(t.x) * su + absf(nn.x) * th, sy, absf(t.z) * su + absf(nn.z) * th)
		Houses._col_box(lv, pos, size)
		if pc[2] == 0.0 and pc[3] == H and su > 0.3:
			lv.occluder(pos, size)
		if su < 0.08:
			continue
		if pc[2] == 0.0:
			Houses._fb(bx, f, m, 0.2, 0.02, su - 0.004, 0.4, 0.08, GRANITE, Boxes.STONE)
		if brick:
			_face(bx, f, pc[0], pc[1], maxf(0.36, pc[2]), pc[3], 0.012, BRICK, Boxes.PLASTER, 2.0)
			if pc[2] == 0.0:   # a stone band at the height of the window sills
				_moulding(bx, f, pc[0], pc[1], 0.88, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.045, 0.012), Vector2(0.045, 0.085), Vector2(0.0, 0.11)]), course)
		else:
			_ashlar(bx, f, pc, course)


## The parts of a wall round its openings: [p0, p1, y0, y1] each.
static func _pieces(length: float, ops: Array) -> Array:
	ops.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var pieces := []
	var p := 0.0
	for o: Array in ops:
		if float(o[0]) > p + 0.001:
			pieces.append([p, float(o[0]), 0.0, H])
		if float(o[2]) > 0.0:
			pieces.append([float(o[0]), float(o[1]), 0.0, float(o[2])])
		pieces.append([float(o[0]), float(o[1]), float(o[3]), H])
		p = float(o[1])
	if p < length - 0.001:
		pieces.append([p, length, 0.0, H])
	return pieces


## Blocks of cut stone with sunk joints over the wall piece pc.
static func _ashlar(bx: Boxes, f: Dictionary, pc: Array, joint: Color) -> void:
	const RH := 0.428
	var g := RandomNumberGenerator.new()
	g.seed = hash(Vector3(f.c) * 10.0) + int(float(pc[0]) * 100.0)
	_face(bx, f, pc[0], pc[1], maxf(0.36, pc[2]), pc[3], 0.008, Boxes.dark(joint, 0.8), Boxes.STONE)
	for row in 9:
		var y0 := maxf(0.4 + row * RH, pc[2])
		var y1 := minf(0.4 + (row + 1) * RH, minf(pc[3], 3.85))
		if y1 - y0 < 0.06:
			continue
		var p: float = pc[0]
		while p < float(pc[1]) - 0.01:
			var q := (floorf(p / 0.86 + 0.5 * (row % 2) + 0.01) + 1.0 - 0.5 * (row % 2)) * 0.86
			if q > float(pc[1]) - 0.2:
				q = pc[1]
			_panel(bx, f, p + 0.006, q - 0.006, y0 + 0.006, y1 - 0.006, 0.008, 0.04, 0.022, Boxes.dark(STONE, g.randf_range(0.9, 1.03)), Boxes.STONE)
			p = q


## What the walls look like from inside: panelled wood to the window sills, painted plaster above, a moulding under the ceiling.
static func _inside(bx: Boxes, walls: Array, _dI1: float) -> void:
	for i in 4:
		var w: Array = walls[i]
		var f0: Dictionary = w[0]
		var th: float = f0.get("th", WT)
		var ln: float = w[1]
		var a := 0.0 if i < 2 else PF + WT - E      # (the side walls also stand beside the portico and behind the end walls)
		var b := ln if i < 2 else ln - WB
		var f := {"c": (f0.c as Vector3) - (f0.n as Vector3) * th, "t": f0.t, "n": -(f0.n as Vector3)}
		for pc: Array in _pieces(ln, w[2]):
			var p := maxf(pc[0], a)
			var q := minf(pc[1], b)
			if q - p < 0.02:
				continue
			_face(bx, f, p, q, maxf(0.9, pc[2]), pc[3] - 0.05, 0.01, PLASTER, Boxes.ADOBE + 10)
			if pc[2] > 0.0:
				continue
			_face(bx, f, p, q, 0.03, 0.96, 0.02, Boxes.dark(MAHOGANY, 0.85), Boxes.GUNWOOD)
			_moulding(bx, f, p, q, 0.93, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.03, 0.0), Vector2(0.05, 0.025), Vector2(0.05, 0.05), Vector2(0.0, 0.06)]), MAHOGANY, Boxes.GUNWOOD)
			_moulding(bx, f, p, q, 0.03, PackedVector2Array([Vector2(0.035, 0.0), Vector2(0.035, 0.12), Vector2(0.015, 0.15)]), Boxes.dark(MAHOGANY, 0.75), Boxes.GUNWOOD)
			var n := maxi(1, roundi((q - p) / 0.6))
			for k in n:
				var u := p + (k + 0.5) * (q - p) / n
				var hw := (q - p) / n / 2.0 - 0.05
				if hw > 0.05:
					_panel(bx, f, u - hw, u + hw, 0.23, 0.87, 0.02, 0.018, 0.035, MAHOGANY, Boxes.GUNWOOD)
		_moulding(bx, f, a, b, H - 0.2, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.03, 0.01), Vector2(0.045, 0.05), Vector2(0.09, 0.09), Vector2(0.09, 0.13)]), Boxes.dark(PLASTER, 1.08), Boxes.ADOBE + 10)


# Small parts, in a frame's own coordinates (u along, y up, d inwards; f: a face, o out of it).

static func _rod(bx: Boxes, fr: Dictionary, a: Vector3, b: Vector3, r0: float, r1: float, col: Color, m := Boxes.METAL, sides := 8, caps := 3) -> void:
	Houses._bar(bx, _p(fr, a.x, a.y, a.z), _p(fr, b.x, b.y, b.z), r0, r1, col, m, sides, caps)


## A round plate facing the road (or the lobby), from depth d out to d - thick.
static func _plate(bx: Boxes, fr: Dictionary, u: float, y: float, d: float, thick: float, r: float, col: Color, m := Boxes.METAL, sides := 20, taper := 1.0) -> void:
	_rod(bx, fr, Vector3(u, y, d), Vector3(u, y, d - thick), r, r * taper, col, m, sides, 2)


## A ring in the plane of the front.
static func _ring(bx: Boxes, fr: Dictionary, u: float, y: float, d: float, r: float, thick: float, col: Color, m := Boxes.BRASS, n := 20, from := 0.0, to := TAU) -> void:
	var frames := []
	var line := PackedVector2Array()
	for k in 7:
		line.append(Vector2(cos(k * TAU / 6.0), sin(k * TAU / 6.0)) * thick)
	for k in n + 1:
		var a := lerpf(from, to, float(k) / n)
		var x: Vector3 = (fr.t as Vector3) * cos(a) + Vector3.UP * sin(a)
		frames.append([_p(fr, u, y, d) + x * r, x, fr.n])
	Houses._sweep(bx, frames, line, col, m, true, to - from < TAU - 0.01)


## A flat piece of a face f, `o` in front of it. said: the shader's grain or brickwork (UV.y).
static func _face(bx: Boxes, f: Dictionary, u0: float, u1: float, y0: float, y1: float, o: float, col: Color, m: int, said := 0.5) -> void:
	var to := Houses._tile(bx, Houses._pt(f, (u0 + u1) / 2.0, 0, 0))
	to.add_quad(Houses._pt(f, u0, y0, o), Houses._pt(f, u1, y0, o), Houses._pt(f, u1, y1, o), Houses._pt(f, u0, y1, o), f.n, col, Vector2(m * 10 + 0.5, said))
	if to != bx:
		to.lift = 0.0


## A level piece at height y.
static func _quad(bx: Boxes, fr: Dictionary, u0: float, u1: float, d0: float, d1: float, y: float, out: Vector3, col: Color, m: int) -> void:
	var to := Houses._tile(bx, _p(fr, (u0 + u1) / 2.0, 0, (d0 + d1) / 2.0))
	to.add_quad(_p(fr, u0, y, d0), _p(fr, u1, y, d0), _p(fr, u1, y, d1), _p(fr, u0, y, d1), out, col, Vector2(m * 10 + 0.5, 0.5))
	if to != bx:
		to.lift = 0.0


## A raised panel (or a block of stone) on a face: bevelled edges `bev` wide, `rise` high from `o`.
static func _panel(bx: Boxes, f: Dictionary, u0: float, u1: float, y0: float, y1: float, o: float, rise: float, bev: float, col: Color, m := Boxes.GUNWOOD) -> void:
	bev = minf(bev, minf(u1 - u0, y1 - y0) * 0.4)
	var to := Houses._tile(bx, Houses._pt(f, (u0 + u1) / 2.0, 0, 0))
	var uv := Vector2(m * 10 + 0.5, 0.5)
	var a := [Vector2(u0, y0), Vector2(u1, y0), Vector2(u1, y1), Vector2(u0, y1)]
	var b := [Vector2(u0 + bev, y0 + bev), Vector2(u1 - bev, y0 + bev), Vector2(u1 - bev, y1 - bev), Vector2(u0 + bev, y1 - bev)]
	var side := [Vector3.DOWN, f.t, Vector3.UP, -(f.t as Vector3)]
	var pa := a.map(func(v: Vector2) -> Vector3: return Houses._pt(f, v.x, v.y, o))
	var pb := b.map(func(v: Vector2) -> Vector3: return Houses._pt(f, v.x, v.y, o + rise))
	for k in 4:
		var j := (k + 1) % 4
		to.add_quad(pa[k], pa[j], pb[j], pb[k], (f.n as Vector3) + (side[k] as Vector3) * signf(rise), col, uv)
	to.add_quad(pb[0], pb[1], pb[2], pb[3], f.n, col, uv)
	if to != bx:
		to.lift = 0.0


## A straight moulding on a face from u0 to u1, its foot at y; line: its outline (out, up).
static func _moulding(bx: Boxes, f: Dictionary, u0: float, u1: float, y: float, line: PackedVector2Array, col: Color, m := Boxes.STONE, caps := true) -> void:
	Houses._sweep(bx, [[Houses._pt(f, u0, y, 0), f.n, Vector3.UP], [Houses._pt(f, u1, y, 0), f.n, Vector3.UP]], line, col, m, false, caps)


## Frames for a moulding along a path of (u, d) points, mitred at its corners: outside is to the left as you go.
static func _run(fr: Dictionary, pts: Array, y: float, closed := false) -> Array:
	var out := []
	var last := pts.size() - 1
	for i in last + 1:
		var d0: Vector2 = (pts[i] - pts[i - 1] if i > 0 else (pts[last] - pts[last - 1] if closed else pts[1] - pts[0])).normalized()
		var d1: Vector2 = (pts[i + 1] - pts[i] if i < last else (pts[1] - pts[0] if closed else pts[last] - pts[last - 1])).normalized()
		var n0 := Vector2(d0.y, -d0.x)
		var n1 := Vector2(d1.y, -d1.x)
		var mi := (n0 + n1) / maxf(0.3, 1.0 + n0.dot(n1))
		out.append([_p(fr, pts[i].x, y, pts[i].y), (fr.t as Vector3) * mi.x - (fr.n as Vector3) * mi.y, Vector3.UP])
	return out


## Everything over the columns that has no collision of its own: mouldings, corner stones, dentils, the pediment, urns, the sign.
static func _crown(bx: Boxes, fr: Dictionary, uL: float) -> void:
	var e := uL + 0.04
	var f := {"c": _p(fr, 0, 0, E - 0.04), "t": fr.t, "n": fr.n}
	Houses._sweep(bx, _run(fr, [Vector2(-e, PF), Vector2(-e, E - 0.04), Vector2(e, E - 0.04), Vector2(e, PF)], 0.0),
		PackedVector2Array([Vector2(-0.01, 3.84), Vector2(0.012, 3.84), Vector2(0.012, 3.93), Vector2(0.03, 3.94), Vector2(0.03, 4.02), Vector2(0.06, 4.045), Vector2(0.06, 4.075), Vector2(0.01, 4.09), Vector2(0.01, 4.2)]), STONE, Boxes.STONE, false, true)
	var n := int((2 * uL) / 0.19)
	bx.sharp = true
	for k in n:
		_box(bx, fr, -uL + (k + 0.5) * 2 * uL / n, 4.17, E - 0.075, 0.1, 0.085, 0.11, Boxes.dark(STONE, 0.95), Boxes.STONE)
	bx.sharp = false
	# corner stones up the four corners, granite under them; plain stone where the side walls flank the portico
	for sg: float in [-1.0, 1.0]:
		_box(bx, fr, sg * (uL - WB / 2.0 + 0.015), 0.205, E + 0.2, WB + 0.12, 0.41, 0.52, Boxes.dark(GRANITE, 0.96), Boxes.STONE)
		_box(bx, fr, sg * (uL - 0.18), 0.205, float(fr.D) - E - 0.18, 0.52, 0.41, 0.52, Boxes.dark(GRANITE, 0.96), Boxes.STONE)
		_face(bx, {"c": _p(fr, sg * (uL - WB), 0, 0), "t": -(fr.n as Vector3), "n": -(fr.t as Vector3) * sg}, E, PF, 0.03, 3.86, 0.01, Boxes.dark(STONE, 0.95), Boxes.STONE)
		for row in 8:
			var dl := 0.56 if row % 2 else 0.36
			var y := 0.4 + (row + 0.5) * 0.429
			_box(bx, fr, sg * (uL - WB / 2.0 + 0.004), y, E - 0.03 + dl / 2.0, WB + 0.056, 0.415, dl, Boxes.dark(STONE, 0.94 + 0.05 * (row % 2)), Boxes.STONE)
			dl = 0.92 - dl
			var back := float(fr.D) - E + 0.03
			_box(bx, fr, sg * (uL + 0.03 - dl / 2.0), y, back - (0.92 - dl) / 2.0, dl, 0.415, 0.92 - dl, Boxes.dark(STONE, 0.94 + 0.05 * (row % 2)), Boxes.STONE)
	# coping along the false front, posts at its ends with an urn on each, curved shoulders up to the raised middle
	var w := uL - 0.2
	Houses._sweep(bx, _run(fr, [Vector2(-w, E + 0.28), Vector2(-w, E - 0.02), Vector2(w, E - 0.02), Vector2(w, E + 0.28), Vector2(-w, E + 0.28)], H, true),
		PackedVector2Array([Vector2(-0.01, 1.14), Vector2(0.03, 1.15), Vector2(0.045, 1.2), Vector2(0.09, 1.235), Vector2(0.095, 1.29), Vector2(-0.12, 1.31)]), Boxes.dark(STONE, 0.96), Boxes.STONE)
	for sg: float in [-1.0, 1.0]:
		_box(bx, fr, sg * (w - 0.17), H + 0.68, E + 0.13, 0.36, 1.0, 0.36, Boxes.dark(STONE, 0.97), Boxes.STONE)
		var fu := {"c": _p(fr, 0, 0, E - 0.05), "t": fr.t, "n": fr.n}
		_panel(bx, fu, sg * (w - 0.17) - 0.11, sg * (w - 0.17) + 0.11, H + 0.42, H + 1.02, 0.0, 0.022, 0.03, STONE, Boxes.STONE)
		Houses._turn(bx, _p(fr, sg * (w - 0.17), H + 1.29, E + 0.13), [[0.0, 0.13], [0.05, 0.13], [0.07, 0.06], [0.13, 0.05], [0.2, 0.13], [0.32, 0.17], [0.39, 0.165], [0.41, 0.185], [0.44, 0.185], [0.46, 0.12],
			[0.53, 0.08], [0.56, 0.045], [0.6, 0.05], [0.64, 0.015]], STONE, Boxes.STONE, 12)
		var top := PackedVector2Array()
		var low := PackedVector2Array()
		var x1 := minf(0.62, w - 0.42 - 1.7)
		if x1 > 0.12:
			for k in 7:
				var a := k / 6.0 * PI / 2.0
				top.append(Vector2(sg * (1.69 + x1 * (1.0 - cos(a))), H + 1.29 + 0.4 * (1.0 - sin(a))))
				low.append(Vector2(top[k].x, H + 1.27))
			if sg < 0:
				top.reverse()
				low.reverse()
			Houses._slab(bx, top, low, fu, -0.09, 0.2, Boxes.dark(STONE, 0.97), Boxes.STONE)
		_rod(bx, fr, Vector3(sg * 1.1, H + 0.3, E + 1.05), Vector3(sg * 1.1, H + 1.1, E + 0.27), 0.04, 0.035, MAHOGANY, Boxes.OLDWOOD, 6, 0)   # props behind it
	# the pediment on the raised middle: a level cornice, the triangle, two sloping cornices, a gilt star
	var y0 := H + 1.74
	Houses._sweep(bx, _run(fr, [Vector2(-1.7, E + 0.27), Vector2(-1.7, E - 0.01), Vector2(1.7, E - 0.01), Vector2(1.7, E + 0.27), Vector2(-1.7, E + 0.27)], y0, true),
		PackedVector2Array([Vector2(-0.01, -0.06), Vector2(0.03, -0.05), Vector2(0.05, 0.0), Vector2(0.11, 0.03), Vector2(0.115, 0.075), Vector2(-0.2, 0.09)]), STONE, Boxes.STONE)
	const PK := 0.72
	var fp := {"c": _p(fr, 0, 0, E + 0.02), "t": fr.t, "n": fr.n}
	Houses._slab(bx, PackedVector2Array([Vector2(-1.72, y0 + 0.09), Vector2(0, y0 + PK), Vector2(1.72, y0 + 0.09)]), PackedVector2Array([Vector2(-1.72, y0 + 0.03), Vector2(0, y0 + 0.03), Vector2(1.72, y0 + 0.03)]), fp, 0.0, 0.22, Boxes.dark(STONE, 0.88), Boxes.STONE)
	var sl := Vector2(1.83, PK - 0.03).normalized()
	var fs := []
	for q: Array in [[-1.83, 0.06, Vector2(-sl.y, sl.x)], [0.0, PK + 0.03, Vector2(0, 1.0 / sl.x)], [1.83, 0.06, Vector2(sl.y, sl.x)]]:
		var up: Vector2 = q[2]
		fs.append([Houses._pt(fp, q[0], y0 + q[1], 0.0), fr.n, (fr.t as Vector3) * up.x + Vector3.UP * up.y])
	Houses._sweep(bx, fs, PackedVector2Array([Vector2(-0.27, -0.04), Vector2(0.03, -0.04), Vector2(0.05, 0.0), Vector2(0.13, 0.03), Vector2(0.145, 0.09), Vector2(-0.3, 0.1), Vector2(-0.3, -0.03)]), STONE, Boxes.STONE, false, true)
	Houses._turn(bx, _p(fr, 0, y0 + PK + 0.11, E + 0.1), [[0.0, 0.11], [0.05, 0.11], [0.07, 0.05], [0.11, 0.05], [0.15, 0.11], [0.22, 0.13], [0.3, 0.1], [0.36, 0.03]], STONE, Boxes.STONE, 12)
	_plate(bx, fr, 0, y0 + 0.34, E + 0.03, 0.04, 0.2, Boxes.dark(STONE, 0.72), Boxes.STONE, 18)
	for k in 5:
		var a0 := PI / 2.0 + k * TAU / 5.0
		for h: float in [-1.0, 1.0]:   # each point of the star has a ridge down its middle
			var a1 := a0 + h * PI / 5.0
			var to := Houses._tile(bx, _p(fr, 0, 0, E))
			var c := Houses._pt(fp, 0, y0 + 0.34, 0.075)
			to.add_quad(c, Houses._pt(fp, cos(a0) * 0.17, y0 + 0.34 + sin(a0) * 0.17, 0.035), Houses._pt(fp, cos(a1) * 0.07, y0 + 0.34 + sin(a1) * 0.07, 0.035), c, fr.n, GOLD, Vector2(180.5, 0.5))
			if to != bx:
				to.lift = 0.0
	# the sign: a long green board in a gilt frame, and the name of the place over it
	var fg := {"c": _p(fr, 0, 0, E - 0.02), "t": fr.t, "n": fr.n}
	var y := H + 0.68
	_box(bx, fr, 0, y, E - 0.035, 3.0, 0.78, 0.05, SIGN_C, Boxes.OLDWOOD)
	var frames := []
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		frames.append([Houses._pt(fg, q.x * 1.5, y + q.y * 0.39, 0.0), (fr.t as Vector3) * q.x + Vector3.UP * q.y, fr.n])
	Houses._sweep(bx, frames, PackedVector2Array([Vector2(0.03, -0.01), Vector2(0.035, 0.05), Vector2(0.0, 0.075), Vector2(-0.045, 0.06), Vector2(-0.05, 0.035)]), GOLD, Boxes.BRASS)
	_letters(bx, fg, "BANK", y, 0.036, 2.3, 0.5, GOLD)
	Houses._text(bx, {"c": _p(fr, 0, 0, E - 0.01), "t": fr.t, "n": fr.n}, "FIRST TERRITORIAL", 0, H + 1.51, 0.012, 2.9, 0.2, Color(0.3, 0.21, 0.15))


## Cut-out letters standing 3 cm off a face, their middle at height y.
static func _letters(bx: Boxes, f: Dictionary, word: String, y: float, o: float, w: float, h: float, col: Color) -> void:
	var step := minf(w / (word.length() * 5.8 - 1.8), h / 6.0 * 1.2)
	var x0 := -step * (word.length() * 5.8 - 1.8) / 2.0
	var to := Houses._tile(bx, f.c)
	var uv := Vector2(Boxes.BRASS * 10 + 0.5, 0.5)
	for i in word.length():
		var no := 0
		for stroke in String(Houses.PEN[word[i]]).split(" ", false):
			for k in range(0, stroke.length() - 2, 2):
				var a := Vector2(x0 + (i * 5.8 + int(stroke[k])) * step, y + (int(stroke[k + 1]) - 3.0) * h / 6.0)
				var b := Vector2(x0 + (i * 5.8 + int(stroke[k + 2])) * step, y + (int(stroke[k + 3]) - 3.0) * h / 6.0)
				var d := (b - a).normalized()
				var side := Vector2(-d.y, d.x) * step * (0.42 if absf(d.y) > 0.3 else 0.27)
				a -= d * step * 0.2
				b += d * step * 0.2
				var oo := o + 0.03 + no * 0.0008   # (strokes that cross are never in quite the same plane)
				no += 1
				var q := [a - side, b - side, b + side, a + side]
				to.add_quad(Houses._pt(f, q[0].x, q[0].y, oo), Houses._pt(f, q[1].x, q[1].y, oo), Houses._pt(f, q[2].x, q[2].y, oo), Houses._pt(f, q[3].x, q[3].y, oo), f.n, col, uv)
				for j in 4:
					var v0: Vector2 = q[j]
					var v1: Vector2 = q[(j + 1) % 4]
					var od := Vector2(v1.y - v0.y, v0.x - v1.x)
					to.add_quad(Houses._pt(f, v0.x, v0.y, o - 0.006), Houses._pt(f, v1.x, v1.y, o - 0.006), Houses._pt(f, v1.x, v1.y, oo), Houses._pt(f, v0.x, v0.y, oo), (f.t as Vector3) * od.x + Vector3.UP * od.y, Boxes.dark(col, 0.7), uv)
	if to != bx:
		to.lift = 0.0

## A window in the face frame f (at its middle): a stone surround with a sill on brackets and a hood over it, round iron
## bars outside, glazing bars and six real Glass panes in the middle of the wall.
static func _window(lv: Level, bx: Boxes, f: Dictionary) -> void:
	var th: float = f.get("th", WT)
	var sg := Boxes.STONE
	for sd: float in [-1.0, 1.0]:
		Houses._fb(bx, f, sd * 0.5, 1.83, 0.0, 0.17, 1.66, 0.16, STONE, sg)
		Houses._fb(bx, f, sd * 0.433, 1.83, -th / 2.0, 0.05, 1.62, th - 0.02, STONE_DK, sg)
		Houses._fb(bx, f, sd * 0.5, 0.86, 0.06, 0.12, 0.14, 0.14, STONE_DK, sg)
	Houses._fb(bx, f, 0, 0.96, 0.02, 1.24, 0.09, 0.28, STONE, sg)
	Houses._fb(bx, f, 0, 2.72, -0.05, 1.2, 0.16, 0.28, STONE, sg)
	_moulding(bx, f, -0.68, 0.68, 2.79, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.1, 0.0), Vector2(0.12, 0.03), Vector2(0.17, 0.05), Vector2(0.18, 0.09), Vector2(0.0, 0.12)]), STONE)
	var top := PackedVector2Array()     # a low arch on the hood, with a keystone
	var low := PackedVector2Array()
	for k in 9:
		var x := k / 4.0 - 1.0
		top.append(Vector2(x * 0.6, 2.9 + 0.17 * sqrt(maxf(0.0, 1.0 - x * x))))
		low.append(Vector2(x * 0.6, 2.88))
	Houses._slab(bx, top, low, f, 0.1, 0.12, Boxes.dark(STONE, 0.95), sg)
	bx.add_loft(Boxes.loft([[0, 2.62, 0.07, 0.13, 0.16], [0, 2.8, 0.09, 0.17, 0.2], [0, 3.1, 0.11, 0.22, 0.22], [0, 3.13, 0.11, 0.19, 0.18]], Boxes.dark(STONE, 1.05), sg, 7.0, 8), Houses._fx(f))
	for k in 5:
		Houses._bar(bx, Houses._pt(f, -0.32 + k * 0.16, 1.0, 0.03), Houses._pt(f, -0.32 + k * 0.16, 2.66, 0.03), 0.013, 0.013, Houses.IRON, Boxes.METAL, 6, 0)
	for y: float in [1.4, 2.25]:
		Houses._fs(bx, f, 0, y, 0.03, 0.86, 0.04, 0.016, Houses.IRON, Boxes.METAL)
	Houses._fs(bx, f, 0, 1.825, -th / 2.0, 0.03, 1.65, 0.06, Houses.TRIM)
	for y: float in [1.55, 2.1]:
		Houses._fs(bx, f, 0, y, -th / 2.0, 0.84, 0.03, 0.04, Houses.TRIM)
	var o: Vector3 = f.n
	var basis := Basis(Vector3.UP.cross(o), Vector3.UP, o)
	for pu: float in [-0.205, 0.205]:
		for py in [1.275, 1.825, 2.375]:
			var g := Glass.new()
			g.setup(Vector2(0.39, 0.52))
			lv.add_child(g)
			g.global_transform = Transform3D(basis, (f.c as Vector3) - o * (th / 2.0) + (f.t as Vector3) * pu + Vector3.UP * py)


## A stone column at (u, d) in the portico: plinth, rounded foot, a fluted shaft that narrows upward, scrolls and a slab on top.
static func _column(lv: Level, bx: Boxes, fr: Dictionary, u: float, d: float) -> void:
	var at := _p(fr, u, 0, d)
	var sm := Boxes.STONE
	_box(bx, fr, u, 0.08, d, 0.5, 0.16, 0.5, GRANITE, sm)
	Houses._turn(bx, at, [[0.15, 0.235], [0.18, 0.25], [0.23, 0.25], [0.26, 0.225], [0.28, 0.205], [0.31, 0.215], [0.34, 0.215], [0.36, 0.19]], STONE, sm, 14)
	var line := PackedVector2Array()
	for k in 12:   # twelve flutes
		var a := k * TAU / 12.0
		for q: Array in [[-0.055, 1.0], [0.055, 1.0], [0.16, 0.9], [0.363, 0.9]]:
			line.append(Vector2(cos(a + q[0]), sin(a + q[0])) * float(q[1]))
	line.append(line[0])
	var frames := []
	for q: Array in [[0.35, 0.197], [1.4, 0.195], [2.5, 0.182], [3.46, 0.163]]:
		frames.append([at + Vector3.UP * float(q[0]), Vector3.RIGHT * float(q[1]), Vector3.BACK * float(q[1])])
	Houses._sweep(bx, frames, line, STONE, sm)
	Houses._turn(bx, at, [[3.43, 0.17], [3.455, 0.19], [3.48, 0.17], [3.52, 0.17], [3.6, 0.225], [3.64, 0.225]], STONE, sm, 14)
	for sd: float in [-1.0, 1.0]:
		_rod(bx, fr, Vector3(u + sd * 0.225, 3.6, d - 0.225), Vector3(u + sd * 0.225, 3.6, d + 0.225), 0.092, 0.092, STONE, sm, 12)
		_rod(bx, fr, Vector3(u + sd * 0.225, 3.6, d), Vector3(u + sd * 0.225, 3.6, d - 0.243), 0.052, 0.04, STONE_DK, sm, 8, 2)
	_box(bx, fr, u, 3.675, d, 0.5, 0.075, 0.44, STONE, sm)
	_box(bx, fr, u, 3.78, d, 0.56, 0.13, 0.52, Boxes.dark(STONE, 1.03), sm)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.22
	cyl.height = 3.85
	cs.shape = cyl
	cs.position = _p(fr, u, 3.85 / 2.0, d)
	lv.body.add_child(cs)


## A round clock over the door (in the portico): brass rim, cream face with twelve marks, two hands.
static func _clock(bx: Boxes, fr: Dictionary, at: Vector3) -> void:
	_plate(bx, fr, at.x, at.y, at.z, 0.075, 0.33, Boxes.dark(MAHOGANY, 1.2), Boxes.GUNWOOD, 24, 0.94)
	_plate(bx, fr, at.x, at.y, at.z, 0.082, 0.27, Color(0.93, 0.89, 0.78), Boxes.PLAIN, 24)
	_ring(bx, fr, at.x, at.y, at.z - 0.08, 0.28, 0.022, BRASS, Boxes.BRASS, 24)
	var ink := Color(0.12, 0.1, 0.09)
	bx.sharp = true
	for k in 12:
		var a := k * TAU / 12.0
		_turned(bx, fr, at.x + cos(a) * 0.215, at.y + sin(a) * 0.215, at.z - 0.084, 0.055 if k % 3 == 0 else 0.032, 0.016, 0.006, a, ink)
	_turned(bx, fr, at.x + 0.055, at.y + 0.04, at.z - 0.088, 0.026, 0.15, 0.007, -0.95, ink)
	_turned(bx, fr, at.x - 0.035, at.y + 0.085, at.z - 0.094, 0.017, 0.2, 0.007, 0.35, ink)
	bx.sharp = false
	_plate(bx, fr, at.x, at.y, at.z - 0.085, 0.02, 0.02, BRASS, Boxes.BRASS, 8)


## The stone surround of the double door: jambs on blocks, a lintel, a ledge on scrolled brackets.
static func _doorway(bx: Boxes, fr: Dictionary) -> void:
	var f := {"c": _p(fr, 0, 0, PF), "t": fr.t, "n": fr.n}
	var sm := Boxes.STONE
	for sg: float in [-1.0, 1.0]:
		var x := sg * (DOOR + 0.11)
		Houses._fb(bx, f, x, 1.45, 0.03, 0.2, 2.5, 0.14, STONE, sm)
		Houses._fb(bx, f, x, 0.17, 0.035, 0.24, 0.34, 0.19, GRANITE, sm)
		Houses._fb(bx, f, sg * DOOR, 1.36, -0.15, 0.05, 2.68, 0.29, STONE_DK, sm)
		_panel(bx, f, x - 0.055, x + 0.055, 0.5, 2.5, 0.1, 0.014, 0.02, Boxes.dark(STONE, 1.04), sm)
		bx.add_loft(Boxes.loft([[x, 2.62, 0.09, 0.14, 0.05], [x, 2.68, 0.13, 0.15, 0.1], [x, 2.78, 0.13, 0.16, 0.13], [x, 2.87, 0.16, 0.17, 0.2],
			[x, 2.9, 0.16, 0.17, 0.2]], STONE_DK, sm, 6.0, 8), Houses._fx(f))
	Houses._fb(bx, f, 0, 2.75, -0.05, 2.24, 0.17, 0.32, STONE, sm)
	_moulding(bx, f, -1.2, 1.2, 2.88, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.2, 0.0), Vector2(0.21, 0.03), Vector2(0.27, 0.045), Vector2(0.28, 0.08), Vector2(0.0, 0.1)]), STONE)


## A leaf of the double door, standing open into the portico at u: stiles and rails with raised panels on both sides.
static func _door_leaf(bx: Boxes, fr: Dictionary, u: float, sgn: float) -> void:
	var m := Boxes.GUNWOOD
	var d0 := PF - 0.78
	_span(null, bx, fr, u - 0.014, u + 0.014, 0.05, 2.6, d0 + 0.05, PF - 0.03, Boxes.dark(DOOR_C, 0.75), m)
	for q: Array in [[d0, d0 + 0.12], [PF - 0.12, PF - 0.002]]:
		_span(null, bx, fr, u - 0.027, u + 0.027, 0.02, 2.62, q[0], q[1], DOOR_C, m)
	for y: Array in [[0.03, 0.27], [0.95, 1.15], [2.0, 2.12], [2.46, 2.61]]:
		_span(null, bx, fr, u - 0.023, u + 0.023, y[0], y[1], d0 + 0.09, PF - 0.09, DOOR_C, m)
	for h: float in [-1.0, 1.0]:
		var side := {"c": _p(fr, u, 0, (d0 + PF) / 2.0), "t": -(fr.n as Vector3) * h, "n": (fr.t as Vector3) * h}
		for y: Array in [[0.29, 0.93], [1.17, 1.98], [2.14, 2.44]]:
			_panel(bx, side, -0.25, 0.25, y[0], y[1], 0.0142, 0.014, 0.05, Boxes.dark(DOOR_C, 1.35), m)
	var x := u - sgn * 0.027       # the brass on the side you see: a pull bar on two feet, a kick plate
	_rod(bx, fr, Vector3(x - sgn * 0.055, 0.9, d0 + 0.06), Vector3(x - sgn * 0.055, 1.42, d0 + 0.06), 0.015, 0.015, BRASS, Boxes.BRASS, 8)
	for y: float in [0.96, 1.36]:
		_rod(bx, fr, Vector3(x + sgn * 0.01, y, d0 + 0.06), Vector3(x - sgn * 0.05, y, d0 + 0.06), 0.02, 0.012, BRASS, Boxes.BRASS, 8, 0)
	bx.sharp = true
	_span(null, bx, fr, minf(x + sgn * 0.02, x - sgn * 0.007), maxf(x + sgn * 0.02, x - sgn * 0.007), 0.06, 0.24, d0 + 0.05, PF - 0.06, BRASS, Boxes.BRASS)
	bx.sharp = false


## The teller counter from lo to hi: panelled mahogany with little pilasters, a marble top, a brass grille with two arched
## teller windows; drawers on the side of the tellers; ledgers, an ink stand, a bell, scales and coins on it.
static func _counter(bx: Boxes, fr: Dictionary, lo: float, hi: float, dC: float, gs: float, bag_a: float) -> void:
	var m := Boxes.GUNWOOD
	var ge := hi if gs > 0 else lo     # the gate end
	var we := lo if gs > 0 else hi     # the wall end
	var ex := 0.02 * gs
	var ct := 0.04 * gs
	var dk := Boxes.dark(MAHOGANY, 0.7)
	_span(null, bx, fr, lo, hi, 0.0, 1.02, dC, dC + 0.5, Boxes.dark(MAHOGANY, 0.85), m)
	_span(null, bx, fr, minf(we, ge + ex), maxf(we, ge + ex), 0.0, 0.13, dC - 0.035, dC + 0.52, dk, m)
	_span(null, bx, fr, minf(we, ge + ct), maxf(we, ge + ct), 1.035, 1.085, dC - 0.05, dC + 0.545, MARBLE, Boxes.PLAIN)
	_span(null, bx, fr, minf(we, ge + ex), maxf(we, ge + ex), 0.985, 1.037, dC - 0.03, dC + 0.525, MAHOGANY, m)
	var f := {"c": _p(fr, 0, 0, dC), "t": fr.t, "n": fr.n}
	var back := {"c": _p(fr, 0, 0, dC + 0.5), "t": -(fr.t as Vector3), "n": -(fr.n as Vector3)}
	var n := maxi(3, roundi((hi - lo) / 0.62))
	var w := (hi - lo) / n
	for k in n:
		var u := lo + (k + 0.5) * w
		_panel(bx, f, u - w / 2.0 + 0.07, u + w / 2.0 - 0.07, 0.2, 0.92, 0.0, 0.03, 0.03, Boxes.dark(MAHOGANY, 1.1), m)
		_panel(bx, f, u - w / 2.0 + 0.13, u + w / 2.0 - 0.13, 0.27, 0.85, 0.03, 0.018, 0.045, Boxes.dark(MAHOGANY, 1.35), m)
		for y: Array in [[0.2, 0.44], [0.47, 0.71], [0.74, 0.95]]:
			_panel(bx, back, -u - w / 2.0 + 0.04, -u + w / 2.0 - 0.04, y[0], y[1], 0.0, 0.02, 0.02, Boxes.dark(MAHOGANY, 1.15), m)
			_rod(bx, fr, Vector3(u, (y[0] + y[1]) / 2.0, dC + 0.515), Vector3(u, (y[0] + y[1]) / 2.0, dC + 0.55), 0.012, 0.02, BRASS, Boxes.BRASS, 7, 2)
	for k in n + 1:
		var u := clampf(lo + k * w, lo + 0.035, hi - 0.035)
		_box(bx, fr, u, 0.553, dC - 0.002, 0.055, 0.85, 0.04, MAHOGANY, m)
	# the grille
	var wins := [lo + (hi - lo) / 3.0, lo + (hi - lo) * 2.0 / 3.0]
	var bd := dC + 0.25
	var bars := roundi((hi - lo - 0.12) / 0.1)
	for k in bars + 1:
		var u := lerpf(lo + 0.06, hi - 0.06, float(k) / bars)
		if absf(u - wins[0]) > 0.27 and absf(u - wins[1]) > 0.27:
			_rod(bx, fr, Vector3(u, 1.08, bd), Vector3(u, 2.24, bd), 0.009, 0.009, BRASS, Boxes.BRASS, 6, 0)
			if k % 2 == 0:
				Houses._turn(bx, _p(fr, u, 0, bd), [[2.25, 0.012], [2.29, 0.026], [2.33, 0.022], [2.4, 0.004]], BRASS, Boxes.BRASS, 6)
	for y: float in [1.1, 2.24]:
		_rod(bx, fr, Vector3(lo, y, bd), Vector3(hi, y, bd), 0.02, 0.02, BRASS, Boxes.BRASS, 8)
	for q: Array in [[lo, wins[0] - 0.235], [wins[0] + 0.235, wins[1] - 0.235], [wins[1] + 0.235, hi]]:
		_rod(bx, fr, Vector3(q[0], 1.95, bd), Vector3(q[1], 1.95, bd), 0.013, 0.013, BRASS, Boxes.BRASS, 6, 0)
	for u: float in [lo + 0.03, hi - 0.03]:
		Houses._turn(bx, _p(fr, u, 0, bd), [[1.08, 0.045], [1.13, 0.045], [1.15, 0.025], [2.26, 0.022], [2.29, 0.042], [2.33, 0.045], [2.38, 0.012]], BRASS, Boxes.BRASS, 10)
	for wc: float in wins:
		for sgn: float in [-1.0, 1.0]:
			Houses._turn(bx, _p(fr, wc + sgn * 0.235, 0, bd), [[1.08, 0.04], [1.12, 0.04], [1.14, 0.024], [2.26, 0.022], [2.28, 0.036], [2.32, 0.036], [2.36, 0.01]], BRASS, Boxes.BRASS, 10)
		_ring(bx, fr, wc, 1.72, bd, 0.225, 0.013, BRASS, Boxes.BRASS, 10, 0.0, PI)
		for k in 5:       # the fan in the arch and up to the rail
			var a := (k + 1) * PI / 6.0
			_rod(bx, fr, Vector3(wc + cos(a) * 0.225, 1.72 + sin(a) * 0.225, bd), Vector3(wc + cos(a) * 0.225, 2.24, bd), 0.007, 0.007, BRASS, Boxes.BRASS, 5, 0)
		var fs := {"c": _p(fr, wc, 0, bd - 0.03), "t": fr.t, "n": fr.n}
		Houses._fs(bx, fs, 0, 2.24, 0.0, 0.4, 0.1, 0.02, SIGN_C)
		Houses._text(bx, fs, "TELLER", 0, 2.24, 0.012, 0.34, 0.06, GOLD)
		_box(bx, fr, wc, 1.092, dC + 0.1, 0.3, 0.018, 0.2, Boxes.dark(BRASS, 0.8), Boxes.BRASS)   # the tray
		for k in 3:
			_coins(bx, _p(fr, wc - 0.07 + k * 0.06, 1.1, dC + 0.08 + 0.03 * (k % 2)), 2 + k * 2)
	# on the counter
	for q: Array in [[wins[0] + 0.45, 0.12, Color(0.42, 0.13, 0.1)], [wins[1] + 0.1, 0.42, Color(0.18, 0.25, 0.22)]]:   # open ledgers
		for h: float in [-1.0, 1.0]:
			_turned(bx, fr, float(q[0]) + h * 0.085, 1.104, dC + float(q[1]), 0.16, 0.026, 0.23, 0.0, q[2], Boxes.LEATHER)
			_turned(bx, fr, float(q[0]) + h * 0.08, 1.122, dC + float(q[1]), 0.145, 0.022, 0.21, h * -0.05, PAPER, Boxes.PLAIN)
	var bell := _p(fr, wins[1] - 0.36, 1.085, dC + 0.1)
	Houses._turn(bx, bell, [[0.0, 0.055], [0.012, 0.055], [0.016, 0.045], [0.03, 0.05], [0.055, 0.035], [0.066, 0.012], [0.08, 0.012], [0.085, 0.004]], BRASS, Boxes.BRASS, 12)
	var ink := _p(fr, wins[0] + 0.72, 1.085, dC + 0.1)
	Houses._turn(bx, ink, [[0.0, 0.035], [0.05, 0.035], [0.06, 0.018], [0.075, 0.02]], Color(0.1, 0.12, 0.16), Boxes.METAL, 8)
	Houses._bar(bx, ink + Vector3.UP * 0.06, ink + Vector3(0.03, 0.2, 0.02), 0.002, 0.008, PAPER, Boxes.PLAIN, 4, 0)
	_scales(bx, fr, (wins[0] + wins[1]) / 2.0 - gs * 0.05, 1.085, dC + 0.41)
	_bag(bx, fr, wins[0] - 0.3, 1.085, dC + 0.39, bag_a, 0.8)


## A little stack of n gold coins.
static func _coins(bx: Boxes, at: Vector3, n: int) -> void:
	Houses._bar(bx, at, at + Vector3.UP * n * 0.008, 0.021, 0.021, GOLD, Boxes.BRASS, 8, 2)


## A brass balance for weighing gold.
static func _scales(bx: Boxes, fr: Dictionary, u: float, y: float, d: float) -> void:
	Houses._turn(bx, _p(fr, u, y, d), [[0.0, 0.07], [0.015, 0.07], [0.025, 0.02], [0.04, 0.01], [0.26, 0.008], [0.28, 0.02], [0.3, 0.004]], BRASS, Boxes.BRASS, 8)
	_rod(bx, fr, Vector3(u - 0.13, y + 0.25, d), Vector3(u + 0.13, y + 0.265, d), 0.006, 0.006, BRASS, Boxes.BRASS, 5)
	for sg: float in [-1.0, 1.0]:
		var top := Vector3(u + sg * 0.128, y + 0.257 + sg * 0.008, d)
		for k in 3:
			var a := k * TAU / 3.0
			_rod(bx, fr, top, Vector3(top.x + cos(a) * 0.045, y + 0.08 + sg * 0.008, d + sin(a) * 0.045), 0.0015, 0.0015, BRASS, Boxes.BRASS, 3, 0)
		Houses._turn(bx, _p(fr, top.x, y + 0.055 + sg * 0.008, d), [[0.0, 0.015], [0.012, 0.042], [0.026, 0.052]], BRASS, Boxes.BRASS, 10)


## The round vault door, on the back wall's inner face at u: a riveted steel front, a thick stepped door with bolts all round
## its edge, great hinges, a spoked wheel and a combination dial.
static func _vault(lv: Level, bx: Boxes, fr: Dictionary, u: float, d: float, gs: float) -> void:
	var y := 1.22
	_span(null, bx, fr, u - 1.12, u + 1.12, 0.1, 2.34, d - 0.08, d + 0.01, DARK_STEEL, Boxes.METAL)
	for q: Array in [[0.0, 2.305, 2.29, 0.1, 0.1], [0.0, 0.135, 2.29, 0.1, 0.1], [-1.08, 1.22, 0.1, 2.05, 0.086], [1.08, 1.22, 0.1, 2.05, 0.086]]:
		_box(bx, fr, u + float(q[0]), q[1], d - 0.06, q[2], q[3], q[4], Boxes.dark(STEEL, 0.75), Boxes.METAL)
	for k in 7:      # rivets
		var v := -0.96 + k * 0.32
		for sg: float in [-1.0, 1.0]:
			_plate(bx, fr, u + v, y + sg * 1.07, d - 0.105, 0.016, 0.022, STEEL, Boxes.METAL, 6, 0.6)
			if absf(v) < 0.9:
				_plate(bx, fr, u + sg * 1.07, y + v, d - 0.105, 0.016, 0.022, STEEL, Boxes.METAL, 6, 0.6)
	_plate(bx, fr, u, y, d - 0.07, 0.07, 1.0, Boxes.dark(STEEL, 0.6), Boxes.METAL, 28, 0.97)      # the round frame ..
	_plate(bx, fr, u, y, d - 0.12, 0.1, 0.87, STEEL, Boxes.CASEHARD, 28)                       # .. and the door in it, in steps
	_ring(bx, fr, u, y, d - 0.215, 0.85, 0.022, BRASS, Boxes.BRASS, 28)
	_plate(bx, fr, u, y, d - 0.2, 0.06, 0.62, Boxes.dark(STEEL, 0.85), Boxes.CASEHARD, 24, 0.95)
	_plate(bx, fr, u, y, d - 0.25, 0.03, 0.46, STEEL, Boxes.METAL, 24, 0.95)
	_ring(bx, fr, u, y, d - 0.262, 0.52, 0.012, BRASS, Boxes.BRASS, 24)
	for k in 12:      # the heads of the locking bolts
		var a := (k + 0.5) * TAU / 12.0
		_rod(bx, fr, Vector3(u + cos(a) * 0.73, y + sin(a) * 0.73, d - 0.21), Vector3(u + cos(a) * 0.73, y + sin(a) * 0.73, d - 0.265), 0.05, 0.045, BRASS, Boxes.BRASS, 10, 2)
		_rod(bx, fr, Vector3(u + cos(a) * 0.68, y + sin(a) * 0.68, d - 0.235), Vector3(u + cos(a) * 0.55, y + sin(a) * 0.55, d - 0.235), 0.022, 0.022, STEEL, Boxes.METAL, 7, 0)
	# the wheel: a rim, five spokes with handles, its hub
	_plate(bx, fr, u, y, d - 0.27, 0.075, 0.075, Boxes.dark(BRASS, 0.85), Boxes.BRASS, 12, 0.7)
	_ring(bx, fr, u, y, d - 0.34, 0.27, 0.02, BRASS, Boxes.BRASS, 22)
	_plate(bx, fr, u, y, d - 0.32, 0.045, 0.055, BRASS, Boxes.BRASS, 12, 0.7)
	for k in 5:
		var a := 0.3 + k * TAU / 5.0
		_rod(bx, fr, Vector3(u, y, d - 0.34), Vector3(u + cos(a) * 0.31, y + sin(a) * 0.31, d - 0.34), 0.017, 0.013, BRASS, Boxes.BRASS, 7, 0)
		_rod(bx, fr, Vector3(u + cos(a) * 0.3, y + sin(a) * 0.3, d - 0.34), Vector3(u + cos(a) * 0.42, y + sin(a) * 0.42, d - 0.34), 0.016, 0.024, MAHOGANY, Boxes.GUNWOOD, 8)
	# the combination dial
	_plate(bx, fr, u + gs * 0.33, y + 0.36, d - 0.255, 0.03, 0.075, DARK_STEEL, Boxes.METAL, 16)
	_plate(bx, fr, u + gs * 0.33, y + 0.36, d - 0.28, 0.03, 0.035, BRASS, Boxes.BRASS, 10, 0.8)
	# hinges: two round knuckles on one side, their straps across the door
	for hy: float in [y - 0.42, y + 0.42]:
		_rod(bx, fr, Vector3(u - gs * 0.98, hy - 0.17, d - 0.2), Vector3(u - gs * 0.98, hy + 0.17, d - 0.2), 0.075, 0.075, DARK_STEEL, Boxes.METAL, 12)
		for e: float in [-0.17, 0.17]:
			_rod(bx, fr, Vector3(u - gs * 0.98, hy + e - 0.018, d - 0.2), Vector3(u - gs * 0.98, hy + e + 0.018, d - 0.2), 0.088, 0.088, BRASS, Boxes.BRASS, 12)
		_box(bx, fr, u - gs * 0.79, hy, d - 0.215, 0.36, 0.17, 0.05, DARK_STEEL, Boxes.METAL)
	Houses._col_box(lv, _p(fr, u, 1.17, d - 0.19), _size(fr, 2.24, 2.34, 0.38))


## A safe at (u, d): dark green iron with rounded edges on squat feet, a door with a gilt line, hinges, dial and handle; over
## it on the wall a cupboard of pigeonholes.
static func _safe(lv: Level, bx: Boxes, fr: Dictionary, u: float, d: float) -> void:
	Houses._col_box(lv, _p(fr, u, 0.58, d), _size(fr, 0.76, 1.0, 0.66))
	var fx := Houses._fx({"c": _p(fr, u, 0, d), "t": fr.t, "n": fr.n})
	var mt := Boxes.METAL
	bx.add_loft(Boxes.loft([[0, 0.1, 0, 0.7, 0.6], [0, 0.13, 0, 0.75, 0.65], [0, 1.0, 0, 0.75, 0.65], [0, 1.03, 0, 0.7, 0.6]], SAFE_GREEN, mt, 12.0, 12), fx)
	bx.add_loft(Boxes.loft([[0, 1.02, 0, 0.74, 0.64], [0, 1.045, 0, 0.79, 0.69], [0, 1.07, 0, 0.79, 0.69], [0, 1.09, 0, 0.7, 0.6]], Boxes.dark(SAFE_GREEN, 0.75), mt, 12.0, 12), fx)
	for fu: float in [-0.29, 0.29]:
		for fd: float in [-0.22, 0.22]:
			Houses._turn(bx, _p(fr, u + fu, 0.043, d + fd), [[0.0, 0.05], [0.03, 0.055], [0.06, 0.04], [0.09, 0.06]], DARK_STEEL, mt, 8)
	var f := {"c": _p(fr, u, 0, d - 0.325), "t": fr.t, "n": fr.n}
	_panel(bx, f, -0.32, 0.32, 0.17, 0.96, 0.0, 0.025, 0.02, Boxes.dark(SAFE_GREEN, 1.15), mt)
	var g0 := []
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		g0.append([Houses._pt(f, q.x * 0.26, 0.565 + q.y * 0.34, 0.025), (fr.t as Vector3) * q.x + Vector3.UP * q.y, fr.n])
	Houses._sweep(bx, g0, PackedVector2Array([Vector2(0.012, -0.004), Vector2(0.004, 0.009), Vector2(-0.004, 0.009), Vector2(-0.012, -0.004)]), GOLD, Boxes.BRASS)
	Houses._text(bx, f, "SAFE", 0, 0.8, 0.028, 0.3, 0.1, GOLD)
	_plate(bx, fr, u - 0.06, 0.6, d - 0.345, 0.03, 0.07, DARK_STEEL, mt, 14)
	_plate(bx, fr, u - 0.06, 0.6, d - 0.37, 0.03, 0.035, BRASS, Boxes.BRASS, 10, 0.8)
	_plate(bx, fr, u + 0.15, 0.58, d - 0.345, 0.04, 0.028, BRASS, Boxes.BRASS, 8)
	_rod(bx, fr, Vector3(u + 0.15, 0.6, d - 0.395), Vector3(u + 0.13, 0.45, d - 0.395), 0.014, 0.02, BRASS, Boxes.BRASS, 8)
	for y: float in [0.3, 0.83]:
		_rod(bx, fr, Vector3(u - 0.34, y - 0.06, d - 0.335), Vector3(u - 0.34, y + 0.06, d - 0.335), 0.024, 0.024, DARK_STEEL, mt, 8)
	# pigeonholes with rolled papers and ledgers
	var w := {"c": _p(fr, u, 0, d + 0.42), "t": fr.t, "n": fr.n}
	_face(bx, w, -0.36, 0.36, 1.5, 2.36, 0.022, Boxes.dark(MAHOGANY, 0.55), Boxes.GUNWOOD)
	bx.sharp = true
	for k in 5:
		Houses._fb(bx, w, -0.36 + k * 0.18, 1.93, 0.12, 0.022, 0.86, 0.2, MAHOGANY, Boxes.GUNWOOD)
	for k in 4:
		Houses._fb(bx, w, 0, 1.5 + k * 0.287, 0.125, 0.76, 0.024, 0.22, Boxes.dark(MAHOGANY, 1.2), Boxes.GUNWOOD)
	bx.sharp = false
	_moulding(bx, w, -0.4, 0.4, 2.372, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.24, 0.0), Vector2(0.28, 0.04), Vector2(0.28, 0.06), Vector2(0.0, 0.07)]), MAHOGANY, Boxes.GUNWOOD)
	for k in 12:
		var x := -0.27 + (k % 4) * 0.18
		var y := 1.512 + (k / 4) * 0.287
		if (k * 7) % 5 < 2:
			for j in 3:
				var yy := y + 0.03 + 0.035 * (j % 2)
				Houses._bar(bx, Houses._pt(w, x - 0.04 + j * 0.04, yy, 0.04), Houses._pt(w, x - 0.04 + j * 0.04, yy, 0.2), 0.02, 0.02, Boxes.dark(PAPER, 0.85 + 0.07 * j), Boxes.PLAIN, 6, 2)
		elif (k * 7) % 5 < 4:
			for j in 3:
				Houses._fs(bx, w, x - 0.045 + j * 0.042, y + 0.095 - 0.01 * j, 0.11, 0.036, 0.19 - 0.02 * j, 0.15, [Color(0.4, 0.14, 0.1), Color(0.2, 0.27, 0.22), Color(0.45, 0.33, 0.18)][(j + k) % 3], Boxes.LEATHER)


## A money bag standing at (u, y, d), turned by a about y: a sagging sack tied at the neck, a "$" painted on it.
static func _bag(bx: Boxes, fr: Dictionary, u: float, y: float, d: float, a: float, k: float) -> void:
	var base := Transform3D(Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3) * Basis(Vector3.UP, a) * Basis.from_scale(Vector3.ONE * k), _p(fr, u, y, d))
	bx.add_loft(Boxes.loft([[0, 0.0, 0, 0.2, 0.17], [0, 0.03, 0, 0.3, 0.26], [0, 0.12, 0, 0.35, 0.3], [0.004, 0.23, 0, 0.3, 0.255], [0.008, 0.31, 0, 0.19, 0.165], [0.01, 0.36, 0, 0.095, 0.09],
		[0.012, 0.395, 0.0, 0.1, 0.095], [0.02, 0.44, 0.005, 0.175, 0.15], [0.02, 0.445, 0.005, 0.12, 0.1]], BURLAP, Boxes.CLOTH, 2.4, 11), base)
	bx.add_loft(Boxes.loft([[0.01, 0.355, 0, 0.09, 0.085], [0.01, 0.365, 0, 0.12, 0.115], [0.01, 0.385, 0, 0.12, 0.115], [0.01, 0.395, 0, 0.09, 0.085]], Color(0.4, 0.26, 0.14), Boxes.LEATHER, 2.0, 9), base)
	bx.sharp = true
	var dark := Color(0.16, 0.27, 0.17)
	for h: float in [-1.0, 1.0]:      # the sign, painted front and back
		for e: Array in [[0, 0.14, 0.018, 0.17], [0, 0.198, 0.09, 0.018], [0, 0.14, 0.08, 0.018], [0, 0.082, 0.09, 0.018], [-0.036, 0.17, 0.018, 0.05], [0.036, 0.11, 0.018, 0.05]]:
			var yy: float = e[1]
			bx.add_xf(base * Transform3D(Basis.from_scale(Vector3(e[2], e[3], 0.02)), Vector3(float(e[0]) * h, yy, h * (0.139 - 1.9 * (yy - 0.14) * (yy - 0.14)))), dark)
	bx.sharp = false


## A small pyramid of cast gold bars on a low crate.
static func _gold(bx: Boxes, fr: Dictionary, u: float, d: float, a: float) -> void:
	var base := Transform3D(Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3) * Basis(Vector3.UP, a), _p(fr, u, 0, d))
	var wood := Color(0.5, 0.35, 0.2)
	var m := Boxes.OLDWOOD
	var l := [[0, 0.16, 0, 0.46, 0.27, 0.36, Boxes.dark(wood, 0.8), m], [0, 0.292, 0, 0.5, 0.018, 0.4, Boxes.dark(wood, 1.1), m]]
	for sg: float in [-1.0, 1.0]:
		for y: float in [0.095, 0.24]:
			l.append([0, y, sg * 0.19, 0.5, 0.115, 0.022, wood, m])
			l.append([sg * 0.24, y + 0.002, 0, 0.022, 0.115, 0.36, wood, m])
		for sd: float in [-1.0, 1.0]:
			l.append([sg * 0.21, 0.17, sd * 0.207, 0.05, 0.27, 0.018, Boxes.dark(wood, 1.15), m])
	bx.add_list(l, base)
	var to := Houses._tile(bx, base.origin)
	for row in 3:
		for k in 3 - row:
			var x := (k - (2 - row) / 2.0) * 0.15
			var y := 0.302 + row * 0.067
			to.add_sweep([[base * Vector3(x, y, -0.13), base.basis.x, Vector3.UP], [base * Vector3(x, y, 0.13), base.basis.x, Vector3.UP]],
				PackedVector2Array([Vector2(-0.066, 0.0), Vector2(0.066, 0.0), Vector2(0.046, 0.064), Vector2(-0.046, 0.064), Vector2(-0.066, 0.0)]), Boxes.dark(GOLD, 0.94 + 0.04 * ((k + row) % 3)), Boxes.BRASS, false, true)
	if to != bx:
		to.lift = 0.0


## A hanging lamp at (u, d), with its light.
static func _lamp(lv: Level, bx: Boxes, glow: Boxes, fr: Dictionary, u: float, d: float, L: float) -> void:
	Houses._lamp(bx, glow, _p(fr, u, 3.24, d))
	_rod(bx, fr, Vector3(u, 3.82, d), Vector3(u, 4.12, d), 0.008, 0.008, Houses.IRON, Boxes.METAL, 5, 0)
	Houses._turn(bx, _p(fr, u, 0, d), [[4.04, 0.012], [4.07, 0.05], [4.13, 0.1]], BRASS, Boxes.BRASS, 10)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.45)
	light.light_energy = 1.3
	light.omni_range = L * 0.75 + 1.0
	light.distance_fade_enabled = true
	light.distance_fade_begin = 40.0
	light.distance_fade_length = 8.0
	light.position = _p(fr, u, 3.0, d)
	lv.add_child(light)