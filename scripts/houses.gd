class_name Houses extends RefCounted
## Building detail and enterable houses, built from the map's building cells (# and R).
## Every building gets real geometry: framed windows (dark or lamp-lit) with sills and shutters,
## doors, cornice and plinth trim, corner posts (wood) or roof beams (adobe), awnings, western false
## fronts with signboards, chimneys and stovepipes.
## Blocks of building cells are cut into rectangles (buildings that touch become separate houses),
## and every house at least 2x2 with a wall onto reachable ground is hollow (Level.hollow): walls
## with an open doorway and glass windows (Glass panes that shatter with physics), a furnished room
## lit by a lamp. Doors and windows in corner cells are moved off the corner (_shift). Up to three
## have stairs up to a hatch in the roof, and up to three more an open flight up an outside wall (outside(), on map
## cells of their own: "s"); both get cover up on the roof. Only town walls and shut-in
## buildings stay solid; their windows get Glass panes too.
## Hollow houses are still solid to the map generator, so its walking-route guarantees still hold.

const WALL := 0.2
const WALL_H := 2.85    # walls stop under the roof slab (2.85 - 3.0)
const TRIM := Color(0.3, 0.19, 0.11)
const DOOR_C := Color(0.4, 0.25, 0.14)
const GLASS_DARK := Color(0.06, 0.07, 0.08)
const LIT := Color(1.0, 0.62, 0.26)
const IRON := Color(0.22, 0.21, 0.2)
const SIGNS := [Color(0.85, 0.78, 0.6), Color(0.55, 0.2, 0.15), Color(0.25, 0.35, 0.45), Color(0.3, 0.4, 0.28), Color(0.2, 0.17, 0.14)]
const SHUTTERS := [Color(0.3, 0.42, 0.35), Color(0.32, 0.38, 0.5), Color(0.5, 0.25, 0.2), Color(0.35, 0.24, 0.15)]
const DIRS := [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]   # N S W E


## Key for a cell side in the openings dictionary.
static func _k(c: Vector2i, s: int) -> Vector3i:
	return Vector3i(c.x, c.y, s)


static func _is_bld(lv: Level, c: Vector2i) -> bool:
	return not lv.is_border(c.x, c.y) and lv.ch(c.x, c.y) in ["#", "R"]


## Picks the enterable houses (sets lv.hollow and lv.houses) and returns the building list.
static func plan(lv: Level) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = lv.map_seed * 7 + 3
	var start := Vector2i(-1, -1)
	for j in lv.mh:
		for i in lv.mw:
			if lv.ch(i, j) == "S":
				start = Vector2i(i, j)
	var reach: Dictionary = LevelGen._reach(lv.rows, start) if start.x >= 0 else {}
	# town wall rows (procedural maps): never part of a house
	var gate_rows := {}
	if not lv.spine.is_empty():
		for k in range(1, Level.SECTIONS.size()):
			gate_rows[int(Level.SECTIONS[k][1])] = true
	var seen := {}
	var comps := []
	for j in lv.mh:
		for i in lv.mw:
			var c0 := Vector2i(i, j)
			if seen.has(c0) or not _is_bld(lv, c0):
				continue
			var cells: Array[Vector2i] = [c0]
			seen[c0] = true
			var q: Array[Vector2i] = [c0]
			var lo := c0
			var hi := c0
			while not q.is_empty():
				var c: Vector2i = q.pop_back()
				lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
				hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
				for d in DIRS:
					var n: Vector2i = c + d
					if not seen.has(n) and _is_bld(lv, n):
						seen[n] = true
						cells.append(n)
						q.append(n)
			# buildings that touch are split into rectangles, each its own house
			for piece: Array[Vector2i] in _split(cells, gate_rows):
				var plo := piece[0]
				var phi := piece[0]
				for c in piece:
					plo = Vector2i(mini(plo.x, c.x), mini(plo.y, c.y))
					phi = Vector2i(maxi(phi.x, c.x), maxi(phi.y, c.y))
				comps.append({"cells": piece, "rect": Rect2i(plo, phi - plo + Vector2i.ONE), "is_rect": true, "reach": reach, "rng_seed": rng.randi(), "gate": gate_rows.has(plo.y)})
	# enterable: every house at least 2x2 with a door cell that opens onto ground you can walk to
	# (town walls and buildings shut in on all sides stay solid)
	var ok := []
	for b in comps:
		var r: Rect2i = b.rect
		if r.size.x >= 2 and r.size.y >= 2 and not _door_cells(lv, b, -1).is_empty():
			ok.append(b)
	_shuffle(ok, rng)
	var outer := {}
	for o: Dictionary in lv.outside:
		outer[o.house] = o
	var stairs_left := 3
	for b: Dictionary in ok:
		b["hollow"] = true
		var r: Rect2i = b.rect
		for c: Vector2i in b.cells:
			lv.hollow[c] = true
		if outer.has(r):
			b["outer"] = outer[r]
		# stairs need a long enough room (slope under 45 degrees, and floor to stand on before the first step),
		# room beside them (3 wide) and a long wall with no rooftop rifleman
		var long_x := r.size.x >= r.size.y
		var run := (r.size.x if long_x else r.size.y)
		b["stairs"] = -1
		if stairs_left > 0 and run >= 5 and mini(r.size.x, r.size.y) >= 3 and not outer.has(r):
			var sides := [0, 1] if long_x else [2, 3]   # N/S walls along x, W/E walls along z
			_shuffle(sides, rng)
			for s: int in sides:
				if not _has_rifle_side(lv, b, s):
					b["stairs"] = s
					stairs_left -= 1
					break
		var doors := _door_cells(lv, b, b.stairs)
		if doors.is_empty():
			doors = _door_cells(lv, b, -1)
			b["stairs"] = -1
		b["door"] = doors[rng.randi() % doors.size()]
		lv.houses.append(b)
	return comps


const OUT_RUN := 3.9     # length of an outside flight (3 m up: 37.6 degrees)
const OUT_CELLS := 5     # map cells it takes along the wall: the landing, then the flight

## Picks up to three houses for an outside flight of stairs (lv.outside) and marks the cells it stands on "s" on the
## map: solid to the route search, level with the house. Kept only if the way to the tower stays 2 wide, nothing but those
## cells gets cut off, and every house can still be entered.
static func outside(lv: Level) -> void:
	lv.outside.clear()
	var start := Vector2i(-1, -1)
	for j in lv.mh:
		if String(lv.rows[j]).contains("S"):
			start = Vector2i(String(lv.rows[j]).find("S"), j)
	if start.x < 0 or LevelGen.validate(lv.rows) != "":
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = lv.map_seed * 13 + 5
	var want := rng.randi_range(2, 3)
	lv.houses.clear()
	plan(lv)
	var count := lv.houses.size()
	var rects := Level.feature_rects(lv.features)
	# houses with no stairs inside first
	var list := lv.houses.filter(func(b: Dictionary) -> bool: return b.stairs < 0) + lv.houses.filter(func(b: Dictionary) -> bool: return b.stairs >= 0)
	for b: Dictionary in list:
		if lv.outside.size() >= want:
			break
		var reach := LevelGen._reach(lv.rows, start)
		var spots := _outer_spots(lv, b, reach, rects)
		_shuffle(spots, rng)
		for o: Dictionary in spots.slice(0, 6):
			var old := lv.rows.duplicate()
			for c: Vector2i in o.cells:
				var row := String(lv.rows[c.y])
				lv.rows[c.y] = row.substr(0, c.x) + "s" + row.substr(c.x + 1)
			lv.outside.append(o)
			lv.houses.clear()
			if LevelGen._reach(lv.rows, start).size() == reach.size() - OUT_CELLS and LevelGen.validate(lv.rows) == "":
				plan(lv)
			if lv.houses.size() == count:
				break
			lv.rows = old
			lv.outside.pop_back()


## Where an outside flight fits along house b: {house, side, top (the roof cell you step onto), dir (down the
## flight), cells, foot (the open cell before the first step)} each.
static func _outer_spots(lv: Level, b: Dictionary, reach: Dictionary, rects: Array) -> Array:
	var out := []
	var r: Rect2i = b.rect
	for top: Vector2i in b.cells:
		if lv.ch(top.x, top.y) == "R":
			continue
		for s in 4:
			if r.has_point(top + DIRS[s]):
				continue
			for dir: Vector2i in ([Vector2i(1, 0), Vector2i(-1, 0)] if s < 2 else [Vector2i(0, 1), Vector2i(0, -1)]):
				if not r.has_point(top + dir * 2):   # (at least three cells of it against the wall)
					continue
				var cells: Array[Vector2i] = []
				var ok := true
				for k in OUT_CELLS + 1:
					var c: Vector2i = top + DIRS[s] + dir * k
					ok = ok and reach.has(c) and (lv.ch(c.x, c.y) == "." or k == OUT_CELLS)
					ok = ok and absi(c.x - int(lv.spine.get(c.y, -9))) > 1 and not rects.any(func(q: Rect2i) -> bool: return q.grow(1).has_point(c))
					for sec: Array in Level.SECTIONS.slice(1):   # (not in the gaps of the town walls)
						ok = ok and (lv.spine.is_empty() or absi(c.y - int(sec[1])) > 1)
					for dj in range(-2, 3):   # (nor under the water tower)
						for di in range(-2, 3):
							ok = ok and lv.ch(c.x + di, c.y + dj) != "T"
					if not ok:
						break
					if k < OUT_CELLS:
						cells.append(c)
				if ok:
					out.append({"house": r, "side": s, "top": top, "dir": dir, "cells": cells, "foot": top + DIRS[s] + dir * OUT_CELLS})
	return out


## Cuts a block of building cells into rectangles: from the top-left free cell, as wide as it goes,
## then down while the whole row is there (never across a town wall row's edge).
static func _split(cells: Array[Vector2i], gate_rows: Dictionary) -> Array:
	var left := {}
	for c in cells:
		left[c] = true
	var order := cells.duplicate()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var out := []
	for c0: Vector2i in order:
		if not left.has(c0):
			continue
		var w := 1
		while left.has(c0 + Vector2i(w, 0)):
			w += 1
		var g := gate_rows.has(c0.y)
		var h := 1
		while gate_rows.has(c0.y + h) == g:
			var full := true
			for i in w:
				full = full and left.has(Vector2i(c0.x + i, c0.y + h))
			if not full:
				break
			h += 1
		var piece: Array[Vector2i] = []
		for j in h:
			for i in w:
				var c := Vector2i(c0.x + i, c0.y + j)
				piece.append(c)
				left.erase(c)
		out.append(piece)
	return out


## A town wall: a town wall row (procedural maps), or a building one cell thick that reaches the canyon side
## at an end (the classic map's walls). Walls stay solid, with no windows or doors; every other building
## that can't be entered is taken off the map (Level._drop_unenterable).
static func is_wall(lv: Level, b: Dictionary) -> bool:
	if b.get("gate", false):
		return true
	var r: Rect2i = b.rect
	if mini(r.size.x, r.size.y) != 1:
		return false
	var a := r.position - (Vector2i(1, 0) if r.size.x >= r.size.y else Vector2i(0, 1))
	var z := r.end - Vector2i.ONE + (Vector2i(1, 0) if r.size.x >= r.size.y else Vector2i(0, 1))
	for e: Vector2i in [a, z]:
		if lv.is_border(e.x, e.y) or lv.is_rock(e.x, e.y):
			return true
	return false


static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t


static func _has_rifle_side(lv: Level, b: Dictionary, side: int) -> bool:
	var r: Rect2i = b.rect
	for c: Vector2i in b.cells:
		if lv.ch(c.x, c.y) == "R" and _on_strip(r, side, c):
			return true   # the hatch would open under a rooftop rifleman
	return false


## Door candidates [cell, side]: edge cells whose outside neighbour is reachable ground, not on the
## stairs' wall (and not where the stairs start or end). Corner cells only when there is nothing else
## (a door there is moved off the corner, see _shift).
static func _door_cells(lv: Level, b: Dictionary, stairs: int) -> Array:
	var r: Rect2i = b.rect
	var out := []
	var corners := []
	for c: Vector2i in b.cells:
		for s in 4:
			var d: Vector2i = DIRS[s]
			var n := c + d
			if _is_bld(lv, n) or not b.reach.has(n) or not (lv.ch(n.x, n.y) in LevelGen.WALK):
				continue
			if s == stairs or (stairs >= 0 and _on_strip(r, stairs, c)):
				continue
			if _corner(r, c, s):
				corners.append([c, s])
			else:
				out.append([c, s])
	return out if not out.is_empty() else corners


## How far (m, along +x for north/south walls, +z for west/east) an opening in a corner cell is moved
## away from the corner, so the side wall keeps its end; 0 in other cells.
static func _shift(r: Rect2i, c: Vector2i, s: int, door: bool) -> float:
	var lo := c.x == r.position.x if s < 2 else c.y == r.position.y
	var hi := c.x == r.end.x - 1 if s < 2 else c.y == r.end.y - 1
	var d := 0.06 if door else 0.08
	return (d if lo else 0.0) - (d if hi else 0.0)


## Door gap width: a little narrower when moved off a corner.
static func _door_w(r: Rect2i, c: Vector2i, s: int) -> float:
	return 0.9 if _shift(r, c, s, true) == 0.0 else 0.7


## _face, moved along the wall by shift (world axis, as _shift gives it).
static func _sface(c: Vector2i, s: int, shift: float) -> Dictionary:
	var f := _face(c, s)
	f["c"] = (f.c as Vector3) + (Vector3.RIGHT if s < 2 else Vector3.BACK) * shift
	return f


## Is c at either end of its wall (on side s)? Enterable houses keep corners solid: the side wall meets there.
static func _corner(r: Rect2i, c: Vector2i, s: int) -> bool:
	if s < 2:
		return c.x == r.position.x or c.x == r.end.x - 1
	return c.y == r.position.y or c.y == r.end.y - 1


## Is cell c in the row of cells along the stairs' wall?
static func _on_strip(r: Rect2i, stairs: int, c: Vector2i) -> bool:
	match stairs:
		0: return c.y == r.position.y
		1: return c.y == r.end.y - 1
		2: return c.x == r.position.x
		_: return c.x == r.end.x - 1


# ------------------------------------------------------------------------------------- building

static var posts := {}   # corner points that already have a post (two buildings can share a corner)
static var solid_panes: Array[Transform3D] = []   # glass for solid buildings' windows, made after the houses'

const CLAP := 0      # how a building is clad: overlapping boards ...
const LOGS := 1      # ... notched round logs ...
const BATTEN := 2    # ... upright boards with strips over the gaps ...
const MUD := 3       # ... or adobe plaster with soft corners
const FRONT := [0.03, 0.075, 0.03, 0.0]   # how far the cladding stands out from the wall
const ROUND := 0.2   # an adobe house's corners are rounded off this much (the thickness of its walls)
const ROW := 0.25    # height of a board or log
const TRIMS := [TRIM, Color(0.78, 0.7, 0.56), Color(0.34, 0.4, 0.33), Color(0.42, 0.18, 0.13), Color(0.24, 0.2, 0.17)]
const BRICK := Color(0.56, 0.32, 0.23)
const RAW := Color(0.5, 0.35, 0.22)
const WORDS := ["SALOON", "HOTEL", "BARBER", "ASSAYER", "GENERAL STORE", "LIVERY", "DRY GOODS", "UNDERTAKER", "GUNSMITH", "TELEGRAPH", "SADDLERY", "FEED", "BAKERY", "DOCTOR"]


