extends RefCounted
## Town area: the looks of buildings, the water tower, barrels, crates and barricades.
##   --autotest --area=town                     triangle budget, flickering faces, and that looks changed nothing you can touch
##   --autotest --area=town --pics --shot=C:/x/a.png      a little show town, one picture per thing (--only=tower,in to pick)

const SHOW := [   # a made-up town square: wooden and adobe houses of all sizes
	"########################################",
	"#......................................#",
	"#...#####....####....###....######.....#",
	"#...#####....####....###....######.....#",
	"#...#####....####....###....######.....#",
	"#...#####....####...........######.....#",
	"#......................................#",
	"#......................................#",
	"#......................................#",
	"#......................................#",
	"#...................S..................#",
	"#......................................#",
	"#......................................#",
	"#......................................#",
	"#......................................#",
	"#......................................#",
	"#...#####....####....###....######.....#",
	"#...#####....####....###....######.....#",
	"#...#####....####....###....######.....#",
	"#............####...........######.....#",
	"#......................................#",
	"########################################"]
const WOODS := [Color(0.62, 0.42, 0.26), Color(0.55, 0.4, 0.3), Color(0.5, 0.33, 0.22)]
const MUDS := [Color(0.88, 0.68, 0.5), Color(0.85, 0.6, 0.45), Color(0.92, 0.78, 0.6)]


func tests(t, m, _p) -> void:
	if "--pics" in OS.get_cmdline_user_args():   # only the pictures
		return
	_budget(t, m)
	_seeds(t, m)
	await t.frames(2)


static func tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(s)
		n += (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
	return n


## Triangles of each kind of thing. The houses are those of SHOW.
func _budget(t, m) -> void:
	var got := show_town(m, 3)
	var lv: Level = got[0]
	var n := 0
	var worst := 0
	var line := ""
	for b: Dictionary in lv.houses:
		var one: int = got[1][b.rect]
		n += one
		worst = maxi(worst, one)
		line += " %dx%d%s=%d" % [b.rect.size.x, b.rect.size.y, "s" if b.stairs >= 0 else "", one]
	var tb := Boxes.new()
	lv._tower(tb, Vector3.ZERO)
	var barrel := tris(Barrel._mesh(false))
	var red := tris(Barrel._mesh(true))
	var bk := Breakable.new()
	bk.setup("crate", Vector2i.ZERO, 0)
	var crate := tris(bk.mi.mesh)
	bk.free()
	var fence := tris(Breakable.fence_mesh)
	print("  TRIS houses avg=%d worst=%d tower=%d barrel=%d red=%d crate=%d fence=%d" % [n / lv.houses.size(), worst, tb.I.size() / 3, barrel, red, crate, fence])
	print("  TRIS each:", line)
	t.check("town_triangle_budget", barrel <= 800 and red <= 900 and crate <= 800 and fence <= 800)
	lv.queue_free()


## Real canyons built over again with other dice for the looks: no flicker, and always the same things to bump into.
func _seeds(t, m) -> void:
	var real: Level = G.level
	var secs: Array = Level.SECTIONS
	var bad := 0
	var ms := 0
	var sig := ""
	var dead := 0
	for sd: int in [6, 6, 11, 12, 13]:
		var lv := Level.new()
		lv.map_seed = sd
		m.add_child(lv)
		G.level = lv
		var t0 := Time.get_ticks_msec()
		seed(sd)   # (wood or adobe is a throw of the shared dice, and only wood gets a tall front so often)
		lv.build()
		var took := Time.get_ticks_msec() - t0
		ms += took
		var zf: Array = t.zfight(lv.boxes, Rect2(0, 0, lv.mw, lv.mh), t.hills)
		bad += zf[0]
		for e in zf[1]:
			print("  ZF seed %d %s" % [sd, e])
		sig += "%d:%s " % [sd, solid(lv)]
		var n := 0
		for c in lv.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).mesh is ArrayMesh:
				n += tris((c as MeshInstance3D).mesh)
				dead += dead_normals((c as MeshInstance3D).mesh, sd, dead < 12)
		print("  LEVEL seed %d: %d triangles, %d ms" % [sd, n, took])
		G.level = real
		lv.free()
	Level.SECTIONS = secs
	print("  SOLID ", sig)
	print("  BUILD %d ms for 5 levels" % ms)
	t.check("town_no_dead_normals", dead == 0, "corners=%d" % dead)
	t.check("town_no_flicker", bad == 0, "faces=%d" % bad)
	var two := sig.split(" ")
	t.check("town_looks_change_nothing_solid", two[0] == two[1], sig)


