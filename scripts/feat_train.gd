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


## A straight bar from p to q: round where it is as wide as it is high, else a flat strip.
static func bar(bx: Boxes, o: Transform3D, p: Vector3, q: Vector3, w: float, h: float, col: Color, mat := 0) -> void:
	if absf(w - h) < 0.001:
		round_bar(bx, o, p, q, w * 0.56, w * 0.56, col, mat, 6)
		return
	var d := q - p
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
	bx.sharp = true
	bx.add_xf(o * Transform3D(Basis.looking_at(d, up) * Basis.from_scale(Vector3(w, h, d.length())), (p + q) / 2.0), col, mat)
	bx.sharp = false


## A box with hard edges (small parts: 12 triangles).
static func bs(bx: Boxes, o: Transform3D, c: Vector3, s: Vector3, col: Color, mat := 0, rot := Vector3.ZERO) -> void:
	bx.sharp = true
	b(bx, o, c, s, col, mat, rot)
	bx.sharp = false


## A round bar from p to q, which may taper. caps: 1 closes it at p, 2 at q, 3 both.
static func round_bar(bx: Boxes, o: Transform3D, p: Vector3, q: Vector3, r0: float, r1: float, col: Color, mat := Boxes.METAL, sides := 8, caps := 3, cut := Color(0, 0, 0, 0)) -> void:
	Houses._bar(bx, o * p, o * q, r0, r1, col, mat, sides, caps, cut)


## A round bar of radius r along an axis (0 x, 1 y, 2 z), its middle at c; m: half its number of sides.
static func rod(bx: Boxes, o: Transform3D, c: Vector3, r: float, length: float, axis: int, col: Color, mat := 0, m := 6) -> void:
	var d := Vector3.ZERO
	d[axis] = length / 2.0
	round_bar(bx, o, c - d, c + d, r, r, col, mat, m * 2)


## A turned part standing at c: profile [[height, radius], ...].
static func turned(bx: Boxes, o: Transform3D, c: Vector3, profile: Array, col: Color, mat := Boxes.METAL, sides := 14) -> void:
	Houses._turn(bx, o * c, profile, col, mat, sides)


## A band round an axis (0 x, 2 z) through c, from radius r0 to r1, w wide. from, to: only a part of the way round.
static func hoop(bx: Boxes, o: Transform3D, c: Vector3, axis: int, r0: float, r1: float, w: float, col: Color, mat := Boxes.METAL, n := 16, from := 0.0, to := TAU) -> void:
	var frames := []
	var along := o.basis.x if axis == 0 else o.basis.z
	for k in n + 1:
		var a := lerpf(from, to, float(k) / n)
		var d := Vector3(0, cos(a), sin(a)) if axis == 0 else Vector3(cos(a), sin(a), 0)
		frames.append([o * c, o.basis * d, along])
	var e := w / 2.0
	Houses._sweep(bx, frames, PackedVector2Array([Vector2(r0, -e), Vector2(r1, -e), Vector2(r1, e), Vector2(r0, e), Vector2(r0, -e)]), col, mat, false, to - from < TAU - 0.01)


## A spoked wheel standing in the y-z plane: iron tyre, felloe, twelve spokes and a turned hub.
static func wheel(bx: Boxes, o: Transform3D, c: Vector3, r: float, w: float, col: Color, tyre: Color, mat := 0) -> void:
	if mat == 0:
		mat = Boxes.OLDWOOD
	var x := Vector3.RIGHT
	hoop(bx, o, c, 0, r - 0.03, r, w, tyre, Boxes.METAL, 20)
	hoop(bx, o, c, 0, r - 0.095, r - 0.028, w * 0.85, col, mat, 20)
	for k in 12:
		var d := Vector3(0, cos(k * TAU / 12.0), sin(k * TAU / 12.0))
		round_bar(bx, o, c + d * r * 0.12, c + d * (r - 0.08), w * 0.27, w * 0.2, col, mat, 6, 0)
	round_bar(bx, o, c - x * w * 0.7, c + x * w * 0.7, r * 0.2, r * 0.2, col, mat, 10)
	round_bar(bx, o, c - x * w * 0.95, c + x * w * 0.95, r * 0.11, r * 0.11, tyre, Boxes.METAL, 8)


## An iron wheel for a rail on side s: tread, flange on the inside, a dished middle and its hub.
static func rail_wheel(bx: Boxes, o: Transform3D, c: Vector3, s: float, r: float, web: Color) -> void:
	var x := Vector3.RIGHT * s
	hoop(bx, o, c, 0, r * 0.78, r, 0.085, IRON, Boxes.METAL, 14)
	round_bar(bx, o, c - x * 0.035, c - x * 0.056, r + 0.028, r + 0.02, IRON, Boxes.METAL, 14)
	round_bar(bx, o, c - x * 0.02, c + x * 0.018, r * 0.8, r * 0.8, web, Boxes.METAL, 14, 2)
	round_bar(bx, o, c + x * 0.01, c + x * 0.07, r * 0.36, r * 0.26, web, Boxes.METAL, 10, 2)


## A chipped stone, like the rubble under the canyon walls; r: half its size.
static func stone(bx: ChunkBoxes, o: Transform3D, c: Vector3, r: Vector3, col: Color, rng: RandomNumberGenerator) -> void:
	var at := o * c + Vector3.UP * bx.lift
	var s := Rocks.Soup.new()
	Rocks.stone(s, at, r, col, rng)
	s.put(bx._tile(at), Boxes.STONE)


## A face for lettering on side s of a car: x out from the middle, its middle at z.
static func side_face(o: Transform3D, s: float, x: float, z: float) -> Dictionary:
	var n := o.basis.x * s
	return {"c": o * Vector3(s * x, 0, z), "t": Vector3.UP.cross(n), "n": n}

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
	bx.add_loft(Boxes.loft([[0, 0.0, 0, 0.2, 0.18], [0, 0.03, 0, 0.31, 0.28], [0, 0.13, 0, 0.36, 0.32], [0.005, 0.24, 0, 0.31, 0.27], [0.01, 0.31, 0, 0.19, 0.17], [0.01, 0.36, 0, 0.09, 0.09],
		[0.015, 0.39, 0, 0.1, 0.1], [0.025, 0.45, 0.01, 0.18, 0.15], [0.025, 0.452, 0.01, 0.12, 0.1]], col, Boxes.CLOTH, 2.4, 10), s)
	bx.add_loft(Boxes.loft([[0.01, 0.35, 0, 0.1, 0.1], [0.01, 0.36, 0, 0.12, 0.12], [0.01, 0.385, 0, 0.12, 0.12], [0.01, 0.395, 0, 0.1, 0.1]], Color(0.35, 0.22, 0.12), Boxes.LEATHER, 2.0, 8), s)


## A crate (solid, not breakable) standing at p, side s, turned by a: boards in a frame with a brace on each side.
static func crate(lv: Level, bx: Boxes, o: Transform3D, p: Vector3, s: float, a: float) -> void:
	var c := p + Vector3(0, s / 2.0, 0)
	var xf := o * Transform3D(Basis(Vector3.UP, a) * Basis.from_scale(Vector3.ONE * s), c)
	var col := Boxes.jit(Breakable.CRATE_C, 0.08)
	var bat := Boxes.dark(col, 1.12)
	bs(bx, xf, Vector3.ZERO, Vector3.ONE * 0.93, Boxes.dark(col, 0.82), Boxes.PLANKS)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			bs(bx, xf, Vector3(x * 0.445, 0, z * 0.445), Vector3(0.11, 1.0, 0.11), bat, Boxes.OLDWOOD)
			bs(bx, xf, Vector3(0, x * 0.44, z * 0.44), Vector3(0.8, 0.1, 0.1), Boxes.dark(bat, 0.95), Boxes.OLDWOOD)
			bs(bx, xf, Vector3(z * 0.435, x * 0.435, 0), Vector3(0.1, 0.1, 0.8), Boxes.dark(bat, 0.97), Boxes.OLDWOOD)
	for k in 4:
		var side := xf * Transform3D(Basis(Vector3.UP, k * PI / 2.0), Vector3.ZERO)
		bs(bx, side, Vector3(0, 0, 0.47), Vector3(0.11, 1.0, 0.03), Boxes.dark(bat, 0.92), Boxes.OLDWOOD, Vector3(0, 0, PI / 4))
	solid(lv, o, c, Vector3.ONE * s, Vector3(0, a, 0))


