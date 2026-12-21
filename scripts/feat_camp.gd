extends RefCounted
## Set piece "camp" (features.gd): an outlaw camp beside the road. One or two covered wagons (canvas on bows, spoked
## wheels, a tongue) as solid cover, canvas tents, bedrolls, log seats round a campfire (small flames, a flickering
## warm light, thin smoke) with a pot hanging from a tripod, crates and a few barrels. 4-6 outlaws round the fire; they
## stay there until you come near or shoot at them, then fight like the rest.
##
## Map: the plot (6x6 to 9x9 cells) is "Y", solid to the route check, open ground in the game. It may cut back into
## the canyon rock. Placing, box helpers, smoke and the outlaws' waking up are feat_train.gd's.
## Everything is built as if the ground there is y = 0. Local frame: x towards the road, z along it, the plot's
## middle at (0, 0).

const T := preload("res://scripts/feat_train.gd")
const CH := "Y"
const SIZES := [Vector2i(9, 9), Vector2i(8, 9), Vector2i(8, 8), Vector2i(7, 9), Vector2i(7, 8), Vector2i(7, 7), Vector2i(6, 7), Vector2i(6, 6)]

const CANVAS := Color(0.86, 0.79, 0.66)
const TENT := Color(0.78, 0.69, 0.53)
const WOOD := Color(0.48, 0.34, 0.21)
const DARK := Color(0.3, 0.21, 0.14)
const WAGON := Color(0.27, 0.36, 0.38)        # faded blue-green paint
const WHEEL := Color(0.52, 0.22, 0.14)
const LOG := Color(0.4, 0.29, 0.2)
const SAWN := Color(0.7, 0.54, 0.35)
const IRON := Color(0.17, 0.165, 0.16)
const ASH := Color(0.33, 0.3, 0.28)
const STONE := Color(0.55, 0.5, 0.45)


static func place(gen: LevelGen) -> Dictionary:
	return T.find(gen, SIZES, CH, func(_vi: int, _head: int) -> float: return 0.0)


static func frame(data: Dictionary) -> Transform3D:
	var r: Rect2i = data.rect
	return Transform3D(Basis(Vector3(float(data.side), 0, 0), Vector3.UP, Vector3(0, 0, float(data.head))),
			Vector3(r.position.x + r.size.x / 2.0, 0, r.position.y + r.size.y / 2.0))