## What a building looks like, picked by its own dice (never b's: those lay out its windows, doors and furniture).
static func _style(b: Dictionary, lk: Array) -> Dictionary:
	var g := RandomNumberGenerator.new()
	g.seed = int(b.rng_seed) * 31 + 7
	var wood: bool = lk[0] == Boxes.SIDING
	var kind := MUD
	var roll := g.randf()
	if wood:
		kind = CLAP if roll < 0.45 else (LOGS if roll < 0.7 else BATTEN)
	var col: Color = lk[1]
	var solid: bool = not b.get("hollow", false)   # a town wall
	if solid and wood:
		kind = LOGS
	if kind == LOGS:   # logs are never painted
		col = [Color(0.5, 0.34, 0.22), Color(0.44, 0.33, 0.25), Color(0.58, 0.42, 0.27)][g.randi() % 3]
	var trim: Color = TRIMS[g.randi() % TRIMS.size()] if kind == CLAP or kind == BATTEN else (TRIM if kind == LOGS else Color(0.4, 0.27, 0.17))
	if wood and absf(trim.get_luminance() - col.get_luminance()) < 0.09:   # trim that would not show
		trim = TRIM if col.get_luminance() > 0.35 else TRIMS[1]
	return {"kind": kind, "wood": wood, "col": col, "trim": trim, "fr": float(FRONT[kind]), "g": g,
		"head": g.randi() % 3, "eave": g.randi() % 2, "brick": g.randf() < 0.45, "awning": g.randi() % 3, "door": g.randi() % 3,
		"front": g.randi() % 3, "gate": solid}


static func build(lv: Level, bx: Boxes, glow: Boxes, looks: Dictionary, comps: Array) -> void:
	posts.clear()
	solid_panes.clear()
	for b: Dictionary in comps:
		var rng := RandomNumberGenerator.new()
		rng.seed = b.rng_seed
		var lk: Array = looks[b.cells[0]]
		b["st"] = _style(b, lk)
		var hollow: bool = b.get("hollow", false)
		var openings := {}   # [cell, side] -> "door" / "win" on hollow houses
		if hollow:
			openings[_k(b.door[0], b.door[1])] = "door"
		lv.lifted(lv.cell_y(b.cells[0]), bx, glow, func() -> void:
			_exterior(lv, bx, glow, b, lk, rng, openings, hollow)
			_clad(lv, bx, b, openings, hollow)
			if hollow:
				_hollow(lv, bx, glow, b, lk, rng, openings))
	for b: Dictionary in comps:
		lv.lifted(lv.cell_y(b.cells[0]), bx, glow, func() -> void: _false_fronts(lv, bx, [b], looks))
	# (after the enterable houses' panes, so those stay first in the "glass" group)
	for xf in solid_panes:
		var g := Glass.new()
		g.setup(Vector2(0.295, 0.385))
		lv.add_child(g)
		g.global_transform = xf


## A side of a cell, as a frame for placing boxes: c is the outer face at ground, t runs along the
## wall, n points out.
static func _face(c: Vector2i, s: int) -> Dictionary:
	var d: Vector2i = DIRS[s]
	var n := Vector3(d.x, 0, d.y)
	var ctr := Vector3(c.x + 0.5, 0, c.y + 0.5) + n * 0.5
	var t := Vector3.UP.cross(n)   # right-handed with n, so panes get proper rotations
	return {"c": ctr, "t": t, "n": n}


## Box in face coordinates: u along the wall, y up, o out from the face; su/sy/sn the sizes.
static func _fb(bx: Boxes, f: Dictionary, u: float, y: float, o: float, su: float, sy: float, sn: float, col: Color, m := 0) -> Vector3:
	var t: Vector3 = f.t
	var n: Vector3 = f.n
	var pos: Vector3 = f.c + t * u + Vector3.UP * y + n * o
	bx.add(pos, Vector3(absf(t.x) * su + absf(n.x) * sn, sy, absf(t.z) * su + absf(n.z) * sn), col, m)
	return pos


## The same for a small part: hard edges, 12 triangles.
static func _fs(bx: Boxes, f: Dictionary, u: float, y: float, o: float, su: float, sy: float, sn: float, col: Color, m := Boxes.OLDWOOD) -> void:
	bx.sharp = true
	_fb(bx, f, u, y, o, su, sy, sn, col, m)
	bx.sharp = false


## A point in face coordinates.
static func _pt(f: Dictionary, u: float, y: float, o: float) -> Vector3:
	return (f.c as Vector3) + (f.t as Vector3) * u + Vector3.UP * y + (f.n as Vector3) * o


## The frame of a face as a transform: local (u, y, o) to the level, for lofts and turned boxes.
static func _fx(f: Dictionary) -> Transform3D:
	return Transform3D(Basis(f.t, Vector3.UP, f.n), f.c)


## A turned box in face coordinates.
static func _ft(bx: Boxes, f: Dictionary, at: Vector3, size: Vector3, rot: Vector3, col: Color, m := Boxes.OLDWOOD, soft := false) -> void:
	bx.sharp = not soft
	bx.add_xf(_fx(f) * Transform3D(Boxes.rot_basis(rot) * Basis.from_scale(size), at), col, m)
	bx.sharp = false


# The parts in Boxes for buildings, put into the level's tile they stand in.

static func _tile(bx: Boxes, at: Vector3) -> Boxes:
	if not bx is ChunkBoxes:
		return bx
	var to := (bx as ChunkBoxes)._tile(at)
	to.lift = bx.lift
	return to


static func _bar(bx: Boxes, a: Vector3, b: Vector3, r0: float, r1: float, col: Color, m := Boxes.OLDWOOD, sides := 8, caps := 3, cap_col := Color(0, 0, 0, 0)) -> void:
	var to := _tile(bx, (a + b) / 2.0)
	to.add_bar(a, b, r0, r1, col, m, sides, caps, cap_col)
	if to != bx:
		to.lift = 0.0


static func _sweep(bx: Boxes, frames: Array, line: PackedVector2Array, col: Color, m := Boxes.OLDWOOD, smooth := false, caps := false, vs := PackedFloat32Array(), tones := PackedFloat32Array()) -> void:
	var to := _tile(bx, frames[frames.size() / 2][0])
	to.add_sweep(frames, line, col, m, smooth, caps, vs, tones)
	if to != bx:
		to.lift = 0.0


static func _turn(bx: Boxes, c: Vector3, profile: Array, col: Color, m := Boxes.OLDWOOD, sides := 10) -> void:
	var to := _tile(bx, c)
	to.add_turned(c, profile, col, m, sides)
	if to != bx:
		to.lift = 0.0


static func _slab(bx: Boxes, top: PackedVector2Array, low: PackedVector2Array, f: Dictionary, o: float, thick: float, col: Color, m := Boxes.OLDWOOD) -> void:
	var to := _tile(bx, f.c)
	to.add_slab(top, low, (f.c as Vector3) + (f.n as Vector3) * o, f.t, Vector3.UP, f.n, thick, col, m)
	if to != bx:
		to.lift = 0.0


