class_name Rocks extends RefCounted
## What the canyon looks like: layered sandstone walls, lone hoodoos, rubble, sand drifts, pebbles, far buttes, cactus and
## dry bushes. Looks only: collision is Level._merge_collision, heights are Level.static_h and Terrain.
##
## The rock is one closed surface over a half-metre grid. Along the edge between rock and open cells stands a column of
## points (PROFILE: hard layers stick out, soft ones are worn back), shifted in and out by noise; behind the rim the top
## climbs in steps (tier by tier) the further it is from open ground. Everything is worked out from the position and the
## canyon's seed, never with randf(). Limits the rest of the game counts on:
##   - no point stands more than OUT into a cell you can walk in, and none more than IN behind the edge
##   - so the middle of every rock cell is solid: that is what hide() puts its occluders in

const PAD := 3               # cells of rock drawn past the map's edge
const OUT := 0.13            # m, see above
const IN := 0.44

## [height above the ground, how far out, brightness, layer]; heights are for a wall of 6.6 m and stretch with it
const PROFILE := [[-0.4, -0.05, 0.78, 0], [0.56, -0.17, 0.82, 0], [0.7, 0.05, 0.98, 1], [1.98, 0.0, 1.04, 1], [2.08, -0.22, 0.82, 2],
	[2.72, -0.26, 0.8, 2], [2.84, 0.07, 1.0, 3], [4.36, -0.03, 1.08, 3], [4.46, -0.32, 0.8, 4], [4.95, -0.34, 0.8, 4],
	[5.06, 0.1, 1.04, 5], [6.25, -0.03, 1.06, 5], [6.6, -0.24, 1.08, 5]]
## a lone column: a broad foot, a worn waist and a cap
const HOODOO := [[-0.4, 0.13, 0.84, 0], [0.28, 0.06, 0.92, 0], [0.62, -0.08, 1.0, 1], [1.3, -0.12, 1.04, 1], [1.4, 0.0, 0.98, 1],
	[2.25, -0.08, 1.02, 1], [2.4, -0.28, 0.82, 2], [3.15, -0.35, 0.8, 2], [3.3, -0.2, 1.0, 3], [4.45, -0.27, 1.04, 3],
	[4.6, -0.37, 0.8, 4], [5.1, 0.13, 1.0, 5], [6.5, -0.05, 1.12, 5]]
const LAYERS := [Color(0.69, 0.42, 0.31), Color(0.82, 0.51, 0.35), Color(0.6, 0.31, 0.24), Color(0.83, 0.53, 0.37), Color(0.57, 0.29, 0.23), Color(0.83, 0.56, 0.4)]
const DUST := Color(0.85, 0.62, 0.44)      # sand lying on ledges

var lv: Level
var bx: ChunkBoxes
var w := 0                   # cells, with the padding
var h := 0
var gw := 0                  # half-metre grid points
var gh := 0
var deep := PackedByteArray()    # per cell: 0 open ground, else how many cells into the rock (1 = at the edge)
var small := {}                  # cells of outcrops of at most 3 cells
var top := PackedVector3Array()  # per grid point: the surface of the rock there
var topc := PackedColorArray()
var cols := {}                   # grid point on the edge -> its column of points (PackedVector3Array)
var colc := {}                   # ... their colours
var outd := {}                   # ... which way is out
var n1 := FastNoiseLite.new()
var n2 := FastNoiseLite.new()
var far := PackedByteArray()      # per grid point: 3 cells or more into the rock
var drifts := {}                 # grid point on the edge -> _drift_row
var soups := {}                  # tile -> Soup


## Loose triangles for one tile.
class Soup:
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var C := PackedColorArray()

	## A face's direction f softened by its neighbours' (n), unless they point away from it: then the sum could be nothing.
	static func _soft(f: Vector3, n: Vector3) -> Vector3:
		return (f + n).normalized() if f.dot(n) > -0.3 else f

	## A triangle (clockwise from outside). bend: the corners' own directions, mixed into the flat face's (0 = a hard facet).
	func tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, na := Vector3.ZERO, nb := Vector3.ZERO, nc := Vector3.ZERO) -> void:
		var f := (c - a).cross(b - a).normalized()
		P.append(a)
		P.append(b)
		P.append(c)
		N.append(_soft(f, na))
		N.append(_soft(f, nb))
		N.append(_soft(f, nc))
		C.append(ca)
		C.append(cb)
		C.append(cc)

	## a, b up the left side, d, c up the right; na, nb: which way its left and right side bend.
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color, na: Vector3, nb: Vector3) -> void:
		var f := (d - a).cross(b - a).normalized()
		var g := (c - d).cross(b - d).normalized()
		var fold := f.dot(g) < 0.1     # bent back on itself: each half keeps its own direction
		var fb := _soft(f, nb)
		P.append(a)
		P.append(b)
		P.append(d)
		P.append(d)
		P.append(b)
		P.append(c)
		N.append(_soft(f, na))
		N.append(_soft(f if fold else g, na))
		N.append(fb)
		N.append(_soft(g if fold else f, nb))
		N.append(_soft(g, na))
		N.append(_soft(g, nb))
		C.append(ca)
		C.append(cb)
		C.append(cd)
		C.append(cd)
		C.append(cb)
		C.append(cc)

	## One hard facet.
	func facet(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, f: Vector3) -> void:
		P.append(a)
		P.append(b)
		P.append(c)
		N.append(f)
		N.append(f)
		N.append(f)
		C.append(ca)
		C.append(cb)
		C.append(cc)

	func smooth(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, na: Vector3, nb: Vector3, nc: Vector3) -> void:
		P.append(a)
		P.append(b)
		P.append(c)
		N.append(na)
		N.append(nb)
		N.append(nc)
		C.append(ca)
		C.append(cb)
		C.append(cc)

	## Another heap of triangles, moved by xf.
	func stamp(o: Soup, xf: Transform3D) -> void:
		P.append_array(xf * o.P)
		N.append_array(Transform3D(xf.basis.orthonormalized(), Vector3.ZERO) * o.N)
		C.append_array(o.C)

	func put(b: Boxes, mat: int) -> void:
		b.add_raw(P, N, C, mat)


