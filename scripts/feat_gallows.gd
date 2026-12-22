extends RefCounted
## Set piece "gallows" (features.gd): a hanging platform 2 m up on posts beside the road, with steps up one end, two
## uprights and a beam with three nooses (nobody in them), an open trapdoor, plank railings to shoot over, and in
## front of it benches, crates and a coffin for the crowd that has left. A brute, the hangman, holds the platform;
## 2-3 outlaws stand round it.
##
## Map: a block of "Z", dep cells deep (away from the road) and len along it, solid to the route check, so the 2-wide
## route goes past it. In the game it is open ground: you can walk all round, up the steps, and under the platform
## (the deck is high enough to stand under, so falling through the trapdoor never traps you).
##
## build() frame (FB.frame): u along the road, d from the road-side edge inwards, ground at y = 0. The Node3D
## "Gallows" at the front edge says how high the ground really is (Level may lift everything), for the tests.

const FB := preload("res://scripts/feat_bank.gd")
const FM := preload("res://scripts/feat_mine.gd")
const T := preload("res://scripts/feat_train.gd")

const CH := "Z"
const SIZES := [[6, 8], [6, 7], [5, 7]]
const H := 2.0               # top of the deck
const DW := 2.6              # depth of the deck
const RUN := 2.9             # length of the steps (2.0 up: 34.6 degrees)
const SW := 1.1              # width of the steps
const HOLE := 0.45           # half the trapdoor's opening
const BEAM := 2.75           # the beam's height over the deck
const LOOSE := ["1", "2", "O", "X", "F", "C"]
const HOLD_R := 15.0

const WOOD := Color(0.5, 0.39, 0.28)
const DARK := Color(0.36, 0.26, 0.18)
const PLANK := Color(0.57, 0.46, 0.34)
const PINE := Color(0.68, 0.52, 0.34)
const ROPE := Color(0.72, 0.6, 0.41)
const IRON := Color(0.24, 0.22, 0.21)


# ------------------------------------------------------------------------------------- generator

static func place(gen: LevelGen) -> Dictionary:
	for how: Array in [[0.75, false], [0.5, false], [0.5, true]]:     # in the open; only if it must, a small house goes
		for sz: Array in SIZES:
			var dep: int = sz[0]
			var ln: int = sz[1]
			var spots := []
			for k in 5:
				var r1: int = gen.seg[k][1] - ln
				if k == 0:
					r1 = mini(r1, gen.start.y - 3 - ln)
				for z0 in range(int(gen.seg[k][0]) + 1, r1 + 1):
					var lo := LevelGen.W
					var hi := 0
					for j in range(z0, z0 + ln):
						var c: int = gen.spine.get(j, LevelGen.W / 2)
						lo = mini(lo, c - 1)
						hi = maxi(hi, c + 1)
					for gap in 4:
						spots.append([Rect2i(lo - gap - dep, z0, dep, ln), 3, k])
						spots.append([Rect2i(hi + gap + 1, z0, dep, ln), 2, k])
			for i in range(spots.size() - 1, 0, -1):
				var j := gen.rng.randi_range(0, i)
				var tmp: Array = spots[i]
				spots[i] = spots[j]
				spots[j] = tmp
			for s: Array in spots:
				if _claim(gen, s[0], s[1], how[0], how[1]):
					return {"rect": s[0], "face": s[1], "sec": s[2], "seed": gen.rng.randi()}
	return {}


## Claims the block if it is off the path, mostly open ground, with no building in it or beside it, open towards the
## path, and the 2-wide route survives. Loose props in it, and between it and the path, are cleared away.
static func _claim(gen: LevelGen, r: Rect2i, face: int, open_min: float, demolish: bool) -> bool:
	var W := LevelGen.W
	if r.position.x < 1 or r.end.x > W - 1 or r.position.y < 1 or r.end.y > gen.mh - 1:
		return false
	var gone := {}
	var rock := 0
	for j in range(r.position.y, r.end.y):
		for i in range(r.position.x, r.end.x):
			var c: String = gen.g[j][i]
			if gen.res.has(Vector2i(i, j)) or not (c in [".", "^", "W"] or c in LOOSE or (demolish and c in ["#", "R"])):
				return false
			rock += 1 if c == "^" else 0
	if rock > (1.0 - open_min) * r.get_area():
		return false
	for j in range(r.position.y - 1, r.end.y + 1):
		for i in range(r.position.x - 1, r.end.x + 1):
			var p := Vector2i(i, j)
			var c: String = gen.g[j][i]
			var edge := i == 0 or j == 0 or i == W - 1 or j == gen.mh - 1
			if edge or gen.gates.has(j) or gone.has(p) or c in [".", "^", "W", "S"] or c in LOOSE:
				continue
			if not (demolish and c in ["#", "R"] and FB._take_down(gen, p, gone)):
				return false
	var changed := {}
	for j in range(r.position.y + 1, r.end.y - 1):
		var sc: int = gen.spine.get(j, W / 2)
		var way := range(r.end.x, sc - 1) if face == 3 else range(sc + 2, r.position.x)
		for i: int in way:
			var p := Vector2i(i, j)
			var c: String = gen.g[j][i]
			if c in LOOSE:
				changed[p] = "."
			elif not (c in [".", "W"] or gone.has(p) or (demolish and c in ["#", "R"] and FB._take_down(gen, p, gone))):
				return false
	for p: Vector2i in gone:
		changed[p] = "."
	for j in range(r.position.y, r.end.y):
		for i in range(r.position.x, r.end.x):
			changed[Vector2i(i, j)] = CH
	return FM.swap(gen, changed)


