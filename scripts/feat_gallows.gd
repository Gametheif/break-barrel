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
static func _b(lv: Level, bx: Boxes, fr: Dictionary, s: float, u0: float, u1: float, y0: float, y1: float, d0: float, d1: float, col: Color, solid := false, m := Boxes.PLANKS) -> void:
	FB._span(lv, bx, fr, minf(u0 * s, u1 * s), maxf(u0 * s, u1 * s), y0, y1, d0, d1, col, m, solid)


static func _deck(lv: Level, bx: Boxes, fr: Dictionary, s: float, e0: float, e1: float, d0: float, d1: float, uc: float, dc: float) -> void:
	# posts, footed on flat stones
	for u: float in [e0 + 0.12, uc, e1 - 0.12]:
		for d: float in [d0 + 0.12, d1 - 0.12]:
			_b(lv, bx, fr, s, u - 0.09, u + 0.09, 0.0, H - 0.08, d - 0.09, d + 0.09, Boxes.jit(WOOD, 0.06), true)
			_b(lv, bx, fr, s, u - 0.17, u + 0.17, -0.05, 0.06, d - 0.17, d + 0.17, Boxes.jit(Color(0.58, 0.52, 0.47), 0.06), false, Boxes.ROCK)
	# planks across, laid round the trapdoor's opening
	var n := int(round((e1 - e0) / 0.22))
	var w := (e1 - e0) / n
	for k in n:
		var a := e0 + w * k + 0.006
		var b := e0 + w * (k + 1) - 0.006
		var col := Boxes.jit(PLANK, 0.1)
		if b < uc - HOLE or a > uc + HOLE:
			_b(lv, bx, fr, s, a, b, H - 0.06, H, d0 - 0.03, d1 + 0.03, col)
			continue
		_b(lv, bx, fr, s, a, b, H - 0.06, H, d0 - 0.03, dc - HOLE, col)
		_b(lv, bx, fr, s, a, b, H - 0.06, H, dc + HOLE, d1 + 0.03, col)
	# (planks straddling the opening's sides are cut by its trim)
	for sg: float in [-1.0, 1.0]:
		_b(lv, bx, fr, s, uc + sg * HOLE - (0.0 if sg > 0 else 0.23), uc + sg * HOLE + (0.23 if sg > 0 else 0.0), H - 0.05, H + 0.012, dc - HOLE - 0.1, dc + HOLE + 0.1, Boxes.jit(DARK, 0.05))
	for q: Array in [[e0, uc - HOLE, d0, d1], [uc + HOLE, e1, d0, d1], [uc - HOLE, uc + HOLE, d0, dc - HOLE], [uc - HOLE, uc + HOLE, dc + HOLE, d1]]:
		var su: float = q[1] - q[0]
		var sd: float = q[3] - q[2]
		Houses._col_box(lv, FB._p(fr, s * (q[0] + q[1]) / 2.0, H - 0.05, (q[2] + q[3]) / 2.0), FB._size(fr, su, 0.1, sd))
	# beams round the edge, just under the planks
	for d: float in [d0 + 0.0, d1 - 0.0]:
		_b(lv, bx, fr, s, e0 + 0.02, e1 - 0.02, H - 0.2, H - 0.07, d - 0.02, d + 0.02, Boxes.jit(DARK, 0.05))
	for u: float in [e0 + 0.0, e1 - 0.0]:
		_b(lv, bx, fr, s, u - 0.018, u + 0.018, H - 0.19, H - 0.075, d0 + 0.02, d1 - 0.02, Boxes.jit(DARK, 0.05))
	# braces across the back and the far end
	var by := (H - 0.25) / 2.0 + 0.08
	for bay: Array in [[e0 + 0.12, uc], [uc, e1 - 0.12]]:
		var l: float = bay[1] - bay[0]
		var a := atan2(H - 0.45, l)
		for sg: float in [-1.0, 1.0]:
			FM._tilt(bx, fr, s * (bay[0] + bay[1]) / 2.0, by, d1 - 0.0 + sg * 0.018, Vector3(l / cos(a), 0.11, 0.03), Vector3(0, 0, sg * a), Boxes.jit(DARK, 0.08), Boxes.GUNWOOD)
	var a2 := atan2(H - 0.45, DW - 0.24)
	FM._tilt(bx, fr, s * (e0 + 0.01), by, (d0 + d1) / 2.0, Vector3(0.03, 0.11, (DW - 0.24) / cos(a2)), Vector3(a2, 0, 0), Boxes.jit(DARK, 0.08), Boxes.GUNWOOD)


