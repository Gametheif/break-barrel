extends RefCounted
## Set piece "mine" (features.gd): an abandoned gold mine cut into the canyon wall beside the road. A timbered adit
## under a weathered sign leads through a short tunnel into a chamber in the rock: props, rails with an ore cart,
## gold-veined rocks, lanterns, a drink bottle at the back and a red barrel beside the outlaws who hold it. Outside:
## a spoil heap, crates and another red barrel by the sentries.
##
## Map: a block of "M", U cells along the road and AP + RD deep: AP rows of open yard in front, then RD rows of rock.
## All of it is solid to the route check, so the 2-wide route goes past it. Level draws nothing for "M", so this
## script builds the rock too, in the same layers as the canyon's own (rocks.gd), with collision up to 6 m, so there
## is no way through or over it.
##
## build() frame (FB.frame): u along the front, d from the yard's front edge inwards, ground at y = 0. The Node3D
## "Mine" at the front edge says how high the ground really is (Level may lift everything), for the tests.

const FB := preload("res://scripts/feat_bank.gd")
const T := preload("res://scripts/feat_train.gd")

const CH := "M"
const U := 7                 # cells along the road
const AP := 3                # yard, in front of the rock face
const RD := 8                # rock: 3 of tunnel, 4 of chamber, 1 behind it
const TUN := 3
const TW := 1.14             # half width of the tunnel (its posts stand 0.18 inside that)
const CW := 2.5              # half width of the chamber
const LOOSE := ["1", "2", "O", "X", "F", "C"]
const HOLD_R := 15.0         # the sentries outside keep their posts until you are this close

const DARK := Color(0.32, 0.22, 0.18)       # hewn rock out of the sun
const QUARTZ := Color(0.58, 0.47, 0.42)      # the rock the gold is in
const EARTH := Color(0.36, 0.27, 0.2)
const SPOIL := Color(0.66, 0.5, 0.37)
const TIMBER := Color(0.42, 0.31, 0.21)
const OLD := Color(0.52, 0.44, 0.35)        # sun-bleached
const RUST := Color(0.38, 0.25, 0.19)
const GOLD := Color(0.95, 0.72, 0.26)
const ORE := Color(0.74, 0.53, 0.2)         # gold still in the rock
const PAINT := Color(0.17, 0.12, 0.09)

## Sentries hold their spot (their markers say "roof", as they don't stand on g/r/b map cells) until you come near
## or shoot at one; then they all fight like any other outlaw: move, take cover, search.
class Posts extends Node:
	var spots: Array = []        # their markers in Level.markers
	var radius := 15.0
	var t := 0.0
	var mine: Array = []

	func _physics_process(delta: float) -> void:
		t -= delta
		if t > 0.0:
			return
		t = 0.1
		mine = mine.filter(func(c) -> bool: return is_instance_valid(c) and not c.dead and c.roof)
		for c: Cowboy in G.cowboys():
			if c.roof and not (c in mine) and spots.any(func(mk: Dictionary) -> bool: return c.type == mk.type and c.global_position.distance_to(mk.pos) < 0.4):
				mine.append(c)
		var pp := G.player.global_position
		if mine.any(func(c: Cowboy) -> bool: return c.under_fire > 0.0 or Cowboy._flat(c.global_position - pp) < radius):
			for c: Cowboy in mine:
				c.roof = false
				c._know(pp)
			mine.clear()


# ------------------------------------------------------------------------------------- generator

static func place(gen: LevelGen) -> Dictionary:
	var spots := []
	for k in 5:
		var r1: int = gen.seg[k][1] - U
		if k == 0:
			r1 = mini(r1, gen.start.y - 2 - U)
		for z0 in range(int(gen.seg[k][0]) + 1, r1 + 1):
			var lo := LevelGen.W
			var hi := 0
			for j in range(z0, z0 + U):
				var c: int = gen.spine.get(j, LevelGen.W / 2)
				lo = mini(lo, c - 1)
				hi = maxi(hi, c + 1)
			for gap in 5:
				spots.append([Rect2i(lo - gap - AP - RD, z0, AP + RD, U), 3, k])
				spots.append([Rect2i(hi + gap + 1, z0, AP + RD, U), 2, k])
	for i in range(spots.size() - 1, 0, -1):
		var j := gen.rng.randi_range(0, i)
		var tmp: Array = spots[i]
		spots[i] = spots[j]
		spots[j] = tmp
	# as much of it as possible inside the canyon wall; where buildings line every wall, one of them has to go
	for how: Array in [[0.8, false], [0.6, false], [0.7, true], [0.4, false], [0.4, true]]:
		for s: Array in spots:
			if _claim(gen, s[0], s[1], how[0], how[1]):
				return {"rect": s[0], "face": s[1], "sec": s[2], "seed": gen.rng.randi()}
	return {}


## Claims the block if it is off the path, mostly in the rock, with no building in it or right beside it, and the
## 2-wide route survives. Loose props in it, and between the adit and the path, are cleared away; with `demolish`
## small buildings in the way are too (FB._take_down, as the bank does).
static func _claim(gen: LevelGen, r: Rect2i, face: int, rock_min: float, demolish: bool) -> bool:
	var gone := {}      # cells of buildings to take down
	var W := LevelGen.W
	if r.position.x < 1 or r.end.x > W - 1 or r.position.y < 1 or r.end.y > gen.mh - 1:
		return false
	var rock := 0
	for j in range(r.position.y, r.end.y):
		for i in range(r.position.x, r.end.x):
			var c: String = gen.g[j][i]
			if gen.res.has(Vector2i(i, j)) or not (c in [".", "^", "W"] or c in LOOSE or (demolish and c in ["#", "R"])):
				return false
			var d := r.end.x - 1 - i if face == 3 else i - r.position.x
			rock += 1 if c == "^" and d >= AP else 0
	if rock < rock_min * U * RD:
		return false
	for j in range(r.position.y - 1, r.end.y + 1):     # it and the ring round it: nothing built, no other set piece
		for i in range(r.position.x - 1, r.end.x + 1):
			var p := Vector2i(i, j)
			var c: String = gen.g[j][i]
			var edge := i == 0 or j == 0 or i == W - 1 or j == gen.mh - 1
			if edge or gen.gates.has(j) or gone.has(p) or c in [".", "^", "W", "S"] or c in LOOSE:
				continue
			if not (demolish and c in ["#", "R"] and FB._take_down(gen, p, gone)):
				return false
	var changed := {}
	var mid := r.position.y + U / 2
	for j in range(mid - 1, mid + 2):
		var sc: int = gen.spine.get(j, W / 2)
		var way := range(r.end.x, sc - 1) if face == 3 else range(sc + 2, r.position.x)
		for i: int in way:
			var c: String = gen.g[j][i]
			var p := Vector2i(i, j)
			if c in LOOSE:
				changed[p] = "."
			elif not (c in [".", "W"] or gone.has(p) or (demolish and c in ["#", "R"] and FB._take_down(gen, p, gone))):
				return false
	for p: Vector2i in gone:
		changed[p] = "."
	for j in range(r.position.y, r.end.y):
		for i in range(r.position.x, r.end.x):
			changed[Vector2i(i, j)] = CH
	return swap(gen, changed)


## Writes the cells ({Vector2i: char}); puts the old ones back if that cuts the 2-wide route to the tower.
static func swap(gen: LevelGen, cells: Dictionary) -> bool:
	var was := {}
	for p: Vector2i in cells:
		was[p] = gen.g[p.y][p.x]
		_put(gen, p, cells[p])
	if gen._route_ok():
		return true
	for p: Vector2i in was:
		_put(gen, p, was[p])
	return false


static func _put(gen: LevelGen, p: Vector2i, c: String) -> void:
	gen.g[p.y][p.x] = c
	if not gen.walk.is_empty():
		gen.walk[p.y * LevelGen.W + p.x] = 1 if c in LevelGen.WALK else 0


# ------------------------------------------------------------------------------------- building