# ------------------------------------------------------------------------------------- building

static func build(lv: Level, data: Dictionary, bx: ChunkBoxes, _glow: ChunkBoxes) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.seed)
	var fr := FB.frame(data)
	var r: Rect2i = data.rect
	lv.floor_cells = lv.floor_cells.filter(func(c: Vector2i) -> bool: return not r.has_point(c))
	var anchor := Node3D.new()
	anchor.name = "Gallows"
	anchor.position = fr.c
	lv.add_child(anchor)
	var s := 1.0 if rng.randf() < 0.5 else -1.0    # the end the steps are at
	var half: float = fr.L / 2.0
	var e0 := -half + 0.15                          # the deck's far end ..
	var e1 := half - 0.75 - RUN                     # .. and the end with the steps (all u times s)
	var d1: float = fr.D - 0.25                     # its back ..
	var d0 := d1 - DW                               # .. and front
	var uc := (e0 + e1) / 2.0
	var dc := (d0 + d1) / 2.0 - 0.25                # the line of the beam and the trapdoor
	var ds := d1 - SW / 2.0 - 0.08                  # the middle of the steps
	_deck(lv, bx, fr, s, e0, e1, d0, d1, uc, dc)
	_steps(lv, bx, fr, s, e1, ds)
	_rails(lv, bx, fr, s, e0, e1, d0, d1, uc, ds)
	_gallows(lv, bx, fr, s, e0, e1, uc, dc, rng)
	# the crowd's side: benches facing the platform, one knocked over; crates at the far corner; a coffin
	var bench_d := d0 - 1.0
	_bench(lv, bx, fr, s * (uc + 0.1), bench_d, false, rng)
	_bench(lv, bx, fr, s * (uc + 1.9), bench_d + 0.05, false, rng)
	if fr.D > 5.5:
		_bench(lv, bx, fr, s * (uc + 0.5), bench_d - 0.95, true, rng)
	FM.crate(lv, FM._cell(fr, s * (-half + 0.5), 0.5), 2)
	if fr.D > 5.5:
		FM.crate(lv, FM._cell(fr, s * (-half + 1.5), 0.5), 1)
	_coffin(lv, bx, fr, s * (e1 + 1.45), d0 + 0.45, rng)
	# outlaws: the hangman behind the trapdoor, by the lever; the rest on the ground let go of their posts when you come
	var out := FM.Posts.new()
	out.radius = HOLD_R
	lv.add_child(out)
	var n := rng.randi_range(3, 4)
	var posts := [[s * (uc - 0.1), H, d1 - 0.58, "brute"], [s * (half - 0.5), 0.0, 1.0, "gunslinger"], [s * (-half + 0.6), 0.0, 1.55, "rifleman"], [s * (half - 0.42), 0.0, d1 - 0.5, "gunslinger"]]
	for i in n:
		var e: Array = posts[i]
		var pos := FB._p(fr, e[0], e[1], e[2])
		var mk := {"pos": pos, "type": e[3], "sec": Level.section_of_row(pos.z), "roof": true, "feat": "gallows"}
		lv.markers.append(mk)
		if i > 0:
			out.spots.append(mk)
	data["outlaws"] = n
	data["foot"] = FB._p(fr, s * (e1 + RUN + 0.4), 0, ds)
	data["top"] = FB._p(fr, s * (e1 - 0.4), H, ds)
	data["behind_trap"] = FB._p(fr, s * (uc - 0.1), H, d1 - 0.58)
	data["trap"] = FB._p(fr, s * uc, H, dc)
	data["under_out"] = FB._p(fr, s * (uc + 0.75), 0, d0 - 0.45)   # (past the middle post)
	data["front"] = FB._p(fr, s * uc, 0, 0.3)


## Box between two corners (u times s), with collision when solid.
static func _b(lv: Level, bx: Boxes, fr: Dictionary, s: float, u0: float, u1: float, y0: float, y1: float, d0: float, d1: float, col: Color, solid := false, m := Boxes.OLDWOOD) -> void:
	FB._span(lv, bx, fr, minf(u0 * s, u1 * s), maxf(u0 * s, u1 * s), y0, y1, d0, d1, col, m, solid)