## Triangles with a corner that faces nowhere, or two corners that face opposite ways: the shader's normalize() gives
## NaN there, which glow (High) blows up into a white ball.
static func dead_normals(mesh: Mesh, sd: int, tell: bool) -> int:
	var bad := 0
	for s in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(s)
		if arr[Mesh.ARRAY_INDEX] == null or arr[Mesh.ARRAY_NORMAL] == null:
			continue
		var P: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var N: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var I: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for k in range(0, I.size(), 3):
			var a := N[I[k]]
			var b := N[I[k + 1]]
			var c := N[I[k + 2]]
			var low := minf(a.dot(b), minf(b.dot(c), c.dot(a)))
			if not (a.length_squared() > 0.5 and b.length_squared() > 0.5 and c.length_squared() > 0.5 and low > -0.98):
				bad += 1
				if tell and bad < 6:
					print("  DEAD seed %d at %s %s %s normals %s %s %s uv %s" % [sd, P[I[k]], P[I[k + 1]], P[I[k + 2]], a, b, c, arr[Mesh.ARRAY_TEX_UV][I[k]]])
	return bad


## A fingerprint of all that can be bumped into: boxes of the level's body, panes, crates and barrels (set pieces left out:
## some of them throw dice of their own).
static func solid(lv: Level) -> int:
	var out := PackedStringArray()
	var own := func(p: Vector3) -> bool: return not lv.in_feature(Vector2i(floori(p.x), floori(p.z)))
	for c in lv.body.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D and own.call(c.position):
			out.append("%s %s" % [((c as CollisionShape3D).shape as BoxShape3D).size.snapped(Vector3.ONE * 0.001), (c as CollisionShape3D).transform.origin.snapped(Vector3.ONE * 0.001)])
	for c in lv.get_children():
		if (c is Glass or c is Breakable or c is Barrel or c is Jug) and own.call(c.position):
			out.append(str((c as Node3D).position.snapped(Vector3.ONE * 0.001)))
	out.sort()
	return hash("\n".join(out))


## Builds SHOW as a level of its own at the origin: [level, triangles by house rect].
func show_town(m, sd: int) -> Array:
	var lv := Level.new()
	lv.map_seed = sd
	lv.rows = SHOW.duplicate()
	lv.mh = SHOW.size()
	lv.mw = String(SHOW[0]).length()
	m.add_child(lv)
	lv.body = StaticBody3D.new()
	lv.add_child(lv.body)
	var comps := Houses.plan(lv)
	var bx := ChunkBoxes.new()
	var glow := ChunkBoxes.new()
	bx.add(Vector3(20, -0.5, 11), Vector3(240, 1, 240), Level.SAND, Boxes.SAND)
	var counts := {}
	var k := 0
	for b: Dictionary in comps:
		var look: Array = [Boxes.SIDING, WOODS[k % 3]] if k % 3 != 1 else [Boxes.ADOBE, MUDS[k % 2]]
		k += 1
		var looks := {}
		for c: Vector2i in b.cells:
			looks[c] = look
		var before := _count(bx)
		Houses.build(lv, bx, glow, looks, [b])
		counts[b.rect] = _count(bx) - before
	lv._tower(bx, Vector3(20, 0, 8))
	for e in [["crate", Vector2i(24, 11), 0], ["crate", Vector2i(24, 11), 1], ["crate", Vector2i(25, 11), 0], ["fence", Vector2i(28, 11), 0], ["fence", Vector2i(29, 11), 0]]:
		var b := Breakable.new()
		b.setup(e[0], e[1], e[2])
		lv.add_child(b)
	for e in [[Vector3(14.5, 0.45, 11.5), false], [Vector3(15.4, 0.45, 11.2), true]]:
		var br := Barrel.new()
		br.explosive = e[1]
		br.freeze = true
		lv.add_child(br)
		br.global_position = e[0]
	var jug := Jug.new()
	jug.position = Vector3(11.5, 0.6, 11.5)
	lv.add_child(jug)
	bx.make(lv, G.level_mat)
	glow.make(lv, G.level_mat, 1.5)
	return [lv, counts]


