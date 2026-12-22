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
	_crate(lv, bx, o, Vector3(-hx + 0.65, 0, cz), 0.8, 0.07)
	_crate(lv, bx, o, Vector3(-hx + 0.7, 0.8, cz - 0.03), 0.55, 0.4)
	_sack(bx, o, Vector3(-hx + 1.35, 0, cz + 0.12), 0.5, 1.1)
	_sack(bx, o, Vector3(-hx + 1.7, 0, cz + 0.22), 1.9, 0.9)
	var kegs := [Vector3(hx - 0.55, 0, -hz + 0.65), Vector3(hx - 0.5, 0, -hz + 1.35)]
	if not two:
		if hz > 3.0:
			kegs.append(Vector3(hx - 1.25, 0, -hz + 0.6))
		_crate(lv, bx, o, Vector3(-0.55, 0, -hz + 0.6), 0.75, -0.1)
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


# ------------------------------------------------------------------------------------- what it is made of
# `rng` decides what stands where (and which keg is red): its calls stay as they are. Looks roll `_dice`. Each thing is
# made on its own in a frame of its own and put into the level whole (Boxes.put_in turns the mirrored camps right).

static func _dice(o: Transform3D) -> RandomNumberGenerator:
	var g := RandomNumberGenerator.new()
	g.seed = hash(Vector3i(o.origin * 100.0))
	return g


static func _made() -> Boxes:
	var b := Boxes.new()
	b.keep = true
	return b


static func _tone(g: RandomNumberGenerator, col: Color, amt: float) -> Color:
	return Boxes.dark(col, 1.0 + g.randf_range(-amt, amt))


## Cloth: rows of points (all as long), smooth, seen from both sides (the far side a little darker). tones: each point's
## colour, or one colour for all.
static func _cloth(b: Boxes, rows: Array, col: Color, tones: Array = []) -> void:
	var n := (rows[0] as Array).size()
	var count := rows.size()
	var uv := Vector2(Boxes.CLOTH * 10 + 0.5, 0.5)
	for sd in [1.0, -1.0]:
		var base := b.P.size()
		for i in count:
			for k in n:
				var p: Vector3 = rows[i][k]
				var nn: Vector3 = ((rows[mini(i + 1, count - 1)][k] - rows[maxi(i - 1, 0)][k]) as Vector3).cross(rows[i][mini(k + 1, n - 1)] - rows[i][maxi(k - 1, 0)])
				if nn.length_squared() < 1e-12:   # gathered to a point: as the row beside it
					var r: Array = rows[i + 1 if i < count - 1 else i - 1]
					nn = ((rows[mini(i + 1, count - 1)][k] - rows[maxi(i - 1, 0)][k]) as Vector3).cross(r[mini(k + 1, n - 1)] - r[maxi(k - 1, 0)])
				nn = nn.normalized() * sd
				b.P.append(p + nn * 0.005)
				b.N.append(nn)
				var c: Color = col if tones.is_empty() else tones[i][k]
				b.C.append(c if sd > 0.0 else Boxes.dark(c, 0.86))
				b.U.append(uv)
		for i in count - 1:
			for k in n - 1:
				var q := base + i * n + k
				var tri := [q, q + n, q + n + 1, q, q + n + 1, q + 1]
				if sd > 0.0:
					tri = [q, q + n + 1, q + n, q, q + 1, q + n + 1]
				b.I.append_array(PackedInt32Array(tri))


## A spoked wheel standing in the y-z plane: iron tyre, felloes, twelve spokes and a turned hub.
static func _wheel(b: Boxes, g: RandomNumberGenerator, c: Vector3, r: float, side: float) -> void:
	const N := 20
	var ring := []
	var off := g.randf()
	for k in N + 1:
		var a := TAU * k / N
		ring.append([c, Vector3(0, cos(a), sin(a)), Vector3.RIGHT])
	var col := _tone(g, WHEEL, 0.08)
	b.add_sweep(ring, PackedVector2Array([Vector2(r, -0.034), Vector2(r, 0.034), Vector2(r - 0.018, 0.034), Vector2(r - 0.018, -0.034), Vector2(r, -0.034)]), IRON, Boxes.METAL)
	b.add_sweep(ring, PackedVector2Array([Vector2(r - 0.016, 0.028), Vector2(r - 0.075, 0.022), Vector2(r - 0.075, -0.022), Vector2(r - 0.016, -0.028)]), col, Boxes.OLDWOOD)
	for k in 12:
		var a := TAU * (k + off) / 12.0
		var d := Vector3(0, cos(a), sin(a))
		b.add_bar(c + d * 0.05, c + d * (r - 0.065), 0.023, 0.016, Boxes.dark(col, 1.08), Boxes.OLDWOOD, 5, 0)
	var x := Vector3(side, 0, 0)
	b.add_bar(c - x * 0.075, c + x * 0.1, r * 0.19, r * 0.165, Boxes.dark(col, 0.92), Boxes.OLDWOOD, 10, 3)
	b.add_bar(c + x * 0.05, c + x * 0.072, r * 0.19, r * 0.19, IRON, Boxes.METAL, 10, 3)
	b.add_bar(c + x * 0.09, c + x * 0.135, r * 0.095, r * 0.08, IRON, Boxes.METAL, 8, 2)