static func build(level: Level, boxes: ChunkBoxes) -> Rocks:
	var r := Rocks.new()
	r.lv = level
	r.bx = boxes
	r.w = level.mw + PAD * 2
	r.h = level.mh + PAD * 2
	r.gw = r.w * 2 + 1
	r.gh = r.h * 2 + 1
	r.n1.seed = level.map_seed * 31 + 5
	r.n1.frequency = 0.16
	r.n1.fractal_octaves = 2
	r.n2.seed = level.map_seed * 17 + 9
	r.n2.frequency = 0.075
	r.n2.fractal_octaves = 1
	r._depths()
	r._columns()
	r._tops()
	r._draw()
	r._feet()
	return r


func rock(i: int, j: int) -> bool:   # (map cells; past the edge of the map is rock)
	return i <= 0 or j <= 0 or i >= lv.mw - 1 or j >= lv.mh - 1 or lv.ch(i, j) == "^"


func _depths() -> void:
	deep.resize(w * h)
	var ring := PackedInt32Array()
	for j in h:
		var row: String = lv.rows[clampi(j - PAD, 0, lv.mh - 1)]
		for i in w:
			var c := j * w + i
			var mi := i - PAD
			if mi > 0 and mi < lv.mw - 1 and j > PAD and j < h - PAD - 1 and row[mi] != "^":
				ring.append(c)
			else:
				deep[c] = 255
	var d := 1
	while not ring.is_empty():
		var next := PackedInt32Array()
		for c in ring:
			var ci := c % w
			var cj := c / w
			for y in range(maxi(cj - 1, 0), mini(cj + 2, h)):
				for x in range(maxi(ci - 1, 0), mini(ci + 2, w)):
					if deep[y * w + x] == 255:
						deep[y * w + x] = d
						next.append(y * w + x)
		ring = next
		d += 1
	# outcrops of up to 3 cells
	var seen := {}
	for c in w * h:
		if deep[c] != 1 or seen.has(c):
			continue
		var q := PackedInt32Array([c])
		seen[c] = true
		var n := 0
		while n < q.size() and q.size() < 400:
			var k := q[n]
			n += 1
			for o: int in [k - 1, k + 1, k - w, k + w]:
				if o >= 0 and o < w * h and deep[o] > 0 and not seen.has(o):
					seen[o] = true
					q.append(o)
		if q.size() <= 3:
			for k in q:
				small[k] = true


func _xz(gx: int, gz: int) -> Vector2:
	return Vector2(gx * 0.5 - PAD, gz * 0.5 - PAD)


## The columns of points along the edge of the rock.
func _columns() -> void:
	var tuck := {}     # grid points behind a waterfall's own rock: pushed well back
	for f: Dictionary in lv.features:
		if f.has("pool") and f.has("rock"):
			for a in 2:
				var c := (f.rock + f.t * a + Vector2i(PAD, PAD)) * 2 + Vector2i.ONE + f.d as Vector2i
				for e in range(-1, 2):
					tuck[c + (f.t as Vector2i) * e] = true
	for gz in range(1, gh - 1):
		var oz := gz & 1
		var z0 := (gz - 1) / 2
		var z1 := gz / 2
		for gx in range(1, gw - 1):
			var ox := gx & 1
			# the cells round this point
			var x0 := (gx - 1) / 2
			var x1 := gx / 2
			var a := deep[z0 * w + x0]
			var c := deep[z1 * w + x1]
			if (a > 0) == (c > 0) and (deep[z0 * w + x1] > 0) == (a > 0) and (deep[z1 * w + x0] > 0) == (a > 0):
				continue     # open ground, or inside the rock
			if ox + oz == 2:
				continue
			var inward := Vector2.ZERO
			var rocks := 0
			var all := 0
			var blocked := false     # a building or a set piece stands against it
			var tiny := false
			for z in range(z0, z1 + 1):
				for x in range(x0, x1 + 1):
					all += 1
					if deep[z * w + x] > 0:
						rocks += 1
						inward += Vector2(x + 0.5 - gx * 0.5, z + 0.5 - gz * 0.5)
						tiny = tiny or small.has(z * w + x)
					else:
						var mc := Vector2i(x - PAD, z - PAD)
						blocked = blocked or lv.static_h(mc.x, mc.y) > 0.0 or lv.ch(mc.x, mc.y) == "M"
			inward = inward.normalized()
			# rock only one cell thick here cannot be worn back as far
			var most := IN
			if inward != Vector2.ZERO and not tiny:
				var b := Vector2(gx * 0.5, gz * 0.5) + inward * 1.2
				if deep[int(b.y) * w + int(b.x)] == 0:
					most = 0.26
			var key := gz * gw + gx
			_column(key, gx, gz, inward, HOODOO if tiny else PROFILE, most, blocked, all == 4 and rocks == 1, tuck.has(Vector2i(gx, gz)))


