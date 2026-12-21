class_name LevelGen extends RefCounted
## Procedural canyon town, in the same text format as Level.CLASSIC (see level.gd for the letters).
##
## Layout, south (start) to north (goal), each section walled off from the next by a town wall with gaps:
##   The Outskirts  open desert, shacks, cacti
##   Main Street    two rows of buildings along a street, rooftop riflemen
##   The Plaza      open square, crate clusters, red barrels, corner buildings
##   Back Alleys    dense buildings, narrow winding lanes
##   Water Tower    the goal: the tower at the north end, brutes guard it
##
## Progress is always possible: before anything is placed, a 3-cell-wide winding path ("spine") is
## reserved from the start to the tower. Buildings and props along the sides never go on it, and every
## wall gets an opening where it crosses. Then cover and a few small buildings are put in the middle of
## the road, each one kept only if a route at least 2 cells wide still leads from the start to the tower
## (you go around it). Outlaws are only placed on cells reachable on foot. validate() checks the finished
## map again, and generate() retries with another sub-seed if it ever fails.
##
## The canyon is not a rectangle: the map is wider than the canyon, and rock ("^") fills everything
## outside two winding walls that follow the path at a varying distance. Each section has its own
## shape (wide ragged desert, a straight street, a round plaza that bulges out, narrow alleys, a bowl
## round the tower). Side pockets are carved into the rock, and rock outcrops stand in the open
## (placed like cover, so the 2-wide route goes around them).

const W := 36
const NAMES := ["The Outskirts", "Main Street", "The Plaza", "Back Alleys", "Water Tower"]
const WALK := ".WSgrb"          # cells you can walk through (solid: # R 1 2 F C O X T ^)
## per section: [spine margin from the map edge, wall distance min, max]
const SHAPE := [[7, 5, 11], [8, 7, 9], [8, 5, 11], [6, 5, 8], [7, 5, 9]]
## the canyon's character, one per map: [wall distance added to min, to max, how eagerly the road bends (1 = as before),
## extra rock outcrops per section, extra cover per section]
const STYLES := {"classic": [0, 0, 1.0, 0, 0], "gorge": [-1, -2, 1.25, 0, 0], "valley": [1, 2, 0.8, 2, 2], "winding": [0, 0, 1.7, 1, 0]}

var rng := RandomNumberGenerator.new()
var g: Array = []               # g[j][i]: single-char Strings
var res := {}                   # Vector2i -> true: the guaranteed path, kept clear of anything solid
var spine := {}                 # row -> centre x of the path
var seg := {}                   # section k -> [north row, south row]
var trig := {}                  # section k -> trigger row
var mh := 0
var start := Vector2i.ZERO
var walk := PackedByteArray()      # 1 = walkable, kept in step with g by _try once built
var tower_cells := []
var route := {}                 # cells (j*W+i) of the last 2-wide route found; only cover landing on it needs a new search
var edge_l := {}                # row -> first open column inside the canyon walls (pockets not counted)
var edge_r := {}                # row -> last open column
var gates := {}                 # rows of the town walls between sections
var pockets: Array[Vector2i] = []   # centres of the side pockets carved into the rock
var map_seed := 0                   # the canyon number (features are picked from it, see features.gd)
var style: Array = STYLES.classic   # this canyon's character
var features := []                  # data of the set pieces placed (Features.place_all)


## Returns {"rows": Array[String], "sections": [[name, trigger row], ...], "spine": {row: x}, "tries": n}.
static func generate(seed: int) -> Dictionary:
	for attempt in 30:
		var lg := LevelGen.new()
		lg.map_seed = seed
		var out := lg._make(seed * 101 + attempt)
		if validate(out.rows) == "":
			out["tries"] = attempt + 1
			return out
	push_error("LevelGen: no valid map for seed %d, using the classic map" % seed)
	return {"rows": Level.CLASSIC, "sections": Level.CLASSIC_SECTIONS.duplicate(true), "spine": {}, "tries": -1}


