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
const FONT := {
	"B": ["110", "101", "110", "101", "110"],
	"A": ["010", "101", "111", "101", "101"],
	"N": ["1001", "1101", "1011", "1001", "1001"],
	"K": ["101", "101", "110", "101", "101"],
}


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

	# floors: portico paving, the threshold, marble inside with dark squares
	_span(lv, bx, fr, -uI, uI, 0.0, 0.04, E, PF, Color(0.62, 0.6, 0.57), Boxes.PLAIN)
	_span(lv, bx, fr, -DOOR, DOOR, 0.0, 0.035, PF, dI0, GRANITE, Boxes.PLAIN)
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

	# roof: a flat tarred slab, cornices round the sides and back, beams under it
	var rs := _p(fr, 0, H + 0.09, (E + dB) / 2.0)
	var rsz := _size(fr, 2 * uL - 0.06, 0.3, dB - E - 0.06)
	bx.add(rs, rsz, TAR, Boxes.PLAIN)
	Houses._col_box(lv, rs, rsz)
	lv.occluder(rs, rsz)
	for sgn: float in [-1.0, 1.0]:
		var u0 := uL - 0.1 if sgn > 0 else -uL - 0.08
		var u1 := uL + 0.08 if sgn > 0 else -uL + 0.1
		_span(lv, bx, fr, u0, u1, H + 0.06, H + 0.3, E - 0.04, dB + 0.08, STONE, Boxes.PLAIN)
	_span(lv, bx, fr, -uL + 0.1, uL - 0.1, H + 0.06, H + 0.3, dB - 0.1, dB + 0.08, STONE, Boxes.PLAIN)
	for bu: float in [-uI / 2.0, 0.0, uI / 2.0]:
		_span(lv, bx, fr, bu - 0.08, bu + 0.08, H - 0.22, H - 0.06, dI0, dI1, MAHOGANY, Boxes.PLANKS)

	# portico: entablature over the columns, false front with the sign
	_span(lv, bx, fr, -uL - 0.04, uL + 0.04, 3.85, H + 0.06, E - 0.04, PF, STONE, Boxes.PLAIN, true)
	_span(lv, bx, fr, -uL, uL, 3.97, 4.11, E - 0.055, E - 0.03, STONE_DK, Boxes.PLAIN)
	_span(lv, bx, fr, -uL + 0.2, uL - 0.2, H + 0.06, H + 1.25, E - 0.02, E + 0.28, STONE, Boxes.PLAIN, true)
	_span(lv, bx, fr, -1.7, 1.7, H + 1.25, H + 1.75, E - 0.01, E + 0.27, STONE, Boxes.PLAIN, true)
	_span(lv, bx, fr, -1.78, 1.78, H + 1.75, H + 1.85, E - 0.05, E + 0.3, STONE_DK, Boxes.PLAIN)
	_turned(bx, fr, 0, H + 1.85, E + 0.12, 1.1, 1.1, 0.2, PI / 4, STONE)   # pediment (its lower half is hidden)
	lv.occluder(_p(fr, 0, H + 0.65, E + 0.13), _size(fr, 2 * uL - 0.4, 1.19, 0.3))
	_sign(bx, fr, H + 0.66)
	var cols := [-1.3, 1.3, -(uI - 0.3), uI - 0.3]
	if uI - 0.3 - 1.3 > 1.6:
		cols.append_array([-(1.3 + uI - 0.3) / 2.0, (1.3 + uI - 0.3) / 2.0])
	for cu: float in cols:
		_column(lv, bx, fr, cu, (E + PF) / 2.0)
	_clock(bx, fr, Vector3(0, 3.25, PF))

	# the double doors, swung open outwards against the jambs (into the portico, out of the small lobby's way)
	for sgn: float in [-1.0, 1.0]:
		var u := sgn * (DOOR - 0.04)
		_span(lv, bx, fr, u - 0.025, u + 0.025, 0.02, 2.62, PF - 0.78, PF, DOOR_C, Boxes.PLANKS, true)
		var pa := u - sgn * 0.04
		var pb := u - sgn * 0.025
		for py: Array in [[0.25, 1.15], [1.35, 2.45]]:
			_span(lv, bx, fr, minf(pa, pb), maxf(pa, pb), py[0], py[1], PF - 0.7, PF - 0.1, Boxes.dark(DOOR_C, 1.3), Boxes.PLANKS)
		var ha := u - sgn * 0.07
		_span(lv, bx, fr, minf(ha, pb), maxf(ha, pb), 1.18, 1.32, PF - 0.72, PF - 0.68, BRASS, Boxes.METAL)

	# teller counter: panelled mahogany, marble top, brass bars with two teller windows; a gap at the gs end
	var lo := minf(-gs * uI, gs * (uI - 1.05))
	var hi := maxf(-gs * uI, gs * (uI - 1.05))
	var ge := hi if gs > 0 else lo     # the gate end
	var we := lo if gs > 0 else hi     # the wall end
	var ex := 0.02 * gs
	var ct := 0.04 * gs
	_span(lv, bx, fr, lo, hi, 0.0, 1.02, dC, dC + 0.5, MAHOGANY, Boxes.PLANKS)
	_span(lv, bx, fr, minf(we, ge + ex), maxf(we, ge + ex), 0.0, 0.12, dC - 0.03, dC + 0.48, Boxes.dark(MAHOGANY, 0.7), Boxes.PLANKS)
	_span(lv, bx, fr, minf(we, ge + ct), maxf(we, ge + ct), 1.02, 1.08, dC - 0.04, dC + 0.54, MARBLE, Boxes.PLAIN, false)
	Houses._col_box(lv, _p(fr, (lo + hi) / 2.0 + ct / 2.0, 0.54, dC + 0.25), _size(fr, hi - lo + 0.04, 1.08, 0.58))
	var pu := lo + 0.15
	while pu + 0.55 < hi:
		_span(lv, bx, fr, pu, pu + 0.55, 0.18, 0.88, dC - 0.015, dC + 0.005, Boxes.dark(MAHOGANY, 1.25), Boxes.PLANKS)
		pu += 0.7
	var wins := [lo + (hi - lo) / 3.0, lo + (hi - lo) * 2.0 / 3.0]
	var bd := dC + 0.25
	var ru := lo + 0.06
	while ru < hi - 0.03:
		if absf(ru - wins[0]) > 0.3 and absf(ru - wins[1]) > 0.3:
			_span(lv, bx, fr, ru - 0.011, ru + 0.011, 1.08, 2.2, bd - 0.011, bd + 0.011, BRASS, Boxes.METAL)
		ru += 0.11
	_span(lv, bx, fr, minf(we, ge + ex / 2.0), maxf(we, ge + ex / 2.0), 2.2, 2.26, bd - 0.03, bd + 0.03, BRASS, Boxes.METAL)
	for wc: float in wins:
		for sgn: float in [-1.0, 1.0]:
			_span(lv, bx, fr, wc + sgn * 0.225 - (0.05 if sgn < 0 else 0.0), wc + sgn * 0.225 + (0.05 if sgn > 0 else 0.0), 1.08, 2.2, bd - 0.04, bd + 0.04, BRASS, Boxes.METAL)
		_span(lv, bx, fr, wc - 0.225, wc + 0.225, 1.85, 2.2, bd - 0.015, bd + 0.015, Boxes.dark(BRASS, 0.8), Boxes.METAL)
		_span(lv, bx, fr, wc - 0.12, wc + 0.12, 1.08, 1.1, dC - 0.03, dC + 0.2, Color(0.7, 0.68, 0.62), Boxes.PLAIN)   # coin tray
	# on the counter: a ledger, a bell, a money bag behind the bars
	_span(lv, bx, fr, wins[0] + 0.3, wins[0] + 0.62, 1.08, 1.13, dC + 0.05, dC + 0.2, Color(0.45, 0.12, 0.1), Boxes.PLAIN)
	_span(lv, bx, fr, wins[1] - 0.38, wins[1] - 0.3, 1.08, 1.16, dC + 0.08, dC + 0.16, BRASS, Boxes.METAL)
	_bag(bx, fr, (wins[0] + wins[1]) / 2.0, 1.08, dC + 0.38, rng.randf() * TAU, 0.8)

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
	# 3-5, fewer when the section is already crowded (its outlaws appear one by one, 0.35 s apart)
	var sec := Level.section_of_row(fr.c.z)
	var crowd := lv.markers.filter(func(mk: Dictionary) -> bool: return mk.sec == sec).size()
	var ng := clampi(rng.randi_range(3, 5), 3, maxi(3, 12 - crowd))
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
	data["gate"] =_p(fr, gs * (uI - 0.5), 0, dC + 0.25)
	data["vault"] = _p(fr, vu, 1.2, dI1 - 0.3)
	data["guards"] = ng


