extends Node
## Smoke test, started by main.gd when the game is run with:  -- --autotest
##   Godot_console.exe --headless --path . -- --autotest
## Prints "TEST <name>: PASS/FAIL" lines and "AUTOTEST DONE <fails>", then quits.
## Add  --shot=<file.png>  (and drop --headless) to also save a screenshot of Main Street.
## Add  --shots-only  too to skip the tests and only take the pictures (much faster).
## Add  --seed=N  to test procedural canyon N instead: walks the path through every section
## (with --shot=, one screenshot per section).
## Add  --area=core  for only the tests in this file; tests/check.ps1 runs everything needed, side by side.
## Add  --area=NAME[,NAME]  to run only the tests (and with --shot=, the pictures) in tests/areas/NAME.gd.
##
## Area test files: every tests/areas/*.gd (not starting with "_") is run after the core tests. Each
## agent working on one area of the game adds its tests there, so parallel work never edits this file.
## See tests/areas/_example.gd.

var fails := 0


func check(name: String, ok: bool, info := "") -> void:
	print("TEST %s: %s %s" % [name, "PASS" if ok else "FAIL", info])
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	await get_tree().process_frame
	var m = G.main
	var p := G.player
	m.start_game()
	# let the first frames (shader compiles, which stall a windowed run) pass before timing anything
	for i in 60:
		await get_tree().process_frame
	await frames(2)
	var shot0 := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot0 = a.substr(7)
	if "--shots-only" in OS.get_cmdline_user_args() and shot0 != "":   # just the pictures, no tests
		_clear(m)
		await _screenshot(m, p, shot0)
		print("AUTOTEST DONE 0")
		get_tree().quit(0)
		return
	var only := _arg("--area=")
	if only != "" and only != "core":   # one area's tests (and pictures) only: fast, for work on that area
		await _run_areas(m, p, only, shot0)
		print("AUTOTEST DONE %d" % fails)
		get_tree().quit(1 if fails > 0 else 0)
		return
	_procgen_many()
	if G.level.map_seed != 0:
		await _procgen_tour(m, p)
		print("AUTOTEST DONE %d" % fails)
		get_tree().quit(1 if fails > 0 else 0)
		return
	check("level", G.level.stacks.size() > 40 and get_tree().get_nodes_in_group("barrels").size() > 30 and G.level.markers.size() == 37,
		"stacks=%d barrels=%d markers=%d" % [G.level.stacks.size(), get_tree().get_nodes_in_group("barrels").size(), G.level.markers.size()])

	var zf := zfight(G.level.boxes, Rect2(0, 0, G.level.mw, G.level.mh))
	check("no_zfighting", zf[0] == 0, "overlapping same-plane faces=%d of %d boxes" % [zf[0], G.level.boxes.size()])
	for e in zf[1]:
		print("  ZF ", e)
	await _house_tests(p)

	# sections trigger as you walk north
	p.global_position = Vector3(11.5, 0, 79.0)
	for i in 4:
		await get_tree().process_frame
	check("section_trigger", m.section == 0 and m.pending.size() == 3, "section=%d pending=%d" % [m.section, m.pending.size()])
	for i in 400:   # spawns are staggered; wait until all have appeared
		await frames(1)
		if m.pending.is_empty() and i > 30:
			break
	check("outlaws_spawn", G.cowboys().size() == 3, "cowboys=%d" % G.cowboys().size())
	_clear(m)

	# kick a barrel into a brute: it ragdolls, takes damage, then gets back up
	p.reset(Vector3(11.5, 0, 66.5))
	var b := Barrel.new()
	G.main.add_child(b)
	b.global_position = Vector3(11.5, 0.45, 65.5)
	var c: Cowboy = m.spawn_cowboy("brute", Vector3(11.5, 0, 61.5), 1, true)
	c.cd = 99.0
	await frames(20)
	c.cd = 99.0
	p.kick()
	var ragged := false
	for i in 60:
		await frames(1)
		if c.rag:
			ragged = true
	check("kick_barrel_ragdoll", ragged and c.hp < float(c.T.hp), "hp=%d" % c.hp)
	await frames(240)
	check("ragdoll_gets_up", is_instance_valid(c) and c.rag == null and not c.dead)
	_clear(m)

	# crates break from the top down
	var cell: Vector2i = G.level.stacks.keys().filter(func(k): return G.level.stacks[k].size() == 2)[0]
	G.level.hit_cell(cell, 50.0)
	var after1: float = G.level.height_at(cell.x + 0.5, cell.y + 0.5)
	G.level.hit_cell(cell, 50.0)
	var after2: float = G.level.height_at(cell.x + 0.5, cell.y + 0.5)
	check("crate_break", after1 == 1.0 and after2 == 0.0, "%s -> %s" % [after1, after2])

	# red barrels chain-explode and throw nearby outlaws
	var r1 := Barrel.new()
	r1.explosive = true
	G.main.add_child(r1)
	r1.global_position = Vector3(5.5, 0.45, 70.5)
	var r2 := Barrel.new()
	r2.explosive = true
	G.main.add_child(r2)
	r2.global_position = Vector3(7.5, 0.45, 70.5)
	var c2: Cowboy = m.spawn_cowboy("gunslinger", Vector3(6.5, 0, 72.5), 1, true)
	c2.cd = 99.0
	await frames(10)
	r1.hit(20.0, Vector3.ZERO, r1.global_position, 0.0)
	await frames(30)
	check("explosive_chain", not is_instance_valid(r1) and not is_instance_valid(r2) and (not is_instance_valid(c2) or c2.rag != null or c2.dead))
	_clear(m)

	# every gun fires; Cinder Burst's fireball bursts into pellets
	p.reset(Vector3(11.5, 0, 66.5))
	var ok := true
	for i in 4:
		p.select(i)
		p.switch_t = 0.0
		p.guns[i].cool = 0.0
		var before: int = p.guns[i].ammo
		p.fire()
		ok = ok and p.guns[i].ammo == before - 1
		if i == 3:
			await frames(30)
			var pellets := G.main.get_children().filter(func(n): return n is Projectile).size()
			check("cinder_pellets", pellets > 5, "pellets alive=%d" % pellets)
		await frames(20)
	check("all_guns_fire", ok)

	# break-action reload: every barrel fired, then a full reload throws the hulls out, loads every
	# chamber and cocks the hammers; a part-fired gun reloads faster
	p.select(1)
	p.switch_t = 0.0
	var hulls0 := BreakAction.hulls.size()
	var s1: Dictionary = p.guns[1]
	s1.ammo = 0
	p.views[1].sync(s1, 2)
	s1.cock.fill(false)
	p.start_reload()
	var full_t: float = s1.rtot
	await get_tree().create_timer(full_t + 0.25).timeout
	# the hulls popped out as the gun opened and came to rest on the floor
	var new_hulls := BreakAction.hulls.slice(hulls0)
	await get_tree().create_timer(2.0).timeout
	var resting := 0
	var info := ""
	for hb in new_hulls:
		var hl := hb as RigidBody3D
		if not is_instance_valid(hl):
			continue
		var down := G.ray(hl.global_position + Vector3.UP * 0.3, hl.global_position + Vector3.DOWN * 2.0, G.L_WORLD | G.L_PROP)
		var gap: float = hl.global_position.y - (down.position.y if down else -9.0)
		info += " y=%.2f gap=%.3f v=%.2f" % [hl.global_position.y, gap, hl.linear_velocity.length()]
		if gap > -0.03 and gap < 0.06 and hl.linear_velocity.length() < 0.3:
			resting += 1
	check("hulls_land_on_floor", resting == new_hulls.size() and resting >= 2, "resting %d of %d:%s" % [resting, new_hulls.size(), info])
	check("break_reload", int(s1.ammo) == 2 and (s1.ch as Array).count(1) == 2 and not (s1.cock as Array).has(false)
		and BreakAction.hulls.size() >= hulls0 + 2, "ammo=%d ch=%s cock=%s hulls=%d t=%.2fs" % [s1.ammo, s1.ch, s1.cock, BreakAction.hulls.size() - hulls0, full_t])
	p.select(0)
	p.switch_t = 0.0
	var s0: Dictionary = p.guns[0]
	s0.cool = 0.0
	p.fire()
	p.start_reload()
	var part_t: float = s0.rtot
	p.views[0].finish(s0, false)
	s0.reload = 0.0
	s0.ammo = 0
	p.views[0].sync(s0, 4)
	p.start_reload()
	check("partial_reload_faster", part_t < float(s0.rtot) - 0.3, "one shell %.2fs, four shells %.2fs" % [part_t, s0.rtot])
	p.views[0].finish(s0, true)
	s0.reload = 0.0
	p.select(0)

	# parry: press parry just before an outlaw fires; the shot goes back and kills them
	p.reset(Vector3(11.5, 0, 66.5))
	var c3: Cowboy = m.spawn_cowboy("gunslinger", Vector3(11.5, 0, 59.5), 1, true)
	c3.cd = 99.0
	await frames(10)
	var bounty_before := G.bounty
	c3.aim_t = 0.1
	p.parry_cd = 0.0
	p.try_parry()
	await frames(20)
	check("parry_kill", (not is_instance_valid(c3) or c3.dead) and G.bounty == bounty_before + 100 and p.hp == 100.0,
		"bounty +%d hp=%d" % [G.bounty - bounty_before, p.hp])

	# the raised pan turns its flat back to the shooter: ahead, off to the right, off to the left
	var faced := ""
	var all_faced := true
	for side in [Vector3(0, 0, -6), Vector3(5, 0, -1.5), Vector3(-5, 0, -2.5)]:
		_clear(m)
		await frames(2)
		p.reset(Vector3(11.5, 0, 66.5))
		var sh: Cowboy = m.spawn_cowboy("gunslinger", p.global_position + side, 1, false)
		sh.cd = 99.0
		await frames(3)
		sh.set_physics_process(false)
		sh.aim_t = 0.4
		p.parry_cd = 0.0
		p.try_parry()
		await frames(10)
		var back_n: Vector3 = -p.pan.global_basis.z.normalized()
		var to_sh := (sh.muzzle.global_position - p.pan.global_transform * Vector3(0, 0.27, 0)).normalized()
		var dp := back_n.dot(to_sh)
		faced += " %s:%.2f" % [side, dp]
		all_faced = all_faced and dp > 0.9
		p.parry_t = 0.0
	check("pan_faces_shooter", all_faced, "back.dot(to shooter)" + faced)
	_clear(m)
	await frames(2)

	# shockwave throws an outlaw
	p.reset(Vector3(11.5, 0, 66.5))
	var c4: Cowboy = m.spawn_cowboy("brute", Vector3(11.5, 0, 63.5), 1, true)
	c4.cd = 99.0
	await frames(10)
	p.select(2)
	p.switch_t = 0.0
	p.fire()
	var max_y := 0.0
	for i in 40:
		await frames(1)
		if is_instance_valid(c4):
			max_y = maxf(max_y, c4.global_position.y)
	check("shockwave_launch", max_y > 0.5, "max_y=%.2f" % max_y)
	_clear(m)

	# a kill with more than 40% of the damage to the head bursts the head; a body kill does not
	p.reset(Vector3(11.5, 0, 66.5))
	var h1: Cowboy = m.spawn_cowboy("gunslinger", Vector3(11.5, 0, 62.5), 1, true)
	var h2: Cowboy = m.spawn_cowboy("gunslinger", Vector3(13.5, 0, 62.5), 1, true)
	h1.cd = 99.0
	h2.cd = 99.0
	await frames(5)
	h1.hp = 100.0
	h2.hp = 100.0
	var back := Vector3(0, 0, -1)
	h1.hit(30.0, back, h1.center(), 0.0)                                   # 30 body ...
	h1.hit(200.0, back, h1.global_position + Vector3.UP * 1.5 * h1.s, 0.0)  # ... then 70 head: 70%
	var hr1: Ragdoll = h1.rag
	h2.hit(20.0, back, h2.global_position + Vector3.UP * 1.5 * h2.s, 0.0)  # 36 head ...
	h2.hit(200.0, back, h2.center(), 0.0)                                  # ... then 64 body: 36%
	var hr2: Ragdoll = h2.rag
	check("head_burst", hr1 != null and not hr1.head_mi.visible and hr2 != null and hr2.head_mi.visible,
		"head-kill head shown=%s body-kill head shown=%s stains=%d" % [hr1.head_mi.visible if hr1 else "-", hr2.head_mi.visible if hr2 else "-", Fx.splats.size()])
	await frames(5)
	_clear(m)

	# stains freed behind the list's back (as a scene reload does) must not break the next ones
	for dc in Fx.splats:
		if is_instance_valid(dc):
			dc.free()
	for i in Fx.MAX_SPLATS + 5:
		Fx.splat(Vector3(11.5, 0, 60.5), Vector3.UP, 0.5)
	check("stain_list_survives_free", Fx.splats.size() == Fx.MAX_SPLATS and Fx.splats.all(func(dc): return is_instance_valid(dc)), "stains=%d" % Fx.splats.size())

	# outlaws spread out: five start bunched on one spot and should end up apart
	_clear(m)
	await frames(2)
	p.reset(Vector3(11.5, 0, 70.0))
	var crowd: Array = []
	for k in 5:
		var cw: Cowboy = m.spawn_cowboy("gunslinger", Vector3(11.5 + k * 0.3, 0, 52.0), 1, false)
		cw.cd = 99.0
		crowd.append(cw)
	await frames(240)
	crowd = crowd.filter(func(c) -> bool: return is_instance_valid(c))
	var closest := 99.0
	for ia in crowd.size():
		for ib in range(ia + 1, crowd.size()):
			var da: Vector3 = crowd[ia].global_position - crowd[ib].global_position
			closest = minf(closest, Vector2(da.x, da.z).length())
	check("outlaws_spread_out", closest > 1.4, "closest pair %.2f m" % closest)
	_clear(m)
	await frames(2)

	# Kindling Coach: barrel one wets the ground ~5 m out and the outlaw in it; barrel two lights it,
	# the outlaw catches fire, flails and dies
	_clear(m)
	await frames(2)
	p.reset(Vector3(11.5, 0, 66.5))
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.pitch = -0.08
	p.cam.rotation.x = p.pitch
	var vic: Cowboy = m.spawn_cowboy("gunslinger", Vector3(11.5, 0, 62.5), 1, false)
	vic.cd = 99.0
	vic.set_physics_process(false)   # hold still for the soaking
	await frames(3)
	p.select(4)
	p.switch_t = 0.0
	p.guns[4].ammo = 2
	p.guns[4].cool = 0.0
	p.fire()
	await frames(45)
	var fs := Fire.sim()
	var reach := 0.0
	var fuel_cells := 0
	for k in fs.cells:
		var fc: Dictionary = fs.cells[k]
		if float(fc.fuel) > 0.0:
			fuel_cells += 1
			var dd: Vector3 = (fc.pos as Vector3) - p.global_position
			reach = maxf(reach, Vector2(dd.x, dd.z).length())
	check("oil_spray_wets", fuel_cells >= 4 and reach > 6.5 and reach < 12.0 and vic.oil > 0.0, "cells=%d reach=%.1f m oil_on_outlaw=%.7f" % [fuel_cells, reach, vic.oil])
	p.guns[4].cool = 0.0
	p.fire()
	await frames(40)
	check("matches_light_oil", fs.burning_count() > 0, "burning cells=%d" % fs.burning_count())
	vic.set_physics_process(true)
	var lit := false
	for k in 70:
		await frames(5)
		lit = lit or (is_instance_valid(vic) and vic.burn_t > 0.0)
	check("outlaw_burns_to_death", lit and not is_instance_valid(vic), "caught fire=%s dead=%s" % [lit, not is_instance_valid(vic)])
	fs.clear()
	Liquid.sim().clear()

	# liquid: blood poured onto open ground pools; blood thrown at a wall sticks and runs down it
	var lq := Liquid.sim()
	lq.clear()
	Liquid.spray(Vector3(11.5, 1.2, 66.0), Vector3.DOWN, 40, 2.0, 20.0)
	await frames(50)
	var vol := 0.0
	var shown := 0
	for pd in lq.puddles:
		vol += float(pd[2])
		shown += int(pd[0] != null)
	check("liquid_pools", shown > 0 and shown < 8 and vol > 0.0, "puddles=%d vol=%.6f" % [lq.puddles.size(), vol])
	var wall := G.ray(Vector3(11.5, 1.2, 66.0), Vector3(-5, 1.2, 66.0), G.L_WORLD)
	var runs := 0
	if wall:
		for k in 30:
			lq.add(wall.position + wall.normal * 0.5, -wall.normal * 3.0, 0.008)
		for k in 20:
			await get_tree().physics_frame
			runs = maxi(runs, Array(lq.S).count(1))
	check("liquid_runs_down_wall", runs > 0, "runners=%d wall=%s" % [runs, wall.get("position", "none")])

	if only != "core":
		await _run_areas(m, p, "", "")

	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
	if shot != "":
		await _screenshot(m, p, shot)
	print("AUTOTEST DONE %d" % fails)
	get_tree().quit(1 if fails > 0 else 0)


