extends RefCounted
## Set piece "train" (features.gd): a train robbery. A small narrow-gauge 1870s steam locomotive (funnel stack,
## domes, cab, cowcatcher) with a wood tender, a boxcar and, where there is room, a flatcar, held up on a short
## piece of track beside the road: logs and rocks lie across the rails in front of it, and behind it the track
## disappears under a rockslide. A plank ramp leads into the boxcar, which stands open on both sides: a strongbox,
## sacks, gold and a drink bottle are in it. 4-5 outlaws: one in the boxcar, a rifleman on its roof (both hold
## their spot), the rest round the train.
##
## Map: the block of cells it stands in is "N" (solid to the route check; open ground round the train in the game).
## It may cut back into the canyon rock. Everything is built as if the ground there is y = 0.
## Local frame (see frame()): x towards the road, z towards the locomotive's front, the train on x = 0.
## Also used by feat_camp.gd: find() (placing), the box helpers, smoke() and Wake.

const CH := "N"
## [cells across, cells along the track, cars from the front]: the longest that fits is used
const VARIANTS := [
	[5, 15, ["loco", "tender", "box", "flat"]],
	[4, 15, ["loco", "tender", "box", "flat"]],
	[5, 13, ["loco", "tender", "box"]],
	[4, 13, ["loco", "tender", "box"]],
	[5, 13, ["loco", "box", "flat"]],
	[4, 13, ["loco", "box", "flat"]],
	[5, 11, ["loco", "box"]],
	[4, 11, ["loco", "box"]],
	[4, 10, ["loco", "box"]],
]
const LEN := {"loco": 4.7, "tender": 1.8, "box": 4.2, "flat": 2.5}
const GAP := 0.3                  # between two cars
const NEAR := 2.6                 # from the track's middle to the edge of the plot on the road side
const FL := 0.85                  # height of the wagon floors
const DOOR := 0.7                 # half width of the boxcar's doors
const TOP := 3.02                 # top of the door opening (2.17 m clear)
const ROOF_Y := 3.36              # top of the running board on the boxcar's roof
const OK_CELLS := [".", "^", "C", "O", "X", "1", "2", "F", "W"]   # what a plot may be laid over (no buildings)

const IRON := Color(0.2, 0.2, 0.21)
const BLACK := Color(0.11, 0.11, 0.115)
const BOILER := Color(0.24, 0.27, 0.3)
const BRASS := Color(0.74, 0.55, 0.25)
const WHEEL := Color(0.4, 0.12, 0.09)
const CAB := Color(0.36, 0.17, 0.1)
const CAR := Color(0.48, 0.22, 0.15)
const WOOD := Color(0.5, 0.36, 0.22)
const DARK_WOOD := Color(0.3, 0.21, 0.14)
const RAIL := Color(0.36, 0.28, 0.24)
const GRAVEL := Color(0.62, 0.5, 0.38)
const ROCK := Color(0.74, 0.47, 0.34)
const BURLAP := Color(0.64, 0.52, 0.34)
const GOLD := Color(0.95, 0.74, 0.3)


# ------------------------------------------------------------------------------------- generator

static func place(gen: LevelGen) -> Dictionary:
	var order := range(VARIANTS.size())
	if gen.rng.randf() < 0.5:     # a tender or a flatcar: whichever is tried first
		order = [0, 1, 4, 5, 2, 3, 6, 7, 8]
	var sizes := []
	for vi: int in order:
		sizes.append(Vector2i(VARIANTS[vi][0], VARIANTS[vi][1]))
	var door := func(vi: int, head: int) -> float:
		return _layout(order[vi])["box"] * head
	var d := find(gen, sizes, CH, door)
	if not d.is_empty():
		d["variant"] = order[d.variant]
		d["cars"] = VARIANTS[d.variant][2]
	return d


## Where each car's middle is on the track (local z, the plot's middle at 0), for a variant.
static func _layout(vi: int) -> Dictionary:
	var v: Array = VARIANTS[vi]
	var total := -GAP
	for c: String in v[2]:
		total += float(LEN[c]) + GAP
	var spare := float(v[1]) - total
	var z := float(v[1]) / 2.0 - spare * 0.5
	var out := {}
	for c: String in v[2]:
		out[c] = z - float(LEN[c]) / 2.0
		z -= float(LEN[c]) + GAP
	return out