## Steps down from the deck's end e1: open treads between two stringers, a smooth ramp to walk on under them, a handrail.
static func _steps(lv: Level, bx: Boxes, fr: Dictionary, s: float, e1: float, ds: float) -> void:
	var n := 10
	for k in range(1, n):     # (the tenth is the deck itself)
		var y := H * (n - k) / n
		var u := e1 + RUN * (k - 0.5) / n
		_b(lv, bx, fr, s, u - RUN / n / 2.0 - 0.02, u + RUN / n / 2.0 + 0.02, y - 0.05, y, ds - SW / 2.0 + 0.05, ds + SW / 2.0 - 0.05, Boxes.jit(PLANK, 0.09), false, Boxes.GUNWOOD)
	var ang := atan2(H, RUN)
	var ln := sqrt(H * H + RUN * RUN)
	for sg: float in [-1.0, 1.0]:
		FM._tilt(bx, fr, s * (e1 + RUN / 2.0 - 0.08), H / 2.0 - 0.1, ds + sg * (SW / 2.0 - 0.02), Vector3(ln - 0.1, 0.24, 0.05), Vector3(0, 0, -s * ang), Boxes.jit(DARK, 0.06), Boxes.GUNWOOD)
	var basis := Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3) * Basis(Vector3.BACK, -s * ang)
	# (its top surface runs from the deck's edge to the ground, on a little into both)
	var mid := FB._p(fr, s * (e1 + RUN / 2.0), H / 2.0, ds) - basis.y * 0.08
	Houses._col_box(lv, mid, Vector3(ln + 0.1, 0.16, SW), basis)
	var side := ds - SW / 2.0 + 0.0
	for k in 3:
		var u := e1 + 0.35 + k * 1.1
		var y := H * (1.0 - (u - e1) / RUN)
		_b(lv, bx, fr, s, u - 0.035, u + 0.035, y - 0.12, y + 0.88, side - 0.035, side + 0.035, Boxes.jit(WOOD, 0.06), true)
	FM._tilt(bx, fr, s * (e1 + RUN / 2.0 - 0.0), H / 2.0 + 0.9, side, Vector3(ln * 0.92, 0.07, 0.09), Vector3(0, 0, -s * ang), Boxes.jit(WOOD, 0.05), Boxes.GUNWOOD)
	Houses._col_box(lv, FB._p(fr, s * (e1 + RUN / 2.0), H / 2.0 + 0.9, side), Vector3(ln * 0.92, 0.07, 0.09), basis)


## Plank railings: along the back and the far end, and the front but for a gap before the trapdoor. Waist
## high to the hangman and no more: any higher and he can't see or shoot down at the road over it.
static func _rails(lv: Level, bx: Boxes, fr: Dictionary, s: float, e0: float, e1: float, d0: float, d1: float, uc: float, ds: float) -> void:
	var i0 := e0 + 0.06
	var i1 := e1 - 0.06
	var f := d0 + 0.06
	var b := d1 - 0.06
	for p: Vector2 in [Vector2(i0, f), Vector2(uc - 0.55, f), Vector2(uc + 0.55, f), Vector2(i1, f), Vector2(i0, (f + b) / 2.0), Vector2(i0, b), Vector2(uc, b), Vector2(i1, b), Vector2(i1, ds - SW / 2.0 + 0.0)]:
		_b(lv, bx, fr, s, p.x - 0.05, p.x + 0.05, H - 0.02, H + 0.78, p.y - 0.05, p.y + 0.05, Boxes.jit(WOOD, 0.06), true)
	for y: float in [0.16, 0.47]:
		for q: Array in [[i0 + 0.05, uc - 0.6, f], [uc + 0.6, i1 - 0.05, f], [i0 + 0.05, uc - 0.05, b], [uc + 0.05, i1 - 0.05, b]]:
			_b(lv, bx, fr, s, q[0], q[1], H + y, H + y + 0.21, q[2] - 0.02, q[2] + 0.02, Boxes.jit(PLANK, 0.1), true, Boxes.GUNWOOD)
		for q: Array in [[i0, f + 0.05, (f + b) / 2.0 - 0.05], [i0, (f + b) / 2.0 + 0.05, b - 0.05], [i1, f + 0.05, ds - SW / 2.0 - 0.05]]:
			_b(lv, bx, fr, s, q[0] - 0.02, q[0] + 0.02, H + y + 0.015, H + y + 0.225, q[1], q[2], Boxes.jit(PLANK, 0.1), true, Boxes.GUNWOOD)


