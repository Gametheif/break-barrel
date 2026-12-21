extends RefCounted
## Set piece "mine" (features.gd): an abandoned gold mine cut into the canyon wall beside the road. A timbered adit
## under a weathered sign leads through a short tunnel into a chamber in the rock: props, rails with an ore cart,
## gold-veined rocks, lanterns, a drink bottle at the back and a red barrel beside the outlaws who hold it. Outside:
## a spoil heap, crates and another red barrel by the sentries.
##
## Map: a block of "M", U cells along the road and AP + RD deep: AP rows of open yard in front, then RD rows of rock.
## All of it is solid to the route check, so the 2-wide route goes past it. Level draws nothing for "M", so this
## script builds the rock too: a column per cell like Level's own (over the tunnel and chamber they start at the
## ceiling), with collision up to 6 m, so there is no way through or over it.
##
## build() frame (FB.frame): u along the front, d from the yard's front edge inwards, ground at y = 0. The Node3D
## "Mine" at the front edge says how high the ground really is (Level may lift everything), for the tests.

const FB := preload("res://scripts/feat_bank.gd")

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
const PAINT := Color(0.17, 0.12, 0.09)
const FONT := {
	"L": ["100", "100", "100", "100", "111"], "A": ["010", "101", "111", "101", "101"],
	"S": ["011", "100", "010", "001", "110"], "T": ["111", "010", "010", "010", "010"],
	"C": ["011", "100", "100", "100", "011"], "H": ["101", "101", "111", "101", "101"],
	"N": ["1001", "1101", "1011", "1001", "1001"], "E": ["111", "100", "110", "100", "111"],
}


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
	var fr := FB.frame(data)
	var r: Rect2i = data.rect
	lv.floor_cells = lv.floor_cells.filter(func(c: Vector2i) -> bool: return not r.has_point(c))
	var anchor := Node3D.new()
	anchor.name = "Mine"
	anchor.position = fr.c
	lv.add_child(anchor)
	var s := 1.0 if rng.randf() < 0.5 else -1.0    # the side the spoil heap is on
	_rock(lv, bx, fr, r, rng)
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
	var n := rng.randi_range(3, 5)
	var posts := [[0.62 * s, AP + 6.2, "gunslinger", false], [-0.62 * s, AP + 6.4, "rifleman", false], [-1.75 * s, 1.2, "gunslinger", true],
		[-1.85 * s, AP + 3.75, "brute" if rng.randf() < 0.4 else "gunslinger", false], [0.75 * s, 2.3, "rifleman" if rng.randf() < 0.5 else "gunslinger", true]]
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