## "" if the map is playable to the end, otherwise what is wrong.
## Playable: one flood fill from the start (through walkable cells only: no breaking crates, no
## kicking barrels) reaches the tower, and reaches every outlaw on the ground.
static func validate(rows: Array) -> String:
	var h := rows.size()
	var w := String(rows[0]).length()
	var start := Vector2i(-1, -1)
	var tower: Array[Vector2i] = []
	var outlaws: Array[Vector2i] = []
	for j in h:
		for i in w:
			var c := String(rows[j])[i]
			if c == "S":
				start = Vector2i(i, j)
			elif c == "T":
				tower.append(Vector2i(i, j))
			elif c in "grb":
				outlaws.append(Vector2i(i, j))
	if start.x < 0:
		return "no start"
	if tower.is_empty():
		return "no tower"
	var seen := _reach(rows, start)
	var at_tower := false
	for t in tower:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if seen.has(t + d):
				at_tower = true
	if not at_tower:
		return "tower unreachable"
	var walk := PackedByteArray()
	walk.resize(w * h)
	for j in h:
		for i in w:
			walk[j * w + i] = 1 if String(rows[j])[i] in WALK else 0
	if _wide_route(walk, w, h, start, tower).is_empty():
		return "no 2-wide route to the tower"
	for o in outlaws:
		if not seen.has(o):
			return "outlaw at %s unreachable" % o
	return ""


## A route at least 2 cells wide from start to the tower: flood fill over 2x2 windows of walkable
## cells (8 directions: a diagonal step squeezes between two corners, still ~1.4 m, plenty for a
## person), from a window holding the start to a window touching the tower.
## Returns the cells (index j*w+i) the route found covers, or {} if there is none.
static func _wide_route(walk: PackedByteArray, w: int, h: int, start: Vector2i, tower: Array) -> Dictionary:
	var goal := {}
	for t in tower:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t + d
			for di in 2:
				for dj in 2:
					goal[(n.y - dj) * w + n.x - di] = true
	var parent := PackedInt32Array()
	parent.resize(w * h)
	parent.fill(-2)
	var q := PackedInt32Array()
	for di in 2:
		for dj in 2:
			var a := (start.y - dj) * w + start.x - di
			if a >= 0 and a + w + 1 < w * h and walk[a] == 1 and walk[a + 1] == 1 and walk[a + w] == 1 and walk[a + w + 1] == 1 and parent[a] == -2:
				parent[a] = -1
				q.append(a)
	# depth-first, trying north first: the tower is north, so when a route exists this finds it
	# after looking at little more than the route itself
	var steps := PackedInt32Array([w, w + 1, w - 1, 1, -1, -w + 1, -w - 1, -w])
	while not q.is_empty():
		var c := q[q.size() - 1]
		q.resize(q.size() - 1)
		if goal.has(c):
			var cells := {}
			while c >= 0:
				for o in [0, 1, w, w + 1]:
					cells[c + o] = true
				c = parent[c]
			return cells
		var ci := c % w
		for st in steps:
			var n := c + st
			var dx := (n % w) - ci if n >= 0 else 9
			if n < 0 or n + w + 1 >= w * h or absi(dx) > 1 or parent[n] != -2:
				continue
			if walk[n] == 0 or walk[n + 1] == 0 or walk[n + w] == 0 or walk[n + w + 1] == 0:
				continue
			parent[n] = c
			q.append(n)
	return {}

static func _reach(rows: Array, start: Vector2i) -> Dictionary:
	var h := rows.size()
	var w := String(rows[0]).length()
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= w or n.y >= h or seen.has(n):
				continue
			if String(rows[n.y])[n.x] in WALK:
				seen[n] = true
				q.append(n)
	return seen


# ------------------------------------------------------------------------------------- building