## A wall along f.t from f.c (on its outer face, at the ground), with openings [p0, p1, y0, y1]; outside: a
## granite plinth and stone courses on every piece.
static func _wall(lv: Level, bx: Boxes, f: Dictionary, length: float, ops: Array, col: Color, course: Color) -> void:
	ops.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var th: float = f.get("th", WT)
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
	var t: Vector3 = f.t
	var nn: Vector3 = f.n
	for pc: Array in pieces:
		var su: float = pc[1] - pc[0]
		var sy: float = pc[3] - pc[2]
		var m: float = (pc[0] + pc[1]) / 2.0
		var pos := Houses._fb(bx, f, m, (pc[2] + pc[3]) / 2.0, -th / 2.0, su, sy, th, col, Boxes.ADOBE + 10)
		var size := Vector3(absf(t.x) * su + absf(nn.x) * th, sy, absf(t.z) * su + absf(nn.z) * th)
		Houses._col_box(lv, pos, size)
		if pc[2] == 0.0 and pc[3] == H and su > 0.3:
			lv.occluder(pos, size)
		if su < 0.08:
			continue
		if pc[2] == 0.0:
			Houses._fb(bx, f, m, 0.21, 0.015, su - 0.03, 0.42, 0.07, GRANITE, Boxes.PLAIN)
		var y := 0.62
		while y < H - 0.2:
			if y > pc[2] + 0.06 and y < pc[3] - 0.06:
				Houses._fb(bx, f, m, y, 0.004, su - 0.03, 0.05, 0.02, course, Boxes.PLAIN)
			y += 0.56