## Finds room beside the 3-wide path for a plot of one of `sizes` (cells across x along; tried in order) and
## claims it with map char `ch`: on open ground, cleared props or cut back into the canyon rock, in one section,
## never on the reserved path, buildings, wall rows or near the start, and only if the 2-wide route survives. The
## ground in front of the plot is open and can be walked to where `door` says (local z of its way in, from the variant and
## `head`). Returns {} or {"rect", "side" (+1/-1: x direction of the road), "head" (+1/-1: z direction of
## local +z), "variant", "seed"}.
static func find(gen: LevelGen, sizes: Array, ch: String, door: Callable) -> Dictionary:
	var rng := gen.rng
	# sums over the map from the corner, so any block of cells is checked at once: cells a plot may not have,
	# open cells, walls of buildings
	var W1 := LevelGen.W + 1
	var sums := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	for q in 3:
		sums[q].resize(W1 * (gen.mh + 1))
	var no: PackedInt32Array = sums[0]
	var open: PackedInt32Array = sums[1]
	var walls: PackedInt32Array = sums[2]
	for j in gen.mh:
		var a := 0
		var b_ := 0
		var w := 0
		for i in LevelGen.W:
			var c: String = gen.g[j][i]
			var gate: bool = gen.gates.has(j)
			a += 1 if gate or not (c in OK_CELLS) or gen.res.has(Vector2i(i, j)) else 0
			b_ += 0 if c == "^" else 1
			w += 1 if c in ["#", "R"] and not gate and j > 0 and j < gen.mh - 1 else 0
			no[(j + 1) * W1 + i + 1] = no[j * W1 + i + 1] + a
			open[(j + 1) * W1 + i + 1] = open[j * W1 + i + 1] + b_
			walls[(j + 1) * W1 + i + 1] = walls[j * W1 + i + 1] + w
	# all the places it could stand, for each size, in a random order: [plot, road side, how well it stands]
	# (0: in plain view with no building right next to it, 1: in view, 2: partly behind a building or rock)
	var spots := []
	for sz: Vector2i in sizes:
		var cands := []
		for k in 5:
			var r0: int = gen.seg[k][0]
			var r1: int = gen.seg[k][1] - sz.y
			if k == 0:
				r1 = gen.start.y - 1 - sz.y
			for z0 in range(r0, r1 + 1):
				var lo := LevelGen.W
				var hi := 0
				for j in range(z0, z0 + sz.y):
					var c: int = gen.spine.get(j, LevelGen.W / 2)
					lo = mini(lo, c)
					hi = maxi(hi, c)
				for gap in 7:
					for side: int in [-1, 1]:
						var r := Rect2i(hi + 2 + gap if side < 0 else lo - 1 - gap - sz.x, z0, sz.x, sz.y)
						if r.position.x < 2 or r.end.x > LevelGen.W - 2 or _count(no, r) > 0:
							continue
						if _count(open, r) * 4 < r.get_area():      # (not a cave in the cliff)
							continue
						var nx := r.end.x if side > 0 else r.position.x - 1   # the column in front, on the road side
						var hidden := 0
						for j in range(z0, z0 + sz.y):
							hidden += 1 if gen.g[j][nx] in ["^", "#", "R"] else 0
						if hidden * 2 > sz.y:
							continue
						cands.append([r, side, 2 if hidden * 5 > sz.y else (1 if _count(walls, r.grow(1)) > 0 else 0)])
		for i in range(cands.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: Array = cands[i]
			cands[i] = cands[j]
			cands[j] = tmp
		spots.append(cands)
	var head := 1 if rng.randf() < 0.5 else -1
	for rank in 3:
		for vi in sizes.size():
			for c: Array in spots[vi]:
				if c[2] != rank:
					continue
				var r: Rect2i = c[0]
				for hd: int in [head, -head]:
					var row := floori(r.position.y + r.size.y / 2.0 + float(door.call(vi, hd)))
					if _claim(gen, r, c[1], row, ch):
						return {"rect": r, "side": c[1], "head": hd, "variant": vi, "seed": rng.randi()}
	return {}

## The sum over a block of cells.
static func _count(s: PackedInt32Array, r: Rect2i) -> int:
	var w := LevelGen.W + 1
	return s[r.end.y * w + r.end.x] - s[r.position.y * w + r.end.x] - s[r.end.y * w + r.position.x] + s[r.position.y * w + r.position.x]


static func _claim(gen: LevelGen, r: Rect2i, side: int, row: int, ch: String) -> bool:
	var W := LevelGen.W
	var nx := r.end.x if side > 0 else r.position.x - 1
	# the way in: open ground straight from the path to the plot (loose props there are cleared away), or, with
	# something standing between, at least open ground in front of it that you can walk to
	var changed := {}
	var straight := true
	for j in range(maxi(row - 1, r.position.y), mini(row + 2, r.end.y)):
		var sc: int = gen.spine.get(j, W / 2)
		for i in range(mini(nx, sc + side * -2), maxi(nx, sc + side * -2) + 1):
			var c: String = gen.g[j][i]
			if c == "^" or not (c in OK_CELLS):
				straight = false
			elif c != "." and c != "W":
				changed[Vector2i(i, j)] = [c, "."]
	if not straight:
		changed.clear()
		for j in range(maxi(row - 1, r.position.y), mini(row + 2, r.end.y)):
			for i: int in [nx, nx + side]:
				if not (gen.g[j][i] in [".", "W"]):
					return false
	for j in range(r.position.y, r.end.y):
		for i in range(r.position.x, r.end.x):
			changed[Vector2i(i, j)] = [gen.g[j][i], ch]
	for p: Vector2i in changed:
		gen.g[p.y][p.x] = changed[p][1]
		if not gen.walk.is_empty():
			gen.walk[p.y * W + p.x] = 1 if changed[p][1] == "." else 0
	if gen._route_ok() and (straight or LevelGen._reach(gen._rows(), gen.start).has(Vector2i(nx, row))):
		return true
	for p: Vector2i in changed:
		gen.g[p.y][p.x] = changed[p][0]
		if not gen.walk.is_empty():
			gen.walk[p.y * W + p.x] = 1 if String(changed[p][0]) in LevelGen.WALK else 0
	return false


# ------------------------------------------------------------------------------------- helpers

## Local frame -> world: x towards the road, z along the train (towards its front). May be mirrored.
static func frame(data: Dictionary) -> Transform3D:
	var r: Rect2i = data.rect
	var side := float(data.side)
	var x := r.end.x - NEAR if side > 0 else r.position.x + NEAR
	return Transform3D(Basis(Vector3(side, 0, 0), Vector3.UP, Vector3(0, 0, float(data.head))), Vector3(x, 0, r.position.y + r.size.y / 2.0))


## A box in a local frame.
static func b(bx: Boxes, o: Transform3D, c: Vector3, s: Vector3, col: Color, mat := 0, rot := Vector3.ZERO) -> void:
	bx.add_xf(o * Transform3D(Boxes.rot_basis(rot) * Basis.from_scale(s), c), col, mat)


## Collision for a box in a local frame.
static func solid(lv: Level, o: Transform3D, c: Vector3, s: Vector3, rot := Vector3.ZERO) -> void:
	var xf := o * Transform3D(Boxes.rot_basis(rot), c)
	if xf.basis.determinant() < 0.0:   # (a mirrored frame: a box is the same box with one axis turned round)
		xf.basis.x = -xf.basis.x
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = s
	cs.shape = bs
	cs.transform = xf
	lv.body.add_child(cs)


## A straight bar from p to q.
static func bar(bx: Boxes, o: Transform3D, p: Vector3, q: Vector3, w: float, h: float, col: Color, mat := 0) -> void:
	var d := q - p
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
	bx.add_xf(o * Transform3D(Basis.looking_at(d, up) * Basis.from_scale(Vector3(w, h, d.length())), (p + q) / 2.0), col, mat)


## A round bar (a prism of 2 * m sides) of radius r along an axis (0 x, 1 y, 2 z), its middle at c.
static func rod(bx: Boxes, o: Transform3D, c: Vector3, r: float, length: float, axis: int, col: Color, mat := 0, m := 6) -> void:
	var turn := Basis.IDENTITY
	if axis == 0:
		turn = Basis(Vector3.UP, PI / 2)
	elif axis == 1:
		turn = Basis(Vector3.RIGHT, -PI / 2)
	var w := 2.0 * r * tan(PI / (2 * m))
	for k in m:
		var bs := turn * Basis(Vector3.BACK, k * PI / m) * Basis.from_scale(Vector3(w, 2.0 * r, length - 0.006 * k))
		bx.add_xf(o * Transform3D(bs, c), col, mat)


## A spoked wheel standing in the y-z plane.
static func wheel(bx: Boxes, o: Transform3D, c: Vector3, r: float, w: float, col: Color, tyre: Color, mat := 0) -> void:
	const N := 14
	for k in N:
		var a := TAU * (k + 0.5) / N
		var rim := Basis(Vector3.RIGHT, a)
		bx.add_xf(o * Transform3D(rim * Basis.from_scale(Vector3(w, 0.05, 2.0 * r * tan(PI / N))), c + rim * Vector3(0, r - 0.025, 0)), tyre, Boxes.METAL)
		bx.add_xf(o * Transform3D(rim * Basis.from_scale(Vector3(w * 0.8, 0.05, 2.0 * (r - 0.05) * tan(PI / N))), c + rim * Vector3(0, r - 0.07, 0)), col, mat)
	for k in 5:
		bx.add_xf(o * Transform3D(Basis(Vector3.RIGHT, k * PI / 5 + 0.2) * Basis.from_scale(Vector3(w * 0.5, 2.0 * r - 0.14, 0.045)), c), col, mat)
	rod(bx, o, c, r * 0.2, w * 1.25, 0, col, mat, 4)


## Thin smoke or steam rising from a point, for good (its own node under the level).
static func smoke(lv: Level, pos: Vector3, amount: int, size: float, life: float, col: Color, rise := 0.7, radius := 0.05) -> CPUParticles3D:
	Fx._init_mats()
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.lifetime_randomness = 0.3
	p.local_coords = false
	p.material_override = Fx.mix_mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.mesh = Fx.sized_quad(size)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	p.scale_amount_curve = Fx.grow
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 14.0
	p.initial_velocity_min = rise * 0.7
	p.initial_velocity_max = rise * 1.2
	p.gravity = Vector3(0.14, 0.02, -0.1)
	p.damping_min = 0.05
	p.damping_max = 0.15
	p.color = col
	p.color_ramp = Fx.fade
	p.custom_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 7, 6))
	p.visibility_range_end = 70.0
	p.position = pos
	lv.add_child(p)
	return p


