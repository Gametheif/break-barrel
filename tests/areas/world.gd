extends RefCounted
## World area: canyon shape, glass in every building's windows, furniture never in the way of stairs.
##   tests/run.ps1 -GodotArgs '--headless','--path','.','--','--autotest','--area=world'


func tests(t, m, p) -> void:
	_canyon_shape(t)
	_way_logic(t)
	_glass_everywhere(t)
	_furniture_clear(t)
	await _explosion_glass_quieter(t, m)
	await t.frames(1)


## Overhead pictures of the canyon (run with --seed=N to see a procedural one) and a closer look at
## the windows of the first building with glass.
func shots(t, m, p, path: String) -> void:
	var lv: Level = G.level
	var cam := Camera3D.new()
	cam.far = 400.0
	lv.add_child(cam)
	var views := [["world_top", Vector3(lv.mw / 2.0, 95, lv.mh / 2.0), Vector3(-PI / 2, 0, 0)],
		["world_south", Vector3(lv.mw / 2.0, 30, lv.mh + 6.0), Vector3(-0.55, 0, 0)],
		["world_mid", Vector3(lv.mw / 2.0, 22, lv.mh * 0.55), Vector3(-0.7, 0, 0)]]
	for f in [0.55, 0.85]:   # at eye height on the path, looking north up the canyon
		var z: float = lv.mh * f
		views.append(["world_ground%d" % roundi(f * 100), Vector3(lv.path_x(z), 1.7, z), Vector3(0.08, 0, 0)])
	var panes: Array = t.get_tree().get_nodes_in_group("glass")
	for k in range(panes.size() - 1, -1, -4):   # a solid building's window with open ground before it
		var g: Node3D = panes[k]
		var n := g.global_transform.basis.z
		if not G.ray(g.global_position + n * 0.3, g.global_position + n * 3.2 + Vector3.UP * 0.3, G.L_WORLD | G.L_PROP):
			views.append(["world_glass", g.global_position + n * 2.6 + Vector3.UP * 0.3, Vector3(-0.1, atan2(n.x, n.z), 0)])
			break
	for v: Array in views:
		cam.global_position = v[1]
		cam.rotation = v[2]
		await t._snap(path, v[0], func(): cam.make_current(), 6)
	cam.queue_free()
	p.cam.make_current()


## Procedural canyons are not rectangles: rock inside the map, the walls wander (many different
## wall columns), the width changes, and every map still plays to the end.
func _canyon_shape(t) -> void:
	var bad := []
	for s in range(1, 13):
		var out := LevelGen.generate(s)
		var rows: Array = out.rows
		var lefts := {}
		var widths := {}
		var rock := 0
		for j in range(1, rows.size() - 1):
			var row := String(rows[j])
			rock += row.count("^")
			var l := 1
			while l < row.length() - 1 and row[l] == "^":
				l += 1
			var r := row.length() - 2
			while r > l and row[r] == "^":
				r -= 1
			lefts[l] = true
			widths[r - l] = true
		var why := LevelGen.validate(rows)
		if why != "" or lefts.size() < 6 or widths.size() < 6 or rock < rows.size() * 8:
			bad.append("seed %d: %s lefts=%d widths=%d rock=%d" % [s, why, lefts.size(), widths.size(), rock])
	t.check("world_canyon_shape", bad.is_empty(), str(bad))


## way_to_stairs on a made-up 5x3 room, stairs along the north wall going up eastwards, door south.
func _way_logic(t) -> void:
	var b := {"rect": Rect2i(0, 0, 5, 3), "stairs": 0, "door": [Vector2i(2, 2), 1],
		"ramp": [Vector3(0.2, 0, 0.675), Vector3(4.8, 3, 0.675)]}
	var foot := Houses.stairs_foot(b)
	var open := Houses.way_to_stairs(b, {})
	var wall := Houses.way_to_stairs(b, {Vector2i(1, 1): true, Vector2i(1, 2): true})   # cuts the west end off
	var side := Houses.way_to_stairs(b, {Vector2i(3, 1): true})
	t.check("world_way_logic", foot.size() == 2 and foot[0] == Vector2i(0, 1) and foot[1] == Vector2i(1, 1) and open and not wall and side,
		"foot=%s open=%s wall=%s side=%s" % [foot, open, wall, side])