func _make(s: int) -> Dictionary:
	rng.seed = s
	# section heights, north to south: tower, alleys, plaza, main street, outskirts
	var hs := [rng.randi_range(10, 14), rng.randi_range(13, 21), rng.randi_range(12, 18), rng.randi_range(13, 20), rng.randi_range(12, 18)]
	style = STYLES[STYLES.keys()[rng.randi_range(0, STYLES.size() - 1)]]
	mh = 2 + 4
	for x in hs:
		mh += x
	for j in mh:
		var row := []
		for i in W:
			row.append("#" if i == 0 or j == 0 or i == W - 1 or j == mh - 1 else ".")
		g.append(row)
	var j := 1
	for n in 5:
		var k := 4 - n
		seg[k] = [j, j + hs[n] - 1]
		j += hs[n]
		if n < 4:            # the wall south of this section; walking north past it starts the section
			trig[k] = j
			j += 1
	var start_row := mh - 3
	trig[0] = start_row - 0.4
	for k in range(1, 5):
		gates[int(trig[k])] = true
	_spine(start_row)
	_canyon()
	for k in range(1, 5):
		_gate(int(trig[k]))
	_pockets(rng.randi_range(4, 7))
	_tower_top()
	_outskirts(seg[0][0], seg[0][1])
	_main_street(seg[1][0], seg[1][1])
	_plaza(seg[2][0], seg[2][1])
	_alleys(seg[3][0], seg[3][1])
	_tower_section(seg[4][0], seg[4][1])
	start = Vector2i(spine[start_row], start_row)
	g[start_row][start.x] = "S"
	features = Features.place_all(self, map_seed)   # set pieces first (2 per canyon), then the usual cover
	# rock outcrops standing in the open, then cover and small buildings in the middle of the road:
	# [outcrops, buildings, cover pieces, rooftop chance]
	var mid := [[rng.randi_range(2, 4), 1, 5, 0.0], [0, rng.randi_range(1, 2), 5, 0.5], [rng.randi_range(1, 2), rng.randi_range(1, 2), 6, 0.6],
			[rng.randi_range(0, 1), 1, 4, 0.4], [rng.randi_range(1, 2), 1, 5, 0.5]]
	for k in 5:
		var r1: int = seg[k][1] - 2 if k > 0 else start_row - 3
		_outcrops(seg[k][0] + 1, r1, mid[k][0] + int(style[3]))
		_middle(seg[k][0] + 1, r1, mid[k][1], mid[k][2] + int(style[4]), mid[k][3], k == 0)
	# something worth the detour in a side pocket: a water jug (walkable, so it never blocks the route)
	for p in pockets:
		if _free(p.x, p.y, true) and rng.randf() < 0.6:
			g[p.y][p.x] = "W"
	# outlaws and water last, only on cells you can walk to
	var reach := _reach(_rows(), Vector2i(spine[start_row], start_row))
	var counts := [[3, 0, 0], [4, 1, 1], [4, 2, 1], [4, 1, 1], [3, 1, 2]]   # ground [gunslingers, riflemen, brutes]
	var water := [2, 1, 2, 1, 2]
	for k in 5:
		var r0: int = seg[k][0]
		var r1: int = seg[k][1] - 3          # not right at the wall you come through
		if k == 0:
			r1 = start_row - 5
		var ct: Array = counts[k]
		for t in 3:
			for c in ct[t]:
				_place("grb"[t], r0, r1, true, reach)
		for c in water[k]:
			_place("W", r0, seg[k][1], true, reach)
	var sections := []
	for k in 5:
		sections.append([NAMES[k], float(trig[k])])
	return {"rows": _rows(), "sections": sections, "spine": spine, "features": features}