static func build(lv: Level, data: Dictionary, bx: ChunkBoxes, glow: ChunkBoxes) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.seed)
	var luck := rng      # (who holds the mine is thrown after all of _rock's and _dice's throws)
	var fr := FB.frame(data)
	var r: Rect2i = data.rect
	lv.floor_cells = lv.floor_cells.filter(func(c: Vector2i) -> bool: return not r.has_point(c))
	var anchor := Node3D.new()
	anchor.name = "Mine"
	anchor.position = fr.c
	lv.add_child(anchor)
	var s := 1.0 if rng.randf() < 0.5 else -1.0    # the side the spoil heap is on
	_rock(lv, bx, fr, r, rng)
	_dice(rng)
	rng = RandomNumberGenerator.new()     # (looks only)
	rng.seed = hash(int(data.seed))
	_lining(bx, fr, rng)
	_timber(lv, bx, fr, rng)
	_sign(bx, fr, rng)
	_rails(bx, fr, rng)
	_cart(lv, bx, fr, 0.0, AP + 4.55, rng)
	_spoil(lv, bx, fr, s, rng)
	_tools(bx, fr, s)
	# gold-veined rocks in the chamber, and one that came out with the spoil
	for g: Array in [[2.05, 6.5, 0.85, 0.9], [-2.1, 6.55, 0.75, 1.15], [2.15, 3.6, 0.7, 0.6]]:
		_gold_rock(lv, bx, fr, float(g[0]) * s, AP + float(g[1]), g[2], g[3], rng)
	_gold_rock(lv, bx, fr, s * 1.75, 0.55, 0.4, 0.35, rng)
	# lanterns: on the portal, in the tunnel, on the chamber's beam
	_lantern(lv, bx, glow, fr, -1.0 * s, 2.0, AP - 0.32, 0.8, 4.0)
	_lantern(lv, bx, glow, fr, 0.72 * s, 2.02, AP + 1.95, 0.9, 4.0)
	_lantern(lv, bx, glow, fr, 0.75, 2.45, AP + 4.95, 1.3, 5.5)
	_lantern(lv, bx, glow, fr, -1.1, 2.45, AP + 4.95, 0.7, 4.5)
	# crates beside the yard's sentry (real ones, in the map's crate stacks)
	crate(lv, _cell(fr, -3.0 * s, AP - 0.5), 2)
	crate(lv, _cell(fr, -3.0 * s, AP - 1.5), 1)
	var barrels := []
	for b: Vector2 in [Vector2(1.6 * s, AP + 6.05), Vector2(-1.95 * s, AP - 0.5)]:
		var br := Barrel.new()
		br.explosive = true
		br.position = FB._p(fr, b.x, 0.46, b.y)
		lv.add_child(br)
		barrels.append(br)
	# the drink at the back. (In a holder: a Jug remembers its height when it enters the tree, so the holder
	# is what may be lifted with the ground.)
	var hold := Node3D.new()
	hold.position = FB._p(fr, -1.45 * s, 0, AP + 6.35)
	lv.add_child(hold)
	var jug := Jug.new()
	jug.position.y = 0.6
	hold.add_child(jug)
	# outlaws: two at the back shooting down the tunnel over the cart, a sentry in the yard, then maybe one in
	# the corner beside the tunnel's end and one more in the yard
	var out := Posts.new()
	out.radius = HOLD_R
	lv.add_child(out)
	var n := luck.randi_range(3, 5)
	var posts := [[0.62 * s, AP + 6.2, "gunslinger", false], [-0.62 * s, AP + 6.4, "rifleman", false], [-1.75 * s, 1.2, "gunslinger", true],
		[-1.85 * s, AP + 3.75, "brute" if luck.randf() < 0.4 else "gunslinger", false], [0.75 * s, 2.3, "rifleman" if luck.randf() < 0.5 else "gunslinger", true]]
	for i in n:
		var e: Array = posts[i]
		var pos := FB._p(fr, e[0], 0, e[1])
		var mk := {"pos": pos, "type": e[2], "sec": Level.section_of_row(pos.z), "roof": true, "feat": "mine"}
		lv.markers.append(mk)
		if e[3]:
			out.spots.append(mk)
	data["outlaws"] = n
	data["yard"] = FB._p(fr, 0, 0, 0.4)
	data["mouth"] = FB._p(fr, 0, 0, AP)
	data["tunnel_end"] = FB._p(fr, 0, 0, AP + TUN)
	data["chamber"] = FB._p(fr, 1.05 * s, 0, AP + 4.6)
	data["jug"] = hold.position
	data["barrels"] = barrels


static func _cell(fr: Dictionary, u: float, d: float) -> Vector2i:
	var p := FB._p(fr, u, 0, d)
	return Vector2i(floori(p.x), floori(p.z))


## A stack of n breakable crates on a cell, like the map's "1" and "2".
static func crate(lv: Level, cell: Vector2i, n: int) -> void:
	var st := []
	for y in n:
		var b := Breakable.new()
		b.setup("crate", cell, y)
		lv.add_child(b)
		st.append(b)
	lv.stacks[cell] = st
	lv.heights[cell] = float(n)


## The throws the first version of the mine made for its looks. The outlaws are thrown after them, so they have to be
## made: without them every mine on every map would be held by other men.
static func _dice(rng: RandomNumberGenerator) -> void:
	var throws := func(n: int) -> void:
		for k in n:
			rng.randf_range(0.0, 1.0)
	throws.call(6 + 429 + 55 + 1)       # hewn rock, lining, timber, sign
	rng.randf()
	var d := 0.45                       # sleepers
	while d < AP + 5.5:
		throws.call(2)
		d += 0.52
	for k in 26:                        # ore
		throws.call(3 if k % 6 else 2)
		for q in 3:
			rng.randf()
	for k in 64:                        # spoil
		throws.call(1)
		for q in 3:
			rng.randf()
	for k in 90:
		rng.randf()
		throws.call(1)
		for q in 4:
			rng.randf()
	for g in 4:                         # rocks with gold
		rng.randf()
		for k in 5:
			throws.call(3)
			rng.randf()


## The rock over and round the mine, and the collision (and occluders) of it.
static func _rock(lv: Level, bx: ChunkBoxes, fr: Dictionary, r: Rect2i, rng: RandomNumberGenerator) -> void:
	for b in RD:
		for a in range(-3, 4):
			var cell := _cell(fr, a, AP + b + 0.5)
			var hollow := (b < TUN and absi(a) <= 1) or (b >= TUN and b < RD - 1 and absi(a) <= 2)
			if hollow and b > 0:
				rng.randf_range(0.0, 1.0)
			rng.randf_range(0.0, 1.0)
			if hollow:
				continue
			lv.heights[cell] = 6.0
			var away := Vector3.ZERO     # from open ground into the rock
			for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var c := cell + o
				var open := b == 0 and Vector3(o.x, 0, o.y).dot(fr.n) > 0.5 if r.has_point(c) else not lv.is_rock(c.x, c.y)
				if open:
					away -= Vector3(o.x, 0, o.y)
			if away == Vector3.ZERO:
				continue
			# (more of the first version's throws, see _dice)
			for k in 4:
				rng.randf_range(0.0, 1.0)
			rng.randf()
			rng.randf_range(0.0, 1.0)
			if rng.randf() < 0.75:
				for k in 4:
					rng.randf_range(0.0, 1.0)
				rng.randf()
				rng.randf_range(0.0, 1.0)
	_mountain(lv, bx, fr, r)
	var side := U / 2.0
	for sg: float in [-1.0, 1.0]:
		_mass(lv, fr, sg * (TW + side) / 2.0, side - TW, 0.0, 6.0, AP, AP + TUN, true)
		_mass(lv, fr, sg * (CW + side) / 2.0, side - CW, 0.0, 6.0, AP + TUN, AP + RD - 1, true)
	_mass(lv, fr, 0.0, side * 2.0, 0.0, 6.0, AP + RD - 1, AP + RD, true)
	_mass(lv, fr, 0.0, TW * 2.0, 2.72, 6.0, AP, AP + TUN, false)
	_mass(lv, fr, 0.0, CW * 2.0, 3.3, 6.0, AP + TUN, AP + RD - 1, false)


## A triangle seen from the side `out` points to (none: a, b, c already go round clockwise); na..: how its corners' normals bend.
static func _tri(s: Rocks.Soup, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, out: Vector3, na := Vector3.ZERO, nb := Vector3.ZERO, nc := Vector3.ZERO) -> void:
	var f := (c - a).cross(b - a)
	if f.length_squared() < 0.0000004:
		return
	if f.dot(out) < 0.0:
		s.tri(a, c, b, ca, cc, cb, na, nc, nb)
	else:
		s.tri(a, b, c, ca, cb, cc, na, nb, nc)