## Uprights, beam, knees, ropes with nooses, the trapdoor hanging open and its lever.
static func _gallows(lv: Level, bx: Boxes, fr: Dictionary, s: float, e0: float, e1: float, uc: float, dc: float, rng: RandomNumberGenerator) -> void:
	var span := minf((e1 - e0) / 2.0 - 0.3, 1.5)
	for sg: float in [-1.0, 1.0]:
		var u := uc + sg * span
		_b(lv, bx, fr, s, u - 0.1, u + 0.1, H - 0.03, H + BEAM, dc - 0.1, dc + 0.1, Boxes.jit(WOOD, 0.05), true)
		FM._tilt(bx, fr, s * (u - sg * 0.33), H + BEAM - 0.36, dc, Vector3(0.11, 0.95, 0.11), Vector3(0, 0, -s * sg * PI / 4), Boxes.jit(DARK, 0.06), Boxes.GUNWOOD)
	_b(lv, bx, fr, s, uc - span - 0.35, uc + span + 0.35, H + BEAM, H + BEAM + 0.22, dc - 0.12, dc + 0.12, Boxes.jit(WOOD, 0.04), true, Boxes.GUNWOOD)
	for k in 3:
		var u := uc + (k - 1) * minf(0.62, span - 0.45)
		_noose(bx, fr, s * u, H + BEAM, dc, 0.78 + rng.randf_range(-0.05, 0.08) + (0.12 if k == 1 else 0.0), rng)
	# the door hangs from its hinges at the back of the opening
	for k in 4:
		var u := uc - HOLE + 0.03 + (k + 0.5) * (HOLE * 2 - 0.06) / 4.0
		FM._tilt(bx, fr, s * u, H - 0.48, dc + HOLE - 0.09, Vector3((HOLE * 2 - 0.06) / 4.0 - 0.012, 0.84, 0.05), Vector3(-0.1, 0, 0), Boxes.jit(PLANK, 0.08), Boxes.GUNWOOD)
	for y: float in [0.25, 0.7]:
		FM._tilt(bx, fr, s * uc, H - y, dc + HOLE - 0.145 + (0.7 - y) * 0.1, Vector3(HOLE * 1.7, 0.1, 0.04), Vector3(-0.1, 0, 0), Boxes.jit(DARK, 0.06), Boxes.GUNWOOD)
	# the lever
	var lu := uc - HOLE - 0.38
	_b(lv, bx, fr, s, lu - 0.07, lu + 0.07, H - 0.01, H + 0.12, dc + 0.12, dc + 0.42, DARK, false, Boxes.GUNWOOD)
	FM._tilt(bx, fr, s * lu, H + 0.5, dc + 0.16, Vector3(0.035, 0.95, 0.045), Vector3(0.28, 0, 0), Houses.IRON, Boxes.METAL)
	FM._tilt(bx, fr, s * lu, H + 0.93, dc + 0.035, Vector3(0.05, 0.16, 0.06), Vector3(0.28, 0, 0), DARK, Boxes.GUNWOOD)


