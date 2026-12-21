extends RefCounted
## Waterfall set piece (scripts/feat_waterfall.gd).
## Generator checks run on any map. Build checks and pictures need a canyon that has the waterfall:
##   tests/run.ps1 -GodotArgs '--path','.','--','--autotest','--seed=7','--features=waterfall','--area=feat_waterfall','--shot=C:/x/wf.png'

const FW := preload("res://scripts/feat_waterfall.gd")


func tests(t, m, p) -> void:
	# placed on (nearly) every canyon that picks it, and the map stays playable
	var tried := 0
	var placed := 0
	var bad := ""
	var t0 := Time.get_ticks_msec()
	for s in range(1, 400):
		if tried >= 30:
			break
		if not ("waterfall" in Features.pick(s)):
			continue
		tried += 1
		var out := LevelGen.generate(s)
		var why := LevelGen.validate(out.rows)
		if why != "" or int(out.tries) < 0:
			bad = "seed %d: %s" % [s, why]
		for d: Dictionary in out.get("features", []):
			if d.name != "waterfall":
				continue
			placed += 1
			var ok := true
			for c: Vector2i in d.pool:
				ok = ok and String(out.rows[c.y])[c.x] == FW.POOL
			for c: Vector2i in d.stream:
				ok = ok and String(out.rows[c.y])[c.x] == FW.STREAM
			var r: Vector2i = d.rock
			ok = ok and String(out.rows[r.y])[r.x] == "^" and String(out.rows[r.y + d.t.y])[r.x + d.t.x] == "^"
			if not ok and bad == "":
				bad = "seed %d: water cells not on the map / no rock behind" % s
	t.check("waterfall_placed", tried > 0 and placed >= tried * 0.9 and bad == "",
		"placed %d of %d canyons %dms %s" % [placed, tried, Time.get_ticks_msec() - t0, bad])

	var d := _data()
	if d.is_empty():
		print("  (no waterfall in this canyon: run with --seed=N --features=waterfall for the build checks)")
		return
	var lv: Level = G.level
	t.check("waterfall_built", lv.get_node_or_null("Waterfall") != null and lv.get_node("Waterfall").get_child_count() >= 5)
	# the pool is wading water: no collision in it, you stand on the sand under it
	var free := true
	for c: Vector2i in d.pool + d.stream:
		var hit := G.ray(Vector3(c.x + 0.5, lv.cell_y(c) + 2.0, c.y + 0.5), Vector3(c.x + 0.5, lv.cell_y(c) - 0.5, c.y + 0.5), G.L_WORLD)
		if not hit.is_empty() and hit.position.y > lv.cell_y(c) + 0.05:
			free = false
	t.check("waterfall_pool_walkable", free)
	var c0: Vector2i = d.pool[2]
	p.reset(lv.on_ground(Vector3(c0.x + 0.5, 0.0, c0.y + 0.5)))
	await t.frames(20)
	t.check("waterfall_wade", absf(p.global_position.y - lv.cell_y(c0)) < 0.2 and Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(c0.x + 0.5, c0.y + 0.5)) < 0.2,
		"at %s" % p.global_position)


func shots(t, m, p, path: String) -> void:
	var d := _data()
	if d.is_empty():
		return
	var D := Vector3(d.d.x, 0, d.d.y)
	var T := Vector3(d.t.x, 0, d.t.y)
	var F := Vector3(d.rock.x + 0.5, 0, d.rock.y + 0.5) + D * 0.5 + T * 0.5
	for c in G.cowboys():
		c.cd = 99.0
	# (flying, so the high view stays up)
	for v in [["front", D * 6.0 + T * 1.0, 0.3], ["close", D * 3.5 - T * 1.2, 0.2], ["side", D * 2.5 + T * 4.0, 0.1],
			["high", D * 5.0 + T * 2.0 + Vector3(0, 4.5, 0), -0.6]]:
		ModMenu.fly = true
		var pos: Vector3 = F + v[1]
		for k in 12:   # move in towards the fall until the camera is out in the open
			var c := Vector2i(floori(pos.x), floori(pos.z))
			if G.level.static_h(c.x, c.y) == 0.0 and not G.level.stacks.has(c):
				break
			pos = pos.lerp(F + D * 1.5 + Vector3(0, pos.y, 0), 0.15)
		_look(p, pos, F + D * 1.0, v[2])
		await t._snap(path, "waterfall_" + v[0], func(): pass, 30)
	ModMenu.fly = false


func _look(p, pos: Vector3, at: Vector3, pitch: float) -> void:
	p.reset(pos)
	var dir := at - pos
	p.yaw = atan2(-dir.x, -dir.z)
	p.rotation.y = p.yaw
	p.pitch = pitch
	p.cam.rotation.x = pitch


func _data() -> Dictionary:
	if G.level == null:
		return {}
	for d: Dictionary in G.level.features:
		if d.name == "waterfall":
			return d
	return {}