## Only the collision of such a box.
static func _solid(lv: Level, fr: Dictionary, s: float, u0: float, u1: float, y0: float, y1: float, d0: float, d1: float) -> void:
	var a := minf(u0 * s, u1 * s)
	var b := maxf(u0 * s, u1 * s)
	Houses._col_box(lv, FB._p(fr, (a + b) / 2.0, (y0 + y1) / 2.0, (d0 + d1) / 2.0), FB._size(fr, b - a, y1 - y0, d1 - d0))


## A round timber between two points (u times s, y, d); caps: see Boxes.add_bar.
static func _log(bx: Boxes, fr: Dictionary, s: float, a: Vector3, b: Vector3, r0: float, r1: float, col: Color, caps := 3, sides := 9) -> void:
	FM._log(bx, fr, Vector3(a.x * s, a.y, a.z), Vector3(b.x * s, b.y, b.z), r0, r1, col, caps, sides)


## The same in iron.
static func _iron(bx: Boxes, fr: Dictionary, s: float, a: Vector3, b: Vector3, r0: float, r1: float, sides := 7, caps := 3) -> void:
	FB._rod(bx, fr, Vector3(a.x * s, a.y, a.z), Vector3(b.x * s, b.y, b.z), r0, r1, IRON, Boxes.METAL, sides, caps)


static func _deck(lv: Level, bx: ChunkBoxes, fr: Dictionary, s: float, e0: float, e1: float, d0: float, d1: float, uc: float, dc: float) -> void:
	var g := RandomNumberGenerator.new()     # (looks only)
	g.seed = hash(fr.c)
	# round posts, footed on flat stones
	for u: float in [e0 + 0.12, uc, e1 - 0.12]:
		for d: float in [d0 + 0.12, d1 - 0.12]:
			_solid(lv, fr, s, u - 0.09, u + 0.09, 0.0, H - 0.08, d - 0.09, d + 0.09)
			_log(bx, fr, s, Vector3(u + g.randf_range(-0.012, 0.012), -0.04, d), Vector3(u, H - 0.07, d), 0.108, 0.094, Boxes.jit(WOOD, 0.06), 0, 11)
			FM._stone(bx, FB._p(fr, u * s, 0.0, d), Vector3(0.23, 0.075, 0.21), Color(0.6, 0.5, 0.43), g)
	# planks across, laid round the trapdoor's opening, their ends not quite in line
	var n := int(round((e1 - e0) / 0.22))
	var w := (e1 - e0) / n
	for k in n:
		var a := e0 + w * k + 0.005
		var b := e0 + w * (k + 1) - 0.005
		var col := Boxes.jit(PLANK, 0.1)
		var y := H - 0.0035 * (k * 7 % 3)
		var f0 := d0 - 0.04 - 0.018 * (k * 5 % 4)
		var f1 := d1 + 0.04 + 0.018 * (k * 3 % 4)
		var parts := [[f0, f1]] if b < uc - HOLE or a > uc + HOLE else [[f0, dc - HOLE], [dc + HOLE, f1]]
		for q: Array in parts:
			_b(lv, bx, fr, s, a, b, y - 0.06, y, q[0], q[1], col)
		for d: float in [d0 + 0.05, d1 - 0.05]:
			for x: float in [0.28, 0.72]:
				_iron(bx, fr, s, Vector3(lerpf(a, b, x), H - 0.02, d), Vector3(lerpf(a, b, x), H + 0.004, d), 0.013, 0.01, 5, 2)
	# (planks straddling the opening's sides are cut by its trim)
	for sg: float in [-1.0, 1.0]:
		_b(lv, bx, fr, s, uc + sg * HOLE - (0.0 if sg > 0 else 0.23), uc + sg * HOLE + (0.23 if sg > 0 else 0.0), H - 0.05, H + 0.014, dc - HOLE - 0.1, dc + HOLE + 0.1, Boxes.jit(DARK, 0.05))
	for q: Array in [[e0, uc - HOLE, d0, d1], [uc + HOLE, e1, d0, d1], [uc - HOLE, uc + HOLE, d0, dc - HOLE], [uc - HOLE, uc + HOLE, dc + HOLE, d1]]:
		var su: float = q[1] - q[0]
		var sd: float = q[3] - q[2]
		Houses._col_box(lv, FB._p(fr, s * (q[0] + q[1]) / 2.0, H - 0.05, (q[2] + q[3]) / 2.0), FB._size(fr, su, 0.1, sd))
	# round beams under the planks: along both edges, across at the posts
	for d: float in [d0 + 0.12, d1 - 0.12]:
		_log(bx, fr, s, Vector3(e0 - 0.09, H - 0.15, d), Vector3(e1 + 0.05, H - 0.15, d), 0.088, 0.08, Boxes.jit(DARK, 0.05), 3, 10)
	for u: float in [e0 + 0.12, uc + HOLE + 0.16, uc - HOLE - 0.16, e1 - 0.12]:
		_log(bx, fr, s, Vector3(u, H - 0.125, d0 - 0.02), Vector3(u, H - 0.125, d1 + 0.02), 0.064, 0.058, Boxes.jit(DARK, 0.05), 3, 8)
	# poles for braces: crossed at the back, one at the far end; pinned where they cross
	for bay: Array in [[e0 + 0.12, uc], [uc, e1 - 0.12]]:
		_log(bx, fr, s, Vector3(bay[0], 0.3, d1 - 0.01), Vector3(bay[1], H - 0.3, d1 - 0.02), 0.048, 0.042, Boxes.jit(DARK, 0.08), 3, 8)
		_log(bx, fr, s, Vector3(bay[0], H - 0.3, d1 + 0.06), Vector3(bay[1], 0.3, d1 + 0.05), 0.046, 0.042, Boxes.jit(DARK, 0.08), 3, 8)
		_iron(bx, fr, s, Vector3((bay[0] + bay[1]) / 2.0, H / 2.0, d1 - 0.07), Vector3((bay[0] + bay[1]) / 2.0, H / 2.0, d1 + 0.12), 0.014, 0.014, 6)
	_log(bx, fr, s, Vector3(e0 + 0.0, 0.3, d0 + 0.12), Vector3(e0 + 0.0, H - 0.3, d1 - 0.12), 0.046, 0.042, Boxes.jit(DARK, 0.08), 3, 8)