## The arch of the wagon's canvas: point k of n, from the right foot over the top to the left; big: 1 = over the hoops.
static func _arch(k: int, n: int, big: float) -> Vector2:
	var a := PI * k / n
	return Vector2(cos(a) * 0.695 * big, 1.19 + 1.17 * pow(sin(a), 0.78) * big)


## A covered wagon, 3 m long, its tongue towards -z.
static func _wagon(lv: Level, bx: Boxes, o: Transform3D, rng: RandomNumberGenerator, canvas: Color) -> void:
	const L := 2.8
	var g := _dice(o)
	var b := _made()
	# running gear
	for e: Array in [[-0.95, 0.42], [0.95, 0.52]]:
		var z: float = e[0]
		var rr: float = e[1]
		for s: float in [-1.0, 1.0]:
			_wheel(b, g, Vector3(s * 0.8, rr, z), rr, s)
		b.add_bar(Vector3(-0.8, rr, z), Vector3(0.8, rr, z), 0.05, 0.05, DARK, Boxes.OLDWOOD, 7, 0)
		b.add(Vector3(0, (rr + 0.72) / 2.0 + 0.02, z), Vector3(0.98, 0.72 - rr, 0.13), DARK, Boxes.OLDWOOD)
	b.add_bar(Vector3(0, 0.5, -1.0), Vector3(0, 0.52, 1.0), 0.045, 0.05, DARK, Boxes.OLDWOOD, 7, 0)
	for s: float in [-1.0, 1.0]:      # hounds: braces from the pole out to the front axle
		b.add_bar(Vector3(s * 0.34, 0.45, -0.95), Vector3(0.02 + s * 0.03, 0.41, -1.45), 0.026, 0.022, DARK, Boxes.OLDWOOD, 6, 0)
	# tongue resting on the ground, with its crossbar and the two swingletrees
	b.add_bar(Vector3(0, 0.5, -0.9), Vector3(0.12, 0.04, -2.55), 0.05, 0.034, _tone(g, DARK, 0.1), Boxes.OLDWOOD, 8, 3, SAWN)
	b.add_bar(Vector3(-0.42, 0.33, -1.75), Vector3(0.52, 0.36, -1.68), 0.03, 0.03, _tone(g, WOOD, 0.1), Boxes.OLDWOOD, 7, 3, SAWN)
	for x: float in [-0.3, 0.4]:
		b.add_bar(Vector3(x - 0.17, 0.27, -1.85), Vector3(x + 0.17, 0.27, -1.83), 0.02, 0.02, _tone(g, WOOD, 0.1), Boxes.OLDWOOD, 6, 3, SAWN)
		b.add_bar(Vector3(x, 0.34, -1.72), Vector3(x, 0.275, -1.83), 0.008, 0.008, IRON, Boxes.METAL, 4, 0)
	# box: floor, sides of three boards flaring a little, stakes, a rail along the top, ends
	b.add(Vector3(0, 0.755, 0), Vector3(1.1, 0.075, L - 0.02), WOOD, Boxes.OLDWOOD)
	var paint := _tone(g, WAGON, 0.06)
	for s: float in [-1.0, 1.0]:
		var lean := Transform3D(Basis(Vector3.BACK, -s * 0.09), Vector3(s * 0.585, 1.0, 0))
		for k in 3:
			b.add_xf(lean * Transform3D(Basis.from_scale(Vector3(0.042 + k % 2 * 0.006, 0.166, L + 0.03 - k * 0.012)), Vector3(0, -0.172 + k * 0.172, 0)), _tone(g, paint, 0.09), Boxes.OLDWOOD)
		b.add(Vector3(s * 0.612, 1.272, 0), Vector3(0.085, 0.045, L + 0.12), Boxes.dark(DARK, 1.15), Boxes.OLDWOOD)
		for z: float in [-1.2, -0.4, 0.4, 1.2]:
			b.add_xf(lean * Transform3D(Basis.from_scale(Vector3(0.04, 0.55, 0.06)), Vector3(s * 0.04, -0.01, z)), _tone(g, DARK, 0.08), Boxes.OLDWOOD)
		for k in 2:
			b.add(Vector3(0, 0.888 + k * 0.196, s * (L / 2.0 - 0.03)), Vector3(1.11 + k * 0.03, 0.188, 0.045), _tone(g, paint, 0.09), Boxes.OLDWOOD)
		b.add(Vector3(-s * 0.3, 0.98, s * (L / 2.0 + 0.012)), Vector3(0.06, 0.4, 0.035), _tone(g, DARK, 0.08), Boxes.OLDWOOD)
		b.add(Vector3(s * 0.3, 0.98, s * (L / 2.0 + 0.012)), Vector3(0.06, 0.4, 0.035), _tone(g, DARK, 0.08), Boxes.OLDWOOD)
	b.add(Vector3(-0.715, 0.95, 0.4), Vector3(0.13, 0.24, 0.5), Boxes.dark(WOOD, 0.85), Boxes.OLDWOOD)      # tool box on the side, its lid
	b.add(Vector3(-0.72, 1.085, 0.4), Vector3(0.17, 0.03, 0.55), WOOD, Boxes.OLDWOOD, Vector3(0, 0, 0.16))
	# the bows, seen where the canvas is open, and the canvas over them, hanging slack from bow to bow
	const N := 14
	for z: float in [0.76, 1.5]:
		var bow := []
		for k in N + 1:
			var q := _arch(k, N, 0.965)
			var q0 := _arch(maxi(k - 1, 0), N, 0.965)
			var q1 := _arch(mini(k + 1, N), N, 0.965)
			var d := (q1 - q0).normalized()
			bow.append([Vector3(q.x, q.y, z), Vector3(d.y, -d.x, 0), Vector3.BACK])
		b.add_sweep(bow, PackedVector2Array([Vector2(0, -0.022), Vector2(0, 0.022), Vector2(-0.022, 0.022), Vector2(-0.022, -0.022), Vector2(0, -0.022)]), Boxes.dark(WOOD, 1.2), Boxes.OLDWOOD)
	var rows := []
	var tones := []
	const M := 16
	for i in M + 1:
		var z := lerpf(-1.5, 1.5, float(i) / M)
		var slack := sin(PI * float(i % 4) / 4.0)       # (a bow at every fourth row)
		var row := []
		var tone := []
		for k in N + 1:
			var top := sin(PI * k / N)
			var q := _arch(k, N, 1.0 - 0.045 * slack * (0.45 + 0.55 * top) + g.randf_range(-0.005, 0.005))
			var lap := (0.1 if i == M else -0.1 if i == 0 else 0.0) * top      # (the ends lean out over the box)
			row.append(Vector3(q.x, q.y - (0.05 if k == 0 or k == N else 0.0) + (0.035 * slack if k == 0 or k == N else 0.0), z + lap))
			tone.append(Boxes.dark(canvas, (0.8 if k == 0 or k == N else 1.0 - 0.07 * slack) * (0.9 if i == 0 or i == M else 1.0) * g.randf_range(0.97, 1.02)))
		rows.append(row)
		tones.append(tone)
	_cloth(b, rows, canvas, tones)
	for i in [0, 4, 8, 12, 16]:            # tied down to the box at each bow
		for s: float in [-1.0, 1.0]:
			var z := lerpf(-1.36, 1.36, i / 16.0)
			b.add_bar(Vector3(s * 0.703, 1.16, z), Vector3(s * 0.655, 1.0, z), 0.007, 0.007, Color(0.66, 0.55, 0.38), Boxes.CLOTH, 4, 0)
	# in front it is gathered round a hole by a drawstring; behind, only drawn in a little, with the stores in view
	_gather(b, g, rows[0], Vector3(0, 1.79, -1.47), Vector2(0.17, 0.21), canvas, true)
	_gather(b, g, rows[M], Vector3(0, 1.72, 1.53), Vector2(0.52, 0.52), canvas, false)
	b.add(Vector3(0, 1.0, -0.3), Vector3(0.98, 0.4, 1.3), Color(0.42, 0.33, 0.26), Boxes.CLOTH, Vector3(0.05, 0.05, 0.03))
	# bucket hung at the tail
	var hook := Vector3(0.42, 0.52, 1.57)
	b.add_staves(hook, [[0.0, 0.095], [0.2, 0.122]], 10, WOOD, Boxes.OLDWOOD, 0.12, 3)
	b.add_turned(hook, [[0.01, 0.09], [0.15, 0.108]], Boxes.dark(DARK, 0.7), Boxes.OLDWOOD, 10)
	for y: float in [0.03, 0.14]:
		b.add_hoop(hook, y, 0.095 + y * 0.135, y + 0.02, 0.098 + y * 0.135, 0.006, 10, IRON)
	for s: float in [-1.0, 1.0]:
		b.add_bar(hook + Vector3(s * 0.12, 0.19, 0), hook + Vector3(0, 0.43, -0.13), 0.006, 0.006, IRON, Boxes.METAL, 4, 0)
	Boxes.put_in(bx, b, o)
	_box(bx, o * _at(Vector3(-0.22, 0.8, 1.0), 0.1), 0.52, g)
	_sack(bx, o, Vector3(0.3, 0.79, 1.1), rng.randf() * 3.0, 1.25)
	_sack(bx, o, Vector3(0.28, 0.79, 0.6), rng.randf() * 3.0, 1.3)
	# solid cover from the axles up, the wheels
	T.solid(lv, o, Vector3(0, 1.38, 0), Vector3(1.3, 1.85, L + 0.3))
	for s: float in [-1.0, 1.0]:
		T.solid(lv, o, Vector3(s * 0.8, 0.42, -0.95), Vector3(0.12, 0.84, 0.7))
		T.solid(lv, o, Vector3(s * 0.8, 0.52, 0.95), Vector3(0.12, 1.04, 0.86))
	T.solid(lv, o, Vector3(0, 0.3, 0), Vector3(0.9, 0.5, 2.1))
	T.solid(lv, o, Vector3(0.08, 0.25, -1.9), Vector3(0.3, 0.5, 1.3))