## Generates a few canyons (the many-seed check is the fast `-- --gentest` mode) and checks each one can be played to the end (LevelGen.validate), that
## generate() never had to fall back to the classic map, and that the sections are in order.
## Enterable houses: built, door open, glass breaks and lets the shot through, stairs reach the roof.
func _house_tests(p: Player) -> void:
	var lv := G.level
	var glass := get_tree().get_nodes_in_group("glass")
	var stair_h := lv.houses.filter(func(h: Dictionary) -> bool: return h.stairs >= 0)
	check("houses_built", lv.houses.size() >= 2 and glass.size() >= 8, "houses=%d with_stairs=%d panes=%d" % [lv.houses.size(), stair_h.size(), glass.size()])
	var open := true
	for h: Dictionary in lv.houses:
		var c: Vector2i = h.door[0]
		var d: Vector2i = Houses.DIRS[h.door[1]]
		var mid := Vector3(c.x + 0.5, 1.0, c.y + 0.5)
		var r := G.ray(mid + Vector3(d.x, 0, d.y) * 1.2, mid - Vector3(d.x, 0, d.y) * 0.2, G.L_WORLD)
		if r:
			open = false
	check("house_doors_open", open)
	var g: Glass = glass[0]
	var n := g.global_transform.basis.z
	var from := g.global_position + n * 1.5
	var hit := G.shot_ray(from, g.global_position - n * 4.0, G.L_WORLD | G.L_PROP)
	await frames(20)
	check("glass_shatters", g.broken and Glass.live > 0 and (hit.is_empty() or (hit.position as Vector3).distance_to(from) > 1.6),
		"broken=%s flying=%d stuck=%d passed_to=%.1f m" % [g.broken, Glass.live, g.stuck.size(), (hit.position as Vector3).distance_to(from) if hit else -1.0])
	if not stair_h.is_empty():
		var ramp: Array = stair_h[0].ramp
		var midp: Vector3 = (ramp[0] + ramp[1]) / 2.0
		var r1 := G.ray(midp + Vector3.UP * 2.0, midp + Vector3.DOWN * 3.0, G.L_WORLD)
		var top: Vector3 = ramp[1]
		var r2 := G.ray(top + Vector3.UP * 1.0, top + Vector3.DOWN * 0.5, G.L_WORLD)
		check("stairs_to_roof", r1 and absf(r1.position.y - 1.5) < 0.35 and r2 and r2.position.y > 2.7,
			"ramp mid y=%.2f top y=%.2f" % [r1.position.y if r1 else -1.0, r2.position.y if r2 else -1.0])