static func build(lv: Level, data: Dictionary, bx: ChunkBoxes, _glow: ChunkBoxes) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.seed)
	var r: Rect2i = data.rect
	lv.floor_cells = lv.floor_cells.filter(func(c: Vector2i) -> bool: return not r.has_point(c))
	var o := frame(data)
	var hx := r.size.x / 2.0
	var hz := r.size.y / 2.0
	var two := r.size.x >= 8 and r.size.y >= 8          # room for a second wagon and a second tent
	var fire := Vector3(0.45, 0, -0.1 if two else (-0.55 if hz > 3.0 else -0.8))

	# wagon 1 along the back, wagon 2 across the end
	_wagon(lv, bx, o * _at(Vector3(-hx + 1.25, 0, 0.45), 0.0), rng, CANVAS)
	if two:
		_wagon(lv, bx, o * _at(Vector3(0.6, 0, -hz + 1.2), PI / 2 + 0.05), rng, Boxes.dark(CANVAS, 0.93))
	# tents at the other end, open towards the fire
	var tz := hz - (1.35 if hz > 3.0 else 1.2)
	_tent(lv, bx, o * _at(Vector3(hx - 1.55, 0, tz), 0.12), rng)
	if two:
		_tent(lv, bx, o * _at(Vector3(hx - 4.05, 0, tz + 0.05), -0.08), rng)
	# the fire
	_fire(lv, bx, o, fire, rng)
	# log seats: towards the back and either side, the road side open
	for a: float in [PI, PI * 0.5 + 0.25, -PI * 0.5 - 0.3]:
		if a < 3.0 and not two:
			continue                                     # (small camp: no room for more than one)
		var p := fire + Vector3(cos(a), 0, sin(a)) * 1.3
		_log(lv, bx, o * _at(p, -a + PI / 2), rng, rng.randf_range(1.0, 1.25))
	# bedrolls
	if two:
		_bedroll(bx, o * _at(Vector3(hx - 0.75, 0, fire.z - 1.35), rng.randf_range(-0.15, 0.15)), rng)
		_bedroll(bx, o * _at(Vector3(hx - 0.85, 0, fire.z + 1.0), PI / 2 + rng.randf_range(-0.15, 0.15)), rng)
	# stores: crates against the tail of the wagon, barrels
	var cz := hz - 0.6
	T.crate(lv, bx, o, Vector3(-hx + 0.65, 0, cz), 0.8, 0.07)
	T.crate(lv, bx, o, Vector3(-hx + 0.7, 0.8, cz - 0.03), 0.55, 0.4)
	T.sack(bx, o, Vector3(-hx + 1.35, 0, cz + 0.12), 0.5, 1.1)
	T.sack(bx, o, Vector3(-hx + 1.7, 0, cz + 0.22), 1.9, 0.9)
	var kegs := [Vector3(hx - 0.55, 0, -hz + 0.65), Vector3(hx - 0.5, 0, -hz + 1.35)]
	if not two:
		if hz > 3.0:
			kegs.append(Vector3(hx - 1.25, 0, -hz + 0.6))
		T.crate(lv, bx, o, Vector3(-0.55, 0, -hz + 0.6), 0.75, -0.1)
	var red := rng.randi_range(0, kegs.size() - 1) if rng.randf() < 0.65 else -1
	for k in kegs.size():
		var br := Barrel.new()
		br.explosive = k == red
		br.position = o * ((kegs[k] as Vector3) + Vector3(0, 0.455, 0))
		lv.add_child(br)
	_rifles(bx, o * _at(Vector3(hx - 2.55 if two else 0.15, 0, hz - 0.55 if two else hz - 0.6), 0.3))

	# the outlaws, round the fire
	var ring := [["gunslinger", 0.55, 2.05], ["gunslinger", -0.7, 2.0], ["rifleman", 2.45, 1.95], ["brute", -2.4, 2.0]]
	if not two:
		ring = [["gunslinger", 0.3, 1.75], ["gunslinger", -0.68, 1.75], ["rifleman", 1.98, 1.72], ["brute", -1.5, 1.4]]
	var n := rng.randi_range(5, 6) if two else 4
	if n >= 5:
		ring.append(["gunslinger", -0.05, 1.9])
	if n >= 6:
		ring.append(["rifleman", 0.12, 3.1])
	var gang := []
	for e: Array in ring:
		gang.append([e[0], fire + Vector3(cos(e[1]), 0, sin(e[1])) * float(e[2]), false])
	T.outlaws(lv, o, gang, "camp", 13.0)
	data["outlaws"] = gang.size()
	data["fire"] = o * fire
	data["way_in"] = o * Vector3(hx + 0.8, 0, 0)
	data["edge"] = o * Vector3(hx - 0.3, 0, fire.z)
	data["round"] = [o * (fire + Vector3(0.8, 0, 0.8)), o * (fire + Vector3(1.05, 0, 0)), o * (fire + Vector3(0.75, 0, -0.95))]
	data["wagon"] = o * Vector3(-hx + 1.25, 0, 0.45)


static func _at(p: Vector3, a: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, a), p)


## A flat upright piece of canvas from (x0) to (x1) whose top edge runs from height y0 to y1; h tall (its foot is
## out of sight, under the ground or inside a wagon).
static func _flap(bx: Boxes, o: Transform3D, x0: float, y0: float, x1: float, y1: float, h: float, z: float, col: Color) -> void:
	bx.add_xf(o * Transform3D(Basis(Vector3(x1 - x0, y1 - y0, 0), Vector3(0, h, 0), Vector3(0, 0, 0.02)), Vector3((x0 + x1) / 2.0, (y0 + y1 - h) / 2.0, z)), col, Boxes.ADOBE + 10)