## Steps down from the deck's end e1: open treads between two stringers, a smooth ramp to walk on under them, a handrail.
static func _steps(lv: Level, bx: Boxes, fr: Dictionary, s: float, e1: float, ds: float) -> void:
	var n := 10
	for k in range(1, n):     # (the tenth is the deck itself)
		var y := H * (n - k) / n
		var u := e1 + RUN * (k - 0.5) / n
		_b(lv, bx, fr, s, u - RUN / n / 2.0 - 0.02, u + RUN / n / 2.0 + 0.025, y - 0.05, y, ds - SW / 2.0 + 0.035, ds + SW / 2.0 - 0.035 - 0.012 * (k % 3), Boxes.jit(PLANK, 0.09))
	var ang := atan2(H, RUN)
	var ln := sqrt(H * H + RUN * RUN)
	for sg: float in [-1.0, 1.0]:
		FM._tilt(bx, fr, s * (e1 + RUN / 2.0 - 0.08), H / 2.0 - 0.13, ds + sg * (SW / 2.0 - 0.045), Vector3(ln - 0.1, 0.2, 0.055), Vector3(0, 0, -s * ang), Boxes.jit(DARK, 0.06), Boxes.OLDWOOD)
	var basis := Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3) * Basis(Vector3.BACK, -s * ang)
	# (its top surface runs from the deck's edge to the ground, on a little into both)
	var mid := FB._p(fr, s * (e1 + RUN / 2.0), H / 2.0, ds) - basis.y * 0.08
	Houses._col_box(lv, mid, Vector3(ln + 0.1, 0.16, SW), basis)
	var side := ds - SW / 2.0 + 0.0
	for k in 3:
		var u := e1 + 0.35 + k * 1.1
		var y := H * (1.0 - (u - e1) / RUN)
		_solid(lv, fr, s, u - 0.035, u + 0.035, y - 0.12, y + 0.88, side - 0.035, side + 0.035)
		_log(bx, fr, s, Vector3(u, maxf(y - 0.3, -0.03), side), Vector3(u, y + 0.9, side), 0.046, 0.04, Boxes.jit(WOOD, 0.06), 0, 9)
		_iron(bx, fr, s, Vector3(u, y - 0.09, side - 0.03), Vector3(u, y - 0.09, side - 0.055), 0.017, 0.012, 6, 2)
	_log(bx, fr, s, Vector3(e1 - 0.02, H + 0.914, side), Vector3(e1 + RUN * 0.98, 0.94, side), 0.048, 0.043, Boxes.jit(WOOD, 0.05), 3, 10)
	_log(bx, fr, s, Vector3(e1 + 0.33, H * (1.0 - 0.33 / RUN) + 0.45, side - 0.03), Vector3(e1 + 2.57, H * (1.0 - 2.57 / RUN) + 0.45, side - 0.03), 0.032, 0.028, Boxes.jit(WOOD, 0.05), 3, 8)
	Houses._col_box(lv, FB._p(fr, s * (e1 + RUN / 2.0), H / 2.0 + 0.9, side), Vector3(ln * 0.92, 0.07, 0.09), basis)