## Z-fighting check: two box faces that face the same way, lie within 6 mm of the same plane and
## overlap flicker on screen, because the depth buffer cannot tell which is in front (at 30-60 m
## its resolution is a few millimetres). Finds every such pair among the level's boxes that can be
## seen: the spot just in front of the overlap must not be inside another box (axis-aligned boxes
## only; the few rotated ones are skipped). Returns [count, lines describing them].
## For zfight() on a level's own boxes: the ground there (what is under it cannot be seen).
static func hills(pt: Vector3) -> float:
	var lv: Level = G.level
	return maxf(maxf(lv.ground_at(pt.x - 0.1, pt.z), lv.ground_at(pt.x + 0.1, pt.z)), maxf(lv.ground_at(pt.x, pt.z - 0.1), lv.ground_at(pt.x, pt.z + 0.1)))


static func zfight(boxes: Array, bounds := Rect2(-1e9, -1e9, 2e9, 2e9), ground := Callable()) -> Array:
	var aabbs := []      # [lo, hi] per box, or null when rotated
	var grid := {}       # Vector3i (2 m cells) -> box indices, for the "is this spot inside a box" test
	var big := []
	for bi in boxes.size():
		var xf: Transform3D = boxes[bi]
		var b := xf.basis
		var aligned := true
		for col in [b.x, b.y, b.z]:
			var v: Vector3 = col
			var nz := 0
			for k in 3:
				if absf(v[k]) > 1e-4:
					nz += 1
			if nz > 1:
				aligned = false
		if not aligned:
			aabbs.append(null)
			continue
		var ext := Vector3(absf(b.x.x) + absf(b.y.x) + absf(b.z.x), absf(b.x.y) + absf(b.y.y) + absf(b.z.y), absf(b.x.z) + absf(b.y.z) + absf(b.z.z)) / 2.0
		var lo := xf.origin - ext
		var hi := xf.origin + ext
		aabbs.append([lo, hi])
		if (hi - lo).length() > 20.0:
			big.append(bi)
			continue
		for gx in range(floori(lo.x / 2.0), floori(hi.x / 2.0) + 1):
			for gy in range(floori(lo.y / 2.0), floori(hi.y / 2.0) + 1):
				for gz in range(floori(lo.z / 2.0), floori(hi.z / 2.0) + 1):
					var gk := Vector3i(gx, gy, gz)
					if not grid.has(gk):
						grid[gk] = []
					grid[gk].append(bi)
	var inside := func(pt: Vector3) -> bool:
		if pt.y < 0.0 or (ground.is_valid() and pt.y < ground.call(pt)):
			return true
		var cand: Array = grid.get(Vector3i(floori(pt.x / 2.0), floori(pt.y / 2.0), floori(pt.z / 2.0)), [])
		for bi in cand + big:
			var ab: Array = aabbs[bi]
			var lo: Vector3 = ab[0]
			var hi: Vector3 = ab[1]
			if pt.x > lo.x and pt.x < hi.x and pt.y > lo.y and pt.y < hi.y and pt.z > lo.z and pt.z < hi.z:
				return true
		return false
	const TOL := 0.006
	var buckets := {}
	for bi in boxes.size():
		if aabbs[bi] == null:
			continue
		var lo: Vector3 = aabbs[bi][0]
		var hi: Vector3 = aabbs[bi][1]
		for a in 3:
			var ua := (a + 1) % 3
			var va := (a + 2) % 3
			for sgn in [-1, 1]:
				var coord: float = hi[a] if sgn > 0 else lo[a]
				var key := Vector3i(a, sgn, floori(coord / TOL))
				if not buckets.has(key):
					buckets[key] = []
				buckets[key].append([lo[ua], hi[ua], lo[va], hi[va], bi, coord])
	var count := 0
	var ex := []
	var cats := {}
	for key: Vector3i in buckets:
		var mine: Array = buckets[key]
		var g: Array = mine + buckets.get(Vector3i(key.x, key.y, key.z + 1), [])
		if g.size() < 2:
			continue
		var n_mine := mine.size()
		var idx := range(g.size())
		idx.sort_custom(func(i: int, j: int) -> bool: return g[i][0] < g[j][0])
		for ii in idx.size():
			var p: Array = g[idx[ii]]
			for jj in range(ii + 1, idx.size()):
				var q: Array = g[idx[jj]]
				if q[0] >= p[1] - 0.003:
					break
				if idx[ii] >= n_mine and idx[jj] >= n_mine:
					continue   # both from the next bucket: counted there
				if p[4] == q[4] or absf(p[5] - q[5]) >= TOL:
					continue
				var u0: float = maxf(p[0], q[0])
				var u1: float = minf(p[1], q[1])
				var v0: float = maxf(p[2], q[2])
				var v1: float = minf(p[3], q[3])
				if u1 - u0 <= 0.003 or v1 - v0 <= 0.003:
					continue
				var a := key.x
				var pt := Vector3.ZERO
				pt[(a + 1) % 3] = (u0 + u1) / 2.0
				pt[(a + 2) % 3] = (v0 + v1) / 2.0
				# each face must be on show: the spot just in front of it not inside some box
				var pq := pt
				pt[a] = float(p[5]) + key.y * 0.002
				pq[a] = float(q[5]) + key.y * 0.002
				if inside.call(pt) or inside.call(pq):
					continue   # buried: never on screen
				if a != 1 and not bounds.has_point(Vector2(pt.x, pt.z)):
					continue   # the far side of the canyon wall, outside the map: never seen
				count += 1
				var sa: Vector3 = (boxes[p[4]] as Transform3D).basis.get_scale().snapped(Vector3.ONE * 0.01)
				var sb: Vector3 = (boxes[q[4]] as Transform3D).basis.get_scale().snapped(Vector3.ONE * 0.01)
				var ck := "%s + %s" % [sa, sb] if str(sa) < str(sb) else "%s + %s" % [sb, sa]
				cats[ck] = int(cats.get(ck, 0)) + 1
				if ex.size() < 10:
					ex.append("axis%d%s at %s: boxes %s and %s" % [a, "+" if key.y > 0 else "-", pt.snapped(Vector3.ONE * 0.01), sa, sb])
	var ranked := cats.keys()
	ranked.sort_custom(func(x: String, y: String) -> bool: return cats[x] > cats[y])
	for k in ranked.slice(0, 25):
		ex.append("%4d x  %s" % [cats[k], k])
	return [count, ex]