## A window in the face frame f (at its middle): stone sill, lintel and keystone, iron bars outside, glazing
## bars and six real Glass panes in the middle of the wall.
static func _window(lv: Level, bx: Boxes, f: Dictionary) -> void:
	var th: float = f.get("th", WT)
	Houses._fb(bx, f, 0, 0.95, 0.06, 1.0, 0.07, 0.12, STONE)
	Houses._fb(bx, f, 0, 2.78, 0.05, 1.04, 0.24, 0.1, STONE)
	Houses._fb(bx, f, 0, 2.8, 0.065, 0.16, 0.3, 0.13, STONE_DK)
	for k in 5:
		Houses._fb(bx, f, -0.32 + k * 0.16, 1.8225, 0.07, 0.022, 1.675, 0.022, Houses.IRON, Boxes.METAL)
	Houses._fb(bx, f, 0, 1.82, 0.07, 0.7, 0.03, 0.034, Houses.IRON, Boxes.METAL)
	Houses._fb(bx, f, 0, 1.825, -th / 2.0, 0.03, 1.65, 0.06, Houses.TRIM)
	for y: float in [1.55, 2.1]:
		Houses._fb(bx, f, 0, y, -th / 2.0, 0.84, 0.03, 0.04, Houses.TRIM)
	var o: Vector3 = f.n
	var basis := Basis(Vector3.UP.cross(o), Vector3.UP, o)
	for pu: float in [-0.205, 0.205]:
		for py in [1.275, 1.825, 2.375]:
			var g := Glass.new()
			g.setup(Vector2(0.39, 0.52))
			lv.add_child(g)
			g.global_transform = Transform3D(basis, (f.c as Vector3) - o * (th / 2.0) + (f.t as Vector3) * pu + Vector3.UP * py)


## "BANK" in gold letters on a dark board with a gold frame, on the false front.
static func _sign(bx: Boxes, fr: Dictionary, y: float) -> void:
	_box(bx, fr, 0, y, E - 0.04, 2.8, 0.8, 0.04, SIGN_C)
	_box(bx, fr, 0, y + 0.38, E - 0.06, 2.84, 0.08, 0.02, GOLD, Boxes.METAL)
	_box(bx, fr, 0, y - 0.38, E - 0.06, 2.84, 0.08, 0.02, GOLD, Boxes.METAL)
	for sgn: float in [-1.0, 1.0]:
		_box(bx, fr, sgn * 1.38, y, E - 0.06, 0.08, 0.68, 0.02, GOLD, Boxes.METAL)
	const PX := 0.12
	var text := "BANK"
	var width := -1
	for ch in text:
		width += (FONT[ch][0] as String).length() + 1
	var u0 := -width * PX / 2.0
	for ch in text:
		var rows: Array = FONT[ch]
		for ri in rows.size():
			var row: String = rows[ri]
			var yy: float = y + (2 - ri) * PX
			var i := 0
			while i < row.length():
				if row[i] == "1":
					var k := i
					while k + 1 < row.length() and row[k + 1] == "1":
						k += 1
					_span(null, bx, fr, u0 + i * PX, u0 + (k + 1) * PX, yy - PX / 2.0, yy + PX / 2.0, E - 0.085, E - 0.055, GOLD, Boxes.METAL)
					i = k
				i += 1
		u0 += (row_len(rows)) * PX + PX