## Plank railings on round posts: along the back and the far end, and the front but for a gap before the trapdoor. Waist
## high to the hangman and no more: any higher and he can't see or shoot down at the road over it.
static func _rails(lv: Level, bx: Boxes, fr: Dictionary, s: float, e0: float, e1: float, d0: float, d1: float, uc: float, ds: float) -> void:
	var i0 := e0 + 0.06
	var i1 := e1 - 0.06
	var f := d0 + 0.06
	var b := d1 - 0.06
	for p: Vector2 in [Vector2(i0, f), Vector2(uc - 0.55, f), Vector2(uc + 0.55, f), Vector2(i1, f), Vector2(i0, (f + b) / 2.0), Vector2(i0, b), Vector2(uc, b), Vector2(i1, b), Vector2(i1, ds - SW / 2.0 + 0.0)]:
		_solid(lv, fr, s, p.x - 0.05, p.x + 0.05, H - 0.02, H + 0.78, p.y - 0.05, p.y + 0.05)
		var col := Boxes.jit(WOOD, 0.06)
		_log(bx, fr, s, Vector3(p.x, H - 0.03, p.y), Vector3(p.x, H + 0.765, p.y), 0.06, 0.054, col, 0, 10)
		_log(bx, fr, s, Vector3(p.x, H + 0.764, p.y), Vector3(p.x, H + 0.785, p.y), 0.054, 0.034, Boxes.dark(col, 1.2), 2, 10)
	var no := 0
	for y: float in [0.16, 0.47]:
		for q: Array in [[i0 + 0.05, uc - 0.6, f], [uc + 0.6, i1 - 0.05, f], [i0 + 0.05, uc - 0.05, b], [uc + 0.05, i1 - 0.05, b]]:
			_solid(lv, fr, s, q[0], q[1], H + y, H + y + 0.21, q[2] - 0.02, q[2] + 0.02)
			no += 1
			_board(bx, fr, Vector3((q[0] + q[1]) / 2.0 * s, H + y + 0.105, q[2]), q[1] - q[0] + 0.06, false, 0.004 * (no * 5 % 5 - 2))
		for q: Array in [[i0, f + 0.05, (f + b) / 2.0 - 0.05], [i0, (f + b) / 2.0 + 0.05, b - 0.05], [i1, f + 0.05, ds - SW / 2.0 - 0.05]]:
			_solid(lv, fr, s, q[0] - 0.02, q[0] + 0.02, H + y + 0.015, H + y + 0.225, q[1], q[2])
			no += 1
			_board(bx, fr, Vector3(q[0] * s, H + y + 0.12, (q[1] + q[2]) / 2.0), q[2] - q[1] + 0.06, true, 0.004 * (no * 3 % 5 - 2))


## A board of a railing round c, nailed up a hair out of true; deep: it runs away from the road.
static func _board(bx: Boxes, fr: Dictionary, c: Vector3, l: float, deep: bool, a: float) -> void:
	var size := Vector3(0.042, 0.195, l) if deep else Vector3(l, 0.195, 0.042)
	FM._tilt(bx, fr, c.x, c.y, c.z, size, Vector3(a, 0, 0) if deep else Vector3(0, 0, a), Boxes.jit(PLANK, 0.1), Boxes.OLDWOOD)


