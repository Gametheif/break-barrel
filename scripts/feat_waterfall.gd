extends RefCounted
## Set piece: a waterfall. Water spills out of a cleft high on the canyon rock, falls down the face in a
## sheet and lands in a shallow pool (wading depth, no collision: you walk through it, even behind the
## fall), with foam, mist and spray where it hits, wet dark rock round it, and often a little stream
## that runs a few cells out into the sand and soaks away.
##
## Map chars: "~" pool, "w" stream. Both are solid to the generator (so no cover, jugs or outlaws are put
## in the water, and the 2-wide route is checked without them) but have no collision in the level.
##
## Data: rock (Vector2i, the left/top of the two rock cells the water falls down), d (rock -> open),
## t (along the face), pool (cells), stream (cells, in flow order), h (lip height, m).
## Drawn with shaders/waterfall.gdshader (one material per part, see PART_*).

const POOL := "~"
const STREAM := "w"
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

# shader parts
const PART_FALL := 0
const PART_POOL := 1
const PART_STREAM := 2
const PART_WET := 3
const PART_FOAM := 4
const PART_PUFFS := 5

const WET_ROCK := Color(0.42, 0.25, 0.18)
const DARK := Color(0.12, 0.08, 0.06)

static var shader: Shader


# ------------------------------------------------------------------------------------- generator

static func place(gen: LevelGen) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.map_seed * 7919 + 3
	var cands := []
	for j in range(3, gen.mh - 3):
		for i in range(1, LevelGen.W - 1):
			for d: Vector2i in DIRS:
				var t := Vector2i(absi(d.y), absi(d.x))
				var r := Vector2i(i, j)
				if _at(gen, r + d) != "." or _at(gen, r + t + d) != ".":
					continue   # (cheap test first: most cells are nowhere near a face)
				var ok := true
				for a in 2:
					var rc := r + t * a
					if not _rock(gen, rc) or not _rock(gen, rc - d) or not _rock(gen, rc - d * 2) \
							or not _open(gen, rc + d) or not _open(gen, rc + d * 2):
						ok = false
						break
				if not ok:
					continue
				var c := Vector2(r + t) + Vector2(d) * 1.5
				var sp: int = gen.spine.get(clampi(roundi(c.y), 1, gen.mh - 2), LevelGen.W / 2)
				var score := minf(absf(c.x - sp), 9.0)
				for p: Vector2i in gen.pockets:
					if Vector2(p).distance_to(c) < 2.6:
						score += 6.0
				if d.y != 0:
					score -= 2.0   # a fall facing north/south is seen side-on from the road: less good
				for b in range(1, 6):   # room in front of it to see it from, not hemmed in by buildings
					for a in range(-2, 4):
						var q := _at(gen, r + t * a + d * b)
						if q in ["#", "R"]:
							score -= 1.5
						elif q == ".":
							score += 0.25
				cands.append([score + rng.randf() * 3.0, r, d, t])
	cands.sort_custom(func(a, b): return a[0] > b[0])
	for k in mini(cands.size(), 10):
		var r: Vector2i = cands[k][1]
		var d: Vector2i = cands[k][2]
		var t: Vector2i = cands[k][3]
		var pool: Array[Vector2i] = []
		for a in 2:
			for b in 2:
				pool.append(r + t * a + d * (b + 1))
		for e: Vector2i in [r - t + d, r + t * 2 + d]:
			if _open(gen, e):
				pool.append(e)
		if rng.randf() < 0.6 and _open(gen, r + d * 3) and _open(gen, r + t + d * 3):
			pool.append(r + d * 3)
			pool.append(r + t + d * 3)
		var stream := _stream(gen, rng, pool, d, t)
		for s in [stream, []]:
			if _claim(gen, pool, s):
				return {"rock": r, "d": d, "t": t, "pool": pool, "stream": s, "h": snappedf(rng.randf_range(6.6, 7.8), 0.1)}
	return {}


