class_name Houses extends RefCounted
## Building detail and enterable houses, built from the map's building cells (# and R).
## Every building gets real geometry: framed windows (dark or lamp-lit) with sills and shutters,
## doors, cornice and plinth trim, corner posts (wood) or roof beams (adobe), awnings, western false
## fronts with signboards, chimneys and stovepipes.
## Blocks of building cells are cut into rectangles (buildings that touch become separate houses),
## and every house at least 2x2 with a wall onto reachable ground is hollow (Level.hollow): walls
## with an open doorway and glass windows (Glass panes that shatter with physics), a furnished room
## lit by a lamp. Doors and windows in corner cells are moved off the corner (_shift). Up to three
## have stairs up to a hatch in the roof, and cover up on the roof. Only town walls and shut-in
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
				comps.append({"cells": piece, "rect": Rect2i(plo, phi - plo + Vector2i.ONE), "is_rect": true, "reach": reach, "rng_seed": rng.randi()})
	# enterable: every house at least 2x2 with a door cell that opens onto ground you can walk to
	# (town walls and buildings shut in on all sides stay solid)
	var ok := []
	for b in comps:
		var r: Rect2i = b.rect
		if r.size.x >= 2 and r.size.y >= 2 and not _door_cells(lv, b, -1).is_empty():
			ok.append(b)
	_shuffle(ok, rng)
	var stairs_left := 3
	for b: Dictionary in ok:
		b["hollow"] = true
		var r: Rect2i = b.rect
		for c: Vector2i in b.cells:
			lv.hollow[c] = true
		# stairs need a long enough room (slope under 45 degrees), room beside them (3 wide) and a long
		# wall with no rooftop rifleman
		var long_x := r.size.x >= r.size.y
		var run := (r.size.x if long_x else r.size.y)
		b["stairs"] = -1
		if stairs_left > 0 and run >= 4 and mini(r.size.x, r.size.y) >= 3 and (rng.randf() < 0.75 or run >= 5):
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


static func build(lv: Level, bx: Boxes, glow: Boxes, looks: Dictionary, comps: Array) -> void:
	posts.clear()
	solid_panes.clear()
	for b: Dictionary in comps:
		var rng := RandomNumberGenerator.new()
		rng.seed = b.rng_seed
		var lk: Array = looks[b.cells[0]]
		var hollow: bool = b.get("hollow", false)
		var openings := {}   # [cell, side] -> "door" / "win" on hollow houses
		if hollow:
			openings[_k(b.door[0], b.door[1])] = "door"
		_exterior(lv, bx, glow, b, lk, rng, openings, hollow)
		if hollow:
			_hollow(lv, bx, glow, b, lk, rng, openings)
	_false_fronts(lv, bx, comps, looks)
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