## A drink bottle. (In a holder: the bottle bobs round the height it had when it was made.)
static func bottle(lv: Level, pos: Vector3) -> void:
	var h := Node3D.new()
	h.position = pos
	var jug := Jug.new()
	jug.position = Vector3(0, 0.6, 0)
	h.add_child(jug)
	lv.add_child(h)


## A sack standing at p (y: what it stands on), tied at the neck; k its size.
static func sack(bx: Boxes, o: Transform3D, p: Vector3, a: float, k: float, col := BURLAP) -> void:
	var s := o * Transform3D(Basis(Vector3.UP, a) * Basis.from_scale(Vector3.ONE * k), p)
	b(bx, s, Vector3(0, 0.15, 0), Vector3(0.33, 0.3, 0.27), col)
	b(bx, s, Vector3(0, 0.16, 0), Vector3(0.27, 0.27, 0.325), Boxes.dark(col, 0.95))
	b(bx, s, Vector3(0, 0.325, 0), Vector3(0.21, 0.07, 0.19), Boxes.dark(col, 0.97))
	b(bx, s, Vector3(0, 0.38, 0), Vector3(0.09, 0.06, 0.085), Color(0.35, 0.22, 0.12))
	b(bx, s, Vector3(0, 0.43, 0), Vector3(0.15, 0.06, 0.13), col, 0, Vector3(0, 0.4, 0.1))


## A crate (solid, not breakable) standing at p, side s, turned by a.
static func crate(lv: Level, bx: Boxes, o: Transform3D, p: Vector3, s: float, a: float) -> void:
	var c := p + Vector3(0, s / 2.0, 0)
	b(bx, o, c, Vector3.ONE * s, Boxes.jit(Breakable.CRATE_C, 0.08), Boxes.CRATE, Vector3(0, a, 0))
	solid(lv, o, c, Vector3.ONE * s, Vector3(0, a, 0))


## Outlaws placed as "roof" markers stand where they were put (they are not on g/r/b map cells). This node lets
## a group of them loose to walk, take cover and flank like the rest as soon as you come within `reach` of one,
## or one of them is hurt.
class Wake extends Node3D:
	var spots := []        # Vector2 (x, z) of the outlaws to wake
	var reach := 14.0
	var mine := {}         # outlaws seen standing on a spot
	var t := 0.0

	func _physics_process(delta: float) -> void:
		t -= delta
		if t > 0.0:
			return
		t = 0.15
		for c in mine.keys():
			if not is_instance_valid(c):
				mine.erase(c)
		var alarm := false
		var pl := G.player.global_position
		for c in G.cowboys():
			if not mine.has(c):
				if not c.roof or absf(c.global_position.y - global_position.y) > 0.7:
					continue
				var at := Vector2(c.global_position.x, c.global_position.z)
				if not spots.any(func(s: Vector2) -> bool: return s.distance_to(at) < 0.4):
					continue
				mine[c] = true
			if Vector2(c.global_position.x - pl.x, c.global_position.z - pl.z).length() < reach or c.hp < float(c.T.hp) or c.rag != null:
				alarm = true
		if alarm:
			for c in mine:
				c.roof = false


## Adds the outlaws [type, local position, hold (never leaves its spot)] and the Wake node for the rest.
static func outlaws(lv: Level, o: Transform3D, list: Array, feat: String, reach: float) -> void:
	var w := Wake.new()
	w.reach = reach
	w.position = Vector3(o.origin.x, 0, o.origin.z)
	for e: Array in list:
		var pos: Vector3 = o * (e[1] as Vector3)
		lv.markers.append({"pos": pos, "type": e[0], "sec": Level.section_of_row(pos.z), "roof": true, "feat": feat, "hold": e[2]})
		if not e[2]:
			w.spots.append(Vector2(pos.x, pos.z))
	lv.add_child(w)


# ------------------------------------------------------------------------------------- building

static func build(lv: Level, data: Dictionary, bx: ChunkBoxes, _glow: ChunkBoxes) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.seed)
	var r: Rect2i = data.rect
	lv.floor_cells = lv.floor_cells.filter(func(c: Vector2i) -> bool: return not r.has_point(c))
	var o := frame(data)
	var cars: Array = data.cars
	var at := _layout(int(data.variant))
	var L := float(r.size.y)
	var far := float(r.size.x) - NEAR      # room on the side away from the road
	_track(bx, o, rng, L)
	var zf: float = at.loco + LEN.loco / 2.0
	var last: String = cars[-1]
	var zb: float = at[last] - LEN[last] / 2.0
	_blockade(lv, bx, o, rng, zf, L / 2.0)
	_slide(lv, bx, o, rng, zb, -L / 2.0, minf(far, 1.9))
	_loco(lv, bx, o.translated_local(Vector3(0, 0, at.loco)))
	if at.has("tender"):
		_tender(lv, bx, o.translated_local(Vector3(0, 0, at.tender)), rng)
	var ob := o.translated_local(Vector3(0, 0, at.box))
	_boxcar(lv, bx, ob)
	_loot(lv, bx, ob, rng)
	if at.has("flat"):
		_flatcar(lv, bx, o.translated_local(Vector3(0, 0, at.flat)), rng)
	for k in cars.size() - 1:              # link and pin couplings
		var zc: float = at[cars[k]] - LEN[cars[k]] / 2.0 - GAP / 2.0
		b(bx, o, Vector3(0, 0.6, zc), Vector3(0.09, 0.05, GAP + 0.16), IRON, Boxes.METAL)
		b(bx, o, Vector3(0, 0.62, zc), Vector3(0.035, 0.2, 0.035), BLACK, Boxes.METAL)
	_ramp(lv, bx, ob)
	# what they carried out: sacks and an opened crate by the ramp
	sack(bx, ob, Vector3(1.4, 0, -1.0), 0.4, 1.0)
	sack(bx, ob, Vector3(1.72, 0, -1.22), 1.7, 0.85)
	crate(lv, bx, ob, Vector3(1.55, 0, -1.75), 0.5, 0.35)

	# smoke from the stack, a wisp of steam at the cylinder
	var ol := o.translated_local(Vector3(0, 0, at.loco))
	smoke(lv, ol * Vector3(0, 2.75, 1.5), 30, 0.6, 3.6, Color(0.2, 0.19, 0.18, 0.24), 0.95, 0.12)
	smoke(lv, ol * Vector3(0.75, 0.5, 1.6), 6, 0.22, 1.3, Color(0.93, 0.92, 0.9, 0.22), 0.35, 0.06)

	# the robbers
	var behind := Vector3(-1.7, 0, at.box + 1.3) if far > 2.0 else Vector3(1.8, 0, zf - 0.6)
	var gang := [
		["gunslinger", Vector3(0.35, FL, at.box - 0.95), true],
		["rifleman", Vector3(0, ROOF_Y, at.box + 1.1), true],
		["gunslinger", Vector3(1.85, 0, at.box + 1.6), false],
		["gunslinger", behind, false],
	]
	if cars.size() > 2 or rng.randf() < 0.5:
		gang.append(["brute", Vector3(1.75, 0, at.loco - 0.3), false])
	outlaws(lv, o, gang, "train", 13.0)
	data["outlaws"] = gang.size()
	data["door_out"] = ob * Vector3(3.0, 0, 0)
	data["ramp_foot"] = ob * Vector3(2.5, 0, 0)
	data["inside"] = ob * Vector3(0, FL, 0)
	data["far_door"] = ob * Vector3(-1.6, 0, 0)
	data["loco"] = ol.origin
	data["box"] = ob.origin
	data["roof"] = ob * Vector3(0, ROOF_Y, 0)