func _column(key: int, gx: int, gz: int, inward: Vector2, prof: Array, most: float, blocked: bool, corner: bool, tuck: bool) -> void:
	var at := _xz(gx, gz)
	var g := lv.ground_at(at.x, at.y)
	var tiny := prof == HOODOO
	var h0 := hash(Vector3i(gx, gz, lv.map_seed))
	var high := maxf(6.15, 6.2 + (n2.get_noise_2d(at.x, at.y) + 0.5) * (0.9 if tiny else 1.5) + (h0 & 255) * 0.0014)
	var k := high / 6.6
	# buttresses and bays, and here and there a gully
	var bay := smoothstep(0.0, 0.45, n1.get_noise_2d(at.x * 1.7, at.y * 1.7)) * 0.2
	var gully := 0.2 if (h0 >> 8 & 255) < 33 and not tiny else 0.0
	var side := Vector2(-inward.y, inward.x)
	var pts := PackedVector3Array()
	var cs := PackedColorArray()
	var last := prof.size() - 1
	var low_most := minf(most, 0.32)
	var most_out := -0.04 if blocked else OUT
	var cut := 0.0 if not corner else (0.2 if tiny else 0.13)   # (a lone column is round)
	var was := -1
	var wob := 0.0
	var shift := 0.0
	var soft := 0.0
	for n in prof.size():
		var q: Array = prof[n]
		var layer: int = q[3]
		if layer != was:
			was = layer
			wob = n1.get_noise_3d(at.x * 1.2, layer * 9.0, at.y * 1.2)
			shift = n1.get_noise_2d(at.x * 0.8 + 40.0 * layer, at.y * 0.8) * 0.5
			# the soft layers are worn deep in places and hardly at all in others
			soft = 0.0 if tiny or not (layer == 2 or layer == 4) else clampf(0.5 - wob * 2.4, 0.0, 1.0)
		var r := hash(h0 + n * 7919)
		var ja := (r & 255) / 255.0 - 0.5
		var up := clampf(float(q[0]) / 3.0, 0.0, 1.0)
		var o: float = float(q[1]) * (1.0 - soft * 0.75) + wob * 0.16 + ja * 0.1 - bay * (0.35 + 0.65 * up) - gully * (0.4 + 0.6 * up) - cut
		o = clampf(o, -(most if up >= 1.0 else low_most), most_out)
		if tuck:
			o = -most
		elif blocked and q[0] < 3.5:
			o = -0.04        # (flat against the building, so nothing behind can be seen between them: hide())
		var y: float = float(q[0]) * k
		if n > 1 and n < last:
			y += shift
		var p := at
		if inward != Vector2.ZERO:
			p += side * ((r >> 8 & 255) / 255.0 - 0.5) * 0.12 - inward * o
		pts.append(Vector3(p.x, g + y, p.y))
		var c: Color = LAYERS[layer]
		var br: float = lerpf(float(q[2]), 0.95, soft * 0.7) * (1.0 + wob * 0.12 + ((r >> 16 & 255) / 255.0 - 0.5) * 0.07 - gully * 0.7)
		cs.append(Color(c.r * br, c.g * br, c.b * br))
	cols[key] = pts
	colc[key] = cs
	outd[key] = Vector3(-inward.x, 0, -inward.y)


## The top of the rock: a ledge behind the rim, then a step up, and another.
func _tops() -> void:
	top.resize(gw * gh)
	topc.resize(gw * gh)
	for key: int in cols:
		var pts: PackedVector3Array = cols[key]
		top[key] = pts[pts.size() - 1]
		topc[key] = colc[key][pts.size() - 1]
	var ter := lv.terrain
	var tw := lv.mw + 1
	far.resize(gw * gh)
	var near := PackedInt32Array()   # (points a spike could stand on)
	var order := range(0, gh, 2) + range(1, gh, 2)
	for gz: int in order:
		var oz := gz & 1
		var z0 := maxi(gz - 1, 0) / 2 * w
		var z1 := mini(gz / 2, h - 1) * w
		var j := clampi(gz / 2 - PAD, 0, lv.mh)
		for gx in gw:
			var ox := gx & 1
			var x0 := maxi(gx - 1, 0) / 2
			var x1 := mini(gx / 2, w - 1)
			var a := deep[z0 + x0]
			var b := deep[z0 + x1]
			var c := deep[z1 + x0]
			var e := deep[z1 + x1]
			var d := mini(mini(a, b), mini(c, e))
			if d == 0:
				continue        # (open ground or the edge)
			var key := gz * gw + gx
			if d >= 3:          # far inside, one flat square a cell is enough: the points between are left out
				far[key] = 1
				if d > 3 and ox + oz == 2:
					continue
			else:
				near.append(key)
			var d2 := maxi(maxi(a, b), maxi(c, e))
			var s := d * 2      # half metres from the edge
			if ox + oz == 2 or (ox + oz == 1 and d == d2):
				s -= 1
			if d == 1 and int(a > 1) + int(b > 1) + int(c > 1) + int(e > 1) < 2:   # (a thin wall's ridge)
				s = 1
			var at := Vector2(gx * 0.5 - PAD, gz * 0.5 - PAD)
			var g := ter.y[j * tw + clampi(gx / 2 - PAD, 0, lv.mw)] if ter else 0.0
			var base := 6.35 + (n2.get_noise_2d(at.x, at.y) + 0.5) * 1.5
			var r := hash(Vector3i(gx, gz, lv.map_seed))
			var jag := (r & 255) / 255.0
			var y := base + jag * 0.3
			var bright := 1.1
			if s >= 2:
				var big := clampf(n2.get_noise_2d(at.x * 1.3 + 70.0, at.y * 1.3) * 1.5 + 0.5, 0.0, 1.0)
				y = base + 0.9 + snappedf(big * 2.4, 0.8) + jag * 0.25
				bright = 1.02
				if s >= 4:
					y += 0.35 + snappedf(big * 1.6, 0.8)
					bright = 1.12
			var edge := mini(mini(gx, gw - 1 - gx), mini(gz, gh - 1 - gz))
			if edge <= 1:       # the outside of the canyon: down to the desert
				y = -0.8 - g if edge == 0 else y * 0.6
			top[key] = Vector3(at.x + (r >> 8 & 255) * 0.00094 - 0.12, g + y, at.y + (r >> 16 & 255) * 0.00094 - 0.12)
			topc[key] = Boxes.dark(LAYERS[3 if s < 4 else 5], bright * (0.94 + jag * 0.12))	# no lone spikes: nothing stands far above the second highest thing round it
	for key in near:
		var hi := -INF
		var hi2 := -INF
		for o: int in [key - 1, key + 1, key - gw, key + gw]:
			var y := top[o].y
			if y > hi:
				hi2 = hi
				hi = y
			elif y > hi2:
				hi2 = y
		if top[key].y > hi2 + 0.35 and hi2 > 0.0:
			top[key].y = hi2 + 0.35
	# the half-way points beside a flat square lie on its sides
	for gz in gh:
		for gx in range(1 - (gz & 1), gw, 2):
			var key := gz * gw + gx
			if far[key] == 1:
				var o := 1 if gx & 1 else gw
				if far[key - o] == 1 and far[key + o] == 1:
					top[key] = (top[key - o] + top[key + o]) / 2.0

func _soup(x: float, z: float) -> Soup:
	var k := Vector2i(floori(x / ChunkBoxes.TILE), floori(z / ChunkBoxes.TILE))
	if not soups.has(k):
		soups[k] = Soup.new()
	return soups[k]