func _procgen_many() -> void:
	var bad := 0
	var retries := 0
	var first := ""
	var t0 := Time.get_ticks_msec()
	for s in range(1, 21):
		var out := LevelGen.generate(s)
		var why := LevelGen.validate(out.rows)
		var secs: Array = out.sections
		var ordered := secs.size() == 5
		for k in range(1, secs.size()):
			ordered = ordered and float(secs[k][1]) < float(secs[k - 1][1])
		if why != "" or int(out.tries) < 0 or not ordered:
			bad += 1
			if first == "":
				first = "seed %d: %s" % [s, why if why != "" else "fallback/order"]
		retries += maxi(0, int(out.tries) - 1)
	check("procgen_20_seeds", bad == 0, "bad=%d retries=%d %dms %s" % [bad, retries, Time.get_ticks_msec() - t0, first])


## For a procedural map: the level built, then walk the guaranteed path north row by row and
## check every section triggers and all its outlaws appear.
func _procgen_tour(m, p: Player) -> void:
	var lv := G.level
	print("MAP seed %d:\n%s" % [lv.map_seed, "\n".join(PackedStringArray(lv.rows))])
	var ground := lv.markers.filter(func(mk): return not mk.roof)
	check("procgen_build", lv.markers.size() >= 20 and lv.stacks.size() > 10 and ground.all(func(mk): return lv.ch(int(mk.pos.x), int(mk.pos.z)) in ["g", "r", "b"]),
		"markers=%d stacks=%d" % [lv.markers.size(), lv.stacks.size()])
	var zf := zfight(lv.boxes, Rect2(0, 0, lv.mw, lv.mh), hills)

	check("procgen_no_zfighting", zf[0] == 0, "overlapping same-plane faces=%d of %d boxes" % [zf[0], lv.boxes.size()])
	for e in zf[1]:
		print("  ZF ", e)
	var stairs := lv.houses.filter(func(h: Dictionary) -> bool: return h.stairs >= 0).size()
	check("procgen_houses", lv.houses.size() >= 2 and stairs >= 1, "enterable=%d with_stairs=%d panes=%d" % [lv.houses.size(), stairs, get_tree().get_nodes_in_group("glass").size()])
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
	var hit := []
	var row := int(lv.spawn.z)
	while row > 4:
		row -= 1
		p.global_position = lv.on_ground(Vector3(lv.path_x(row), 0, row + 0.5))
		await frames(1)
		var k: int = m.section
		if k >= 0 and not (k in hit):
			hit.append(k)
			var n := lv.markers.filter(func(mk): return mk.sec == k).size()
			for i in 180 + n * 30:   # they appear 0.35 s (21 frames) apart: a busy section needs longer
				await frames(1)
				if m.pending.is_empty() and i > 20:
					break
			check("procgen_section_%d" % k, G.cowboys().size() == n, "%s outlaws=%d/%d" % [Level.SECTIONS[k][0], G.cowboys().size(), n])
			if shot != "":
				for c in G.cowboys():
					c.cd = 99.0
				p.reset(Vector3(lv.path_x(row), 0, row + 0.5))
				p.pitch = 0.0
				await _snap(shot, "sec%d" % k, func(): pass, 20)
			_clear(m)
			m.triggered[k] = true
			for j in range(k + 1, m.triggered.size()):
				m.triggered[j] = false
				m.cleared[j] = false
	check("procgen_all_sections", hit.size() == Level.SECTIONS.size(), "reached %s" % [hit])
	var ck := true
	for k in Level.SECTIONS.size():
		var c := lv.checkpoint(k)
		ck = ck and lv.ch(int(c.x), int(c.z)) in [".", "W", "S"]
	check("procgen_checkpoints", ck)


