extends RefCounted
## Hills (scripts/terrain.gd) and dry grass (scripts/grass.gd).
## The first checks run on any map; the walk and the "stands on the ground" checks need a canyon: --seed=N


func tests(t, _m, p) -> void:
	_shapes(t)
	_grass_places(t)
	var lv: Level = G.level
	if lv.terrain == null:
		print("  (the classic map is flat: run with --seed=N for the checks on hills)")
		return
	await t.frames(2)
	_matches_physics(t, lv)
	_things_on_ground(t, lv)
	await _walk_to_tower(t, lv)
	await _fight_on_hills(t, lv, p)
	p.reset(lv.spawn)
	await t.frames(30)
	t.check("terrain_player_stands", p.is_on_floor() and absf(p.global_position.y - lv.ground_at(p.global_position.x, p.global_position.z)) < 0.12, "at %s" % p.global_position)


func shots(t, _m, p, path: String) -> void:
	var lv: Level = G.level
	var cam := Camera3D.new()
	cam.far = 400.0
	lv.add_child(cam)
	G.hud.visible = false
	for f in [0.93, 0.75, 0.55, 0.35, 0.2]:
		var z: float = lv.mh * f
		var x := lv.path_x(z)
		cam.global_position = Vector3(x, lv.ground_at(x, z) + 1.7, z)
		cam.rotation = Vector3(-0.03, 0, 0)
		await t._snap(path, "terrain_eye%d" % roundi(f * 100), func(): cam.make_current(), 6)
	for f in [0.95, 0.6, 0.35]:
		cam.global_position = Vector3(lv.mw / 2.0, 24, lv.mh * f + 6.0)
		cam.rotation = Vector3(-0.75, 0, 0)
		await t._snap(path, "terrain_air%d" % roundi(f * 100), func(): cam.make_current(), 6)
	var best := Vector2i(-1, -1)   # the thickest grass, close
	var gr: Grass = lv.get_node("Grass")
	for c: Vector2i in gr.cells:
		if best.x < 0 or int(gr.cells[c]) > int(gr.cells[best]):
			best = c
	if best.x >= 0:
		cam.global_position = lv.on_ground(Vector3(best.x + 0.5, 0, best.y + 0.5)) + Vector3(0, 1.5, 2.6)
		cam.rotation = Vector3(-0.4, 0, 0)
		await t._snap(path, "terrain_grass", func(): cam.make_current(), 6)
	G.hud.visible = true
	cam.queue_free()
	p.cam.make_current()


## On 25 canyons: real height differences, no slope too steep to walk, and everything that stands on a pad level.
func _shapes(t) -> void:
	var bad := []
	var least := INF
	var most := 0.0
	var ms := 0
	for s in range(1, 26):
		var out := LevelGen.generate(s)
		var rects := Level.feature_rects(out.features)
		var t0 := Time.get_ticks_msec()
		var ter := Terrain.new(out.rows, out.spine, out.sections, rects, s)
		ms += Time.get_ticks_msec() - t0
		var steep := 0.0
		var uneven := 0
		var lo := INF
		var hi := 0.0
		for j in ter.h:
			for i in ter.w:
				var a := ter.at(i, j)
				steep = maxf(steep, maxf(absf(a - ter.at(i + 1, j)), absf(a - ter.at(i, j + 1))))
				var c := String(out.rows[j])[i]
				var flat: bool = rects.any(func(r: Rect2i) -> bool: return r.has_point(Vector2i(i, j)))
				if i > 0 and j > 0 and i < ter.w - 1 and j < ter.h - 1 and (flat or not (c in Terrain.SOFT)):
					for o: Vector2 in [Vector2(0.99, 0), Vector2(0, 0.99), Vector2(0.99, 0.99)]:
						uneven += 1 if absf(ter.at(i + o.x, j + o.y) - a) > 0.002 else 0
				if c in LevelGen.WALK:
					lo = minf(lo, a)
					hi = maxf(hi, a)
		least = minf(least, hi - lo)
		most = maxf(most, hi - lo)
		if steep > Terrain.STEP + 0.01 or uneven > 0 or hi - lo < 2.5:
			bad.append("seed %d: steepest %.2f, uneven pads %d, range %.1f" % [s, steep, uneven, hi - lo])
	t.check("terrain_shapes", bad.is_empty(), "height range %.1f..%.1f m, %.0f ms a map %s" % [least, most, ms / 25.0, bad.slice(0, 5)])