func _draw() -> void:
	for j in h:
		for i in w:
			if deep[j * w + i] == 0:
				continue
			var mx := i - PAD
			var mz := j - PAD
			var s := _soup(mx + 0.5, mz + 0.5)
			var a := j * 2 * gw + i * 2
			# the top
			var m := a + gw + 1
			if far[a] == 1 and far[a + 2] == 1 and far[a + gw * 2] == 1 and far[a + gw * 2 + 2] == 1:
				_flat(s, a, a + 2, a + 2 + gw * 2)
				_flat(s, a, a + 2 + gw * 2, a + gw * 2)
			else:
				var ring := [a, a + 1, a + 2, a + 2 + gw, a + 2 + gw * 2, a + 1 + gw * 2, a + gw * 2, a + gw]
				var last := a + gw
				for k: int in ring:
					_flat(s, m, last, k)
					last = k
			# the walls
			if _open(i, j - 1):
				_wall(s, a + 2, a + 1)
				_wall(s, a + 1, a)
			if _open(i, j + 1):
				_wall(s, a + gw * 2, a + gw * 2 + 1)
				_wall(s, a + gw * 2 + 1, a + gw * 2 + 2)
			if _open(i - 1, j):
				_wall(s, a, a + gw)
				_wall(s, a + gw, a + gw * 2)
			if _open(i + 1, j):
				_wall(s, a + gw * 2 + 2, a + gw + 2)
				_wall(s, a + gw + 2, a + 2)
	for k: Vector2i in soups:
		(soups[k] as Soup).put(bx._tile(Vector3((k.x + 0.5) * ChunkBoxes.TILE, 0, (k.y + 0.5) * ChunkBoxes.TILE)), Boxes.ROCK)


func _open(i: int, j: int) -> bool:
	return i >= 0 and j >= 0 and i < w and j < h and deep[j * w + i] == 0


## A piece of the top: level ones are dusted with sand, steep ones bare rock.
func _flat(s: Soup, a: int, b: int, c: int) -> void:
	var pa := top[a]
	var pb := top[b]
	var pc := top[c]
	var f := (pc - pa).cross(pb - pa).normalized()
	var k := smoothstep(0.55, 0.95, f.y) * 0.6
	s.facet(pa, pb, pc, topc[a].lerp(DUST, k), topc[b].lerp(DUST, k), topc[c].lerp(DUST, k), f)


## The wall between two neighbouring columns; a is on the left, seen from outside.
func _wall(s: Soup, a: int, b: int) -> void:
	var pa: PackedVector3Array = cols[a]
	var pb: PackedVector3Array = cols[b]
	var ca: PackedColorArray = colc[a]
	var cb: PackedColorArray = colc[b]
	var na: Vector3 = outd[a] * 0.35
	var nb: Vector3 = outd[b] * 0.35
	for n in pa.size() - 1:
		s.quad(pa[n], pa[n + 1], pb[n + 1], pb[n], ca[n], ca[n + 1], cb[n + 1], cb[n], na, nb)

# ------------------------------------------------------------------------------------- at the foot of the rock

var sandy := {}              # map cells of open sand


## Rubble, sand blown against the wall, dry bushes; and pebbles all over the open ground.
func _feet() -> void:
	_make_kit()
	var rng := RandomNumberGenerator.new()
	rng.seed = lv.map_seed * 7919 + 101
	var sand := {}      # tile -> Soup
	var loose := {}
	var plant := {}
	var cells := lv.sand_cells()
	for c in cells:
		sandy[c] = true
	for c in cells:
		var tk := Vector2i(floori(c.x / ChunkBoxes.TILE), floori(c.y / ChunkBoxes.TILE))
		for d: Dictionary in [sand, loose, plant]:
			if not d.has(tk):
				d[tk] = Soup.new()
		var ss: Soup = sand[tk]
		var ls: Soup = loose[tk]
		var by_rock := false
		for d: Vector2i in Houses.DIRS:
			if deep[(c.y + d.y + PAD) * w + c.x + d.x + PAD] == 0:
				continue
			by_rock = true
			var out := Vector3(-d.x, 0, -d.y)
			var side := Vector3(-d.y, 0, d.x)
			var foot := Vector3(c.x + 0.5, 0, c.y + 0.5) - out * 0.5
			_drift(ss, c, d)
			for n in rng.randi_range(0, 3):   # rubble half under the overhang (it may not stand out into the way)
				var r := rng.randf_range(0.14, 0.34)
				var p := foot + side * rng.randf_range(-0.45, 0.45) + out * (0.15 - r * 0.8)
				p.y = lv.ground_at(p.x, p.z) + r * rng.randf_range(0.3, 0.9)
				ls.stamp(kit.stone[rng.randi() % 10], Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(r, r * rng.randf_range(0.65, 0.95), r)), p))
		if by_rock and rng.randf() < 0.07:
			var p := lv.on_ground(Vector3(c.x + rng.randf_range(0.3, 0.7), 0, c.y + rng.randf_range(0.3, 0.7)))
			(plant[tk] as Soup).stamp(kit.bush[rng.randi() % 5], Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.35, 0.62)), p))
		if rng.randf() < 0.2:
			var mid := Vector2(c.x + rng.randf(), c.y + rng.randf())
			for n in rng.randi_range(1, 4):
				var x := clampf(mid.x + rng.randf_range(-0.4, 0.4), c.x + 0.05, c.x + 0.95)
				var z := clampf(mid.y + rng.randf_range(-0.4, 0.4), c.y + 0.05, c.y + 0.95)
				ls.stamp(kit.pebble[rng.randi() % 12], Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.02, 0.065)), Vector3(x, lv.ground_at(x, z), z)))
	for e: Array in [[sand, Boxes.SAND], [loose, Boxes.STONE], [plant, Boxes.PLANT]]:
		for k: Vector2i in e[0]:
			(e[0][k] as Soup).put(bx._tile(Vector3((k.x + 0.5) * ChunkBoxes.TILE, 0, (k.y + 0.5) * ChunkBoxes.TILE)), e[1])