## A covered wagon, 3 m long, its tongue towards -z.
static func _wagon(lv: Level, bx: Boxes, o: Transform3D, rng: RandomNumberGenerator, canvas: Color) -> void:
	const L := 2.8
	# running gear
	for e: Array in [[-0.95, 0.42], [0.95, 0.52]]:
		var z: float = e[0]
		var rr: float = e[1]
		for s: float in [-1.0, 1.0]:
			T.wheel(bx, o, Vector3(s * 0.8, rr, z), rr, 0.075, WHEEL, IRON)
		T.rod(bx, o, Vector3(0, rr, z), 0.05, 1.6, 0, DARK, Boxes.PLANKS, 4)
		T.b(bx, o, Vector3(0, (rr + 0.72) / 2.0 + 0.02, z), Vector3(0.95, 0.72 - rr, 0.14), DARK, Boxes.PLANKS)
	T.b(bx, o, Vector3(0, 0.5, 0), Vector3(0.09, 0.09, 1.95), DARK, Boxes.PLANKS)
	# tongue resting on the ground, with its crossbar
	T.bar(bx, o, Vector3(0, 0.5, -0.95), Vector3(0.12, 0.05, -2.55), 0.08, 0.09, DARK, Boxes.PLANKS)
	T.bar(bx, o, Vector3(-0.4, 0.3, -1.75), Vector3(0.5, 0.33, -1.68), 0.06, 0.06, DARK, Boxes.PLANKS)
	# box: floor, sides flaring a little, ends
	T.b(bx, o, Vector3(0, 0.76, 0), Vector3(1.12, 0.08, L), WOOD, Boxes.PLANKS)
	for s: float in [-1.0, 1.0]:
		T.b(bx, o, Vector3(s * 0.585, 1.0, 0), Vector3(0.05, 0.52, L + 0.04), WAGON, Boxes.SIDING + 10, Vector3(0, 0, -s * 0.09))
		T.b(bx, o, Vector3(s * 0.62, 1.27, 0), Vector3(0.09, 0.05, L + 0.12), DARK, Boxes.PLANKS)
		for z: float in [-1.15, 0.0, 1.15]:
			T.b(bx, o, Vector3(s * 0.625, 1.0, z), Vector3(0.045, 0.56, 0.07), DARK, Boxes.PLANKS, Vector3(0, 0, -s * 0.09))
		T.b(bx, o, Vector3(0, 0.98, s * (L / 2.0 - 0.03)), Vector3(1.14, 0.44, 0.05), WAGON, Boxes.SIDING + 10)
	T.b(bx, o, Vector3(-0.68, 0.98, 0.42), Vector3(0.14, 0.3, 0.55), DARK, Boxes.PLANKS)      # tool box on the side
	# canvas over the bows: a tall arch, sagging a little between them
	const N := 9
	var arch := []
	for k in N + 1:
		var a := PI * k / N
		arch.append(Vector2(cos(a) * 0.68, 1.24 + 1.12 * pow(sin(a), 0.8)))
	for k in N:
		var p: Vector2 = arch[k]
		var q: Vector2 = arch[k + 1]
		var d := q - p
		var ang := atan2(d.y, d.x)
		for seg in 4:
			var z := -1.155 + seg * 0.77
			T.b(bx, o, Vector3((p.x + q.x) / 2.0, (p.y + q.y) / 2.0, z), Vector3(d.length() + 0.015, 0.025, 0.775), Boxes.dark(canvas, 1.0 - 0.03 * (seg % 2)), Boxes.ADOBE + 10, Vector3(0, 0, ang))
		for z: float in [-1.53, -0.77, 0.0, 0.77, 1.53]:
			T.b(bx, o, Vector3((p.x + q.x) / 2.0, (p.y + q.y) / 2.0, z), Vector3(d.length() + 0.02, 0.05, 0.05), Boxes.dark(canvas, 0.84), Boxes.ADOBE + 10, Vector3(0, 0, ang))
	# the front is laced shut, the tail open with the stores in view
	for k in N:
		var p: Vector2 = arch[k + 1]
		var q: Vector2 = arch[k]
		_flap(bx, o, p.x, p.y, q.x, q.y, maxf(p.y, q.y) - 1.1, -1.38, Boxes.dark(canvas, 0.9))
	T.b(bx, o, Vector3(0, 1.75, -1.395), Vector3(0.03, 1.0, 0.02), DARK)
	T.b(bx, o, Vector3(-0.22, 1.08, 1.0), Vector3(0.55, 0.55, 0.5), Boxes.jit(Breakable.CRATE_C, 0.08), Boxes.CRATE, Vector3(0, 0.1, 0))
	T.sack(bx, o, Vector3(0.3, 0.8, 1.1), rng.randf() * 3.0, 1.25)
	T.sack(bx, o, Vector3(0.28, 0.8, 0.6), rng.randf() * 3.0, 1.3)
	T.b(bx, o, Vector3(0, 1.0, -0.3), Vector3(1.0, 0.4, 1.3), Color(0.42, 0.33, 0.26), Boxes.ADOBE + 10, Vector3(0.05, 0.05, 0.03))
	# bucket and a lantern (unlit) at the tail
	T.rod(bx, o, Vector3(0.42, 0.62, 1.56), 0.12, 0.22, 1, WOOD, Boxes.PLANKS)
	T.bar(bx, o, Vector3(0.42, 0.74, 1.56), Vector3(0.42, 0.95, 1.43), 0.02, 0.02, IRON)
	# solid cover from the axles up, the wheels
	T.solid(lv, o, Vector3(0, 1.38, 0), Vector3(1.3, 1.85, L + 0.3))
	for s: float in [-1.0, 1.0]:
		T.solid(lv, o, Vector3(s * 0.8, 0.42, -0.95), Vector3(0.12, 0.84, 0.7))
		T.solid(lv, o, Vector3(s * 0.8, 0.52, 0.95), Vector3(0.12, 1.04, 0.86))
	T.solid(lv, o, Vector3(0, 0.3, 0), Vector3(0.9, 0.5, 2.1))
	T.solid(lv, o, Vector3(0.08, 0.25, -1.9), Vector3(0.3, 0.5, 1.3))