## The end of the canvas, from its edge (an arch) drawn in to a hole round `mid`, in folds.
static func _gather(b: Boxes, g: RandomNumberGenerator, edge: Array, mid: Vector3, hole: Vector2, canvas: Color, shut: bool) -> void:
	var out: Array = edge.duplicate()
	var n := out.size()
	if shut:                                  # along the foot as well: all the way round
		for k in range(1, 6):
			out.append((edge[n - 1] as Vector3).lerp(edge[0], k / 6.0))
		out.append(edge[0])
	var inner := []
	var half := []
	var dark := []
	var light := []
	for k in out.size():
		var p: Vector3 = out[k]
		var d := Vector2(p.x - mid.x, p.y - mid.y).normalized()
		var fold := 1.0 if k % 2 == 0 else -1.0
		var q := Vector3(mid.x + d.x * hole.x, mid.y + d.y * hole.y, mid.z + fold * 0.02)
		inner.append(q)
		half.append(p.lerp(q, 0.5) + Vector3(0, -0.015, fold * 0.024))
		light.append(Boxes.dark(canvas, 0.9))
		dark.append(Boxes.dark(canvas, 0.86 if fold > 0.0 else 0.62))
	_cloth(b, [out, half, inner], canvas, [light, dark, dark])
	if shut:
		var uv := Vector2(0.5, 0.5)
		for k in out.size() - 1:
			b.add_quad(mid + Vector3(0, 0, 0.03), inner[k] + Vector3(0, 0, 0.03), inner[k + 1] + Vector3(0, 0, 0.03), mid + Vector3(0, 0, 0.03), Vector3.FORWARD, Color(0.1, 0.075, 0.055), uv)