func _clear(m) -> void:
	for c in get_tree().get_nodes_in_group("cowboys"):
		if c.rag:
			c.rag.queue_free()
		c.queue_free()
	m.pending.clear()
	for i in m.triggered.size():
		m.triggered[i] = true
		m.cleared[i] = true


func _screenshot(m, p: Player, path: String) -> void:
	p.reset(Vector3(11.5, 0, 66.0))
	p.pitch = -0.05
	for t in [["gunslinger", Vector3(9.5, 0, 57.5)], ["brute", Vector3(13.5, 0, 59.5)], ["rifleman", Vector3(7.5, 3, 63.5)]]:
		var c: Cowboy = m.spawn_cowboy(t[0], t[1], 1, true)
		c.cd = 99.0
	await frames(30)
	var cs := G.cowboys()
	cs[0].aim_t = 0.3
	cs[0].pop_t = 0.1
	cs[1].ragdoll(Vector3(2, 5, 3))
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("SCREENSHOT ", path)
	await _house_shots(m, p, path)
	for gi in 2:   # one shot per gun model not covered below
		await _snap(path, "gun%d" % gi, func(): p.select(gi), 30)
	await _reload_shots(p, path)
	await _run_areas(m, p, "", path, true)
	# the pan raised against a shooter ahead, to the right, to the left
	for side in [["ahead", Vector3(0, 0, -6)], ["right", Vector3(3.5, 0, -2.5)], ["left", Vector3(-3.5, 0, -2.5)]]:
		_clear(m)
		await frames(2)
		p.reset(Vector3(11.5, 0, 66.5))
		var sh: Cowboy = m.spawn_cowboy("gunslinger", p.global_position + side[1], 1, false)
		sh.cd = 99.0
		await frames(3)
		sh.set_physics_process(false)
		sh.aim_t = 0.4
		p.parry_cd = 0.0
		await _snap(path, "pan_" + side[0], func(): p.try_parry(), 7)
	# liquid up close: a wound sprays at the wall beside you, then a pulsing jet; drops, splashes,
	# beads running down the wall, a pool spreading
	p.reset(Vector3(11.5, 0, 66.5))
	p.yaw = 0.0
	p.rotation.y = p.yaw
	p.pitch = -0.3
	p.cam.rotation.x = p.pitch
	await frames(5)
	var src := Vector3(11.5, 1.3, 64.3)
	await _snap(path, "liquid_a", func():
		Fx.blood(src, Vector3(-1, 0.15, -0.3), 16, 5.0, 28.0, 0.8)
		Fx.blood(src, Vector3(0.3, 0.4, 0.2), 6, 2.0, 50.0, 0.0)
		Liquid.stream(func() -> Vector3: return src + Vector3(0, -0.2, 0), func() -> Vector3: return Vector3(-0.6, 0.6, 0.2), 3.2, 2.6), 6)
	await _snap(path, "liquid_b", func(): pass, 20)
	await _snap(path, "liquid_c", func(): pass, 120)
	# Kindling Coach: the oil spray, the wet ground, the matches, the fire and a burning outlaw
	_clear(m)
	p.reset(Vector3(11.5, 0, 66.5))
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.pitch = -0.12
	p.cam.rotation.x = p.pitch
	var kv: Cowboy = m.spawn_cowboy("gunslinger", Vector3(11.5, 0, 62.5), 1, false)
	kv.cd = 99.0
	kv.set_physics_process(false)
	p.select(4)
	await frames(30)
	await _snap(path, "kindle_a", func():
		p.switch_t = 0.0
		p.guns[4].ammo = 2
		p.guns[4].cool = 0.0
		p.fire(), 7)
	await _snap(path, "kindle_b", func(): pass, 40)
	await _snap(path, "kindle_c", func():
		p.guns[4].cool = 0.0
		p.fire(), 12)
	await _snap(path, "kindle_d", func(): kv.set_physics_process(true) if is_instance_valid(kv) else null, 50)
	await _snap(path, "kindle_e", func(): pass, 60)
	Fire.sim().clear()
	_clear(m)
	# bullets hitting a wall up close: whatever appears at the impact should stay small
	p.reset(Vector3(11.5, 0, 66.0))
	p.yaw = PI / 2.0   # face west, at the buildings
	p.rotation.y = p.yaw
	p.pitch = 0.0
	p.cam.rotation.x = 0.0
	await frames(5)
	await _snap(path, "wallhit_a", func():
		p.select(1)
		p.switch_t = 0.0
		p.guns[1].cool = 0.0
		p.fire(), 4)
	await _snap(path, "wallhit_b", func(): pass, 12)
	p.reset(Vector3(11.5, 0, 66.0))
	p.pitch = -0.05
	await frames(5)
	# more shots, one per effect: <name>_tremor / _cinder / _parry .png
	await _snap(path, "cinder", func():
		p.select(3)
		p.switch_t = 0.0
		p.guns[3].cool = 0.0
		p.pitch = -0.22   # aim at the ground a few metres ahead so the burst is in the open
		p.cam.rotation.x = p.pitch
		p.fire(), 5)
	await _snap(path, "cinder_burst", func(): pass, 14)   # just after the slug bursts
	await _snap(path, "cinder_debris", func(): pass, 60)  # fragments lying on the ground, cooling
	p.pitch = -0.05
	await frames(60)
	await _snap(path, "tremor_a", func():
		p.select(2)
		p.switch_t = 0.0
		p.guns[2].cool = 0.0
		p.guns[2].ammo = 1
		p.fire(), 3)
	await _snap(path, "tremor_b", func(): pass, 4)
	await frames(60)
	# blood: shoot an outlaw standing in front of a building, then burst his head
	p.reset(Vector3(11.5, 0, 70.5))
	p.yaw = atan2(-5.0, 4.5)
	p.rotation.y = p.yaw
	p.pitch = 0.0
	var c6: Cowboy = m.spawn_cowboy("gunslinger", Vector3(16.5, 0, 66.0), 1, true)
	c6.cd = 99.0
	await frames(10)
	var bd := (c6.center() - p.cam.global_position).normalized()
	await _snap(path, "blood", func():
		c6.hp = 400.0
		for i in 3:
			c6.hit(25.0, bd, c6.center() + Vector3(randf_range(-0.1, 0.1), randf_range(-0.2, 0.2), 0), 0.0), 6)
	await _snap(path, "headburst", func():
		c6.hp = 50.0
		c6.hit(200.0, bd, c6.global_position + Vector3.UP * 1.5 * c6.s, 0.0), 8)
	await _snap(path, "stains", func(): pass, 60)
	p.reset(Vector3(11.5, 0, 66.0))
	var c5: Cowboy = m.spawn_cowboy("gunslinger", Vector3(12.5, 0, 59.5), 1, true)
	c5.cd = 99.0
	await frames(10)
	await _snap(path, "parry", func():
		p.parry_cd = 0.0
		p.try_parry()
		p.parried(c5, c5.center() + Vector3.UP * 0.3), 14)


