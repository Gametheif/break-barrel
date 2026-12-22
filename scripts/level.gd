class_name Level extends Node3D
## The canyon town, built at runtime from a text map: a new procedural one each run (LevelGen, from
## `map_seed`), or the hand-made CLASSIC map below when seed is 0 (the smoke tests use that one).
##   #  building / canyon wall     R  building with a rooftop rifleman
##   1 2  crate stack (breakable)   F  barricade (breakable, shoot over it)
##   O  barrel (kick it)            X  explosive red barrel
##   C  cactus   W  water jug   T  water tower (2x2, the goal)   S  player start
##   ^  canyon rock (procedural maps: the winding canyon walls, side pockets, outcrops)
##   g r b  gunslinger / rifleman / brute (appear when their section triggers)
## Cell (i, j) covers x in [i, i+1], z in [j, j+1]. North is row 0; the player pushes north.

const CLASSIC := [
	"########################",
	"#......................#",
	"#.........TT...........#",
	"#....b....TT.....b.....#",
	"#......................#",
	"#..##R##.....X...##R##.#",
	"#..#####.........#####.#",
	"#......g...2O2...g.....#",
	"#..O.......222.......X.#",
	"#....X.............O...#",
	"#..11...F...W...F...11.#",
	"#......................#",
	"#####.....FFFF.....#####",
	"#.......g..............#",
	"#..###########......O..#",
	"#..#####R####....1..X..#",
	"#..##########.......r..#",
	"#.....O......g.........#",
	"#.2.......###########..#",
	"#.21......####R######..#",
	"#..X......###########..#",
	"#....W..b..............#",
	"#......F.....F.....F...#",
	"#..########.....g......#",
	"#..###R####..........O.#",
	"#..########...11....X..#",
	"#.........g.........C..#",
	"#...O.......#####......#",
	"#.......2...##R##...W..#",
	"#.X.....2...#####......#",
	"#......................#",
	"######.....FFF.....#####",
	"#......................#",
	"#..g......r.......g....#",
	"#.....22.......22......#",
	"#.....2X.......X2......#",
	"#..O..................O#",
	"#.........1WW1.........#",
	"#.........1111.........#",
	"#..C...............C...#",
	"#....11.....b.....11...#",
	"#....1X...........X1...#",
	"#.....................O#",
	"####R###..........###R##",
	"########...O..O...######",
	"#####......g.......#####",
	"#......................#",
	"#.###R###.....###R####.#",
	"#.#######..g...#######.#",
	"#.#######......#######.#",
	"#.......O...X......O...#",
	"#..2...........r....2..#",
	"#..21.....F........12..#",
	"#.....W.........g......#",
	"#.######.......#######.#",
	"#.##R###...X...##R####.#",
	"#.######.......#######.#",
	"#......g......O........#",
	"#...O....FF.FF.....C...#",
	"#......................#",
	"#.....11.....g...11....#",
	"#.....1X.........X1....#",
	"#.######.......#######.#",
	"#.#####R.......###R###.#",
	"#.######.......#######.#",
	"#......................#",
	"#..W....F.....F.....W..#",
	"#####...............####",
	"#.....C........C.......#",
	"#..........g...........#",
	"#...O..........X.......#",
	"#.......22.............#",
	"#.......2X......C......#",
	"#..C..........O........#",
	"#......g.........g.....#",
	"#..O......11...........#",
	"#.....F........F.......#",
	"#.........W............#",
	"#..C...........O...C...#",
	"#......................#",
	"#..........S...........#",
	"#.......C.........C....#",
	"########################",
]
## [name, trigger row]: a section starts when the player walks north of its row.
const CLASSIC_SECTIONS := [["The Outskirts", 79.6], ["Main Street", 67.0], ["The Plaza", 45.5], ["Back Alleys", 31.0], ["Water Tower", 12.5]]
static var SECTIONS: Array = CLASSIC_SECTIONS.duplicate(true)

const SAND := Color(0.93, 0.74, 0.52)
const ROCK := Color(0.78, 0.48, 0.34)
const ROOF := Color(0.45, 0.3, 0.2)
const CACTUS := Color(0.36, 0.52, 0.27)
const IRON := Color(0.25, 0.24, 0.24)