## The rock: one column per cell with the same layered heights as Level's canyon, from the ground, or from the
## ceiling over the tunnel and the chamber; boulders where it faces open ground; smooth collision behind it all.
static func _rock(lv: Level, bx: Boxes, fr: Dictionary, r: Rect2i, rng: RandomNumberGenerator) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = lv.map_seed
	noise.frequency = 0.09
	for b in RD:
		for a in range(-3, 4):
			var u := float(a)
			var d := AP + b + 0.5
			var cell := _cell(fr, u, d)
			var y0 := 0.0
			if b < TUN and absi(a) <= 1:
				y0 = 2.86 if b == 0 else 2.72 + rng.randf_range(0.0, 0.14)
			elif b >= TUN and b < RD - 1 and absi(a) <= 2:
				y0 = 3.3 + rng.randf_range(0.0, 0.3)
			var nn := noise.get_noise_2d(cell.x, cell.y) * 0.5 + 0.5
			var hh := snappedf(6.1 + nn * 4.0 + (0.0 if b == 0 else 1.2) + rng.randf_range(-0.25, 0.25), 0.6) + float((cell.x * 7 + cell.y * 13) % 5) * 0.01
			var col := Boxes.jit(Level.ROCK, 0.05)
			FB._box(bx, fr, u, (y0 + hh) / 2.0, d, 1.0, hh - y0, 1.0, col, Boxes.ROCK)
			if y0 > 0.0:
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
			# (turned boxes, as in Level._rock)
			var at := FB._p(fr, u, 0, d) + away.normalized() * 0.3
			var low := Vector3(rng.randf_range(0.6, 0.9), rng.randf_range(0.6, 1.8), rng.randf_range(0.6, 0.9))
			bx.add(at + Vector3(0, low.y / 2.0 - 0.1, 0), low, Boxes.jit(Level.ROCK.darkened(0.08), 0.06), Boxes.ROCK,
					Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.12, 0.12)))
			if rng.randf() < 0.75:
				var tall := Vector3(rng.randf_range(0.55, 0.8), hh * rng.randf_range(0.5, 0.95), rng.randf_range(0.55, 0.8))
				bx.add(at + Vector3(0, tall.y / 2.0, 0), tall, Boxes.jit(Level.ROCK.lightened(0.04), 0.07), Boxes.ROCK,
						Vector3(rng.randf_range(-0.03, 0.03), rng.randf() * TAU, rng.randf_range(-0.03, 0.03)))
	# between the tunnel and the first full columns: hewn rock
	for sg: float in [-1.0, 1.0]:
		for b in TUN:
			var ui := TW + rng.randf_range(0.0, 0.09)
			var d0 := AP + b + (0.12 if b == 0 else 0.0)
			var d1 := AP + b + 1.0 - (0.05 if b == TUN - 1 else 0.0)
			FB._box(bx, fr, sg * (ui + 1.6) / 2.0, 1.5, (d0 + d1) / 2.0, 1.6 - ui, 3.0, d1 - d0, Boxes.jit(DARK, 0.06), Boxes.ROCK)
	# collision (and occluders)
	var side := U / 2.0
	for sg: float in [-1.0, 1.0]:
		_mass(lv, fr, sg * (TW + side) / 2.0, side - TW, 0.0, 6.0, AP, AP + TUN, true)
		_mass(lv, fr, sg * (CW + side) / 2.0, side - CW, 0.0, 6.0, AP + TUN, AP + RD - 1, true)
	_mass(lv, fr, 0.0, side * 2.0, 0.0, 6.0, AP + RD - 1, AP + RD, true)
	_mass(lv, fr, 0.0, TW * 2.0, 2.72, 6.0, AP, AP + TUN, false)
	_mass(lv, fr, 0.0, CW * 2.0, 3.3, 6.0, AP + TUN, AP + RD - 1, false)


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


## Rough slabs over the chamber's walls and ceiling, so inside it is broken dark rock and not a square room, and a
## floor of trodden earth.
static func _lining(bx: Boxes, fr: Dictionary, rng: RandomNumberGenerator) -> void:
	var w := func(k: float) -> float: return rng.randf_range(-k, k)
	var d0 := float(AP + TUN)
	var d1 := float(AP + RD - 1)
	for y: float in [0.55, 1.6, 2.7]:
		for k in 4:
			for sg: float in [-1.0, 1.0]:
				_tilt(bx, fr, sg * (CW + 0.02), y + w.call(0.12), d0 + k + 0.5, Vector3(0.24, 1.35, 1.25),
						Vector3(w.call(0.16), w.call(0.13), w.call(0.09)), Boxes.jit(DARK, 0.09), Boxes.ROCK)
		for k in 5:
			_tilt(bx, fr, k - 2.0, y + w.call(0.12), d1 + 0.02, Vector3(1.25, 1.35, 0.24),
					Vector3(w.call(0.09), w.call(0.13), w.call(0.16)), Boxes.jit(DARK, 0.09), Boxes.ROCK)
		for sg: float in [-1.0, 1.0]:
			_tilt(bx, fr, sg * 1.9, y + w.call(0.1), d0 - 0.02, Vector3(1.1, 1.35, 0.2),
					Vector3(w.call(0.07), w.call(0.07), w.call(0.12)), Boxes.jit(DARK, 0.09), Boxes.ROCK)
	for k in 4:
		for a in 5:
			_tilt(bx, fr, a - 2.0, 3.42 + w.call(0.06), d0 + k + 0.5, Vector3(1.3, 0.3, 1.3),
					Vector3(w.call(0.1), w.call(0.4), w.call(0.1)), Boxes.jit(DARK, 0.09), Boxes.ROCK)
	_tilt(bx, fr, 0.0, 3.0, d0 - 0.03, Vector3(3.0, 0.66, 0.2), Vector3(0.03, 0.02, 0.04), Boxes.jit(DARK, 0.06), Boxes.ROCK)   # over the tunnel's end
	for b in range(0, TUN):
		_tilt(bx, fr, 0.0, 2.84, AP + b + 0.6, Vector3(2.5, 0.22, 1.02), Vector3(w.call(0.03), w.call(0.05), w.call(0.03)), Boxes.jit(DARK, 0.08), Boxes.ROCK)
	# fallen stones along the foot of the walls
	for k in 16:
		var sg := 1.0 if k % 2 == 0 else -1.0
		var z := rng.randf_range(0.0, 0.3)
		var p := Vector2(sg * (CW - z), rng.randf_range(d0 + 0.3, d1 - 0.2)) if k < 10 else Vector2(sg * rng.randf_range(0.2, 2.3), d1 - z)
		var q := rng.randf_range(0.12, 0.34)
		_tilt(bx, fr, p.x, q * 0.3, p.y, Vector3(q, q * 0.8, q * 1.1), Vector3(w.call(0.5), w.call(3.0), w.call(0.5)), Boxes.jit(DARK, 0.12), Boxes.ROCK)
	FB._box(bx, fr, 0, 0.008, AP + TUN / 2.0, TW * 2 + 0.3, 0.016, TUN, EARTH, Boxes.SAND)
	FB._box(bx, fr, 0, 0.012, (d0 + d1) / 2.0, CW * 2, 0.024, d1 - d0, EARTH, Boxes.SAND)
	for k in 16:     # dirt trodden and spilt along the rails, out in the yard
		var q := rng.randf_range(0.35, 0.8)
		_tilt(bx, fr, w.call(0.55), 0.0, rng.randf_range(0.5, AP - 0.3), Vector3(q, 0.02 + k * 0.0016, q * 0.8), Vector3(0, w.call(1.5), 0), Boxes.jit(Boxes.dark(Level.SAND, 0.88), 0.04), Boxes.SAND)