## A cast bar of gold on its broad side, in frame o.
static func ingot(bx: Boxes, o: Transform3D, p: Vector3, a: float) -> void:
	var s := o * Transform3D(Basis(Vector3.UP, a), p)
	Houses._sweep(bx, [[s * Vector3(0, 0, -0.13), s.basis.x, Vector3.UP], [s * Vector3(0, 0, 0.13), s.basis.x, Vector3.UP]],
		PackedVector2Array([Vector2(-0.066, 0.0), Vector2(0.066, 0.0), Vector2(0.046, 0.064), Vector2(-0.046, 0.064), Vector2(-0.066, 0.0)]), Boxes.jit(GOLD, 0.05), Boxes.BRASS, false, true)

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
		for s: float in [-1.0, 1.0]:
			round_bar(bx, o, Vector3(s * 0.035, 0.6, zc - 0.11), Vector3(s * 0.035, 0.6, zc + 0.11), 0.014, 0.014, IRON, Boxes.METAL, 6)
			b(bx, o, Vector3(0, 0.6, zc + s * 0.17), Vector3(0.18, 0.15, 0.14), BLACK, Boxes.METAL)
			round_bar(bx, o, Vector3(0, 0.5, zc + s * 0.12), Vector3(0, 0.72, zc + s * 0.12), 0.016, 0.016, IRON, Boxes.METAL, 6)
			round_bar(bx, o, Vector3(0, 0.715, zc + s * 0.12), Vector3(0, 0.735, zc + s * 0.12), 0.03, 0.03, IRON, Boxes.METAL, 8)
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
	# a low bed of gravel, sleepers of rough timber, rails with a foot and a head, spiked down
	var ends := []
	for z: float in [-L / 2.0 + 0.15, L / 2.0 - 0.15]:
		ends.append([o * Vector3(0, 0, z), o.basis.x, Vector3.UP])
	Houses._sweep(bx, ends, PackedVector2Array([Vector2(1.02, -0.02), Vector2(0.92, 0.024), Vector2(0.4, 0.034), Vector2(-0.4, 0.034), Vector2(-0.92, 0.024), Vector2(-1.02, -0.02)]), Boxes.jit(GRAVEL, 0.03), Boxes.STONE)
	var n := int((L - 0.4) / 0.52)
	for k in n:
		var z := lerpf(-L / 2.0 + 0.35, L / 2.0 - 0.35, float(k) / (n - 1))
		var x := rng.randf_range(-0.05, 0.05)
		var w := rng.randf_range(1.42, 1.6)
		b(bx, o, Vector3(x, 0.045, z), Vector3(w, 0.12, 0.2), Boxes.jit(DARK_WOOD, 0.14), Boxes.OLDWOOD, Vector3(0, rng.randf_range(-0.05, 0.05), 0))
		for s: float in [-1.0, 1.0]:
			bs(bx, o, Vector3(s * 0.52, 0.113, z + 0.03 * s), Vector3(0.035, 0.03, 0.035), RAIL, Boxes.METAL)
	for s: float in [-1.0, 1.0]:
		var run := []
		for z: float in [-L / 2.0 + 0.25, L / 2.0 - 0.25]:
			run.append([o * Vector3(s * 0.46, 0, z), o.basis.x, Vector3.UP])
		Houses._sweep(bx, run, PackedVector2Array([Vector2(-0.058, 0.1), Vector2(0.058, 0.1), Vector2(0.056, 0.116), Vector2(0.013, 0.13), Vector2(0.013, 0.165), Vector2(0.03, 0.175), Vector2(0.026, 0.2),
			Vector2(-0.026, 0.2), Vector2(-0.03, 0.175), Vector2(-0.013, 0.165), Vector2(-0.013, 0.13), Vector2(-0.056, 0.116), Vector2(-0.058, 0.1)]), RAIL, Boxes.METAL, false, true)


## Logs and rocks across the rails: this is how they stopped it.
static func _blockade(lv: Level, bx: ChunkBoxes, o: Transform3D, rng: RandomNumberGenerator, z0: float, z1: float) -> void:
	var z := minf(z0 + 0.35, z1 - 0.3)
	for e: Array in [[z, 0.36, 0.17, 1.9, 0.05], [z + 0.3, 0.34, 0.15, 1.75, -0.12], [z + 0.13, 0.62, 0.14, 1.6, 0.16]]:
		if float(e[0]) + 0.15 > z1 + 0.15:
			continue
		var lg := o * Transform3D(Basis(Vector3.UP, e[4]) * Basis(Vector3.BACK, rng.randf_range(-0.05, 0.05)), Vector3(rng.randf_range(-0.1, 0.1), e[1], e[0]))
		var bark := Boxes.jit(Color(0.38, 0.27, 0.18), 0.08)
		var h := float(e[3]) / 2.0
		round_bar(bx, lg, Vector3(-h, 0, 0), Vector3(h, 0.0, 0), e[2], float(e[2]) * 0.86, bark, Boxes.OLDWOOD, 11, 3, Color(0.72, 0.55, 0.35))
		for q: Array in [[-0.42, 0.9], [0.25, 2.4], [0.6, -0.4]]:      # where the branches were cut off
			var d := Vector3(0.25, sin(q[1]), cos(q[1]))
			var at := Vector3(h * float(q[0]), 0, 0)
			round_bar(bx, lg, at + d * float(e[2]) * 0.7, at + d * (float(e[2]) + 0.07), 0.04, 0.03, bark, Boxes.OLDWOOD, 7, 2, Color(0.7, 0.54, 0.35))
	for k in 5:
		var s := rng.randf_range(0.28, 0.5)
		var at := Vector3(rng.randf_range(-0.95, 0.95), s * 0.3, z1 - 0.3 + rng.randf_range(-0.15, 0.1))
		var tone := rng.randf_range(0.9, 1.05)
		rng.randf()   # (as many throws as ever: what comes after them stays put)
		rng.randf_range(-0.4, 0.4)
		_rubble(bx, o, at, Vector3(s * 0.66, s * 0.55, s * 0.58), tone, k)
	solid(lv, o, Vector3(0, 0.38, (z - 0.17 + z1) / 2.0), Vector3(1.9, 0.76, z1 - z + 0.17))


## A piece of fallen canyon rock with its own dice.
static func _rubble(bx: ChunkBoxes, o: Transform3D, at: Vector3, r: Vector3, tone: float, k: int) -> void:
	var g := RandomNumberGenerator.new()
	g.seed = hash(at) + k
	stone(bx, o, at, r, Boxes.dark(Rocks.LAYERS[g.randi() % 4], tone), g)


## The rockslide the track disappears under behind the last car, x from -w to 1.3.
static func _slide(lv: Level, bx: ChunkBoxes, o: Transform3D, rng: RandomNumberGenerator, z0: float, z1: float, w: float) -> void:
	var room := z0 - z1
	var mid := (1.3 - w) / 2.0
	var span := 1.3 + w
	for k in 9:       # big blocks at the back, falling off to the sides
		var u := (k + 0.5) / 9.0 * 2.0 - 1.0
		var h := (1.0 - u * u * 0.75) * rng.randf_range(0.85, 1.25)
		var at := Vector3(mid + u * (span / 2.0 - 0.25), h * 0.42, z1 + 0.35 + rng.randf_range(-0.05, 0.1))
		var r := Vector3(rng.randf_range(0.55, 0.8), h, rng.randf_range(0.5, 0.7)) * 0.58
		var tone := 1.0 + rng.randf_range(-0.09, 0.09)
		rng.randf()
		rng.randf_range(-0.25, 0.25)
		_rubble(bx, o, at, r, tone, k)
		_rubble(bx, o, at + Vector3(0.2, -h * 0.25, 0.22), Vector3(0.24, h * 0.24, 0.22), tone * 0.94, k + 20)
	for k in 14:      # smaller stones in front, down onto the rails
		var s := rng.randf_range(0.14, 0.4)
		var at := Vector3(rng.randf_range(-w + 0.2, 1.2), s * 0.32, z1 + 0.55 + rng.randf() * maxf(0.1, room - 0.6))
		var tone := 1.0 + rng.randf_range(-0.1, 0.1)
		rng.randf()
		rng.randf_range(-0.5, 0.5)
		_rubble(bx, o, at, Vector3(s * 0.7, s * 0.52, s * 0.56), tone, k + 40)
	solid(lv, o, Vector3(mid, 0.45, z1 + 0.32), Vector3(span - 0.3, 0.9, 0.64))
	# one rail torn up and bent out of the stones
	var bent := []
	for q: Vector3 in [Vector3(0.46, 0.12, z1 + 1.2), Vector3(0.48, 0.2, z1 + 0.95), Vector3(0.54, 0.42, z1 + 0.6), Vector3(0.64, 0.8, z1 + 0.3)]:
		bent.append([o * q, o.basis.x, (o.basis * Vector3(0, 0.8, 0.6))])
	Houses._sweep(bx, bent, PackedVector2Array([Vector2(-0.05, -0.05), Vector2(0.05, -0.05), Vector2(0.014, -0.02), Vector2(0.03, 0.04), Vector2(-0.03, 0.04), Vector2(-0.014, -0.02), Vector2(-0.05, -0.05)]), RAIL, Boxes.METAL, false, true)