## Looks from p toward a point.
func _look(p: Player, at: Vector3) -> void:
	var v := at - p.cam.global_position
	p.yaw = atan2(-v.x, -v.z)
	p.rotation.y = p.yaw
	p.pitch = atan2(v.y, Vector2(v.x, v.z).length())
	p.cam.rotation.x = p.pitch


## An enterable house from outside, a window shot out, inside, the stairs and the roof.
func _house_shots(m, p: Player, path: String) -> void:
	var lv := G.level
	if lv.houses.is_empty():
		return
	var h: Dictionary = lv.houses[0]
	for hh: Dictionary in lv.houses:
		if hh.stairs >= 0:
			h = hh
	var c: Vector2i = h.door[0]
	var d := Vector3(Houses.DIRS[h.door[1]].x, 0, Houses.DIRS[h.door[1]].y)
	var door := Vector3(c.x + 0.5, 0, c.y + 0.5) + d * 0.5
	var side := Vector3.UP.cross(d)
	p.reset(door + d * 4.5 + side * 1.5)
	await frames(3)
	_look(p, door + Vector3.UP * 1.4 - side * 0.6)
	await _snap(path, "house_out", func(): pass, 10)
	# shoot the nearest pane
	var best: Glass = null
	for gl: Glass in get_tree().get_nodes_in_group("glass"):
		if not gl.broken and (best == null or gl.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position)):
			best = gl
	if best:
		p.reset(best.global_position + best.global_transform.basis.z * 3.0 - Vector3.UP * 1.3 + best.global_transform.basis.x * 0.8)
		await frames(3)
		_look(p, best.global_position)
		await _snap(path, "glass_a", func():
			p.select(1)
			p.switch_t = 0.0
			p.guns[1].cool = 0.0
			p.fire(), 3)
		await _snap(path, "glass_b", func(): pass, 12)
		await _snap(path, "glass_c", func(): pass, 60)
	# inside, from the doorway
	p.reset(door - d * 1.5 + side * 0.25)
	await frames(3)
	var r: Rect2i = h.rect
	_look(p, door - d * 4.0 - side * 1.2 + Vector3.UP * 1.1)
	await _snap(path, "house_in", func(): pass, 10)
	if h.stairs >= 0:
		var ramp: Array = h.ramp
		var dir: Vector3 = (ramp[1] - ramp[0]).normalized()
		var rm: Vector3 = (ramp[0] + ramp[1]) / 2.0
		var rc := Vector3(r.get_center().x, 0, r.get_center().y)
		var away := Vector3(rc.x - rm.x, 0, rc.z - rm.z).normalized()
		p.reset(Vector3(rm.x, 0, rm.z) + away * 1.2 - Vector3(dir.x, 0, dir.z).normalized() * 1.0)
		await frames(3)
		_look(p, (ramp[0] + ramp[1]) / 2.0 + Vector3.UP * 0.8)
		await _snap(path, "stairs", func(): pass, 10)
		p.reset(Vector3(r.get_center().x, 3.1, r.get_center().y) - Vector3(dir.x, 0, dir.z).normalized() * 0.5)
		await frames(3)
		_look(p, p.global_position + Vector3(-dir.z, -0.35, dir.x) * 3.0)
		await _snap(path, "roof", func(): pass, 10)
	_clear(m)