var map_seed := 0            # 0 = CLASSIC map
var rows: Array = []
var spine := {}         # row -> x of the guaranteed path (procedural maps only)
var features := []      # set pieces in this canyon (features.gd): data from the generator
var mw := 0
var mh := 0
var heights := {}       # Vector2i -> height (buildings, crates, fences); used by dust
var stacks := {}        # Vector2i -> Array of Breakable, bottom to top
var floor_cells := []   # Vector2i of open ground
var spawn := Vector3()
var markers := []       # {pos, type, sec, roof}
var body: StaticBody3D
var hollow := {}        # Vector2i -> true: cells of enterable houses (solid to the generator, built hollow)
var boxes: Array = []   # every box of the level mesh (Transform3D), for the overlapping-face check
var houses := []        # the enterable houses (see Houses.plan): rect, door [cell, side], stairs side
var rock_noise: FastNoiseLite   # canyon rock heights
var buildings := []     # every building (Houses.plan): rect, cells, hollow (enterable) or not
var terrain: Terrain    # the hilly ground of a procedural canyon (null: flat, y = 0)
var ground_body: StaticBody3D   # its collision, on its own so a ray can leave it out


static func section_of_row(j: float) -> int:
	for k in range(SECTIONS.size() - 1, -1, -1):
		if j < SECTIONS[k][1]:
			return k
	return 0


func ch(i: int, j: int) -> String:
	if i < 0 or j < 0 or i >= mw or j >= mh:
		return "#"
	return String(rows[j])[i]


func is_border(i: int, j: int) -> bool:
	return i == 0 or j == 0 or i == mw - 1 or j == mh - 1


## The map's edge or canyon rock inside it.
func is_rock(i: int, j: int) -> bool:
	return is_border(i, j) or ch(i, j) == "^"


func static_h(i: int, j: int) -> float:
	if is_rock(i, j):
		return 6.0
	return 3.0 if ch(i, j) in ["#", "R"] else 0.0


func height_at(x: float, z: float) -> float:
	return heights.get(Vector2i(floori(x), floori(z)), 0.0) + ground_at(x, z)


## Height of the bare ground (without what stands on it).
func ground_at(x: float, z: float) -> float:
	return terrain.at(x, z) if terrain else 0.0


## The ground in the middle of a cell.
func cell_y(c: Vector2i) -> float:
	return ground_at(c.x + 0.5, c.y + 0.5)


## p, moved up or down onto the ground.
func on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, ground_at(p.x, p.z), p.z)


## The ground's collision, to leave out of a ray that looks for things standing on it (empty on flat maps).
func ground_rids() -> Array[RID]:
	var out: Array[RID] = []
	if ground_body:
		out.append(ground_body.get_rid())
	return out


## The cells a set piece stands on (every feature that covers a block of cells gives its "rect").
static func feature_rects(feats: Array) -> Array:
	var out := []
	for d: Dictionary in feats:
		if d.has("rect"):
			out.append(d.rect)
	return out


func in_feature(c: Vector2i) -> bool:
	return feature_rects(features).any(func(r: Rect2i) -> bool: return r.has_point(c))


## Runs `build`, which puts things up as if the ground were y = 0, and lifts everything it made by y: boxes,
## collision, child nodes, markers. The one way anything gets built on higher ground.
func lifted(y: float, bx: Boxes, glow: Boxes, build: Callable) -> void:
	var n := get_child_count()
	var nb := body.get_child_count()
	var nm := markers.size()
	bx.lift = y
	glow.lift = y
	build.call()
	bx.lift = 0.0
	glow.lift = 0.0
	if y == 0.0:
		return
	for i in range(n, get_child_count()):
		var c := get_child(i)
		if c is Node3D:
			(c as Node3D).position.y += y
		if c is Jug:
			(c as Jug).base_y += y
	for i in range(nb, body.get_child_count()):
		(body.get_child(i) as Node3D).position.y += y
	for i in range(nm, markers.size()):
		for k in markers[i]:
			if markers[i][k] is Vector3:
				markers[i][k] += Vector3.UP * y


## Shots, kicks and blasts damage the top crate of a stack (or the barricade) in a cell.
func hit_cell(cell: Vector2i, dmg: float) -> void:
	if stacks.has(cell):
		var st: Array = stacks[cell]
		st.back().take(dmg)