## One column of the canyon's layers (Rocks._column, with the same noise, so the layers run on into its walls).
## shut: held flat up to this height, where timber stands against it. cut: nothing under this height.
static func _layers(lv: Level, n1: FastNoiseLite, n2: FastNoiseLite, at: Vector2, out: Vector2, shut: float, cut: float, ground: float) -> Array:
	var h0 := hash(Vector3i(roundi(at.x * 2.0), roundi(at.y * 2.0), lv.map_seed))
	var k := maxf(6.15, 6.2 + (n2.get_noise_2d(at.x, at.y) + 0.5) * 1.5 + (h0 & 255) * 0.0014) / 6.6
	var bay := smoothstep(0.0, 0.45, n1.get_noise_2d(at.x * 1.7, at.y * 1.7)) * 0.2
	var pts := PackedVector3Array()
	var cs := PackedColorArray()
	var last := Rocks.PROFILE.size() - 1
	var was := -1
	var wob := 0.0
	var shift := 0.0
	var soft := 0.0
	for n in last + 1:
		var q: Array = Rocks.PROFILE[n]
		var layer: int = q[3]
		if layer != was:
			was = layer
			wob = n1.get_noise_3d(at.x * 1.2, layer * 9.0, at.y * 1.2)
			shift = n1.get_noise_2d(at.x * 0.8 + 40.0 * layer, at.y * 0.8) * 0.5
			soft = clampf(0.5 - wob * 2.4, 0.0, 1.0) if layer == 2 or layer == 4 else 0.0
		var r := hash(h0 + n * 7919)
		var up := clampf(float(q[0]) / 3.0, 0.0, 1.0)
		var o: float = float(q[1]) * (1.0 - soft * 0.75) + wob * 0.16 + ((r & 255) / 255.0 - 0.5) * 0.1 - bay * (0.35 + 0.65 * up)
		o = clampf(o, -(0.44 if up >= 1.0 else 0.32), 0.1)
		var y: float = float(q[0]) * k + (shift if n > 1 and n < last else 0.0)
		if y < shut:
			o = 0.02
		if y < cut:
			o = 0.02
			y = cut
		var p := at + Vector2(-out.y, out.x) * ((r >> 8 & 255) / 255.0 - 0.5) * 0.1 + out * o
		pts.append(Vector3(p.x, ground + y, p.y))
		var c: Color = Rocks.LAYERS[layer]
		var br: float = lerpf(float(q[2]), 0.95, soft * 0.7) * (1.0 + wob * 0.12 + ((r >> 16 & 255) / 255.0 - 0.5) * 0.07)
		cs.append(Color(c.r * br, c.g * br, c.b * br))
	return [pts, cs]


## The outside of the rock: walls in the canyon's layers where the block meets open ground, ledges on top. Where it
## meets the canyon's own rock the top runs on into it.
static func _mountain(lv: Level, bx: ChunkBoxes, fr: Dictionary, r: Rect2i) -> void:
	var n1 := FastNoiseLite.new()
	n1.seed = lv.map_seed * 31 + 5
	n1.frequency = 0.16
	n1.fractal_octaves = 2
	var n2 := FastNoiseLite.new()
	n2.seed = lv.map_seed * 17 + 9
	n2.frequency = 0.075
	n2.fractal_octaves = 1
	var s := Rocks.Soup.new()
	var A := U * 2       # half metres along the front and into the rock
	var B := RD * 2
	var flat := func(v: Vector3) -> Vector2: return Vector2(v.x, v.z)
	var t: Vector2 = flat.call(fr.t)
	var n: Vector2 = flat.call(fr.n)
	var open := func(i: int, j: int) -> bool:      # is the cell outside the block, reached from half-metre square (i, j), open?
		if j < 0:
			return true
		var c := _cell(fr, (i + 0.5) * 0.5 - U / 2.0, AP + (j + 0.5) * 0.5)
		return not r.has_point(c) and not lv.is_rock(c.x, c.y)
	var place_ := func(i: int, j: int) -> Vector2:
		var u := i * 0.5 - U / 2.0
		if j == 0 and absf(absf(u) - 1.0) < 0.01:
			u = signf(u) * 1.25                     # (the edges of the adit)
		elif j == 0 and absf(absf(u) - 1.5) < 0.01:
			u = signf(u) * 1.7
		return flat.call(FB._p(fr, u, 0.0, AP + j * 0.5))
	var tops := {}
	var topc := {}
	var cols := {}
	for j in B + 1:
		for i in A + 1:
			var key := Vector2i(i, j)
			var at: Vector2 = place_.call(i, j)
			var edge := mini(mini(i, A - i), mini(j, B - j))
			var h := hash(Vector3i(roundi(at.x * 2.0), roundi(at.y * 2.0), lv.map_seed))
			var jag := (h & 255) / 255.0
			var base := 6.35 + (n2.get_noise_2d(at.x, at.y) + 0.5) * 1.5
			if edge == 0:
				var out := Vector2.ZERO
				var into := Vector2.ZERO       # towards rock that is not ours
				if j == 0:
					out += n
				if j == B:
					if open.call(mini(i, A - 1), B) or open.call(maxi(i - 1, 0), B):
						out -= n
					else:
						into -= n
				if i == 0 or i == A:
					var sd := -t if i == 0 else t
					if open.call(-1 if i == 0 else A, mini(j, B - 1)) or open.call(-1 if i == 0 else A, maxi(j - 1, 0)):
						out += sd
					else:
						into += sd
				if out != Vector2.ZERO:
					out = out.normalized()
					var u := absf(i * 0.5 - U / 2.0)
					var edge_of_adit := j == 0 and absf(u - 1.0) < 0.01
					cols[key] = _layers(lv, n1, n2, at + into * 0.35, out, 3.1 if edge_of_adit else 0.0, 2.8 if j == 0 and u < 0.9 else -9.0, bx.lift)
					if edge_of_adit:
						cols[Vector2i(-i, -1)] = _layers(lv, n1, n2, at, out, 3.1, 2.8, bx.lift)
					cols[key].append(Vector3(out.x, 0, out.y) * 0.35)
					var pts: PackedVector3Array = cols[key][0]
					tops[key] = pts[pts.size() - 1]
					topc[key] = cols[key][1][pts.size() - 1]
					continue
				at += into * 0.4
				tops[key] = Vector3(at.x, bx.lift + base - 0.25, at.y)
				topc[key] = Rocks.LAYERS[3]
				continue
			var y := base + jag * 0.3
			if edge >= 2:
				var big := clampf(n2.get_noise_2d(at.x * 1.3 + 70.0, at.y * 1.3) * 1.5 + 0.5, 0.0, 1.0)
				y = base + 0.9 + snappedf(big * 2.4, 0.8) + jag * 0.25
				if edge >= 4:
					y += 0.35 + snappedf(big * 1.6, 0.8)
			tops[key] = Vector3(at.x + (h >> 8 & 255) * 0.00094 - 0.12, bx.lift + y, at.y + (h >> 16 & 255) * 0.00094 - 0.12)
			topc[key] = Boxes.dark(Rocks.LAYERS[3 if edge < 4 else 5], (1.02 if edge in [2, 3] else 1.1) * (0.94 + jag * 0.12))
	for j in B:
		for i in A:
			var a := Vector2i(i, j)
			var b := Vector2i(i + 1, j)
			var c := Vector2i(i + 1, j + 1)
			var d := Vector2i(i, j + 1)
			for e: Array in ([[a, b, c], [a, c, d]] if (i + j) % 2 else [[a, b, d], [b, c, d]]):
				var f: Vector3 = ((tops[e[2]] - tops[e[0]]) as Vector3).cross(tops[e[1]] - tops[e[0]]).normalized()
				var k := smoothstep(0.55, 0.95, absf(f.y)) * 0.6
				_tri(s, tops[e[0]], tops[e[1]], tops[e[2]], (topc[e[0]] as Color).lerp(Rocks.DUST, k), (topc[e[1]] as Color).lerp(Rocks.DUST, k), (topc[e[2]] as Color).lerp(Rocks.DUST, k), Vector3.UP)
	var wall := func(ka: Vector2i, kb: Vector2i, out: Vector2) -> void:
		var ca: Array = cols[ka]
		var cb: Array = cols[kb]
		var pa: PackedVector3Array = ca[0]
		var pb: PackedVector3Array = cb[0]
		var na: Vector3 = ca[2] if ca.size() > 2 else Vector3(out.x, 0, out.y) * 0.35
		var nb: Vector3 = cb[2] if cb.size() > 2 else Vector3(out.x, 0, out.y) * 0.35
		var along: Vector2 = (place_.call(kb.x, kb.y) if kb.y >= 0 else place_.call(-kb.x, 0)) - (place_.call(ka.x, ka.y) if ka.y >= 0 else place_.call(-ka.x, 0))
		var turned := Vector3(along.x, 0, along.y).cross(Vector3.UP).dot(Vector3(out.x, 0, out.y)) < 0.0     # (some ledges face up or down: only the way round tells which side is out)
		for m in pa.size() - 1:
			for e: Array in [[pa[m], pa[m + 1], pb[m], ca[1][m], ca[1][m + 1], cb[1][m], na, na, nb], [pb[m], pa[m + 1], pb[m + 1], cb[1][m], ca[1][m + 1], cb[1][m + 1], nb, na, nb]]:
				if turned:
					_tri(s, e[0], e[2], e[1], e[3], e[5], e[4], Vector3.ZERO, e[6], e[8], e[7])
				else:
					_tri(s, e[0], e[1], e[2], e[3], e[4], e[5], Vector3.ZERO, e[6], e[7], e[8])
	for i in A:
		var over := absf((i + 0.5) * 0.5 - U / 2.0) < 1.0       # over the adit
		var ka := Vector2i(i, 0)
		var kb := Vector2i(i + 1, 0)
		if over and cols.has(Vector2i(-i, -1)):
			ka = Vector2i(-i, -1)
		if over and cols.has(Vector2i(-i - 1, -1)):
			kb = Vector2i(-i - 1, -1)
		wall.call(ka, kb, n)
		if open.call(i, B):
			wall.call(Vector2i(i, B), Vector2i(i + 1, B), -n)
	for j in B:
		if open.call(-1, j):
			wall.call(Vector2i(0, j), Vector2i(0, j + 1), -t)
		if open.call(A, j):
			wall.call(Vector2i(A, j), Vector2i(A, j + 1), t)
	s.put(bx._tile(FB._p(fr, 0, 0, AP + RD / 2.0)), Boxes.ROCK)
	# rubble along the foot of the front, as everywhere in the canyon
	var g := RandomNumberGenerator.new()
	g.seed = hash(fr.c)
	for k in 14:
		var u := (1.0 if k % 2 else -1.0) * g.randf_range(1.75, 3.4)
		var q := g.randf_range(0.12, 0.3)
		_stone(bx, FB._p(fr, u, q * 0.35, AP + 0.12 - g.randf() * 0.16), Vector3(q, q * 0.8, q), Boxes.dark(Rocks.LAYERS[g.randi() % 4], g.randf_range(0.88, 1.03)), g)