## The locomotive: 4.7 m over the cowcatcher, front at +z.
static func _loco(lv: Level, bx: Boxes, o: Transform3D) -> void:
	var M := Boxes.METAL
	var BR := Boxes.BRASS
	var bright := Color(0.62, 0.61, 0.58)
	for s: float in [-1.0, 1.0]:
		b(bx, o, Vector3(s * 0.34, 0.68, -0.1), Vector3(0.09, 0.16, 4.0), BLACK, M)
		for z: float in [-1.15, -0.2]:
			_driver(bx, o, Vector3(s * 0.47, 0.6, z), s)
		for z: float in [0.95, 1.6]:
			rail_wheel(bx, o, Vector3(s * 0.46, 0.42, z), s, 0.22, WHEEL)
		# cylinder with domed covers, the steam chest over it, piston rod in its guides, crosshead
		round_bar(bx, o, Vector3(s * 0.72, 0.62, 1.02), Vector3(s * 0.72, 0.62, 1.54), 0.18, 0.18, BOILER, M, 16, 0)
		for z: float in [1.0, 1.56]:
			round_bar(bx, o, Vector3(s * 0.72, 0.62, z - 0.03), Vector3(s * 0.72, 0.62, z + 0.03), 0.2, 0.2, BRASS, BR, 16)
		round_bar(bx, o, Vector3(s * 0.72, 0.62, 1.58), Vector3(s * 0.72, 0.62, 1.63), 0.15, 0.08, IRON, M, 14, 2)
		b(bx, o, Vector3(s * 0.72, 0.87, 1.28), Vector3(0.26, 0.17, 0.42), BLACK, M)
		bs(bx, o, Vector3(s * 0.72, 0.966, 1.28), Vector3(0.22, 0.03, 0.36), BRASS, BR)
		round_bar(bx, o, Vector3(s * 0.62, 1.0, 1.4), Vector3(s * 0.4, 1.2, 1.5), 0.05, 0.05, BLACK, M, 8, 0)
		for y: float in [0.53, 0.71]:
			bs(bx, o, Vector3(s * 0.7, y, 0.72), Vector3(0.05, 0.028, 0.56), bright, M)
		round_bar(bx, o, Vector3(s * 0.7, 0.62, 1.0), Vector3(s * 0.7, 0.62, 0.55), 0.024, 0.024, bright, M, 8, 0)
		b(bx, o, Vector3(s * 0.7, 0.62, 0.55), Vector3(0.11, 0.16, 0.14), IRON, M)
		bar(bx, o, Vector3(s * 0.665, 0.62, 0.56), Vector3(s * 0.625, 0.48, -0.2), 0.035, 0.085, bright, M)          # driving rod
		bar(bx, o, Vector3(s * 0.578, 0.48, -1.15), Vector3(s * 0.578, 0.48, -0.2), 0.03, 0.075, bright, M)            # side rod
		for z: float in [-1.15, -0.2]:
			round_bar(bx, o, Vector3(s * 0.55, 0.48, z), Vector3(s * 0.6, 0.48, z), 0.062, 0.062, bright, M, 10, 3)
			round_bar(bx, o, Vector3(s * 0.55, 0.48, z), Vector3(s * (0.63 if z < -0.5 else 0.665), 0.48, z), 0.032, 0.03, BRASS, BR, 8)
		# running board along the boiler with a brass edge, brackets, a splasher over the wheels
		bs(bx, o, Vector3(s * 0.66, 1.05, 0.2), Vector3(0.34, 0.045, 2.5), DARK_WOOD, Boxes.PLANKS)
		bs(bx, o, Vector3(s * 0.836, 1.05, 0.2), Vector3(0.024, 0.07, 2.52), BRASS, BR)
		for z: float in [-0.6, 0.35, 1.2]:
			round_bar(bx, o, Vector3(s * 0.38, 0.74, z), Vector3(s * 0.78, 1.03, z), 0.022, 0.022, IRON, M, 6, 0)
		hoop(bx, o, Vector3(s * 0.49, 0.6, -0.2), 0, 0.455, 0.475, 0.15, Boxes.dark(CAB, 1.15), M, 8, -0.32, 1.1)
		# handrail on brass posts, the sand pipe
		round_bar(bx, o, Vector3(s * 0.485, 1.6, -0.95), Vector3(s * 0.485, 1.6, 1.4), 0.013, 0.013, BRASS, BR, 6)
		for z: float in [-0.8, -0.05, 0.66, 1.36]:
			round_bar(bx, o, Vector3(s * 0.32, 1.57, z), Vector3(s * 0.5, 1.602, z), 0.012, 0.018, BRASS, BR, 6)
		round_bar(bx, o, Vector3(s * 0.12, 1.88, 0.72), Vector3(s * 0.42, 1.45, 0.6), 0.014, 0.014, IRON, M, 5, 0)
		round_bar(bx, o, Vector3(s * 0.42, 1.45, 0.6), Vector3(s * 0.47, 0.9, 0.28), 0.014, 0.014, IRON, M, 5, 0)
	for z: float in [-1.15, -0.2, 0.95, 1.6]:
		var y := 0.6 if z < 0.5 else 0.42
		round_bar(bx, o, Vector3(-0.45, y, z), Vector3(0.45, y, z), 0.05, 0.05, IRON, M, 8, 0)
	b(bx, o, Vector3(0, 0.62, 1.28), Vector3(0.9, 0.3, 0.5), BLACK, M)         # saddle under the smokebox
	bx.add_loft(Boxes.loft([[0, 0.72, 1.45, 0.66, 0.62], [0, 0.85, 1.45, 0.46, 0.56], [0, 1.0, 1.45, 0.52, 0.56], [0, 1.1, 1.45, 0.62, 0.56]], BLACK, M, 6.0, 12), o)
	bs(bx, o, Vector3(0, 0.82, -0.75), Vector3(0.56, 0.5, 0.95), BLACK, M)     # firebox between the wheels
	# boiler: firebox end, the slope down to the barrel, brass bands, smokebox with its door
	var Y := 1.36
	round_bar(bx, o, Vector3(0, 1.38, -1.17), Vector3(0, 1.38, -0.62), 0.46, 0.46, BOILER, M, 20, 1)
	round_bar(bx, o, Vector3(0, 1.38, -0.62), Vector3(0, Y, -0.42), 0.46, 0.4, BOILER, M, 20, 0)
	round_bar(bx, o, Vector3(0, Y, -0.42), Vector3(0, Y, 1.2), 0.4, 0.4, BOILER, M, 20, 0)
	for z: float in [-0.4, 0.02, 0.44, 0.86, 1.18]:
		round_bar(bx, o, Vector3(0, Y, z - 0.022), Vector3(0, Y, z + 0.022), 0.411, 0.411, BRASS, BR, 20)
	for z: float in [-0.98, -0.64]:
		round_bar(bx, o, Vector3(0, 1.38, z - 0.022), Vector3(0, 1.38, z + 0.022), 0.471, 0.471, BRASS, BR, 20)
	round_bar(bx, o, Vector3(0, Y, 1.2), Vector3(0, Y, 1.84), 0.43, 0.43, BLACK, M, 20)
	hoop(bx, o, Vector3(0, Y, 1.845), 2, 0.36, 0.442, 0.04, IRON, M, 20)
	for k in 14:
		var a := (k + 0.5) * TAU / 14.0
		round_bar(bx, o, Vector3(cos(a) * 0.4, Y + sin(a) * 0.4, 1.86), Vector3(cos(a) * 0.4, Y + sin(a) * 0.4, 1.875), 0.014, 0.009, IRON, M, 5, 2)
	round_bar(bx, o, Vector3(0, Y, 1.84), Vector3(0, Y, 1.875), 0.33, 0.31, IRON, M, 18, 2)
	round_bar(bx, o, Vector3(0, Y, 1.875), Vector3(0, Y, 1.915), 0.29, 0.15, BLACK, M, 18, 2)
	for y: float in [1.24, 1.48]:
		bs(bx, o, Vector3(-0.17, y, 1.895), Vector3(0.36, 0.04, 0.05), IRON, M)
	round_bar(bx, o, Vector3(-0.35, 1.17, 1.89), Vector3(-0.35, 1.55, 1.89), 0.02, 0.02, IRON, M, 7)
	round_bar(bx, o, Vector3(0, Y, 1.91), Vector3(0, Y, 1.935), 0.1, 0.1, BRASS, BR, 14)       # the number plate
	round_bar(bx, o, Vector3(0, Y, 1.93), Vector3(0, Y, 1.942), 0.078, 0.078, Color(0.3, 0.09, 0.07), M, 14, 2)
	_star(bx, o, Vector3(0, Y, 1.944), 0.066, BRASS)
	# the diamond stack: a flared foot, a pipe, the wide spark catcher
	turned(bx, o, Vector3(0, 0, 1.5), [[1.73, 0.235], [1.77, 0.225], [1.81, 0.15], [1.87, 0.128], [2.08, 0.128], [2.14, 0.145]], BLACK, M, 16)
	turned(bx, o, Vector3(0, 0, 1.5), [[2.12, 0.15], [2.2, 0.17], [2.46, 0.325], [2.475, 0.33]], BLACK, M, 16)
	turned(bx, o, Vector3(0, 0, 1.5), [[2.47, 0.33], [2.475, 0.345], [2.505, 0.345], [2.51, 0.33]], BRASS, BR, 16)
	turned(bx, o, Vector3(0, 0, 1.5), [[2.505, 0.33], [2.52, 0.325], [2.645, 0.21], [2.665, 0.205]], BLACK, M, 16)
	turned(bx, o, Vector3(0, 0, 1.5), [[2.09, 0.14], [2.1, 0.155], [2.13, 0.155], [2.14, 0.14]], BRASS, BR, 16)
	round_bar(bx, o, Vector3(0, 2.664, 1.5), Vector3(0, 2.669, 1.5), 0.17, 0.17, Color(0.04, 0.04, 0.04), 0, 14, 2)
	# sand box and steam dome: a flared skirt, brass belts, a rounded cap; whistle and valve on the steam dome
	for e: Array in [[-0.3, 0.2, 0.36], [0.72, 0.165, 0.28]]:
		var r: float = e[1]
		var h: float = e[2]
		turned(bx, o, Vector3(0, 1.7, e[0]), [[-0.05, r + 0.075], [0.03, r + 0.055], [0.07, r + 0.01], [0.09, r], [h, r]], BOILER, M, 16)
		turned(bx, o, Vector3(0, 1.7, e[0]), [[0.075, r + 0.005], [0.08, r + 0.025], [0.105, r + 0.025], [0.11, r + 0.005]], BRASS, BR, 16)
		turned(bx, o, Vector3(0, 1.7, e[0]), [[h - 0.01, r + 0.01], [h, r + 0.035], [h + 0.025, r + 0.035], [h + 0.035, r + 0.005]], BRASS, BR, 16)
		turned(bx, o, Vector3(0, 1.7, e[0]), [[h + 0.02, r * 0.97], [h + 0.07, r * 0.86], [h + 0.11, r * 0.58], [h + 0.125, r * 0.24]], BOILER, M, 16)
	turned(bx, o, Vector3(0.05, 2.15, -0.3), [[0.0, 0.03], [0.04, 0.016], [0.07, 0.016], [0.075, 0.036], [0.17, 0.036], [0.19, 0.02], [0.21, 0.01]], BRASS, BR, 9)
	turned(bx, o, Vector3(-0.07, 2.14, -0.3), [[0.0, 0.025], [0.1, 0.02], [0.105, 0.03], [0.13, 0.025]], BRASS, BR, 8)
	# the bell in its yoke
	for s: float in [-1.0, 1.0]:
		round_bar(bx, o, Vector3(s * 0.16, 1.72, 0.22), Vector3(s * 0.135, 2.06, 0.22), 0.024, 0.018, IRON, M, 6, 0)
	round_bar(bx, o, Vector3(-0.17, 2.06, 0.22), Vector3(0.17, 2.06, 0.22), 0.02, 0.02, IRON, M, 7)
	turned(bx, o, Vector3(0, 1.86, 0.22), [[0.0, 0.112], [0.012, 0.114], [0.03, 0.098], [0.08, 0.075], [0.14, 0.064], [0.17, 0.045], [0.185, 0.018], [0.2, 0.016]], BRASS, BR, 14)
	round_bar(bx, o, Vector3(0, 1.83, 0.22), Vector3(0, 1.87, 0.22), 0.022, 0.016, IRON, M, 7)
	# the headlamp: a painted box with a little chimney, a big round glass, on a shelf with curled brackets
	bs(bx, o, Vector3(0, 1.82, 1.9), Vector3(0.3, 0.03, 0.34), IRON, M)
	for s: float in [-1.0, 1.0]:
		hoop(bx, o, Vector3(s * 0.11, 1.72, 1.98), 0, 0.075, 0.095, 0.025, IRON, M, 6, 0.0, PI)
	b(bx, o, Vector3(0, 1.975, 1.89), Vector3(0.28, 0.28, 0.25), Boxes.dark(CAB, 1.25), M)
	bs(bx, o, Vector3(0, 2.13, 1.89), Vector3(0.33, 0.03, 0.3), BRASS, BR)
	turned(bx, o, Vector3(0, 2.14, 1.87), [[0.0, 0.06], [0.05, 0.05], [0.055, 0.075], [0.075, 0.07], [0.1, 0.03]], BLACK, M, 10)
	hoop(bx, o, Vector3(0, 1.975, 2.02), 2, 0.095, 0.128, 0.05, BRASS, BR, 16)
	round_bar(bx, o, Vector3(0, 1.975, 2.0), Vector3(0, 1.975, 2.03), 0.1, 0.09, Color(0.86, 0.84, 0.72), M, 14, 2)
	for s: float in [-1.0, 1.0]:
		_star(bx, o * Transform3D(Basis(Vector3.UP, s * PI / 2.0), Vector3(s * 0.142, 1.975, 1.89)), Vector3.ZERO, 0.08, GOLD)
	# buffer beam, coupling bar, cowcatcher: slats sweeping forward and down to a point
	b(bx, o, Vector3(0, 0.72, 1.92), Vector3(1.5, 0.2, 0.14), CAB, Boxes.OLDWOOD)
	bs(bx, o, Vector3(0, 0.845, 1.78), Vector3(1.3, 0.05, 0.36), DARK_WOOD, Boxes.PLANKS)
	for s: float in [-1.0, 1.0]:
		for x: float in [0.42, 0.62]:
			round_bar(bx, o, Vector3(s * x, 0.72, 1.98), Vector3(s * x, 0.72, 2.005), 0.028, 0.02, BRASS, BR, 7, 2)
	for k in 13:
		var x := (k - 6) * 0.108
		var zt := 2.34 - absf(x) * 0.58
		var top := Vector3(x * 0.92, 0.64, 1.97)
		var mid := Vector3(x * 0.97, 0.42, lerpf(1.97, zt, 0.42))
		round_bar(bx, o, top, mid, 0.026, 0.028, CAB, Boxes.OLDWOOD, 6, 1)
		round_bar(bx, o, mid, Vector3(x, 0.25, zt), 0.028, 0.03, CAB, Boxes.OLDWOOD, 6, 2)
	for s: float in [-1.0, 1.0]:
		bar(bx, o, Vector3(s * 0.7, 0.25, 1.95), Vector3(-s * 0.01, 0.25, 2.37), 0.07, 0.075, Boxes.dark(CAB, 0.8), Boxes.OLDWOOD)
	round_bar(bx, o, Vector3(0, 0.66, 2.0), Vector3(0, 0.4, 2.38), 0.022, 0.022, IRON, M, 6)
	_cab(bx, o)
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