## Every building with a window on the open has real glass in it: each building (connected wall
## cells) has Glass panes inside its outline.
func _glass_everywhere(t) -> void:
	var lv: Level = G.level
	var panes: Array = t.get_tree().get_nodes_in_group("glass")
	var seen := {}
	var total := 0
	var bare := []
	for j in lv.mh:
		for i in lv.mw:
			var c0 := Vector2i(i, j)
			if seen.has(c0) or lv.is_rock(i, j) or not (lv.ch(i, j) in ["#", "R"]):
				continue
			var rect := Rect2i(c0, Vector2i.ONE)
			var q: Array[Vector2i] = [c0]
			seen[c0] = true
			var faces := 0
			while not q.is_empty():
				var c: Vector2i = q.pop_back()
				rect = rect.expand(c).expand(c + Vector2i.ONE)
				for d: Vector2i in Houses.DIRS:
					var n := c + d
					if lv.ch(n.x, n.y) in ["#", "R"] and not lv.is_rock(n.x, n.y):
						if not seen.has(n):
							seen[n] = true
							q.append(n)
					elif not lv.is_rock(n.x, n.y):
						faces += 1
			if faces == 0:
				continue
			total += 1
			var area := Rect2(rect.position, rect.size).grow(0.1)
			var has := false
			for g: Node3D in panes:
				if area.has_point(Vector2(g.global_position.x, g.global_position.z)):
					has = true
					break
			if not has:
				bare.append(rect)
	t.check("world_glass_every_building", total > 5 and bare.is_empty() and panes.size() > total * 4,
		"buildings=%d panes=%d without glass=%s" % [total, panes.size(), bare])


## In every enterable house with stairs, the furniture leaves a way from the door to the stairs.
func _furniture_clear(t) -> void:
	var lv: Level = G.level
	var n := 0
	var ok := true
	for h: Dictionary in lv.houses:
		if int(h.stairs) < 0:
			continue
		n += 1
		var fur: Dictionary = h.get("furniture", {})
		for f in Houses.stairs_foot(h):
			ok = ok and not fur.has(f)
		ok = ok and Houses.way_to_stairs(h, fur)
	t.check("world_furniture_clear_of_stairs", n > 0 and ok, "houses with stairs=%d" % n)


## An explosion among six fresh panes: each further pane it breaks crashes 30% quieter
## (1.0, 0.7, 0.4, 0.1, then silent), nearest first, and every pane still breaks.
func _explosion_glass_quieter(t, m) -> void:
	var at := Vector3(11.5, 1.2, 60.0)
	var panes := []
	for k in 6:
		var gl := Glass.new()
		m.add_child(gl)
		gl.setup(Vector2(0.3, 0.38))
		gl.global_position = at + Vector3(0.7 + k * 0.6, 0, 0)
		panes.append(gl)
	await t.frames(2)
	Glass.crash_log = []
	G.explode(at)
	var got: Array = Glass.crash_log
	Glass.crash_log = null
	# (real house windows nearby blow out too: they come after, silent)
	var want := [1.0, 0.7, 0.4, 0.1]
	var ok := got.size() >= 6
	for i in got.size():
		ok = ok and absf(float(got[i]) - (want[i] if i < 4 else 0.0)) < 0.001
	var all_broke := panes.all(func(gl: Glass) -> bool: return gl.broken)
	t.check("world_explosion_glass_quieter", ok and all_broke, "panes broken=%d first volumes=%s all_broke=%s" % [got.size(), got.slice(0, 6), all_broke])
	await t.frames(2)