## Grass: some, not everywhere, and only on open ground.
func _grass_places(t) -> void:
	var lv: Level = G.level
	var gr: Grass = lv.get_node("Grass")
	var wrong := []
	for c: Vector2i in gr.cells:
		if lv.hollow.has(c) or lv.static_h(c.x, c.y) > 0.0 or lv.in_feature(c) or not (lv.ch(c.x, c.y) in Grass.OPEN):
			wrong.append(c)
	var share := float(gr.cells.size()) / lv.floor_cells.size()
	t.check("grass_outdoors_only", wrong.is_empty() and gr.count > 50, "tufts=%d wrong=%s" % [gr.count, wrong.slice(0, 5)])
	t.check("grass_not_everywhere", share > 0.05 and share < 0.5, "on %.0f%% of the open ground" % (share * 100.0))


func _matches_physics(t, lv: Level) -> void:
	var off := 0.0
	for c: Vector2i in lv.floor_cells:
		if lv.stacks.has(c) or lv.ch(c.x, c.y) != "." or lv.in_feature(c):
			continue
		var at := Vector3(c.x + 0.3, 0, c.y + 0.6)
		var gy := lv.ground_at(at.x, at.z)
		var h := G.main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * (gy + 0.4), at + Vector3.UP * (gy - 0.5), G.L_WORLD))
		off = maxf(off, absf(h.position.y - gy) if h else 9.0)
	t.check("terrain_matches_physics", off < 0.02, "largest difference %.3f m" % off)


func _things_on_ground(t, lv: Level) -> void:
	var bad := []
	for mk: Dictionary in lv.markers:
		if not mk.roof and absf(mk.pos.y - lv.ground_at(mk.pos.x, mk.pos.z)) > 0.02:
			bad.append("outlaw %s" % mk.pos)
	for h: Dictionary in lv.houses:   # the doorstep: level ground inside, and no step of more than a slope outside
		var c: Vector2i = h.door[0]
		var d: Vector2i = Houses.DIRS[h.door[1]]
		var y := lv.cell_y(c)
		var q := PhysicsRayQueryParameters3D.create(Vector3(c.x + 0.5, y + 1.0, c.y + 0.5), Vector3(c.x + 0.5, y - 1.0, c.y + 0.5), G.L_WORLD)
		var hit := lv.get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty() or absf(hit.position.y - y) > 0.05 or absf(lv.cell_y(c + d) - y) > Terrain.STEP + 0.05:
			bad.append("door %s" % c)
	for b in lv.get_children():
		if b is Breakable and lv.heights.get((b as Breakable).cell, 0.0) < 3.0 and b.position.y < lv.cell_y((b as Breakable).cell) - 0.01:
			bad.append("sunk %s" % (b as Breakable).cell)
	t.check("terrain_things_on_ground", bad.is_empty(), str(bad.slice(0, 6)))