## A chipped stone at a point of the level.
static func _stone(bx: ChunkBoxes, at: Vector3, r: Vector3, col: Color, g: RandomNumberGenerator, m := Boxes.STONE) -> Rocks.Soup:
	var s := Rocks.Soup.new()
	Rocks.stone(s, at + Vector3.UP * bx.lift, r, col, g)
	s.put(bx._tile(at), m)
	return s

static func _mass(lv: Level, fr: Dictionary, u: float, su: float, y0: float, y1: float, d0: float, d1: float, solid: bool) -> void:
	var pos := FB._p(fr, u, (y0 + y1) / 2.0, (d0 + d1) / 2.0)
	var size := FB._size(fr, su, y1 - y0, d1 - d0)
	Houses._col_box(lv, pos, size)
	if solid and su >= 1.0:
		var k := 0.4 if absf(u) > 0.1 and su > 1.5 else 0.0     # (the visible rock starts a little further out than TW)
		lv.occluder(FB._p(fr, u + signf(u) * k / 2.0, 3.0, (d0 + d1) / 2.0), FB._size(fr, su - k, 6.0, d1 - d0))


## Turned box in the frame: local x along u, y up, z out towards the road; e: euler angles.
static func _tilt(bx: Boxes, fr: Dictionary, u: float, y: float, d: float, size: Vector3, e: Vector3, col: Color, m := 0) -> void:
	var b := Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3) * Basis.from_euler(e)
	bx.add_xf(Transform3D(b * Basis.from_scale(size), FB._p(fr, u, y, d)), col, m)