static func row_len(rows: Array) -> int:
	return (rows[0] as String).length()


## A column at (u, d) in the portico: plinth, torus, an octagonal shaft, capital and abacus.
static func _column(lv: Level, bx: Boxes, fr: Dictionary, u: float, d: float) -> void:
	_box(bx, fr, u, 0.08, d, 0.5, 0.16, 0.5, GRANITE)
	_box(bx, fr, u, 0.21, d, 0.42, 0.1, 0.42, STONE)
	_box(bx, fr, u, 1.93, d, 0.32, 3.34, 0.32, STONE)
	_turned(bx, fr, u, 1.93, d, 0.32, 3.34, 0.32, PI / 4, STONE, 0, true)
	_box(bx, fr, u, 3.66, d, 0.42, 0.12, 0.42, STONE)
	_box(bx, fr, u, 3.785, d, 0.52, 0.13, 0.52, STONE_DK)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.22
	cyl.height = 3.85
	cs.shape = cyl
	cs.position = _p(fr, u, 3.85 / 2.0, d)
	lv.body.add_child(cs)


## A round clock over the door (in the portico).
static func _clock(bx: Boxes, fr: Dictionary, at: Vector3) -> void:
	for k in 2:
		_turned(bx, fr, at.x, at.y, at.z - 0.04 - k * 0.003, 0.62, 0.62, 0.08, k * PI / 4, BRASS, Boxes.METAL)
	for k in 2:
		_turned(bx, fr, at.x, at.y, at.z - 0.085 - k * 0.003, 0.5, 0.5, 0.02, k * PI / 4, Color(0.95, 0.92, 0.84))
	_turned(bx, fr, at.x + 0.05, at.y + 0.06, at.z - 0.1, 0.03, 0.18, 0.01, -0.9, Color(0.1, 0.1, 0.1))
	_turned(bx, fr, at.x - 0.03, at.y + 0.09, at.z - 0.105, 0.02, 0.24, 0.01, 0.35, Color(0.1, 0.1, 0.1))


## The round vault door, on the back wall's inner face at u.
static func _vault(lv: Level, bx: Boxes, fr: Dictionary, u: float, d: float, gs: float) -> void:
	var y := 1.22
	_span(lv, bx, fr, u - 1.12, u + 1.12, 0.1, 2.34, d - 0.1, d, DARK_STEEL, Boxes.METAL)
	for k in 4:
		_turned(bx, fr, u, y, d - 0.18 - k * 0.003, 1.6, 1.6, 0.16, k * PI / 8, STEEL, Boxes.METAL)
	for k in 2:
		_turned(bx, fr, u, y, d - 0.28 - k * 0.003, 1.1, 1.1, 0.06, PI / 8 + k * PI / 4, Boxes.dark(STEEL, 0.8), Boxes.METAL)
	_turned(bx, fr, u, y, d - 0.33, 0.26, 0.26, 0.1, PI / 4, BRASS, Boxes.METAL)
	for k in 3:
		_turned(bx, fr, u, y, d - 0.35, 1.1, 0.06, 0.05, 0.3 + k * PI / 3, BRASS, Boxes.METAL)
	for k in 12:
		var a := k * TAU / 12.0
		_turned(bx, fr, u + cos(a) * 0.66, y + sin(a) * 0.66, d - 0.27, 0.07, 0.07, 0.04, a, BRASS, Boxes.METAL)
	for hy: float in [0.75, 1.69]:
		_span(lv, bx, fr, u - gs * 1.0 - 0.08, u - gs * 1.0 + 0.08, hy - 0.16, hy + 0.16, d - 0.29, d - 0.1, DARK_STEEL, Boxes.METAL)
	Houses._col_box(lv, _p(fr, u, 1.17, d - 0.19), _size(fr, 2.24, 2.34, 0.38))