## Sand blown up against the rock on side d of cell c: a low ramp from the wall to the ground, half a metre out.
func _drift(s: Soup, c: Vector2i, d: Vector2i) -> void:
	var mid := (c + Vector2i(PAD, PAD)) * 2 + Vector2i.ONE + d
	var t := Vector2i(-d.y, d.x)
	if t.x * d.y - t.y * d.x < 0:    # (so the triangles below face up)
		t = -t
	var rows := []
	for e in [-1, 0, 1]:
		var g: Vector2i = mid + t * e
		var key := g.y * gw + g.x
		if not drifts.has(key):
			drifts[key] = _drift_row(g, key)
		rows.append(drifts[key])
	for n in 2:
		var ra: Array = rows[n]
		var rb: Array = rows[n + 1]
		for k in [0, 3]:
			s.smooth(ra[k], rb[k + 3], rb[k], ra[k + 2], rb[k + 5], rb[k + 2], ra[k + 1], rb[k + 4], rb[k + 1])
			s.smooth(ra[k], ra[k + 3], rb[k + 3], ra[k + 2], ra[k + 5], rb[k + 5], ra[k + 1], ra[k + 4], rb[k + 4])


## Point, normal, colour of the sand at a point of the rock's edge: at the wall, half way, and out on the ground.
func _drift_row(g: Vector2i, key: int) -> Array:
	var out: Vector3 = outd.get(key, Vector3.ZERO)
	var at := _xz(g.x, g.y)
	var hd := 0.1 + maxf(0.0, n1.get_noise_2d(at.x * 2.0 + 90.0, at.y * 2.0) + 0.25) * 0.55
	for z in range((g.y - 1) / 2, g.y / 2 + 1):     # nothing where a wall or a set piece begins
		for x in range((g.x - 1) / 2, g.x / 2 + 1):
			if deep[z * w + x] == 0 and not sandy.has(Vector2i(x - PAD, z - PAD)):
				hd = -0.06
	var gn := lv.terrain.normal(at.x + out.x * 0.4, at.y + out.z * 0.4) if lv.terrain else Vector3.UP
	var tone := Terrain.tone(gn, Level.SAND, Level.ROCK)
	var tilt := out * minf(1.0, maxf(hd, 0.0) * 4.0) * 0.42
	var row := []
	for q in 3:
		var p: Vector3 = Vector3(at.x, 0, at.y) + out * [-0.34, 0.1, 0.62][q]
		p.y = lv.ground_at(p.x, p.z) + (hd * [1.15, 0.55][q] if q < 2 else -0.02)
		row.append_array([p, (gn + tilt).normalized() if q < 2 else gn, tone])
	return row

# ------------------------------------------------------------------------------------- single things

static var kit := {}         # ready-made stones, pebbles, bushes (1 m in radius) and cactuses, stamped down all over the map


static func _make_kit() -> void:
	if not kit.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	kit = {"stone": [], "pebble": [], "bush": [], "cactus": []}
	for n in 12:
		var s := Soup.new()
		pebble(s, Vector3.ZERO, 1.0, rng)
		kit.pebble.append(s)
	for n in 10:
		var s := Soup.new()
		stone(s, Vector3.ZERO, Vector3(1, 1, rng.randf_range(0.8, 1.0)), Boxes.dark(LAYERS[n % 4], rng.randf_range(0.85, 1.05)), rng)
		kit.stone.append(s)
	for n in 5:
		var s := Soup.new()
		bush(s, Vector3.ZERO, 1.0, rng)
		kit.bush.append(s)
	for n in 7:
		var s := Soup.new()
		var petals := Soup.new()
		_cactus(s, petals, Vector3.ZERO, CACTUS_H, Level.CACTUS, rng)
		kit.cactus.append([s, petals])


static var _ico: Array = []