func broken(b: Breakable) -> void:
	var st: Array = stacks[b.cell]
	st.erase(b)
	var on_roof := b.position.y - cell_y(b.cell) > 2.5   # a crate on a house roof: the cell is still a building
	if st.is_empty():
		stacks.erase(b.cell)
		if not on_roof:
			heights.erase(b.cell)
	elif not on_roof:
		heights[b.cell] = float(st.size())
	var top := b.global_position + Vector3.UP * (0.0 if b.kind == "crate" else 0.7)
	Sfx.play("crack")
	Fx.splinters(top, 12 if b.kind == "crate" else 16, Breakable.CRATE_C if b.kind == "crate" else Breakable.FENCE_C)
	Fx.burst(top, 6, Color(0.85, 0.7, 0.52, 0.28), 1.5, 1.0, 0.32, {"grow": true, "damp": 1.0, "radius": 0.4})
	G.dust.push(on_ground(b.global_position), 1.8, 3.0, 2.0)
	b.queue_free()


## Every building can be entered: one that can't (too narrow, or no door onto ground you can walk to) is
## taken off the map; a rooftop rifleman on it stands on the ground there instead. Town walls stay
## (Houses.is_wall). Only removes obstacles, so the generator's route guarantees still hold.
func _drop_unenterable() -> void:
	var comps := Houses.plan(self)
	var out := rows.duplicate()
	for b: Dictionary in comps:
		if b.get("hollow", false) or Houses.is_wall(self, b):
			continue
		for c: Vector2i in b.cells:
			var s := String(out[c.y])
			out[c.y] = s.substr(0, c.x) + ("r" if s[c.x] == "R" else ".") + s.substr(c.x + 1)
	rows = out
	hollow.clear()
	houses.clear()