## Puts n_build small buildings and n_cover pieces of cover (crate rows, barricades, barrel pairs,
## crate corners, cacti out in the desert) on or next to the road between rows r0 and r1. Each must keep
## a clear cell around it and a 2-wide route to the tower, or it is taken away again.
func _middle(r0: int, r1: int, n_build: int, n_cover: int, rifle_p: float, desert: bool) -> void:
	var made := 0
	for t in 40:
		if made >= n_build:
			break
		var w := rng.randi_range(2, 3)
		var h := rng.randi_range(2, 3)
		var z0 := rng.randi_range(r0, r1 - h + 1)
		var x0: int = spine.get(z0 + h / 2, W / 2) - 1 + rng.randi_range(-2, 1)
		var cells := []
		var roof := Vector2i(x0 + rng.randi_range(0, w - 1), z0 + rng.randi_range(0, h - 1)) if rng.randf() < rifle_p else Vector2i(-1, -1)
		for j in range(z0, z0 + h):
			for i in range(x0, x0 + w):
				cells.append([Vector2i(i, j), "R" if Vector2i(i, j) == roof else "#"])
		if _try(cells):
			made += 1
	made = 0
	for t in 120:
		if made >= n_cover:
			break
		var z := rng.randi_range(r0, r1)
		var x: int = spine.get(z, W / 2) + rng.randi_range(-3, 2)
		var cells := []
		match rng.randi_range(0, 5 if desert else 4):
			0:   # row of crates
				for i in rng.randi_range(2, 3):
					cells.append([Vector2i(x + i, z), "2" if rng.randf() < 0.4 else "1"])
			1:   # barricade
				for i in rng.randi_range(2, 4):
					cells.append([Vector2i(x + i, z), "F"])
			2:   # barrels, sometimes a red one
				cells.append([Vector2i(x, z), "O"])
				cells.append([Vector2i(x + 1, z), "X" if rng.randf() < 0.35 else "O"])
			3:   # crate corner
				cells.append([Vector2i(x, z), "2"])
				cells.append([Vector2i(x + 1, z), "1"])
				cells.append([Vector2i(x, z + 1), "1"])
			4:   # single tall crate stack with a barrel beside it
				cells.append([Vector2i(x, z), "2"])
				cells.append([Vector2i(x + 1, z), "O"])
			5:
				cells.append([Vector2i(x, z), "C"])
		if _try(cells):
			made += 1


## Place cells ([Vector2i, char] pairs) if they are all open ground with nothing solid right next to
## them, and the 2-wide route to the tower survives; otherwise leave the map as it was.
func _try(cells: Array) -> bool:
	var mine := {}
	for c in cells:
		mine[c[0]] = true
	for c in cells:
		var p: Vector2i = c[0]
		if p.x < 1 or p.x > W - 2 or p.y < 1 or p.y > mh - 2 or g[p.y][p.x] != ".":
			return false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var n: Vector2i = p + d
			if not mine.has(n) and n.x > 0 and n.x < W - 1 and not (g[n.y][n.x] in [".", "W", "S"]):
				return false
	var on_route := route.is_empty()
	for c in cells:
		g[c[0].y][c[0].x] = c[1]
		on_route = on_route or route.has(c[0].y * W + c[0].x)
		if not walk.is_empty():
			walk[c[0].y * W + c[0].x] = 0
	if not on_route or _route_ok():
		return true
	for c in cells:
		g[c[0].y][c[0].x] = "."
		walk[c[0].y * W + c[0].x] = 1
	return false


func _route_ok() -> bool:
	if walk.is_empty():   # first search: build the grid (cover placement keeps it up to date after this)
		walk.resize(W * mh)
		for j in mh:
			var row: Array = g[j]
			for i in W:
				var c: String = row[i]
				walk[j * W + i] = 1 if c in WALK else 0
				if c == "T":
					tower_cells.append(Vector2i(i, j))
	var r := _wide_route(walk, W, mh, start, tower_cells)
	if r.is_empty():
		return false
	route = r
	return true


func _rows() -> Array:
	var out := []
	for row in g:
		out.append("".join(PackedStringArray(row)))
	return out


## Section of a row (a town wall row counts with the section south of it).
func _sec(row: int) -> int:
	for k in 5:
		if row >= seg[k][0] and row <= seg[k][1] + 1:
			return k
	return 0


## The guaranteed path: a 3-wide lane that sweeps across the map in long bends as it goes north
## (it heads for a target column, one column per row at most, then picks a new one).
func _spine(start_row: int) -> void:
	var c := rng.randi_range(W / 2 - 5, W / 2 + 5)
	var tgt := c
	var top: int = seg[4][0] + 3             # just south of the tower
	for row in range(start_row + 1, top - 1, -1):
		var k := _sec(row)
		var lo: int = SHAPE[k][0]
		var hi: int = W - 1 - lo
		if tgt < lo or tgt > hi or (c == tgt and rng.randf() < 0.3):
			tgt = rng.randi_range(lo, hi)
		if c != tgt and rng.randf() < (0.6 if k == 3 else 0.45) * float(style[2]):
			c += signi(tgt - c)
		spine[row] = c
		for dx in [-1, 0, 1]:
			res[Vector2i(c + dx, row)] = true
	for row in range(top - 1, 0, -1):        # round the tower: the canyon follows on from the path's end
		spine[row] = c