static func _col_box(lv: Level, pos: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = Transform3D(basis, pos)
	lv.body.add_child(cs)


## A shade of col, from a building's own dice.
static func _hue(g: RandomNumberGenerator, col: Color, amt: float) -> Color:
	return Boxes.dark(col, 1.0 + g.randf_range(-amt, amt))


static func _exterior(lv: Level, bx: Boxes, glow: Boxes, b: Dictionary, lk: Array, rng: RandomNumberGenerator, openings: Dictionary, hollow: bool) -> void:
	var st: Dictionary = b.st
	var g: RandomNumberGenerator = st.g
	var wood: bool = st.wood
	var col: Color = st.col
	var trim: Color = st.trim
	var shutter_c: Color = SHUTTERS[rng.randi() % SHUTTERS.size()]
	# faces of a hollow house that get no window: the stairs' wall, the cells along the stairs (their
	# end walls meet the top and bottom steps), and the cell a corner door was moved towards (its
	# frame reaches over)
	var nowin := {}
	if hollow:
		var up := int(b.get("stairs", -1))
		for c: Vector2i in b.cells:
			for s in 4:
				if s == up or (up >= 0 and _on_strip(b.rect, up, c)) or lv.ch(c.x + DIRS[s].x, c.y + DIRS[s].y) == "s":
					nowin[_k(c, s)] = true
		var dc: Vector2i = b.door[0]
		var ds: int = b.door[1]
		var dsh := _shift(b.rect, dc, ds, true)
		if dsh != 0.0:
			var step := Vector2i(signi(roundi(dsh * 100)), 0) if ds < 2 else Vector2i(0, signi(roundi(dsh * 100)))
			nowin[_k(dc + step, ds)] = true
	# every house gets at least one window: pick a face that will have one whatever the dice say
	var can_win := []
	for c: Vector2i in b.cells:
		for s in 4:
			var nb: Vector2i = c + DIRS[s]
			if _is_bld(lv, nb) or lv.is_rock(nb.x, nb.y) or openings.has(_k(c, s)) or nowin.has(_k(c, s)):
				continue
			can_win.append(_k(c, s))
	var forced: Vector3i = can_win[rng.randi() % can_win.size()] if not can_win.is_empty() else Vector3i(-1, -1, -1)
	var over_door := []   # what hangs over the door, made when all the windows are known
	for c: Vector2i in b.cells:
		for s in 4:
			var nb: Vector2i = c + DIRS[s]
			if _is_bld(lv, nb) or lv.is_rock(nb.x, nb.y):
				continue   # against another building or the canyon rock: nothing to see
			var f := _face(c, s)
			var ex := 0.0 if absf((f.n as Vector3).z) > 0.5 else 0.015
			if not wood and rng.randf() < 0.7 and lv.ch(nb.x, nb.y) != "s":   # adobe: the ends of the roof beams stick out
				for u in [-0.25, 0.25]:
					var r := g.randf_range(0.048, 0.062)
					_bar(bx, _pt(f, u + g.randf_range(-0.03, 0.03), 2.56 + ex, -0.05), _pt(f, u, 2.55 + ex, g.randf_range(0.24, 0.36)), r, r * 0.94,
						_hue(g, Color(0.42, 0.29, 0.18), 0.1), Boxes.OLDWOOD, 8, 2, Color(0.6, 0.45, 0.29))
			var kind := ""
			if hollow:
				if openings.has(_k(c, s)):
					kind = openings[_k(c, s)]
				elif _k(c, s) == forced or (not nowin.has(_k(c, s)) and rng.randf() < (0.245 if _corner(b.rect, c, s) else 0.42)):   # (30% fewer than before)
					kind = "win"
					openings[_k(c, s)] = "win"
			# (not hollow: a town wall, no windows or doors; other solid buildings are no longer on the map)
			# an opening in a hollow house's corner cell is moved off the corner (fo: the moved face)
			var sh := _shift(b.rect, c, s, kind == "door") if hollow and kind != "" else 0.0
			var fo := _sface(c, s, sh)
			if kind == "win":
				_window_frame(bx, fo, st, 0.86 if sh == 0.0 else 0.7, 0.82 if sh == 0.0 else 0.74)
				if rng.randf() < 0.35 and sh == 0.0:
					_shutters(bx, f, st, Boxes.dark(shutter_c, 1.15))
			elif kind == "door" and hollow:
				var dw := _door_w(b.rect, c, s)
				_door_frame(bx, fo, st, dw, dw + (0.2 if sh == 0.0 else 0.17))
				var tv: Vector3 = f.t
				var side_n := Vector2i(roundi(tv.x), roundi(tv.z))
				var free: bool = sh == 0.0 and _wall_goes_on(lv, c, s, side_n) and _wall_goes_on(lv, c, s, -side_n)
				if rng.randf() < 0.75:   # an awning over the door, wider where the wall goes on past it
					over_door = [fo, 1.32 if free else 0.96, c, s, side_n]
				elif free and not _gets_false_front(b, wood):
					_hanging_sign(bx, fo, st)
				# a lantern by the door (adobe only: wooden houses have a corner post there), only where the
				# wall carries on past it (not at a corner, where it would touch the other wall's trim)
				var nt := c + side_n
				if not wood and rng.randf() < 0.5 and sh == 0.0 and _is_bld(lv, nt) and not _is_bld(lv, nt + DIRS[s]):
					_wall_lantern(bx, glow, f)
		# corner posts on wooden houses
		if wood and not st.gate:
			for pr in [[0, 2], [0, 3], [1, 2], [1, 3]]:
				if _is_bld(lv, c + DIRS[pr[0]]) or _is_bld(lv, c + DIRS[pr[1]]):
					continue
				var d: Vector2i = DIRS[pr[0]] + DIRS[pr[1]]
				var corner := Vector2i(c.x * 2 + 1 + d.x, c.y * 2 + 1 + d.y)
				if posts.has(corner):
					continue
				posts[corner] = true
				_corner_post(bx, Vector3(c.x + 0.5 + d.x * 0.5, 0, c.y + 0.5 + d.y * 0.5), Vector3(d.x, 0, d.y), st)
	if not over_door.is_empty():
		var c: Vector2i = over_door[2]
		var s: int = over_door[3]
		var side_n: Vector2i = over_door[4]
		_awning(bx, over_door[0], 2.4, over_door[1], st, float(over_door[1]) > 1.0 and not openings.has(_k(c + side_n, s)) and not openings.has(_k(c - side_n, s)))
	# a chimney (adobe) or stovepipe (wood) on the roof
	# (not on a building that gets a false front: the pipe's cap could sit in the plane of its trim)
	if int(b.get("stairs", -1)) == -1 and not b.has("outer") and rng.randf() < 0.5 and not _gets_false_front(b, wood):
		var c: Vector2i = b.cells[rng.randi() % b.cells.size()]
		var p := Vector3(c.x + rng.randf_range(0.3, 0.7), 3.0, c.y + rng.randf_range(0.3, 0.7))
		b["chimney"] = p   # (a stove inside keeps its roof pipe clear of it)
		_chimney(bx, p, st)


## Is the face on side s of the cell next to c (step d along the wall) part of the same open wall?
static func _wall_goes_on(lv: Level, c: Vector2i, s: int, d: Vector2i) -> bool:
	var out: Vector2i = c + d + DIRS[s]
	return _is_bld(lv, c + d) and not _is_bld(lv, out) and not lv.is_rock(out.x, out.y)


# --------------------------------------------------------------------------------------- walls

## The open stretches of a building's four sides: p their start at the ground, t along, n out, w the start's place along
## the wall (x or z), m0 / m1: they turn a corner of the building there (n0 / n1: which way the wall round it faces).
static func _runs(lv: Level, b: Dictionary) -> Array:
	var r: Rect2i = b.rect
	var open := func(c: Vector2i, s: int) -> bool:
		var nb: Vector2i = c + DIRS[s]
		return not _is_bld(lv, nb) and not lv.is_rock(nb.x, nb.y)
	var out := []
	for s in 4:
		var along := Vector2i(1, 0) if s < 2 else Vector2i(0, 1)
		var count := r.size.x if s < 2 else r.size.y
		var c0: Vector2i = [r.position, Vector2i(r.position.x, r.end.y - 1), r.position, Vector2i(r.end.x - 1, r.position.y)][s]
		var lo := 2 if s < 2 else 0
		var hi := 3 if s < 2 else 1
		var k := 0
		while k < count:
			if not open.call(c0 + along * k, s):
				k += 1
				continue
			var k0 := k
			while k < count and open.call(c0 + along * k, s):
				k += 1
			var f := _face(c0 + along * k0, s)
			var t := Vector3(along.x, 0, along.y)
			var p: Vector3 = f.c - t * 0.5
			out.append({"s": s, "p": p, "t": t, "n": f.n, "len": float(k - k0), "w": p.x if s < 2 else p.z,
				"m0": k0 == 0 and open.call(c0, lo), "m1": k == count and open.call(c0 + along * (count - 1), hi),
				"n0": Vector3(DIRS[lo].x, 0, DIRS[lo].y), "n1": Vector3(DIRS[hi].x, 0, DIRS[hi].y)})
	return out


## What is left of a band (heights y0 to y1) of a run with the holes [w0, w1, y0, y1] cut out: [from, to, y0, y1] each.
static func _cut(run: Dictionary, holes: Array, y0: float, y1: float) -> Array:
	var out := []
	var q := 0.0
	var ln: float = run.len
	for h: Array in holes:
		var a := clampf(h[0] - run.w, 0.0, ln)
		var z := clampf(h[1] - run.w, 0.0, ln)
		if z <= a or h[3] <= y0 or h[2] >= y1:
			continue
		if a > q:
			out.append([q, a, y0, y1])
		if h[2] > y0 + 0.02:
			out.append([a, z, y0, h[2]])
		if h[3] < y1 - 0.02:
			out.append([a, z, h[3], y1])
		q = z
	if q < ln:
		out.append([q, ln, y0, y1])
	return out


## The path of a moulding along a run from q0 to q1, mitred at the building's corners, or bent round them (rnd > 0).
static func _path(run: Dictionary, q0: float, q1: float, rnd := 0.0) -> Array:
	var p: Vector3 = run.p
	var t: Vector3 = run.t
	var n: Vector3 = run.n
	var turn0: bool = q0 == 0.0 and run.m0
	var turn1: bool = q1 == run.len and run.m1
	if rnd == 0.0:
		return [[p + t * q0, n + (run.n0 if turn0 else Vector3.ZERO), Vector3.UP], [p + t * q1, n + (run.n1 if turn1 else Vector3.ZERO), Vector3.UP]]
	var out := []
	# (the bend itself is drawn by the walls along x)
	if turn0:
		var o := p + (t - n) * rnd
		for k in range(4 if run.s < 2 else 0, 0, -1):
			var d := n * cos(k * PI / 8.0) + (run.n0 as Vector3) * sin(k * PI / 8.0)
			out.append([o + d * rnd, d, Vector3.UP])
	out.append([p + t * (q0 + (rnd if turn0 else 0.0)), n, Vector3.UP])
	out.append([p + t * (q1 - (rnd if turn1 else 0.0)), n, Vector3.UP])
	if turn1 and run.s < 2:
		var o := p + t * (q1 - rnd) - n * rnd
		for k in range(1, 5):
			var d := n * cos(k * PI / 8.0) + (run.n1 as Vector3) * sin(k * PI / 8.0)
			out.append([o + d * rnd, d, Vector3.UP])
	return out


## Boards, logs or plaster over the walls, a foot, and the edge of the roof.
static func _clad(lv: Level, bx: Boxes, b: Dictionary, openings: Dictionary, hollow: bool) -> void:
	var st: Dictionary = b.st
	var g: RandomNumberGenerator = st.g
	var col: Color = st.col
	var fr: float = st.fr
	var rnd := ROUND if st.kind == MUD and hollow else 0.0
	var holes := [[], [], [], []]
	for key: Vector3i in openings:
		var c := Vector2i(key.x, key.y)
		var s := key.z
		var door: bool = openings[key] == "door"
		var at := (c.x if s < 2 else c.y) + 0.5 + _shift(b.rect, c, s, door)
		var hw := _door_w(b.rect, c, s) / 2.0 + 0.06 if door else 0.35
		holes[s].append([at - hw, at + hw, 0.0 if door else 0.92, 2.2 if door else 1.82])
	for h: Array in holes:
		h.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	for run: Dictionary in _runs(lv, b):
		var hs: Array = holes[run.s]
		if st.gate and st.wood:
			_palisade(bx, run, st)
			continue
		match int(st.kind):
			CLAP:
				for k in 11:
					var y := k * ROW - 0.02
					for e: Array in _cut(run, hs, y, minf(y + ROW, 2.72)):
						var o0 := lerpf(fr, 0.006, (e[2] - y) / ROW)
						var o1 := lerpf(fr, 0.006, (e[3] - y) / ROW)
						var x := lerpf(0.0, 0.8, minf(1.0, (e[3] - e[2]) / 0.2))   # (darker at its top, under the lap of the next board)
						_sweep(bx, _path(run, e[0], e[1]), PackedVector2Array([Vector2(-0.01, e[2]), Vector2(o0, e[2]), Vector2(lerpf(o0, o1, x), lerpf(e[2], e[3], x)), Vector2(o1, e[3])]),
							_hue(g, col, 0.07), Boxes.OLDWOOD, false, false, PackedFloat32Array(), PackedFloat32Array([0.4, 1.06, 1.0, 0.58 if e[3] > y + ROW - 0.01 else 0.9]))
			LOGS:
				var shift := 0.0 if run.s < 2 else ROW / 2.0   # (the logs of the two directions lie half a log apart, and cross at the corners)
				for k in 12:
					var mid := k * ROW + 0.02 + shift
					if mid - 0.13 > 2.68:
						break
					var tone := _hue(g, col, 0.1)
					for e: Array in _cut(run, hs, mid - ROW / 2.0, minf(mid + ROW / 2.0, 2.72)):
						var line := PackedVector2Array()
						for j in 5:
							var y := lerpf(e[2], e[3], j / 4.0)
							line.append(Vector2(sqrt(maxf(0.0, 0.0182 - (y - mid) * (y - mid))) - 0.06, y))
						_sweep(bx, [[run.p + run.t * e[0], run.n, Vector3.UP], [run.p + run.t * e[1], run.n, Vector3.UP]], line, tone, Boxes.OLDWOOD, true, false, PackedFloat32Array(),
							PackedFloat32Array([0.5, 0.95, 1.05, 1.0, 0.62]))
					if mid > 2.62:
						continue
					for e in [[run.m0, run.p, -1.0], [run.m1, run.p + run.t * run.len, 1.0]]:   # its ends, past the corners
						if e[0]:
							var a: Vector3 = e[1] + run.n * -0.06 + Vector3.UP * mid
							var past := g.randf_range(0.17, 0.24)
							if b.has("outer") and Vector3(DIRS[b.outer.side].x, 0, DIRS[b.outer.side].y).dot(run.t * e[2]) > 0.5:
								past = 0.09   # (sawn off where the stairs go by)
							_bar(bx, a - run.t * e[2] * 0.02, a + run.t * e[2] * past, 0.133, 0.125, tone, Boxes.OLDWOOD, 8, 2, Color(0.66, 0.49, 0.31))
			BATTEN:
				var count := roundi(run.len * 4.0)
				for k in count:
					var q: float = (k + 0.5) * run.len / count
					for e: Array in _cut(run, hs, 0.26, 2.7):
						if q > e[0] + 0.03 and q < e[1] - 0.03:
							_sweep(bx, [[run.p + run.t * q + Vector3.UP * e[2], run.n, run.t], [run.p + run.t * q + Vector3.UP * e[3], run.n, run.t]],
								PackedVector2Array([Vector2(-0.005, -0.03), Vector2(fr, -0.022), Vector2(fr, 0.022), Vector2(-0.005, 0.03)]), _hue(g, Boxes.dark(col, 0.9), 0.1))
			MUD:
				# a foot worn thick and soft, and a rounded lip of plaster round the roof
				for e: Array in _cut(run, hs, 0.0, 0.6):
					_sweep(bx, _path(run, e[0], e[1], rnd), PackedVector2Array([Vector2(0.1, -0.06), Vector2(0.088, 0.08), Vector2(0.055, 0.24), Vector2(0.018, 0.42), Vector2(0.0, 0.6)]),
						col, Boxes.PLASTER, true, true, PackedFloat32Array(), PackedFloat32Array([0.7, 0.8, 0.88, 0.95, 1.0]))   # (dirtier towards the ground)
				for part in _but_landing(b, run):
					_sweep(bx, _path(part, 0.0, part.len, rnd), PackedVector2Array([Vector2(0.0, 2.62), Vector2(0.045, 2.7), Vector2(0.085, 2.8), Vector2(0.1, 2.92), Vector2(0.085, 3.03),
						Vector2(0.03, 3.1), Vector2(-0.05, 3.125), Vector2(-0.13, 3.1), Vector2(-0.19, 3.04)]), Boxes.dark(col, 0.97), Boxes.PLASTER, true, part.len < run.len)
		if st.kind == MUD:
			continue
		if st.kind != LOGS:   # a foot: bricks, or a wide board
			var foot := PackedVector2Array([Vector2(fr + 0.035, -0.05), Vector2(fr + 0.035, 0.24), Vector2(0.0, 0.28)])
			for e: Array in _cut(run, hs, 0.0, 0.24):
				_sweep(bx, _path(run, e[0], e[1]), foot, _hue(g, BRICK, 0.08) if st.brick else Boxes.dark(col, 0.6), Boxes.PLASTER if st.brick else Boxes.OLDWOOD, false, true,
					PackedFloat32Array([2.0, 2.0, 2.0, 2.0]) if st.brick else PackedFloat32Array())
		for part in _but_landing(b, run):
			_eave(bx, part, st)


## The run without the stretch where you step from an outside flight onto the roof (the roof's edge is open there).
static func _but_landing(b: Dictionary, run: Dictionary) -> Array:
	if not b.has("outer") or run.s != b.outer.side:
		return [run]
	var top: Vector2i = b.outer.top
	var q0 := float(top.x if run.s < 2 else top.y) - float(run.w)
	if q0 < -0.5 or q0 > run.len - 0.5:
		return [run]
	var out := []
	var a := maxf(q0, 0.21 if run.m0 else 0.0)   # (a corner keeps its bend)
	var z := minf(q0 + 1.0, run.len - (0.21 if run.m1 else 0.0))
	if a > 0.1:
		var p := run.duplicate()
		p.len = a
		p.m1 = false
		out.append(p)
	if z < run.len - 0.1:
		var p := run.duplicate()
		p.p = run.p + run.t * z
		p.w = float(run.w) + z
		p.len = run.len - z
		p.m0 = false
		out.append(p)
	return out


## The edge of a wooden building's roof: rows of shingles on a little slope, or a boxed cornice on brackets.
static func _eave(bx: Boxes, run: Dictionary, st: Dictionary) -> void:
	var fr: float = st.fr
	var trim: Color = st.trim
	var path := _path(run, 0.0, run.len)
	var count := roundi(run.len * 2.0)
	var f := {"c": run.p + run.t * run.len / 2.0, "t": run.t, "n": run.n}
	if st.kind == LOGS or st.eave == 0:
		_sweep(bx, path, PackedVector2Array([Vector2(0.0, 2.74), Vector2(0.27, 2.79), Vector2(0.285, 2.825), Vector2(0.16, 2.935), Vector2(0.178, 2.955), Vector2(0.045, 3.055),
			Vector2(0.06, 3.075), Vector2(-0.07, 3.115), Vector2(-0.12, 3.05)]), Boxes.dark(Level.ROOF, 1.1), Boxes.SHINGLES, false, false,
			PackedFloat32Array([0.5, 0.5, 2.0, 2.08, 2.0, 2.98, 3.0, 3.08, 3.0, 3.98, 4.0, 4.08, 4.0, 4.98, 0.5, 0.5]))
		for k in count:   # the rafters it lies on
			var u: float = (k + 0.5) * run.len / count - run.len / 2.0
			_bar(bx, _pt(f, u, 2.72, 0.0), _pt(f, u, 2.735, 0.25), 0.032, 0.028, Boxes.dark(TRIM, 1.25), Boxes.OLDWOOD, 6, 2, Color(0.56, 0.41, 0.26))
	else:
		_sweep(bx, path, PackedVector2Array([Vector2(0.0, 2.6), Vector2(fr + 0.025, 2.6), Vector2(fr + 0.025, 2.76), Vector2(fr + 0.06, 2.79), Vector2(fr + 0.07, 2.87), Vector2(fr + 0.15, 2.95),
			Vector2(fr + 0.16, 3.03), Vector2(-0.05, 3.1), Vector2(-0.11, 3.05)]), trim)
		for k in count:
			var u: float = (k + 0.5) * run.len / count - run.len / 2.0
			_slab(bx, PackedVector2Array([Vector2(0.0, 2.85), Vector2(fr + 0.13, 2.85)]), PackedVector2Array([Vector2(0.0, 2.62), Vector2(fr + 0.1, 2.79)]),
				{"c": f.c + run.t * (u + 0.03), "t": run.n, "n": run.t}, 0.0, 0.06, Boxes.dark(trim, 0.86))


## A town wall of upright pointed logs.
static func _palisade(bx: Boxes, run: Dictionary, st: Dictionary) -> void:
	var g: RandomNumberGenerator = st.g
	var count := roundi(run.len * 4.0)
	var half := PackedVector2Array()
	for j in 5:
		half.append(Vector2.from_angle((j - 2) * 0.72))
	for k in count:
		var r := g.randf_range(0.118, 0.138)
		var y := g.randf_range(2.95, 3.12)
		var at: Vector3 = run.p + run.t * ((k + 0.5) * run.len / count) - run.n * 0.05
		var tone := _hue(g, RAW, 0.14)
		_sweep(bx, [[at - Vector3.UP * 0.05, run.n * r * 1.04, run.t * r * 1.04], [at + Vector3.UP * y, run.n * r, run.t * r]], half, tone, Boxes.OLDWOOD, true, false, PackedFloat32Array(), PackedFloat32Array([0.5, 0.95, 1.06, 0.95, 0.5]))
		_bar(bx, at + Vector3.UP * (y - 0.01), at + Vector3.UP * (y + g.randf_range(0.17, 0.26)), r, 0.012, Boxes.dark(tone, 1.25), Boxes.OLDWOOD, 7, 0)
	for y in [0.75, 2.2]:   # rails lashed across
		_bar(bx, run.p + run.n * 0.1 + Vector3.UP * (y + 0.03 * run.s), run.p + run.n * 0.1 + run.t * run.len + Vector3.UP * (y + 0.03 * run.s), 0.055, 0.05, Boxes.dark(RAW, 0.75), Boxes.OLDWOOD, 7)


## p: the corner at the ground, d: diagonally out of the building.
static func _corner_post(bx: Boxes, p: Vector3, d: Vector3, st: Dictionary) -> void:
	var trim: Color = st.trim
	match int(st.kind):
		CLAP:   # a board on either side of the corner
			for q in [[Vector3(d.x, 0, 0), Vector3(0, 0, d.z), 0.0], [Vector3(0, 0, d.z), Vector3(d.x, 0, 0), 0.012]]:
				var out: Vector3 = q[0]
				var along: Vector3 = q[1]
				var c: Vector3 = p + out * (0.028 - float(q[2]) * 0.4) + along * (-0.05 + float(q[2]))
				bx.add(c + Vector3.UP * (1.37 + q[2]), Vector3(absf(out.x) * 0.056 + absf(along.x) * 0.17, 2.7, absf(out.z) * 0.056 + absf(along.z) * 0.17), trim, Boxes.OLDWOOD)
		BATTEN:
			_bar(bx, p - Vector3.UP * 0.03, p + Vector3.UP * 2.8, 0.1, 0.088, Boxes.dark(TRIM, 1.2), Boxes.OLDWOOD, 9, 0)


# ------------------------------------------------------------------------------- doors and windows

static func _window_frame(bx: Boxes, f: Dictionary, st: Dictionary, sill_w := 0.86, top_w := 0.82) -> void:
	var trim: Color = st.trim
	var fr: float = st.fr
	var depth := WALL + 0.06 + fr
	var o := -0.1 + fr / 2.0
	# windows on x-facing walls sit 1.2 cm higher, so two windows meeting at an inside corner never
	# have their sills or frames in the same plane
	var ey := 0.0 if absf((f.n as Vector3).z) > 0.5 else 0.012
	_fb(bx, f, -0.335, 1.35 + ey, o, 0.07, 0.88, depth, trim, Boxes.OLDWOOD)
	_fb(bx, f, 0.335, 1.35 + ey, o, 0.07, 0.88, depth, trim, Boxes.OLDWOOD)
	if st.kind == MUD:   # a rough log for a lintel, and a thick sill of plaster
		_fb(bx, f, 0, 1.81 + ey, -0.11, 0.7, 0.1, 0.2, trim, Boxes.OLDWOOD)
		_bar(bx, _pt(f, -top_w * 0.53, 1.845 + ey, -0.005), _pt(f, top_w * 0.53, 1.85 + ey, 0.0), 0.065, 0.058, Boxes.dark(trim, 1.05), Boxes.OLDWOOD, 8, 3, Color(0.6, 0.45, 0.29))
		_sweep(bx, [[_pt(f, -sill_w / 2.0, 0.93 + ey, 0), f.n, Vector3.UP], [_pt(f, sill_w / 2.0, 0.93 + ey, 0), f.n, Vector3.UP]],
			PackedVector2Array([Vector2(-0.03, -0.09), Vector2(0.05, -0.06), Vector2(0.1, 0.0), Vector2(0.085, 0.03), Vector2(-0.03, 0.045)]), Boxes.dark(st.col, 0.9), Boxes.PLASTER, true, true)
	else:
		_fb(bx, f, 0, 1.81 + ey, o, top_w, 0.1, depth + 0.02, trim, Boxes.OLDWOOD)
		_fb(bx, f, 0, 0.935 + ey, 0.05 + fr / 2.0, sill_w, 0.06, 0.16 + fr, trim, Boxes.OLDWOOD)   # sill
		_window_head(bx, f, st, 1.852 + ey, top_w)
	_fs(bx, f, 0, 0.94 + ey, -0.25, 0.7, 0.05, 0.12, trim)


## What crowns a wooden house's window or door: a ledge, a low gable or an arch.
static func _window_head(bx: Boxes, f: Dictionary, st: Dictionary, y: float, w: float) -> void:
	var fr: float = st.fr
	var trim: Color = st.trim
	var e := w / 2.0 + 0.03
	if st.head == 0 or st.kind == LOGS:
		_sweep(bx, [[_pt(f, -e, y, 0), f.n, Vector3.UP], [_pt(f, e, y, 0), f.n, Vector3.UP]],
			PackedVector2Array([Vector2(-0.01, 0.0), Vector2(fr + 0.06, 0.0), Vector2(fr + 0.1, 0.035), Vector2(-0.01, 0.075)]), trim, Boxes.OLDWOOD, false, true)
		return
	var top := PackedVector2Array()
	var low := PackedVector2Array()
	for k in 7:
		var x := k / 3.0 - 1.0
		top.append(Vector2(x * e, y + 0.03 + (0.13 * (1.0 - absf(x)) if st.head == 1 else 0.1 * sqrt(maxf(0.0, 1.0 - x * x)))))
		low.append(Vector2(x * e, y - 0.012))
	_slab(bx, top, low, f, fr + 0.06, 0.07, trim)
	var inner := PackedVector2Array()   # a darker board let into it
	for v in top:
		inner.append(Vector2(v.x * 0.72, y + 0.02 + (v.y - y - 0.03) * 0.62))
	for k in 7:
		low[k].x *= 0.72
		low[k].y = y + 0.014
	_slab(bx, inner, low, f, fr + 0.072, 0.02, Boxes.dark(trim, 0.72))


## Two shutters, swung open on their hinges.
static func _shutters(bx: Boxes, f: Dictionary, st: Dictionary, col: Color) -> void:
	var g: RandomNumberGenerator = st.g
	var ey := 0.0 if absf((f.n as Vector3).z) > 0.5 else 0.012
	for sd in [-1.0, 1.0]:
		var a := g.randf_range(1.0, 1.35)   # how far from flat against the wall
		var at := Transform3D(Basis(Vector3.UP, -a * sd), Vector3(sd * 0.385, 1.36 + ey, float(st.fr) + 0.035))
		var w := 0.27
		var put := func(x: float, y: float, sx: float, sy: float, sz: float, c: Color) -> void:
			bx.add_xf(_fx(f) * at * Transform3D(Basis.from_scale(Vector3(sx, sy, sz)), Vector3(sd * x, y, 0)), c, Boxes.OLDWOOD)
		bx.sharp = true
		put.call(w / 2.0, 0.0, w - 0.03, 0.78, 0.014, Boxes.dark(col, 0.72))
		for k in 5:   # slats
			put.call(w / 2.0, -0.29 + k * 0.145, w - 0.06, 0.05, 0.026, _hue(g, col, 0.06))
		put.call(0.022, 0.0, 0.044, 0.84, 0.036, col)
		put.call(w - 0.022, 0.0, 0.044, 0.84, 0.036, col)
		put.call(w / 2.0, 0.4, w - 0.08, 0.05, 0.034, col)
		put.call(w / 2.0, -0.4, w - 0.08, 0.05, 0.034, col)
		bx.sharp = false


static func _door_frame(bx: Boxes, fo: Dictionary, st: Dictionary, dw: float, top_w: float) -> void:
	var trim: Color = st.trim
	var fr: float = st.fr
	var pe := 0.035
	var o := -0.1 + fr / 2.0
	for sd in [-1.0, 1.0]:
		_fb(bx, fo, sd * (dw / 2.0 + pe), 1.1, o, 0.09, 2.2, WALL + 0.06 + fr, trim, Boxes.OLDWOOD)
		_fb(bx, fo, sd * (dw / 2.0 + pe), 0.1, o, 0.11, 0.24, WALL + 0.09 + fr, Boxes.dark(trim, 0.85), Boxes.OLDWOOD)   # its foot
	if st.kind == MUD:
		_fb(bx, fo, 0, 2.19, -0.11, dw + 0.1, 0.1, WALL, trim, Boxes.OLDWOOD)
		_bar(bx, _pt(fo, -top_w / 2.0 - 0.02, 2.215, 0.0), _pt(fo, top_w / 2.0 + 0.02, 2.225, 0.005), 0.078, 0.07, Boxes.dark(trim, 1.05), Boxes.OLDWOOD, 8, 3, Color(0.6, 0.45, 0.29))
	else:
		_fb(bx, fo, 0, 2.19, o, top_w, 0.1, WALL + 0.09 + fr, trim, Boxes.OLDWOOD)
		_window_head(bx, fo, {"fr": fr, "trim": trim, "head": 0, "kind": st.kind}, 2.232, top_w - 0.06)
	_fs(bx, fo, 0, 0.018, -0.09, dw - 0.02, 0.05, WALL + 0.14, Boxes.dark(TRIM, 1.3))   # worn threshold


## The open door leaf: seen from both sides, so every rail goes right through it. o: its middle, w its width.
static func _door_leaf(bx: Boxes, f: Dictionary, u: float, o: float, w: float, st: Dictionary, col: Color) -> void:
	var dk := Boxes.dark(col, 0.74)
	bx.sharp = true
	_fb(bx, f, u, 1.03, o, 0.022, 2.0, w - 0.02, dk if st.door != 1 else col, Boxes.OLDWOOD if st.door != 1 else Boxes.PLANKS)
	bx.sharp = false
	var e := w / 2.0
	if st.door == 1:   # upright boards on three battens and a brace
		for y in [0.32, 1.05, 1.78]:
			_fb(bx, f, u, y, o, 0.052, 0.13, w - 0.05, dk, Boxes.OLDWOOD)
		var a := atan2(0.6, w - 0.1)
		_ft(bx, f, Vector3(u, 0.685, o), Vector3(0.044, 0.1, sqrt(0.36 + (w - 0.1) * (w - 0.1)) - 0.12), Vector3(-a, 0, 0), dk)
		_ft(bx, f, Vector3(u, 1.415, o), Vector3(0.044, 0.1, sqrt(0.36 + (w - 0.1) * (w - 0.1)) - 0.12), Vector3(-a, 0, 0), dk)
	else:   # panelled
		for sd in [-1.0, 1.0]:
			_fb(bx, f, u, 1.03, o + sd * (e - 0.055), 0.05, 2.05, 0.11, col, Boxes.OLDWOOD)
		for r in [[0.13, 0.24], [0.88, 0.16], [1.97, 0.15]]:
			_fb(bx, f, u, r[0], o, 0.044, r[1], w - 0.2, col, Boxes.OLDWOOD)
		if st.door == 0:
			for r in [[0.525, 0.53], [1.43, 0.92]]:
				_fb(bx, f, u, r[0], o, 0.038, r[1], 0.07, col, Boxes.OLDWOOD)
		else:
			_fb(bx, f, u, 1.43, o, 0.034, 0.78, w - 0.34, Boxes.dark(col, 0.9), Boxes.OLDWOOD)
			_fb(bx, f, u, 0.525, o, 0.034, 0.4, w - 0.34, Boxes.dark(col, 0.9), Boxes.OLDWOOD)
	# iron strap hinges by the frame and a brass knob at the other end
	for y in [0.45, 1.66]:
		_fs(bx, f, u, y, o + e - 0.15, 0.062, 0.035, 0.25, IRON, Boxes.METAL)
	_bar(bx, _pt(f, u - 0.075, 0.99, o - e + 0.06), _pt(f, u + 0.075, 0.99, o - e + 0.06), 0.027, 0.027, Color(0.75, 0.57, 0.28), Boxes.BRASS, 8)
	_fs(bx, f, u, 0.97, o - e + 0.06, 0.06, 0.13, 0.045, IRON, Boxes.METAL)


## A little oil lantern on a bracket.
static func _wall_lantern(bx: Boxes, glow: Boxes, f: Dictionary) -> void:
	_bar(bx, _pt(f, 0.5, 2.14, -0.01), _pt(f, 0.5, 2.17, 0.16), 0.012, 0.012, IRON, Boxes.METAL, 6)
	var c := _pt(f, 0.5, 0.0, 0.135)
	_turn(bx, c, [[2.06, 0.06], [2.085, 0.05], [2.13, 0.018], [2.17, 0.012]], IRON, Boxes.METAL, 8)
	_turn(bx, c, [[1.86, 0.05], [1.9, 0.055], [1.915, 0.035]], IRON, Boxes.METAL, 8)
	_turn(glow, c, [[1.912, 0.032], [1.96, 0.045], [2.02, 0.044], [2.062, 0.03]], LIT, 0, 8)
	for k in 3:
		var d := Vector3(cos(k * TAU / 3.0 + 0.4), 0, sin(k * TAU / 3.0 + 0.4)) * 0.05
		_bar(bx, c + d + Vector3.UP * 1.9, c + d + Vector3.UP * 2.07, 0.005, 0.005, IRON, Boxes.METAL, 4, 0)


## A small shop sign hung from an iron arm over the door, across the wall.
static func _hanging_sign(bx: Boxes, f: Dictionary, st: Dictionary) -> void:
	var g: RandomNumberGenerator = st.g
	_bar(bx, _pt(f, 0, 2.52, 0.0), _pt(f, 0, 2.53, 0.74), 0.014, 0.012, IRON, Boxes.METAL, 6)
	var side := {"c": _pt(f, 0.018, 2.36, 0.42), "t": -(f.n as Vector3), "n": f.t}
	var col: Color = SIGNS[g.randi() % SIGNS.size()]
	var top := PackedVector2Array()
	var low := PackedVector2Array()
	for k in 7:
		var x := k / 3.0 - 1.0
		top.append(Vector2(x * 0.26, 0.09 + 0.035 * sqrt(1.0 - x * x)))
		low.append(Vector2(x * 0.26, -0.09 - 0.035 * sqrt(1.0 - x * x)))
	_slab(bx, top, low, side, 0.0, 0.036, col)
	var word: String = ["CANTINA", "STORE", "ROOMS", "MEALS", "BEDS", "FEED"][g.randi() % 6]
	var ink := _ink(col)
	_text(bx, side, word, 0.0, 0.0, 0.01, 0.44, 0.12, ink)
	_text(bx, {"c": (side.c as Vector3) - (f.t as Vector3) * 0.036, "t": f.n, "n": -(f.t as Vector3)}, word, 0.0, 0.0, 0.01, 0.44, 0.12, ink)
	for u in [0.2, 0.64]:
		_bar(bx, _pt(f, 0, 2.44, u), _pt(f, 0, 2.53, u), 0.006, 0.006, IRON, Boxes.METAL, 4, 0)


static func _awning(bx: Boxes, f: Dictionary, y: float, w: float, st: Dictionary, on_posts: bool) -> void:
	var g: RandomNumberGenerator = st.g
	var fr: float = st.fr
	var pole := Boxes.dark(TRIM, 1.2)
	var h := func(o: float) -> float:   # it slopes down and sags a little
		var x := o / 0.84
		return y + 0.13 - 0.33 * o - 0.14 * x * (1.0 - x)
	var e := w / 2.0 - 0.06
	for u: float in ([-e, 0.0, e] if w > 1.0 else [-e, e]):
		_bar(bx, _pt(f, u, y + 0.07, 0.0), _pt(f, u, y - 0.19, 0.79), 0.028, 0.024, pole, Boxes.OLDWOOD, 6, 2, Color(0.56, 0.41, 0.26))
	_bar(bx, _pt(f, -w / 2.0 - 0.03, y - 0.215, 0.7), _pt(f, w / 2.0 + 0.03, y - 0.205, 0.7), 0.034, 0.03, pole, Boxes.OLDWOOD, 7, 3, Color(0.56, 0.41, 0.26))
	for u: float in [-e, e]:   # curved brackets from the wall up to the beam
		var old := _pt(f, u, y - 0.66, fr)
		for k in range(1, 4):
			var x := k / 3.0
			var at := _pt(f, u, lerpf(y - 0.66, y - 0.225, sin(x * PI / 2.0)), lerpf(fr, 0.69, 1.0 - cos(x * PI / 2.0)))
			_bar(bx, old, at, 0.026, 0.026, pole, Boxes.OLDWOOD, 6, 1)
			old = at
	if on_posts:   # round posts against the wall on either side of the door
		for u: float in [-e, e]:
			_bar(bx, _pt(f, u, 0.0, fr + 0.055), _pt(f, u, y + 0.06, fr + 0.055), 0.052, 0.045, st.trim, Boxes.OLDWOOD, 9, 0)
			_bar(bx, _pt(f, u, -0.02, fr + 0.055), _pt(f, u, 0.16, fr + 0.055), 0.07, 0.066, Boxes.dark(st.trim, 0.85), Boxes.OLDWOOD, 9, 2)
	match int(st.awning):
		0:   # boards, no two the same length
			var n := roundi(w / 0.16)
			var bw := w / n
			for k in n:
				var u := (k + 0.5) * bw - w / 2.0
				var ln := g.randf_range(0.8, 0.88)
				var up := g.randf_range(0.0, 0.012)
				var frames := []
				for j in 4:
					frames.append([_pt(f, u, h.call(j * ln / 3.0) + up, j * ln / 3.0), f.t, Vector3.UP])
				var x := bw / 2.0 - 0.006
				_sweep(bx, frames, PackedVector2Array([Vector2(-x, 0.0), Vector2(x, 0.0), Vector2(x, 0.03), Vector2(-x, 0.03), Vector2(-x, 0.0)]), _hue(g, Color(0.56, 0.4, 0.26), 0.12), Boxes.OLDWOOD, false, true)
		1:   # striped canvas with a scalloped edge
			var dye: Color = [Color(0.55, 0.22, 0.17), Color(0.28, 0.36, 0.42), Color(0.35, 0.4, 0.28)][g.randi() % 3]
			var n := roundi(w / 0.13)
			for k in n:
				var frames := []
				for j in 3:
					frames.append([_pt(f, (k + j / 2.0) * w / n - w / 2.0, -0.02 if j == 1 else 0.0, 0.0), f.n, Vector3.UP])
				var line := PackedVector2Array([Vector2(0.835, h.call(0.84) - 0.12), Vector2(0.845, h.call(0.84) - 0.12), Vector2(0.86, h.call(0.84) + 0.004)])
				for j in 5:
					line.append(Vector2(0.84 - j * 0.21, h.call(0.84 - j * 0.21) + 0.018))
				for j in 5:
					line.append(Vector2(j * 0.21, h.call(j * 0.21) + 0.004))
				line.append(line[0])
				_sweep(bx, frames, line, dye if k % 2 == 0 else Color(0.8, 0.73, 0.6), Boxes.CLOTH, false, k == 0 or k == n - 1)
		2:   # three rows of shingles
			var line := PackedVector2Array([Vector2(0.0, h.call(0.0) - 0.005), Vector2(0.42, h.call(0.42) - 0.005), Vector2(0.86, h.call(0.86) - 0.01)])
			var vs := PackedFloat32Array([0.5, 0.5, 0.5, 0.5])
			for j in 4:
				var o0 := 0.86 - j * 0.215
				line.append(Vector2(o0 + 0.012, h.call(o0) + 0.03))
				line.append(Vector2(maxf(o0 - 0.215, 0.0), h.call(maxf(o0 - 0.215, 0.0)) + 0.012))
				vs.append_array([2.0 + j, 2.05 + j, 2.0 + j, 2.98 + j])
			_sweep(bx, [[_pt(f, -w / 2.0, 0, 0), f.n, Vector3.UP], [_pt(f, w / 2.0, 0, 0), f.n, Vector3.UP]], line, Boxes.dark(Level.ROOF, 1.1), Boxes.SHINGLES, false, true, vs)


## A chimney of brick (adobe houses: plaster, with a clay pot), or a stovepipe with a hat.
static func _chimney(bx: Boxes, p: Vector3, st: Dictionary) -> void:
	if st.kind == MUD:
		bx.add_loft(Boxes.loft([[p.x, p.y - 0.02, p.z, 0.56, 0.56], [p.x, p.y + 0.12, p.z, 0.49, 0.49], [p.x, p.y + 0.72, p.z, 0.42, 0.42], [p.x, p.y + 0.8, p.z, 0.5, 0.5],
			[p.x, p.y + 0.9, p.z, 0.48, 0.48], [p.x, p.y + 0.94, p.z, 0.4, 0.4]], Boxes.dark(st.col, 0.92), Boxes.PLASTER, 4.0, 12))
		_turn(bx, p, [[0.9, 0.11], [1.0, 0.13], [1.12, 0.1], [1.15, 0.12]], Color(0.62, 0.33, 0.2), Boxes.PLASTER, 10)
	elif st.brick or st.kind == LOGS:
		var line := func(r: float) -> PackedVector2Array:   # a square outline, its outside to the right
			return PackedVector2Array([Vector2(-r, -r), Vector2(r, -r), Vector2(r, r), Vector2(-r, r), Vector2(-r, -r)])
		var col: Color = BRICK if st.brick else Color(0.52, 0.45, 0.39)
		for q in [[-0.02, 0.84, 0.21], [0.84, 0.91, 0.24], [0.91, 0.99, 0.275]]:
			_sweep(bx, [[p + Vector3.UP * q[0], Vector3.RIGHT, Vector3.BACK], [p + Vector3.UP * q[1], Vector3.RIGHT, Vector3.BACK]], line.call(q[2]), col, Boxes.PLASTER, false, true,
				PackedFloat32Array([2, 2, 2, 2, 2, 2, 2, 2]))
		_bar(bx, p + Vector3.UP * 0.98, p + Vector3.UP * 1.15, 0.1, 0.085, Color(0.55, 0.3, 0.2), Boxes.PLASTER, 9, 0)
		_bar(bx, p + Vector3.UP * 0.99, p + Vector3.UP * 1.14, 0.08, 0.07, Color(0.08, 0.07, 0.06), Boxes.PLAIN, 9, 2)
	else:
		_pipe_top(bx, p, 1.1, 0.065)


## A stovepipe standing on the roof at p, h high.
static func _pipe_top(bx: Boxes, p: Vector3, h: float, r: float) -> void:
	_bar(bx, p + Vector3.UP * 0.03, p + Vector3.UP * 0.1, r * 2.2, r * 1.3, Boxes.dark(IRON, 0.9), Boxes.METAL, 9)   # flashing
	_bar(bx, p, p + Vector3.UP * h, r, r, IRON, Boxes.METAL, 9)
	_bar(bx, p + Vector3.UP * h * 0.5, p + Vector3.UP * (h * 0.5 + 0.05), r + 0.01, r + 0.01, Boxes.dark(IRON, 0.8), Boxes.METAL, 9)
	_turn(bx, p, [[h + 0.05, r * 2.1], [h + 0.07, r * 2.0], [h + 0.15, r * 0.4]], Color(0.3, 0.24, 0.2), Boxes.METAL, 9)
	for k in 3:
		var d := Vector3(cos(k * TAU / 3.0), 0, sin(k * TAU / 3.0)) * r * 0.9
		_bar(bx, p + d + Vector3.UP * (h - 0.03), p + d + Vector3.UP * (h + 0.07), 0.007, 0.007, IRON, Boxes.METAL, 4, 0)


# --------------------------------------------------------------------------------------- lettering

## Letters as pen strokes on a grid 4 wide and 6 high: each word of digits is one stroke, x y x y ...
const PEN := {"A": "002640 1232", "B": "0006364544330300 3342413000", "C": "4536160501103041", "D": "00062644422000", "E": "46060040 0333", "F": "460600 0333",
	"G": "453616050110304143 4323", "H": "0006 4046 0343", "I": "2026", "K": "0006 460340", "L": "060040", "M": "0006234640", "N": "00064046", "O": "100105163645413010",
	"P": "00063645443303", "R": "00063645443303 2340", "S": "453616050413334241301001", "T": "0646 2620", "U": "060110304146", "V": "062046", "Y": "0623 4623 2320"}


static func _ink(board: Color) -> Color:
	return Color(0.17, 0.12, 0.09) if board.get_luminance() > 0.42 else Color(0.86, 0.77, 0.56)


## Painted letters on a flat face f, their middle at (u, y), standing o proud of it, at most w wide and h high.
static func _text(bx: Boxes, f: Dictionary, word: String, u: float, y: float, o: float, w: float, h: float, col: Color) -> void:
	var step := minf(w / (word.length() * 5.4 - 1.4), h / 6.0)
	var x0 := u - step * (word.length() * 5.4 - 1.4) / 2.0
	var pen := step * 0.5
	var to := _tile(bx, f.c)
	var uv := Vector2(0.5, 0.5)
	for i in word.length():
		for stroke in String(PEN.get(word[i], "")).split(" ", false):
			var pts := PackedVector2Array()
			for k in range(0, stroke.length(), 2):
				pts.append(Vector2(x0 + (i * 5.4 + int(stroke[k])) * step, y + (int(stroke[k + 1]) - 3.0) * minf(h / 6.0, step * 1.5)))
			for k in pts.size() - 1:
				var d := (pts[k + 1] - pts[k]).normalized()
				var side := Vector2(-d.y, d.x) * pen * (1.0 if absf(d.y) > 0.3 else 0.72)   # (upright strokes are the fat ones)
				var a := pts[k] - d * pen * 0.6
				var b := pts[k + 1] + d * pen * 0.6
				to.add_quad(_pt(f, a.x - side.x, a.y - side.y, o), _pt(f, b.x - side.x, b.y - side.y, o), _pt(f, b.x + side.x, b.y + side.y, o), _pt(f, a.x + side.x, a.y + side.y, o), f.n, col, uv)
	if to != bx:
		to.lift = 0.0


# --------------------------------------------------------------------------------------- false fronts

## Does the dice roll in _false_fronts give this building a false front (if it has a side for one)?
static func _gets_false_front(b: Dictionary, wood: bool) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(b.rng_seed) + 17
	return rng.randf() <= (0.75 if wood else 0.3)


## False fronts: the tall flat facade of a western shop, on the street side, with a signboard.
static func _false_fronts(lv: Level, bx: Boxes, comps: Array, looks: Dictionary) -> void:
	for b: Dictionary in comps:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(b.rng_seed) + 17
		var lk: Array = looks[b.cells[0]]
		var wood: bool = lk[0] == Boxes.SIDING
		if rng.randf() > (0.75 if wood else 0.3):
			continue
		var best := -1
		var best_n := 1
		for s in 4:
			var cnt := 0
			for c: Vector2i in b.cells:
				var nb: Vector2i = c + DIRS[s]
				if not _is_bld(lv, nb) and b.reach.has(nb):
					cnt += 1
			if b.has("outer") and b.outer.side == s:
				continue   # (the stairs come up there)
			if cnt > best_n:
				best_n = cnt
				best = s
		if best < 0:
			continue
		var side: Array = []
		var by_tower := false   # (the tower's platform overhangs: a facade beside it could share its planes)
		for c: Vector2i in b.cells:
			var nb: Vector2i = c + DIRS[best]
			if not _is_bld(lv, nb) and not lv.is_rock(nb.x, nb.y):
				side.append(c)
			for dj in range(-2, 3):
				for di in range(-2, 3):
					by_tower = by_tower or lv.ch(c.x + di, c.y + dj) == "T"
		if by_tower:
			continue
		side.sort_custom(func(a: Vector2i, c: Vector2i) -> bool: return a.x + a.y < c.x + c.y)
		var hp := rng.randf_range(0.8, 1.3)
		var mid := (side.size() - 1) / 2.0
		var gaps := false
		for k in side.size():
			var f := _face(side[k], best)
			var h: float = hp + (0.35 if absf(k - mid) < 0.6 else 0.0)
			var pos: Vector3 = f.c + Vector3.UP * (3.07 + h / 2.0) - f.n * 0.09
			var t: Vector3 = f.t
			var n: Vector3 = f.n
			_col_box(lv, pos, Vector3(absf(t.x) + absf(n.x) * WALL, h, absf(t.z) + absf(n.z) * WALL))
			gaps = gaps or (k > 0 and (side[k] - side[k - 1]).length_squared() != 1)
		var st: Dictionary = b.st
		var f0 := _face(side[0], best)
		var f1 := _face(side[side.size() - 1], best)
		var f := {"c": (f0.c + f1.c) / 2.0, "t": f0.t, "n": f0.n}
		if gaps:   # (something stands in the middle of this wall: a plain front on each cell)
			for k in side.size():
				_facade(bx, _face(side[k], best), st, 1, hp + (0.35 if absf(k - mid) < 0.6 else 0.0), 0.0)
		else:
			_facade(bx, f, st, side.size(), hp, 0.35)
		if side.size() >= 2:   # signboard across the middle
			var w := side.size() * 0.75
			var y := 3.0 + hp * 0.5 + 0.04
			var board: Color = SIGNS[rng.randi() % SIGNS.size()]
			_fb(bx, f, 0, y, 0.035, w, 0.5, 0.05, board, Boxes.OLDWOOD)
			var frames := []
			for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
				frames.append([_pt(f, q.x * w / 2.0, y + q.y * 0.25, 0.0), (f.t as Vector3) * q.x + Vector3.UP * q.y, f.n])
			_sweep(bx, frames, PackedVector2Array([Vector2(0.035, 0.02), Vector2(0.02, 0.092), Vector2(-0.025, 0.085), Vector2(-0.03, 0.05)]), st.trim)
			var words: Array = ["NO GUNS", "PAY TOLL", "KEEP OUT"] if st.gate else WORDS
			var word: String = words[int(st.g.randi()) % words.size()]
			while word.length() > side.size() * 3:
				word = words[int(st.g.randi()) % words.size()] if not st.gate else "TOLL"
			_text(bx, f, word, 0.0, y, 0.071, w - 0.24, 0.28, _ink(board))


## The tall front itself, n cells wide about f.c: hp high (over 3.07 m), `more` higher in the middle, with a cornice along the top.
static func _facade(bx: Boxes, f: Dictionary, st: Dictionary, n: int, hp: float, more: float) -> void:
	var e := n / 2.0 - 0.01
	var half := minf(0.54 if n % 2 == 1 else 1.04, e - 0.02)   # half the raised part
	if more > 0.0 and n / 2.0 - half < 0.1:   # (two cells wide: all of it is raised)
		hp += more
		more = 0.16
		half = 0.48
	var y0 := 3.07 + hp
	var y1 := y0 + more
	var top := PackedVector2Array([Vector2(-e, y0)])
	var shape: int = st.front if more > 0.0 else 9
	match shape:
		0:   # stepped
			top.append_array([Vector2(-half, y0), Vector2(-half, y1), Vector2(half, y1), Vector2(half, y0)])
		1:   # an arch between two shoulders
			var a := minf(half + 0.42, e - 0.02)
			for k in 11:
				var x := cos(PI * (1.0 - k / 10.0))
				top.append(Vector2(x * a, y0 + (more + 0.12) * sqrt(maxf(0.0, 1.0 - x * x))))
		2:
			if st.kind == MUD:   # the bell curve of a mission
				var a := minf(half + 0.35, e - 0.02)
				for k in 13:
					var x := k / 6.0 - 1.0
					top.append(Vector2(x * a, y0 + (more + 0.15) * (0.5 + 0.5 * cos(x * PI))))
			else:   # a low gable
				top[0].y = y0 - 0.02
				top.append(Vector2(0.0, y0 + more * e / maxf(0.2, e - half) + 0.02 if e - half > 0.3 else y1 + 0.2))
	top.append(Vector2(e, top[0].y))
	if shape == 2 and st.kind != MUD:   # (never higher than half a metre over the shoulders)
		top[1].y = minf(top[1].y, y0 + 0.75)
	var low := PackedVector2Array()
	for v in top:
		low.append(Vector2(v.x, 2.98))
	var m: int = [Boxes.SIDING + 10, Boxes.SIDING + 10, Boxes.PLANKS, Boxes.PLASTER][st.kind]
	_slab(bx, top, low, f, 0.012, WALL, st.col, m)
	# the cornice (plaster: a soft rounded edge) follows the outline
	var frames := []
	for i in top.size():
		var d0 := (top[i] - top[maxi(i - 1, 0)]).normalized()
		var d1 := (top[mini(i + 1, top.size() - 1)] - top[i]).normalized()
		if d0 == Vector2.ZERO: d0 = d1
		if d1 == Vector2.ZERO: d1 = d0
		var n0 := Vector2(-d0.y, d0.x)
		var n1 := Vector2(-d1.y, d1.x)
		var mi := (n0 + n1) / maxf(0.5, 1.0 + n0.dot(n1))
		frames.append([_pt(f, top[i].x, top[i].y, 0.0), f.n, (f.t as Vector3) * mi.x + Vector3.UP * mi.y])
	if st.kind == MUD:
		_sweep(bx, frames, PackedVector2Array([Vector2(-0.2, -0.08), Vector2(-0.1, -0.08), Vector2(0.0, -0.08), Vector2(0.06, -0.03), Vector2(0.06, 0.03), Vector2(0.0, 0.075), Vector2(-0.18, 0.075),
			Vector2(-0.24, 0.03), Vector2(-0.24, -0.03), Vector2(-0.2, -0.08)]), Boxes.dark(st.col, 0.95), Boxes.PLASTER, true, true)
	else:
		_sweep(bx, frames, PackedVector2Array([Vector2(-0.2, -0.06), Vector2(0.03, -0.06), Vector2(0.045, -0.01), Vector2(0.09, 0.03), Vector2(0.095, 0.075), Vector2(-0.23, 0.08), Vector2(-0.23, 0.0), Vector2(-0.2, -0.06)]),
			st.trim, Boxes.OLDWOOD, false, true)
		var lo := 3.12 if absf((f.n as Vector3).z) > 0.5 else 3.135   # (boards of two fronts meeting at a corner)
		for u: float in [-e + 0.05, e - 0.05]:   # a board down each edge
			_fb(bx, f, u, (lo + y0 - 0.05) / 2.0, 0.018, 0.1, y0 - 0.05 - lo, 0.05, st.trim, Boxes.OLDWOOD)
	for u: float in ([-e * 0.6, e * 0.6] if n > 1 else [0.0]):   # props behind it
		_bar(bx, _pt(f, u, 3.05, -0.75), _pt(f, u, 3.07 + hp * 0.72, -0.17), 0.035, 0.03, Boxes.dark(TRIM, 1.2), Boxes.OLDWOOD, 6, 0)


# ------------------------------------------------------------------------------- enterable houses

static func _hollow(lv: Level, bx: Boxes, glow: Boxes, b: Dictionary, lk: Array, rng: RandomNumberGenerator, openings: Dictionary) -> void:
	var r: Rect2i = b.rect
	var x0 := float(r.position.x)
	var z0 := float(r.position.y)
	var W := float(r.size.x)
	var D := float(r.size.y)
	var st: Dictionary = b.st
	var g: RandomNumberGenerator = st.g
	var wall_m: int = [Boxes.SIDING + 10, Boxes.SIDING + 10, Boxes.PLANKS, Boxes.PLASTER][st.kind]
	var col: Color = st.col
	# an adobe house's free corners are rounded: the walls along x are drawn shorter, with a bend in the gap
	var ends := [[0.0, 0.0], [0.0, 0.0]]
	if st.kind == MUD:
		for run: Dictionary in _runs(lv, b):
			if run.s < 2:
				for q in [[run.m0, 0], [run.m1, 1]]:
					if q[0]:
						ends[run.s][q[1]] = ROUND - 0.012   # (a sliver under the bend: not in the plane of the side wall's face)
						var o: Vector3 = run.p + run.t * (ROUND if q[1] == 0 else run.len - ROUND) - run.n * ROUND
						var frames := []
						for k in 5:
							var d: Vector3 = run.n * cos(k * PI / 8.0) + (run.n1 if q[1] else run.n0) * sin(k * PI / 8.0)
							frames.append([o + d * ROUND, d, Vector3.UP])
						_sweep(bx, frames, PackedVector2Array([Vector2.ZERO, Vector2(0, WALL_H)]), col, Boxes.PLASTER, true)
	# walls with their openings
	var ops := [[], [], [], []]
	for key: Vector3i in openings:
		var c := Vector2i(key.x, key.y)
		var s := key.z
		var uc := ((c.x - x0 + 0.5) if s < 2 else (c.y - z0 + 0.5 - WALL)) + _shift(r, c, s, openings[key] == "door")
		if openings[key] == "door":
			var hw := _door_w(r, c, s) / 2.0
			ops[s].append([uc - hw, uc + hw, 0.0, 2.15])
		else:
			ops[s].append([uc - 0.31, uc + 0.31, 0.95, 1.75])
			_panes(lv, _sface(c, s, _shift(r, c, s, false)))
			_bars(bx, _sface(c, s, _shift(r, c, s, false)), st.trim)
	bx.sharp = true   # (the pieces of a wall must meet without a groove)
	_wall(lv, bx, Vector3(x0, 0, z0 + WALL / 2), Vector3.RIGHT, W, ops[0], col, wall_m, ends[0])
	_wall(lv, bx, Vector3(x0, 0, z0 + D - WALL / 2), Vector3.RIGHT, W, ops[1], col, wall_m, ends[1])
	_wall(lv, bx, Vector3(x0 + WALL / 2, 0, z0 + WALL), Vector3.BACK, D - 2 * WALL, ops[2], col, wall_m)
	_wall(lv, bx, Vector3(x0 + W - WALL / 2, 0, z0 + WALL), Vector3.BACK, D - 2 * WALL, ops[3], col, wall_m)
	bx.sharp = false
	# the door stands open, swung in against the wall
	var dc: Vector2i = b.door[0]
	var ds: int = b.door[1]
	var dsh := _shift(r, dc, ds, true)
	var df := _sface(dc, ds, dsh)
	var dw := _door_w(r, dc, ds)
	# hinged on the side away from a corner (swung open there it would lie against the side wall)
	var hinge := -1.0
	if dsh != 0.0:
		hinge = signf(dsh * (df.t as Vector3).dot(Vector3.RIGHT if ds < 2 else Vector3.BACK))
	_door_leaf(bx, df, hinge * (dw / 2.0 - 0.03), -WALL - dw / 2.0 + 0.02, dw - 0.1, st, _hue(g, [DOOR_C, Color(0.42, 0.2, 0.14), Color(0.3, 0.36, 0.3), Color(0.5, 0.37, 0.23)][g.randi() % 4], 0.08))
	# floor boards
	bx.add(Vector3(x0 + W / 2, 0.015, z0 + D / 2), Vector3(W - 2 * WALL, 0.03, D - 2 * WALL), Color(0.48, 0.33, 0.2), Boxes.PLANKS)
	# roof: plank ceiling + shingles, with a hatch over the stairs
	var hole := Rect2()
	if b.stairs >= 0:
		hole = _stairs(lv, bx, b, rng)
	for pc in _rect_minus(Rect2(x0, z0, W, D), hole):
		var rc: Rect2 = pc
		var ctr := Vector3(rc.position.x + rc.size.x / 2, 2.925, rc.position.y + rc.size.y / 2)
		bx.sharp = true
		bx.add(ctr, Vector3(rc.size.x, 0.15, rc.size.y), Color(0.42, 0.29, 0.18), Boxes.PLANKS)
		# (adobe: beaten earth)
		bx.add(ctr + Vector3(0, 0.105, 0), Vector3(rc.size.x, 0.06, rc.size.y), Level.ROOF if st.wood else Boxes.dark(col, 0.8), Boxes.SHINGLES if st.wood else Boxes.PLASTER)
		bx.sharp = false
		_col_box(lv, ctr, Vector3(rc.size.x, 0.15, rc.size.y))
		lv.occluder(ctr, Vector3(rc.size.x, 0.15, rc.size.y))
	for k in range(1, int(W)):   # ceiling beams: round logs
		if hole.size.x > 0 and float(k) + x0 > hole.position.x and float(k) + x0 < hole.end.x:
			continue
		_bar(bx, Vector3(x0 + k, 2.775, z0 + WALL), Vector3(x0 + k, 2.775, z0 + D - WALL), 0.072, 0.068, _hue(g, Color(0.38, 0.26, 0.16), 0.1), Boxes.OLDWOOD, 8, 0)
	# lamp and light
	var lamp := Vector3(x0 + W / 2, 2.25, z0 + D / 2)
	if b.stairs >= 0 and hole.has_point(Vector2(lamp.x, lamp.z)):
		lamp.x = x0 + W / 2 + (0.8 if hole.get_center().x < lamp.x else -0.8)
	_lamp(bx, glow, lamp)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.42)
	light.light_energy = 1.1
	light.omni_range = maxf(W, D) * 0.9 + 1.0
	light.distance_fade_enabled = true   # far off, a lamp's light is not worth drawing (its glow still shows)
	light.distance_fade_begin = 40.0
	light.distance_fade_length = 8.0
	light.position = lamp + Vector3.DOWN * 0.2
	lv.add_child(light)
	_furnish(lv, bx, glow, b, rng, openings, hole)
	if b.has("outer"):
		_outer_stairs(lv, bx, b)
		_roof_cover(lv, bx, b, rng, Rect2(Vector2(b.outer.top), Vector2.ONE))