func build() -> void:
	if map_seed == 0:
		rows = CLASSIC
		SECTIONS = CLASSIC_SECTIONS.duplicate(true)
	else:
		var gen := LevelGen.generate(map_seed)
		rows = gen.rows
		SECTIONS = gen.sections
		spine = gen.spine
		features = gen.get("features", [])
	mh = rows.size()
	mw = String(rows[0]).length()
	_drop_unenterable()
	body = StaticBody3D.new()
	body.collision_layer = G.L_WORLD
	body.collision_mask = 0
	add_child(body)
	if map_seed != 0:
		terrain = Terrain.new(rows, spine, SECTIONS, feature_rects(features), map_seed)
		_ground()
	_shape(WorldBoundaryShape3D.new(), Vector3(0, 0.0 if terrain == null else -1.0, 0))   # (under hills: only a safety net)
	var bx := ChunkBoxes.new()   # (in tiles, so what is out of view or behind rock is not drawn)
	bx.keep = true
	bx.add(Vector3(mw / 2.0, -0.5 if terrain == null else -0.7, mh / 2.0), Vector3(240, 1, 240), SAND, Boxes.SAND)
	var looks := _building_looks()
	var comps := Houses.plan(self)
	buildings = comps
	for j in mh:
		for i in mw:
			var h := static_h(i, j)
			if h == 0.0:
				continue
			heights[Vector2i(i, j)] = h
			var gy := cell_y(Vector2i(i, j))
			if is_border(i, j):
				if not _near_open(i, j, 2):
					continue   # behind canyon rock: never seen
				bx.add(Vector3(i + 0.5, (h + gy) / 2.0, j + 0.5), Vector3(1, h + gy, 1), Boxes.jit(ROCK, 0.03), Boxes.ROCK)
				var out := Vector3(-1 if i == 0 else (1 if i == mw - 1 else 0), 0, -1 if j == 0 else (1 if j == mh - 1 else 0))
				# heights on a 5 cm grid plus a per-cell 0-4 cm that always differs between neighbours,
				# so two pillars side by side never have their tops in one plane
				var hh := snappedf(randf_range(6.5, 11.0) + gy, 0.05) + float((i * 7 + j * 13) % 5) * 0.01
				bx.add(Vector3(i + 0.5, hh / 2.0, j + 0.5) + out * randf_range(1.12, 1.28), Vector3(randf_range(1.5, 1.7), hh, randf_range(1.5, 1.7)), Boxes.jit(ROCK, 0.06), Boxes.ROCK)
			elif ch(i, j) == "^":
				_rock(bx, i, j)
			elif not hollow.has(Vector2i(i, j)):
				var lk: Array = looks[Vector2i(i, j)]
				# (+10: the wall material without the old painted-on doors and windows; Houses adds real ones)
				var mud: bool = lk[0] == Boxes.ADOBE
				bx.sharp = true
				bx.add(Vector3(i + 0.5, gy + h / 2.0, j + 0.5), Vector3(1, h, 1), lk[1] if mud else Color(0.26, 0.18, 0.12), Boxes.PLASTER if mud else lk[0] + 10)   # (dark behind the upright logs)
				bx.add(Vector3(i + 0.5, gy + h + 0.03, j + 0.5), Vector3(1.0, 0.06, 1.0), Boxes.dark(lk[1], 0.8) if mud else ROOF, Boxes.PLASTER if mud else Boxes.SHINGLES)
				bx.sharp = false
	_merge_collision()
	var glow := ChunkBoxes.new()   # lamp-lit windows and lanterns: drawn self-lit
	glow.keep = true
	Houses.build(self, bx, glow, looks, comps)
	for k in 14:   # distant mesas on the horizon
		var a := randf() * TAU
		var r := randf_range(70, 110)
		var hh := randf_range(8, 22)
		bx.add(Vector3(mw / 2.0 + cos(a) * r, hh / 2.0, mh / 2.0 + sin(a) * r), Vector3(randf_range(12, 30), hh, randf_range(12, 30)), Boxes.jit(ROCK, 0.08), Boxes.ROCK, Vector3(0, randf() * TAU, 0))
	var tower_done := false
	for j in mh:
		for i in mw:
			var c := ch(i, j)
			var cell := Vector2i(i, j)
			var gy := cell_y(cell)
			var pos := Vector3(i + 0.5, gy, j + 0.5)
			if static_h(i, j) == 0.0 and not (c in ["C", "T"]):
				floor_cells.append(cell)
			match c:
				"1", "2":
					var st := []
					for y in int(c):
						var b := Breakable.new()
						b.setup("crate", cell, y)
						b.position.y += gy
						add_child(b)
						st.append(b)
					stacks[cell] = st
					heights[cell] = float(st.size())
				"F":
					var b := Breakable.new()
					b.setup("fence", cell, 0)
					b.position.y += gy
					add_child(b)
					stacks[cell] = [b]
					heights[cell] = 1.4
				"O", "X":
					var br := Barrel.new()
					br.explosive = c == "X"
					add_child(br)
					br.global_position = pos + Vector3(0, 0.45, 0)
				"C":
					var hgt := _cactus(bx, pos.x, pos.z, 0.0 if terrain == null else gy - 0.08)
					var cyl := CylinderShape3D.new()
					cyl.radius = 0.22
					cyl.height = hgt
					_shape(cyl, Vector3(pos.x, gy + hgt / 2.0, pos.z))
				"T":
					if not tower_done:
						tower_done = true
						_tower(bx, Vector3(i + 1, gy, j + 1))
				"W":
					var jug := Jug.new()
					jug.position = pos + Vector3(0, 0.6, 0)
					add_child(jug)
				"S":
					spawn = pos
				"g", "r", "b":
					markers.append({"pos": pos, "type": {"g": "gunslinger", "r": "rifleman", "b": "brute"}[c], "sec": section_of_row(j), "roof": false})
				"R":
					markers.append({"pos": pos + Vector3(0, 3, 0), "type": "rifleman", "sec": section_of_row(j), "roof": true})
	Features.build_all(self, features, bx, glow)
	var grass := Grass.new()
	add_child(grass)
	grass.build(self)
	glow.make(self, G.level_mat, 1.5)   # (after the set pieces: they add lamps too)
	boxes = bx.kept + glow.kept
	bx.make(self, G.level_mat)
	# occlusion culling: tiles, panes, props and outlaws hidden behind the occluders (canyon rock,
	# buildings, house walls; see _occluder) are not drawn
	get_viewport().use_occlusion_culling = not ("--no-occlusion" in OS.get_cmdline_user_args())   # (flag: to compare)


## Where you restart section k after dying: on the path, just south of the wall into it.
func checkpoint(k: int) -> Vector3:
	if k == 0:
		return spawn
	var row := int(floorf(SECTIONS[k][1])) + 1
	var x0: int = spine.get(row, 11)
	for dx in mw:
		for x in [x0 + dx, x0 - dx]:
			if x > 0 and x < mw - 1 and ch(x, row) in [".", "W"]:
				return on_ground(Vector3(x + 0.5, 0, row + 0.5))
	return spawn