## A chipped stone of 20 faces; r: half its size.
static func stone(s: Soup, c: Vector3, r: Vector3, col: Color, rng: RandomNumberGenerator) -> void:
	if _ico.is_empty():
		Boxes._make_ball()
		var pts: PackedVector3Array = (Boxes._ball[0] as PackedVector3Array).slice(0, 12)
		var tri := PackedInt32Array()
		Boxes._wind(pts, [0, 11, 5], tri)
		for t in [[0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
				[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]:
			Boxes._wind(pts, t, tri)
		_ico = [pts, tri]
	var turn := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
	var p := PackedVector3Array()
	for v: Vector3 in _ico[0]:
		p.append(c + (turn * v) * r * rng.randf_range(0.8, 1.12))
	var tri: PackedInt32Array = _ico[1]
	for i in range(0, tri.size(), 3):
		var k := rng.randf_range(0.93, 1.05)
		var cc := Color(col.r * k, col.g * k, col.b * k)
		var a := p[tri[i]]
		var b := p[tri[i + 1]]
		var e := p[tri[i + 2]]
		s.facet(a, b, e, cc, cc, cc, (e - a).cross(b - a).normalized())


## A pebble lying on the ground (no underside).
static func pebble(s: Soup, c: Vector3, r: float, rng: RandomNumberGenerator) -> void:
	var a0 := rng.randf() * TAU
	var col := Boxes.dark([LAYERS[0], LAYERS[2], Color(0.62, 0.52, 0.45), LAYERS[5]][rng.randi_range(0, 3)], rng.randf_range(0.75, 1.0))
	var lo := []
	var hi := []
	var hh := r * rng.randf_range(0.6, 1.1)
	for k in 5:
		var d := Vector3(cos(a0 + k * TAU / 5.0), 0, sin(a0 + k * TAU / 5.0)) * rng.randf_range(0.75, 1.2)
		lo.append(c + d * r - Vector3(0, 0.3 * r, 0))
		hi.append(c + d * r * 0.62 + Vector3(0, hh, 0))
	for k in 5:
		var m := (k + 1) % 5
		s.quad(lo[k], lo[m], hi[m], hi[k], col, col, col, col, Vector3.ZERO, Vector3.ZERO)
	for k in [1, 2, 3]:
		s.facet(hi[0], hi[k], hi[k + 1], col, col, col, Vector3.UP)


## A twig through the points, three-sided, thinning to r1 at the end.
static func twig(s: Soup, pts: Array, r0: float, r1: float, col: Color) -> void:
	var last := pts.size() - 1
	var before := []
	for n in pts.size():
		var d: Vector3 = (pts[mini(n + 1, last)] - pts[maxi(n - 1, 0)]).normalized()
		var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var v := d.cross(u)
		var r := lerpf(r0, r1, float(n) / last)
		var ring := []
		for k in 3:
			var o := u * cos(k * TAU / 3.0) + v * sin(k * TAU / 3.0)
			ring.append([pts[n] + o * r, o])
		if n > 0:
			for k in 3:
				var m := (k + 1) % 3
				s.smooth(before[k][0], ring[k][0], ring[m][0], col, col, col, before[k][1], ring[k][1], ring[m][1])
				s.smooth(before[k][0], ring[m][0], before[m][0], col, col, col, before[k][1], ring[m][1], before[m][1])
		before = ring


## A dry bush: bare forked twigs from one root.
static func bush(s: Soup, c: Vector3, r: float, rng: RandomNumberGenerator) -> void:
	for n in 11:
		var a := n * TAU / 11.0 + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0, sin(a))
		var col := Boxes.dark(Color(0.58, 0.43, 0.29), rng.randf_range(0.7, 1.1))
		var up := rng.randf_range(0.5, 1.0)
		var p0 := c - Vector3(0, 0.08, 0)
		var p1 := c + out * r * 0.3 + Vector3.UP * r * 0.42 * up
		var p2 := c + out * r * rng.randf_range(0.6, 0.85) + Vector3.UP * r * rng.randf_range(0.7, 1.0) * up
		twig(s, [p0, p1, p2], 0.024, 0.008, col)
		for q in 2:
			var tip := p1 + (out.rotated(Vector3.UP, rng.randf_range(-1.1, 1.1)) * 0.45 + Vector3.UP * rng.randf_range(0.15, 0.6)) * r * 0.8
			twig(s, [p1.lerp(p2, 0.35 * q), tip], 0.013, 0.006, col)


## A tumbleweed's ball of curved twigs, 0.3 m round.
static func tumbleweed() -> ArrayMesh:
	var s := Soup.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for n in 20:
		var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		var r := rng.randf_range(0.2, 0.31)
		var arc := rng.randf_range(1.6, 3.2)
		var pts := []
		for k in 5:
			var a := arc * k / 4.0
			pts.append(b * Vector3(cos(a) * r, sin(a) * r * 0.9, (k - 2.0) * 0.04 + rng.randf_range(-0.02, 0.02)))
		twig(s, pts, 0.009, 0.004, Boxes.dark(Color(0.66, 0.5, 0.31), rng.randf_range(0.65, 1.1)))
	for n in 12:    # and a few ends sticking out
		var d := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)) * Vector3.UP
		twig(s, [d * 0.05, d * 0.2 + Vector3(0.02, 0.01, 0), d * 0.33], 0.008, 0.003, Boxes.dark(Color(0.6, 0.44, 0.27), rng.randf_range(0.7, 1.1)))
	var out := Boxes.new()
	s.put(out, Boxes.PLANT)
	return out.commit()


## A ribbed stem through points [position, radius]: darker in the grooves. It closes in a point past the last one.
static func stem(s: Soup, path: Array, ribs: int, col: Color) -> void:
	var n := ribs * 2
	var last := path.size() - 1
	var before := []
	var u := Vector3.RIGHT
	for i in path.size():
		var d: Vector3 = (path[mini(i + 1, last)][0] - path[maxi(i - 1, 0)][0]).normalized()
		u = (u - d * u.dot(d)).normalized()
		var v := d.cross(u)
		var ring := []
		for k in n:
			var a := k * TAU / n
			var o := u * cos(a) + v * sin(a)
			var ridge := k % 2 == 0
			ring.append([path[i][0] + o * float(path[i][1]) * (1.0 if ridge else 0.8), o, Boxes.dark(col, 1.12 if ridge else 0.68)])
		if i > 0:
			for k in n:
				var m := (k + 1) % n
				var a: Array = before[k]
				var b: Array = before[m]
				var c: Array = ring[m]
				var e: Array = ring[k]
				s.tri(a[0], e[0], c[0], a[2], e[2], c[2], a[1], e[1], c[1])
				s.tri(a[0], c[0], b[0], a[2], c[2], b[2], a[1], c[1], b[1])
		before = ring
	var up: Vector3 = (path[last][0] - path[last - 1][0]).normalized()
	var tip: Vector3 = path[last][0] + up * float(path[last][1]) * 0.35
	for k in n:
		var m := (k + 1) % n
		s.tri(before[k][0], tip, before[m][0], before[k][2], Boxes.dark(col, 0.95), before[m][2], before[k][1], up, before[m][1])


## The rounded end of a stem that comes up to p with radius r.
static func _round(path: Array, p: Vector3, up: Vector3, r: float) -> void:
	path.append([p, r])
	path.append([p + up * r * 0.5, r * 0.86])
	path.append([p + up * r * 0.85, r * 0.5])


static func flower(s: Soup, c: Vector3, up: Vector3, r: float, col: Color) -> void:
	var u := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var v := up.cross(u)
	var heart := Color(1.0, 0.8, 0.35)
	for k in 6:
		var o := u * cos(k * TAU / 6.0) + v * sin(k * TAU / 6.0)
		var q := up.cross(o) * r * 0.42
		var tip := c + o * r + up * r * 0.75
		var mid := c + o * r * 0.55 + up * r * 0.35
		for t: Array in [[c, mid + q, tip], [c, tip, mid - q]]:
			s.smooth(t[0], t[1], t[2], heart, col, col, up, up, up)
			s.smooth(t[0], t[2], t[1], heart, col, col, up, up, up)


const CACTUS_H := 2.3


## Puts a saguaro hgt metres high at c, with small cactuses at its foot.
static func cactus(b: ChunkBoxes, c: Vector3, hgt: float, rng: RandomNumberGenerator) -> void:
	_make_kit()
	var one: Array = kit.cactus[rng.randi() % kit.cactus.size()]
	var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1, hgt / CACTUS_H, 1)), c)
	for n in 2:
		var s := Soup.new()
		s.stamp(one[n], xf)
		s.put(b._tile(c), Boxes.CACTUS if n == 0 else Boxes.PLAIN)