## The hewn insides of the tunnel and the chamber, veins of gold in the chamber's walls, stones along their feet, and a
## floor of trodden earth.
static func _lining(bx: ChunkBoxes, fr: Dictionary, rng: RandomNumberGenerator) -> void:
	var s := Rocks.Soup.new()
	var d0 := float(AP + TUN)
	var d1 := float(AP + RD - 1)
	var up := bx.lift
	var tone := func(y: float) -> Color:      # the canyon's layers, but out of the sun
		var band: Color = Rocks.LAYERS[[0, 1, 2, 3, 2][clampi(int(y / 0.72), 0, 4)]]
		return Boxes.dark(DARK.lerp(Color(band.r * 0.5, band.g * 0.52, band.b * 0.56), 0.5), rng.randf_range(0.82, 1.14))
	# the tunnel: rings of points, up one side, over and down the other
	var before := []
	for k in 8:
		var ring := []
		var d := AP - 0.06 + k * (TUN + 0.1) / 7.0
		for q: Vector2 in [Vector2(-1, 0), Vector2(-1, 0.7), Vector2(-1, 1.4), Vector2(-1, 2.1), Vector2(-1, 2.76), Vector2(-0.5, 2.8), Vector2(0, 2.8), Vector2(0.5, 2.8), Vector2(1, 2.76), Vector2(1, 2.1), Vector2(1, 1.4), Vector2(1, 0.7), Vector2(1, 0)]:
			var out := 0.11 if k == 0 else rng.randf_range(0.0, 0.1)
			var y := q.y + (0.0 if k == 0 or q.y == 0.0 else rng.randf_range(-0.03, 0.07) if q.y > 2.5 else rng.randf_range(-0.16, 0.16))
			var p := FB._p(fr, signf(q.x) * (TW + out) if absf(q.x) == 1.0 else q.x * TW, y - (0.04 if q.y == 0.0 else 0.0) + up, d + (0.0 if k in [0, 7] else rng.randf_range(-0.1, 0.1)))
			ring.append([p, tone.call(q.y)])
		if k > 0:
			for m in ring.size() - 1:
				var mid: Vector3 = FB._p(fr, 0, 1.4 + up, d) - (ring[m][0] + ring[m + 1][0]) / 2.0
				_tri(s, before[m][0], ring[m][0], ring[m + 1][0], before[m][1], ring[m][1], ring[m + 1][1], mid)
				_tri(s, before[m][0], ring[m + 1][0], before[m + 1][0], before[m][1], ring[m + 1][1], before[m + 1][1], mid)
		before = ring
	# the chamber: columns of points round it, from one side of the tunnel's end to the other
	var line := []         # [u, d, inwards]
	for u: float in [TW, 1.6, 2.1]:
		line.append([u, d0, Vector2(0, 1)])
	line.append([CW - 0.12, d0 + 0.12, Vector2(-1, 1)])
	for k in 7:
		line.append([CW, d0 + 0.5 + k * 0.5, Vector2(-1, 0)])
	line.append([CW - 0.14, d1 - 0.14, Vector2(-1, -1)])
	for k in 9:
		line.append([2.0 - k * 0.5, d1, Vector2(0, -1)])
	for k in range(10, -1, -1):
		line.append([-float(line[k][0]), line[k][1], Vector2(-(line[k][2] as Vector2).x, (line[k][2] as Vector2).y)])
	var levels := [-0.04, 0.45, 0.95, 1.5, 2.0, 2.55, 3.05, 3.62]
	var grid := []
	for e: Array in line:
		var col := []
		var to: Vector2 = (e[2] as Vector2).normalized()
		for n in levels.size():
			var o := rng.randf_range(-0.03, 0.12) + (0.02 if n % 2 else -0.02)
			var y: float = levels[n] + (0.0 if n in [0, 7] else rng.randf_range(-0.15, 0.15))
			var first: bool = absf(absf(e[0]) - TW) < 0.01 and e[1] == d0
			var p := FB._p(fr, float(e[0]) + to.x * o, y + up, float(e[1]) + to.y * (0.03 if first else o))
			col.append([p, tone.call(levels[n])])
		grid.append(col)
	var mid := FB._p(fr, 0, 1.6 + up, (d0 + d1) / 2.0)
	for k in grid.size() - 1:
		for n in levels.size() - 1:
			var a: Array = grid[k][n]
			var b: Array = grid[k + 1][n]
			var c: Array = grid[k + 1][n + 1]
			var d: Array = grid[k][n + 1]
			var to: Vector3 = mid - (a[0] + c[0]) / 2.0
			if (k + n) % 2:
				_tri(s, a[0], b[0], c[0], a[1], b[1], c[1], to)
				_tri(s, a[0], c[0], d[0], a[1], c[1], d[1], to)
			else:
				_tri(s, a[0], b[0], d[0], a[1], b[1], d[1], to)
				_tri(s, b[0], c[0], d[0], b[1], c[1], d[1], to)
	# over the tunnel's end, and the ceiling
	var row := []
	for k in 6:
		var u := -1.3 + k * 0.52
		row.append([FB._p(fr, u, 2.72 + up, d0 + 0.03), FB._p(fr, u + rng.randf_range(-0.1, 0.1), 3.1 + up, d0 + rng.randf_range(0.02, 0.1)), FB._p(fr, u, 3.62 + up, d0 + 0.02)])
	for k in 5:
		for n in 2:
			var c0: Color = tone.call(3.0)
			var c1: Color = tone.call(3.0)
			_tri(s, row[k][n], row[k + 1][n], row[k + 1][n + 1], c0, c1, c0, -(fr.n as Vector3))
			_tri(s, row[k][n], row[k + 1][n + 1], row[k][n + 1], c0, c0, c1, -(fr.n as Vector3))
	var roof := {}
	for j in 9:
		for i in 11:
			roof[Vector2i(i, j)] = [FB._p(fr, (i - 5) * 0.53 + rng.randf_range(-0.12, 0.12), 3.31 + rng.randf_range(0.0, 0.24) + up, d0 - 0.05 + j * 0.52 + rng.randf_range(-0.12, 0.12)), tone.call(rng.randf_range(0.0, 3.5))]
	for j in 8:
		for i in 10:
			var q := [roof[Vector2i(i, j)], roof[Vector2i(i + 1, j)], roof[Vector2i(i + 1, j + 1)], roof[Vector2i(i, j + 1)]]
			_tri(s, q[0][0], q[1][0], q[2][0], q[0][1], q[1][1], q[2][1], Vector3.DOWN)
			_tri(s, q[0][0], q[2][0], q[3][0], q[0][1], q[2][1], q[3][1], Vector3.DOWN)
	s.put(bx._tile(FB._p(fr, 0, 0, d0)), Boxes.ROCK)
	# veins: quartz with gold in it, where slanting sheets of it cut the walls
	for v: Array in [[-CW, d0 + 1.2, 1.75, 1.3, 0.35], [-CW, d0 + 2.6, 1.0, 0.8, -0.5], [-0.9, d1, 1.8, 1.2, 0.4], [1.3, d1, 1.2, 0.9, -0.3], [CW, d0 + 2.9, 1.9, 1.1, -0.4], [CW, d0 + 0.9, 1.0, 1.0, 0.3]]:
		var c := FB._p(fr, v[0], v[2], v[1])
		var along: Vector3 = fr.t if absf(v[0]) < CW else fr.n
		var main: float = v[4] + rng.randf_range(-0.12, 0.12)
		var n0 := (Vector3.UP * cos(main) - along * sin(main)).normalized()
		var run := (along * cos(main) + Vector3.UP * sin(main)).normalized()
		for k in 3:       # the main one and two thinner ones that fork off it, one up and one down
			var a := main + [0.0, 0.6, -0.5][k] as float
			_vein(bx, s, c + run * [0.0, 0.15, -0.3][k] * float(v[3]), (Vector3.UP * cos(a) - along * sin(a)).normalized(), float(v[3]) * [1.0, 0.5, 0.42][k], [0.026, 0.015, 0.013][k], k == 0, n0 * [0.0, 1.0, -1.0][k])
	# fallen stones along the foot of the walls
	for k in 22:
		var sg := 1.0 if k % 2 == 0 else -1.0
		var z := rng.randf_range(0.0, 0.26)
		var p := Vector2(sg * (CW - z), rng.randf_range(d0 + 0.3, d1 - 0.2)) if k < 14 else Vector2(sg * rng.randf_range(0.2, 2.3), d1 - z)
		var q := rng.randf_range(0.06, 0.18)
		_stone(bx, FB._p(fr, p.x, q * 0.4, p.y), Vector3(q, q * 0.8, q * 1.1), Boxes.dark(DARK, rng.randf_range(0.95, 1.3)), rng)
	bx.sharp = true
	FB._box(bx, fr, 0, 0.008, AP + TUN / 2.0, TW * 2 + 0.3, 0.016, TUN, EARTH, Boxes.SAND)
	FB._box(bx, fr, 0, 0.012, (d0 + d1) / 2.0, CW * 2 + 0.24, 0.024, d1 - d0 + 0.24, EARTH, Boxes.SAND)
	bx.sharp = false
	var dirt := Rocks.Soup.new()       # trodden and spilt along the rails, out in the yard: low patches running out to nothing
	for k in 12:
		var c := FB._p(fr, rng.randf_range(-0.55, 0.55), 0.028 + k * 0.0015 + up, rng.randf_range(0.5, AP - 0.4))
		var q := rng.randf_range(0.25, 0.5)
		var col := Boxes.dark(Level.SAND, rng.randf_range(0.8, 0.9))
		var last := Vector3.ZERO
		var a0 := rng.randf() * TAU
		var rim := []
		for m in 9:
			rim.append(c + Vector3(cos(a0 + m * TAU / 9.0) * q * rng.randf_range(0.8, 1.2), -0.055, sin(a0 + m * TAU / 9.0) * q * rng.randf_range(0.6, 1.0)))
		for m in 9:
			_tri(dirt, c, rim[m], rim[(m + 1) % 9], col, col, col, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP)
	dirt.put(bx._tile(FB._p(fr, 0, 0, 1.5)), Boxes.SAND)


## Gold where the sheet through `at` with normal n cuts the faces of s, no further than `far` from there and thinning
## towards its ends; `quartz`: in a broader seam of pale stone; side: only what lies that way from `at`.
static func _vein(bx: ChunkBoxes, s: Rocks.Soup, at: Vector3, n: Vector3, far: float, thick: float, quartz: bool, side := Vector3.ZERO) -> void:
	var up := Vector3.UP * bx.lift
	for k in range(0, s.P.size(), 3):
		if s.P[k].distance_to(at + up) > far + 1.2:
			continue
		var hit := PackedVector3Array()
		for m in 3:
			var a := s.P[k + m] - up
			var b := s.P[k + (m + 1) % 3] - up
			var da := n.dot(a - at)
			var db := n.dot(b - at)
			if da * db < 0.0:
				hit.append(a.lerp(b, da / (da - db)))
		if hit.size() < 2 or hit[0].distance_to(hit[1]) < 0.015 or side.dot((hit[0] + hit[1]) / 2.0 - at) < 0.0:
			continue
		var r := [0.0, 0.0]
		for m in 2:
			r[m] = 1.0 - hit[m].distance_to(at) / far
		if maxf(r[0], r[1]) <= 0.0:
			continue
		if r[0] < 0.0:
			hit[0] = hit[0].lerp(hit[1], r[0] / (r[0] - r[1]))
		elif r[1] < 0.0:
			hit[1] = hit[1].lerp(hit[0], r[1] / (r[1] - r[0]))
		var f := (s.P[k + 2] - s.P[k]).cross(s.P[k + 1] - s.P[k]).normalized()
		var r0 := thick * (0.25 + 0.75 * sqrt(maxf(r[0], 0.0)))
		var r1 := thick * (0.25 + 0.75 * sqrt(maxf(r[1], 0.0)))
		if quartz:
			Houses._bar(bx, hit[0] - f * r0 * 1.5, hit[1] - f * r1 * 1.5, r0 * 2.1, r1 * 2.1, Boxes.jit(QUARTZ, 0.05), Boxes.STONE, 7, 3)
		Houses._bar(bx, hit[0] - f * r0 * 0.3, hit[1] - f * r1 * 0.3, r0, r1, Boxes.jit(ORE, 0.05), Boxes.BRASS, 5, 3)