## Runs act, waits n frames, saves <path>_<tag>.png
func _snap(path: String, tag: String, act: Callable, n: int) -> void:
	act.call()
	for i in n:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var out := path.get_basename() + "_" + tag + ".png"
	get_viewport().get_texture().get_image().save_png(out)
	print("SCREENSHOT ", out)

## Each gun frozen part-way through its reload: barrels open with the fired hulls coming out, then the
## hand bringing the new shells to the chambers.
func _reload_shots(p: Player, path: String) -> void:
	p.reset(Vector3(11.5, 0, 66.5))
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.pitch = 0.0
	p.cam.rotation.x = 0.0
	# the Quad Barrel broken open for real: four hulls pop out, then lie on the ground
	p.select(0)
	p.switch_t = 0.0
	await frames(2)
	var q: Dictionary = p.guns[0]
	q.ammo = 0
	p.views[0].sync(q, 4)
	p.start_reload()
	await get_tree().create_timer(BreakAction.T_POP + 0.1).timeout
	await _snap(path, "hulls_pop", func(): pass, 1)
	await get_tree().create_timer(0.12).timeout
	await _snap(path, "hulls_pop2", func(): pass, 1)
	await get_tree().create_timer(2.5).timeout
	var hc := Vector3.ZERO
	var hn := 0
	for hb in BreakAction.hulls.slice(-4):
		if is_instance_valid(hb):
			hc += (hb as Node3D).global_position
			hn += 1
	hc /= maxi(hn, 1)
	print("HULLS landed around ", hc, " player at ", p.global_position)
	var to := hc - p.cam.global_position
	p.yaw = atan2(-to.x, -to.z)
	p.rotation.y = p.yaw
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	p.cam.rotation.x = p.pitch
	await _snap(path, "hulls_floor", func(): pass, 3)
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.pitch = 0.0
	p.cam.rotation.x = 0.0
	for gi in Guns.LIST.size():
		p.select(gi)
		p.switch_t = 0.0
		await frames(2)
		var s: Dictionary = p.guns[gi]
		s.ammo = 0
		p.views[gi].sync(s, Guns.LIST[gi].mag)
		s.cock.fill(false)
		p.start_reload()
		p.hold_reload = true
		var pl: Dictionary = s.plan
		for ph in [["open", float(pl.eject) - 0.01], ["load", float(pl.load) + BreakAction.T_TRIP * 0.52]]:
			await _snap(path, "reload%d_%s" % [gi, ph[0]], func(): s.reload = float(s.rtot) - float(ph[1]), 4)
		p.hold_reload = false
		p.views[gi].finish(s, true)
		s.reload = 0.0
	p.select(0)