static func _cactus(s: Soup, petals: Soup, c: Vector3, hgt: float, col: Color, rng: RandomNumberGenerator) -> void:
	var green := Boxes.dark(col, rng.randf_range(0.9, 1.1))
	var pink: Color = [Color(1.0, 0.45, 0.55), Color(1.0, 0.86, 0.66), Color(0.98, 0.6, 0.32)][rng.randi_range(0, 2)]
	var lean := Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.05, 0.05))
	var r := rng.randf_range(0.17, 0.2)
	var path := [[c - Vector3(0, 0.45, 0), r * 0.84], [c + Vector3.UP * hgt * 0.2 + lean * 0.3, r * 0.95], [c + Vector3.UP * hgt * 0.55 + lean * 0.8, r * 1.05]]
	var head := c + Vector3.UP * (hgt - r * 0.85) + lean
	_round(path, head, Vector3.UP, r * 0.92)
	stem(s, path, 9, green)
	for k in 3:
		var a := k * TAU / 3.0 + rng.randf()
		var o := Vector3(cos(a), 0, sin(a))
		flower(petals, head + Vector3.UP * r * 0.72 + o * r * 0.5, (Vector3.UP + o * 0.6).normalized(), rng.randf_range(0.05, 0.075), pink)
	var arms := rng.randi_range(1, 3)
	var turn := rng.randf() * TAU
	for k in arms:
		var a := turn + k * TAU / arms * rng.randf_range(0.85, 1.1)
		var o := Vector3(cos(a), 0, sin(a))
		var y0 := hgt * rng.randf_range(0.34, 0.56)
		var y1 := minf(y0 + rng.randf_range(0.5, 0.95), hgt - 0.22)
		var ra := rng.randf_range(0.095, 0.12)
		var reach := rng.randf_range(0.34, 0.44)
		var at := c + lean * 0.6
		var arm := [[at + o * r * 0.55 + Vector3.UP * y0, ra * 0.85], [at + o * (reach * 0.72) + Vector3.UP * (y0 + 0.02), ra], [at + o * (reach * 0.97) + Vector3.UP * (y0 + 0.14), ra * 1.05],
			[at + o * reach + Vector3.UP * (y0 + 0.3), ra * 1.03]]
		_round(arm, at + o * (reach - 0.01) + Vector3.UP * maxf(y1 - ra * 0.85, y0 + 0.36), Vector3.UP, ra * 0.92)
		stem(s, arm, 6, green)
		if rng.randf() < 0.7:
			flower(petals, arm[5][0] + Vector3.UP * ra * 0.2, Vector3.UP, 0.055, pink)
	# small ones round its foot
	var kinds := rng.randi_range(1, 2)
	var a2 := rng.randf() * TAU
	for k in kinds:
		var o := Vector3(cos(a2 + k * 2.6), 0, sin(a2 + k * 2.6))
		if rng.randf() < 0.5:
			var p := c + o * rng.randf_range(0.36, 0.42) + Vector3.UP * 0.05
			var rb := rng.randf_range(0.1, 0.14)
			var body := [[p - Vector3.UP * 0.3, rb * 0.75], [p + Vector3.UP * rb * 0.5, rb]]
			_round(body, p + Vector3.UP * rb * 1.0, Vector3.UP, rb * 0.95)
			stem(s, body, 8, Boxes.dark(col.lerp(Color(0.5, 0.55, 0.25), 0.4), 0.95))
			flower(petals, p + Vector3.UP * rb * 1.95, Vector3.UP, 0.05, Color(0.98, 0.72, 0.25))
		else:
			_pear(s, petals, c + o * 0.38 + Vector3.UP * 0.02, col.lerp(Color(0.42, 0.56, 0.36), 0.5), rng)


## Prickly pear: flat pads growing out of one another.
static func _pear(s: Soup, petals: Soup, c: Vector3, col: Color, rng: RandomNumberGenerator) -> void:
	var tips := [[c, Vector3(rng.randf_range(-0.2, 0.2), 1, rng.randf_range(-0.2, 0.2)).normalized(), 0.13]]
	var n := 0
	while n < tips.size() and n < 6:
		var p: Vector3 = tips[n][0]
		var up: Vector3 = tips[n][1]
		var r: float = tips[n][2]
		n += 1
		var side := up.cross(Vector3(cos(rng.randf() * TAU), 0.0, sin(rng.randf() * TAU))).normalized()
		var f := side.cross(up)
		var mid := p + up * r * 0.95
		var cc := Boxes.dark(col, rng.randf_range(0.9, 1.12))
		var rim := []
		for k in 10:
			var a := k * TAU / 10.0
			rim.append(mid + side * cos(a) * r * 0.78 + up * sin(a) * r)
		for g: float in [1.0, -1.0]:
			var hub := mid + f * g * r * 0.24
			for k in 10:
				var a: Vector3 = rim[k]
				var b: Vector3 = rim[(k + 1) % 10]
				var na := ((a - mid).normalized() + f * g * 0.5).normalized()
				var nb := ((b - mid).normalized() + f * g * 0.5).normalized()
				if g > 0.0:
					s.smooth(hub, b, a, Boxes.dark(cc, 1.08), Boxes.dark(cc, 0.85), Boxes.dark(cc, 0.85), f, nb, na)
				else:
					s.smooth(hub, a, b, Boxes.dark(cc, 1.08), Boxes.dark(cc, 0.85), Boxes.dark(cc, 0.85), -f, na, nb)
		if tips.size() < 6:
			for g: float in [-1.0, 1.0]:
				if n == 1 or rng.randf() < 0.55:
					var a := rng.randf_range(0.5, 0.95) * g
					var d := (up * cos(a) + side * sin(a)).normalized()
					tips.append([mid + d * r * 0.86, (d + Vector3.UP * 0.6 + f * rng.randf_range(-0.4, 0.4)).normalized(), r * rng.randf_range(0.72, 0.92)])
		elif rng.randf() < 0.7:
			flower(petals, mid + up * r * 0.96, up, 0.035, Color(0.93, 0.32, 0.38))