## The portal, three sets of posts and caps in the tunnel with boards over them, two props under a beam in the chamber.
static func _timber(lv: Level, bx: Boxes, fr: Dictionary, rng: RandomNumberGenerator) -> void:
	var w := func(k: float) -> float: return rng.randf_range(-k, k)
	for sg: float in [-1.0, 1.0]:
		_tilt(bx, fr, sg * 1.27, 1.28, AP - 0.14, Vector3(0.3, 2.6, 0.3), Vector3(w.call(0.01), w.call(0.06), sg * 0.025), Boxes.jit(OLD, 0.06), Boxes.PLANKS)
		Houses._col_box(lv, FB._p(fr, sg * 1.27, 1.3, AP - 0.14), FB._size(fr, 0.3, 2.6, 0.3))
		# a raking shore against each post, and a knee under the lintel
		_tilt(bx, fr, sg * 1.62, 0.85, AP - 0.17, Vector3(0.15, 1.95, 0.15), Vector3(0, 0, sg * 0.36), Boxes.jit(TIMBER, 0.06), Boxes.PLANKS)
		_tilt(bx, fr, sg * 1.02, 2.34, AP - 0.12, Vector3(0.12, 0.62, 0.12), Vector3(0, 0, -sg * 0.8), Boxes.jit(TIMBER, 0.06), Boxes.PLANKS)
	_tilt(bx, fr, 0.0, 2.72, AP - 0.16, Vector3(3.3, 0.32, 0.36), Vector3(0, 0, 0.012), Boxes.jit(OLD, 0.05), Boxes.GUNWOOD)
	Houses._col_box(lv, FB._p(fr, 0, 2.74, AP - 0.14), FB._size(fr, 3.2, 0.32, 0.34))
	for k in 3:
		var d := AP + 0.85 + k * 0.98
		for sg: float in [-1.0, 1.0]:
			_tilt(bx, fr, sg * 1.06, 1.22, d, Vector3(0.17, 2.46, 0.18), Vector3(w.call(0.012), w.call(0.08), w.call(0.012)), Boxes.jit(TIMBER, 0.08), Boxes.PLANKS)
			Houses._col_box(lv, FB._p(fr, sg * 1.07, 1.25, d), FB._size(fr, 0.17, 2.5, 0.18))
		_tilt(bx, fr, 0, 2.52, d, Vector3(2.4, 0.17, 0.2), Vector3(0, w.call(0.02), w.call(0.012)), Boxes.jit(TIMBER, 0.08), Boxes.GUNWOOD)
	for k in 8:     # lagging boards over the caps, one missing
		if k != 5:
			_tilt(bx, fr, -0.95 + k * 0.27, 2.635 + w.call(0.008), AP + 1.4, Vector3(0.22, 0.035, 2.75), Vector3(0, w.call(0.015), w.call(0.03)), Boxes.jit(OLD, 0.1), Boxes.GUNWOOD)
	for sg: float in [-1.0, 1.0]:
		_tilt(bx, fr, sg * 1.95, 1.5, AP + 5.0, Vector3(0.2, 3.02, 0.2), Vector3(w.call(0.015), w.call(0.1), w.call(0.015)), Boxes.jit(TIMBER, 0.06), Boxes.PLANKS)
		Houses._col_box(lv, FB._p(fr, sg * 1.95, 1.6, AP + 5.0), FB._size(fr, 0.2, 3.2, 0.2))
		_tilt(bx, fr, sg * 1.68, 2.72, AP + 5.0, Vector3(0.1, 0.72, 0.1), Vector3(0, 0, -sg * 0.8), Boxes.jit(TIMBER, 0.08), Boxes.PLANKS)
	_tilt(bx, fr, 0, 3.08, AP + 5.0, Vector3(4.6, 0.2, 0.24), Vector3(0, 0, 0.008), Boxes.jit(TIMBER, 0.05), Boxes.GUNWOOD)