## Uprights, beam, knees, ropes with nooses, the trapdoor hanging open and its lever.
static func _gallows(lv: Level, bx: Boxes, fr: Dictionary, s: float, e0: float, e1: float, uc: float, dc: float, rng: RandomNumberGenerator) -> void:
	var span := minf((e1 - e0) / 2.0 - 0.3, 1.5)
	var o := Transform3D(Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3), fr.c)
	var by := H + BEAM + 0.11         # the middle of the beam
	for sg: float in [-1.0, 1.0]:
		var u := uc + sg * span
		_solid(lv, fr, s, u - 0.1, u + 0.1, H - 0.03, H + BEAM, dc - 0.1, dc + 0.1)
		_log(bx, fr, s, Vector3(u, H - 0.04, dc), Vector3(u - sg * 0.01, H + BEAM + 0.03, dc), 0.12, 0.102, Boxes.jit(WOOD, 0.05), 0, 12)
		_log(bx, fr, s, Vector3(u - sg * 0.02, H + BEAM - 0.68, dc), Vector3(u - sg * 0.66, H + BEAM + 0.03, dc), 0.062, 0.055, Boxes.jit(DARK, 0.06), 0, 9)
		_log(bx, fr, s, Vector3(u, H - 0.02, dc), Vector3(u, H + 0.09, dc), 0.17, 0.15, Boxes.jit(DARK, 0.05), 2, 12)     # a collar on the deck
		# an iron strap over the beam, bolted to the upright on both faces
		T.hoop(bx, o, Vector3(s * u, by, -dc), 0, 0.12, 0.137, 0.075, IRON, Boxes.METAL, 14)
		for q: float in [-1.0, 1.0]:
			bx.sharp = true
			FB._box(bx, fr, s * u, H + BEAM - 0.13, dc + q * 0.112, 0.07, 0.4, 0.022, IRON, Boxes.METAL)
			bx.sharp = false
			for y: float in [0.05, 0.24]:
				_iron(bx, fr, s, Vector3(u, H + BEAM - y, dc + q * 0.12), Vector3(u, H + BEAM - y, dc + q * 0.14), 0.02, 0.014, 7, 2)
	_solid(lv, fr, s, uc - span - 0.35, uc + span + 0.35, H + BEAM, H + BEAM + 0.22, dc - 0.12, dc + 0.12)
	_log(bx, fr, s, Vector3(uc - span - 0.36, by, dc), Vector3(uc + span + 0.36, by, dc), 0.124, 0.114, Boxes.jit(WOOD, 0.04), 3, 14)
	for k in 3:
		var u := uc + (k - 1) * minf(0.62, span - 0.45)
		_noose(bx, fr, s * u, H + BEAM, dc, 0.78 + rng.randf_range(-0.05, 0.08) + (0.12 if k == 1 else 0.0), rng)
	# the door hangs from its hinges at the back of the opening
	for k in 4:
		var u := uc - HOLE + 0.03 + (k + 0.5) * (HOLE * 2 - 0.06) / 4.0
		FM._tilt(bx, fr, s * u, H - 0.48 - 0.006 * (k % 2), dc + HOLE - 0.09, Vector3((HOLE * 2 - 0.06) / 4.0 - 0.01, 0.84, 0.05), Vector3(-0.1, 0, 0), Boxes.jit(PLANK, 0.08), Boxes.OLDWOOD)
	for y: float in [0.25, 0.7]:
		FM._tilt(bx, fr, s * uc, H - y, dc + HOLE - 0.145 + (0.7 - y) * 0.1, Vector3(HOLE * 1.7, 0.1, 0.04), Vector3(-0.1, 0, 0), Boxes.jit(DARK, 0.06), Boxes.OLDWOOD)
	for sg: float in [-1.0, 1.0]:      # strap hinges round a pin
		bx.sharp = true
		FM._tilt(bx, fr, s * (uc + sg * 0.27), H - 0.27, dc + HOLE - 0.037, Vector3(0.05, 0.44, 0.012), Vector3(-0.1, 0, 0), IRON, Boxes.METAL)
		bx.sharp = false
		_iron(bx, fr, s, Vector3(uc + sg * 0.27 - 0.045, H - 0.045, dc + HOLE - 0.02), Vector3(uc + sg * 0.27 + 0.045, H - 0.045, dc + HOLE - 0.02), 0.021, 0.021, 8)
	# the lever: an iron bar with a turned grip in a slotted block, a rod under the deck to the door's bolt
	var lu := uc - HOLE - 0.38
	_b(lv, bx, fr, s, lu - 0.09, lu - 0.028, H - 0.01, H + 0.12, dc + 0.1, dc + 0.44, DARK)
	_b(lv, bx, fr, s, lu + 0.028, lu + 0.09, H - 0.01, H + 0.12, dc + 0.1, dc + 0.44, Boxes.dark(DARK, 0.93))
	_iron(bx, fr, s, Vector3(lu - 0.11, H + 0.075, dc + 0.28), Vector3(lu + 0.11, H + 0.075, dc + 0.28), 0.018, 0.018, 8)
	_iron(bx, fr, s, Vector3(lu, H - 0.02, dc + 0.305), Vector3(lu, H + 0.84, dc + 0.065), 0.024, 0.019, 8)
	var a := Vector3(lu, H + 0.82, dc + 0.07)
	var dir := Vector3(0, 0.963, -0.269)
	var was := a
	for q: Vector2 in [Vector2(0.0, 0.024), Vector2(0.03, 0.033), Vector2(0.09, 0.036), Vector2(0.15, 0.03), Vector2(0.18, 0.014)]:
		if q.x > 0.0:
			FB._rod(bx, fr, Vector3(was.x * s, was.y, was.z), Vector3(lu * s, a.y + dir.y * q.x, a.z + dir.z * q.x), was_r(q.x), q.y, Boxes.dark(DARK, 1.1), Boxes.GUNWOOD, 9, 3)
		was = a + dir * q.x
	_iron(bx, fr, s, Vector3(lu, H - 0.1, dc + 0.3), Vector3(uc - HOLE - 0.02, H - 0.1, dc + 0.1), 0.013, 0.013, 6)


## The grip's radius where the piece before the one ending at x ended.
static func was_r(x: float) -> float:
	return 0.024 if x < 0.05 else 0.033 if x < 0.1 else 0.036 if x < 0.16 else 0.03


## A rope of three twisted strands along the points (u, y, d); r: half its thickness, twist: turns a metre.
static func _rope(bx: Boxes, fr: Dictionary, pts: Array, r: float, twist := 7.0) -> void:
	var col := Boxes.jit(ROPE, 0.04)
	var last := pts.size() - 1
	var before := []
	var run := 0.0
	var x := Vector3.ZERO
	for n in pts.size():
		var d: Vector3 = (pts[mini(n + 1, last)] - pts[maxi(n - 1, 0)]).normalized()
		if n == 0:
			x = d.cross(Vector3(0, 0, 1) if absf(d.z) < 0.9 else Vector3(1, 0, 0)).normalized()
		else:
			x = (x - d * x.dot(d)).normalized()      # (carried along without turning)
			run += (pts[n] as Vector3).distance_to(pts[n - 1])
		var y := d.cross(x)
		var ring := []
		for k in 3:
			var a := (float(k) / 3.0 + run * twist) * TAU
			ring.append(pts[n] + (x * cos(a) + y * sin(a)) * r * 0.5)
		if n > 0:
			for k in 3:
				FB._rod(bx, fr, before[k], ring[k], r * 0.62, r * 0.62, Boxes.dark(col, 1.0 - 0.07 * k), Boxes.CLOTH, 5, 3 if n in [1, last] else 0)
		before = ring