## A safe at (u, d): dark green steel on feet, door, brass dial and handle.
static func _safe(lv: Level, bx: Boxes, fr: Dictionary, u: float, d: float) -> void:
	_span(lv, bx, fr, u - 0.38, u + 0.38, 0.08, 1.08, d - 0.33, d + 0.33, SAFE_GREEN, Boxes.METAL, true)
	for fu: float in [-0.3, 0.3]:
		for fd: float in [-0.25, 0.25]:
			_box(bx, fr, u + fu, 0.0615, d + fd, 0.08, 0.037, 0.08, DARK_STEEL, Boxes.METAL)   # (above the floor tiles: no shared side faces)
	_span(lv, bx, fr, u - 0.3, u + 0.3, 0.18, 0.98, d - 0.345, d - 0.3, Boxes.dark(SAFE_GREEN, 1.2), Boxes.METAL)
	_span(lv, bx, fr, u - 0.27, u + 0.27, 0.21, 0.95, d - 0.352, d - 0.34, GOLD, Boxes.METAL)
	_span(lv, bx, fr, u - 0.25, u + 0.25, 0.23, 0.93, d - 0.36, d - 0.345, Boxes.dark(SAFE_GREEN, 1.2), Boxes.METAL)
	for k in 2:
		_turned(bx, fr, u - 0.05, 0.68, d - 0.38 - k * 0.003, 0.13, 0.13, 0.03, k * PI / 4, BRASS, Boxes.METAL)
	_span(lv, bx, fr, u + 0.12, u + 0.15, 0.45, 0.7, d - 0.4, d - 0.36, BRASS, Boxes.METAL)


## A money bag standing at (u, y, d), turned by a about y: a burlap sack, tied neck, a "$" on it.
static func _bag(bx: Boxes, fr: Dictionary, u: float, y: float, d: float, a: float, k: float) -> void:
	var t: Vector3 = fr.t
	var n: Vector3 = fr.n
	var base := Transform3D(Basis(t, Vector3.UP, n) * Basis(Vector3.UP, a) * Basis.from_scale(Vector3.ONE * k), _p(fr, u, y, d))
	var dark := Color(0.15, 0.3, 0.17)
	for e in [[0, 0.16, 0, 0.3, 0.3, 0.27, BURLAP], [0, 0.33, 0, 0.22, 0.06, 0.2, BURLAP], [0, 0.38, 0, 0.11, 0.06, 0.1, Boxes.dark(BURLAP, 0.85)],
			[0, 0.43, 0, 0.16, 0.05, 0.15, BURLAP], [0, 0.37, 0, 0.13, 0.02, 0.12, Color(0.35, 0.2, 0.1)],
			[0, 0.16, 0.14, 0.015, 0.17, 0.008, dark], [0, 0.22, 0.142, 0.08, 0.018, 0.008, dark], [0, 0.16, 0.142, 0.08, 0.018, 0.008, dark],
			[0, 0.1, 0.142, 0.08, 0.018, 0.008, dark], [-0.035, 0.19, 0.142, 0.018, 0.05, 0.008, dark], [0.035, 0.13, 0.142, 0.018, 0.05, 0.008, dark]]:
		bx.add_xf(base * Transform3D(Basis.from_scale(Vector3(e[3], e[4], e[5])), Vector3(e[0], e[1], e[2])), e[6])


## A small pyramid of gold bars on a low crate.
static func _gold(bx: Boxes, fr: Dictionary, u: float, d: float, a: float) -> void:
	var t: Vector3 = fr.t
	var n: Vector3 = fr.n
	var base := Transform3D(Basis(t, Vector3.UP, n) * Basis(Vector3.UP, a), _p(fr, u, 0, d))
	var l := [[0, 0.15, 0, 0.5, 0.3, 0.4, Color(0.5, 0.35, 0.2), Boxes.CRATE]]
	for row in 3:
		for k in 3 - row:
			l.append([(k - (2 - row) / 2.0) * 0.15, 0.335 + row * 0.07, 0.0, 0.13, 0.065, 0.24, GOLD, Boxes.METAL])
	for e in l:
		bx.add_xf(base * Transform3D(Basis.from_scale(Vector3(e[3], e[4], e[5])), Vector3(e[0], e[1], e[2])), e[6], e[7])


## A hanging lamp at (u, d), with its light.
static func _lamp(lv: Level, bx: Boxes, glow: Boxes, fr: Dictionary, u: float, d: float, L: float) -> void:
	_box(bx, fr, u, 3.775, d, 0.025, 0.79, 0.025, Houses.IRON, Boxes.METAL)
	_box(bx, fr, u, 3.385, d, 0.26, 0.05, 0.26, BRASS, Boxes.METAL)
	_box(glow, fr, u, 3.24, d, 0.2, 0.24, 0.2, Houses.LIT)
	_box(bx, fr, u, 3.12, d, 0.24, 0.04, 0.24, BRASS, Boxes.METAL)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.45)
	light.light_energy = 1.3
	light.omni_range = L * 0.75 + 1.0
	light.distance_fade_enabled = true
	light.distance_fade_begin = 40.0
	light.distance_fade_length = 8.0
	light.position = _p(fr, u, 3.0, d)
	lv.add_child(light)