## "LAST CHANCE" in worn paint on two bleached boards over the lintel, hung a little crooked.
static func _sign(bx: Boxes, fr: Dictionary, rng: RandomNumberGenerator) -> void:
	var a := rng.randf_range(0.02, 0.05) * (1.0 if rng.randf() < 0.5 else -1.0)
	var base := Transform3D(Basis(fr.t as Vector3, Vector3.UP, fr.n as Vector3) * Basis(Vector3.BACK, a), FB._p(fr, 0, 3.24, AP - 0.2))
	var put := func(u: float, y: float, z: float, size: Vector3, col: Color, m: int) -> void:
		bx.add_xf(base * Transform3D(Basis.from_scale(size), Vector3(u, y, z)), col, m)
	put.call(0.03, 0.125, 0.0, Vector3(2.74, 0.24, 0.05), Boxes.jit(OLD, 0.04), Boxes.GUNWOOD)
	put.call(-0.04, -0.125, 0.004, Vector3(2.66, 0.24, 0.05), Boxes.dark(OLD, 0.92), Boxes.GUNWOOD)
	for sg: float in [-1.0, 1.0]:
		put.call(sg * 1.16, -0.03, -0.05, Vector3(0.1, 0.74, 0.06), TIMBER, Boxes.GUNWOOD)
	const PX := 0.055
	var text := "LAST CHANCE"
	var width := -1
	for ch in text:
		width += 2 if ch == " " else (FONT[ch][0] as String).length() + 1
	var u0 := -width * PX / 2.0
	for ch in text:
		if ch == " ":
			u0 += 2 * PX
			continue
		var rows: Array = FONT[ch]
		for ri in 5:
			var row: String = rows[ri]
			for i in row.length():
				if row[i] == "1":
					put.call(u0 + (i + 0.5) * PX, (2 - ri) * PX * 1.35, 0.034, Vector3(PX * 0.98, PX * 1.33, 0.006), PAINT, Boxes.PLAIN)
		u0 += ((rows[0] as String).length() + 1) * PX


## Rails from the yard to the chamber on old ties, with a stop at the end.
static func _rails(bx: Boxes, fr: Dictionary, rng: RandomNumberGenerator) -> void:
	var d := 0.45
	while d < AP + 5.5:
		_tilt(bx, fr, rng.randf_range(-0.04, 0.04), 0.03, d, Vector3(0.95, 0.07, 0.15), Vector3(0, rng.randf_range(-0.06, 0.06), 0), Boxes.jit(TIMBER, 0.12), Boxes.GUNWOOD)
		d += 0.52
	for sg: float in [-1.0, 1.0]:
		for e: Array in [[0.25, 3.0], [3.01, 5.8], [5.81, AP + 5.5]]:
			FB._span(null, bx, fr, sg * 0.3 - 0.022, sg * 0.3 + 0.022, 0.05, 0.125, e[0], e[1], RUST, Boxes.METAL)
		_tilt(bx, fr, sg * 0.3, 0.2, AP + 5.45, Vector3(0.1, 0.42, 0.1), Vector3(0.25, 0, 0), TIMBER, Boxes.GUNWOOD)
	_tilt(bx, fr, 0, 0.36, AP + 5.4, Vector3(0.95, 0.13, 0.12), Vector3(0.05, 0.02, 0.01), TIMBER, Boxes.GUNWOOD)