## A rope from the beam (its underside at y), wound round it, ending in a hangman's knot and an empty loop.
static func _noose(bx: Boxes, fr: Dictionary, u: float, y: float, d: float, drop: float, rng: RandomNumberGenerator) -> void:
	var a := rng.randf_range(-0.5, 0.5)     # (it has twisted a little)
	const R := 0.0165
	var round_ := PackedVector2Array()      # a rope's cut
	for k in 7:
		round_.append(Vector2(cos(k * TAU / 6.0), sin(k * TAU / 6.0)))
	# four turns round the beam, side by side, coming down at the front
	var coil := []
	for k in 45:
		var t := k * TAU / 11.0
		var out := -Vector3.UP * cos(t) - (fr.n as Vector3) * sin(t)
		coil.append([FB._p(fr, u + (k / 44.0 - 0.5) * 0.13, y + 0.11, d) + out * 0.134, out, fr.t])
	Houses._sweep(bx, coil, Transform2D.IDENTITY.scaled(Vector2(R, R)) * round_, Boxes.dark(ROPE, 0.94), Boxes.CLOTH, true, true)
	FB._rod(bx, fr, Vector3(u + 0.05, y - 0.024, d), Vector3(u, y - 0.05, d), R, R, ROPE, Boxes.CLOTH, 6)
	# the drop, with a slight sway in it
	var line := []
	var n := int(drop / 0.05)
	for k in n + 1:
		var f := float(k) / n
		line.append(Vector3(u + 0.006 * sin(f * 5.0), y - 0.02 - (drop - 0.02) * f, d))
	_rope(bx, fr, line, R)
	# the knot: the end wound round and round itself, each turn a little askew
	var top := y - drop
	for k in 7:
		var c := Vector3(u, top - 0.006 - k * 0.028, d)
		var ring := []
		for m in 10:
			var t := m * TAU / 9.0
			var out := (fr.t as Vector3) * cos(t) + (fr.n as Vector3) * sin(t)
			ring.append([FB._p(fr, c.x, c.y + sin(t + a) * 0.005, c.z) + out * 0.033, out, Vector3.UP])
		Houses._sweep(bx, ring, Transform2D.IDENTITY.scaled(Vector2(0.0155, 0.0155)) * round_, Boxes.dark(ROPE, 0.9 + 0.12 * (k % 2)), Boxes.CLOTH, true)
	FB._rod(bx, fr, Vector3(u + 0.02, top - 0.02, d), Vector3(u + 0.055, top + 0.06, d - 0.01), 0.014, 0.017, ROPE, Boxes.CLOTH, 6)     # its cut end
	# the loop: a drop shape, hanging from the knot
	var c := top - 0.19 - 0.17
	var loop := []
	for k in 21:
		var t := k * TAU / 20.0
		var x := sin(t) * (0.35 + 0.65 * absf(sin(t / 2.0))) * 0.125
		loop.append(Vector3(u + x * cos(a), c + cos(t) * 0.18, d + x * sin(a)))
	_rope(bx, fr, loop, R)


## A plank bench facing the platform; `over`: knocked on its side.
static func _bench(lv: Level, bx: Boxes, fr: Dictionary, u: float, d: float, over: bool, rng: RandomNumberGenerator) -> void:
	var b := Basis(Vector3.UP, rng.randf_range(-0.07, 0.07) + (0.3 if over else 0.0))
	var at := FB._p(fr, u, 0, d)
	if over:
		b = b * Basis(Vector3.RIGHT, PI / 2)
		at.y = 0.15
	var base := Transform3D(Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3) * b, at)
	T.b(bx, base, Vector3(0, 0.455, -0.079), Vector3(1.6, 0.05, 0.15), Boxes.jit(PLANK, 0.08), Boxes.OLDWOOD)
	T.b(bx, base, Vector3(0.012, 0.453, 0.079), Vector3(1.6, 0.05, 0.15), Boxes.jit(PLANK, 0.08), Boxes.OLDWOOD)
	for sg: float in [-1.0, 1.0]:
		T.b(bx, base, Vector3(sg * 0.6, 0.41, 0), Vector3(0.12, 0.045, 0.27), Boxes.jit(DARK, 0.08), Boxes.OLDWOOD)
		for z: float in [-1.0, 1.0]:        # splayed round legs, their tenons showing in the seat
			T.round_bar(bx, base, Vector3(sg * 0.65, -0.005, z * 0.135), Vector3(sg * 0.6, 0.42, z * 0.085), 0.026, 0.031, Boxes.jit(DARK, 0.08), Boxes.OLDWOOD, 8, 1)
			T.round_bar(bx, base, Vector3(sg * 0.6, 0.47, z * 0.08), Vector3(sg * 0.6, 0.484, z * 0.08), 0.021, 0.019, Boxes.dark(DARK, 1.25), Boxes.OLDWOOD, 8, 2)
		T.round_bar(bx, base, Vector3(sg * 0.63, 0.16, -0.115), Vector3(sg * 0.63, 0.16, 0.115), 0.016, 0.016, DARK, Boxes.OLDWOOD, 6, 0)
	T.round_bar(bx, base, Vector3(-0.63, 0.16, 0), Vector3(0.63, 0.16, 0), 0.018, 0.018, DARK, Boxes.OLDWOOD, 7, 0)
	Houses._col_box(lv, base * Vector3(0, 0.24, 0), Vector3(1.6, 0.48, 0.3), base.basis)