## A canvas ridge tent, 2 m wide, 2.2 m long, 1.65 m high, open at -z, blankets inside.
static func _tent(lv: Level, bx: Boxes, o: Transform3D, rng: RandomNumberGenerator) -> void:
	const H := 1.65
	const HW := 1.0
	const L := 2.1
	var a := atan2(H, HW)
	var sl := sqrt(H * H + HW * HW)
	var g := _dice(o)
	var col := _tone(g, TENT, 0.05)
	var b := _made()
	const M := 9
	const N := 6
	for s: float in [-1.0, 1.0]:
		var c := Vector3(s * HW / 2.0, H / 2.0, 0)
		T.solid(lv, o, c, Vector3(sl, 0.06, L), Vector3(0, 0, -s * a))
		# the roof: slack between the ridge and the pegs, and from end to end
		var rows := []
		var tones := []
		for i in M + 1:
			var v := float(i) / M
			var belly := sin(PI * v)
			var peg := absf(sin(PI * v * 3.0))                 # (pegged down at four places, lifted between them)
			var row := []
			var tone := []
			for k in N + 1:
				var u := float(k) / N
				var p := Vector3(s * (HW + 0.04) * u, H * (1.0 - u) + 0.012, (v - 0.5) * (L + 0.06))
				p.y -= 0.035 * belly * (1.0 - u)
				var sag := 0.075 * sin(PI * u) * (0.35 + 0.65 * belly) + g.randf_range(-0.006, 0.006)
				p += Vector3(-s * H, -HW, 0) / sl * sag
				if k == N:
					p += Vector3(-s * 0.03, 0.05, 0) * peg
				row.append(p)
				tone.append(Boxes.dark(col, lerpf(1.04, 0.86, pow(u, 3.0)) * (0.95 if i % 3 == 0 else 1.0) * g.randf_range(0.97, 1.02)))
			rows.append(row)
			tones.append(tone)
		_cloth(b, rows, col, tones)
		# the back, half to each side of the seam, belling in
		var back := []
		var flap := []
		var btone := []
		for k in N + 1:
			var u := float(k) / N
			var e := Vector3(s * HW * u, H * (1.0 - u) - 0.01, 0)
			var br := []
			var bt := []
			for i in 4:
				var v := i / 3.0
				br.append(Vector3(e.x * v, e.y, L / 2.0 - 0.03 - 0.05 * sin(PI * minf(u * v * 1.3, 1.0))))
				bt.append(Boxes.dark(col, 0.78 + 0.1 * v))
			back.append(br)
			btone.append(bt)
			# a door flap, tied back half way down and falling open again below the tie
			var wide := 0.36 * sin(PI * minf(u / 0.62, 1.0)) * (1.0 - u * 0.4) + 0.07 * smoothstep(0.0, 0.3, u) + 0.3 * smoothstep(0.62, 1.0, u)
			var fr := []
			for i in 5:
				var v := i / 4.0
				var x := maxf(absf(e.x) - wide * v, 0.015)
				fr.append(Vector3(s * x, maxf(e.y, 0.0), -L / 2.0 + 0.015 - 0.035 * sin(v * 9.0 + 0.5) * smoothstep(0.1, 0.5, u) - 0.03 * v))
			flap.append(fr)
		_cloth(b, back, col, btone)
		_cloth(b, flap, Boxes.dark(col, 0.93))
		var tie := Vector3(s * (HW * 0.62 - 0.06), H * 0.38, -L / 2.0 - 0.03)
		b.add_bar(tie - Vector3(0.05, 0.01, 0), tie + Vector3(0.05, 0.012, 0), 0.02, 0.02, Color(0.42, 0.28, 0.17), Boxes.CLOTH, 6, 3)
		for i in 4:                                                          # pegs, and a loop of rope to each
			var z := (i / 3.0 - 0.5) * (L - 0.02)
			b.add_bar(Vector3(s * (HW + 0.17), -0.06, z), Vector3(s * (HW + 0.12), 0.13, z), 0.015, 0.02, DARK, Boxes.OLDWOOD, 5, 2, SAWN)
			b.add_bar(Vector3(s * (HW + 0.13), 0.09, z), Vector3(s * (HW + 0.03), 0.025, z), 0.007, 0.007, Color(0.68, 0.57, 0.4), Boxes.CLOTH, 4, 0)
	# ridge pole and the two uprights, a guy rope off the back
	b.add_bar(Vector3(0.01, H - 0.035, -L / 2.0 - 0.17), Vector3(-0.01, H - 0.035, L / 2.0 + 0.13), 0.03, 0.026, DARK, Boxes.OLDWOOD, 7, 3, SAWN)
	b.add_bar(Vector3(0, -0.05, -L / 2.0 - 0.03), Vector3(0.012, H + 0.13, -L / 2.0 - 0.035), 0.034, 0.024, _tone(g, DARK, 0.1), Boxes.OLDWOOD, 7, 2, SAWN)
	b.add_bar(Vector3(0, -0.05, L / 2.0 + 0.02), Vector3(0, H + 0.1, L / 2.0 + 0.03), 0.032, 0.024, _tone(g, DARK, 0.1), Boxes.OLDWOOD, 7, 2, SAWN)
	b.add_bar(Vector3(0, H + 0.02, -L / 2.0 - 0.05), Vector3(0, H + 0.055, -L / 2.0 - 0.02), 0.036, 0.036, Color(0.68, 0.57, 0.4), Boxes.CLOTH, 7, 3)
	Boxes.put_in(bx, b, o)
	T.solid(lv, o, Vector3(0, H * 0.4, L / 2.0 - 0.05), Vector3(1.0, H * 0.8, 0.06))
	T.solid(lv, o, Vector3(0, H / 2.0, -L / 2.0 - 0.03), Vector3(0.07, H, 0.07))
	_bedroll(bx, o * _at(Vector3(0.02, 0, 0.0), 0.05), rng)