## An ore cart on the rails: planked tub with iron straps on four wheels, heaped with ore. Low cover.
static func _cart(lv: Level, bx: Boxes, fr: Dictionary, u: float, d: float, rng: RandomNumberGenerator) -> void:
	var wood := Color(0.36, 0.25, 0.17)
	FB._box(bx, fr, u, 0.36, d, 0.62, 0.1, 1.16, Boxes.dark(wood, 0.7), Boxes.GUNWOOD)
	FB._box(bx, fr, u, 0.44, d, 0.7, 0.07, 1.0, wood, Boxes.GUNWOOD)
	for sg: float in [-1.0, 1.0]:
		FB._box(bx, fr, u + sg * 0.38, 0.72, d, 0.06, 0.56, 1.1, Boxes.jit(wood, 0.06), Boxes.PLANKS)
		FB._box(bx, fr, u, 0.71, d + sg * 0.51, 0.72, 0.55, 0.06, Boxes.jit(wood, 0.06), Boxes.PLANKS)
		for k: float in [-0.36, 0.36]:
			FB._box(bx, fr, u + sg * 0.415, 0.7, d + k, 0.02, 0.6, 0.07, RUST, Boxes.METAL)
			for q in 2:
				_tilt(bx, fr, u + sg * 0.3, 0.255, d + k, Vector3(0.05 + q * 0.006, 0.25, 0.25), Vector3(q * PI / 4, 0, 0), RUST, Boxes.METAL)
		FB._box(bx, fr, u + sg * 0.405, 1.0, d, 0.08, 0.045, 1.17, RUST, Boxes.METAL)
		FB._box(bx, fr, u, 1.006, d + sg * 0.535, 0.86, 0.045, 0.08, RUST, Boxes.METAL)
	for k in 26:
		var q := rng.randf_range(0.16, 0.27) if k % 6 else 0.09
		var ou := rng.randf_range(-0.22, 0.22)
		var od := rng.randf_range(-0.36, 0.36)
		_tilt(bx, fr, u + ou, (0.95 if k % 6 else 1.09) + 0.1 * (1.0 - absf(od) * 2.0), d + od, Vector3(q, q * 0.8, q), Vector3(rng.randf() * 3.0, rng.randf() * 3.0, rng.randf() * 3.0),
				Boxes.jit(Boxes.dark(Level.ROCK, 0.7) if k % 6 else GOLD, 0.15), Boxes.ROCK if k % 6 else Boxes.METAL)
	Houses._col_box(lv, FB._p(fr, u, 0.55, d), FB._size(fr, 0.88, 1.1, 1.18))


## The heap of broken rock tipped beside the adit.
static func _spoil(lv: Level, bx: Boxes, fr: Dictionary, s: float, rng: RandomNumberGenerator) -> void:
	var c := Vector2(s * 2.45, 1.3)
	for k in 64:     # a cone of tumbled blocks (golden angle: evenly spread), the earth between them
		var rr := sqrt((k + 0.5) / 64.0) * 0.92
		var a := k * 2.399963
		var q := rng.randf_range(0.34, 0.5)
		_tilt(bx, fr, c.x + cos(a) * rr, maxf(0.05, 0.84 * (1.0 - rr) - 0.12), c.y + sin(a) * rr, Vector3(q, q * 0.8, q * 1.1), Vector3(rng.randf() * 3.0, rng.randf() * 3.0, rng.randf() * 3.0),
				Boxes.jit(SPOIL, 0.1), Boxes.SAND if k % 3 else Boxes.ROCK)
	_tilt(bx, fr, c.x, 0.2, c.y, Vector3(0.9, 0.6, 0.9), Vector3(0.05, 0.6, 0.05), SPOIL, Boxes.SAND)
	for k in 90:
		var a := rng.randf() * TAU
		var q := rng.randf_range(0.1, 0.32)
		var rr := sqrt(rng.randf()) * 1.05
		var y := maxf(0.02, 0.86 * (1.0 - rr / 1.0))
		_tilt(bx, fr, clampf(c.x + cos(a) * rr, -3.3, 3.3), y, c.y + sin(a) * rr, Vector3(q, q * 0.75, q * 1.1), Vector3(rng.randf() * 3.0, rng.randf() * 3.0, rng.randf() * 3.0),
				Boxes.jit(Level.ROCK if k % 3 else SPOIL, 0.12), Boxes.ROCK)
	var hull := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for k in 8:
		var o := Vector2.from_angle(k * TAU / 8.0)
		pts.append(Vector3(o.x * 0.98, -0.1, o.y * 0.98))
		pts.append(Vector3(o.x * 0.35, 0.86, o.y * 0.35))
	hull.points = pts
	lv._shape(hull, FB._p(fr, c.x, 0, c.y))