## x of open ground on the path at depth z (for the menu fly-through), stepping around anything
## standing in the middle of the road.
func path_x(z: float) -> float:
	var row := int(z)
	var x0: int = spine.get(row, 11)
	for dx in 6:
		for x in [x0 + dx, x0 - dx]:
			if x > 0 and x < mw - 1 and ch(x, row) in [".", "W", "S", "g", "r", "b"]:
				return x + 0.5
	return x0 + 0.5


func random_floor_near(z: float, rows: float) -> Vector3:
	for tries in 40:
		var c: Vector2i = floor_cells.pick_random()
		if absf(c.y - z) < rows and not stacks.has(c):
			return on_ground(Vector3(c.x + 0.5, 0, c.y + 0.5))
	return spawn


func _shape(shape: Shape3D, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)


## The hills: mesh and collision.
func _ground() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = terrain.mesh(SAND, ROCK)
	mi.material_override = G.level_mat
	add_child(mi)
	ground_body = StaticBody3D.new()
	ground_body.collision_layer = G.L_WORLD
	ground_body.collision_mask = 0
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(terrain.faces())
	var cs := CollisionShape3D.new()
	cs.shape = shape
	ground_body.add_child(cs)
	add_child(ground_body)


func _solid_h(i: int, j: int) -> float:
	return 0.0 if hollow.has(Vector2i(i, j)) else static_h(i, j)


## One box shape per run of equal-height wall cells in a row (enterable houses build their own walls).
func _merge_collision() -> void:
	for j in mh:
		var i := 0
		while i < mw:
			var h := _solid_h(i, j)
			if h == 0.0:
				i += 1
				continue
			var k := i
			while k + 1 < mw and _solid_h(k + 1, j) == h:
				k += 1
			# rock stands on uneven ground: its collision reaches 6 m over the highest of the run, what hides
			# things behind it 6 m over the lowest; both start under the ground
			var lo := INF
			var hi := 0.0
			for x in range(i, k + 1):
				lo = minf(lo, cell_y(Vector2i(x, j)))
				hi = maxf(hi, cell_y(Vector2i(x, j)))
			var bs := BoxShape3D.new()
			bs.size = Vector3(k - i + 1, h + hi, 1)
			_shape(bs, Vector3((i + k + 1) / 2.0, (h + hi) / 2.0, j + 0.5))
			occluder(Vector3((i + k + 1) / 2.0, (h + lo) / 2.0, j + 0.5), Vector3(k - i + 1, h + lo, 1))
			i = k + 1


## An occluder box for occlusion culling, a little inside the solid thing it stands for (it must never
## hide something you could see past the real one's edge).
func occluder(pos: Vector3, size: Vector3) -> void:
	var oi := OccluderInstance3D.new()
	var bo := BoxOccluder3D.new()
	bo.size = (size - Vector3(0.04, 0.04, 0.04)).max(Vector3.ONE * 0.02)
	oi.occluder = bo
	oi.position = pos
	add_child(oi)


## Raw and weathered timber, and faded paint: whitewash, barn red, sage, slate blue, mustard.
const WOOD_LOOKS := [Color(0.62, 0.42, 0.26), Color(0.52, 0.4, 0.31), Color(0.5, 0.33, 0.22), Color(0.76, 0.69, 0.56), Color(0.52, 0.23, 0.17), Color(0.46, 0.5, 0.39), Color(0.4, 0.45, 0.48), Color(0.7, 0.53, 0.3)]
const ADOBE_LOOKS := [Color(0.88, 0.68, 0.5), Color(0.82, 0.56, 0.42), Color(0.92, 0.8, 0.63), Color(0.78, 0.62, 0.5)]


## Each building (connected wall cells) gets either wood siding or adobe, and one colour.
func _building_looks() -> Dictionary:
	var looks := {}
	for j in mh:
		for i in mw:
			var k := Vector2i(i, j)
			if looks.has(k) or is_border(i, j) or not (ch(i, j) in ["#", "R"]):
				continue
			var look := [Boxes.SIDING, Boxes.jit(WOOD_LOOKS.pick_random(), 0.05)]
			if randf() < 0.5:
				look = [Boxes.ADOBE, Boxes.jit(ADOBE_LOOKS.pick_random(), 0.04)]
			looks[k] = look
			var q := [k]
			while q.size() > 0:
				var c: Vector2i = q.pop_back()
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = c + d
					if looks.has(n) or is_border(n.x, n.y) or not (ch(n.x, n.y) in ["#", "R"]):
						continue
					looks[n] = look
					q.append(n)
	return looks