func _count(bx: ChunkBoxes) -> int:
	var n: int = bx.big.I.size()
	for b: Boxes in bx.tiles.values():
		n += b.I.size()
	return n / 3


func shots(t, m, p, path: String) -> void:
	var only := ""
	var sd := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
		if a.begins_with("--look="):
			sd = a.substr(7).to_int()
	var cam := Camera3D.new()
	cam.far = 300.0
	m.add_child(cam)
	G.hud.visible = false
	var views := []
	var real: Level = G.level
	# the real canyon from the path
	for f in [0.3, 0.55, 0.7, 0.85]:
		var z: float = real.mh * f
		views.append(["street%d" % roundi(f * 100), Vector3(real.path_x(z), real.ground_at(real.path_x(z), z) + 1.7, z), Vector3(real.path_x(z - 9), real.ground_at(real.path_x(z - 9), z - 9) + 2.0, z - 9)])
	await _take(t, cam, views, path, only)
	real.visible = false
	m.get_viewport().use_occlusion_culling = false
	var lv: Level = show_town(m, sd)[0]
	views = [["row_n", Vector3(10, 2.6, 12.5), Vector3(14, 1.6, 5)], ["row_n2", Vector3(30, 2.6, 13), Vector3(27, 1.6, 5)],
		["row_s", Vector3(11, 2.6, 9), Vector3(14, 1.6, 16)], ["row_s2", Vector3(30, 2.6, 9), Vector3(27, 1.6, 16)],
		["top", Vector3(7, 9, 12), Vector3(12, 1.5, 4)],
		["tower", Vector3(25, 3.4, 13.8), Vector3(20, 4.4, 8)], ["tower_low", Vector3(22, 1.6, 10.6), Vector3(20, 5.0, 8)],
		["barrel", Vector3(15.0, 1.1, 12.9), Vector3(14.95, 0.42, 11.4)], ["crate", Vector3(26.1, 1.7, 13.8), Vector3(24.8, 0.8, 11.5)],
		["fence", Vector3(30.2, 1.5, 13.4), Vector3(29, 0.7, 11.5)], ["bottle", Vector3(11.5, 0.75, 12.3), Vector3(11.5, 0.6, 11.5)]]
	var k := 0
	for b: Dictionary in lv.houses:
		var c: Vector2i = b.door[0]
		var d := Vector3(Houses.DIRS[b.door[1]].x, 0, Houses.DIRS[b.door[1]].y)
		var door := Vector3(c.x + 0.5, 1.5, c.y + 0.5) + d * 0.5
		var side := Vector3.UP.cross(d)
		var r: Rect2i = b.rect
		var mid := Vector3(r.position.x + r.size.x / 2.0, 1.2, r.position.y + r.size.y / 2.0)
		views.append(["out%d" % k, door + d * 4.2 + side * 1.6 + Vector3.UP * 0.3, door + Vector3.UP * 0.4])
		views.append(["door%d" % k, door + d * 1.7 + side * 0.7 + Vector3.UP * 0.1, door - Vector3.UP * 0.1])
		var far := Vector3(r.position.x + 0.35, 1.9, r.position.y + 0.35)
		if door.x < mid.x:
			far.x = r.end.x - 0.35
		if door.z < mid.z:
			far.z = r.end.y - 0.35
		views.append(["ina%d" % k, far, Vector3(mid.x, 0.7, mid.z)])
		views.append(["inb%d" % k, Vector3(2 * mid.x - far.x, 1.9, 2 * mid.z - far.z), Vector3(mid.x, 0.7, mid.z)])
		if b.stairs >= 0:
			views.append(["roof%d" % k, Vector3(r.position.x - 1.0, 5.4, r.end.y + 1.0), Vector3(mid.x, 3.0, mid.z)])
		k += 1
	await t.frames(5)
	await _take(t, cam, views, path, only)
	lv.queue_free()
	real.visible = true
	cam.queue_free()
	G.hud.visible = true
	p.cam.make_current()


func _take(t, cam: Camera3D, views: Array, path: String, only: String) -> void:
	for v: Array in views:
		var hit := only == ""
		for o in only.split(",", false):
			hit = hit or String(v[0]).begins_with(o)
		if not hit:
			continue
		cam.global_position = v[1]
		cam.look_at(v[2])
		await t._snap(path, v[0], func(): cam.make_current(), 4)