func _arg(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


## Run the area test files (tests/areas/*.gd, or just one): their tests(), and with a picture path their
## shots(). Each file is a RefCounted with
##   func tests(t, m, p) -> void          # t = this node: t.check(), t.frames(), t._clear(m), t._snap()...
##   func shots(t, m, p, path) -> void    # optional, pictures for --shot= runs
func _run_areas(m, p: Player, only: String, path: String, shots_only := false) -> void:
	var names := []
	for fn in DirAccess.get_files_at("res://tests/areas"):
		if fn.ends_with(".gd") and not fn.begins_with("_") and (only == "" or fn.trim_suffix(".gd") in only.split(",")):
			names.append(fn)
	names.sort()
	for a in only.split(",", false):
		if not a + ".gd" in names:
			check("area_exists", false, "no tests/areas/%s.gd" % a)
	for fn: String in names:
		var obj = load("res://tests/areas/" + fn).new()
		_clear(m)
		await frames(2)
		p.reset(Vector3(11.5, 0, 66.5))
		if not shots_only and obj.has_method("tests"):
			await obj.tests(self, m, p)
		if path != "" and obj.has_method("shots"):
			_clear(m)
			await frames(2)
			p.reset(Vector3(11.5, 0, 66.5))
			await obj.shots(self, m, p, path)