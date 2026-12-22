extends RefCounted
## Stairs area: every flight, inside and outside, is walked from the ground to the roof and down again without a jump, in
## several canyons.
##   --autotest --area=stairs                  (--count: only say how many stairs 40 canyons have)
##   --autotest --area=stairs --pics --shot=C:/x/a.png     pictures (--look=N: canyon N)


func tests(t, m, _p) -> void:
	if "--pics" in OS.get_cmdline_user_args():
		return
	_count(t)
	if "--count" in OS.get_cmdline_user_args():
		return
	var real: Level = G.level
	var secs: Array = Level.SECTIONS
	real.position.y = -200.0   # out of the way: the other canyons stand in the same place
	var bad := []
	var inside := 0
	var outside := 0
	for sd: int in [0, 2, 5, 6, 11]:
		var lv := _level(m, sd)
		await t.frames(2)
		var all := []
		for h: Dictionary in lv.houses:
			for way: Array in _ways(h):
				all.append({"name": "seed %d %s %s" % [sd, h.rect, way[0]], "way": way[1], "y": lv.cell_y(h.rect.position), "k": 1, "top": -9.0, "body": _walker(m, way[1][0], lv.cell_y(h.rect.position))})
				inside += 1 if way[0] == "inside" else 0
				outside += 1 if way[0] == "outside" else 0
		await _walk(t, all)
		for w: Dictionary in all:
			if w.k < w.way.size() or absf(w.top - 3.0) > 0.2:
				bad.append("%s stuck before point %d at %s, highest %.2f" % [w.name, w.k, w.body.position - Vector3.UP * w.y, w.top])
			w.body.free()
		var zf: Array = t.zfight(lv.boxes, Rect2(0, 0, lv.mw, lv.mh), t.hills)
		if zf[0] > 0:
			bad.append("seed %d flicker %s" % [sd, zf[1]])
		G.level = real
		lv.free()
	Level.SECTIONS = secs
	real.position.y = 0.0
	await t.frames(2)
	t.check("stairs_walk_up_and_down", bad.is_empty() and inside >= 5 and outside >= 5, "inside=%d outside=%d %s" % [inside, outside, bad])


## The player's shape and footing, never jumping.
static func _walker(m, at: Vector3, y: float) -> CharacterBody3D:
	var c := CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	c.add_child(cs)
	c.floor_snap_length = 0.25
	c.collision_layer = 0
	c.collision_mask = G.L_WORLD | G.L_PROP
	c.position = Vector3(at.x, maxf(y, G.level.ground_at(at.x, at.z)) + 0.1, at.z)
	m.add_child(c)
	return c


## Everybody walks their way at the same time.
static func _walk(t, all: Array) -> void:
	for i in 480:
		await t.frames(1)
		var busy := false
		for w: Dictionary in all:
			var c: CharacterBody3D = w.body
			if w.k >= w.way.size():
				continue
			busy = true
			var d: Vector3 = (w.way[w.k] - c.position) * Vector3(1, 0, 1)
			if d.length() < 0.12:
				w.k += 1
				continue
			var v := d.normalized() * 5.0 * minf(1.0, d.length() * 3.0 + 0.2)
			c.velocity = Vector3(v.x, c.velocity.y - 0.4, v.z)
			c.move_and_slide()
			w.top = maxf(w.top, c.position.y - w.y)
		if not busy:
			return


## [name, points to walk through] of each flight of a house: onto the roof and back.
static func _ways(h: Dictionary) -> Array:
	var out := []
	if h.stairs >= 0:
		var lo: Vector3 = h.ramp[0]
		var hi: Vector3 = h.ramp[1]
		var up := Vector3(hi.x - lo.x, 0, hi.z - lo.z).normalized()
		var room := -Vector3(Houses.DIRS[h.stairs].x, 0, Houses.DIRS[h.stairs].y)
		var foot := lo - up * 0.43
		var top := hi + up * 0.1
		var from := foot + room * 1.0
		out.append(["inside", [from, foot, top, top + room * 1.0, top, foot, from]])
	if h.has("outer"):
		var o: Dictionary = h.outer
		var hi: Vector3 = h.outer_ramp[1]
		var foot := Vector3(o.foot.x + 0.5, 0, o.foot.y + 0.5)
		var top := hi - Vector3(o.dir.x, 0, o.dir.y) * 0.45
		var roof := top - Vector3(Houses.DIRS[o.side].x, 0, Houses.DIRS[o.side].y) * 1.0
		out.append(["outside", [foot, top, roof, top, foot]])
	return out