static func _at(gen: LevelGen, p: Vector2i) -> String:
	if p.x < 0 or p.y < 0 or p.x >= LevelGen.W or p.y >= gen.mh:
		return "#"
	return gen.g[p.y][p.x]


static func _rock(gen: LevelGen, p: Vector2i) -> bool:
	return p.x <= 0 or p.x >= LevelGen.W - 1 or _at(gen, p) == "^"


## Open sand the water may cover: not the reserved path, a town wall row, the start or the tower.
static func _open(gen: LevelGen, p: Vector2i) -> bool:
	if _at(gen, p) != "." or gen.res.has(p) or gen.gates.has(p.y) or p.y >= gen.start.y - 3:
		return false
	for dj in range(-2, 3):
		for di in range(-2, 3):
			if _at(gen, p + Vector2i(di, dj)) == "T":
				return false
	return true


## A little stream out of the pool: from the pool's far edge, away from the rock, wandering sideways,
## 2-5 cells; it stops a cell short of the reserved path.
static func _stream(gen: LevelGen, rng: RandomNumberGenerator, pool: Array[Vector2i], d: Vector2i, t: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if rng.randf() < 0.25:
		return out
	var far := pool[0]
	for p in pool:
		var ahead := Vector2(p - far).dot(Vector2(d))
		if ahead > 0.0 or (ahead == 0.0 and rng.randf() < 0.5):
			far = p
	var c := far
	var want := rng.randi_range(2, 5)
	var taken := {}
	for p in pool:
		taken[p] = true
	for n in want:
		var step := d
		if n > 0 and rng.randf() < 0.4:
			step = t if rng.randf() < 0.5 else -t
		var nx := c + step
		if not _open(gen, nx) or taken.has(nx):
			nx = c + d
		if not _open(gen, nx) or taken.has(nx):
			break
		var near_path := false
		for dj in range(-1, 2):
			for di in range(-1, 2):
				near_path = near_path or gen.res.has(nx + Vector2i(di, dj))
		if near_path:
			break
		out.append(nx)
		taken[nx] = true
		c = nx
	return out


## Writes the water cells and keeps them only if the 2-wide route to the tower survives.
static func _claim(gen: LevelGen, pool: Array, stream: Array) -> bool:
	var cells := []
	for p in pool:
		cells.append([p, POOL])
	for p in stream:
		cells.append([p, STREAM])
	for c in cells:
		gen.g[c[0].y][c[0].x] = c[1]
		if not gen.walk.is_empty():
			gen.walk[c[0].y * LevelGen.W + c[0].x] = 0
	if gen._route_ok():
		return true
	for c in cells:
		gen.g[c[0].y][c[0].x] = "."
		gen.walk[c[0].y * LevelGen.W + c[0].x] = 1
	return false


# ------------------------------------------------------------------------------------- level

static func build(lv: Level, data: Dictionary, bx: ChunkBoxes, glow: ChunkBoxes) -> void:
	if shader == null:
		shader = load("res://shaders/waterfall.gdshader")
	var r: Vector2i = data.rock
	var dv: Vector2i = data.d
	var tv: Vector2i = data.t
	var h: float = data.h
	var D := Vector3(dv.x, 0, dv.y)
	var T := Vector3(tv.x, 0, tv.y)
	var basis := Basis(T, Vector3.UP, D)   # x along the face, z out of the rock
	if basis.determinant() < 0.0:
		basis = Basis(-T, Vector3.UP, D)
	var F := Vector3(r.x + 0.5, 0, r.y + 0.5) + D * 0.5 + T * 0.5   # foot of the face, middle of the fall
	var pool: Array = data.pool
	var stream: Array = data.stream
	var root := Node3D.new()
	root.name = "Waterfall"
	lv.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = r.x * 131 + r.y * 7 + 5

	# --- the rock: a buttress of wet rock in front of the canyon face, a cleft the water comes out of,
	# and a lip it pours over (turned a hair, so no face of it is flush with the canyon's columns)
	var at := func(o: Vector3) -> Vector3: return F + basis * o
	var rk := func(o: Vector3, s: Vector3, col: Color, tilt: float) -> void:
		var b := basis * Basis(Vector3.UP, rng.randf_range(-tilt, tilt)) * Basis(Vector3.RIGHT, rng.randf_range(-tilt, tilt) * 0.5)
		bx.add_xf(Transform3D(b * Basis.from_scale(s), at.call(o)), Boxes.jit(col, 0.05), Boxes.ROCK)
	var wet := WET_ROCK
	var dry := Level.ROCK.darkened(0.05)
	rk.call(Vector3(0, h * 0.3, -0.3), Vector3(2.5, h * 0.6, 0.9), wet, 0.02)                  # behind the fall, low
	rk.call(Vector3(0, h * 0.78, -0.34), Vector3(2.3, h * 0.42, 0.85), wet.lerp(dry, 0.3), 0.02)
	rk.call(Vector3(-1.45, h * 0.42, -0.25), Vector3(0.8, h * 0.84, 1.0), wet.lerp(dry, 0.45), 0.06)   # cheeks
	rk.call(Vector3(1.45, h * 0.47, -0.22), Vector3(0.85, h * 0.94, 1.05), wet.lerp(dry, 0.4), 0.06)
	rk.call(Vector3(-0.95, h + 0.45, -0.05), Vector3(0.75, 1.3, 0.9), dry, 0.1)               # round the cleft
	rk.call(Vector3(0.95, h + 0.55, -0.02), Vector3(0.7, 1.5, 0.95), dry, 0.1)
	rk.call(Vector3(0, h + 1.25, -0.2), Vector3(2.2, 0.7, 1.1), dry, 0.05)                    # lintel
	rk.call(Vector3(0, h + 0.5, -0.31), Vector3(1.25, 0.95, 0.5), DARK, 0.0)                 # the cleft (dark)
	rk.call(Vector3(0, h, 0.32), Vector3(1.8, 0.32, 0.95), wet, 0.03)                         # the lip
	rk.call(Vector3(0.1, h - 0.4, 0.12), Vector3(1.4, 0.5, 0.6), wet, 0.05)
	for k in 5:   # wet boulders at the foot, either side of the fall
		var sgn := -1.0 if k % 2 == 0 else 1.0
		var s := rng.randf_range(0.45, 0.85)
		rk.call(Vector3(sgn * rng.randf_range(1.0, 1.6), s * 0.35, rng.randf_range(0.2, 0.7)), Vector3(s, s * rng.randf_range(0.6, 1.1), s * 0.9), wet.darkened(0.1), 0.5)
	var cs := BoxShape3D.new()   # collision for the buttress (the canyon rock behind has its own)
	cs.size = Vector3(3.4, h + 1.6, 1.1)
	var col := CollisionShape3D.new()
	col.shape = cs
	col.transform = Transform3D(basis, at.call(Vector3(0, (h + 1.6) / 2.0, -0.4)))
	lv.body.add_child(col)

	# --- the pool rim: wet stones half sunk in the sand, reeds; and a couple of stones in the water
	var in_pool := {}
	for p: Vector2i in pool:
		in_pool[p] = true
	for p: Vector2i in pool:
		for e: Vector2i in DIRS:
			var n := p + e
			if in_pool.has(n) or lv.is_rock(n.x, n.y) or rng.randf() < 0.5:
				continue
			var s := rng.randf_range(0.16, 0.3)
			var pos := Vector3(p.x + 0.5, 0, p.y + 0.5) + Vector3(e.x, 0, e.y) * rng.randf_range(0.42, 0.6) + Vector3(e.y, 0, e.x) * rng.randf_range(-0.35, 0.35)
			_stone(bx, rng, pos, s, wet.darkened(0.15))
			if rng.randf() < 0.35:
				_reeds(bx, rng, pos + Vector3(e.x, 0, e.y) * 0.25)
	for k in 2:
		var p: Vector2i = pool[rng.randi_range(0, pool.size() - 1)]
		_stone(bx, rng, Vector3(p.x + rng.randf_range(0.3, 0.7), 0, p.y + rng.randf_range(0.3, 0.7)), rng.randf_range(0.25, 0.4), wet.darkened(0.2))

	# --- water
	var impact := at.call(Vector3(0, 0, 1.0)) as Vector3
	_mesh(root, _fall(at, h), PART_FALL, 2, impact)
	_mesh(root, _ribbon([at.call(Vector3(0, h + 0.19, -0.1)), at.call(Vector3(0, h + 0.19, 0.78))], 1.2, 1.35, false), PART_STREAM, 1, impact)
	_mesh(root, _field(lv, pool, [], 0.5, 0.05, true), PART_POOL, 0, impact)
	_mesh(root, _field(lv, pool, stream, 1.0, 0.025, false), PART_WET, -1, impact)
	if not stream.is_empty():
		var pts: Array[Vector3] = []
		var first: Vector2i = stream[0]
		var back := first
		for e: Vector2i in DIRS:
			if in_pool.has(first + e):
				back = first + e
		pts.append(Vector3(back.x + 0.5, 0.04, back.y + 0.5))
		for p: Vector2i in stream:
			pts.append(Vector3(p.x + 0.5, 0.04, p.y + 0.5))
		_mesh(root, _ribbon(_chaikin(_chaikin(pts)), 0.75, 0.2, true), PART_STREAM, 0, impact)
	_mesh(root, _quad(impact + D * 0.25 + Vector3(0, 0.07, 0), basis, Vector2(2.0, 1.8)), PART_FOAM, 1, impact)
	_mesh(root, _puffs(rng, at, basis, h), PART_PUFFS, 3, impact, 8.0)

	# --- sound (the audio area makes it; silent until then)
	if Sfx.streams.has("waterfall"):
		var snd := AudioStreamPlayer3D.new()
		snd.stream = Sfx.streams["waterfall"]
		snd.position = impact + Vector3(0, 1.5, 0)
		snd.unit_size = 5.0
		snd.max_distance = 45.0
		snd.volume_db = -3.0
		root.add_child(snd)
		snd.finished.connect(snd.play)
		snd.play()


static func _stone(bx: Boxes, rng: RandomNumberGenerator, pos: Vector3, s: float, col: Color) -> void:
	var size := Vector3(s * rng.randf_range(0.9, 1.4), s * rng.randf_range(0.5, 0.8), s)
	bx.add(pos + Vector3(0, size.y * 0.25, 0), size, Boxes.jit(col, 0.08), Boxes.ROCK,
			Vector3(rng.randf_range(-0.25, 0.25), rng.randf() * TAU, rng.randf_range(-0.25, 0.25)))


static func _reeds(bx: Boxes, rng: RandomNumberGenerator, pos: Vector3) -> void:
	for k in rng.randi_range(3, 6):
		var hh := rng.randf_range(0.45, 1.1)
		var o := Vector3(rng.randf_range(-0.18, 0.18), 0, rng.randf_range(-0.18, 0.18))
		var col := Color(0.42, 0.55, 0.24).lerp(Color(0.62, 0.58, 0.3), rng.randf())
		bx.add(pos + o + Vector3(0, hh / 2.0, 0), Vector3(0.04, hh, 0.04), Boxes.jit(col, 0.08), Boxes.PLAIN,
				Vector3(rng.randf_range(-0.25, 0.25), rng.randf() * TAU, rng.randf_range(-0.25, 0.25)))


static func _mesh(root: Node3D, m: ArrayMesh, part: int, prio: int, impact: Vector3, margin := 1.0) -> void:
	if m == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("part", part)
	mat.set_shader_parameter("impact", impact)
	mat.render_priority = prio
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = margin
	root.add_child(mi)


## The falling sheet: two layers (back, front), each a curved ribbon from the lip down to the pool,
## leaving the lip a little outward and widening as it falls. UV: x across (0..1), y metres down.
## COLOR: r layer (0 back, 1 front), g how far down (0..1).
static func _fall(at: Callable, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 18
	const M := 6
	var top := h + 0.12
	for layer in 2:
		var rows := []
		var dist := 0.0
		var prev := Vector3.ZERO
		for k in N + 1:
			var s := float(k) / N
			var drop := top * s
			var out := 0.78 + 0.17 * sqrt(drop) + (0.05 if layer == 1 else -0.04)
			var w := (1.45 + 0.45 * s) * (1.0 if layer == 1 else 0.92)
			var row := []
			for m in M + 1:
				var u := float(m) / M
				row.append(at.call(Vector3((u - 0.5) * w, top - drop, out + sin(u * 9.0 + layer) * 0.03)))
			var mid: Vector3 = row[3]
			if k > 0:
				dist += mid.distance_to(prev)
			prev = mid
			rows.append([row, dist, s])
		for k in N:
			for m in M:
				var q := [[k, m], [k, m + 1], [k + 1, m + 1], [k + 1, m]]
				for idx in [0, 1, 2, 0, 2, 3]:
					var kk: int = q[idx][0]
					var mm: int = q[idx][1]
					st.set_color(Color(layer, rows[kk][2], 0, 1))
					st.set_uv(Vector2(float(mm) / M, rows[kk][1]))
					st.set_normal(Vector3.UP)
					st.add_vertex(rows[kk][0][mm])
	return st.commit()


## A flat strip along points (y from the points): width w0 at the start to w1 at the end. UV: x across,
## y metres along. COLOR.a fades in at the start and (fade_end) out at the end.
static func _ribbon(pts: Array, w0: float, w1: float, fade_end: bool) -> ArrayMesh:
	if pts.size() < 2:
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lefts := []
	var rights := []
	var dists := []
	var dist := 0.0
	for k in pts.size():
		var a: Vector3 = pts[maxi(k - 1, 0)]
		var b: Vector3 = pts[mini(k + 1, pts.size() - 1)]
		var dir := (b - a)
		dir.y = 0.0
		dir = dir.normalized()
		var side := Vector3(-dir.z, 0, dir.x)
		if k > 0:
			dist += (pts[k] as Vector3).distance_to(pts[k - 1])
		var s := float(k) / (pts.size() - 1)
		var w := lerpf(w0, w1, s) * (1.0 + 0.15 * sin(k * 1.7))
		lefts.append(pts[k] - side * w * 0.5)
		rights.append(pts[k] + side * w * 0.5)
		dists.append(dist)
	for k in pts.size() - 1:
		var q := [[k, 0], [k, 1], [k + 1, 1], [k + 1, 0]]
		for idx in [0, 1, 2, 0, 2, 3]:
			var kk: int = q[idx][0]
			var side: int = q[idx][1]
			var s := float(kk) / (pts.size() - 1)
			var a := minf(1.0, s * 6.0 + 0.4) * (1.0 - smoothstep(0.6, 1.0, s) if fade_end else 1.0)
			st.set_color(Color(1, 1, 1, a))
			st.set_uv(Vector2(side, dists[kk]))
			st.set_normal(Vector3.UP)
			st.add_vertex(rights[kk] if side == 1 else lefts[kk])
	return st.commit()


static func _chaikin(pts: Array[Vector3]) -> Array[Vector3]:
	var out: Array[Vector3] = [pts[0]]
	for k in pts.size() - 1:
		out.append(pts[k].lerp(pts[k + 1], 0.25))
		out.append(pts[k].lerp(pts[k + 1], 0.75))
	out.append(pts[pts.size() - 1])
	return out


## A flat surface over the cells, rounded: a 0.25 m grid, each corner's alpha from how much of the square
## of half-size `reach` round it is water (rock next to the pool counts as water, so it runs under the face).
static func _field(lv: Level, cells: Array, thin: Array, reach: float, y: float, rock_counts: bool) -> ArrayMesh:
	var mem := {}
	for p: Vector2i in cells:
		mem[p] = 1.0
	for p: Vector2i in thin:
		mem[p] = 0.7
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p: Vector2i in mem:
		lo = lo.min(Vector2(p))
		hi = hi.max(Vector2(p) + Vector2.ONE)
	lo -= Vector2.ONE * (reach + 0.25)
	hi += Vector2.ONE * (reach + 0.25)
	var occ := func(x: float, z: float) -> float:
		var sum := 0.0
		const S := 5
		for a in S:
			for b in S:
				var qx := x + (float(a) / (S - 1) - 0.5) * 2.0 * reach
				var qz := z + (float(b) / (S - 1) - 0.5) * 2.0 * reach
				var c := Vector2i(floori(qx), floori(qz))
				if mem.has(c):
					sum += mem[c]
				elif rock_counts and lv.is_rock(c.x, c.y):
					for e: Vector2i in DIRS:
						if mem.has(c + e):
							sum += 1.0
							break
		return sum / (S * S)
	const G := 0.25
	var nx := ceili((hi.x - lo.x) / G)
	var nz := ceili((hi.y - lo.y) / G)
	var al := PackedFloat32Array()
	al.resize((nx + 1) * (nz + 1))
	for b in nz + 1:
		for a in nx + 1:
			var o: float = occ.call(lo.x + a * G, lo.y + b * G)
			al[b * (nx + 1) + a] = smoothstep(0.3, 0.62, o) if rock_counts else smoothstep(0.0, 0.4, o)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for b in nz:
		for a in nx:
			var q := [[a, b], [a + 1, b], [a + 1, b + 1], [a, b + 1]]
			var mx := 0.0
			for c in q:
				mx = maxf(mx, al[c[1] * (nx + 1) + c[0]])
			if mx <= 0.01:
				continue
			any = true
			for idx in [0, 2, 1, 0, 3, 2]:
				var aa: int = q[idx][0]
				var bb: int = q[idx][1]
				st.set_color(Color(1, 1, 1, al[bb * (nx + 1) + aa]))
				st.set_uv(Vector2(lo.x + aa * G, lo.y + bb * G))
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(lo.x + aa * G, y, lo.y + bb * G))
	return st.commit() if any else null


static func _quad(c: Vector3, basis: Basis, size: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cs := [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]
	for idx in [0, 2, 1, 0, 3, 2]:
		var k: Vector2 = cs[idx]
		st.set_uv(k + Vector2(0.5, 0.5))
		st.set_color(Color.WHITE)
		st.set_normal(Vector3.UP)
		st.add_vertex(c + basis.x * k.x * size.x + basis.z * k.y * size.y)
	return st.commit()


## Billboards animated in the shader: mist puffs rising off the impact, and spray drops thrown out of
## it in arcs. Each quad: VERTEX its start point, UV2 its corner (-0.5..0.5), NORMAL its velocity,
## COLOR r phase, g size, b kind (0 mist, 1 spray).
static func _puffs(rng: RandomNumberGenerator, at: Callable, basis: Basis, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cs := [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]
	var add := func(p: Vector3, v: Vector3, phase: float, size: float, kind: float) -> void:
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_uv(Vector2(0, 0))
			st.set_uv2(cs[idx])
			st.set_color(Color(phase, size, kind, 1))
			st.set_normal(v)
			st.add_vertex(p)
	for k in 14:   # mist at the foot
		var p: Vector3 = at.call(Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(0.0, 0.4), rng.randf_range(0.7, 1.4)))
		add.call(p, basis * Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(0.2, 0.6)), rng.randf(), rng.randf_range(0.55, 1.0), 0.0)
	for k in 5:    # a little mist up the fall
		var p: Vector3 = at.call(Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.8, h * 0.6), 1.0))
		add.call(p, basis * Vector3(0, -0.4, 0.25), rng.randf(), rng.randf_range(0.6, 1.0), 0.0)
	for k in 46:   # spray
		var p: Vector3 = at.call(Vector3(rng.randf_range(-0.8, 0.8), 0.1, rng.randf_range(0.8, 1.2)))
		var v: Vector3 = basis * Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(1.6, 3.4), rng.randf_range(0.2, 1.6))
		add.call(p, v, rng.randf(), rng.randf_range(0.05, 0.1), 1.0)
	return st.commit()