## Outlaws on uneven ground: they get about, stay on the ground, and once dead (and barrels too) lie on it.
func _fight_on_hills(t, lv: Level, p) -> void:
	var z := lv.mh * 0.8
	p.reset(lv.on_ground(Vector3(lv.path_x(z), 0, z)))
	var was_god := ModMenu.god
	ModMenu.god = true
	var spots := lv.floor_cells.filter(func(c: Vector2i) -> bool:
		var d := Vector2(c.x + 0.5, c.y + 0.5).distance_to(Vector2(p.global_position.x, p.global_position.z))
		return d > 9.0 and d < 16.0 and lv.ch(c.x, c.y) == "." and not lv.stacks.has(c) and not lv.in_feature(c))
	var men := []
	for k in 5:
		var c: Vector2i = spots[k * spots.size() / 5]
		men.append([G.main.spawn_cowboy("gunslinger", lv.on_ground(Vector3(c.x + 0.5, 0, c.y + 0.5)), 0, false), c, 0.0, 0])
	for f in 420:
		await t.frames(1)
		for m: Array in men:
			if is_instance_valid(m[0]) and m[0].rag == null:
				m[2] = maxf(m[2], Vector2(m[0].global_position.x - m[1].x - 0.5, m[0].global_position.z - m[1].y - 0.5).length())
				if m[0].global_position.y < lv.ground_at(m[0].global_position.x, m[0].global_position.z) - 0.3:
					m[3] += 1
	var moved := men.filter(func(m: Array) -> bool: return m[2] > 1.0).size()
	var under := men.filter(func(m: Array) -> bool: return m[3] > 0).size()
	t.check("terrain_outlaws_get_about", moved >= 3 and under == 0, "moved=%d of 5, under the ground=%d, furthest %s" % [moved, under, men.map(func(m: Array) -> String: return "%.1f" % m[2])])
	var rags := []
	for m: Array in men:
		if is_instance_valid(m[0]) and not m[0].dead:
			m[0].ragdoll(Vector3(2, 4, 1))
			rags.append(m[0].rag)
			m[0].hurt(500.0, Vector3.FORWARD, 0.0)
	await t.frames(150)
	var sunk := 0
	for r in rags:
		if is_instance_valid(r) and is_instance_valid(r.torso):
			var at: Vector3 = r.torso.global_position
			sunk += 1 if at.y < lv.ground_at(at.x, at.z) - 0.15 else 0
	for b in t.get_tree().get_nodes_in_group("barrels"):
		sunk += 1 if b.global_position.y < lv.ground_at(b.global_position.x, b.global_position.z) - 0.1 else 0
	t.check("terrain_nothing_sinks", sunk == 0 and rags.size() > 0, "bodies=%d sunk=%d" % [rags.size(), sunk])
	ModMenu.god = was_god


## A body like the player's walks, cell by cell, from the start to the water tower.
func _walk_to_tower(t, lv: Level) -> void:
	var start := Vector2i(floori(lv.spawn.x), floori(lv.spawn.z))
	var from := {start: start}
	var q: Array[Vector2i] = [start]
	var goal := Vector2i(-1, -1)
	var n := 0
	while n < q.size() and goal.x < 0:
		var c := q[n]
		n += 1
		for d: Vector2i in Houses.DIRS:
			var e := c + d
			if lv.ch(e.x, e.y) == "T":
				goal = c
			if not from.has(e) and lv.ch(e.x, e.y) in LevelGen.WALK:
				from[e] = c
				q.append(e)
	var way: Array[Vector2i] = []
	var at := goal
	while goal.x >= 0 and at != start:
		way.push_front(at)
		at = from[at]
	var b := CharacterBody3D.new()
	b.collision_mask = G.L_WORLD
	b.collision_layer = 0
	b.floor_snap_length = 0.25
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	b.add_child(cs)
	G.main.add_child(b)
	b.global_position = lv.spawn + Vector3.UP * 0.05
	await t.frames(1)
	var steps := 0
	var air := 0
	var stuck := Vector2i(-1, -1)
	for c in way:
		var to := Vector3(c.x + 0.5, 0, c.y + 0.5)
		var tries := 0
		while Vector2(b.global_position.x - to.x, b.global_position.z - to.z).length() > 0.15 and tries < 90:
			var d := Vector3(to.x - b.global_position.x, 0, to.z - b.global_position.z)
			var v := d.normalized() * minf(4.8, d.length() * 60.0)
			b.velocity = Vector3(v.x, b.velocity.y - 22.0 / 60.0, v.z)
			b.move_and_slide()   # (many steps in one frame: quick)
			tries += 1
			steps += 1
			air += 0 if b.is_on_floor() else 1
		if tries >= 90:
			stuck = c
			break
	t.check("terrain_walk_to_tower", goal.x >= 0 and stuck.x < 0 and b.global_position.y > -0.5, "%d cells in %d steps, %d in the air, stuck at %s" % [way.size(), steps, air, stuck])
	b.queue_free()