## A driving wheel on side s: steel tyre and flange, red rim and spokes, a counterweight opposite the crank pin.
static func _driver(bx: Boxes, o: Transform3D, c: Vector3, s: float) -> void:
	var x := Vector3.RIGHT * s
	hoop(bx, o, c, 0, 0.362, 0.4, 0.1, IRON, Boxes.METAL, 20)
	hoop(bx, o, c - x * 0.045, 0, 0.36, 0.426, 0.02, IRON, Boxes.METAL, 20)
	hoop(bx, o, c, 0, 0.315, 0.364, 0.08, WHEEL, Boxes.METAL, 20)
	for k in 12:
		var d := Vector3(0, cos((k + 0.5) * TAU / 12.0), sin((k + 0.5) * TAU / 12.0))
		round_bar(bx, o, c + d * 0.06, c + d * 0.325, 0.025, 0.018, WHEEL, Boxes.METAL, 6, 0)
	hoop(bx, o, c + x * 0.005, 0, 0.2, 0.33, 0.085, Boxes.dark(WHEEL, 0.9), Boxes.METAL, 6, -0.75, 0.75)
	round_bar(bx, o, c - x * 0.05, c + x * 0.055, 0.09, 0.085, WHEEL, Boxes.METAL, 12, 2)
	round_bar(bx, o, c - Vector3(0, 0.12, 0) - x * 0.02, c - Vector3(0, 0.12, 0) + x * 0.055, 0.06, 0.055, WHEEL, Boxes.METAL, 10, 2)
	round_bar(bx, o, c + x * 0.05, c + x * 0.066, 0.045, 0.035, IRON, Boxes.METAL, 8, 2)