## The open flight up an outside wall: a landing level with the roof on posts, treads between two stringers, a handrail,
## and a smooth ramp to walk on. In the frame of the landing's wall face: u down the flight, o out from the wall.
static func _outer_stairs(lv: Level, bx: Boxes, b: Dictionary) -> void:
	const H := 3.0
	const IN := 0.11      # the treads' inner and outer ends
	const OUT := 0.9      # (clear of what sticks out of a house across a lane)
	var o: Dictionary = b.outer
	var g := RandomNumberGenerator.new()
	g.seed = int(b.rng_seed) + 91
	var f := _face(o.top, o.side)
	var down := Vector3(o.dir.x, 0, o.dir.y)
	var sg := signf((f.t as Vector3).dot(down))
	var wood: Color = [Color(0.5, 0.35, 0.22), Color(0.44, 0.33, 0.24), Color(0.56, 0.41, 0.27)][g.randi() % 3]
	var dark := Boxes.dark(wood, 0.72)
	var cut := Color(0.62, 0.47, 0.31)
	var mid := (IN + OUT) / 2.0
	var line := func(u: float) -> float: return H * (1.0 - (u - 0.5) / OUT_RUN)   # height of the ramp at u
	# the landing
	for k in 5:
		_fb(bx, f, sg * (-0.4 + k * 0.198), 3.022 + k % 2 * 0.006, 0.465 + 0.006 * (k % 3), 0.19, 0.05, 0.9, _hue(g, wood, 0.1), Boxes.OLDWOOD)
	for u: float in [-0.44, 0.4]:
		_fb(bx, f, sg * u, 2.86, 0.44, 0.075, 0.27, 0.85, dark, Boxes.OLDWOOD)
	_fb(bx, f, sg * -0.02, 2.87, 0.83, 0.76, 0.2, 0.06, dark, Boxes.OLDWOOD)
	_col_box(lv, _pt(f, 0.0, H - 0.075, 0.5), (Vector3(1.0, 0.15, 1.0)))
	# the treads
	const N := 15
	var tread := OUT_RUN / N
	for k in range(1, N):
		_fb(bx, f, sg * (0.5 + tread * (k - 0.5)), H * (N - k) / N + 0.012, mid + g.randf_range(-0.008, 0.008), tread + 0.035, 0.05, OUT - IN, _hue(g, wood, 0.11), Boxes.OLDWOOD)
	# stringers: a board on edge down either side
	var ang := atan2(H, OUT_RUN)
	var ln := sqrt(H * H + OUT_RUN * OUT_RUN)
	for q: Array in [[IN + 0.035, 0.0], [OUT - 0.035, 0.004]]:
		_ft(bx, f, Vector3(sg * (0.5 + OUT_RUN / 2.0 - 0.06), H / 2.0 - 0.17, q[0]), Vector3(ln - 0.16, 0.22 + q[1], 0.055), Vector3(0, 0, -sg * ang), dark, Boxes.OLDWOOD, true)
	# the ramp: its top runs from the landing's edge down into the ground
	var a := _pt(f, sg * 0.5, H, 0.5)
	var x := (down * OUT_RUN + Vector3.DOWN * H).normalized()
	var z: Vector3 = f.n
	if z.cross(x).y < 0.0:
		z = -z
	var basis := Basis(x, z.cross(x), z)
	_col_box(lv, a + x * (ln + 0.12) / 2.0 - basis.y * 0.08, Vector3(ln + 0.12, 0.16, 1.0), basis)
	# posts from the ground up to the handrail: [u, where the rail meets it]
	var rail := 0.88
	for q: Array in [[-0.44, H, true], [0.44, H, true], [1.75, line.call(1.75), true], [3.0, line.call(3.0), true], [4.2, line.call(4.2), false]]:
		var top: float = q[1] + rail + 0.05
		_bar(bx, _pt(f, sg * q[0], -0.12, OUT + 0.0), _pt(f, sg * q[0], top, OUT), 0.058, 0.046, _hue(g, dark, 0.1), Boxes.OLDWOOD, 8, 2, cut)
		_col_box(lv, _pt(f, sg * q[0], top / 2.0, OUT), Vector3(0.1, top, 0.1))
	for u: float in [-0.44, 0.44]:   # and two against the wall, under the landing
		_bar(bx, _pt(f, sg * u, -0.12, 0.2), _pt(f, sg * u, 2.76, 0.2), 0.055, 0.05, _hue(g, dark, 0.1), Boxes.OLDWOOD, 8, 0)
	for q: Array in [[0.3, 2.65, -0.44, 0.44], [2.65, 0.3, -0.44, 0.44]]:   # braced crosswise
		_bar(bx, _pt(f, sg * q[2], q[0], OUT + (0.045 if q[0] < 1.0 else -0.045)), _pt(f, sg * q[3], q[1], OUT + (0.045 if q[0] < 1.0 else -0.045)), 0.03, 0.028, dark, Boxes.OLDWOOD, 6, 3, cut)
	# the handrail and a rail halfway, along the landing's far end, its front and down the flight
	for y: float in [rail, 0.44]:
		var r := 0.042 if y == rail else 0.03
		var c0 := _pt(f, sg * -0.44, H + y, OUT)
		var c1 := _pt(f, sg * 0.44, H + y, OUT)
		var c2 := _pt(f, sg * 4.26, float(line.call(4.26)) + y, OUT)
		_bar(bx, _pt(f, sg * -0.44, H + y + 0.012, 0.08), c0 + Vector3.UP * 0.012, r, r, wood, Boxes.OLDWOOD, 8, 3, cut)
		_bar(bx, c0 - down * 0.05, c1 + down * 0.03, r, r, wood, Boxes.OLDWOOD, 8, 3, cut)
		_bar(bx, c1, c2, r, r * 0.92, wood, Boxes.OLDWOOD, 8, 3, cut)
		_col_box(lv, (c0 + c1) / 2.0, Vector3(0.94 if o.side < 2 else 0.07, 0.07, 0.07 if o.side < 2 else 0.94))
		var e := _pt(f, sg * -0.44, H + y, 0.52)
		_col_box(lv, e, Vector3(0.07 if o.side < 2 else 0.88, 0.07, 0.88 if o.side < 2 else 0.07))
		_col_box(lv, (c1 + c2) / 2.0, Vector3((c2 - c1).length(), 0.07, 0.07), basis)
	_bar(bx, _pt(f, sg * -0.44, 3.0, 0.08), _pt(f, sg * -0.44, 3.0 + rail + 0.05, 0.08), 0.046, 0.042, dark, Boxes.OLDWOOD, 8, 2, cut)
	b["outer_ramp"] = [_pt(f, sg * (0.5 + OUT_RUN), 0.0, 0.5), a]


