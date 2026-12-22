extends RefCounted
## World area: canyon shape, glass in every building's windows, furniture never in the way of stairs.
##   tests/run.ps1 -GodotArgs '--headless','--path','.','--','--autotest','--area=world'


func tests(t, m, p) -> void:
	_canyon_shape(t)
	_way_logic(t)
	_glass_everywhere(t)
	_furniture_clear(t)
	_all_enterable(t)
	_no_solid_buildings(t)
	# (the same check as the autotest's no_zfighting, here so repeated area runs catch rare random clashes)
	var zf: Array = t.zfight(G.level.boxes, Rect2(0, 0, G.level.mw, G.level.mh))
	t.check("world_no_zfighting", zf[0] == 0, "faces=%d" % zf[0])
	for e in zf[1]:
		print("  ZF ", e)
	# barricades, with the level around them (breakables are their own meshes, not in Level.boxes)
	var with_fences: Array = G.level.boxes.duplicate()
	var fences := 0
	for b in G.level.get_children():
		if b is Breakable and (b as Breakable).kind == "fence":
			fences += 1
			var at: Transform3D = (b as Breakable).mi.global_transform
			for e in Breakable.fence_boxes():
				var rot := Vector3(e[8], e[9], e[10]) if e.size() > 8 else Vector3.ZERO
				with_fences.append(at * Transform3D(Boxes.rot_basis(rot) * Basis.from_scale(Vector3(e[3], e[4], e[5])), Vector3(e[0], e[1], e[2])))
	var zb: Array = t.zfight(with_fences, Rect2(0, 0, G.level.mw, G.level.mh))
	t.check("world_breakables_no_zfighting", zb[0] == 0 and fences > 0, "faces=%d fences=%d" % [zb[0], fences])
	for e in zb[1]:
		print("  ZF ", e)
	await _explosion_glass_quieter(t, m)
	await _bottle_heals(t, p)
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
		views.append(["world_ground%d" % roundi(f * 100), Vector3(lv.path_x(z), lv.ground_at(lv.path_x(z), z) + 1.7, z), Vector3(0.08, 0, 0)])
	# the first crate stack and the first barricade, close and a few metres off
	for kind in ["crate", "fence"]:
		for b in lv.get_children():
			if b is Breakable and (b as Breakable).kind == kind and b.position.y - lv.cell_y((b as Breakable).cell) < 1.0:
				var bp: Vector3 = b.global_position + Vector3.UP * 0.6
				views.append(["world_%s_near" % kind, bp + Vector3(1.1, 0.5, 1.6), Vector3(-0.3, atan2(1.1, 1.6), 0)])
				views.append(["world_%s_far" % kind, bp + Vector3(3.5, 1.0, 6.0), Vector3(-0.17, atan2(3.5, 6.0), 0)])
				break
	# a drink bottle, close and as you see it from a few steps away
	for b in lv.get_children():
		if b is Jug:
			var jp: Vector3 = b.global_position
			views.append(["world_bottle_near", jp + Vector3(0, 0.12, 0.75), Vector3(-0.16, 0, 0)])
			for a in 16:   # from a side with nothing in the way
				var off := Vector3(sin(a * TAU / 16.0) * 3.2, 0.9, cos(a * TAU / 16.0) * 3.2)
				if not G.ray(jp, jp + off * 1.1, G.L_WORLD | G.L_PROP):
					views.append(["world_bottle_far", jp + off, Vector3(-0.22, atan2(off.x, off.z), 0)])
					break
			break
	# the smallest enterable house: from outside at its door, and from inside looking out of it
	var small: Dictionary = {}
	for h: Dictionary in lv.houses:
		if small.is_empty() or (h.rect as Rect2i).get_area() < (small.rect as Rect2i).get_area():
			small = h
	if not small.is_empty():
		var dc: Vector2i = small.door[0]
		var d: Vector2i = Houses.DIRS[small.door[1]]
		var out := Vector3(d.x, 0, d.y)
		var door := Vector3(dc.x + 0.5, lv.cell_y(dc) + 1.6, dc.y + 0.5) + out * 0.5
		var yaw_in := atan2(out.x, out.z)            # camera looks down -z: this faces back at the house
		views.append(["world_shack_out", door + out * 3.0 + Vector3.UP * 0.4, Vector3(-0.12, yaw_in, 0)])
		var r: Rect2i = small.rect
		var ctr := Vector3(r.position.x + r.size.x / 2.0, lv.cell_y(dc) + 1.6, r.position.y + r.size.y / 2.0)
		views.append(["world_shack_in", ctr - out * 0.3, Vector3(-0.15, yaw_in + PI, 0)])
	var panes: Array = t.get_tree().get_nodes_in_group("glass")
	for k in range(panes.size() - 1, -1, -4):   # a solid building's window with open ground before it
		var g: Node3D = panes[k]
		var n := g.global_transform.basis.z
		if not G.ray(g.global_position + n * 0.3, g.global_position + n * 3.2 + Vector3.UP * 0.3, G.L_WORLD | G.L_PROP):
			views.append(["world_glass", g.global_position + n * 2.6 + Vector3.UP * 0.3, Vector3(-0.1, atan2(n.x, n.z), 0)])
			views.append(["world_glass_near", g.global_position + n * 0.8, Vector3(0, atan2(n.x, n.z), 0)])
			views.append(["world_glass_side", g.global_position + n * 0.7 + g.global_transform.basis.x * 0.9, Vector3(0, atan2(n.x, n.z) + 0.9, 0)])
			break
	G.hud.visible = false   # (the pause screen comes up when the test window is not in front)
	for v: Array in views:
		cam.global_position = v[1]
		cam.rotation = v[2]
		await t._snap(path, v[0], func(): cam.make_current(), 6)
		# what that frame cost: objects and draw calls after culling, triangles
		print("  RENDER %s: objects=%d draws=%d tris=%d" % [v[0],
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	G.hud.visible = true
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
		"ramp": [Vector3(1.05, 0, 0.675), Vector3(4.45, 3, 0.675)]}
	var foot := Houses.stairs_foot(b)
	var open := Houses.way_to_stairs(b, {})
	var wall := Houses.way_to_stairs(b, {Vector2i(1, 1): true, Vector2i(1, 2): true})   # cuts the west end off
	var side := Houses.way_to_stairs(b, {Vector2i(3, 1): true})
	t.check("world_way_logic", foot.size() == 2 and foot[0] == Vector2i(0, 1) and foot[1] == Vector2i(1, 1) and open and not wall and side,
		"foot=%s open=%s wall=%s side=%s" % [foot, open, wall, side])


## Every building with a window on the open has real glass in it: each building (connected wall
## cells) has Glass panes inside its outline.
func _glass_everywhere(t) -> void:
	# every house (all buildings but the town walls, which have no windows) has real glass
	var lv: Level = G.level
	var panes: Array = t.get_tree().get_nodes_in_group("glass")
	var total := 0
	var bare := []
	for b: Dictionary in lv.buildings:
		if Houses.is_wall(lv, b):
			continue
		total += 1
		var area := Rect2(b.rect.position, b.rect.size).grow(0.1)
		var has := false
		for g: Node3D in panes:
			if area.has_point(Vector2(g.global_position.x, g.global_position.z)):
				has = true
				break
		if not has:
			bare.append(b.rect)
	t.check("world_glass_every_building", total > 5 and bare.is_empty() and panes.size() > total * 4,
		"houses=%d panes=%d without glass=%s" % [total, panes.size(), bare])
	var near := 9.0   # the four panes of a window, and the next windows, each show another part of the dirt texture
	for i in mini(panes.size(), 60):
		for j in range(i + 1, mini(i + 12, panes.size())):
			var d: Vector2 = (panes[i].dirt_at - panes[j].dirt_at).abs()
			near = minf(near, Vector2(minf(d.x, Glass.DIRT_SIZE - d.x), minf(d.y, Glass.DIRT_SIZE - d.y)).length())
	t.check("world_glass_dirt_differs", near > 0.3, "closest two of neighbouring panes are %.2f m apart on the texture" % near)


## Every house is enterable: the only solid buildings left are town walls (1 cell thick) and ones
## with no wall that opens onto ground you can reach. Each enterable house's doorway is open (a ray
## from outside through the door gap into the room hits nothing).
func _all_enterable(t) -> void:
	var lv: Level = G.level
	var solid := []
	var shut := []
	for b: Dictionary in lv.buildings:
		var r: Rect2i = b.rect
		if b.get("hollow", false):
			var c: Vector2i = b.door[0]
			var d: Vector2i = Houses.DIRS[b.door[1]]
			var mid := Vector3(c.x + 0.5, lv.cell_y(c) + 1.0, c.y + 0.5)
			if G.ray(mid + Vector3(d.x, 0, d.y) * 1.2, mid - Vector3(d.x, 0, d.y) * 0.2, G.L_WORLD):
				shut.append(r)
		elif mini(r.size.x, r.size.y) >= 2 and not Houses._door_cells(lv, b, -1).is_empty():
			solid.append(r)
	t.check("world_all_houses_enterable", solid.is_empty() and shut.is_empty() and lv.houses.size() >= 5,
		"enterable=%d of %d buildings, solid but could be enterable=%s, door blocked=%s" % [lv.houses.size(), lv.buildings.size(), solid, shut])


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
	var at := Vector3(11.5, G.level.ground_at(11.5, 60.0) + 1.2, 60.0)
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

## Every building is enterable or a town wall (the rest are taken off the map), on the classic map and on
## 40 canyons; the map with them taken off still passes the generator's route check.
func _no_solid_buildings(t) -> void:
	var bad := []
	var removed := 0
	var keep_sections: Array = Level.SECTIONS
	for sd in range(0, 41):
		var lv := Level.new()
		lv.map_seed = sd
		if sd == 0:
			lv.rows = Level.CLASSIC
			Level.SECTIONS = Level.CLASSIC_SECTIONS.duplicate(true)
		else:
			var gen := LevelGen.generate(sd)
			lv.rows = gen.rows
			lv.spine = gen.spine
			Level.SECTIONS = gen.sections
		lv.mh = lv.rows.size()
		lv.mw = String(lv.rows[0]).length()
		var before: Array = lv.rows.duplicate()
		lv._drop_unenterable()
		for j in lv.mh:
			for i in lv.mw:
				if String(before[j])[i] != String(lv.rows[j])[i]:
					removed += 1
		for b: Dictionary in Houses.plan(lv):
			if not b.get("hollow", false) and not Houses.is_wall(lv, b):
				bad.append("seed %d %s" % [sd, b.rect])
		if sd > 0:
			var err := LevelGen.validate(lv.rows)
			if err != "":
				bad.append("seed %d route: %s" % [sd, err])
		lv.free()
	Level.SECTIONS = keep_sections
	t.check("world_every_building_enterable", bad.is_empty(), "cells taken off=%d bad=%s" % [removed, bad.slice(0, 5)])

## Walking into a drink bottle gives 30 health and takes the bottle away; at full health it stays.
func _bottle_heals(t, p) -> void:
	var b: Jug = null
	for c in G.level.get_children():
		if c is Jug and (c as Jug).active:
			b = c
			break
	if b == null:
		t.check("bottle_heals", false, "no bottle on this map")
		return
	var at := Vector3(b.global_position.x, b.base_y - 0.6, b.global_position.z)
	p.reset(at)
	p.hp = 100.0
	for i in 5:
		await t.get_tree().process_frame
	var kept := b.visible
	p.hp = 50.0
	for i in 5:   # drawn frames: the bottle looks for the player in _process
		await t.get_tree().process_frame
	var hp: float = p.hp
	t.check("bottle_heals", kept and hp == 80.0 and not b.visible, "kept at full=%s, 50 -> %.0f, gone=%s, state %s, player %s, bottle %s" % [kept, hp, not b.visible, G.state, p.global_position, b.global_position])
	p.hp = 100.0
	b.active = true
	b.visible = true