## A five-pointed star of radius r standing at c in the x-y plane, its ridges towards +z.
static func _star(bx: Boxes, o: Transform3D, c: Vector3, r: float, col: Color) -> void:
	var to := Houses._tile(bx, o * c)
	var mid := o * (c + Vector3(0, 0, r * 0.22))
	for k in 5:
		var a := PI / 2.0 + k * TAU / 5.0
		for h: float in [-1.0, 1.0]:
			var tip := o * (c + Vector3(cos(a), sin(a), 0) * r)
			var dip := o * (c + Vector3(cos(a + h * PI / 5.0), sin(a + h * PI / 5.0), 0) * r * 0.42)
			to.add_quad(mid, tip, dip, mid, o.basis.z, col, Vector2(Boxes.BRASS * 10 + 0.5, 0.5))
	if to != bx:
		to.lift = 0.0


## A curved roof along z from z0 to z1: hw half its width, its eaves at y, `up` higher in the middle, made of n boards.
static func _arch_roof(bx: Boxes, o: Transform3D, hw: float, y: float, up: float, thick: float, z0: float, z1: float, n: int, col: Color, mat: int) -> void:
	var line := PackedVector2Array()
	for k in n + 1:
		var x := lerpf(-1.0, 1.0, float(k) / n)
		line.append(Vector2(x * (hw - 0.012), y - thick + up * (1.0 - x * x)))
	for k in n + 1:
		var x := lerpf(1.0, -1.0, float(k) / n)
		line.append(Vector2(x * hw, y + up * (1.0 - x * x)))
	line.append(line[0])
	Houses._sweep(bx, [[o * Vector3(0, 0, z0), o.basis.x, Vector3.UP], [o * Vector3(0, 0, z1), o.basis.x, Vector3.UP]], line, col, mat, false, false)
	for e: Array in [[z0, -1.0], [z1, 1.0]]:     # its ends
		var to := Houses._tile(bx, o * Vector3(0, 0, e[0]))
		for k in n:
			var q := [line[k], line[k + 1], line[2 * n - k], line[2 * n + 1 - k]].map(func(v: Vector2) -> Vector3: return o * Vector3(v.x, v.y, e[0]))
			to.add_quad(q[0], q[1], q[2], q[3], o.basis.z * float(e[1]), Boxes.dark(col, 0.85), Vector2(mat * 10 + 0.5, 0.5))
		if to != bx:
			to.lift = 0.0


## The cab: panelled wooden sides with open windows, a curved roof, the boiler's end with its fire door, gauges and levers.
static func _cab(bx: Boxes, o: Transform3D) -> void:
	var M := Boxes.METAL
	var W := Boxes.GUNWOOD
	var dk := Boxes.dark(CAB, 0.72)
	bs(bx, o, Vector3(0, 0.86, -1.68), Vector3(1.6, 0.08, 1.24), DARK_WOOD, Boxes.PLANKS)
	for s: float in [-1.0, 1.0]:
		bs(bx, o, Vector3(s * 0.8, 1.23, -1.68), Vector3(0.05, 0.8, 1.2), CAB, W)
		var f := side_face(o, s, 0.825, -1.68)
		preload("res://scripts/feat_bank.gd")._panel(bx, f, -0.52, 0.52, 0.9, 1.56, 0.001, 0.014, 0.03, Boxes.dark(CAB, 1.25), W)
		Houses._text(bx, f, "COLORADO", 0, 1.25, 0.0175, 0.86, 0.2, GOLD)
		for y: float in [1.02, 1.47]:
			bs(bx, o, Vector3(s * 0.8405, y, -1.68), Vector3(0.004, 0.012, 0.9), GOLD, Boxes.BRASS)
		b(bx, o, Vector3(s * 0.81, 1.65, -1.68), Vector3(0.13, 0.05, 1.26), dk, W)
		for z: float in [-2.24, -1.65, -1.12]:
			b(bx, o, Vector3(s * 0.8, 2.06, z), Vector3(0.056, 0.86, 0.075), CAB, W)
		bs(bx, o, Vector3(s * 0.8, 2.44, -1.68), Vector3(0.046, 0.14, 1.05), CAB, W)
		for z: float in [-2.17, -1.72, -1.58, -1.19]:     # rounded corners in the windows
			var h := 1.0 if z in [-2.17, -1.58] else -1.0
			bs(bx, o, Vector3(s * 0.8, 2.36, z), Vector3(0.036, 0.12, 0.03), CAB, W, Vector3(h * 0.8, 0, 0))
		bs(bx, o, Vector3(s * 0.52, 1.23, -1.1), Vector3(0.52, 0.8, 0.05), CAB, W)
		# steps up to it, a grab rail
		bs(bx, o, Vector3(s * 0.66, 0.6, -2.1), Vector3(0.28, 0.035, 0.24), IRON, M)
		bs(bx, o, Vector3(s * 0.66, 0.36, -2.1), Vector3(0.28, 0.035, 0.24), IRON, M)
		for z: float in [-2.2, -2.0]:
			bs(bx, o, Vector3(s * 0.78, 0.6, z), Vector3(0.025, 0.5, 0.03), IRON, M)
		round_bar(bx, o, Vector3(s * 0.84, 1.0, -2.32), Vector3(s * 0.84, 1.75, -2.32), 0.013, 0.013, BRASS, Boxes.BRASS, 6)
	bs(bx, o, Vector3(0, 2.2, -1.1), Vector3(1.54, 0.56, 0.044), CAB, W)
	_arch_roof(bx, o, 0.93, 2.5, 0.14, 0.05, -2.44, -0.92, 8, BLACK, M)
	# boiler end
	round_bar(bx, o, Vector3(0, 1.38, -1.15), Vector3(0, 1.38, -1.25), 0.45, 0.43, BLACK, M, 18, 2)
	round_bar(bx, o, Vector3(0, 1.17, -1.25), Vector3(0, 1.17, -1.285), 0.15, 0.14, IRON, M, 12, 2)
	bs(bx, o, Vector3(0.12, 1.17, -1.29), Vector3(0.1, 0.035, 0.03), BLACK, M)
	for x: float in [-0.2, 0.0, 0.2]:
		round_bar(bx, o, Vector3(x, 1.62, -1.24), Vector3(x, 1.62, -1.29), 0.055, 0.055, BRASS, Boxes.BRASS, 12, 2)
		round_bar(bx, o, Vector3(x, 1.62, -1.285), Vector3(x, 1.62, -1.294), 0.042, 0.042, Color(0.9, 0.87, 0.78), 0, 12, 2)
	round_bar(bx, o, Vector3(-0.1, 1.45, -1.27), Vector3(0.25, 1.5, -1.4), 0.016, 0.016, IRON, M, 6)
	round_bar(bx, o, Vector3(0.22, 1.496, -1.39), Vector3(0.3, 1.507, -1.42), 0.024, 0.02, DARK_WOOD, W, 7)
	round_bar(bx, o, Vector3(0.55, 0.9, -1.5), Vector3(0.55, 1.5, -1.38), 0.016, 0.013, IRON, M, 6)