## A hanging oil lamp: tin shade, glass, brass bowl.
static func _lamp(bx: Boxes, glow: Boxes, p: Vector3) -> void:
	_bar(bx, p + Vector3.UP * 0.2, p + Vector3.UP * 0.6, 0.008, 0.008, IRON, Boxes.METAL, 4, 0)
	_turn(bx, p, [[0.1, 0.2], [0.115, 0.2], [0.17, 0.09], [0.22, 0.035]], Color(0.24, 0.3, 0.26), Boxes.METAL, 12)
	_turn(glow, p, [[-0.09, 0.035], [-0.04, 0.062], [0.03, 0.055], [0.1, 0.035]], LIT, 0, 10)
	_turn(bx, p, [[-0.2, 0.03], [-0.18, 0.07], [-0.13, 0.075], [-0.085, 0.036]], Color(0.68, 0.5, 0.24), Boxes.BRASS, 10)
	for sd in [-1.0, 1.0]:
		_bar(bx, p + Vector3(sd * 0.075, -0.14, 0), p + Vector3(sd * 0.09, 0.13, 0), 0.006, 0.006, IRON, Boxes.METAL, 4, 0)


## A straight wall from a (wall centre line at the ground) along t, with openings [u0, u1, y0, y1].
## ends: how much of it is left undrawn at either end (it is still there to bump into).
static func _wall(lv: Level, bx: Boxes, a: Vector3, t: Vector3, length: float, ops: Array, col: Color, m: int, ends := [0.0, 0.0]) -> void:
	ops.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var u := 0.0
	var pieces := []
	for o: Array in ops:
		var u0 := maxf(float(o[0]), u)
		var u1 := minf(float(o[1]), length)
		if u0 > u + 0.001:
			pieces.append([u, u0, 0.0, WALL_H])
		if o[2] > 0.0:
			pieces.append([u0, u1, 0.0, o[2]])
		pieces.append([u0, u1, o[3], WALL_H])
		u = u1
	if u < length - 0.001:
		pieces.append([u, length, 0.0, WALL_H])
	for p: Array in pieces:
		var su: float = p[1] - p[0]
		var sy: float = p[3] - p[2]
		if su <= 0.001 or sy <= 0.001:
			continue
		var ctr: Vector3 = a + t * ((p[0] + p[1]) / 2.0) + Vector3.UP * ((p[2] + p[3]) / 2.0)
		var size := Vector3(absf(t.x) * su + absf(t.z) * WALL, sy, absf(t.z) * su + absf(t.x) * WALL)
		var v0 := maxf(p[0], ends[0])
		var v1 := minf(p[1], length - ends[1])
		if v1 - v0 > 0.001:
			bx.add(a + t * ((v0 + v1) / 2.0) + Vector3.UP * ((p[2] + p[3]) / 2.0), Vector3(absf(t.x) * (v1 - v0) + absf(t.z) * WALL, sy, absf(t.z) * (v1 - v0) + absf(t.x) * WALL), col, m)
		if p[2] == 0.0 and p[3] == WALL_H and v1 - v0 > 0.3:   # a whole wall piece hides what is behind it
			lv.occluder(a + t * ((v0 + v1) / 2.0) + Vector3.UP * (WALL_H / 2.0), Vector3(absf(t.x) * (v1 - v0) + absf(t.z) * WALL, sy, absf(t.z) * (v1 - v0) + absf(t.x) * WALL))
		_col_box(lv, ctr, size)