## Is there ground that isn't rock within r cells (Chebyshev) of (i, j)?
func _near_open(i: int, j: int, r: int) -> bool:
	for dj in range(-r, r + 1):
		for di in range(-r, r + 1):
			var x := i + di
			var z := j + dj
			if x >= 0 and z >= 0 and x < mw and z < mh and not is_rock(x, z):
				return true
	return false


## A cell of canyon rock: a cell-sized column (deeper cells rise higher, so the wall steps back
## up), and where it faces open ground, a turned, leaning boulder at its foot and a tall slab, so the
## wall reads as broken rock, not a grid of blocks. Rock that can't be seen (2+ cells behind the
## face) has collision only.
func _rock(bx: Boxes, i: int, j: int) -> void:
	if not _near_open(i, j, 2):
		return
	var edge := _near_open(i, j, 1)
	if rock_noise == null:
		rock_noise = FastNoiseLite.new()
		rock_noise.seed = map_seed
		rock_noise.frequency = 0.09
	# heights from smooth noise, stepped into 0.6 m ledges like layered mesa rock (deeper cells a ledge
	# higher), plus a per-cell 0-4 cm that always differs between neighbours, so two columns side by
	# side never have their tops in one plane
	var n := rock_noise.get_noise_2d(i, j) * 0.5 + 0.5
	var gy := cell_y(Vector2i(i, j))
	var hh := snappedf(gy + 6.1 + n * 4.0 + (0.0 if edge else 1.2) + randf_range(-0.25, 0.25), 0.6) + float((i * 7 + j * 13) % 5) * 0.01
	bx.add(Vector3(i + 0.5, hh / 2.0, j + 0.5), Vector3(1, hh, 1), Boxes.jit(ROCK, 0.05), Boxes.ROCK)
	var away := Vector3.ZERO   # from the open ground into the rock
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if not is_rock(i + d.x, j + d.y):
			away -= Vector3(d.x, 0, d.y)
	if away == Vector3.ZERO:
		if edge:
			_outcrop_foot(bx, i, j, gy)
		return
	else:
		away = away.normalized()
	# (turned boxes: never flush with the column, and the z-fighting check skips them)
	var c := Vector3(i + 0.5, 0, j + 0.5) + away * 0.3
	c.y = ground_at(c.x, c.z) - (0.0 if terrain == null else 0.15)
	var low := Vector3(randf_range(0.6, 0.9), randf_range(0.6, 1.8), randf_range(0.6, 0.9))
	bx.add(c + Vector3(0, low.y / 2.0 - 0.1, 0), low, Boxes.jit(ROCK.darkened(0.08), 0.06), Boxes.ROCK,
			Vector3(randf_range(-0.15, 0.15), randf() * TAU, randf_range(-0.15, 0.15)))
	if randf() < 0.7:
		var tall := Vector3(randf_range(0.55, 0.8), (hh - gy) * randf_range(0.5, 0.95), randf_range(0.55, 0.8))
		bx.add(c + Vector3(0, tall.y / 2.0, 0), tall, Boxes.jit(ROCK.lightened(0.04), 0.07), Boxes.ROCK,
				Vector3(randf_range(-0.03, 0.03), randf() * TAU, randf_range(-0.03, 0.03)))