func _level(m, sd: int) -> Level:
	var lv := Level.new()
	lv.map_seed = sd
	m.add_child(lv)
	G.level = lv
	lv.build()
	return lv


## How many canyons have stairs of either kind, and what choosing them costs.
func _count(t) -> void:
	var secs: Array = Level.SECTIONS
	var line := ""
	var n_in := 0
	var n_out := 0
	var none := 0
	var ms := 0
	var many := 40 if "--count" in OS.get_cmdline_user_args() else 10
	for sd in range(1, many + 1):
		var gen := LevelGen.generate(sd)
		var lv := Level.new()
		lv.map_seed = sd
		lv.rows = gen.rows
		lv.spine = gen.spine
		lv.features = gen.get("features", [])
		Level.SECTIONS = gen.sections
		lv.mh = lv.rows.size()
		lv.mw = String(lv.rows[0]).length()
		var t0 := Time.get_ticks_msec()
		lv._drop_unenterable()
		ms += Time.get_ticks_msec() - t0
		Houses.plan(lv)
		var a := lv.houses.filter(func(h: Dictionary) -> bool: return h.stairs >= 0).size()
		var b := lv.houses.filter(func(h: Dictionary) -> bool: return h.has("outer")).size()
		n_in += a
		n_out += b
		none += 1 if a + b == 0 else 0
		line += " %d+%d/%d" % [a, b, lv.houses.size()]
		lv.free()
	Level.SECTIONS = secs
	print("  STAIRS inside+outside/houses:", line, "  %d ms a canyon" % (ms / many))
	t.check("stairs_in_canyons", none == 0 and n_out >= many, "%d canyons: inside=%d outside=%d, without any=%d" % [many, n_in, n_out, none])


func shots(t, m, p, path: String) -> void:
	var sd := 2
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--look="):
			sd = a.substr(7).to_int()
	var real: Level = G.level
	var secs: Array = Level.SECTIONS
	real.visible = false
	real.position.y = -200.0
	var lv := _level(m, sd)
	G.hud.visible = false
	var cam := Camera3D.new()
	cam.far = 300.0
	m.add_child(cam)
	await t.frames(5)
	var k := 0
	for h: Dictionary in lv.houses:
		var up := Vector3.UP * lv.cell_y(h.rect.position)
		var views := []
		if h.stairs >= 0:
			var lo: Vector3 = h.ramp[0] + up
			var hi: Vector3 = h.ramp[1] + up
			var d := Vector3(hi.x - lo.x, 0, hi.z - lo.z).normalized()
			var room := -Vector3(Houses.DIRS[h.stairs].x, 0, Houses.DIRS[h.stairs].y)
			views.append(["in%d_foot" % k, lo - d * 0.55 + room * 1.3 + Vector3.UP * 1.7, lo + d * 1.4 + Vector3.UP * 0.7])
			views.append(["in%d_top" % k, hi + room * 1.6 + Vector3.UP * 1.7, lo.lerp(hi, 0.6)])
		if h.has("outer"):
			var lo: Vector3 = h.outer_ramp[0] + up
			var hi: Vector3 = h.outer_ramp[1] + up
			var d := Vector3(hi.x - lo.x, 0, hi.z - lo.z).normalized()
			var n := Vector3(Houses.DIRS[h.outer.side].x, 0, Houses.DIRS[h.outer.side].y)
			views.append(["out%d_side" % k, lo.lerp(hi, 0.4) * Vector3(1, 0, 1) + up + n * 4.5 - d * 1.5 + Vector3.UP * 1.8, lo.lerp(hi, 0.55)])
			views.append(["out%d_foot" % k, lo - d * 1.6 + n * 0.5 + Vector3.UP * 1.7, hi - Vector3.UP * 0.6])
			views.append(["out%d_top" % k, hi - d * 1.2 + Vector3.UP * 1.7, hi + d * 1.2 - n * 1.6])
			views.append(["out%d_down" % k, hi - n * 1.8 + Vector3.UP * 2.2, hi + n * 0.4 - Vector3.UP * 0.2])
		k += 1
		for v: Array in views:
			cam.global_position = v[1]
			cam.look_at(v[2])
			await t._snap(path, v[0], func(): cam.make_current(), 5)
	G.level = real
	lv.queue_free()
	Level.SECTIONS = secs
	real.position.y = 0.0
	real.visible = true
	cam.queue_free()
	G.hud.visible = true
	p.cam.make_current()