## A log between two points of the frame (u, y, d), its sawn ends paler.
static func _log(bx: Boxes, fr: Dictionary, a: Vector3, b: Vector3, r0: float, r1: float, col: Color, caps := 3, sides := 10) -> void:
	Houses._bar(bx, FB._p(fr, a.x, a.y, a.z), FB._p(fr, b.x, b.y, b.z), r0, r1, col, Boxes.OLDWOOD, sides, caps, Boxes.dark(col, 1.35))


## The portal, three sets of posts and caps in the tunnel with poles over them, two props under a beam in the chamber:
## all of it round timber, notched together and pinned with iron.
static func _timber(lv: Level, bx: Boxes, fr: Dictionary, rng: RandomNumberGenerator) -> void:
	var w := func(k: float) -> float: return rng.randf_range(-k, k)
	for sg: float in [-1.0, 1.0]:
		_log(bx, fr, Vector3(sg * 1.29, -0.05, AP - 0.14), Vector3(sg * 1.25, 2.6, AP - 0.15), 0.165, 0.145, Boxes.jit(OLD, 0.05), 0, 12)
		Houses._col_box(lv, FB._p(fr, sg * 1.27, 1.3, AP - 0.14), FB._size(fr, 0.3, 2.6, 0.3))
		# a raking shore against each post, and a knee under the lintel
		_log(bx, fr, Vector3(sg * 1.96, -0.04, AP - 0.17), Vector3(sg * 1.33, 1.78, AP - 0.16), 0.085, 0.07, Boxes.jit(TIMBER, 0.06), 0, 9)
		_log(bx, fr, Vector3(sg * 1.27, 2.1, AP - 0.13), Vector3(sg * 0.78, 2.62, AP - 0.13), 0.066, 0.06, Boxes.jit(TIMBER, 0.06), 0, 9)
		# iron straps from post to lintel, their nails
		for y: float in [2.34, 2.7]:
			_nail(bx, fr, sg * 1.26, y + 0.02, AP - 0.345 if y > 2.5 else AP - 0.305)
		bx.sharp = true
		_tilt(bx, fr, sg * 1.26, 2.5, AP - 0.318, Vector3(0.07, 0.5, 0.014), Vector3(0.055, 0, 0), RUST, Boxes.METAL)
		bx.sharp = false
	_log(bx, fr, Vector3(-1.68, 2.7, AP - 0.16), Vector3(1.66, 2.74, AP - 0.16), 0.175, 0.155, Boxes.jit(OLD, 0.05), 3, 12)
	for q: Array in [[-0.5, 0.9], [0.42, 1.9], [0.95, 0.4]]:         # where its branches were cut off
		_log(bx, fr, Vector3(q[0], 2.72 + 0.12 * cos(q[1]), AP - 0.16 - 0.12 * sin(q[1])), Vector3(q[0] + 0.03, 2.72 + 0.2 * cos(q[1]), AP - 0.16 - 0.2 * sin(q[1])), 0.04, 0.032, OLD, 2, 7)
	Houses._col_box(lv, FB._p(fr, 0, 2.74, AP - 0.14), FB._size(fr, 3.2, 0.32, 0.34))
	for k in 3:
		var d := AP + 0.85 + k * 0.98
		for sg: float in [-1.0, 1.0]:
			_log(bx, fr, Vector3(sg * 1.075 + w.call(0.01), -0.03, d + w.call(0.02)), Vector3(sg * 1.05 + w.call(0.01), 2.46, d), 0.098, 0.085, Boxes.jit(TIMBER, 0.08), 0, 9)
			Houses._col_box(lv, FB._p(fr, sg * 1.07, 1.25, d), FB._size(fr, 0.17, 2.5, 0.18))
		_log(bx, fr, Vector3(-1.2, 2.5 + w.call(0.012), d), Vector3(1.2, 2.5 + w.call(0.012), d), 0.092, 0.084, Boxes.jit(TIMBER, 0.08), 0, 9)
	for k in 11:     # lagging poles over the caps, one missing
		if k != 7:
			_log(bx, fr, Vector3(-1.0 + k * 0.2 + w.call(0.02), 2.628 + w.call(0.01), AP + 0.06), Vector3(-1.0 + k * 0.2 + w.call(0.03), 2.628 + w.call(0.01), AP + 2.92), 0.05, 0.042, Boxes.jit(OLD, 0.1), 3, 7)
	for sg: float in [-1.0, 1.0]:
		_log(bx, fr, Vector3(sg * 1.96, -0.03, AP + 5.0 + w.call(0.03)), Vector3(sg * 1.94, 3.0, AP + 5.0), 0.115, 0.1, Boxes.jit(TIMBER, 0.06), 0, 10)
		Houses._col_box(lv, FB._p(fr, sg * 1.95, 1.6, AP + 5.0), FB._size(fr, 0.2, 3.2, 0.2))
		_log(bx, fr, Vector3(sg * 1.92, 2.46, AP + 5.0), Vector3(sg * 1.42, 2.98, AP + 5.0), 0.058, 0.052, Boxes.jit(TIMBER, 0.08), 0, 8)
		_log(bx, fr, Vector3(sg * 1.95, 0.0, AP + 5.0), Vector3(sg * 1.95, 0.07, AP + 5.0), 0.19, 0.18, Boxes.dark(TIMBER, 0.8), 2, 10)
	_log(bx, fr, Vector3(-2.4, 3.06, AP + 5.0), Vector3(2.4, 3.1, AP + 5.0), 0.125, 0.11, Boxes.jit(TIMBER, 0.05), 0, 10)


static func _nail(bx: Boxes, fr: Dictionary, u: float, y: float, d: float) -> void:
	FB._rod(bx, fr, Vector3(u, y, d + 0.02), Vector3(u, y, d - 0.012), 0.022, 0.014, Boxes.dark(RUST, 0.8), Boxes.METAL, 7, 2)


## "LAST CHANCE" in worn paint on two bleached boards over the lintel, hung a little crooked.
static func _sign(bx: Boxes, fr: Dictionary, rng: RandomNumberGenerator) -> void:
	var a := rng.randf_range(0.02, 0.05) * (1.0 if rng.randf() < 0.5 else -1.0)
	var base := Transform3D(Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3) * Basis(Vector3.BACK, a), FB._p(fr, 0, 3.24, AP - 0.2))
	var put := func(u: float, y: float, z: float, size: Vector3, col: Color) -> void:
		bx.add_xf(base * Transform3D(Basis.from_scale(size), Vector3(u, y, z)), col, Boxes.OLDWOOD)
	put.call(0.03, 0.127, 0.0, Vector3(2.74, 0.245, 0.045), Boxes.jit(OLD, 0.04))
	put.call(-0.04, -0.127, 0.0, Vector3(2.66, 0.245, 0.045), Boxes.dark(OLD, 0.92))
	for sg: float in [-1.0, 1.0]:
		put.call(sg * 1.16, -0.03, -0.045, Vector3(0.1, 0.74, 0.06), TIMBER)
		for y: float in [-0.127, 0.127]:
			var n := base * Vector3(sg * 1.16, y, 0.02)
			Houses._bar(bx, n, n + (fr.n as Vector3) * 0.016, 0.018, 0.012, RUST, Boxes.METAL, 6, 2)
	var f := {"c": base * Vector3(0, 0, 0.0255), "t": base.basis.x, "n": fr.n}
	Houses._text(bx, f, "LAST CHANCE", 0, 0.0, 0.0, 2.05, 0.31, PAINT)
	for sg: float in [-1.0, 1.0]:           # a worn line at either end
		Houses._text(bx, f, "I", sg * 1.24, 0.0, 0.0, 0.05, 0.31, Boxes.dark(PAINT, 1.3))