## A rope from the beam (its underside at y), wound round it, ending in a hangman's knot and an empty loop.
static func _noose(bx: Boxes, fr: Dictionary, u: float, y: float, d: float, drop: float, rng: RandomNumberGenerator) -> void:
	for k in 3:
		FB._box(bx, fr, u + (k - 1) * 0.053, y + 0.11, d, 0.05, 0.262 + k * 0.004, 0.28 + k * 0.004, Boxes.jit(ROPE, 0.06), Boxes.PLAIN)
	FB._box(bx, fr, u, y - drop / 2.0, d, 0.034, drop, 0.034, ROPE, Boxes.PLAIN)
	var a := rng.randf_range(-0.5, 0.5)     # (it has twisted a little)
	for k in 6:
		FM._tilt(bx, fr, u, y - drop - k * 0.034, d, Vector3(0.085, 0.028, 0.075), Vector3(0, a, 0.1), Boxes.jit(ROPE, 0.09), Boxes.PLAIN)
	var c := y - drop - 0.2 - 0.17
	for k in 10:
		var t := k * TAU / 10.0
		var p := Vector2(sin(t) * 0.115, cos(t) * 0.17)
		var q := Vector2(cos(t) * 0.115, -sin(t) * 0.17)     # along the loop
		FM._tilt(bx, fr, u + p.x * cos(a), c + p.y, d + p.x * sin(a), Vector3(q.length() * TAU / 10.0 + 0.015, 0.032, 0.032), Vector3(0, a, atan2(q.y, q.x)), ROPE, Boxes.PLAIN)


## A plank bench facing the platform; `over`: knocked on its side.
static func _bench(lv: Level, bx: Boxes, fr: Dictionary, u: float, d: float, over: bool, rng: RandomNumberGenerator) -> void:
	var b := Basis(Vector3.UP, rng.randf_range(-0.07, 0.07) + (0.3 if over else 0.0))
	var at := FB._p(fr, u, 0, d)
	if over:
		b = b * Basis(Vector3.RIGHT, PI / 2)
		at.y = 0.15
	var base := Transform3D(Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3) * b, at)
	var put := func(pos: Vector3, size: Vector3, col: Color) -> void:
		bx.add_xf(base * Transform3D(Basis.from_scale(size), pos), col, Boxes.GUNWOOD)
	put.call(Vector3(0, 0.45, 0), Vector3(1.6, 0.05, 0.3), Boxes.jit(PLANK, 0.08))
	put.call(Vector3(0, 0.37, 0), Vector3(1.3, 0.09, 0.04), DARK)
	for sg: float in [-1.0, 1.0]:
		put.call(Vector3(sg * 0.6, 0.21, 0), Vector3(0.05, 0.44, 0.26), Boxes.jit(DARK, 0.08))
	Houses._col_box(lv, base * Vector3(0, 0.24, 0), Vector3(1.6, 0.48, 0.3), base.basis)


## A plain pine coffin on the ground, its lid pushed aside.
static func _coffin(lv: Level, bx: Boxes, fr: Dictionary, u: float, d: float, rng: RandomNumberGenerator) -> void:
	var base := Transform3D(Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3) * Basis(Vector3.UP, rng.randf_range(-0.05, 0.05)), FB._p(fr, u, 0, d))
	var put := func(pos: Vector3, size: Vector3, e: Vector3, col: Color) -> void:
		bx.add_xf(base * Transform3D(Basis.from_euler(e) * Basis.from_scale(size), pos), col, Boxes.GUNWOOD)
	put.call(Vector3(0, 0.05, 0), Vector3(1.8, 0.04, 0.4), Vector3.ZERO, Boxes.dark(PINE, 0.6))
	for sg: float in [-1.0, 1.0]:     # widest at the shoulders
		put.call(Vector3(-0.62, 0.21, sg * 0.245), Vector3(0.62, 0.36, 0.03), Vector3(0, sg * 0.16, 0), Boxes.jit(PINE, 0.06))
		put.call(Vector3(0.28, 0.21, sg * 0.23), Vector3(1.24, 0.36, 0.03), Vector3(0, -sg * 0.1, 0), Boxes.jit(PINE, 0.06))
	put.call(Vector3(-0.92, 0.21, 0), Vector3(0.03, 0.355, 0.4), Vector3.ZERO, Boxes.jit(PINE, 0.06))
	put.call(Vector3(0.89, 0.21, 0), Vector3(0.03, 0.355, 0.35), Vector3.ZERO, Boxes.jit(PINE, 0.06))
	put.call(Vector3(0.05, 0.44, 0.1), Vector3(1.84, 0.03, 0.5), Vector3(0.12, 0.13, 0), Boxes.jit(PINE, 0.05))
	Houses._col_box(lv, base * Vector3(0, 0.23, 0), Vector3(1.86, 0.46, 0.56), base.basis)