## The canyon walls: on each side, a distance from the path that drifts between the section's limits
## (wider in the middle of the plaza); everything beyond is rock.
func _canyon() -> void:
	var dist := [7, 7]
	var tgt := [7, 7]
	for row in range(mh - 2, 0, -1):
		var k := _sec(row)
		var lo: int = SHAPE[k][1]
		var hi: int = SHAPE[k][2]
		if k == 2:   # the plaza opens out into a round square in its middle
			var t := float(row - seg[2][0]) / maxf(1.0, seg[2][1] - seg[2][0])
			var bulge := sin(t * PI)
			lo = roundi(lerpf(5.0, 9.0, bulge))
			hi = roundi(lerpf(7.0, 11.0, bulge))
		lo = maxi(4, lo + int(style[0]))
		hi = maxi(lo + 1, hi + int(style[1]))
		for s in 2:
			if tgt[s] < lo or tgt[s] > hi or rng.randf() < 0.2:
				tgt[s] = rng.randi_range(lo, hi)
			if dist[s] != tgt[s] and rng.randf() < 0.55:
				dist[s] += signi(tgt[s] - dist[s])
			dist[s] = clampi(dist[s], 4, 12)   # always room beside the 3-wide path
		var c: int = spine[row]
		edge_l[row] = maxi(1, c - dist[0])
		edge_r[row] = mini(W - 2, c + dist[1])
	# a town wall reaches across to the rock on both sides: as wide as the rows either side of it
	for row: int in gates:
		edge_l[row] = mini(edge_l[row], mini(edge_l[row - 1], edge_l[row + 1]))
		edge_r[row] = maxi(edge_r[row], maxi(edge_r[row - 1], edge_r[row + 1]))
	for row in range(1, mh - 1):
		for i in range(1, W - 1):
			if i < edge_l[row] or i > edge_r[row]:
				g[row][i] = "^"


## Side pockets: rounded bays carved into the canyon wall (never through a town wall row, so they
## never lead round a gate).
func _pockets(n: int) -> void:
	var made := 0
	for t in n * 8:
		if made >= n:
			break
		var j := rng.randi_range(4, mh - 5)
		var left := rng.randf() < 0.5
		var e: int = edge_l[j] if left else edge_r[j]
		var cx := e - 2 if left else e + 2
		if cx < 2 or cx > W - 3 or g[j][cx] != "^":
			continue
		var rx := rng.randf_range(1.6, 2.7)
		var rz := rng.randf_range(1.6, 3.2)
		var cut := 0
		for jj in range(j - 4, j + 5):
			if jj < 1 or jj > mh - 2 or gates.has(jj) or gates.has(jj - 1) or gates.has(jj + 1):
				continue
			for ii in range(cx - 3, cx + 4):
				if ii < 1 or ii > W - 2 or g[jj][ii] != "^":
					continue
				var dx := (ii - cx) / rx
				var dz := (jj - j) / rz
				if dx * dx + dz * dz <= 1.0:
					g[jj][ii] = "."
					cut += 1
		if cut >= 4 and g[j][cx] == ".":
			pockets.append(Vector2i(cx, j))
			made += 1


## Rock outcrops out in the open: small irregular clumps of canyon rock, put down like cover (kept
## only if the 2-wide route still gets past them).
func _outcrops(r0: int, r1: int, n: int) -> void:
	const SHAPES := [[Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1)],
		[Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)],
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2)],
		[Vector2i(0, 0), Vector2i(1, 0)],
		[Vector2i(0, 0)]]
	var made := 0
	for t in n * 25:
		if made >= n:
			break
		var z := rng.randi_range(r0, r1 - 2)
		var x: int = spine.get(z, W / 2) + rng.randi_range(-6, 5)
		var cells := []
		for o: Vector2i in SHAPES[rng.randi() % SHAPES.size()]:
			cells.append([Vector2i(x, z) + o, "^"])
		if _try(cells):
			made += 1