## A truck of two axles at z: arch bars, a sprung timber across, oil boxes on the axle ends.
static func _truck(bx: Boxes, o: Transform3D, z: float) -> void:
	for s: float in [-1.0, 1.0]:
		for dz: float in [-0.33, 0.33]:
			rail_wheel(bx, o, Vector3(s * 0.46, 0.44, z + dz), s, 0.24, IRON)
			b(bx, o, Vector3(s * 0.57, 0.45, z + dz), Vector3(0.1, 0.13, 0.12), BLACK, Boxes.METAL)
			var h := signf(dz)
			bar(bx, o, Vector3(s * 0.575, 0.52, z + h * 0.44), Vector3(s * 0.575, 0.6, z + h * 0.12), 0.05, 0.022, IRON, Boxes.METAL)
			bar(bx, o, Vector3(s * 0.575, 0.375, z + h * 0.44), Vector3(s * 0.575, 0.28, z + h * 0.12), 0.05, 0.022, IRON, Boxes.METAL)
			bs(bx, o, Vector3(s * 0.576, 0.44, z + h * 0.13), Vector3(0.036, 0.3, 0.03), IRON, Boxes.METAL)
			round_bar(bx, o, Vector3(s * 0.575, 0.3, z + h * 0.055), Vector3(s * 0.575, 0.48, z + h * 0.055), 0.04, 0.04, Boxes.dark(IRON, 1.4), Boxes.METAL, 8, 0)
		bs(bx, o, Vector3(s * 0.574, 0.6, z), Vector3(0.05, 0.023, 0.25), IRON, Boxes.METAL)
		bs(bx, o, Vector3(s * 0.574, 0.28, z), Vector3(0.05, 0.023, 0.25), IRON, Boxes.METAL)
	for dz: float in [-0.33, 0.33]:
		round_bar(bx, o, Vector3(-0.45, 0.44, z + dz), Vector3(0.45, 0.44, z + dz), 0.045, 0.045, IRON, Boxes.METAL, 8, 0)
	bs(bx, o, Vector3(0, 0.55, z), Vector3(1.22, 0.13, 0.2), DARK_WOOD, Boxes.OLDWOOD)


static func _tender(lv: Level, bx: Boxes, o: Transform3D, rng: RandomNumberGenerator) -> void:
	var M := Boxes.METAL
	for s: float in [-1.0, 1.0]:
		for z: float in [-0.5, 0.5]:
			rail_wheel(bx, o, Vector3(s * 0.46, 0.44, z), s, 0.24, WHEEL)
			b(bx, o, Vector3(s * 0.6, 0.47, z), Vector3(0.1, 0.14, 0.13), BLACK, M)
			for k in 3:     # leaf springs over the oil boxes
				bs(bx, o, Vector3(s * 0.6, 0.555 + k * 0.022, z), Vector3(0.05, 0.02, 0.42 - k * 0.12), IRON, M)
		bs(bx, o, Vector3(s * 0.6, 0.64, 0), Vector3(0.07, 0.09, 1.7), BLACK, M)
		round_bar(bx, o, Vector3(s * 0.76, 0.9, 0.93), Vector3(s * 0.76, 1.5, 0.93), 0.013, 0.013, BRASS, Boxes.BRASS, 6)
	for z: float in [-0.5, 0.5]:
		round_bar(bx, o, Vector3(-0.45, 0.44, z), Vector3(0.45, 0.44, z), 0.045, 0.045, IRON, M, 8, 0)
	bs(bx, o, Vector3(0, 0.74, 0), Vector3(1.56, 0.12, 1.76), DARK_WOOD, Boxes.PLANKS)
	# the water tank: iron plates with rounded corners, a flared rim, rivets, a gilt line
	bx.add_loft(Boxes.loft([[0, 0.79, 0, 1.5, 1.7], [0, 1.4, 0, 1.5, 1.7], [0, 1.47, 0, 1.6, 1.8], [0, 1.485, 0, 1.6, 1.8]], BOILER, M, 9.0, 20), o)
	bx.add_loft(Boxes.loft([[0, 1.455, 0, 1.6, 1.8], [0, 1.46, 0, 1.62, 1.82], [0, 1.49, 0, 1.62, 1.82], [0, 1.495, 0, 1.6, 1.8]], BRASS, Boxes.BRASS, 9.0, 20), o)
	for s: float in [-1.0, 1.0]:
		var f := side_face(o, s, 0.748, 0.0)
		var line := []
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
			line.append([Houses._pt(f, q.x * 0.6, 1.12 + q.y * 0.2, 0.0), (f.t as Vector3) * q.x + Vector3.UP * q.y, f.n])
		Houses._sweep(bx, line, PackedVector2Array([Vector2(0.008, -0.004), Vector2(0.008, 0.008), Vector2(-0.008, 0.008), Vector2(-0.008, -0.004)]), GOLD, Boxes.BRASS)
		_star(bx, Transform3D(Basis(f.t, Vector3.UP, f.n), f.c), Vector3(0, 1.12, 0.004), 0.14, GOLD)
	# split and round firewood, stacked across
	for row in 3:
		for k in 7 - row:
			var z := -0.66 + row * 0.1 + k * 0.205
			var s := rng.randf_range(0.15, 0.2)
			var x := rng.randf_range(-0.05, 0.05)
			var h := rng.randf_range(1.1, 1.3) / 2.0
			var turn := rng.randf_range(0, 1.5)
			var lean := rng.randf_range(-0.07, 0.07)
			var tip := rng.randf_range(-0.03, 0.03)
			var y := 1.38 + row * 0.15
			round_bar(bx, o, Vector3(x - h, y - tip, z - lean * h), Vector3(x + h, y + tip, z + lean * h), s * 0.56, s * 0.5, Boxes.jit(Color(0.45, 0.32, 0.2), 0.16), Boxes.OLDWOOD, 5 if turn < 0.7 else 8, 3, Boxes.jit(Color(0.75, 0.57, 0.36), 0.08))
	solid(lv, o, Vector3(0, 0.86, 0), Vector3(1.56, 1.2, 1.76))
	solid(lv, o, Vector3(0, 1.56, 0), Vector3(1.2, 0.3, 1.3))