static func _track(bx: Boxes, o: Transform3D, rng: RandomNumberGenerator, L: float) -> void:
	b(bx, o, Vector3(0, 0.014, 0), Vector3(1.9, 0.028, L - 0.3), Boxes.jit(GRAVEL, 0.03), Boxes.SAND)
	var n := int((L - 0.4) / 0.52)
	for k in n:
		var z := lerpf(-L / 2.0 + 0.35, L / 2.0 - 0.35, float(k) / (n - 1))
		b(bx, o, Vector3(rng.randf_range(-0.05, 0.05), 0.05, z), Vector3(rng.randf_range(1.42, 1.6), 0.1, 0.19), Boxes.jit(DARK_WOOD, 0.12), Boxes.PLANKS,
				Vector3(0, rng.randf_range(-0.05, 0.05), 0))
	for s: float in [-1.0, 1.0]:
		b(bx, o, Vector3(s * 0.46, 0.115, 0), Vector3(0.11, 0.03, L - 0.5), RAIL, Boxes.METAL)
		b(bx, o, Vector3(s * 0.46, 0.165, 0), Vector3(0.055, 0.07, L - 0.51), Boxes.dark(RAIL, 1.25), Boxes.METAL)


## Logs and rocks across the rails: this is how they stopped it.
static func _blockade(lv: Level, bx: Boxes, o: Transform3D, rng: RandomNumberGenerator, z0: float, z1: float) -> void:
	var z := minf(z0 + 0.35, z1 - 0.3)
	for e: Array in [[z, 0.36, 0.17, 1.9, 0.05], [z + 0.3, 0.34, 0.15, 1.75, -0.12], [z + 0.13, 0.62, 0.14, 1.6, 0.16]]:
		if float(e[0]) + 0.15 > z1 + 0.15:
			continue
		var lg := o * Transform3D(Basis(Vector3.UP, e[4]) * Basis(Vector3.BACK, rng.randf_range(-0.05, 0.05)), Vector3(rng.randf_range(-0.1, 0.1), e[1], e[0]))
		rod(bx, lg, Vector3.ZERO, e[2], e[3], 0, Boxes.jit(Color(0.38, 0.27, 0.18), 0.08), Boxes.PLANKS, 4)
		for s: float in [-1.0, 1.0]:       # pale sawn ends
			rod(bx, lg, Vector3(s * float(e[3]) / 2.0, 0, 0), float(e[2]) * 0.86, 0.03, 0, Color(0.7, 0.54, 0.35), 0, 4)
	for k in 5:
		var s := rng.randf_range(0.28, 0.5)
		b(bx, o, Vector3(rng.randf_range(-0.95, 0.95), s * 0.3, z1 - 0.3 + rng.randf_range(-0.15, 0.1)), Vector3(s * 1.2, s, s), Boxes.jit(ROCK, 0.08), Boxes.ROCK,
				Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))
	solid(lv, o, Vector3(0, 0.38, (z - 0.17 + z1) / 2.0), Vector3(1.9, 0.76, z1 - z + 0.17))