## A canvas ridge tent, 2 m wide, 2.2 m long, 1.65 m high, open at -z, blankets inside.
static func _tent(lv: Level, bx: Boxes, o: Transform3D, rng: RandomNumberGenerator) -> void:
	const H := 1.65
	const HW := 1.0
	const L := 2.1
	var a := atan2(H, HW)
	var sl := sqrt(H * H + HW * HW)
	var col := Boxes.jit(TENT, 0.05)
	for s: float in [-1.0, 1.0]:
		var c := Vector3(s * HW / 2.0, H / 2.0, 0)
		T.b(bx, o, c, Vector3(sl + 0.04, 0.025, L), Boxes.dark(col, 0.97 + 0.03 * s), Boxes.ADOBE + 10, Vector3(0, 0, -s * a))
		T.b(bx, o, c + Vector3(s * 0.012, 0.012, 0), Vector3(sl, 0.03, 0.05), Boxes.dark(col, 0.8), Boxes.ADOBE + 10, Vector3(0, 0, -s * a))   # seam
		T.solid(lv, o, c, Vector3(sl, 0.06, L), Vector3(0, 0, -s * a))
		_flap(bx, o, 0, H - 0.02, s * HW, 0.0, H, L / 2.0 - 0.04, Boxes.dark(col, 0.85))
		_flap(bx, o, s * 0.42, H * 0.58 - 0.02, s * HW, 0.0, H, -L / 2.0 + 0.05, Boxes.dark(col, 0.92))       # door flaps, tied back
		T.bar(bx, o, Vector3(s * 0.42, 0.95, -L / 2.0 + 0.03), Vector3(s * 0.5, 0.0, -L / 2.0 + 0.0), 0.05, 0.035, Boxes.dark(col, 0.8), Boxes.ADOBE + 10)
		for z: float in [-L / 2.0 + 0.1, L / 2.0 - 0.1]:                                                   # guy pegs
			T.b(bx, o, Vector3(s * (HW + 0.12), 0.06, z), Vector3(0.04, 0.18, 0.04), DARK, 0, Vector3(0, 0, s * 0.4))
	T.b(bx, o, Vector3(0, H + 0.01, 0), Vector3(0.07, 0.07, L + 0.3), DARK, Boxes.PLANKS, Vector3(0, 0, PI / 4))
	T.b(bx, o, Vector3(0, H / 2.0 + 0.03, -L / 2.0 - 0.03), Vector3(0.06, H + 0.06, 0.06), DARK, Boxes.PLANKS)
	T.solid(lv, o, Vector3(0, H * 0.4, L / 2.0 - 0.05), Vector3(1.0, H * 0.8, 0.06))
	T.solid(lv, o, Vector3(0, H / 2.0, -L / 2.0 - 0.03), Vector3(0.07, H, 0.07))
	_bedroll(bx, o * _at(Vector3(0.02, 0, 0.0), 0.05), rng)