## A pickaxe and a shovel leaning on the rock beside the portal.
static func _tools(bx: Boxes, fr: Dictionary, s: float) -> void:
	var u := s * 2.1
	_tilt(bx, fr, u, 0.52, AP - 0.27, Vector3(0.04, 1.05, 0.045), Vector3(-0.2, 0, 0.08), OLD, Boxes.GUNWOOD)
	for sg: float in [-1.0, 1.0]:
		_tilt(bx, fr, u - 0.04 + sg * 0.15, 0.99, AP - 0.17, Vector3(0.32, 0.045, 0.045), Vector3(0, 0, -sg * 0.22 + 0.08), RUST, Boxes.METAL)
	_tilt(bx, fr, u + s * 0.4, 0.68, AP - 0.29, Vector3(0.035, 1.0, 0.035), Vector3(-0.2, 0, -0.06), OLD, Boxes.GUNWOOD)
	_tilt(bx, fr, u + s * 0.4 - 0.03, 0.16, AP - 0.4, Vector3(0.22, 0.32, 0.025), Vector3(-0.2, 0, -0.06), RUST, Boxes.METAL)


## A boulder with veins of gold showing through it.
static func _gold_rock(lv: Level, bx: Boxes, fr: Dictionary, u: float, d: float, w: float, h: float, rng: RandomNumberGenerator) -> void:
	var base := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_euler(Vector3(0.12, 0, 0.1)), FB._p(fr, u, h * 0.42, d))
	var put := func(at: Vector3, size: Vector3, e: Vector3, col: Color, m: int) -> void:
		bx.add_xf(base * Transform3D(Basis.from_euler(e) * Basis.from_scale(size), at), col, m)
	put.call(Vector3.ZERO, Vector3(w * 0.8, h, w * 0.75), Vector3.ZERO, Boxes.jit(QUARTZ, 0.06), Boxes.ROCK)
	put.call(Vector3(w * 0.1, -h * 0.12, w * 0.06), Vector3(w * 0.72, h * 0.72, w * 0.8), Vector3(0, 0.7, 0.12), Boxes.jit(QUARTZ, 0.1), Boxes.ROCK)
	# each vein is a thin crooked sheet through the rock: only its edge shows, 1-2 cm proud of the faces
	for v: Array in [[0.2, 0.32, 0.0], [-0.05, -0.5, 0.35], [0.33, -0.12, -0.3]]:
		put.call(Vector3(0, h * float(v[0]), 0), Vector3(w * 0.83, 0.028, w * 0.78), Vector3(v[2], 0, v[1]) * 0.7, Boxes.jit(GOLD, 0.05), Boxes.METAL)
	for k in 5:
		var q := rng.randf_range(0.03, 0.07)
		put.call(Vector3(rng.randf_range(-0.36, 0.36) * w, h * 0.5, rng.randf_range(-0.34, 0.34) * w), Vector3(q, 0.03, q * 1.5), Vector3(0, rng.randf() * 3.0, 0), GOLD, Boxes.METAL)
	Houses._col_box(lv, FB._p(fr, u, h * 0.45, d), FB._size(fr, w * 0.85, h * 0.9, w * 0.85))


## A lantern hanging at (u, y, d), with its light.
static func _lantern(lv: Level, bx: Boxes, glow: Boxes, fr: Dictionary, u: float, y: float, d: float, energy: float, reach: float) -> void:
	FB._box(bx, fr, u, y + 0.3, d, 0.012, 0.34, 0.012, Houses.IRON, Boxes.METAL)
	FB._box(bx, fr, u, y + 0.12, d, 0.13, 0.04, 0.13, Houses.IRON, Boxes.METAL)
	FB._box(glow, fr, u, y, d, 0.085, 0.2, 0.085, Houses.LIT)
	FB._box(bx, fr, u, y - 0.12, d, 0.14, 0.05, 0.14, Houses.IRON, Boxes.METAL)
	for a: float in [-0.055, 0.055]:
		FB._box(bx, fr, u + a, y, d + a, 0.01, 0.22, 0.01, Houses.IRON, Boxes.METAL)
		FB._box(bx, fr, u + a, y, d - a, 0.01, 0.22, 0.01, Houses.IRON, Boxes.METAL)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.42)
	l.light_energy = energy
	l.omni_range = reach
	l.distance_fade_enabled = true
	l.distance_fade_begin = 40.0
	l.distance_fade_length = 8.0
	l.position = FB._p(fr, u, y - 0.2, d - 0.12)
	lv.add_child(l)