## The rockslide the track disappears under behind the last car, x from -w to 1.3.
static func _slide(lv: Level, bx: Boxes, o: Transform3D, rng: RandomNumberGenerator, z0: float, z1: float, w: float) -> void:
	var room := z0 - z1
	var mid := (1.3 - w) / 2.0
	var span := 1.3 + w
	for k in 9:       # big blocks at the back, falling off to the sides
		var u := (k + 0.5) / 9.0 * 2.0 - 1.0
		var h := (1.0 - u * u * 0.75) * rng.randf_range(0.85, 1.25)
		b(bx, o, Vector3(mid + u * (span / 2.0 - 0.25), h * 0.42, z1 + 0.35 + rng.randf_range(-0.05, 0.1)), Vector3(rng.randf_range(0.55, 0.8), h, rng.randf_range(0.5, 0.7)),
				Boxes.jit(ROCK, 0.09), Boxes.ROCK, Vector3(rng.randf_range(-0.25, 0.25), rng.randf() * TAU, rng.randf_range(-0.25, 0.25)))
	for k in 14:      # smaller stones in front, down onto the rails
		var s := rng.randf_range(0.14, 0.4)
		b(bx, o, Vector3(rng.randf_range(-w + 0.2, 1.2), s * 0.32, z1 + 0.55 + rng.randf() * maxf(0.1, room - 0.6)), Vector3(s * 1.3, s, s), Boxes.jit(ROCK, 0.1), Boxes.ROCK,
				Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
	solid(lv, o, Vector3(mid, 0.45, z1 + 0.32), Vector3(span - 0.3, 0.9, 0.64))
	# one rail torn up and bent out of the stones
	bar(bx, o, Vector3(0.46, 0.16, z1 + 0.95), Vector3(0.62, 0.75, z1 + 0.25), 0.055, 0.08, RAIL, Boxes.METAL)


## The locomotive: 4.7 m over the cowcatcher, front at +z.
static func _loco(lv: Level, bx: Boxes, o: Transform3D) -> void:
	# frame, axles, wheels
	for s: float in [-1.0, 1.0]:
		b(bx, o, Vector3(s * 0.34, 0.68, -0.1), Vector3(0.09, 0.16, 4.0), BLACK, Boxes.METAL)
		for z: float in [-1.15, -0.2]:
			wheel(bx, o, Vector3(s * 0.47, 0.6, z), 0.4, 0.1, WHEEL, IRON)
		for z: float in [0.95, 1.6]:
			rod(bx, o, Vector3(s * 0.45, 0.42, z), 0.22, 0.09, 0, IRON, Boxes.METAL)
			rod(bx, o, Vector3(s * 0.465, 0.42, z), 0.16, 0.09, 0, WHEEL)
		# cylinder, piston rod, driving rods
		rod(bx, o, Vector3(s * 0.72, 0.62, 1.28), 0.18, 0.56, 2, BOILER, Boxes.METAL)
		for z: float in [1.0, 1.56]:
			rod(bx, o, Vector3(s * 0.72, 0.62, z), 0.2, 0.05, 2, BRASS, Boxes.METAL)
		b(bx, o, Vector3(s * 0.72, 0.875, 1.28), Vector3(0.22, 0.16, 0.44), BLACK, Boxes.METAL)
		bar(bx, o, Vector3(s * 0.7, 0.62, 1.0), Vector3(s * 0.7, 0.62, 0.55), 0.045, 0.045, Color(0.6, 0.6, 0.6), Boxes.METAL)
		b(bx, o, Vector3(s * 0.7, 0.62, 0.55), Vector3(0.1, 0.14, 0.12), IRON, Boxes.METAL)
		bar(bx, o, Vector3(s * 0.66, 0.6, 0.6), Vector3(s * 0.62, 0.48, -0.2), 0.035, 0.08, Color(0.5, 0.5, 0.5), Boxes.METAL)
		b(bx, o, Vector3(s * 0.575, 0.48, -0.675), Vector3(0.035, 0.075, 1.12), Color(0.5, 0.5, 0.5), Boxes.METAL)
		for z: float in [-1.15, -0.2]:
			rod(bx, o, Vector3(s * 0.585, 0.48, z), 0.06, 0.09, 0, BRASS, Boxes.METAL, 4)
		# running board along the boiler, its brackets
		b(bx, o, Vector3(s * 0.66, 1.05, 0.2), Vector3(0.34, 0.045, 2.5), DARK_WOOD, Boxes.PLANKS)
		b(bx, o, Vector3(s * 0.835, 1.05, 0.2), Vector3(0.02, 0.065, 2.52), BRASS, Boxes.METAL)
		for z: float in [-0.6, 0.35, 1.2]:
			bar(bx, o, Vector3(s * 0.38, 0.74, z), Vector3(s * 0.78, 1.03, z), 0.04, 0.04, IRON, Boxes.METAL)
		# handrail
		bar(bx, o, Vector3(s * 0.47, 1.6, -0.95), Vector3(s * 0.47, 1.6, 1.4), 0.022, 0.022, BRASS, Boxes.METAL)
	for z: float in [-1.15, -0.2, 0.95, 1.6]:
		rod(bx, o, Vector3(0, 0.6 if z < 0.5 else 0.42, z), 0.05, 0.9, 0, IRON, Boxes.METAL, 4)
	b(bx, o, Vector3(0, 0.62, 1.28), Vector3(0.5, 0.3, 0.9), BLACK, Boxes.METAL)       # saddle under the smokebox
	b(bx, o, Vector3(0, 0.82, -0.75), Vector3(0.56, 0.5, 0.95), BLACK, Boxes.METAL)     # firebox between the wheels
	# boiler, bands, smokebox and its door
	rod(bx, o, Vector3(0, 1.36, 0.2), 0.4, 2.5, 2, BOILER, Boxes.METAL, 8)
	rod(bx, o, Vector3(0, 1.38, -0.86), 0.46, 0.62, 2, BOILER, Boxes.METAL, 8)
	for z: float in [-0.52, -0.05, 0.42, 0.9]:
		rod(bx, o, Vector3(0, 1.36, z), 0.41, 0.045, 2, BRASS, Boxes.METAL, 8)
	rod(bx, o, Vector3(0, 1.36, 1.5), 0.43, 0.66, 2, BLACK, Boxes.METAL, 8)
	rod(bx, o, Vector3(0, 1.36, 1.85), 0.37, 0.06, 2, IRON, Boxes.METAL, 8)
	rod(bx, o, Vector3(0, 1.36, 1.89), 0.24, 0.06, 2, BLACK, Boxes.METAL, 8)
	rod(bx, o, Vector3(0, 1.36, 1.93), 0.06, 0.07, 2, BRASS, Boxes.METAL, 4)
	for y: float in [1.2, 1.52]:
		b(bx, o, Vector3(-0.22, y, 1.895), Vector3(0.3, 0.035, 0.03), BLACK, Boxes.METAL)
	# funnel stack: a straight pipe that widens to the spark catcher and closes in again
	rod(bx, o, Vector3(0, 1.98, 1.5), 0.13, 0.5, 1, BLACK, Boxes.METAL)
	rod(bx, o, Vector3(0, 1.79, 1.5), 0.19, 0.08, 1, BLACK, Boxes.METAL)
	for k in 6:
		rod(bx, o, Vector3(0, 2.16 + k * 0.06, 1.5), 0.15 + k * 0.034, 0.065, 1, BLACK, Boxes.METAL)
	for k in 3:
		rod(bx, o, Vector3(0, 2.535 + k * 0.05, 1.5), 0.315 - k * 0.03, 0.06, 1, BLACK, Boxes.METAL)
	rod(bx, o, Vector3(0, 2.497, 1.5), 0.33, 0.04, 1, BRASS, Boxes.METAL)
	# steam dome, sand box, bell in its yoke
	for e: Array in [[-0.3, 0.2, 0.34], [0.72, 0.17, 0.26]]:
		rod(bx, o, Vector3(0, 1.72 + e[2] / 2.0, e[0]), e[1], e[2], 1, BOILER, Boxes.METAL)
		rod(bx, o, Vector3(0, 1.755, e[0]), e[1] + 0.04, 0.06, 1, BRASS, Boxes.METAL)
		rod(bx, o, Vector3(0, 1.735 + e[2], e[0]), e[1] + 0.025, 0.045, 1, BRASS, Boxes.METAL)
		rod(bx, o, Vector3(0, 1.79 + e[2], e[0]), e[1] * 0.75, 0.09, 1, BOILER, Boxes.METAL)
	for s: float in [-1.0, 1.0]:
		b(bx, o, Vector3(s * 0.14, 1.9, 0.22), Vector3(0.03, 0.34, 0.05), IRON, Boxes.METAL)
	b(bx, o, Vector3(0, 2.065, 0.22), Vector3(0.34, 0.035, 0.075), IRON, Boxes.METAL)
	rod(bx, o, Vector3(0, 1.98, 0.22), 0.065, 0.14, 1, BRASS, Boxes.METAL, 4)
	rod(bx, o, Vector3(0, 1.9, 0.22), 0.095, 0.04, 1, BRASS, Boxes.METAL, 4)
	# box headlamp on its bracket
	b(bx, o, Vector3(0, 1.82, 1.9), Vector3(0.26, 0.04, 0.32), IRON, Boxes.METAL)
	b(bx, o, Vector3(0, 1.98, 1.9), Vector3(0.28, 0.29, 0.25), CAB, Boxes.PLAIN)
	b(bx, o, Vector3(0, 2.14, 1.9), Vector3(0.33, 0.035, 0.3), BRASS, Boxes.METAL)
	rod(bx, o, Vector3(0, 1.98, 2.03), 0.115, 0.03, 2, BRASS, Boxes.METAL)
	rod(bx, o, Vector3(0, 1.98, 2.04), 0.09, 0.03, 2, Color(0.86, 0.84, 0.72))
	# pilot beam and cowcatcher
	b(bx, o, Vector3(0, 0.72, 1.9), Vector3(1.5, 0.2, 0.14), CAB, Boxes.PLANKS)
	b(bx, o, Vector3(0, 0.86, 1.78), Vector3(1.3, 0.05, 0.36), DARK_WOOD, Boxes.PLANKS)
	for k in 11:
		var x := (k - 5) * 0.125
		var zt := 2.33 - absf(x) * 0.55
		bar(bx, o, Vector3(x * 0.92, 0.66, 1.95), Vector3(x, 0.25, zt), 0.05, 0.05, CAB)
	for s: float in [-1.0, 1.0]:
		bar(bx, o, Vector3(s * 0.7, 0.255, 1.95), Vector3(-s * 0.02, 0.255, 2.35), 0.07, 0.07, Boxes.dark(CAB, 0.8))
	# cab: floor, panelled sides with windows, front wall with two panes, back open, arched roof
	b(bx, o, Vector3(0, 0.86, -1.68), Vector3(1.6, 0.08, 1.24), DARK_WOOD, Boxes.PLANKS)
	for s: float in [-1.0, 1.0]:
		b(bx, o, Vector3(s * 0.8, 1.23, -1.68), Vector3(0.05, 0.8, 1.2), CAB, Boxes.PLAIN)
		b(bx, o, Vector3(s * 0.83, 1.24, -1.68), Vector3(0.02, 0.46, 0.86), Boxes.dark(CAB, 1.25), Boxes.PLAIN)
		b(bx, o, Vector3(s * 0.81, 1.65, -1.68), Vector3(0.1, 0.05, 1.24), Boxes.dark(CAB, 0.75), Boxes.PLAIN)
		for z: float in [-2.24, -1.65, -1.12]:
			b(bx, o, Vector3(s * 0.8, 2.06, z), Vector3(0.052, 0.86, 0.07), CAB, Boxes.PLAIN)
		b(bx, o, Vector3(s * 0.8, 2.44, -1.68), Vector3(0.046, 0.12, 1.05), CAB, Boxes.PLAIN)
		b(bx, o, Vector3(s * 0.52, 1.23, -1.1), Vector3(0.52, 0.8, 0.05), CAB, Boxes.PLAIN)
		b(bx, o, Vector3(s * 0.66, 0.62, -2.1), Vector3(0.26, 0.04, 0.24), IRON, Boxes.METAL)     # step
		b(bx, o, Vector3(s * 0.77, 0.74, -2.1), Vector3(0.03, 0.26, 0.05), IRON, Boxes.METAL)
	b(bx, o, Vector3(0, 2.2, -1.1), Vector3(1.54, 0.56, 0.044), CAB, Boxes.PLAIN)
	rod(bx, o, Vector3(0, 1.38, -1.2), 0.44, 0.1, 2, BLACK, Boxes.METAL, 8)                        # boiler backhead
	b(bx, o, Vector3(0, 1.2, -1.27), Vector3(0.3, 0.22, 0.05), IRON, Boxes.METAL)
	for x: float in [-0.2, 0.0, 0.2]:
		rod(bx, o, Vector3(x, 1.62, -1.27), 0.05, 0.05, 2, BRASS, Boxes.METAL, 4)
	bar(bx, o, Vector3(-0.1, 1.45, -1.27), Vector3(0.25, 1.5, -1.4), 0.03, 0.03, IRON, Boxes.METAL)
	for e: Array in [[-0.62, 0.62, 2.52, 0.2], [0.0, 0.7, 2.59, 0.0], [0.62, 0.62, 2.52, -0.2]]:
		b(bx, o, Vector3(e[0], e[2], -1.68), Vector3(e[1], 0.05, 1.5 - absf(e[3]) * 0.1), BLACK, Boxes.PLAIN, Vector3(0, 0, e[3]))
	# collision: running gear and boiler, stack, cab up to the window sills, its roof
	solid(lv, o, Vector3(0, 0.55, 0.0), Vector3(1.5, 1.05, 3.9))
	solid(lv, o, Vector3(0, 1.36, 0.45), Vector3(0.78, 0.8, 2.9))
	solid(lv, o, Vector3(0, 2.2, 1.5), Vector3(0.4, 0.86, 0.4))
	solid(lv, o, Vector3(0, 0.5, 2.1), Vector3(1.2, 0.6, 0.4))
	solid(lv, o, Vector3(0, 1.26, -1.68), Vector3(1.66, 0.8, 1.24))
	solid(lv, o, Vector3(0, 2.54, -1.68), Vector3(1.8, 0.14, 1.48))
	for s: float in [-1.0, 1.0]:
		solid(lv, o, Vector3(s * 0.8, 2.06, -1.65), Vector3(0.06, 0.84, 0.09))
	solid(lv, o, Vector3(0, 2.05, -1.1), Vector3(1.6, 0.86, 0.06))


## A bogie of two axles at z.
static func _truck(bx: Boxes, o: Transform3D, z: float) -> void:
	for s: float in [-1.0, 1.0]:
		for dz: float in [-0.33, 0.33]:
			rod(bx, o, Vector3(s * 0.46, 0.44, z + dz), 0.24, 0.09, 0, IRON, Boxes.METAL)
			rod(bx, o, Vector3(s * 0.485, 0.44, z + dz), 0.09, 0.12, 0, BLACK, Boxes.METAL, 4)
		b(bx, o, Vector3(s * 0.57, 0.5, z), Vector3(0.05, 0.1, 0.92), BLACK, Boxes.METAL)
		b(bx, o, Vector3(s * 0.585, 0.42, z), Vector3(0.06, 0.2, 0.2), IRON, Boxes.METAL)
	for dz: float in [-0.33, 0.33]:
		rod(bx, o, Vector3(0, 0.44, z + dz), 0.045, 0.9, 0, IRON, Boxes.METAL, 4)
	b(bx, o, Vector3(0, 0.55, z), Vector3(1.1, 0.12, 0.2), DARK_WOOD, Boxes.PLANKS)


static func _tender(lv: Level, bx: Boxes, o: Transform3D, rng: RandomNumberGenerator) -> void:
	for s: float in [-1.0, 1.0]:
		for z: float in [-0.5, 0.5]:
			rod(bx, o, Vector3(s * 0.46, 0.44, z), 0.24, 0.09, 0, IRON, Boxes.METAL)
			rod(bx, o, Vector3(s * 0.48, 0.44, z), 0.16, 0.08, 0, WHEEL)
		b(bx, o, Vector3(s * 0.6, 0.52, 0), Vector3(0.06, 0.14, 1.4), BLACK, Boxes.METAL)
		b(bx, o, Vector3(s * 0.74, 1.13, 0), Vector3(0.06, 0.66, 1.7), BOILER, Boxes.METAL)
		b(bx, o, Vector3(s * 0.755, 1.44, 0), Vector3(0.07, 0.05, 1.74), BRASS, Boxes.METAL)
		b(bx, o, Vector3(s * 0.765, 0.86, 0), Vector3(0.03, 0.04, 1.6), BRASS, Boxes.METAL)
	for z: float in [-0.5, 0.5]:
		rod(bx, o, Vector3(0, 0.44, z), 0.045, 0.9, 0, IRON, Boxes.METAL, 4)
	b(bx, o, Vector3(0, 0.74, 0), Vector3(1.56, 0.12, 1.76), DARK_WOOD, Boxes.PLANKS)
	b(bx, o, Vector3(0, 1.12, -0.83), Vector3(1.42, 0.65, 0.05), BOILER, Boxes.METAL)
	b(bx, o, Vector3(0, 1.0, 0.1), Vector3(1.4, 0.4, 1.4), BLACK, Boxes.METAL)
	# split firewood, stacked across
	for row in 3:
		for k in 7 - row:
			var z := -0.66 + row * 0.1 + k * 0.205
			var s := rng.randf_range(0.15, 0.2)
			b(bx, o, Vector3(rng.randf_range(-0.05, 0.05), 1.27 + row * 0.16, z), Vector3(rng.randf_range(1.1, 1.3), s, s), Boxes.jit(Color(0.52, 0.37, 0.23), 0.16), Boxes.PLANKS,
					Vector3(rng.randf_range(0, 1.5), rng.randf_range(-0.07, 0.07), rng.randf_range(-0.03, 0.03)))
	solid(lv, o, Vector3(0, 0.86, 0), Vector3(1.56, 1.2, 1.76))
	solid(lv, o, Vector3(0, 1.56, 0), Vector3(1.2, 0.3, 1.3))


## The boxcar: 4.2 x 2 m, open on both sides, a running board on the roof.
static func _boxcar(lv: Level, bx: Boxes, o: Transform3D) -> void:
	var hl: float = LEN.box / 2.0
	_truck(bx, o, -1.3)
	_truck(bx, o, 1.3)
	b(bx, o, Vector3(0, FL - 0.06, 0), Vector3(2.0, 0.12, 2 * hl), WOOD, Boxes.PLANKS)
	for s: float in [-1.0, 1.0]:
		b(bx, o, Vector3(s * 0.9, FL - 0.19, 0), Vector3(0.12, 0.16, 2 * hl - 0.04), DARK_WOOD, Boxes.PLANKS)
		b(bx, o, Vector3(0, FL - 0.18, s * (hl - 0.08)), Vector3(1.68, 0.14, 0.13), DARK_WOOD, Boxes.PLANKS)
		# truss rod under the sill
		bar(bx, o, Vector3(s * 0.82, 0.6, -0.8), Vector3(s * 0.82, 0.42, -0.35), 0.025, 0.025, IRON, Boxes.METAL)
		bar(bx, o, Vector3(s * 0.82, 0.42, -0.35), Vector3(s * 0.82, 0.42, 0.35), 0.025, 0.025, IRON, Boxes.METAL)
		bar(bx, o, Vector3(s * 0.82, 0.42, 0.35), Vector3(s * 0.82, 0.6, 0.8), 0.025, 0.025, IRON, Boxes.METAL)
	var wl := hl - DOOR
	for s: float in [-1.0, 1.0]:
		for e: float in [-1.0, 1.0]:       # side walls either side of the door
			var c := Vector3(s * 0.97, (FL + TOP + 0.1) / 2.0, e * (DOOR + wl / 2.0))
			var z := Vector3(0.06, TOP + 0.1 - FL, wl)
			b(bx, o, c, z, CAR, Boxes.PLANKS)
			solid(lv, o, c, z)
			b(bx, o, Vector3(s * 0.985, (FL + TOP) / 2.0, e * (DOOR + 0.02)), Vector3(0.1, TOP - FL - 0.02, 0.07), Boxes.dark(CAR, 0.7), Boxes.PLANKS)
			b(bx, o, Vector3(s * 0.99, (FL + TOP) / 2.0, e * (hl - 0.03)), Vector3(0.09, TOP - FL + 0.05, 0.1), Boxes.dark(CAR, 0.7), Boxes.PLANKS)
		b(bx, o, Vector3(s * 0.97, TOP + 0.05, 0), Vector3(0.056, 0.1, 2 * DOOR), CAR, Boxes.PLANKS)
		b(bx, o, Vector3(s * 0.95, FL + 0.01, 0), Vector3(0.13, 0.03, 2 * DOOR - 0.02), IRON, Boxes.METAL)      # sill plate
		# door leaf slid open on its rail
		b(bx, o, Vector3(s * 1.085, TOP + 0.03, 0.62), Vector3(0.035, 0.05, 2.96), IRON, Boxes.METAL)
		b(bx, o, Vector3(s * 1.07, (FL + TOP) / 2.0, DOOR + 0.72), Vector3(0.05, TOP - FL + 0.02, 1.3), Boxes.dark(CAR, 0.88), Boxes.PLANKS)
		for y: float in [FL + 0.18, TOP - 0.2]:
			b(bx, o, Vector3(s * 1.1, y, DOOR + 0.72), Vector3(0.03, 0.11, 1.26), Boxes.dark(CAR, 0.66), Boxes.PLANKS)
		bar(bx, o, Vector3(s * 1.1, FL + 0.25, DOOR + 0.15), Vector3(s * 1.1, TOP - 0.27, DOOR + 1.28), 0.026, 0.1, Boxes.dark(CAR, 0.68), Boxes.PLANKS)
		b(bx, o, Vector3(s * 1.11, 1.85, DOOR + 0.17), Vector3(0.04, 0.2, 0.05), IRON, Boxes.METAL)
		# end wall, its ribs, the grab irons at one corner
		b(bx, o, Vector3(0, (FL + TOP + 0.1) / 2.0, s * (hl - 0.045)), Vector3(1.88, TOP + 0.1 - FL, 0.06), CAR, Boxes.PLANKS)
		solid(lv, o, Vector3(0, (FL + TOP + 0.1) / 2.0, s * (hl - 0.045)), Vector3(2.0, TOP + 0.1 - FL, 0.06))
		for x: float in [-0.45, 0.45]:
			b(bx, o, Vector3(x, (FL + TOP) / 2.0, s * (hl - 0.01)), Vector3(0.09, TOP - FL, 0.05), Boxes.dark(CAR, 0.72), Boxes.PLANKS)
		# gable under the roof
		b(bx, o, Vector3(0, TOP + 0.15, s * (hl - 0.05)), Vector3(1.2, 0.14, 0.03), CAR, Boxes.PLANKS)
		# roof half, sloping to the side
		b(bx, o, Vector3(s * 0.55, TOP + 0.185, 0), Vector3(1.14, 0.05, 2 * hl + 0.16), Color(0.34, 0.27, 0.23), Boxes.PLANKS, Vector3(0, 0, -s * 0.12))
	for k in 5:                                # grab irons: a ladder up one corner
		b(bx, o, Vector3(0.76, 1.15 + k * 0.42, -hl - 0.03), Vector3(0.36, 0.025, 0.025), IRON, Boxes.METAL)
	for x: float in [0.59, 0.93]:
		b(bx, o, Vector3(x, 2.0, -hl - 0.015), Vector3(0.03, 1.9, 0.04), IRON, Boxes.METAL)
	b(bx, o, Vector3(0, ROOF_Y - 0.025, 0), Vector3(0.5, 0.05, 2 * hl + 0.1), WOOD, Boxes.PLANKS)
	for k in 5:
		b(bx, o, Vector3(0, ROOF_Y - 0.075, -hl + 0.2 + k * (2 * hl - 0.4) / 4.0), Vector3(0.44, 0.07, 0.07), DARK_WOOD, Boxes.PLANKS)
	b(bx, o, Vector3(-0.55, ROOF_Y + 0.1, -hl + 0.18), Vector3(0.03, 0.5, 0.03), IRON, Boxes.METAL)     # brake wheel
	rod(bx, o, Vector3(-0.55, ROOF_Y + 0.36, -hl + 0.18), 0.17, 0.03, 1, IRON, Boxes.METAL)
	solid(lv, o, Vector3(0, FL - 0.25, 0), Vector3(2.0, 0.5, 2 * hl))
	solid(lv, o, Vector3(0, TOP + 0.15, 0), Vector3(2.16, 0.1, 2 * hl + 0.1))
	solid(lv, o, Vector3(0, ROOF_Y - 0.1, 0), Vector3(0.9, 0.2, 2 * hl + 0.1))


## Two planks and cleats from the ground up to the boxcar floor on the road side; a box to step on at the other door.
static func _ramp(lv: Level, bx: Boxes, o: Transform3D) -> void:
	var foot := Vector3(2.5, 0.0, 0)
	var head := Vector3(0.99, FL, 0)
	var a := atan2(FL, foot.x - head.x)
	var l := foot.distance_to(head)
	var n := Vector3(sin(a), cos(a), 0)
	var mid := (foot + head) / 2.0 - n * 0.035
	for s: float in [-1.0, 1.0]:
		b(bx, o, mid + Vector3(0, 0, s * 0.31), Vector3(l + 0.03, 0.07, 0.58), Boxes.jit(WOOD, 0.08), Boxes.PLANKS, Vector3(0, 0, -a))
	for k in 5:
		b(bx, o, head.lerp(foot, 0.12 + k * 0.18) + n * 0.012, Vector3(0.06, 0.035, 1.12), DARK_WOOD, Boxes.PLANKS, Vector3(0, 0, -a))
	solid(lv, o, mid, Vector3(l + 0.03, 0.07, 1.2), Vector3(0, 0, -a))
	b(bx, o, Vector3(-1.3, 0.2, 0), Vector3(0.45, 0.4, 0.8), Boxes.jit(Breakable.CRATE_C, 0.08), Boxes.CRATE)
	solid(lv, o, Vector3(-1.3, 0.2, 0), Vector3(0.45, 0.4, 0.8))


## In the boxcar: a strongbox standing open with gold in it, sacks, crates and a bottle.
static func _loot(lv: Level, bx: Boxes, o: Transform3D, rng: RandomNumberGenerator) -> void:
	var c := Vector3(-0.35, FL, -1.68)
	var green := Color(0.2, 0.25, 0.2)
	b(bx, o, c + Vector3(0, 0.03, 0), Vector3(0.74, 0.06, 0.43), green, Boxes.METAL)
	for s: float in [-1.0, 1.0]:
		b(bx, o, c + Vector3(0, 0.24, s * 0.21), Vector3(0.8, 0.44, 0.04), green, Boxes.METAL)
		b(bx, o, c + Vector3(s * 0.38, 0.245, 0), Vector3(0.05, 0.41, 0.4), green, Boxes.METAL)
		for y: float in [0.1, 0.38]:
			b(bx, o, c + Vector3(0, y, s * 0.215), Vector3(0.83, 0.05, 0.045), BLACK, Boxes.METAL)
	b(bx, o, c + Vector3(0, 0.3, 0.24), Vector3(0.12, 0.14, 0.03), BRASS, Boxes.METAL)
	b(bx, o, c + Vector3(0, 0.62, -0.23), Vector3(0.82, 0.4, 0.045), green, Boxes.METAL, Vector3(-0.22, 0, 0))     # lid
	for row in 2:
		for k in 4:
			b(bx, o, c + Vector3(-0.24 + k * 0.16, 0.2 + row * 0.075, rng.randf_range(-0.03, 0.03)), Vector3(0.13, 0.065, 0.27), Boxes.jit(GOLD, 0.05), Boxes.METAL,
					Vector3(0, rng.randf_range(-0.12, 0.12), 0))
	b(bx, o, c + Vector3(0, 0.12, 0), Vector3(0.7, 0.1, 0.37), Color(0.3, 0.12, 0.1))
	solid(lv, o, c + Vector3(0, 0.24, 0), Vector3(0.84, 0.48, 0.48))
	sack(bx, o, Vector3(0.4, FL, -1.8), 0.3, 1.0)
	sack(bx, o, Vector3(0.72, FL, -1.72), 1.2, 0.95)
	sack(bx, o, Vector3(0.6, FL, -1.42), 2.2, 0.8)
	sack(bx, o, Vector3(0.55, FL + 0.27, -1.76), 0.9, 0.75)
	crate(lv, bx, o, Vector3(-0.55, FL, 1.65), 0.62, 0.06)
	crate(lv, bx, o, Vector3(0.5, FL, 1.68), 0.55, -0.09)
	crate(lv, bx, o, Vector3(-0.52, FL + 0.62, 1.68), 0.46, 0.3)
	bottle(lv, o * Vector3(0.05, FL, 1.15))


static func _flatcar(lv: Level, bx: Boxes, o: Transform3D, rng: RandomNumberGenerator) -> void:
	var hl: float = LEN.flat / 2.0
	_truck(bx, o, -0.7)
	_truck(bx, o, 0.7)
	b(bx, o, Vector3(0, FL - 0.06, 0), Vector3(1.9, 0.12, 2 * hl), WOOD, Boxes.PLANKS)
	for s: float in [-1.0, 1.0]:
		b(bx, o, Vector3(s * 0.86, FL - 0.19, 0), Vector3(0.12, 0.16, 2 * hl - 0.04), DARK_WOOD, Boxes.PLANKS)
		b(bx, o, Vector3(0, FL - 0.18, s * (hl - 0.08)), Vector3(1.6, 0.14, 0.13), DARK_WOOD, Boxes.PLANKS)
		for z: float in [-1.05, 0.0, 1.05]:
			b(bx, o, Vector3(s * 0.98, FL + 0.12, z), Vector3(0.07, 0.6, 0.08), DARK_WOOD, Boxes.PLANKS, Vector3(0, 0, rng.randf_range(-0.04, 0.04)))
	crate(lv, bx, o, Vector3(-0.4, FL, 0.7), 0.85, 0.05)
	crate(lv, bx, o, Vector3(0.48, FL, 0.62), 0.7, -0.12)
	crate(lv, bx, o, Vector3(-0.35, FL + 0.85, 0.7), 0.6, 0.3)
	for k in 3:                                # barrels lashed down (part of the load, not loose ones)
		var p := Vector3(-0.55 + k * 0.55, FL + 0.4, -0.7)
		rod(bx, o, p, 0.25, 0.8, 1, Barrel.WOOD, Boxes.PLANKS)
		for y: float in [-0.27, 0.27]:
			rod(bx, o, p + Vector3(0, y, 0), 0.262, 0.05, 1, IRON, Boxes.METAL)
	bar(bx, o, Vector3(-0.98, FL + 0.55, -0.42), Vector3(0.98, FL + 0.55, -0.42), 0.025, 0.025, Color(0.6, 0.5, 0.35))
	solid(lv, o, Vector3(0, FL + 0.4, -0.7), Vector3(1.64, 0.8, 0.5))
	solid(lv, o, Vector3(0, FL - 0.25, 0), Vector3(1.9, 0.5, 2 * hl))