## A town wall from one canyon wall to the other, with an opening where the path crosses
## (barricades at its sides).
func _gate(row: int) -> void:
	var el: int = edge_l[row]
	var er: int = edge_r[row]
	for i in range(el, er + 1):
		g[row][i] = "#"
	var c: int = spine[row]
	var l := maxi(el, c - 1 - rng.randi_range(1, 4))
	var r := mini(er, c + 1 + rng.randi_range(1, 4))
	for i in range(l, r + 1):
		g[row][i] = "." if res.has(Vector2i(i, row)) or rng.randf() < 0.4 else "F"
	if rng.randf() < 0.5:                    # a second, barricaded gap
		var x := rng.randi_range(el + 1, maxi(el + 1, er - 2))
		if (x > r + 2 or x + 1 < l - 2) and x + 1 <= er:
			g[row][x] = "F"
			g[row][x + 1] = "F"


func _tower_top() -> void:
	var r: int = seg[4][0] + 3
	var tx: int = clampi(spine[r], 2, W - 4)
	for dj in 2:
		for di in 2:
			g[r - 2 + dj][tx + di] = "T"


func _free(i: int, j: int, allow_res := false) -> bool:
	return i > 0 and j > 0 and i < W - 1 and j < mh - 1 and g[j][i] == "." and (allow_res or not res.has(Vector2i(i, j)))


## A random cell in rows r0..r1, between the canyon walls (or a little past them, into the pockets).
func _rand_cell(r0: int, r1: int) -> Vector2i:
	var j := rng.randi_range(r0, maxi(r0, r1))
	return Vector2i(rng.randi_range(maxi(1, edge_l.get(j, 1) - 3), mini(W - 2, edge_r.get(j, W - 2) + 3)), j)


## Leftmost and rightmost open column over rows z0..z1 ("wide": the outermost; else the innermost).
func _span(z0: int, z1: int, wide: bool) -> Vector2i:
	var l := W if wide else 0
	var r := 0 if wide else W
	for j in range(z0, z1 + 1):
		var el: int = edge_l.get(j, 1)
		var er: int = edge_r.get(j, W - 2)
		l = mini(l, el) if wide else maxi(l, el)
		r = maxi(r, er) if wide else mini(r, er)
	return Vector2i(l, r)


func _place(c: String, r0: int, r1: int, allow_res := false, reach := {}) -> Vector2i:
	for t in 80:
		var p := _rand_cell(r0, r1)
		if _free(p.x, p.y, allow_res) and (reach.is_empty() or reach.has(p)):
			g[p.y][p.x] = c
			return p
	return Vector2i(-1, -1)


func _scatter(c: String, n: int, r0: int, r1: int) -> void:
	for k in n:
		_place(c, r0, r1)


## A w x h building with its top-left cell at (x0, z0), and up to `rifles` rooftop riflemen on the
## side facing the path. Keeps a one-cell lane to other buildings when `gap` is set.
func _building(x0: int, z0: int, w: int, h: int, r0: int, r1: int, rifles: int, gap := true) -> bool:
	if w < 2 or h < 2 or x0 < 1 or x0 + w > W - 1 or z0 < r0 or z0 + h - 1 > r1:
		return false
	for j in range(z0 - 1, z0 + h + 1):
		for i in range(x0 - 1, x0 + w + 1):
			var inside := i >= x0 and i < x0 + w and j >= z0 and j < z0 + h
			if inside and not _free(i, j):
				return false
			if not inside and gap and i > 0 and i < W - 1 and j >= r0 and j <= r1 and g[j][i] in ["#", "R"]:
				return false
	for j in range(z0, z0 + h):
		for i in range(x0, x0 + w):
			g[j][i] = "#"
	var mid := z0 + h / 2
	var face := x0 + w - 1 if x0 + w / 2.0 < spine.get(mid, W / 2) else x0
	for k in rifles:
		g[rng.randi_range(z0, z0 + h - 1)][face] = "R"
	return true


func _random_buildings(n: int, tries: int, r0: int, r1: int, wmin: int, wmax: int, hmin: int, hmax: int, rifle_p: float, max_rifles: int) -> void:
	var made := 0
	var rifles := 0
	for t in tries:
		if made >= n:
			break
		var w := rng.randi_range(wmin, wmax)
		var h := rng.randi_range(hmin, hmax)
		var rf := 1 if rifles < max_rifles and rng.randf() < rifle_p else 0
		var z0 := rng.randi_range(r0, r1 - h + 1)
		var sp := _span(z0, z0 + h - 1, true)
		if _building(rng.randi_range(sp.x, maxi(sp.x, sp.y - w + 1)), z0, w, h, r0, r1, rf):
			made += 1
			rifles += rf