## A rumpled striped blanket on a groundsheet, with a rolled one for a pillow (head at +z).
static func _bedroll(bx: Boxes, o: Transform3D, rng: RandomNumberGenerator) -> void:
	var col: Color = [Color(0.5, 0.17, 0.13), Color(0.27, 0.31, 0.4), Color(0.42, 0.38, 0.3), Color(0.35, 0.38, 0.26)][rng.randi_range(0, 3)]
	var g := _dice(o)
	var b := _made()
	b.add(Vector3(0, 0.018, 0), Vector3(0.84, 0.036, 1.84), Color(0.4, 0.33, 0.25), Boxes.CLOTH, Vector3(0, 0.004, 0))
	var rows := []
	var tones := []
	# (a row twice where a stripe begins or ends, so its edge is sharp)
	var at := [0.0, 0.05, 0.09, 0.09, 0.15, 0.15, 0.18, 0.18, 0.21, 0.21, 0.32, 0.44, 0.56, 0.68, 0.8, 0.8, 0.86, 0.86, 0.95, 1.0]
	for i in at.size():
		var v: float = at[i]
		var row := []
		var tone := []
		var stripe := i in [3, 4, 7, 8, 15, 16]
		for k in 8:
			var u := k / 7.0
			var edge := minf(1.0, minf(sin(PI * u) * 2.6, sin(PI * v) * 5.0))
			var fold := 0.016 * sin(v * 13.0 + u * 5.0) + 0.012 * sin(u * 11.0 - v * 6.0)
			row.append(Vector3((u - 0.5) * 0.76 + 0.01 * sin(v * 9.0), 0.044 + edge * (0.05 + fold ), -0.88 + v * 1.5 + (0.002 if i > 0 and at[i - 1] == v else 0.0)))
			tone.append(Boxes.dark(Color(0.76, 0.68, 0.53) if stripe else col, 1.0 + fold * 4.0))
		rows.append(row)
		tones.append(tone)
	_cloth(b, rows, col, tones)
	var roll := Boxes.dark(col, 0.82)
	b.add_bar(Vector3(-0.33, 0.135, 0.74), Vector3(0.33, 0.13, 0.75), 0.108, 0.102, roll, Boxes.CLOTH, 11, 3, Boxes.dark(roll, 0.7))
	for s: float in [-1.0, 1.0]:             # the end of the roll: its layers
		b.add_bar(Vector3(s * 0.33, 0.132, 0.745), Vector3(s * 0.338, 0.132, 0.745), 0.07, 0.066, Boxes.dark(roll, 1.15), Boxes.CLOTH, 9, 3)
		b.add_bar(Vector3(s * 0.338, 0.132, 0.745), Vector3(s * 0.345, 0.132, 0.745), 0.035, 0.032, Boxes.dark(roll, 0.7), Boxes.CLOTH, 8, 3)
		b.add_bar(Vector3(s * 0.2 - 0.017, 0.133, 0.745), Vector3(s * 0.2 + 0.017, 0.133, 0.745), 0.112, 0.112, Color(0.34, 0.2, 0.11), Boxes.LEATHER, 11, 3)
	Boxes.put_in(bx, b, o)