## A far butte: a sloping skirt of fallen rock, a layered cliff on it and a flat top. r: radius of the cliff.
static func butte(b: ChunkBoxes, c: Vector3, r: Vector2, high: float, rng: RandomNumberGenerator) -> void:
	const SIDES := 20
	# [share of the height, of the radius, layer, how much the outline's flutes show]
	var prof := [[-0.03, 1.95, 0, 0.3], [0.13, 1.6, 0, 0.6], [0.3, 1.24, 0, 0.9], [0.42, 1.04, 2, 1.0], [0.45, 0.97, 3, 1.0], [0.63, 0.94, 3, 1.0],
		[0.65, 0.88, 4, 1.0], [0.70, 0.87, 4, 1.0], [0.72, 0.92, 5, 1.0], [0.96, 0.88, 5, 1.0], [1.0, 0.82, 5, 0.9]]
	var s := Soup.new()
	var ph := [rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU]
	var turn := rng.randf() * TAU
	var flute := []
	var crest := []
	for k in SIDES:
		var a := k * TAU / SIDES
		flute.append(1.0 + 0.12 * sin(a * 2.0 + ph[0]) + 0.08 * sin(a * 5.0 + ph[1]) + rng.randf_range(-0.07, 0.07))
		crest.append(rng.randf_range(-0.02, 0.02) + (0.07 if sin(a * 2.0 + ph[2]) > 0.55 else 0.0))
	var before := []
	for q: Array in prof:
		var ring := []
		for k in SIDES:
			var a := k * TAU / SIDES
			var f: float = float(q[1]) * lerpf(1.0, flute[k], q[3]) * rng.randf_range(0.985, 1.015)
			var o := Vector3(cos(a) * r.x, 0, sin(a) * r.y).rotated(Vector3.UP, turn) * f
			var y: float = float(q[0]) * high + (float(crest[k]) * high if q[0] > 0.9 else 0.0)
			var col: Color = LAYERS[q[2]]
			if q[0] < 0.4:
				col = col.lerp(DUST, 0.45 - float(q[0]))
			ring.append([c + o + Vector3.UP * y, Boxes.dark(col, rng.randf_range(0.94, 1.05)), o.normalized() * 0.5])
		if not before.is_empty():
			for k in SIDES:
				var m := (k + 1) % SIDES
				var p0: Array = before[k]
				var p1: Array = before[m]
				var p2: Array = ring[m]
				var p3: Array = ring[k]
				s.tri(p0[0], p1[0], p2[0], p0[1], p1[1], p2[1], p0[2], p1[2], p2[2])
				s.tri(p0[0], p2[0], p3[0], p0[1], p2[1], p3[1], p0[2], p2[2], p3[2])
		before = ring
	var mid := c + Vector3.UP * high * 1.01
	for k in SIDES:
		s.tri(mid, before[k][0], before[(k + 1) % SIDES][0], DUST, before[k][1], before[(k + 1) % SIDES][1])
	s.put(b.far, Boxes.ROCK)


# ------------------------------------------------------------------------------------- hiding what is behind

## Occluders inside the rock. The surface is never more than IN behind a cell's edge, so between the middles of cells
## that touch it is solid up to the lowest rim: a box there never hides more than the rock itself does.
func hide() -> void:
	for j in range(-1, lv.mh):
		var i := -1
		while i < lv.mw:
			if not (rock(i, j) and rock(i + 1, j) and rock(i, j + 1) and rock(i + 1, j + 1)):
				i += 1
				continue
			var k := i
			while k + 1 < lv.mw and rock(k + 2, j) and rock(k + 2, j + 1):
				k += 1
			_block(i, k + 1, j, j + 1)
			i = k + 1
	# walls one cell thick
	for j in range(1, lv.mh - 1):
		for i in range(1, lv.mw - 1):
			if not rock(i, j):
				continue
			if rock(i + 1, j) and not (rock(i, j - 1) and rock(i + 1, j - 1)) and not (rock(i, j + 1) and rock(i + 1, j + 1)):
				_block(i, i + 1, j, j)
			if rock(i, j + 1) and not (rock(i - 1, j) and rock(i - 1, j + 1)) and not (rock(i + 1, j) and rock(i + 1, j + 1)):
				_block(i, i, j, j + 1)


	# lone columns: as wide as the waist
	for c: int in small:
		var gx := c % w * 2 + 1
		var gz := c / w * 2 + 1
		var mid := _xz(gx, gz)
		var half := 0.48
		for z in range(-1, 2):
			for x in range(-1, 2):
				for p: Vector3 in cols.get((gz + z) * gw + gx + x, PackedVector3Array()):
					half = minf(half, maxf(absf(p.x - mid.x) if x else 0.0, absf(p.z - mid.y) if z else 0.0) if x * z == 0 else minf(absf(p.x - mid.x), absf(p.z - mid.y)))
		if half > 0.06:
			var high := lv.ground_at(mid.x, mid.y) + 5.6
			lv.occluder(Vector3(mid.x, high / 2.0, mid.y), Vector3(half * 2.0, high, half * 2.0))
	# and up to the walls of buildings that stand against it
	for j in range(1, lv.mh - 1):
		for i in range(1, lv.mw - 1):
			if rock(i, j) or lv.static_h(i, j) == 0.0:
				continue
			for d: Vector2i in Houses.DIRS:
				if not rock(i + d.x, j + d.y):
					continue
				var mid := Vector3(i + 0.5 + d.x * 0.78, 0, j + 0.5 + d.y * 0.78)     # (0.54 .. 1.02 m from the building's middle)
				var lo := INF
				for z in 2:
					for x in 2:
						lo = minf(lo, lv.ground_at(i + d.x + x, j + d.y + z))
				mid.y = (lo + 2.8) / 2.0
				lv.occluder(mid, Vector3(0.1 + absf(d.x) * 0.38, lo + 2.8, 0.1 + absf(d.y) * 0.38))


## An occluder from the middle of cell (i0, j0) to the middle of cell (i1, j1).
func _block(i0: int, i1: int, j0: int, j1: int) -> void:
	var lo := INF
	for z in range(j0, j1 + 2):
		for x in range(i0, i1 + 2):
			lo = minf(lo, lv.ground_at(x, z))
	var size := Vector3(maxf(i1 - i0, 0.1), lo + 5.9, maxf(j1 - j0, 0.1))
	lv.occluder(Vector3((i0 + i1 + 1) / 2.0, size.y / 2.0, (j0 + j1 + 1) / 2.0), size)