func _props(r0: int, r1: int, crates1: int, crates2: int, barrels: int, red: int, fences: int, cacti: int) -> void:
	_scatter("1", crates1, r0, r1)
	_scatter("2", crates2, r0, r1)
	_scatter("O", barrels, r0, r1)
	_scatter("X", red, r0, r1)
	_scatter("F", fences, r0, r1)
	_scatter("C", cacti, r0, r1)


# ------------------------------------------------------------------------------------- sections

func _outskirts(r0: int, r1: int) -> void:
	_random_buildings(rng.randi_range(2, 3), 40, r0, r1 - 4, 3, 4, 2, 3, 0.0, 0)
	_props(r0, r1, 2, 2, 3, 1, 3, rng.randi_range(4, 6))


func _main_street(r0: int, r1: int) -> void:
	var rifles := 0
	for side in 2:
		var z := r0 + rng.randi_range(0, 1)
		while z < r1 - 2:
			var h := rng.randi_range(3, 5)
			var lo := W
			var hi := 0
			for j in range(z, mini(z + h, r1 + 1)):
				lo = mini(lo, spine.get(j, W / 2) - 1)
				hi = maxi(hi, spine.get(j, W / 2) + 1)
			var rf := 1 if rifles < 3 and rng.randf() < 0.6 else 0
			var ok := false
			var sp := _span(z, mini(z + h, r1 + 1) - 1, false)   # against the canyon wall (or a lane behind)
			if side == 0:
				var x0 := sp.x + rng.randi_range(0, 1)
				ok = _building(x0, z, lo - 2 - x0 + 1 - rng.randi_range(0, 1), h, r0, r1, rf)
			else:
				var x1 := sp.y + 1 - rng.randi_range(0, 1)
				var x0 := hi + 2 + rng.randi_range(0, 1)
				ok = _building(x0, z, x1 - x0, h, r0, r1, rf)
			if ok:
				rifles += rf
			z += h + rng.randi_range(1, 2)
	_props(r0, r1, 2, 1, 3, 2, 2, 0)


func _plaza(r0: int, r1: int) -> void:
	# corner buildings, then a crate cluster around a well of water jugs, off the path
	for corner in 4:
		var w := rng.randi_range(3, 5)
		var h := rng.randi_range(3, 4)
		var z0 := r0 + rng.randi_range(0, 1) if corner < 2 else r1 - h - rng.randi_range(1, 2)
		var sp := _span(z0, z0 + h - 1, false)
		var x0 := sp.x + rng.randi_range(0, 1) if corner % 2 == 0 else sp.y + 1 - w - rng.randi_range(0, 1)
		_building(x0, z0, w, h, r0, r1, 1 if rng.randf() < 0.5 else 0)
	for t in 30:
		var cz := rng.randi_range(r0 + 2, r1 - 4)
		var cx := rng.randi_range(edge_l[cz] + 1, maxi(edge_l[cz] + 1, edge_r[cz] - 3))
		var ok := true
		for dj in 3:
			for di in 3:
				ok = ok and _free(cx + di, cz + dj)
		if ok:
			for dj in 3:
				for di in 3:
					g[cz + dj][cx + di] = "W" if di == 1 and dj == 1 else ("2" if rng.randf() < 0.5 else "1")
			break
	_props(r0, r1, 2, 2, 3, 3, 3, 0)


func _alleys(r0: int, r1: int) -> void:
	_random_buildings(13, 250, r0, r1, 2, 5, 2, 4, 0.4, 3)
	_props(r0, r1, 3, 2, 2, 1, 2, 0)


func _tower_section(r0: int, r1: int) -> void:
	_random_buildings(2, 40, r0, r1, 3, 5, 3, 4, 1.0, 2)
	_props(r0, r1, 1, 1, 2, 2, 3, rng.randi_range(2, 4))