## A log to sit on, along x.
static func _log(lv: Level, bx: Boxes, o: Transform3D, rng: RandomNumberGenerator, l: float) -> void:
	var g := _dice(o)
	var b := _made()
	var col := _tone(g, LOG, 0.08)
	var pts := []
	for k in 5:
		pts.append(Vector3((k / 4.0 - 0.5) * l, 0.165 + g.randf_range(-0.008, 0.008), g.randf_range(-0.012, 0.012)))
	for k in 4:
		b.add_bar(pts[k], pts[k + 1], [0.182, 0.172, 0.168, 0.172][k], [0.172, 0.168, 0.172, 0.165][k], col, Boxes.OLDWOOD, 11, 0)
	for s: float in [-1.0, 1.0]:             # sawn ends inside a rim of bark
		var e: Vector3 = pts[0] if s < 0.0 else pts[4]
		var r := 0.182 if s < 0.0 else 0.165
		b.add_bar(e - Vector3(s * 0.02, 0, 0), e + Vector3(s * 0.004, 0, 0), r, r * 0.97, Boxes.dark(col, 0.75), Boxes.OLDWOOD, 11, 3)
		b.add_bar(e, e + Vector3(s * 0.012, 0, 0), r * 0.87, r * 0.85, SAWN, Boxes.OLDWOOD, 11, 3)
		b.add_bar(e, e + Vector3(s * 0.017, 0, 0), r * 0.45, r * 0.43, Boxes.dark(SAWN, 0.82), Boxes.OLDWOOD, 9, 3)
	b.add_bar(Vector3(l * 0.22, 0.26, 0.05), Vector3(l * 0.22 + 0.06, 0.4, 0.09), 0.042, 0.032, Boxes.dark(col, 0.9), Boxes.OLDWOOD, 7, 2, SAWN)
	b.add_bar(Vector3(-l * 0.2, 0.18, 0.1), Vector3(-l * 0.24, 0.21, 0.21), 0.034, 0.026, Boxes.dark(col, 0.9), Boxes.OLDWOOD, 6, 2, SAWN)
	Boxes.put_in(bx, b, o)
	T.solid(lv, o, Vector3(0, 0.17, 0), Vector3(l, 0.34, 0.32))


## Three rifles leaning together.
static func _rifles(bx: Boxes, o: Transform3D) -> void:
	var b := Boxes.new()
	var stock := Color(0.42, 0.25, 0.13)
	for k in 3:
		var d := Vector3(cos(k * TAU / 3.0), 0, sin(k * TAU / 3.0))
		var foot := d * 0.3
		var tip := Vector3(0, 1.12, 0) - d * 0.05
		var up := (tip - foot).normalized()
		var out := (d - up * d.dot(up)).normalized()           # (the underside looks outward)
		var at := func(l: float, w: float) -> Vector3: return foot + up * l + out * w
		var side := up.cross(out) * 0.016
		# butt, wrist, receiver with its lever, fore-end, barrel over the magazine tube
		var rings := []
		for q in [[0.0, 0.03, 0.036, 0.12], [0.015, 0.03, 0.04, 0.125], [0.13, 0.012, 0.036, 0.09], [0.23, 0.0, 0.03, 0.05], [0.32, -0.002, 0.032, 0.05]]:
			var c: Vector3 = at.call(q[0], q[1])
			rings.append([c.x, c.y, c.z, float(q[3]) if absf(out.x) > 0.7 else (float(q[2]) + float(q[3])) / 2.0, float(q[2]) if absf(out.x) > 0.7 else (float(q[2]) + float(q[3])) / 2.0])
		b.add_loft(Boxes.loft(rings, stock, Boxes.GUNWOOD, 2.6, 8))
		b.add_bar(at.call(0.3, 0.0), at.call(0.46, 0.0), 0.03, 0.028, Boxes.dark(IRON, 1.5), Boxes.METAL, 4)
		b.add_bar(at.call(0.44, 0.012), at.call(0.68, 0.01), 0.023, 0.019, stock, Boxes.GUNWOOD, 7)
		b.add_bar(at.call(0.44, -0.008), tip, 0.0125, 0.011, Boxes.dark(IRON, 1.25), Boxes.METAL, 7)
		b.add_bar(at.call(0.66, 0.013), at.call(0.98, 0.012), 0.009, 0.009, Boxes.dark(IRON, 1.25), Boxes.METAL, 6)
		var bow := [at.call(0.33, 0.03), at.call(0.29, 0.065), at.call(0.22, 0.06), at.call(0.2, 0.035)]
		for n in 3:
			b.add_bar(bow[n], bow[n + 1], 0.007, 0.007, IRON, Boxes.METAL, 4, 0)
		b.add_bar(at.call(1.04, -0.02) - side * 0.1, at.call(1.05, -0.034), 0.005, 0.004, IRON, Boxes.METAL, 4, 2)
	Boxes.put_in(bx, b, o)