## A plain pine coffin on the ground, widest at the shoulders, its lid pushed aside.
static func _coffin(lv: Level, bx: Boxes, fr: Dictionary, u: float, d: float, rng: RandomNumberGenerator) -> void:
	var base := Transform3D(Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3) * Basis(Vector3.UP, rng.randf_range(-0.05, 0.05)), FB._p(fr, u, 0, d))
	var out := [Vector2(-0.93, 0.18), Vector2(-0.36, 0.285), Vector2(0.92, 0.165)]      # one side, head to foot
	for sg: float in [-1.0, 1.0]:
		for k in 2:
			for y: float in [0.115, 0.302]:       # two boards high
				_plank(bx, base, Vector3(out[k].x, y, sg * out[k].y), Vector3(out[k + 1].x, y, sg * out[k + 1].y), 0.182, Boxes.jit(PINE, 0.06))
		for q: Vector2 in out:                    # battens over the joints
			T.bs(bx, base, Vector3(q.x - signf(q.x) * 0.03, 0.205, sg * (q.y + 0.016)), Vector3(0.05, 0.35, 0.02), Boxes.dark(PINE, 0.86), Boxes.OLDWOOD)
	for q: Array in [[-0.93, 0.18], [0.92, 0.165]]:
		_plank(bx, base, Vector3(q[0], 0.2075, -q[1]), Vector3(q[0], 0.2075, q[1]), 0.366, Boxes.jit(PINE, 0.06))
	_lid(bx, base * Transform3D(Basis.IDENTITY, Vector3(0, 0.06, 0)), out, 0.0, 0.03, Boxes.dark(PINE, 0.6))
	var lid := base * Transform3D(Basis.from_euler(Vector3(0.12, 0.13, 0)), Vector3(0.05, 0.452, 0.1))
	_lid(bx, lid, out, 0.025, 0.028, Boxes.jit(PINE, 0.05))
	for x: float in [-0.55, 0.45]:
		T.bs(bx, lid, Vector3(x, 0.012, 0), Vector3(0.09, 0.022, 0.4), Boxes.dark(PINE, 0.88), Boxes.OLDWOOD)
	T.bs(bx, lid, Vector3(-0.28, 0.006, 0), Vector3(0.36, 0.014, 0.055), Boxes.dark(DARK, 0.8), Boxes.OLDWOOD)      # a plain cross on it
	T.bs(bx, lid, Vector3(-0.33, 0.009, 0), Vector3(0.055, 0.014, 0.22), Boxes.dark(DARK, 0.8), Boxes.OLDWOOD)
	Houses._col_box(lv, base * Vector3(0, 0.23, 0), Vector3(1.86, 0.46, 0.56), base.basis)


## An upright board from a to b (its middle line), h high.
static func _plank(bx: Boxes, o: Transform3D, a: Vector3, b: Vector3, h: float, col: Color) -> void:
	var d := b - a
	bx.add_xf(o * Transform3D(Basis(Vector3.UP, atan2(-d.z, d.x)) * Basis.from_scale(Vector3(d.length() + 0.02, h, 0.028)), (a + b) / 2.0), col, Boxes.OLDWOOD)


## The coffin's six-sided outline as a board lying flat, `more` wider all round.
static func _lid(bx: Boxes, o: Transform3D, out: Array, more: float, thick: float, col: Color) -> void:
	var top := PackedVector2Array()
	var low := PackedVector2Array()
	for q: Vector2 in out:
		top.append(Vector2(q.x + signf(q.x) * (more if absf(q.x) > 0.5 else 0.0), q.y + more))
		low.append(Vector2(q.x + signf(q.x) * (more if absf(q.x) > 0.5 else 0.0), -q.y - more))
	var n := o.basis.y.normalized()
	var x := o.basis.x.normalized()
	var to := Houses._tile(bx, o.origin)
	to.add_slab(top, low, o.origin, x, n.cross(x), n, thick, col, Boxes.OLDWOOD)
	if to != bx:
		to.lift = 0.0
	# (its short ends)
	for q: Vector2 in [out[0], out[2]]:
		var e := signf(q.x)
		T.bs(bx, o, Vector3(q.x + e * (more + 0.004), -thick / 2.0, 0), Vector3(0.012, thick * 0.96, 2.0 * (q.y + more) * 0.99), col, Boxes.OLDWOOD)