static func _col_box(lv: Level, pos: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = Transform3D(basis, pos)
	lv.body.add_child(cs)


static func _exterior(lv: Level, bx: Boxes, glow: Boxes, b: Dictionary, lk: Array, rng: RandomNumberGenerator, openings: Dictionary, hollow: bool) -> void:
	var wood: bool = lk[0] == Boxes.SIDING
	var col: Color = lk[1]
	var trim := Boxes.dark(col, 0.55) if not wood else TRIM
	var shutter_c: Color = SHUTTERS[rng.randi() % SHUTTERS.size()]
	# faces of a hollow house that get no window: the stairs' wall, the cells along the stairs (their
	# end walls meet the top and bottom steps), and the cell a corner door was moved towards (its
	# frame reaches over)
	var nowin := {}
	if hollow:
		var st := int(b.get("stairs", -1))
		for c: Vector2i in b.cells:
			for s in 4:
				if s == st or (st >= 0 and _on_strip(b.rect, st, c)):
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
	for c: Vector2i in b.cells:
		for s in 4:
			var nb: Vector2i = c + DIRS[s]
			if _is_bld(lv, nb) or lv.is_rock(nb.x, nb.y):
				continue   # against another building or the canyon rock: nothing to see
			var f := _face(c, s)
			var out_open: bool = b.reach.has(nb) and lv.ch(nb.x, nb.y) in LevelGen.WALK
			# trim: cornice under the roof edge, plinth at the foot
			var ex := 0.0 if absf((f.n as Vector3).z) > 0.5 else 0.015
			_fb(bx, f, 0, 2.86 + ex, 0.05, 1.0, 0.12, 0.1, trim, Boxes.PLANKS)
			_fb(bx, f, 0, 2.68 + ex, 0.035, 1.0, 0.05, 0.05, Boxes.dark(trim, 0.85))
			if not wood and rng.randf() < 0.7:   # adobe: the ends of the roof beams stick out
				for u in [-0.25, 0.25]:
					_fb(bx, f, u, 2.6 + ex, 0.16, 0.1, 0.1, 0.32, Color(0.38, 0.26, 0.16), Boxes.PLANKS)
			var kind := ""
			if hollow:
				if openings.has(_k(c, s)):
					kind = openings[_k(c, s)]
				elif _k(c, s) == forced or (not nowin.has(_k(c, s)) and rng.randf() < (0.245 if _corner(b.rect, c, s) else 0.42)):   # (30% fewer than before)
					kind = "win"
					openings[_k(c, s)] = "win"
			else:
				var r := rng.randf()
				if _k(c, s) == forced:
					kind = "win"
				elif r < 0.1 and out_open and lv.ch(c.x, c.y) != "R":
					kind = "door"
				elif r < 0.464:   # windows on 36% of the walls (30% fewer than before)
					kind = "win"
			if kind != "door":
				_fb(bx, f, 0, 0.14 + ex / 2.0, 0.02, 1.0, 0.28 + ex, 0.04, Boxes.dark(col, 0.72), Boxes.PLANKS if wood else 0)
			# an opening in a hollow house's corner cell is moved off the corner (fo: the moved face)
			var sh := _shift(b.rect, c, s, kind == "door") if hollow and kind != "" else 0.0
			var fo := _sface(c, s, sh)
			if kind == "win":
				_window_frame(bx, fo, trim, hollow, 0.86 if sh == 0.0 else 0.7, 0.82 if sh == 0.0 else 0.74)
				if not hollow:
					# a solid building: the dark (or lamp-lit) room behind, glazing bars, and real panes of
					# glass in front that shatter like the enterable houses' ones
					var lit := rng.randf() < 0.45
					_fb(glow if lit else bx, f, 0, 1.35, 0.008, 0.66, 0.84, 0.02, Boxes.jit(LIT, 0.1) if lit else GLASS_DARK)
					_fb(bx, f, 0, 1.35, 0.025, 0.6, 0.03, 0.025, trim)
					_fb(bx, f, 0, 1.35, 0.03, 0.03, 0.78, 0.035, trim)
					var ey := 0.0 if absf((f.n as Vector3).z) > 0.5 else 0.012
					for pu in [-0.1625, 0.1625]:
						for py in [1.1475, 1.5525]:
							solid_panes.append(Transform3D(Basis(f.t, Vector3.UP, f.n), f.c + f.n * 0.03 + (f.t as Vector3) * pu + Vector3.UP * (py + ey)))
				if rng.randf() < 0.35 and sh == 0.0:
					for u in [-0.42, 0.42]:
						_fb(bx, f, u, 1.35 + ex, 0.035, 0.14, 0.86, 0.03, Boxes.jit(shutter_c, 0.06), Boxes.PLANKS)
			elif kind == "door":
				if hollow:
					var dw := _door_w(b.rect, c, s)
					var pe := 0.035
					_fb(bx, fo, -dw / 2.0 - pe, 1.1, -0.1, 0.09, 2.2, WALL + 0.06, trim, Boxes.PLANKS)
					_fb(bx, fo, dw / 2.0 + pe, 1.1, -0.1, 0.09, 2.2, WALL + 0.06, trim, Boxes.PLANKS)
					_fb(bx, fo, 0, 2.19, -0.1, dw + (0.2 if sh == 0.0 else 0.17), 0.1, WALL + 0.09, trim, Boxes.PLANKS)
				else:
					_fb(bx, f, 0, 1.03, 0.02, 0.78, 2.05, 0.04, Boxes.jit(DOOR_C, 0.08), Boxes.PLANKS)
					_fb(bx, f, -0.42, 1.08, 0.03, 0.07, 2.16, 0.06, trim)
					_fb(bx, f, 0.42, 1.08, 0.03, 0.07, 2.16, 0.06, trim)
					_fb(bx, f, 0, 2.17, 0.035, 0.98, 0.08, 0.07, trim)
					_fb(bx, f, 0.28, 1.0, 0.05, 0.05, 0.05, 0.03, Color(0.8, 0.62, 0.3), Boxes.METAL)
				if rng.randf() < 0.75:   # a plank awning on brackets over the door
					_awning(bx, fo, 2.4, 0.96, trim)
				# a lantern by the door (adobe only: wooden houses have a corner post there), only where the
				# wall carries on past it (not at a corner, where it would touch the other wall's trim)
				var tv: Vector3 = f.t
				var nt := c + Vector2i(roundi(tv.x), roundi(tv.z))
				if not wood and rng.randf() < 0.5 and sh == 0.0 and _is_bld(lv, nt) and not _is_bld(lv, nt + DIRS[s]):
					_fb(bx, f, 0.5, 2.12, 0.065, 0.03, 0.12, 0.11, IRON, Boxes.METAL)
					_fb(glow, f, 0.5, 1.98, 0.125, 0.1, 0.16, 0.1, LIT)
		# corner posts on wooden houses
		if wood:
			for pr in [[0, 2], [0, 3], [1, 2], [1, 3]]:
				if _is_bld(lv, c + DIRS[pr[0]]) or _is_bld(lv, c + DIRS[pr[1]]):
					continue
				var d: Vector2i = DIRS[pr[0]] + DIRS[pr[1]]
				var corner := Vector2i(c.x * 2 + 1 + d.x, c.y * 2 + 1 + d.y)
				if posts.has(corner):
					continue
				posts[corner] = true
				bx.add(Vector3(c.x + 0.5 + d.x * 0.5, 1.45, c.y + 0.5 + d.y * 0.5), Vector3(0.16, 2.9, 0.16), trim, Boxes.PLANKS)
	# a chimney (adobe) or stovepipe (wood) on the roof
	# (not on a building that gets a false front: the pipe's cap could sit in the plane of its trim)
	if int(b.get("stairs", -1)) == -1 and rng.randf() < 0.5 and not _gets_false_front(b, wood):
		var c: Vector2i = b.cells[rng.randi() % b.cells.size()]
		var p := Vector3(c.x + rng.randf_range(0.3, 0.7), 3.0, c.y + rng.randf_range(0.3, 0.7))
		b["chimney"] = p   # (a stove inside keeps its roof pipe clear of it)
		if wood:
			bx.add(p + Vector3(0, 0.55, 0), Vector3(0.13, 1.1, 0.13), IRON, Boxes.METAL)
			bx.add(p + Vector3(0, 1.12, 0), Vector3(0.24, 0.06, 0.24), IRON, Boxes.METAL)
		else:
			bx.add(p + Vector3(0, 0.45, 0), Vector3(0.45, 0.9, 0.45), Boxes.dark(col, 0.85), Boxes.ADOBE + 10)
			bx.add(p + Vector3(0, 0.92, 0), Vector3(0.52, 0.08, 0.52), Boxes.dark(col, 0.7))


static func _window_frame(bx: Boxes, f: Dictionary, trim: Color, through: bool, sill_w := 0.86, top_w := 0.82) -> void:
	var depth := WALL + 0.06 if through else 0.06
	var o := -0.1 if through else 0.03
	# windows on x-facing walls sit 1.2 cm higher, so two windows meeting at an inside corner never
	# have their sills or frames in the same plane
	var ey := 0.0 if absf((f.n as Vector3).z) > 0.5 else 0.012
	_fb(bx, f, -0.335, 1.35 + ey, o, 0.07, 0.88, depth, trim, Boxes.PLANKS)
	_fb(bx, f, 0.335, 1.35 + ey, o, 0.07, 0.88, depth, trim, Boxes.PLANKS)
	_fb(bx, f, 0, 1.81 + ey, o, top_w, 0.1, depth + 0.02, trim, Boxes.PLANKS)
	_fb(bx, f, 0, 0.935 + ey, 0.05, sill_w, 0.06, 0.16, trim, Boxes.PLANKS)   # sill
	if through:
		_fb(bx, f, 0, 0.94 + ey, -0.25, 0.7, 0.05, 0.12, trim, Boxes.PLANKS)


static func _awning(bx: Boxes, f: Dictionary, y: float, w: float, trim: Color) -> void:
	var n: Vector3 = f.n
	var rot := Vector3(0.32 * n.z, 0, 0) if absf(n.z) > 0.5 else Vector3(0, 0, -0.32 * n.x)
	var t: Vector3 = f.t
	var size := Vector3(absf(t.x) * w + absf(n.x) * 0.85, 0.05, absf(t.z) * w + absf(n.z) * 0.85)
	bx.add(f.c + Vector3.UP * y + n * 0.42, size, Boxes.dark(Color(0.55, 0.38, 0.24), 1.0), Boxes.PLANKS, rot)
	for u in [-w * 0.42, w * 0.42]:   # diagonal brackets from the wall up to the awning
		var base: Vector3 = f.c + t * u
		_strut(bx, base + Vector3.UP * (y - 0.6), base + n * 0.62 + Vector3.UP * (y - 0.1), t, 0.05, trim)


## A beam from a to b, w thick; side is a direction across it.
static func _strut(bx: Boxes, a: Vector3, b: Vector3, side: Vector3, w: float, col: Color) -> void:
	var d := b - a
	var xv := side.normalized() * w
	var zv := xv.cross(d).normalized() * w
	bx.add_xf(Transform3D(Basis(xv, d, zv), (a + b) / 2.0), col, Boxes.PLANKS)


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
		var col: Color = lk[1]
		var mid := (side.size() - 1) / 2.0
		for k in side.size():
			var f := _face(side[k], best)
			var h := hp + (0.35 if absf(k - mid) < 0.6 else 0.0)
			var pos := _fb(bx, f, 0, 3.07 + h / 2.0, -0.09, 0.98, h, WALL, col, lk[0] + 10)
			_fb(bx, f, 0, 3.07 + h + 0.04, -0.07, 1.0, 0.08, WALL + 0.08, TRIM, Boxes.PLANKS)
			var t: Vector3 = f.t
			var n: Vector3 = f.n
			_col_box(lv, pos, Vector3(absf(t.x) + absf(n.x) * WALL, h, absf(t.z) + absf(n.z) * WALL))
		if side.size() >= 2:   # signboard across the middle
			var f0 := _face(side[0], best)
			var f1 := _face(side[side.size() - 1], best)
			var f := {"c": (f0.c + f1.c) / 2.0, "t": f0.t, "n": f0.n}
			var w := side.size() * 0.75
			_fb(bx, f, 0, 3.0 + hp * 0.5, 0.04, w, 0.5, 0.05, SIGNS[rng.randi() % SIGNS.size()], Boxes.PLANKS)
			_fb(bx, f, 0, 3.0 + hp * 0.5 + 0.27, 0.055, w + 0.08, 0.05, 0.05, TRIM)
			_fb(bx, f, 0, 3.0 + hp * 0.5 - 0.27, 0.055, w + 0.08, 0.05, 0.05, TRIM)


# ------------------------------------------------------------------------------- enterable houses

static func _hollow(lv: Level, bx: Boxes, glow: Boxes, b: Dictionary, lk: Array, rng: RandomNumberGenerator, openings: Dictionary) -> void:
	var r: Rect2i = b.rect
	var x0 := float(r.position.x)
	var z0 := float(r.position.y)
	var W := float(r.size.x)
	var D := float(r.size.y)
	var wall_m: int = lk[0] + 10
	var col: Color = lk[1]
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
			_bars(bx, _sface(c, s, _shift(r, c, s, false)))
	_wall(lv, bx, Vector3(x0, 0, z0 + WALL / 2), Vector3.RIGHT, W, ops[0], col, wall_m)
	_wall(lv, bx, Vector3(x0, 0, z0 + D - WALL / 2), Vector3.RIGHT, W, ops[1], col, wall_m)
	_wall(lv, bx, Vector3(x0 + WALL / 2, 0, z0 + WALL), Vector3.BACK, D - 2 * WALL, ops[2], col, wall_m)
	_wall(lv, bx, Vector3(x0 + W - WALL / 2, 0, z0 + WALL), Vector3.BACK, D - 2 * WALL, ops[3], col, wall_m)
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
	_fb(bx, df, hinge * (dw / 2.0 - 0.03), 1.03, -WALL - dw / 2.0 + 0.02, 0.04, 2.05, dw - 0.1, Boxes.jit(DOOR_C, 0.08), Boxes.PLANKS)
	# floor boards
	bx.add(Vector3(x0 + W / 2, 0.015, z0 + D / 2), Vector3(W - 2 * WALL, 0.03, D - 2 * WALL), Color(0.48, 0.33, 0.2), Boxes.PLANKS)
	# roof: plank ceiling + shingles, with a hatch over the stairs
	var hole := Rect2()
	if b.stairs >= 0:
		hole = _stairs(lv, bx, b, rng)
	for pc in _rect_minus(Rect2(x0, z0, W, D), hole):
		var rc: Rect2 = pc
		var ctr := Vector3(rc.position.x + rc.size.x / 2, 2.925, rc.position.y + rc.size.y / 2)
		bx.add(ctr, Vector3(rc.size.x, 0.15, rc.size.y), Color(0.42, 0.29, 0.18), Boxes.PLANKS)
		bx.add(ctr + Vector3(0, 0.105, 0), Vector3(rc.size.x, 0.06, rc.size.y), Level.ROOF, Boxes.SHINGLES)
		_col_box(lv, ctr, Vector3(rc.size.x, 0.15, rc.size.y))
		lv.occluder(ctr, Vector3(rc.size.x, 0.15, rc.size.y))
	for k in range(1, int(W)):   # ceiling beams
		if hole.size.x > 0 and float(k) + x0 > hole.position.x and float(k) + x0 < hole.end.x:
			continue
		bx.add(Vector3(x0 + k, 2.78, z0 + D / 2), Vector3(0.12, 0.14, D - 2 * WALL), Color(0.34, 0.22, 0.13), Boxes.PLANKS)
	# lamp and light
	var lamp := Vector3(x0 + W / 2, 2.25, z0 + D / 2)
	if b.stairs >= 0 and hole.has_point(Vector2(lamp.x, lamp.z)):
		lamp.x = x0 + W / 2 + (0.8 if hole.get_center().x < lamp.x else -0.8)
	bx.add(lamp + Vector3(0, 0.27, 0), Vector3(0.02, 0.5, 0.02), IRON, Boxes.METAL)
	glow.add(lamp, Vector3(0.16, 0.22, 0.16), LIT)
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


## A straight wall from a (wall centre line at the ground) along t, with openings [u0, u1, y0, y1].
static func _wall(lv: Level, bx: Boxes, a: Vector3, t: Vector3, length: float, ops: Array, col: Color, m: int) -> void:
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
		bx.add(ctr, size, col, m)
		if p[2] == 0.0 and p[3] == WALL_H and su > 0.3:   # a whole wall piece hides what is behind it
			lv.occluder(ctr, size)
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


static func _bars(bx: Boxes, f: Dictionary) -> void:
	_fb(bx, f, 0, 1.35, -0.1, 0.64, 0.03, 0.05, TRIM)
	_fb(bx, f, 0, 1.35, -0.1, 0.03, 0.82, 0.065, TRIM)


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
		bx.add(pos, size, Boxes.jit(wood, 0.05), Boxes.PLANKS)   # tread
		var rise := Vector3(pos.x, (top - 0.08) / 2.0, pos.z)
		var seg := s1 - s0
		bx.add(rise, Vector3(seg, top - 0.08, 0.93) if along_x else Vector3(0.93, top - 0.08, seg), Boxes.dark(wood, 0.7), Boxes.PLANKS)
	# a smooth ramp to walk on from the floor to roof level (its top runs on into the end wall)
	var len3 := sqrt(run * run + 9.0) + 0.4
	var ang := atan2(3.0, run)
	var mid := (a0 + a1) / 2.0
	var c := Vector3(mid, 1.5 - 0.12 / cos(ang), lc) if along_x else Vector3(lc, 1.5 - 0.12 / cos(ang), mid)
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
	# the hatch: open above the upper 70% of the stairs (room for your head on the way up)
	var h0 := a0 + run * 0.28 if up else a0
	var h1 := a1 if up else a1 - run * 0.28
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


## The cells beside the bottom of the stairs, where you step onto them (empty without stairs).
static func stairs_foot(b: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if int(b.get("stairs", -1)) < 0 or not b.has("ramp"):
		return out
	var r: Rect2i = b.rect
	var lo: Vector3 = b.ramp[0]
	var hi: Vector3 = b.ramp[1]
	var bottom := Vector2i(floori(lo.x), floori(lo.z))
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
	# step inside the door is kept clear too, and where you step onto the stairs
	used[dc - DIRS[b.door[1]]] = true
	for c in stairs_foot(b):
		used[c] = true
	var wood := Color(0.5, 0.34, 0.2)
	# table and two chairs in the middle
	var mid := Vector2i(r.position.x + r.size.x / 2, r.position.y + r.size.y / 2)
	if r.size.x >= 3 and r.size.y >= 3 and not used.has(mid) and way_to_stairs(b, blocked, mid):   # (a small room has no middle)
		used[mid] = true
		blocked[mid] = true
		var p := Vector3(mid.x + 0.5, 0, mid.y + 0.5)
		bx.add(p + Vector3(0, 0.76, 0), Vector3(0.95, 0.05, 0.6), Boxes.jit(wood, 0.06), Boxes.PLANKS)
		for lx in [-0.4, 0.4]:
			for lz in [-0.24, 0.24]:
				bx.add(p + Vector3(lx, 0.37, lz), Vector3(0.05, 0.74, 0.05), Boxes.dark(wood, 0.8), Boxes.PLANKS)
		_col_box(lv, p + Vector3(0, 0.39, 0), Vector3(0.95, 0.78, 0.6))
		for sx in [-1.0, 1.0]:
			var cp := p + Vector3(sx * 0.68, 0, rng.randf_range(-0.1, 0.1))
			bx.add(cp + Vector3(0, 0.45, 0), Vector3(0.4, 0.05, 0.4), Boxes.jit(wood, 0.08), Boxes.PLANKS)
			bx.add(cp + Vector3(sx * 0.18, 0.72, 0), Vector3(0.05, 0.5, 0.37), Boxes.jit(wood, 0.08), Boxes.PLANKS)
			for lx in [-0.16, 0.16]:
				for lz in [-0.16, 0.16]:
					bx.add(cp + Vector3(lx, 0.22, lz), Vector3(0.04, 0.44, 0.04), Boxes.dark(wood, 0.8), Boxes.PLANKS)
		# a bottle and a lamp-glint on the table
		bx.add(p + Vector3(0.2, 0.89, 0.05), Vector3(0.06, 0.2, 0.06), Color(0.2, 0.35, 0.18), Boxes.METAL)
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
				_fb(bx, fi, 0, 0.36, 0.42, 0.95, 0.12, 0.8, Color(0.62, 0.55, 0.42))
				_fb(bx, fi, 0, 0.44, 0.42, 0.9, 0.06, 0.74, Color(0.55, 0.22, 0.18))   # blanket
				_fb(bx, fi, 0, 0.15, 0.42, 0.95, 0.3, 0.8, Boxes.dark(wood, 0.7), Boxes.PLANKS)
				var pos: Vector3 = fi.c + fi.n * 0.42 + Vector3.UP * 0.25
				var t: Vector3 = fi.t
				var n: Vector3 = fi.n
				_col_box(lv, pos, Vector3(absf(t.x) * 0.95 + absf(n.x) * 0.8, 0.5, absf(t.z) * 0.95 + absf(n.z) * 0.8))
			"shelf":
				for y in [0.5, 1.0, 1.5]:
					_fb(bx, fi, 0, y, 0.16, 0.85, 0.04, 0.3, Boxes.jit(wood, 0.06), Boxes.PLANKS)
					for k in rng.randi_range(2, 4):
						var bc: Color = [Color(0.2, 0.32, 0.18), Color(0.35, 0.2, 0.1), Color(0.6, 0.55, 0.45), Color(0.15, 0.15, 0.2)][rng.randi() % 4]
						var hgt := rng.randf_range(0.12, 0.24)
						# bottles spaced along the shelf, each a little further in or out
						_fb(bx, fi, -0.24 + k * 0.16 + rng.randf_range(-0.02, 0.02), y + 0.02 + hgt / 2, 0.1 + k * 0.035, 0.06, hgt, 0.06, bc, Boxes.METAL)
				for u in [-0.42, 0.42]:
					_fb(bx, fi, u, 0.85, 0.165, 0.04, 1.7, 0.33, Boxes.dark(wood, 0.8), Boxes.PLANKS)
				var pos: Vector3 = fi.c + fi.n * 0.16 + Vector3.UP * 0.85
				var t: Vector3 = fi.t
				var n: Vector3 = fi.n
				_col_box(lv, pos, Vector3(absf(t.x) * 0.9 + absf(n.x) * 0.3, 1.7, absf(t.z) * 0.9 + absf(n.z) * 0.3))
			"stove":
				var sp := _fb(bx, fi, 0, 0.4, 0.35, 0.6, 0.8, 0.5, IRON, Boxes.METAL)
				_fb(glow, fi, 0, 0.3, 0.605, 0.3, 0.12, 0.01, Color(1.0, 0.4, 0.12))   # embers behind the grate
				bx.add(sp + Vector3(0, 1.85, 0), Vector3(0.13, 2.1, 0.13), IRON, Boxes.METAL)
				var ch: Vector3 = b.get("chimney", Vector3(-99, 0, -99))
				if Vector2(ch.x - sp.x, ch.z - sp.z).length() > 0.9:   # (else it runs into the chimney)
					bx.add(Vector3(sp.x, 3.5, sp.z), Vector3(0.15, 0.9, 0.15), IRON, Boxes.METAL)   # pipe on the roof (wider than the one inside)
					bx.add(Vector3(sp.x, 3.97, sp.z), Vector3(0.24, 0.05, 0.24), IRON, Boxes.METAL)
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
				var p := _fb(bx, f, 0, 3.0 + 0.5, -0.25, 0.92, 0.95, 0.08, Boxes.jit(plank, 0.08), Boxes.PLANKS)
				for u in [-0.44, 0.44]:
					_fb(bx, f, u, 3.0 + 0.52, -0.31, 0.08, 1.04, 0.08, Boxes.dark(plank, 0.75), Boxes.PLANKS)
				_col_box(lv, p, Vector3(absf(t.x) * 0.96 + absf(n.x) * 0.12, 0.95, absf(t.z) * 0.96 + absf(n.z) * 0.12))
			else:   # sandbags, three rows, staggered
				for row in 3:
					for k in 2:
						var u := -0.24 + k * 0.48 + (0.02 if row % 2 == 1 else -0.02)
						_fb(bx, f, u, 3.0 + 0.11 + row * 0.22, -0.35 + (0.02 if (row + k) % 2 == 0 else -0.02), 0.44, 0.2, 0.34, Boxes.jit(bag, 0.12))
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