## Rails from the yard to the chamber on old sleepers, with a stop at the end.
static func _rails(bx: ChunkBoxes, fr: Dictionary, rng: RandomNumberGenerator) -> void:
	var d := 0.45
	while d < AP + 5.5:       # half logs, flat side up
		var a := rng.randf_range(-0.05, 0.05)
		var u := rng.randf_range(-0.04, 0.04)
		var at := FB._p(fr, u, 0.0, d)
		var x := ((fr.t as Vector3) * cos(a) + (fr.n as Vector3) * sin(a)).normalized()
		var z := x.cross(Vector3.UP)
		Houses._sweep(bx, [[at - x * 0.48, z, Vector3.UP], [at + x * 0.48, z, Vector3.UP]],
			PackedVector2Array([Vector2(-0.085, -0.02), Vector2(0.085, -0.02), Vector2(0.078, 0.035), Vector2(0.05, 0.062), Vector2(-0.05, 0.062), Vector2(-0.078, 0.035), Vector2(-0.085, -0.02)]), Boxes.jit(TIMBER, 0.12), Boxes.OLDWOOD, false, true)
		d += 0.52
	for sg: float in [-1.0, 1.0]:
		for e: Array in [[0.25, 3.0], [3.012, 5.8], [5.812, AP + 5.5]]:
			var kink := rng.randf_range(-0.008, 0.008)
			var run := []
			for k in 3:
				run.append([FB._p(fr, sg * 0.3 + (kink if k == 1 else 0.0), 0, lerpf(e[0], e[1], k / 2.0)), fr.t, Vector3.UP])
			Houses._sweep(bx, run, PackedVector2Array([Vector2(-0.04, 0.056), Vector2(0.04, 0.056), Vector2(0.012, 0.072), Vector2(0.012, 0.096), Vector2(0.022, 0.104), Vector2(0.018, 0.125),
				Vector2(-0.018, 0.125), Vector2(-0.022, 0.104), Vector2(-0.012, 0.096), Vector2(-0.012, 0.072), Vector2(-0.04, 0.056)]), RUST, Boxes.METAL, false, true)
		_log(bx, fr, Vector3(sg * 0.33, -0.04, AP + 5.52), Vector3(sg * 0.33, 0.5, AP + 5.42), 0.07, 0.06, TIMBER, 2, 9)
	_log(bx, fr, Vector3(-0.52, 0.37, AP + 5.35), Vector3(0.52, 0.38, AP + 5.36), 0.075, 0.068, Boxes.jit(TIMBER, 0.05), 3, 9)


## An ore cart on the rails: a flared tub of planks bound in iron on four flanged wheels, heaped with ore. Low cover.
static func _cart(lv: Level, bx: ChunkBoxes, fr: Dictionary, u: float, d: float, rng: RandomNumberGenerator) -> void:
	var M := Boxes.METAL
	var OW := Boxes.OLDWOOD
	var wood := Color(0.4, 0.28, 0.19)
	var o := Transform3D(Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3), FB._p(fr, u, 0, d))
	for z: float in [-0.34, 0.34]:
		T.round_bar(bx, o, Vector3(-0.42, 0.275, z), Vector3(0.42, 0.275, z), 0.028, 0.028, RUST, M, 8)
		for sg: float in [-1.0, 1.0]:
			T.rail_wheel(bx, o, Vector3(sg * 0.3, 0.275, z), sg, 0.15, Boxes.dark(RUST, 1.15))
			T.round_bar(bx, o, Vector3(sg * 0.35, 0.275, z), Vector3(sg * 0.385, 0.275, z), 0.045, 0.035, IRON_C, M, 8, 2)
	for sg: float in [-1.0, 1.0]:
		T.bs(bx, o, Vector3(sg * 0.19, 0.36, 0), Vector3(0.09, 0.11, 1.16), Boxes.dark(wood, 0.75), OW)
		T.b(bx, o, Vector3(0, 0.37, sg * 0.585), Vector3(0.3, 0.12, 0.09), Boxes.dark(wood, 0.7), OW)
		T.hoop(bx, o, Vector3(0, 0.36, sg * 0.635), 0, 0.035, 0.05, 0.016, RUST, M, 8)            # coupling ring
	T.bs(bx, o, Vector3(0, 0.44, 0), Vector3(0.6, 0.05, 0.98), wood, OW)
	var lean := 0.17
	for sg: float in [-1.0, 1.0]:
		var side := o * Transform3D(Basis(Vector3.BACK, -sg * lean), Vector3(sg * 0.335, 0.72, 0))
		var end := o * Transform3D(Basis(Vector3.RIGHT, sg * 0.09), Vector3(0, 0.72, sg * 0.515))
		for k in 3:
			var y := (k - 1) * 0.19
			T.bs(bx, side, Vector3(0, y, 0), Vector3(0.045, 0.182, 1.06), Boxes.jit(wood, 0.09), OW)
			T.bs(bx, end, Vector3(0, y, 0), Vector3(0.64 + y * 0.34, 0.182, 0.045), Boxes.jit(wood, 0.09), OW)
		for z: float in [-0.36, 0.36]:           # straps with rivets
			T.bs(bx, side, Vector3(sg * 0.026, 0, z), Vector3(0.016, 0.585, 0.07), RUST, M)
			for y: float in [-0.21, 0.0, 0.21]:
				T.round_bar(bx, side, Vector3(sg * 0.03, y, z), Vector3(sg * 0.044, y, z), 0.017, 0.01, IRON_C, M, 6, 2)
		for x: float in [-1.0, 1.0]:             # iron round the corners
			T.bar(bx, o, Vector3(x * 0.292, 0.43, sg * 0.5), Vector3(x * 0.392, 1.0, sg * 0.55), 0.075, 0.074, RUST, M)
		T.round_bar(bx, o, Vector3(sg * 0.392, 1.0, -0.56), Vector3(sg * 0.392, 1.0, 0.56), 0.026, 0.026, RUST, M, 8)
		T.round_bar(bx, o, Vector3(-0.4, 1.0, sg * 0.555), Vector3(0.4, 1.0, sg * 0.555), 0.026, 0.026, RUST, M, 8)
	T.bs(bx, o, Vector3(0, 0.88, 0), Vector3(0.66, 0.05, 1.0), Boxes.dark(DARK, 0.7), Boxes.STONE)
	for k in 22:
		var ou := rng.randf_range(-0.24, 0.24)
		var od := rng.randf_range(-0.4, 0.4)
		var hump := 0.12 * (1.0 - absf(od) * 2.0) * (1.0 - absf(ou) * 2.0)
		var q := rng.randf_range(0.08, 0.14)
		if k % 5 == 4:       # nuggets on top
			_stone(bx, o * Vector3(ou, 1.02 + hump, od), Vector3(0.05, 0.04, 0.045), Boxes.jit(ORE, 0.05), rng, Boxes.BRASS)
		else:
			_stone(bx, o * Vector3(ou, 0.93 + hump, od), Vector3(q, q * 0.8, q), Boxes.dark(QUARTZ if k % 3 == 0 else Level.ROCK, rng.randf_range(0.6, 0.85)), rng)
	Houses._col_box(lv, FB._p(fr, u, 0.55, d), FB._size(fr, 0.88, 1.1, 1.18))


const IRON_C := Color(0.25, 0.22, 0.21)


## The heap of broken rock tipped beside the adit: a cone of earth full of stones.
static func _spoil(lv: Level, bx: ChunkBoxes, fr: Dictionary, s: float, rng: RandomNumberGenerator) -> void:
	var c := Vector2(s * 2.45, 1.3)
	var heap := Rocks.Soup.new()
	var N := 14
	var before := []
	for k in 6:
		var ring := []
		var rr: float = [1.12, 0.92, 0.68, 0.42, 0.2, 0.0][k]
		for m in N:
			var a := (m + 0.5 * (k % 2)) * TAU / N
			var q := rr * (1.0 if k in [0, 5] else rng.randf_range(0.9, 1.08))
			var y: float = [-0.08, 0.1, 0.35, 0.6, 0.76, 0.8][k] + (0.0 if k in [0, 5] else rng.randf_range(-0.05, 0.05))
			ring.append([FB._p(fr, clampf(c.x + cos(a) * q, -3.42, 3.42), y + bx.lift, c.y + sin(a) * q), Boxes.dark(SPOIL, rng.randf_range(0.88, 1.08))])
		if k > 0:
			for m in N:
				var n := (m + 1) % N
				var a: Array = before[m]
				var b: Array = before[n]
				var d: Array = ring[m]
				var e: Array = ring[n]
				if k % 2:
					_tri(heap, a[0], b[0], d[0], a[1], b[1], d[1], Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP)
					_tri(heap, b[0], e[0], d[0], b[1], e[1], d[1], Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP)
				else:
					_tri(heap, a[0], b[0], e[0], a[1], b[1], e[1], Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP)
					_tri(heap, a[0], e[0], d[0], a[1], e[1], d[1], Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP)
		before = ring
	heap.put(bx._tile(FB._p(fr, c.x, 0, c.y)), Boxes.SAND)
	for k in 74:      # stones in it, the bigger ones rolled to the bottom (golden angle: evenly spread)
		var rr := sqrt((k + 0.5) / 74.0) * 1.1
		var a := k * 2.399963
		var q := lerpf(0.07, 0.17, rr) * rng.randf_range(0.7, 1.35)
		var y := maxf(0.03, 0.86 * (1.0 - rr / 1.08))
		var col: Color = Rocks.LAYERS[k % 4] if k % 3 else QUARTZ
		_stone(bx, FB._p(fr, clampf(c.x + cos(a) * rr, -3.4, 3.4), y, c.y + sin(a) * rr), Vector3(q, q * 0.78, q * 1.1), Boxes.dark(col, rng.randf_range(0.85, 1.05)), rng)
	var hull := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for k in 8:
		var o := Vector2.from_angle(k * TAU / 8.0)
		pts.append(Vector3(o.x * 0.98, -0.1, o.y * 0.98))
		pts.append(Vector3(o.x * 0.35, 0.86, o.y * 0.35))
	hull.points = pts
	lv._shape(hull, FB._p(fr, c.x, 0, c.y))