## Planks inside a frame of battens, its foot in the middle at o. s: its side.
static func _box(bx: Boxes, o: Transform3D, s: float, g: RandomNumberGenerator) -> void:
	var b := _made()
	var col := _tone(g, Breakable.CRATE_C, 0.1)
	var w := 0.12 * s
	var e := s / 2.0
	b.sharp = true
	b.add(Vector3(0, e, 0), Vector3(s - w * 0.5, s - 0.04, s - w * 0.5), Boxes.dark(col, 0.5), Boxes.OLDWOOD)
	b.sharp = false
	for sd in 4:
		var turn := Transform3D(Basis(Vector3.UP, sd * PI / 2.0), Vector3.ZERO)
		for k in 4:
			b.sharp = true
			b.add_xf(turn * Transform3D(Basis.from_scale(Vector3(s - w * 1.4, s * 0.235, 0.014)), Vector3(0, s * (0.125 + k * 0.25), e - w * 0.22)), _tone(g, Boxes.dark(col, 0.88), 0.1), Boxes.OLDWOOD)
			b.sharp = false
		b.add_xf(turn * Transform3D(Basis.from_scale(Vector3(w, s, w)), Vector3(e - w / 2.0, e, e - w / 2.0)), _tone(g, Boxes.dark(col, 1.08), 0.05), Boxes.OLDWOOD)
		var in_ := 0.008 + 0.007 * (sd % 2)
		b.add_xf(turn * Transform3D(Basis(Vector3.BACK, PI / 4.0 * (1.0 if sd % 2 else -1.0)) * Basis.from_scale(Vector3((s - w * 2.0) * 1.3, w * 0.8, 0.026)), Vector3(0, e, e - w * 0.22 + 0.008)), _tone(g, Boxes.dark(col, 1.04), 0.05), Boxes.OLDWOOD)
		for y: float in [w / 2.0 + in_, s - w / 2.0 - in_]:
			b.add_xf(turn * Transform3D(Basis.from_scale(Vector3(s - w * 2.0, w, w * 0.8)), Vector3(0, y, e - w * 0.4 - in_)), _tone(g, Boxes.dark(col, 1.08), 0.05), Boxes.OLDWOOD)
	for k in 4:      # the lid's boards
		b.sharp = true
		b.add(Vector3(0, s - 0.018 + k % 2 * 0.004, (k - 1.5) * (s - w * 2.0) / 4.0), Vector3(s - w * 2.0, 0.02, (s - w * 2.0) / 4.0 - 0.006), _tone(g, Boxes.dark(col, 0.95), 0.1), Boxes.OLDWOOD)
	b.sharp = false
	Boxes.put_in(bx, b, o)


## A crate (solid, not breakable) standing at p, side s, turned by a.
static func _crate(lv: Level, bx: Boxes, o: Transform3D, p: Vector3, s: float, a: float) -> void:
	var at := o * _at(p, a)
	_box(bx, at, s, _dice(at))
	T.solid(lv, o, p + Vector3(0, s / 2.0, 0), Vector3.ONE * s, Vector3(0, a, 0))


## A full sack slumped on the ground, its neck tied off.
static func _sack(bx: Boxes, o: Transform3D, p: Vector3, a: float, k: float) -> void:
	var at := o * Transform3D(Basis(Vector3.UP, a) * Basis.from_scale(Vector3.ONE * k), p)
	var g := _dice(at)
	var col := _tone(g, T.BURLAP, 0.1)
	var b := Boxes.new()
	var lean := g.randf_range(-0.03, 0.03)
	b.add_loft(Boxes.loft([[0, 0.0, 0, 0.29, 0.22], [0, 0.03, 0, 0.35, 0.28], [lean * 0.3, 0.12, 0, 0.375, 0.3], [lean * 0.8, 0.23, 0.005, 0.33, 0.27], [lean * 1.3, 0.305, 0.01, 0.21, 0.18], [lean * 1.6, 0.345, 0.01, 0.1, 0.09], [lean * 1.7, 0.375, 0.01, 0.085, 0.075]], col, Boxes.CLOTH, 2.5, 12))
	b.add_loft(Boxes.loft([[lean * 1.7, 0.365, 0.01, 0.085, 0.075], [lean * 2.0, 0.4, 0.012, 0.13, 0.1], [lean * 2.4, 0.445, 0.02, 0.17, 0.12]], Boxes.dark(col, 1.06), Boxes.CLOTH, 2.0, 9))
	b.add_bar(Vector3(lean * 1.65, 0.352, 0.01), Vector3(lean * 1.7, 0.376, 0.01), 0.05, 0.05, Color(0.4, 0.27, 0.15), Boxes.CLOTH, 8, 3)
	Boxes.put_in(bx, b, at)