## The boxcar: 4.2 x 2 m, open on both sides, a running board on the curved roof.
static func _boxcar(lv: Level, bx: Boxes, o: Transform3D) -> void:
	var hl: float = LEN.box / 2.0
	var M := Boxes.METAL
	var OW := Boxes.OLDWOOD
	var dk := Boxes.dark(CAR, 0.7)
	_truck(bx, o, -1.3)
	_truck(bx, o, 1.3)
	bs(bx, o, Vector3(0, FL - 0.06, 0), Vector3(2.0, 0.12, 2 * hl), WOOD, Boxes.PLANKS)
	for s: float in [-1.0, 1.0]:
		bs(bx, o, Vector3(s * 0.9, FL - 0.19, 0), Vector3(0.12, 0.16, 2 * hl - 0.04), DARK_WOOD, OW)
		b(bx, o, Vector3(0, FL - 0.18, s * (hl - 0.08)), Vector3(1.68, 0.14, 0.13), DARK_WOOD, OW)
		# truss rod under the sill, on two posts
		for q: Array in [[Vector3(0, 0.62, -1.0), Vector3(0, 0.41, -0.35)], [Vector3(0, 0.41, -0.35), Vector3(0, 0.41, 0.35)], [Vector3(0, 0.41, 0.35), Vector3(0, 0.62, 1.0)]]:
			round_bar(bx, o, q[0] + Vector3(s * 0.82, 0, 0), q[1] + Vector3(s * 0.82, 0, 0), 0.014, 0.014, IRON, M, 6, 0)
		for z: float in [-0.35, 0.35]:
			round_bar(bx, o, Vector3(s * 0.82, 0.4, z), Vector3(s * 0.82, FL - 0.2, z), 0.022, 0.03, IRON, M, 7)
	var wl := hl - DOOR
	for s: float in [-1.0, 1.0]:
		for e: float in [-1.0, 1.0]:       # side walls either side of the door: upright boards, a frame and a brace over them
			var c := Vector3(s * 0.97, (FL + TOP + 0.1) / 2.0, e * (DOOR + wl / 2.0))
			var z := Vector3(0.06, TOP + 0.1 - FL, wl)
			bs(bx, o, c, z, CAR, Boxes.PLANKS)
			solid(lv, o, c, z)
			b(bx, o, Vector3(s * 0.985, (FL + TOP) / 2.0, e * (DOOR + 0.02)), Vector3(0.1, TOP - FL - 0.02, 0.08), dk, OW)
			b(bx, o, Vector3(s * 0.99, (FL + TOP) / 2.0, e * (hl - 0.03)), Vector3(0.09, TOP - FL + 0.05, 0.11), dk, OW)
			for y: float in [FL + 0.08, TOP - 0.02]:
				bs(bx, o, Vector3(s * 1.002, y, e * (DOOR + wl / 2.0)), Vector3(0.036, 0.13, wl - 0.12), dk, OW)
			for y: float in [FL + 0.16, TOP - 0.1]:       # iron corner plates
				bs(bx, o, Vector3(s * 1.0, y, e * (hl - 0.05)), Vector3(0.084, 0.16, 0.17), IRON, M)
		bs(bx, o, Vector3(s * 0.97, TOP + 0.05, 0), Vector3(0.056, 0.1, 2 * DOOR), CAR, Boxes.PLANKS)
		bs(bx, o, Vector3(s * 0.95, FL + 0.01, 0), Vector3(0.13, 0.03, 2 * DOOR - 0.02), IRON, M)      # sill plate
		var f := side_face(o, s, 1.0, -(DOOR + wl / 2.0))
		Houses._text(bx, f, "COLORADO", 0, 2.32, 0.004, 1.16, 0.2, Color(0.84, 0.74, 0.54))
		Houses._text(bx, f, "RAILROAD", 0, 2.02, 0.004, 1.16, 0.2, Color(0.84, 0.74, 0.54))
		bar(bx, o, Vector3(s * 1.0, FL + 0.16, -DOOR - 0.1), Vector3(s * 1.0, 1.82, -hl + 0.12), 0.024, 0.11, dk, OW)
		# door leaf slid open: frame, brace, handle, hung by two wheels from its rail
		bs(bx, o, Vector3(s * 1.085, TOP + 0.05, 0.62), Vector3(0.022, 0.05, 2.96), IRON, M)
		for z: float in [DOOR + 0.25, DOOR + 1.19]:
			round_bar(bx, o, Vector3(s * 1.075, TOP + 0.1, z), Vector3(s * 1.115, TOP + 0.1, z), 0.05, 0.05, Boxes.dark(IRON, 1.3), M, 10)
			bs(bx, o, Vector3(s * 1.107, TOP - 0.02, z), Vector3(0.016, 0.24, 0.05), IRON, M)
		var zc := DOOR + 0.72
		bs(bx, o, Vector3(s * 1.062, (FL + TOP) / 2.0, zc), Vector3(0.05, TOP - FL + 0.02, 1.28), Boxes.dark(CAR, 0.88), Boxes.PLANKS)
		for y: float in [FL + 0.09, (FL + TOP) / 2.0, TOP - 0.09]:
			bs(bx, o, Vector3(s * 1.09, y, zc), Vector3(0.032, 0.13, 1.1), dk, OW)
		for z: float in [-0.59, 0.59]:
			bs(bx, o, Vector3(s * 1.092, (FL + TOP) / 2.0, zc + z), Vector3(0.036, TOP - FL, 0.12), dk, OW)
		bar(bx, o, Vector3(s * 1.09, FL + 0.17, zc - 0.5), Vector3(s * 1.09, (FL + TOP) / 2.0 - 0.09, zc + 0.5), 0.022, 0.1, dk, OW)
		bar(bx, o, Vector3(s * 1.09, (FL + TOP) / 2.0 + 0.09, zc + 0.5), Vector3(s * 1.09, TOP - 0.17, zc - 0.5), 0.022, 0.1, dk, OW)
		round_bar(bx, o, Vector3(s * 1.135, 1.72, DOOR + 0.15), Vector3(s * 1.135, 1.98, DOOR + 0.15), 0.014, 0.014, IRON, M, 6)
		for y: float in [1.72, 1.98]:
			round_bar(bx, o, Vector3(s * 1.1, y, DOOR + 0.15), Vector3(s * 1.14, y, DOOR + 0.15), 0.014, 0.014, IRON, M, 6)
		# end wall with its frame and a curved top
		bs(bx, o, Vector3(0, (FL + TOP + 0.1) / 2.0, s * (hl - 0.045)), Vector3(1.88, TOP + 0.1 - FL, 0.06), CAR, Boxes.PLANKS)
		solid(lv, o, Vector3(0, (FL + TOP + 0.1) / 2.0, s * (hl - 0.045)), Vector3(2.0, TOP + 0.1 - FL, 0.06))
		for x: float in [-0.45, 0.45]:
			bs(bx, o, Vector3(x, (FL + TOP) / 2.0, s * (hl - 0.005)), Vector3(0.1, TOP - FL, 0.05), dk, OW)
		for y: float in [FL + 0.09, TOP - 0.03]:
			bs(bx, o, Vector3(0, y, s * (hl - 0.0)), Vector3(1.84, 0.12, 0.052), dk, OW)
		var top := PackedVector2Array()
		var low := PackedVector2Array()
		for k in 9:
			var x := k / 4.0 - 1.0
			top.append(Vector2(x * 0.95, TOP + 0.09 + 0.165 * (1.0 - x * x)))
			low.append(Vector2(x * 0.95, TOP + 0.05))
		var nz := o.basis.z * s
		Houses._slab(bx, top, low, {"c": o * Vector3(0, 0, s * (hl - 0.02)), "t": Vector3.UP.cross(nz), "n": nz}, 0.0, 0.05, CAR, OW)
	_arch_roof(bx, o, 1.1, TOP + 0.115, 0.17, 0.045, -hl - 0.08, hl + 0.08, 10, Color(0.36, 0.28, 0.23), OW)
	for z: float in [-1.35, -0.45, 0.45, 1.35]:          # ribs under it
		_arch_roof(bx, o, 0.94, TOP + 0.09, 0.15, 0.06, z - 0.035, z + 0.035, 6, DARK_WOOD, OW)
	for k in 5:                                           # a ladder up one corner
		round_bar(bx, o, Vector3(0.58, 1.15 + k * 0.42, -hl - 0.075), Vector3(0.94, 1.15 + k * 0.42, -hl - 0.075), 0.013, 0.013, IRON, M, 6, 0)
	for x: float in [0.59, 0.93]:
		bs(bx, o, Vector3(x, 2.0, -hl - 0.06), Vector3(0.03, 1.95, 0.03), IRON, M)
	for x: float in [-0.17, 0.0, 0.17]:                   # the running board, on blocks
		bs(bx, o, Vector3(x, ROOF_Y - 0.02 - absf(x) * 0.01, 0), Vector3(0.155, 0.04, 2 * hl + 0.1 - absf(x) * 0.3), Boxes.dark(WOOD, 1.0 - x * 0.4), OW)
	for k in 5:
		bs(bx, o, Vector3(0, ROOF_Y - 0.07, -hl + 0.2 + k * (2 * hl - 0.4) / 4.0), Vector3(0.44, 0.09, 0.07), DARK_WOOD, OW)
	# brake wheel
	var bw := Vector3(-0.55, ROOF_Y + 0.36, -hl + 0.18)
	round_bar(bx, o, bw - Vector3(0, 0.55, 0), bw + Vector3(0, 0.03, 0), 0.016, 0.016, IRON, M, 6)
	var lie := o * Transform3D(Basis(Vector3.BACK, PI / 2.0), bw)
	hoop(bx, lie, Vector3.ZERO, 0, 0.145, 0.17, 0.022, IRON, M, 14)
	for k in 4:
		var d := Vector3(cos(k * PI / 2.0), 0, sin(k * PI / 2.0)) * 0.15
		round_bar(bx, o, bw, bw + d, 0.011, 0.011, IRON, M, 5, 0)
	solid(lv, o, Vector3(0, FL - 0.25, 0), Vector3(2.0, 0.5, 2 * hl))
	solid(lv, o, Vector3(0, TOP + 0.15, 0), Vector3(2.16, 0.1, 2 * hl + 0.1))
	solid(lv, o, Vector3(0, ROOF_Y - 0.1, 0), Vector3(0.9, 0.2, 2 * hl + 0.1))