## A blanket spread on the ground with a rolled one for a pillow (head at +z).
static func _bedroll(bx: Boxes, o: Transform3D, rng: RandomNumberGenerator) -> void:
	var col: Color = [Color(0.5, 0.17, 0.13), Color(0.27, 0.31, 0.4), Color(0.42, 0.38, 0.3), Color(0.35, 0.38, 0.26)][rng.randi_range(0, 3)]
	T.b(bx, o, Vector3(0, 0.02, 0), Vector3(0.82, 0.04, 1.82), Color(0.4, 0.33, 0.25), Boxes.ADOBE + 10, Vector3(0, 0.004, 0))
	T.b(bx, o, Vector3(0.01, 0.055, -0.12), Vector3(0.74, 0.05, 1.5), col, Boxes.ADOBE + 10, Vector3(0, 0.03, 0))
	for z: float in [-0.72, 0.42]:
		T.b(bx, o, Vector3(0.01, 0.0575, z), Vector3(0.75, 0.05, 0.09), Boxes.dark(CANVAS, 0.85), Boxes.ADOBE + 10, Vector3(0, 0.03, 0))
	T.rod(bx, o, Vector3(0, 0.13, 0.74), 0.11, 0.66, 0, Boxes.dark(col, 0.8), Boxes.ADOBE + 10)
	for x: float in [-0.2, 0.2]:
		T.rod(bx, o, Vector3(x, 0.13, 0.74), 0.117, 0.035, 0, Color(0.3, 0.18, 0.1))


## A log to sit on, along x.
static func _log(lv: Level, bx: Boxes, o: Transform3D, rng: RandomNumberGenerator, l: float) -> void:
	T.rod(bx, o, Vector3(0, 0.17, 0), 0.18, l, 0, Boxes.jit(LOG, 0.08), Boxes.PLANKS)
	for s: float in [-1.0, 1.0]:
		T.rod(bx, o, Vector3(s * l / 2.0, 0.17, 0), 0.155, 0.03, 0, SAWN)
	T.b(bx, o, Vector3(l * 0.22, 0.33, 0.05), Vector3(0.07, 0.16, 0.07), Boxes.dark(LOG, 0.85), Boxes.PLANKS, Vector3(0.4, 0.3, -0.3))
	T.solid(lv, o, Vector3(0, 0.17, 0), Vector3(l, 0.34, 0.32))


## Three rifles leaning together.
static func _rifles(bx: Boxes, o: Transform3D) -> void:
	for k in 3:
		var d := Vector3(cos(k * TAU / 3.0), 0, sin(k * TAU / 3.0))
		var foot := d * 0.3
		var tip := Vector3(0, 1.12, 0) - d * 0.05
		T.bar(bx, o, foot, foot.lerp(tip, 0.3), 0.045, 0.1, Color(0.42, 0.25, 0.13), Boxes.PLANKS)
		T.bar(bx, o, foot.lerp(tip, 0.28), foot.lerp(tip, 0.62), 0.04, 0.05, Color(0.42, 0.25, 0.13), Boxes.PLANKS)
		T.bar(bx, o, foot.lerp(tip, 0.3), tip, 0.025, 0.025, IRON, Boxes.METAL)