## Four glass panes in a window opening, set in the middle of the wall, with the glazing bars.
static func _panes(lv: Level, f: Dictionary) -> void:
	var t: Vector3 = f.t
	var n: Vector3 = f.n
	var basis := Basis(t, Vector3.UP, n)
	for pu in [-0.1625, 0.1625]:
		for py in [1.1475, 1.5525]:
			var g := Glass.new()
			g.setup(Vector2(0.295, 0.385))
			lv.add_child(g)
			g.global_transform = Transform3D(basis, f.c - n * (WALL / 2) + t * pu + Vector3.UP * py)


static func _bars(bx: Boxes, f: Dictionary, trim: Color) -> void:
	_fs(bx, f, 0, 1.35, -0.1, 0.64, 0.03, 0.05, trim)
	_fs(bx, f, 0, 1.35, -0.1, 0.03, 0.82, 0.065, trim)


const STAND := 0.85    # floor between the end wall and the first step (a person is 0.6 across)

## Stairs along one long wall up to a hatch; returns the hatch rectangle (x, z).
static func _stairs(lv: Level, bx: Boxes, b: Dictionary, rng: RandomNumberGenerator) -> Rect2:
	var r: Rect2i = b.rect
	var s: int = b.stairs
	var along_x := s < 2
	var a0 := float(r.position.x if along_x else r.position.y) + WALL
	var a1 := float(r.end.x if along_x else r.end.y) - WALL
	var run := a1 - a0
	# lateral: the strip next to the stairs' wall
	var l0: float
	if s == 0: l0 = r.position.y + WALL
	elif s == 1: l0 = r.end.y - WALL - 0.95
	elif s == 2: l0 = r.position.x + WALL
	else: l0 = r.end.x - WALL - 0.95
	var lc := l0 + 0.475
	var up := rng.randf() < 0.5   # which end is the top
	# at the top a landing against the end wall, level with the roof, so you walk off sideways without a hop; before the
	# first step there is floor to walk on (STAND or more)
	var land := clampf(run - STAND - 3.4, 0.35, 0.6)
	var end := a1 if up else a0
	run = minf(run - STAND - land, 4.0)
	if up:
		a1 -= land
		a0 = a1 - run
	else:
		a0 += land
		a1 = a0 + run
	var steps := int(ceil(3.0 / 0.2))
	var wood := Color(0.42, 0.28, 0.17)
	for k in steps:
		var top := (k + 1) * 3.0 / steps
		var s0 := a0 + run * k / steps
		var s1 := a0 + run * (k + 1) / steps
		if not up:
			var m0 := a1 - (s1 - a0)
			s1 = a1 - (s0 - a0)
			s0 = m0
		var cm := (s0 + s1) / 2.0
		var pos := Vector3(cm, top - 0.04, lc) if along_x else Vector3(lc, top - 0.04, cm)
		var size := Vector3(s1 - s0 + 0.02, 0.08, 0.95) if along_x else Vector3(0.95, 0.08, s1 - s0 + 0.02)
		bx.add(pos, size, Boxes.jit(wood, 0.07), Boxes.OLDWOOD)   # tread
		var rise := Vector3(pos.x, (top - 0.08) / 2.0, pos.z)
		var seg := s1 - s0
		bx.sharp = true
		bx.add(rise, Vector3(seg, top - 0.08, 0.93) if along_x else Vector3(0.93, top - 0.08, seg), Boxes.dark(wood, 0.62), Boxes.PLANKS)
		bx.sharp = false
	var lm := (end + (a1 if up else a0)) / 2.0
	bx.add(Vector3(lm, 2.973, lc) if along_x else Vector3(lc, 2.973, lm), Vector3(land, 0.08, 0.94) if along_x else Vector3(0.94, 0.08, land), Boxes.jit(wood, 0.07), Boxes.OLDWOOD)
	bx.sharp = true
	bx.add(Vector3(lm, 1.465, lc) if along_x else Vector3(lc, 1.465, lm), Vector3(land, 2.93, 0.92) if along_x else Vector3(0.92, 2.93, land), Boxes.dark(wood, 0.62), Boxes.PLANKS)
	bx.sharp = false
	_col_box(lv, Vector3(lm, 2.88, lc) if along_x else Vector3(lc, 2.88, lm), Vector3(land, 0.24, 0.95) if along_x else Vector3(0.95, 0.24, land))
	# a handrail on the open side, from a third of the way up
	var inn := Vector3(-DIRS[s].x, 0, -DIRS[s].y)
	var rail := []
	for q: float in [0.36, 0.56, 0.76, 0.97]:
		var at := a0 + run * q if up else a1 - run * q
		var foot := (Vector3(at, 0, lc) if along_x else Vector3(lc, 0, at)) + inn * 0.43 + Vector3.UP * q * 3.0
		_bar(bx, foot - Vector3.UP * 0.02, foot + Vector3.UP * 0.84, 0.03, 0.024, Boxes.dark(wood, 0.85), Boxes.OLDWOOD, 7, 0)
		rail.append(foot + Vector3.UP * 0.86)
	var go: Vector3 = (rail[3] - rail[0]).normalized()
	_bar(bx, rail[0] - go * 0.12, rail[3] + go * 0.05, 0.034, 0.034, Boxes.dark(wood, 1.1), Boxes.OLDWOOD, 8)
	# a smooth ramp to walk on from the floor (it runs on a little under it) to the landing
	var len3 := sqrt(run * run + 9.0) + 0.2
	var ang := atan2(3.0, run)
	var mid := (a0 + a1) / 2.0 + (-0.1 if up else 0.1) * cos(ang)
	var c := Vector3(mid, 1.5 - 0.1 * sin(ang), lc) if along_x else Vector3(lc, 1.5 - 0.1 * sin(ang), mid)
	c += Vector3(0.12 * sin(ang) * (1.0 if up else -1.0) if along_x else 0.0, -0.12 * cos(ang), 0.0 if along_x else 0.12 * sin(ang) * (1.0 if up else -1.0))
	var basis: Basis
	if along_x:
		basis = Basis(Vector3.BACK, ang if up else -ang)
		_col_box(lv, c, Vector3(len3, 0.24, 0.95), basis)
	else:
		basis = Basis(Vector3.RIGHT, -ang if up else ang)
		_col_box(lv, c, Vector3(0.95, 0.24, len3), basis)
	var lo := a0 if up else a1
	var hi := a1 if up else a0
	b["ramp"] = [Vector3(lo, 0, lc) if along_x else Vector3(lc, 0, lo), Vector3(hi, 3.0, lc) if along_x else Vector3(lc, 3.0, hi)]
	# the hatch: open above the upper three quarters of the stairs (room for your head on the way up)
	var h0 := a0 + run * 0.24 if up else end
	var h1 := end if up else a1 - run * 0.24
	if along_x:
		return Rect2(h0, l0, h1 - h0, 0.95)
	return Rect2(l0, h0, 0.95, h1 - h0)