## The campfire: ash, a ring of stones, charred logs, tripod and kettle, a coffee pot; then flames, light and smoke.
static func _fire(lv: Level, bx: Boxes, o: Transform3D, p: Vector3, rng: RandomNumberGenerator) -> void:
	var f := o.translated_local(p)
	var g := _dice(f)
	var b := _made()
	b.add_turned(Vector3.ZERO, [[-0.04, 0.66], [0.014, 0.57], [0.024, 0.36], [0.03, 0.05]], Boxes.dark(ASH, 0.95), Boxes.SAND, 16)
	b.add_turned(Vector3.ZERO, [[0.0, 0.36], [0.05, 0.3], [0.075, 0.12], [0.08, 0.03]], Color(0.1, 0.085, 0.08), Boxes.SAND, 11)
	for k in 11:
		var a := TAU * k / 11.0 + rng.randf_range(-0.08, 0.08)
		var s := rng.randf_range(0.15, 0.22)
		rng.randf_range(0, 1)
		rng.randf()
		rng.randf_range(0, 1)
		b.add_blob(Vector3(cos(a) * 0.48, s * 0.3, sin(a) * 0.48), Vector3(s * 1.3, s * g.randf_range(0.85, 1.1), s * 1.2), _tone(g, STONE.lerp(Rocks.LAYERS[0], g.randf() * 0.6), 0.12), Boxes.STONE, g.randi() % 9999, 0.14)
	for k in 6:              # split logs, burnt at the inner end
		var a := TAU * k / 6.0 + 0.3 + g.randf_range(-0.12, 0.12)
		var q0 := Vector3(cos(a) * 0.39, 0.075, sin(a) * 0.39)
		var q1 := Vector3(-cos(a) * 0.04, 0.25 + g.randf_range(-0.03, 0.04), -sin(a) * 0.04)
		var m := q0.lerp(q1, 0.35)
		b.add_bar(q0, m, 0.047, 0.045, Color(0.3, 0.2, 0.13), Boxes.OLDWOOD, 7, 1, Color(0.55, 0.41, 0.27))
		b.add_bar(m, q1, 0.045, 0.03, Color(0.12, 0.095, 0.085), Boxes.OLDWOOD, 7, 2)
	# tripod of poles lashed at the top, chain, kettle
	var top := Vector3(0, 1.43, 0)
	for k in 3:
		var a := TAU * k / 3.0 + 0.55
		b.add_bar(Vector3(cos(a) * 0.74, -0.04, sin(a) * 0.74), Vector3(-cos(a) * 0.06, 1.53, -sin(a) * 0.06), 0.026, 0.019, _tone(g, DARK, 0.12), Boxes.OLDWOOD, 7, 2, SAWN)
	b.add_turned(top, [[-0.045, 0.05], [-0.02, 0.058], [0.02, 0.054], [0.04, 0.044]], Color(0.62, 0.51, 0.35), Boxes.CLOTH, 9)
	for k in 9:
		var y := 1.37 - k * 0.043
		var w := Vector3(0.01, 0, 0) if k % 2 else Vector3(0, 0, 0.01)
		b.add_bar(Vector3(0, y, 0) - w, Vector3(0, y - 0.048, 0) - w, 0.0045, 0.0045, IRON, Boxes.METAL, 4, 0)
		b.add_bar(Vector3(0, y, 0) + w, Vector3(0, y - 0.048, 0) + w, 0.0045, 0.0045, IRON, Boxes.METAL, 4, 0)
	b.add_turned(Vector3(0, 0.63, 0), [[0.0, 0.07], [0.02, 0.125], [0.08, 0.172], [0.15, 0.176], [0.215, 0.152], [0.235, 0.15], [0.25, 0.172], [0.262, 0.168]], IRON, Boxes.METAL, 16)
	b.add_turned(Vector3(0, 0.885, 0), [[0.0, 0.158], [0.014, 0.156], [0.036, 0.09], [0.044, 0.02], [0.062, 0.024], [0.07, 0.01]], Boxes.dark(IRON, 1.35), Boxes.METAL, 14)
	for k in 3:
		var d := Vector3(cos(k * TAU / 3.0), 0, sin(k * TAU / 3.0))
		b.add_bar(Vector3(0, 0.66, 0) + d * 0.1, Vector3(0, 0.59, 0) + d * 0.125, 0.016, 0.011, IRON, Boxes.METAL, 5, 2)
	for k in 6:              # its bail
		var a0 := PI * k / 6.0
		var a1 := PI * (k + 1) / 6.0
		b.add_bar(Vector3(cos(a0) * 0.172, 0.87 + sin(a0) * 0.13, 0), Vector3(cos(a1) * 0.172, 0.87 + sin(a1) * 0.13, 0), 0.007, 0.007, Boxes.dark(IRON, 1.3), Boxes.METAL, 5, 0)
	# coffee pot, a tin plate and a cup on the ground beside it
	var tin := Color(0.32, 0.38, 0.48)
	var pot := Vector3(0.55, 0, -0.52)
	b.add_turned(pot, [[0.0, 0.082], [0.012, 0.088], [0.17, 0.058], [0.182, 0.064], [0.19, 0.06], [0.212, 0.022], [0.222, 0.014], [0.236, 0.018], [0.245, 0.006]], tin, Boxes.METAL, 12)
	b.add_bar(pot + Vector3(0.06, 0.1, 0), pot + Vector3(0.115, 0.175, 0), 0.024, 0.011, tin, Boxes.METAL, 7, 2)
	var ear := [Vector3(-0.055, 0.165, 0), Vector3(-0.115, 0.155, 0), Vector3(-0.125, 0.09, 0), Vector3(-0.08, 0.05, 0)]
	for k in 3:
		b.add_bar(pot + ear[k], pot + ear[k + 1], 0.008, 0.008, tin, Boxes.METAL, 5, 0)
	b.add_turned(Vector3(0.72, 0, 0.42), [[0.0, 0.075], [0.022, 0.12], [0.026, 0.12], [0.012, 0.08], [0.011, 0.01]], Color(0.6, 0.6, 0.6), Boxes.METAL, 14)
	b.add_turned(Vector3(0.78, 0, 0.2), [[0.0, 0.036], [0.075, 0.042], [0.076, 0.036], [0.03, 0.032], [0.03, 0.004]], Color(0.6, 0.6, 0.6), Boxes.METAL, 10)
	Boxes.put_in(bx, b, f)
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