## Planks and cleats from the ground up to the boxcar floor on the road side; a box to step on at the other door.
static func _ramp(lv: Level, bx: Boxes, o: Transform3D) -> void:
	var foot := Vector3(2.5, 0.0, 0)
	var head := Vector3(0.99, FL, 0)
	var a := atan2(FL, foot.x - head.x)
	var l := foot.distance_to(head)
	var n := Vector3(sin(a), cos(a), 0)
	var along := (foot - head) / l
	var mid := (foot + head) / 2.0 - n * 0.035
	for k in 4:
		b(bx, o, mid + Vector3(0, 0, (k - 1.5) * 0.302) + along * (0.02 * (k * 3 % 4) - 0.03), Vector3(l + 0.03, 0.07, 0.292), Boxes.jit(WOOD, 0.12), Boxes.OLDWOOD, Vector3(0, 0, -a))
	for k in 5:
		bs(bx, o, head.lerp(foot, 0.12 + k * 0.18) + n * 0.012, Vector3(0.06, 0.035, 1.12), DARK_WOOD, Boxes.OLDWOOD, Vector3(0, 0, -a))
	solid(lv, o, mid, Vector3(l + 0.03, 0.07, 1.2), Vector3(0, 0, -a))
	var c := Boxes.jit(Breakable.CRATE_C, 0.08)
	bs(bx, o, Vector3(-1.3, 0.19, 0), Vector3(0.4, 0.37, 0.74), Boxes.dark(c, 0.8), Boxes.PLANKS)
	for k in 3:
		b(bx, o, Vector3(-1.3 + (k - 1) * 0.151, 0.385, 0), Vector3(0.145, 0.03, 0.8), Boxes.dark(c, 1.0 + 0.05 * k), Boxes.OLDWOOD)
	for z: float in [-0.36, 0.36]:
		for x: float in [-0.19, 0.19]:
			bs(bx, o, Vector3(-1.3 + x, 0.185, z), Vector3(0.07, 0.37, 0.07), Boxes.dark(c, 1.1), Boxes.OLDWOOD)
	solid(lv, o, Vector3(-1.3, 0.2, 0), Vector3(0.45, 0.4, 0.8))


## In the boxcar: a strongbox standing open with gold in it, sacks, crates and a bottle.
static func _loot(lv: Level, bx: Boxes, o: Transform3D, rng: RandomNumberGenerator) -> void:
	var c := Vector3(-0.35, FL, -1.68)
	var green := Color(0.2, 0.25, 0.2)
	var M := Boxes.METAL
	bs(bx, o, c + Vector3(0, 0.03, 0), Vector3(0.74, 0.06, 0.43), green, M)
	for s: float in [-1.0, 1.0]:
		b(bx, o, c + Vector3(0, 0.24, s * 0.21), Vector3(0.8, 0.44, 0.04), green, M)
		b(bx, o, c + Vector3(s * 0.38, 0.245, 0), Vector3(0.05, 0.41, 0.4), green, M)
		for y: float in [0.08, 0.4]:
			bs(bx, o, c + Vector3(0, y, s * 0.218), Vector3(0.83, 0.05, 0.045), BLACK, M)
		for x: float in [-0.25, 0.25]:
			bs(bx, o, c + Vector3(x, 0.24, s * 0.21), Vector3(0.05, 0.42, 0.045), BLACK, M)
		hoop(bx, o, c + Vector3(s * 0.415, 0.26, 0), 0, 0.055, 0.075, 0.018, IRON, M, 8, PI * 0.5, PI * 1.5)
	b(bx, o, c + Vector3(0, 0.33, 0.245), Vector3(0.12, 0.14, 0.03), BRASS, Boxes.BRASS)
	var lid := o * Transform3D(Basis(Vector3.RIGHT, -0.22), c + Vector3(0, 0.62, -0.23))       # its lid, thrown back
	b(bx, lid, Vector3.ZERO, Vector3(0.82, 0.4, 0.045), green, M)
	for x: float in [-0.25, 0.25]:
		bs(bx, lid, Vector3(x, 0, 0), Vector3(0.05, 0.42, 0.06), BLACK, M)
	for row in 2:
		for k in 4:
			var z := rng.randf_range(-0.03, 0.03)
			ingot(bx, o, c + Vector3(-0.24 + k * 0.16, 0.17 + row * 0.068, z), rng.randf_range(-0.12, 0.12))
	bs(bx, o, c + Vector3(0, 0.12, 0), Vector3(0.7, 0.1, 0.37), Color(0.3, 0.12, 0.1), Boxes.CLOTH)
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
	var OW := Boxes.OLDWOOD
	_truck(bx, o, -0.7)
	_truck(bx, o, 0.7)
	for k in 11:                                # deck boards, laid across
		b(bx, o, Vector3(0.008 * (k * 5 % 3 - 1), FL - 0.06, (k - 5) * 2 * hl / 11.0), Vector3(1.9, 0.115, 2 * hl / 11.0 - 0.008), Boxes.jit(WOOD, 0.12), OW)
	for s: float in [-1.0, 1.0]:
		bs(bx, o, Vector3(s * 0.86, FL - 0.19, 0), Vector3(0.12, 0.16, 2 * hl - 0.04), DARK_WOOD, OW)
		bs(bx, o, Vector3(0, FL - 0.18, s * (hl - 0.08)), Vector3(1.6, 0.14, 0.13), DARK_WOOD, OW)
		for z: float in [-1.05, 0.0, 1.05]:     # stakes in iron pockets
			var lean := rng.randf_range(-0.04, 0.04)
			round_bar(bx, o, Vector3(s * 0.98 + lean * 0.3, FL - 0.18, z), Vector3(s * 0.98 - lean * 0.3, FL + 0.42, z), 0.042, 0.036, DARK_WOOD, OW, 8, 3, Color(0.6, 0.45, 0.29))
			bs(bx, o, Vector3(s * 0.965, FL - 0.1, z), Vector3(0.12, 0.09, 0.12), IRON, Boxes.METAL)
	crate(lv, bx, o, Vector3(-0.4, FL, 0.7), 0.85, 0.05)
	crate(lv, bx, o, Vector3(0.48, FL, 0.62), 0.7, -0.12)
	crate(lv, bx, o, Vector3(-0.35, FL + 0.85, 0.7), 0.6, 0.3)
	for k in 3:                                # barrels lashed down (part of the load, not loose ones)
		var p := o * Vector3(-0.55 + k * 0.55, FL + 0.4, -0.7)
		var to := Houses._tile(bx, p)
		to.add_staves(p, [[-0.4, 0.21], [-0.15, 0.255], [0.15, 0.255], [0.4, 0.21]], 12, Barrel.WOOD, OW, 0.14, 3 + k)
		for q: Array in [[-0.345, 0.219, -0.3, 0.23], [0.3, 0.23, 0.345, 0.219], [-0.17, 0.252, -0.13, 0.257], [0.13, 0.257, 0.17, 0.252]]:
			to.add_hoop(p, q[0], q[1], q[2], q[3], 0.01, 12, Barrel.IRON)
		to.add_bar(p + Vector3.UP * 0.35, p + Vector3.UP * 0.388, 0.21, 0.21, Boxes.dark(Barrel.WOOD, 0.8), Boxes.PLANKS, 12, 2)
		if to != bx:
			to.lift = 0.0
	for q: Array in [[Vector3(-0.98, FL + 0.05, -0.38), Vector3(-0.62, FL + 0.6, -0.425)], [Vector3(-0.62, FL + 0.6, -0.425), Vector3(0.62, FL + 0.58, -0.425)], [Vector3(0.62, FL + 0.58, -0.425), Vector3(0.98, FL + 0.05, -0.38)]]:
		round_bar(bx, o, q[0], q[1], 0.013, 0.013, Color(0.6, 0.5, 0.35), Boxes.CLOTH, 6)
	solid(lv, o, Vector3(0, FL + 0.4, -0.7), Vector3(1.64, 0.8, 0.5))
	solid(lv, o, Vector3(0, FL - 0.25, 0), Vector3(1.9, 0.5, 2 * hl))