## The parts of rectangle a not covered by hole (up to four).
static func _rect_minus(a: Rect2, hole: Rect2) -> Array:
	if hole.size.x <= 0.0:
		return [a]
	var out := []
	if hole.position.y > a.position.y:
		out.append(Rect2(a.position.x, a.position.y, a.size.x, hole.position.y - a.position.y))
	if hole.end.y < a.end.y:
		out.append(Rect2(a.position.x, hole.end.y, a.size.x, a.end.y - hole.end.y))
	if hole.position.x > a.position.x:
		out.append(Rect2(a.position.x, hole.position.y, hole.position.x - a.position.x, hole.size.y))
	if hole.end.x < a.end.x:
		out.append(Rect2(hole.end.x, hole.position.y, a.end.x - hole.end.x, hole.size.y))
	return out


## The cells beside the floor before the first step, where you come round onto the stairs (empty without stairs).
static func stairs_foot(b: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if int(b.get("stairs", -1)) < 0 or not b.has("ramp"):
		return out
	var r: Rect2i = b.rect
	var lo: Vector3 = b.ramp[0]
	var hi: Vector3 = b.ramp[1]
	var before := lo - (Vector3(hi.x - lo.x, 0, hi.z - lo.z)).normalized() * STAND / 2.0
	var bottom := Vector2i(floori(before.x), floori(before.z))
	bottom = Vector2i(clampi(bottom.x, r.position.x, r.end.x - 1), clampi(bottom.y, r.position.y, r.end.y - 1))
	var inward: Vector2i = -DIRS[b.stairs]
	var dv := hi - lo
	var up := Vector2i(signi(roundi(dv.x)), signi(roundi(dv.z)))   # along the stairs, bottom to top
	for c in [bottom + inward, bottom + up + inward]:
		if r.has_point(c):
			out.append(c)
	return out


## Can you still walk from the door to the foot of the stairs (cell steps, round the stairs and
## everything in `blocked`) if `extra` is filled too? Always true in a house without stairs.
static func way_to_stairs(b: Dictionary, blocked: Dictionary, extra := Vector2i(-99, -99)) -> bool:
	var foot := stairs_foot(b)
	if foot.is_empty():
		return true
	var r: Rect2i = b.rect
	var free := func(c: Vector2i) -> bool:
		return r.has_point(c) and c != extra and not blocked.has(c) and not _on_strip(r, b.stairs, c)
	var start: Vector2i = b.door[0]
	if not free.call(start):
		return false
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		if c in foot:
			return true
		for d: Vector2i in DIRS:
			var n: Vector2i = c + d
			if not seen.has(n) and free.call(n):
				seen[n] = true
				q.append(n)
	return false


## Table and chairs, a cot, a shelf of bottles, a stove: against walls, clear of the door and stairs.
## Nothing ever cuts the way from the door to the foot of the stairs (b.furniture: the cells used).
static func _furnish(lv: Level, bx: Boxes, glow: Boxes, b: Dictionary, rng: RandomNumberGenerator, openings: Dictionary, hole: Rect2) -> void:
	var r: Rect2i = b.rect
	var dc: Vector2i = b.door[0]
	var used := {dc: true}
	var blocked := {}   # cells with furniture standing in them
	b["furniture"] = blocked
	for c: Vector2i in b.cells:
		if b.stairs >= 0 and _on_strip(r, b.stairs, c):
			used[c] = true
	if b.has("outer"):   # (no stovepipe where you step onto the roof)
		used[b.outer.top] = true
	# step inside the door is kept clear too, and where you step onto the stairs
	used[dc - DIRS[b.door[1]]] = true
	for c in stairs_foot(b):
		used[c] = true
	var g: RandomNumberGenerator = b.st.g
	var wood: Color = [Color(0.5, 0.34, 0.2), Color(0.42, 0.27, 0.17), Color(0.58, 0.43, 0.28)][g.randi() % 3]
	# table and two chairs in the middle
	var mid := Vector2i(r.position.x + r.size.x / 2, r.position.y + r.size.y / 2)
	if r.size.x >= 3 and r.size.y >= 3 and not used.has(mid) and way_to_stairs(b, blocked, mid):   # (a small room has no middle)
		used[mid] = true
		blocked[mid] = true
		var p := Vector3(mid.x + 0.5, 0, mid.y + 0.5)
		for k in 3:   # three boards, on a frame and turned legs
			bx.add(p + Vector3(0, 0.76 + k % 2 * 0.004, (k - 1) * 0.202), Vector3(0.95 - k * 0.012, 0.045, 0.198), _hue(g, wood, 0.1), Boxes.OLDWOOD)
		for sd in [-1.0, 1.0]:
			bx.add(p + Vector3(0, 0.69, sd * 0.235), Vector3(0.78, 0.09, 0.03), Boxes.dark(wood, 0.75), Boxes.OLDWOOD)
			bx.add(p + Vector3(sd * 0.395, 0.692, 0), Vector3(0.03, 0.09, 0.44), Boxes.dark(wood, 0.75), Boxes.OLDWOOD)
			for lz in [-0.235, 0.235]:
				_turn(bx, p + Vector3(sd * 0.395, 0, lz), [[0.02, 0.018], [0.1, 0.028], [0.3, 0.034], [0.5, 0.026], [0.56, 0.038], [0.735, 0.038]], Boxes.dark(wood, 0.82), Boxes.OLDWOOD, 7)
		_col_box(lv, p + Vector3(0, 0.39, 0), Vector3(0.95, 0.78, 0.6))
		for sx in [-1.0, 1.0]:
			var cp := p + Vector3(sx * 0.68, 0, rng.randf_range(-0.1, 0.1))
			_chair(bx, cp, sx, _hue(g, wood, 0.12))
		# a bottle and a lamp-glint on the table
		_bottle(bx, p + Vector3(0.2, 0.785, 0.05), 0.24, Color(0.2, 0.35, 0.18))
		_turn(bx, p + Vector3(-0.12, 0.785, -0.1), [[0.0, 0.036], [0.075, 0.042], [0.08, 0.036], [0.02, 0.03]], Color(0.6, 0.58, 0.54), Boxes.METAL, 8)   # a tin mug
	# things against the walls: [what, needs no window behind it]
	var items := ["cot", "shelf", "stove", "barrel"]
	_shuffle(items, rng)
	for it: String in items:
		var spot := []
		for tries in 6:
			spot = _wall_spot(b, used, openings, it != "cot" and it != "barrel", rng)
			if spot.is_empty() or way_to_stairs(b, blocked, spot[0]):
				break
			used[spot[0]] = true   # it would cut the way to the stairs: leave that cell empty
			spot = []
		if spot.is_empty():
			continue
		var c: Vector2i = spot[0]
		var s: int = spot[1]
		used[c] = true
		blocked[c] = true
		var f := _face(c, s)
		# inner face of the wall, facing in
		var fi := {"c": f.c - f.n * WALL, "t": f.t, "n": -f.n}
		match it:
			"cot":
				_cot(bx, fi, wood, g)
				var pos: Vector3 = fi.c + fi.n * 0.42 + Vector3.UP * 0.25
				var t: Vector3 = fi.t
				var n: Vector3 = fi.n
				_col_box(lv, pos, Vector3(absf(t.x) * 0.95 + absf(n.x) * 0.8, 0.5, absf(t.z) * 0.95 + absf(n.z) * 0.8))
			"shelf":
				for y in [0.5, 1.0, 1.5]:
					_fb(bx, fi, 0, y, 0.16, 0.85, 0.04, 0.3, Boxes.jit(wood, 0.06), Boxes.OLDWOOD)
					for k in rng.randi_range(2, 4):
						var bc: Color = [Color(0.2, 0.32, 0.18), Color(0.35, 0.2, 0.1), Color(0.6, 0.55, 0.45), Color(0.15, 0.15, 0.2)][rng.randi() % 4]
						var hgt := rng.randf_range(0.12, 0.24)
						# bottles spaced along the shelf, each a little further in or out
						var at := _pt(fi, -0.24 + k * 0.16 + rng.randf_range(-0.02, 0.02), y + 0.02, 0.1 + k * 0.035)
						if hgt > 0.16:
							_bottle(bx, at, hgt * 1.2, bc)
						else:   # a crock or a tin
							_turn(bx, at, [[0.0, 0.036], [hgt * 0.3, 0.05], [hgt * 0.75, 0.047], [hgt * 0.86, 0.034], [hgt, 0.04]], Boxes.dark(bc, 1.3), Boxes.PLASTER, 8)
				for u in [-0.42, 0.42]:
					_fb(bx, fi, u, 0.85, 0.172, 0.04, 1.7, 0.33, Boxes.dark(wood, 0.8), Boxes.OLDWOOD)
				var crest := PackedVector2Array()   # a sawn board along the top
				var under := PackedVector2Array()
				for k in 9:
					crest.append(Vector2((k - 4) * 0.11, 1.75 + 0.07 * cos((k - 4) * 0.55)))
					under.append(Vector2((k - 4) * 0.11, 1.69))
				_slab(bx, crest, under, fi, 0.345, 0.03, Boxes.dark(wood, 0.9))
				_fb(bx, fi, 0, 0.85, 0.034, 0.8, 1.64, 0.02, Boxes.dark(wood, 0.6), Boxes.PLANKS)
				var pos: Vector3 = fi.c + fi.n * 0.16 + Vector3.UP * 0.85
				var t: Vector3 = fi.t
				var n: Vector3 = fi.n
				_col_box(lv, pos, Vector3(absf(t.x) * 0.9 + absf(n.x) * 0.3, 1.7, absf(t.z) * 0.9 + absf(n.z) * 0.3))
			"stove":
				var sp := _pt(fi, 0, 0.4, 0.35)
				_stove(bx, glow, fi)
				var ch: Vector3 = b.get("chimney", Vector3(-99, 0, -99))
				if Vector2(ch.x - sp.x, ch.z - sp.z).length() > 0.9:   # (else it runs into the chimney)
					_pipe_top(bx, Vector3(sp.x, 3.0, sp.z), 0.9, 0.075)   # (wider than the pipe inside)
				var t: Vector3 = fi.t
				var n: Vector3 = fi.n
				_col_box(lv, sp, Vector3(absf(t.x) * 0.6 + absf(n.x) * 0.5, 0.8, absf(t.z) * 0.6 + absf(n.z) * 0.5))
			"barrel":
				var br := Barrel.new()
				br.explosive = false
				lv.add_child(br)
				br.global_position = fi.c + fi.n * 0.4 + fi.t * rng.randf_range(-0.2, 0.2) + Vector3.UP * 0.45
	if b.stairs >= 0:
		_roof_cover(lv, bx, b, rng, hole)


## An edge cell (with the wall side) not yet used; shelves and stoves want a wall with no window.
static func _wall_spot(b: Dictionary, used: Dictionary, openings: Dictionary, solid_wall: bool, rng: RandomNumberGenerator) -> Array:
	var r: Rect2i = b.rect
	var spots := []
	for c: Vector2i in b.cells:
		if used.has(c):
			continue
		for s in 4:
			var nb: Vector2i = c + DIRS[s]
			if r.has_point(nb):
				continue
			if openings.get(_k(c, s), "") == "door" or (solid_wall and openings.has(_k(c, s))):
				continue
			spots.append([c, s])
	if spots.is_empty():
		return []
	return spots[rng.randi() % spots.size()]


## Up on a roof you can climb to: low plank walls and sandbags along the edges that face the open,
## and a crate or two to duck behind.
static func _roof_cover(lv: Level, bx: Boxes, b: Dictionary, rng: RandomNumberGenerator, hole: Rect2) -> void:
	var g: RandomNumberGenerator = b.st.g
	var r: Rect2i = b.rect
	var grown := hole.grow(0.35)
	var edge_sides := []
	for s in 4:
		var cnt := 0
		for c: Vector2i in b.cells:
			if not r.has_point(c + DIRS[s]) and b.reach.has(c + DIRS[s]):
				cnt += 1
		edge_sides.append([cnt, s])
	edge_sides.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
	var plank := Color(0.45, 0.31, 0.19)
	var bag := Color(0.55, 0.46, 0.32)
	var used := {}   # a corner cell gets cover on one side only (two sides there would cross each other)
	for e in edge_sides.slice(0, 2):
		var s: int = e[1]
		for c: Vector2i in b.cells:
			if r.has_point(c + DIRS[s]) or used.has(c) or rng.randf() < 0.3:
				continue
			var f := _face(c, s)
			var inner: Vector3 = f.c - f.n * 0.3
			if grown.has_point(Vector2(inner.x, inner.z)):
				continue
			var t: Vector3 = f.t
			var n: Vector3 = f.n
			used[c] = true
			if rng.randf() < 0.5:   # plank parapet with posts
				var p := _pt(f, 0, 3.5, -0.25)
				for k in 5:   # upright boards sawn off by eye, nailed to two rails between round posts
					var top := g.randf_range(3.95, 4.03)
					_ft(bx, f, Vector3((k - 2) * 0.184, (top + 3.04) / 2.0, -0.245 + k % 2 * 0.007), Vector3(0.172, top - 3.04, 0.035), Vector3(0, 0, g.randf_range(-0.016, 0.016)), _hue(g, plank, 0.13), Boxes.OLDWOOD, true)
				for y in [3.3, 3.75]:
					_fs(bx, f, 0, y, -0.28, 0.9, 0.09, 0.035, Boxes.dark(plank, 0.8))
				for u in [-0.44, 0.44]:
					_bar(bx, _pt(f, u, 3.02, -0.33), _pt(f, u, 4.06, -0.33), 0.048, 0.042, Boxes.dark(plank, 0.75), Boxes.OLDWOOD, 7, 2, Color(0.6, 0.45, 0.29))
				_col_box(lv, p, Vector3(absf(t.x) * 0.96 + absf(n.x) * 0.12, 0.95, absf(t.z) * 0.96 + absf(n.z) * 0.12))
			else:   # sandbags, three rows, staggered
				for row in 3:
					for k in 2:
						var u := -0.24 + k * 0.48 + (0.02 if row % 2 == 1 else -0.02)
						_sandbag(bx, f, Vector3(u, 3.0 + 0.15 + row * 0.215, -0.35 + (0.02 if (row + k) % 2 == 0 else -0.02)), _hue(g, bag, 0.12), g)
				var p: Vector3 = f.c - n * 0.35 + Vector3.UP * 3.38
				_col_box(lv, p, Vector3(absf(t.x) * 1.0 + absf(n.x) * 0.36, 0.75, absf(t.z) * 1.0 + absf(n.z) * 0.36))
	# a crate or two
	var crates := 0
	var cells: Array = b.cells.duplicate()
	_shuffle(cells, rng)
	for c: Vector2i in cells:
		if crates >= rng.randi_range(1, 2):
			break
		if grown.intersects(Rect2(c.x, c.y, 1, 1)) or lv.stacks.has(c):
			continue
		var cr := Breakable.new()
		cr.setup("crate", c, 3)
		lv.add_child(cr)
		lv.stacks[c] = [cr]
		crates += 1

# --------------------------------------------------------------------------------------- furniture

## A chair at cp (floor); its back is on the side sx along x.
static func _chair(bx: Boxes, cp: Vector3, sx: float, col: Color) -> void:
	var dk := Boxes.dark(col, 0.82)
	bx.add_loft(Boxes.loft([[cp.x, 0.425, cp.z, 0.36, 0.36], [cp.x, 0.44, cp.z, 0.4, 0.4], [cp.x, 0.47, cp.z, 0.39, 0.39], [cp.x, 0.475, cp.z, 0.36, 0.36]], col, Boxes.OLDWOOD, 5.0, 12))
	for lz in [-1.0, 1.0]:
		_bar(bx, cp + Vector3(-sx * 0.18, 0.02, lz * 0.18), cp + Vector3(-sx * 0.145, 0.43, lz * 0.145), 0.017, 0.022, dk, Boxes.OLDWOOD, 6, 0)
		_bar(bx, cp + Vector3(sx * 0.2, 0.02, lz * 0.175), cp + Vector3(sx * 0.16, 0.44, lz * 0.155), 0.017, 0.022, dk, Boxes.OLDWOOD, 6, 0)
		_bar(bx, cp + Vector3(sx * 0.16, 0.44, lz * 0.155), cp + Vector3(sx * 0.215, 0.95, lz * 0.165), 0.021, 0.018, dk, Boxes.OLDWOOD, 6, 2)
		_bar(bx, cp + Vector3(-sx * 0.165, 0.2, lz * 0.165), cp + Vector3(sx * 0.185, 0.22, lz * 0.168), 0.012, 0.012, dk, Boxes.OLDWOOD, 5, 0)
	for z in [-0.075, 0.0, 0.075]:   # spindles
		_bar(bx, cp + Vector3(sx * 0.165, 0.46, z), cp + Vector3(sx * 0.205, 0.87, z), 0.011, 0.011, col, Boxes.OLDWOOD, 5, 0)
	var top := PackedVector2Array()
	var low := PackedVector2Array()
	for k in 7:
		var x := k / 3.0 - 1.0
		top.append(Vector2(x * 0.19, 0.93 + 0.035 * cos(x * 1.5)))
		low.append(Vector2(x * 0.19, 0.85 + 0.012 * cos(x * 1.5)))
	_slab(bx, top, low, {"c": Vector3(cp.x, 0, cp.z), "t": Vector3(0, 0, -sx), "n": Vector3(sx, 0, 0)}, 0.222, 0.026, col)


## A bottle standing at p, h high.
static func _bottle(bx: Boxes, p: Vector3, h: float, col: Color) -> void:
	_turn(bx, p, [[0.0, 0.032], [h * 0.55, 0.034], [h * 0.72, 0.014], [h * 0.93, 0.012], [h * 0.94, 0.017], [h, 0.015]], col, Boxes.METAL, 8)


## A bed along the wall: turned posts, a sawn headboard, a straw mattress, a pillow and a blanket.
static func _cot(bx: Boxes, fi: Dictionary, wood: Color, g: RandomNumberGenerator) -> void:
	var xf := _fx(fi)
	var dk := Boxes.dark(wood, 0.78)
	for u: float in [-0.445, 0.445]:
		for o: float in [0.055, 0.785]:
			var h := 0.82 if u < 0.0 else 0.56
			_bar(bx, _pt(fi, u, 0.02, o), _pt(fi, u, h, o), 0.026, 0.03, dk, Boxes.OLDWOOD, 7, 0)
			_turn(bx, _pt(fi, u, h - 0.005, o), [[0.0, 0.018], [0.03, 0.04], [0.06, 0.03], [0.075, 0.01]], wood, Boxes.OLDWOOD, 7)
	for q in [[-0.445, 0.38, 0.66, 0.13], [0.445, 0.24, 0.44, 0.05]]:   # head and foot board
		var top := PackedVector2Array()
		var low := PackedVector2Array()
		for k in 9:
			var x := k / 4.0 - 1.0
			top.append(Vector2(x * 0.35, q[2] + q[3] * cos(x * PI / 2.0)))
			low.append(Vector2(x * 0.35, q[1]))
		_slab(bx, top, low, {"c": _pt(fi, q[0] + 0.014, 0, 0.42), "t": fi.n, "n": fi.t}, 0.0, 0.028, wood)
	for o: float in [0.055, 0.785]:
		_fs(bx, fi, 0, 0.27, o, 0.88, 0.12, 0.03, dk)
	var sheet := Color(0.74, 0.68, 0.55)
	bx.add_loft(Boxes.loft([[-0.42, 0.38, 0.42, 0.62, 0.1], [-0.38, 0.38, 0.42, 0.7, 0.16], [0.36, 0.38, 0.42, 0.7, 0.16], [0.42, 0.38, 0.42, 0.62, 0.1]], sheet, Boxes.CLOTH, 4.0, 12), xf)
	bx.add_loft(Boxes.loft([[-0.39, 0.49, 0.42, 0.36, 0.05], [-0.33, 0.495, 0.42, 0.48, 0.11], [-0.22, 0.49, 0.42, 0.47, 0.1], [-0.16, 0.475, 0.42, 0.38, 0.04]], Boxes.dark(sheet, 1.12), Boxes.CLOTH, 2.8, 10), xf)
	var dye: Color = [Color(0.52, 0.2, 0.16), Color(0.24, 0.32, 0.4), Color(0.42, 0.4, 0.27)][g.randi() % 3]
	bx.add_loft(Boxes.loft([[-0.1, 0.385, 0.42, 0.73, 0.2], [-0.06, 0.388, 0.42, 0.755, 0.225], [0.1, 0.385, 0.42, 0.745, 0.2], [0.3, 0.386, 0.42, 0.76, 0.215], [0.41, 0.38, 0.42, 0.72, 0.18]], dye, Boxes.CLOTH, 4.0, 14), xf)
	bx.add_loft(Boxes.loft([[-0.125, 0.387, 0.42, 0.72, 0.21], [-0.115, 0.39, 0.42, 0.765, 0.238], [-0.05, 0.39, 0.42, 0.765, 0.238], [-0.04, 0.387, 0.42, 0.72, 0.21]], Color(0.76, 0.68, 0.52), Boxes.CLOTH, 4.0, 14), xf)   # turned down


## A pot-bellied stove with its pipe up to the ceiling.
static func _stove(bx: Boxes, glow: Boxes, fi: Dictionary) -> void:
	var p := _pt(fi, 0, 0, 0.35)
	for k in 4:   # bowed legs
		var d := Vector3(cos(k * PI / 2.0 + PI / 4.0), 0, sin(k * PI / 2.0 + PI / 4.0))
		_bar(bx, p + d * 0.27 + Vector3.UP * 0.02, p + d * 0.17 + Vector3.UP * 0.2, 0.018, 0.03, IRON, Boxes.METAL, 6)
	_turn(bx, p, [[0.15, 0.2], [0.18, 0.235], [0.22, 0.235], [0.24, 0.2], [0.33, 0.225], [0.45, 0.25], [0.57, 0.225], [0.66, 0.185], [0.68, 0.215], [0.72, 0.215], [0.74, 0.18], [0.79, 0.07], [0.8, 0.066]], IRON, Boxes.METAL, 14)
	_fb(bx, fi, 0, 0.45, 0.35 + 0.235, 0.2, 0.2, 0.05, Boxes.dark(IRON, 0.8), Boxes.METAL)   # its door
	_fb(glow, fi, 0, 0.44, 0.35 + 0.2635, 0.13, 0.07, 0.01, Color(1.0, 0.4, 0.12))   # embers behind the grate
	for k in 4:
		_fs(bx, fi, -0.048 + k * 0.032, 0.44, 0.35 + 0.268, 0.012, 0.1, 0.012, IRON, Boxes.METAL)
	_bar(bx, _pt(fi, 0.12, 0.45, 0.62), _pt(fi, 0.12, 0.52, 0.63), 0.01, 0.01, Color(0.7, 0.55, 0.3), Boxes.BRASS, 6)
	_bar(bx, p + Vector3.UP * 0.78, p + Vector3.UP * 2.86, 0.062, 0.062, IRON, Boxes.METAL, 9, 0)
	for y in [1.3, 2.0, 2.79]:
		_bar(bx, p + Vector3.UP * y, p + Vector3.UP * (y + 0.045), 0.07, 0.07, Boxes.dark(IRON, 0.85), Boxes.METAL, 9)


## A filled sack lying along the wall, slumped in the middle.
static func _sandbag(bx: Boxes, f: Dictionary, at: Vector3, col: Color, g: RandomNumberGenerator) -> void:
	var s := g.randf_range(0.94, 1.03)
	bx.add_loft(Boxes.loft([[at.x - 0.225, at.y + 0.015, at.z, 0.16, 0.05], [at.x - 0.18, at.y, at.z, 0.3 * s, 0.19], [at.x, at.y - 0.012, at.z, 0.35 * s, 0.215],
		[at.x + 0.18, at.y, at.z, 0.3 * s, 0.19], [at.x + 0.225, at.y + 0.015, at.z, 0.16, 0.05]], col, Boxes.CLOTH, 2.7, 9), _fx(f))