## A lone column of rock out in the open: slabs leaning on every side of it and boulders at its foot, so it
## reads as a broken-off spur, not a pillar.
func _outcrop_foot(bx: Boxes, i: int, j: int, gy: float) -> void:
	for d: Vector2i in Houses.DIRS:
		if is_rock(i + d.x, j + d.y):
			continue
		var out := Vector3(d.x, 0, d.y)
		var side := Vector3(-d.y, 0, d.x)
		var c := on_ground(Vector3(i + 0.5, 0, j + 0.5) + out * 0.42 + side * randf_range(-0.2, 0.2))
		var s := Vector3(randf_range(0.6, 0.85), randf_range(1.6, 5.2), randf_range(0.6, 0.85))
		bx.add(c + Vector3(0, s.y / 2.0 - 0.3, 0), s, Boxes.jit(ROCK, 0.08), Boxes.ROCK, Vector3(randf_range(-0.07, 0.07), randf() * TAU, randf_range(-0.07, 0.07)))
		var b := randf_range(0.35, 0.65)
		var p := on_ground(Vector3(i + 0.5, 0, j + 0.5) + out * 0.7 + side * randf_range(-0.6, 0.6))
		bx.add(p + Vector3(0, b * 0.25, 0), Vector3(b, b * 0.8, b * 0.9), Boxes.jit(ROCK.darkened(0.1), 0.08), Boxes.ROCK, Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.4, 0.4)))


func _cactus(bx: Boxes, x: float, z: float, y := 0.0) -> float:
	var hgt := randf_range(2.0, 2.6)
	var base := Transform3D(Basis(Vector3.UP, randf() * TAU), Vector3(x, y, z))
	for e in [[0, hgt / 2, 0, 0.34, hgt, 0.34], [0, hgt + 0.04, 0, 0.24, 0.08, 0.24], [-0.3, 0.95, 0, 0.3, 0.2, 0.2],
			[-0.42, 1.32, 0, 0.2, 0.62, 0.2], [0.28, 1.3, 0, 0.26, 0.18, 0.18], [0.38, 1.6, 0, 0.18, 0.5, 0.18]]:
		bx.add_xf(base * Transform3D(Basis.from_scale(Vector3(e[3], e[4], e[5])), Vector3(e[0], e[1], e[2])), CACTUS, Boxes.CACTUS)
	bx.add_xf(base * Transform3D(Basis.from_scale(Vector3(0.1, 0.07, 0.1)), Vector3(0, hgt + 0.1, 0)), Color(1.0, 0.45, 0.55))
	return hgt