## A pickaxe, a shovel and a bucket beside the portal.
static func _tools(bx: Boxes, fr: Dictionary, s: float) -> void:
	var M := Boxes.METAL
	var u := s * 2.2
	# the pickaxe: a head bent like a bow, thinning to its points
	_log(bx, fr, Vector3(u - 0.04, 0.0, AP - 0.42), Vector3(u + 0.02, 1.06, AP - 0.14), 0.024, 0.021, OLD, 3, 8)
	var head := []
	for k in 7:
		var x := (k - 3) / 3.0
		head.append(Vector3(u + 0.015 + x * 0.3, 0.99 - x * x * 0.09, AP - 0.155 - x * x * 0.02))
	for k in 6:
		var r0 := lerpf(0.032, 0.008, absf(k - 3) / 3.0)
		var r1 := lerpf(0.032, 0.008, absf(k - 2) / 3.0)
		FB._rod(bx, fr, head[k], head[k + 1], r0, r1, RUST, M, 6, 3 if k in [0, 5] else 0)
	FB._rod(bx, fr, Vector3(u + 0.012, 0.945, AP - 0.17), Vector3(u + 0.018, 1.03, AP - 0.146), 0.036, 0.034, RUST, M, 8)
	# the shovel: a pointed blade on a socket, a cross grip
	var v := u + s * 0.42
	_log(bx, fr, Vector3(v, 0.34, AP - 0.4), Vector3(v + 0.05, 1.2, AP - 0.16), 0.019, 0.018, OLD, 3, 8)
	_log(bx, fr, Vector3(v - 0.03, 1.2, AP - 0.16), Vector3(v + 0.13, 1.2, AP - 0.16), 0.018, 0.018, OLD, 3, 8)
	FB._rod(bx, fr, Vector3(v - 0.008, 0.26, AP - 0.425), Vector3(v + 0.008, 0.46, AP - 0.368), 0.026, 0.022, RUST, M, 8)
	var blade := Transform3D(Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3) * Basis.from_euler(Vector3(-0.27, 0, -0.06)), FB._p(fr, v - 0.01, 0.17, AP - 0.45))
	bx.add_loft(Boxes.loft([[0, -0.19, 0.02, 0.03, 0.01], [0, -0.13, 0.012, 0.15, 0.016], [0, -0.04, 0.0, 0.21, 0.018], [0, 0.1, 0.0, 0.2, 0.018], [0, 0.125, 0.0, 0.16, 0.016]], RUST, M, 5.0, 10), blade)
	# a stave bucket
	var b := FB._p(fr, s * 1.72, 0, AP - 0.62)
	Houses._turn(bx, b, [[0.0, 0.1], [0.26, 0.135]], Boxes.dark(TIMBER, 1.1), Boxes.OLDWOOD, 12)
	Houses._turn(bx, b, [[0.26, 0.135], [0.262, 0.118], [0.12, 0.105]], Boxes.dark(TIMBER, 1.25), Boxes.OLDWOOD, 12)
	Houses._bar(bx, b + Vector3.UP * 0.1, b + Vector3.UP * 0.2, 0.11, 0.115, Boxes.dark(EARTH, 0.8), Boxes.SAND, 12, 2)
	for y: float in [0.04, 0.19]:
		Houses._turn(bx, b, [[y, 0.101 + y * 0.135], [y + 0.002, 0.109 + y * 0.135], [y + 0.028, 0.112 + y * 0.135], [y + 0.03, 0.104 + y * 0.135]], RUST, M, 12)
	var bail := []
	for k in 9:
		var a := k * PI / 8.0
		var out: Vector3 = (fr.t as Vector3) * cos(a) + (Vector3.UP * 0.35 + (fr.n as Vector3) * 0.94) * sin(a)
		bail.append(b + Vector3.UP * 0.245 + out * 0.137)
	for k in 8:
		Houses._bar(bx, bail[k], bail[k + 1], 0.007, 0.007, RUST, M, 5, 0)


## A boulder with veins of gold running round it: where a slanting sheet of ore cuts the stone's faces.
static func _gold_rock(lv: Level, bx: ChunkBoxes, fr: Dictionary, u: float, d: float, w: float, h: float, rng: RandomNumberGenerator) -> void:
	var at := FB._p(fr, u, h * 0.4, d)
	for e: Array in [[Vector3.ZERO, Vector3(w * 0.5, h * 0.56, w * 0.48)], [Vector3(w * 0.2, -h * 0.22, w * 0.12), Vector3(w * 0.36, h * 0.36, w * 0.4)]]:
		var c: Vector3 = at + e[0]
		var s := _stone(bx, c, e[1], Boxes.dark(QUARTZ, rng.randf_range(0.92, 1.06)), rng)
		for v: float in ([0.3, 0.0, -0.35] if e[0] == Vector3.ZERO else [0.1]):
			var n := Vector3(rng.randf_range(-0.5, 0.5), 1.0, rng.randf_range(-0.5, 0.5)).normalized()
			_vein(bx, s, c + Vector3(0, h * v, 0), n, 9.0, w * rng.randf_range(0.018, 0.034), false)
	for k in 5:       # loose nuggets by it
		var a := rng.randf() * TAU
		_stone(bx, FB._p(fr, u + cos(a) * w * 0.55, 0.02, d + sin(a) * w * 0.55), Vector3.ONE * rng.randf_range(0.022, 0.045), Boxes.jit(ORE, 0.05), rng, Boxes.BRASS)
	Houses._col_box(lv, FB._p(fr, u, h * 0.45, d), FB._size(fr, w * 0.85, h * 0.9, w * 0.85))


## A lantern hanging at (u, y, d), with its light: a glass between a foot and a vented cap, a wire cage, a hook.
static func _lantern(lv: Level, bx: Boxes, glow: Boxes, fr: Dictionary, u: float, y: float, d: float, energy: float, reach: float) -> void:
	var c := FB._p(fr, u, y, d)
	var I := Houses.IRON
	var M := Boxes.METAL
	Houses._turn(bx, c, [[-0.155, 0.055], [-0.15, 0.072], [-0.115, 0.07], [-0.1, 0.045], [-0.09, 0.04]], I, M, 10)
	Houses._turn(glow, c, [[-0.095, 0.036], [-0.04, 0.054], [0.03, 0.052], [0.095, 0.034]], Houses.LIT, 0, 10)
	Houses._turn(bx, c, [[0.088, 0.07], [0.1, 0.07], [0.125, 0.045], [0.15, 0.042], [0.16, 0.055], [0.175, 0.02], [0.18, 0.012]], I, M, 10)
	for k in 4:
		var a := (k + 0.5) * TAU / 4.0
		var out := Vector3(cos(a), 0, sin(a)) * 0.064
		Houses._bar(bx, c + out + Vector3.UP * -0.12, c + out + Vector3.UP * 0.095, 0.0055, 0.0055, I, M, 5, 0)
	Houses._bar(bx, c + Vector3.UP * 0.17, c + Vector3.UP * 0.46, 0.006, 0.006, I, M, 5, 0)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.42)
	l.light_energy = energy
	l.omni_range = reach
	l.distance_fade_enabled = true
	l.distance_fade_begin = 40.0
	l.distance_fade_length = 8.0
	l.position = FB._p(fr, u, y - 0.2, d - 0.12)
	lv.add_child(l)