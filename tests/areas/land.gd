extends RefCounted
## The landscape (scripts/rocks.gd, terrain.gd, grass.gd): how long a canyon takes to build, and pictures of the walls from
## the road, a lone column, cactus, the ground and the horizon, all from standing height.
##   --area=land --seed=6 --shot=C:/dir/a.png     (add --view=wall to take only the pictures whose name starts so)


func tests(t, _m, _p) -> void:
	await t.frames(2)
	var ms := []
	for n in 3:   # the same canyon again: only the time matters
		var lv := Level.new()
		lv.map_seed = G.level.map_seed
		var keep: Array = Level.SECTIONS
		G.main.add_child(lv)
		var t0 := Time.get_ticks_usec()
		lv.build()
		ms.append((Time.get_ticks_usec() - t0) / 1000.0)
		Level.SECTIONS = keep
		lv.free()
	ms.sort()
	print("  BUILD ms: %s" % [ms])
	t.check("land_build_time", ms[0] < 8000.0, "%.0f ms" % ms[0])
	_rock_keeps_to_its_cells(t)


## On 8 canyons: the drawn rock stands at most 0.15 m out into open cells, and never further back than half a cell (the
## occluders in Rocks.hide count on that).
func _rock_keeps_to_its_cells(t) -> void:
	var keep: Array = Level.SECTIONS
	var out := 0.0
	var back := 0.0
	var n := 0
	for sd in range(1, 9):
		var gen := LevelGen.generate(sd)
		var lv := Level.new()
		lv.map_seed = sd
		lv.rows = gen.rows
		lv.features = gen.features
		lv.mh = lv.rows.size()
		lv.mw = String(lv.rows[0]).length()
		lv.terrain = Terrain.new(gen.rows, gen.spine, gen.sections, Level.feature_rects(gen.features), sd)
		var r := Rocks.build(lv, ChunkBoxes.new())
		for key: int in r.cols:
			for p: Vector3 in r.cols[key]:
				n += 1
				var c := Vector2i(floori(p.x), floori(p.z))
				var near := INF      # to the nearest cell of the other kind
				for dz in range(-1, 2):
					for dx in range(-1, 2):
						if r.rock(c.x + dx, c.y + dz) != r.rock(c.x, c.y):
							near = minf(near, Vector2(maxf(maxf(c.x + dx - p.x, p.x - c.x - dx - 1), 0.0), maxf(maxf(c.y + dz - p.z, p.z - c.y - dz - 1), 0.0)).length())
				if r.rock(c.x, c.y):
					back = maxf(back, near)
				else:
					out = maxf(out, near)
		lv.free()
	Level.SECTIONS = keep
	t.check("land_rock_keeps_to_its_cells", n > 10000 and out <= 0.151 and back <= 0.5, "%d points, at most %.3f m out and %.3f m back" % [n, out, back])

func shots(t, _m, p, path: String) -> void:
	var lv: Level = G.level
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--view="):
			only = a.substr(7)
	var cam := Camera3D.new()
	cam.far = 300.0
	cam.fov = 75.0
	lv.add_child(cam)
	G.hud.visible = false
	var views := []
	for f in [0.9, 0.72, 0.5, 0.3]:   # on the road, looking up the canyon and at the wall beside it
		var z: float = lv.mh * f
		var x := lv.path_x(z)
		var at := Vector3(x, lv.ground_at(x, z) + 1.65, z)
		views.append(["road%d" % roundi(f * 100), at, Vector3(0.02, 0, 0)])
		views.append(["wall%d" % roundi(f * 100), at, Vector3(0.1, 0.9, 0)])
	# the wall close by: from 3 m in front of a long straight face
	for j in range(lv.mh - 12, 8, -1):
		for i in range(4, lv.mw - 4):
			var ok := true
			for q in range(-2, 3):
				ok = ok and lv.is_rock(i, j + q)
				for w in range(1, 5):
					ok = ok and lv.static_h(i + w, j + q) == 0.0 and not lv.in_feature(Vector2i(i + w, j + q)) and lv.ch(i + w, j + q) in ".gr"
			if ok and views.size() < 9:
				views.append(["close", lv.on_ground(Vector3(i + 4.3, 0, j + 1.5)) + Vector3.UP * 1.65, Vector3(0.12, PI / 2 - 0.35, 0)])
	var lone := Vector2i(-1, -1)
	var cac := Vector2i(-1, -1)
	var road := lv.spawn
	for j in range(2, lv.mh - 2):
		for i in range(2, lv.mw - 2):
			var alone := lv.is_rock(i, j)
			for d: Vector2i in Houses.DIRS:
				alone = alone and lv.static_h(i + d.x, j + d.y) == 0.0
			if alone:
				lone = Vector2i(i, j)
			if lv.ch(i, j) == "C":
				cac = Vector2i(i, j)
	for e in [["lone", lone, 7.0, 0.25], ["cactus", cac, 2.8, -0.1]]:
		var c: Vector2i = e[1]
		if c.x < 0:
			continue
		var mid := Vector3(c.x + 0.5, lv.cell_y(c) + 1.6, c.y + 0.5)
		var best := -1.0
		var pos := mid
		for a in 24:
			var off := Vector3(sin(a * TAU / 24.0), 0, cos(a * TAU / 24.0))
			var hit := G.ray(mid + off * 0.95, mid + off * e[2], G.L_WORLD | G.L_PROP)
			var len_: float = (hit.position - mid).length() - 0.4 if hit else e[2]
			if len_ > best:
				best = len_
				pos = mid + off * len_
		pos.y = lv.ground_at(pos.x, pos.z) + 1.65
		views.append([e[0], pos, Vector3(e[3], atan2(pos.x - mid.x, pos.z - mid.z), 0)])
	for f: Dictionary in lv.features:   # where the rock meets a waterfall
		if f.has("pool"):
			var foot := Vector3(f.rock.x + 0.5 + f.t.x * 0.5, 0, f.rock.y + 0.5 + f.t.y * 0.5)
			var off := Vector3(f.d.x, 0, f.d.y) * 6.0 + Vector3(f.t.x, 0, f.t.y) * 1.5
			views.append(["fall", lv.on_ground(foot + off) + Vector3.UP * 1.65, Vector3(0.2, atan2(off.x, off.z), 0)])
	var hz := lv.mh * 0.62
	var hx := lv.path_x(hz)
	views.append(["horizon", Vector3(hx, lv.ground_at(hx, hz) + 1.65, hz), Vector3(0.3, 0.2, 0)])
	views.append(["horizon_s", Vector3(hx, lv.ground_at(hx, hz) + 1.65, hz), Vector3(0.25, PI, 0)])
	views.append(["ground", Vector3(hx, lv.ground_at(hx, hz) + 1.65, hz), Vector3(-0.6, 0.4, 0)])
	views.append(["air", Vector3(lv.mw / 2.0, 34, lv.mh * 0.8), Vector3(-0.6, 0, 0)])
	views.append(["mesas", Vector3(lv.mw / 2.0, 16, lv.mh * 0.5), Vector3(0.0, 0.5, 0)])
	for v: Array in views:
		if only != "" and not String(v[0]).begins_with(only):
			continue
		cam.global_position = v[1]
		cam.rotation = v[2]
		await t._snap(path, "land_" + v[0], func(): cam.make_current(), 5)
		print("  RENDER %s: draws=%d tris=%d" % [v[0],
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	G.hud.visible = true
	cam.queue_free()
	p.cam.make_current()