func _tower(bx: Boxes, c: Vector3) -> void:
	var wood := Color(0.47, 0.33, 0.21)
	var beam := Color(0.41, 0.28, 0.17)
	var cut := Color(0.62, 0.46, 0.3)   # end grain
	for l in [Vector2(-0.85, -0.85), Vector2(0.85, -0.85), Vector2(-0.85, 0.85), Vector2(0.85, 0.85)]:
		var at := c + Vector3(l.x, 0, l.y)
		Houses._bar(bx, at - Vector3.UP * 0.1, at + Vector3.UP * 4.1, 0.115, 0.098, wood, Boxes.OLDWOOD, 10, 0)
		Houses._bar(bx, at - Vector3.UP * 0.1, at + Vector3.UP * 0.13, 0.19, 0.165, Color(0.6, 0.52, 0.44), Boxes.STONE, 8, 2)
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.18, 4.2, 0.18)
		_shape(bs, c + Vector3(l.x, 2.1, l.y))
	for s in 4:   # each side: two logs across and iron rods crossed between them
		var out := Vector3(Houses.DIRS[s].x, 0, Houses.DIRS[s].y) * 0.85
		var along := Vector3(out.z, 0, out.x)
		var up := 0.0 if s < 2 else 0.05
		for y in [1.3, 2.8]:
			Houses._bar(bx, c + out - along * 1.24 + Vector3.UP * (y + up), c + out + along * 1.24 + Vector3.UP * (y + up), 0.062, 0.056, beam, Boxes.OLDWOOD, 8, 3, cut)
		for q in [[0.25, 1.25], [1.42, 2.72], [2.95, 4.02]]:
			for sd in [-1.0, 1.0]:
				Houses._bar(bx, c + out * (1.0 + sd * 0.02) - along * sd * 0.94 + Vector3.UP * q[0], c + out * (1.0 + sd * 0.02) + along * sd * 0.94 + Vector3.UP * q[1], 0.02, 0.02, IRON, Boxes.METAL, 5, 0)
	# the platform: two beams, joists, and boards no two of a length
	for x in [-0.85, 0.85]:
		bx.add(c + Vector3(x, 4.07, 0), Vector3(0.15, 0.14, 2.5), beam, Boxes.OLDWOOD)
	for k in 5:
		bx.add(c + Vector3(0, 4.175, -1.05 + k * 0.525), Vector3(2.46, 0.09, 0.09), Boxes.dark(beam, 0.9), Boxes.OLDWOOD)
	for k in 11:
		bx.add(c + Vector3(-1.13 + k * 0.226, 4.262 + k % 2 * 0.008, (k * 7 % 5 - 2) * 0.012), Vector3(0.212, 0.07, 2.5 + (k * 3 % 5) * 0.03), Boxes.dark(wood, 0.86 + (k * 5 % 7) * 0.045), Boxes.OLDWOOD)
	# the tank: staves, a little narrower at the top, in iron hoops
	var tub := Houses._tile(bx, c)
	tub.add_staves(c, [[4.3, 1.14], [5.6, 1.1], [6.95, 1.06]], 24, Color(0.62, 0.44, 0.28), Boxes.OLDWOOD, 0.13, 5)
	for y: float in [4.42, 4.78, 5.24, 5.82, 6.5]:
		var r := lerpf(1.14, 1.06, (y - 4.3) / 2.65)
		tub.add_hoop(c, y, r, y + 0.065, r - 0.002, 0.018, 24, IRON)
	# the roof: shingles in rings, each lapping over the one below
	var line := PackedVector2Array([Vector2(1.0, 6.9), Vector2(1.33, 6.83)])
	var vs := PackedFloat32Array([0.5, 0.5])
	for k in 5:
		var r0 := 1.35 - k * 0.265
		line.append(Vector2(r0, 6.862 + k * 0.215))
		line.append(Vector2(maxf(r0 - 0.29, 0.02), 6.862 + k * 0.215 + 0.215))
		vs.append_array([2.0 + k, 2.05 + k, 2.0 + k, 2.98 + k])
	var ring := []
	for k in 21:
		ring.append([c, Vector3(cos(TAU * k / 20.0), 0, sin(TAU * k / 20.0)), Vector3.UP])
	tub.add_sweep(ring, line, Boxes.dark(ROOF, 1.12), Boxes.SHINGLES, false, false, vs)
	if tub != bx:
		tub.lift = 0.0
	Houses._turn(bx, c, [[7.8, 0.11], [7.95, 0.09], [7.98, 0.045], [8.05, 0.04], [8.1, 0.085], [8.18, 0.085], [8.25, 0.03]], beam, Boxes.OLDWOOD, 10)
	# the pipe down out of it, its spout over the road and the chain that opens it
	var pts := [Vector3(0.35, 4.3, 0.2), Vector3(0.35, 3.62, 0.2), Vector3(0.42, 3.46, 0.2), Vector3(0.58, 3.38, 0.2), Vector3(1.2, 3.26, 0.2), Vector3(1.36, 3.16, 0.2), Vector3(1.42, 2.98, 0.2)]
	for k in pts.size() - 1:
		Houses._bar(bx, c + pts[k], c + pts[k + 1], 0.062, 0.062, IRON, Boxes.METAL, 9, 2 if k == pts.size() - 2 else 0)
	for q in [[pts[1] + Vector3.UP * 0.1, pts[1] + Vector3.UP * 0.17], [pts[5].lerp(pts[6], 0.8), pts[6]]]:
		Houses._bar(bx, c + q[0], c + q[1], 0.082, 0.082, Boxes.dark(IRON, 0.8), Boxes.METAL, 9)
	Houses._bar(bx, c + Vector3(1.12, 4.2, 0.28), c + Vector3(1.12, 2.45, 0.28), 0.009, 0.009, IRON, Boxes.METAL, 4, 0)
	Houses._turn(bx, c + Vector3(1.12, 2.38, 0.28), [[0.0, 0.02], [0.03, 0.04], [0.08, 0.03], [0.1, 0.012]], wood, Boxes.OLDWOOD, 7)
	# a ladder up the back
	for z in [-0.2, 0.2]:
		Houses._bar(bx, c + Vector3(-1.24, -0.05, z), c + Vector3(-1.29, 4.75, z), 0.027, 0.024, wood, Boxes.OLDWOOD, 6, 2)
	for k in 13:
		var p := c + Vector3(-1.244 - k * 0.0035, 0.32 + k * 0.33, 0)
		Houses._bar(bx, p + Vector3(0, 0, -0.235), p + Vector3(0, 0, 0.235), 0.016, 0.016, cut, Boxes.OLDWOOD, 5, 0)