## The campfire: ash, a ring of stones, charred logs, tripod and pot, a coffee pot; then flames, light and smoke.
static func _fire(lv: Level, bx: Boxes, o: Transform3D, p: Vector3, rng: RandomNumberGenerator) -> void:
	var f := o.translated_local(p)
	for k in 2:
		T.b(bx, f, Vector3(0, 0.01 + k * 0.004, 0), Vector3(0.95, 0.02, 0.95), Boxes.dark(ASH, 0.9), Boxes.SAND, Vector3(0, k * PI / 4 + 0.2, 0))
	T.b(bx, f, Vector3(0, 0.03, 0), Vector3(0.5, 0.05, 0.5), Color(0.1, 0.085, 0.08), Boxes.SAND, Vector3(0, 0.6, 0))
	for k in 11:
		var a := TAU * k / 11.0 + rng.randf_range(-0.08, 0.08)
		var s := rng.randf_range(0.15, 0.22)
		T.b(bx, f, Vector3(cos(a) * 0.48, s * 0.3, sin(a) * 0.48), Vector3(s * 1.15, s * 0.8, s), Boxes.jit(STONE, 0.12), Boxes.ROCK,
				Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
	for k in 5:
		var a := TAU * k / 5.0 + 0.3
		T.bar(bx, f, Vector3(cos(a) * 0.4, 0.05, sin(a) * 0.4), Vector3(-cos(a) * 0.04, 0.26, -sin(a) * 0.04), 0.085, 0.085, Color(0.17, 0.12, 0.09) if k % 2 else Color(0.27, 0.18, 0.12), Boxes.PLANKS)
	# tripod, chain, pot
	for k in 3:
		var a := TAU * k / 3.0 + 0.55
		T.bar(bx, f, Vector3(cos(a) * 0.72, 0.0, sin(a) * 0.72), Vector3(-cos(a) * 0.05, 1.5, -sin(a) * 0.05), 0.04, 0.04, DARK, Boxes.PLANKS)
	T.b(bx, f, Vector3(0, 1.4, 0), Vector3(0.1, 0.07, 0.1), Color(0.6, 0.5, 0.35), 0, Vector3(0, 0.3, 0))
	T.b(bx, f, Vector3(0, 1.17, 0), Vector3(0.018, 0.42, 0.018), IRON, Boxes.METAL)
	T.rod(bx, f, Vector3(0, 0.78, 0), 0.17, 0.2, 1, IRON, Boxes.METAL)
	T.rod(bx, f, Vector3(0, 0.67, 0), 0.13, 0.06, 1, IRON, Boxes.METAL)
	T.rod(bx, f, Vector3(0, 0.89, 0), 0.185, 0.03, 1, Boxes.dark(IRON, 1.4), Boxes.METAL)
	T.bar(bx, f, Vector3(0.165, 0.89, 0), Vector3(0.0, 1.0, 0), 0.014, 0.014, IRON, Boxes.METAL)
	T.bar(bx, f, Vector3(-0.165, 0.89, 0), Vector3(0.0, 1.0, 0), 0.014, 0.014, IRON, Boxes.METAL)
	# coffee pot and a tin plate on the ground beside it
	T.rod(bx, f, Vector3(0.55, 0.11, -0.52), 0.08, 0.2, 1, Color(0.32, 0.38, 0.48), Boxes.METAL)
	T.rod(bx, f, Vector3(0.55, 0.22, -0.52), 0.05, 0.05, 1, Color(0.32, 0.38, 0.48), Boxes.METAL, 4)
	T.bar(bx, f, Vector3(0.62, 0.1, -0.52), Vector3(0.71, 0.2, -0.52), 0.025, 0.03, Color(0.32, 0.38, 0.48), Boxes.METAL)
	T.rod(bx, f, Vector3(0.72, 0.012, 0.42), 0.12, 0.024, 1, Color(0.6, 0.6, 0.6), Boxes.METAL)
	# (nobody stands in the fire)
	T.solid(lv, f, Vector3(0, 0.3, 0), Vector3(0.8, 0.6, 0.8), Vector3(0, PI / 4, 0))

	var fl := Flames.new()
	fl.position = f.origin
	lv.add_child(fl)
	T.smoke(lv, f.origin + Vector3(0, 0.95, 0), 14, 0.32, 3.4, Color(0.24, 0.22, 0.2, 0.17), 0.75, 0.1)


## The burning part of the campfire: soft flames like Fire's, a few sparks, and a light that flickers. Everything
## is relative to this node.
class Flames extends Node3D:
	var light: OmniLight3D
	var t := randf() * 50.0

	func _ready() -> void:
		Fx._init_mats()
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1.0, 0.72, 0.3, 0.0))
		ramp.add_point(0.12, Color(1.0, 0.64, 0.24, 0.6))
		ramp.add_point(0.5, Color(0.9, 0.32, 0.06, 0.42))
		ramp.set_color(ramp.get_point_count() - 1, Color(0.4, 0.08, 0.02, 0.0))
		# deep orange tongues that cover what is behind them (added light alone washes out in the sun), hot yellow inside
		var body := Gradient.new()
		body.set_color(0, Color(1.0, 0.45, 0.08, 0.0))
		body.add_point(0.15, Color(1.0, 0.4, 0.06, 0.75))
		body.add_point(0.55, Color(0.9, 0.2, 0.025, 0.6))
		body.set_color(body.get_point_count() - 1, Color(0.55, 0.12, 0.03, 0.0))
		_part(Vector3(0, 0.16, 0), 26, 0.26, 0.6, 0.19, 1.0, body).material_override = Fx.mix_mat
		_part(Vector3(0, 0.2, 0), 14, 0.13, 0.7, 0.1, 1.25, body).material_override = Fx.mix_mat
		_part(Vector3(0, 0.15, 0), 9, 0.15, 0.4, 0.1, 0.8, ramp)
		var ember := Gradient.new()
		ember.set_color(0, Color(1.0, 0.6, 0.2, 0.9))
		ember.set_color(1, Color(0.8, 0.2, 0.05, 0.0))
		var sp := _part(Vector3(0, 0.3, 0), 4, 0.02, 1.7, 0.12, 1.0, ember)
		sp.gravity = Vector3(0.25, 0.15, -0.2)
		sp.spread = 25.0
		light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.58, 0.26)
		light.light_energy = 1.5
		light.omni_range = 5.5
		light.position = Vector3(0, 0.6, 0)
		light.distance_fade_enabled = true
		light.distance_fade_begin = 40.0
		light.distance_fade_length = 8.0
		add_child(light)

	func _part(at: Vector3, n: int, size: float, life: float, r: float, v: float, ramp: Gradient) -> CPUParticles3D:
		var p := CPUParticles3D.new()
		p.amount = n
		p.lifetime = life
		p.preprocess = life
		p.lifetime_randomness = 0.45
		p.local_coords = false
		p.mesh = Fx.sized_quad(size)
		p.material_override = Fx.add_mat
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = r
		p.direction = Vector3.UP
		p.spread = 9.0
		p.initial_velocity_min = v * 0.45
		p.initial_velocity_max = v
		p.gravity = Vector3(0.12, 0.5, -0.08)
		p.color_ramp = ramp
		p.custom_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 3, 2))
		p.visibility_range_end = 70.0
		p.position = at
		add_child(p)
		return p

	func _process(delta: float) -> void:
		t += delta
		light.light_energy = 1.45 + 0.28 * sin(t * 9.1) * sin(t * 5.3 + 1.0) + 0.18 * sin(t * 17.0 + sin(t * 3.1) * 2.0)