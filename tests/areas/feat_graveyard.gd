extends RefCounted
## Feature "graveyard" (feat_graveyard.gd, enemy_zombie.gd): the plot is placed beside the path, the dead
## rise when you come near, walk at you, claw you, die to bullets (headshots count extra), kicks and fire,
## and their section clears once they are dead.
## Run only these:  tests/run.ps1 -GodotArgs '--headless','--path','.','--','--autotest','--area=feat_graveyard'
## With the real set piece in the level:  ... '--autotest','--seed=7','--features=graveyard','--area=feat_graveyard'
## Pictures: add '--shot=C:/dir/gy.png' (needs a window, no --headless).


const FW := preload("res://tests/areas/feat_waterfall.gd")   # weigh()


## Open sand with nothing on it, west of the map past the canyon wall (only the floor reaches out there):
## the behaviour tests run there on any map. _spot(d) is the point d m north of it.
func _spot(d := 0.0) -> Vector3:
	return Vector3(-25.0, 0, 50.0 - d)


func _zombie(m, pos: Vector3, sec := 1) -> Cowboy:
	return m.spawn_cowboy("zombie", pos, sec, false)


func _wait_up(t, z, n := 200) -> void:
	for i in n:
		await t.frames(1)
		if not is_instance_valid(z) or z.state == 2:
			return


func tests(t, m, p) -> void:
	var panic0 := Cowboy.PANIC_CHANCE
	# --- placement: a canyon that picks the graveyard gets one, beside the path, off the reserved path,
	# and the map stays valid (2-wide route)
	var picked := 0
	var placed := 0
	var ok := true
	var info := ""
	for s in range(1, 41):
		if not ("graveyard" in Features.pick(s)):
			continue
		picked += 1
		var out := LevelGen.generate(s)
		var gy: Array = (out.features as Array).filter(func(d): return d.name == "graveyard")
		if gy.is_empty():
			continue
		placed += 1
		var r: Rect2i = gy[0].rect
		var rows: Array = out.rows
		for j in range(r.position.y, r.end.y):
			for i in range(r.position.x, r.end.x):
				if String(rows[j])[i] != "+":
					ok = false
					info = "seed %d cell %d,%d not +" % [s, i, j]
			var c: int = out.spine.get(j, -99)
			if c >= r.position.x - 1 and c <= r.end.x:
				ok = false
				info = "seed %d plot on the path at row %d" % [s, j]
		if LevelGen.validate(rows) != "":
			ok = false
			info = "seed %d invalid" % s
	t.check("graveyard_placed", ok and picked > 0 and placed >= picked * 0.85, "placed %d of %d canyons that picked it %s" % [placed, picked, info])

	# --- in a forced canyon (--seed=N --features=graveyard): the set piece built, its dead are markers of its section
	var lv: Level = G.level
	var feat: Array = lv.features.filter(func(d): return d.name == "graveyard")
	if not feat.is_empty():
		var d: Dictionary = feat[0]
		FW.weigh(t, "graveyard", d)
		var zs := lv.markers.filter(func(mk): return mk.type == "zombie")
		var r := Rect2(d.rect)
		var in_plot := zs.all(func(mk): return r.has_point(Vector2(mk.pos.x, mk.pos.z)))
		var secs := {}
		for mk in zs:
			secs[mk.sec] = true
		t.check("graveyard_built", zs.size() >= 4 and zs.size() <= 7 and in_plot and secs.size() == 1 and d.graves.size() >= zs.size(),
			"zombies=%d graves=%d sections=%s rect=%s" % [zs.size(), d.graves.size(), secs.keys(), d.rect])
		await _section_clears(t, m, p, d, zs)
		m.win_t = 0.0   # (a graveyard in the last section: clearing it is about to win the game)
	Cowboy.PANIC_CHANCE = 0.0
	ModMenu.god = false

	# --- rises when you come near (not before), then walks at you
	var base := _spot()
	p.reset(base)
	var z := _zombie(m, _spot(14))
	await t.frames(30)
	var still: bool = z.state == 0 and not z.vis.visible
	p.reset(_spot(8))
	await _wait_up(t, z)
	t.check("zombie_rises_near", still and is_instance_valid(z) and z.state == 2 and absf(z.global_position.y - G.level.ground_at(z.global_position.x, z.global_position.z)) < 0.3,
		"buried while far=%s state=%d y=%.2f" % [still, z.state, z.global_position.y])
	p.reset(base)
	ModMenu.god = true
	await t.frames(5)
	var d0 := Cowboy._flat(z.global_position - p.global_position)
	await t.frames(180)
	var d1 := Cowboy._flat(z.global_position - p.global_position)
	t.check("zombie_walks_at_you", d1 < d0 - 1.5, "%.1f m -> %.1f m in 3 s" % [d0, d1])
	t._clear(m)
	await t.frames(2)

	# --- clawing: within reach it winds up and hurts you (no gun: never aims, nothing to parry)
	ModMenu.god = false
	p.reset(base)
	z = _zombie(m, base + Vector3(0, 0, -1.3))
	await _wait_up(t, z)
	p.hp = 100.0
	var aimed := false
	for i in 240:
		await t.frames(1)
		aimed = aimed or z.aim_t > 0.0
		if p.hp < 100.0:
			break
	t.check("zombie_claws", p.hp < 100.0 and not aimed and not z.glint.visible and not z.parryable, "player hp=%.0f" % p.hp)
	p.hp = 100.0
	t._clear(m)
	await t.frames(2)

	# --- headshots count extra
	ModMenu.god = true
	var za := _zombie(m, base + Vector3(-1.5, 0, -5))
	var zb := _zombie(m, base + Vector3(1.5, 0, -5))
	await _wait_up(t, za)
	await _wait_up(t, zb)
	za.hit(10.0, Vector3.FORWARD, za.global_position + Vector3.UP * 1.5, 0.0)
	zb.hit(10.0, Vector3.FORWARD, zb.global_position + Vector3.UP * 1.0, 0.0)
	var lost_h: float = float(Cowboy.EXTRA_TYPES.zombie.hp) - za.hp
	var lost_b: float = float(Cowboy.EXTRA_TYPES.zombie.hp) - zb.hp
	t.check("zombie_headshot_extra", lost_h > lost_b * 2.5, "head -%.1f body -%.1f" % [lost_h, lost_b])
	t._clear(m)
	await t.frames(2)

	# --- dies to real gunfire (aimed at the head, a few shots of the Quad Barrel; god mode: it claws)
	p.reset(base)
	z = _zombie(m, base + Vector3(0, 0, -5))
	await _wait_up(t, z)
	for i in 400:   # let it come up close, so nothing on the road stands between
		await t.frames(1)
		if Cowboy._flat(z.global_position - p.global_position) < 2.6:
			break
	z.atk_cd = 99.0
	var shots := 0
	for i in 8:
		if not is_instance_valid(z) or z.dead:
			break
		t._look(p, z.global_position + Vector3.UP * 1.45)
		p.select(0)
		p.switch_t = 0.0
		p.guns[0].cool = 0.0
		p.guns[0].reload = 0.0
		p.guns[0].ammo = 4
		p.fire()
		shots += 1
		await t.frames(3)
	t.check("zombie_dies_to_bullets", not is_instance_valid(z) or z.dead, "shots=%d" % shots)
	t._clear(m)
	await t.frames(2)

	# --- kicked over (ragdoll), gets back up; set on fire, burns to death
	p.reset(base)
	z = _zombie(m, base + Vector3(0, 0, -1.2))
	await _wait_up(t, z)
	z.ragdoll(Vector3(0, 3, -6))
	var down: bool = z.rag != null
	var up := false
	for i in 300:
		await t.frames(1)
		if is_instance_valid(z) and z.rag == null:
			up = true
			break
	t.check("zombie_kicked_down_gets_up", down and up)
	z.ignite()
	for i in 360:
		await t.frames(1)
		if not is_instance_valid(z) or z.dead:
			break
	t.check("zombie_burns", not is_instance_valid(z) or z.dead)
	t._clear(m)
	await t.frames(2)

	# --- a section with only the dead in it clears once they are down
	var k := 2
	m.cleared[k] = false
	var zs2 := [_zombie(m, base + Vector3(-2, 0, -12), k), _zombie(m, base + Vector3(2, 0, -12), k)]
	await t.frames(5)
	var held: bool = not m.cleared[k]
	p.reset(base + Vector3(0, 0, -6))
	for c in zs2:
		await _wait_up(t, c)
	for c in zs2:
		if is_instance_valid(c):
			c.hit(500.0, Vector3.FORWARD, c.global_position + Vector3.UP * 1.0, 0.0)
	await t.frames(5)
	t.check("zombie_section_clears", held and m.cleared[k], "held while alive=%s cleared=%s" % [held, m.cleared[k]])
	ModMenu.god = false
	Cowboy.PANIC_CHANCE = panic0
	t._clear(m)
	await t.frames(2)


## The real thing: the graveyard's section triggers, its dead spawn buried, rise as you come to the
## gate, and the section clears once they (and its outlaws) are dead.
func _section_clears(t, m, p, d: Dictionary, zs: Array) -> void:
	ModMenu.god = true
	Cowboy.PANIC_CHANCE = 0.0
	var k: int = zs[0].sec
	t._clear(m)
	await t.frames(2)
	m.triggered[k] = false
	m.cleared[k] = false
	var go: Vector3 = d.gate_out
	p.reset(go + Vector3(float(d.gate) * 1.0, 0, 0))
	for i in 300:
		await t.frames(1)
		if m.pending.is_empty() and i > 20:
			break
	var dead_n := G.cowboys().filter(func(c): return c.type == "zombie").size()
	var buried_or_up := 0
	for i in 240:
		await t.frames(1)
		buried_or_up = G.cowboys().filter(func(c): return c.type == "zombie" and c.state == 2).size()
		if buried_or_up == dead_n:
			break
	t.check("graveyard_dead_rise", dead_n == zs.size() and buried_or_up == dead_n, "spawned=%d of %d risen=%d" % [dead_n, zs.size(), buried_or_up])
	var held: bool = not m.cleared[k]
	for c in G.cowboys():
		if c.sec == k:
			c.hit(1000.0, Vector3.FORWARD, c.center(), 0.0)
	await t.frames(5)
	var left := G.cowboys().filter(func(c): return c.sec == k).map(func(c): return [c.type, c.hp, c.dead, c.get("state"), c.rag != null, c.burn_t])
	t.check("graveyard_section_clears", held and m.cleared[k], "section %d held=%s cleared=%s state=%s pending=%d left=%s" % [k, held, m.cleared[k], G.state, m.pending.size(), left])
	ModMenu.god = false
	t._clear(m)
	await t.frames(2)


func shots(t, m, p, path: String) -> void:
	Cowboy.PANIC_CHANCE = 0.0
	ModMenu.god = true
	var lv: Level = G.level
	var feat: Array = lv.features.filter(func(d): return d.name == "graveyard")
	if not feat.is_empty():   # the set piece from the road, then its dead coming up
		var d: Dictionary = feat[0]
		var r := Rect2(d.rect)
		var c3 := Vector3(r.get_center().x, 0, r.get_center().y)
		var go: Vector3 = d.gate_out
		# up above the road in front of the gate (flying, so it stays up), looking down across the plot
		var from: Vector3 = go + Vector3(float(d.gate) * 1.8, 5.0, 0)
		ModMenu.fly = true
		p.reset(from)
		await t.frames(3)
		t._look(p, c3 + Vector3.UP * 0.2)
		await t._snap(path, "graveyard", func(): pass, 20)
		await _views(t, path, d)
		p.cam.make_current()
		var zs := []
		for g in (d.raised as Array):
			zs.append(m.spawn_cowboy("zombie", g, lv.markers.filter(func(mk): return mk.type == "zombie")[0].sec, false))
		await t.frames(2)
		zs[0].wake(0.0)
		await t._snap(path, "graveyard_rising", func(): pass, 70)
		await t._snap(path, "graveyard_risen", func(): pass, 150)
		await t._snap(path, "graveyard_coming", func(): pass, 160)
		ModMenu.fly = false
		t._clear(m)
		await t.frames(2)
	# up close: one half out of the ground, one on its way (on Main Street of the classic map, else open sand)
	var base := Vector3(11.5, 0, 66.5) if lv.map_seed == 0 else _spot()
	p.reset(base)
	await t.frames(2)
	var a: Cowboy = _zombie(m, base + Vector3(-0.9, 0, -3.2))
	var b: Cowboy = _zombie(m, base + Vector3(1.0, 0, -2.2))
	a.wake(0.0)
	b.wake(0.0)
	await t.frames(30)
	a.set_physics_process(false)
	t._look(p, base + Vector3(0, 0.9, -3))
	await t._snap(path, "zombie_rise", func(): pass, 4)
	a.set_physics_process(true)
	await t.frames(120)
	b.atk_cd = 99.0
	t._look(p, b.global_position + Vector3.UP * 1.2)
	await t._snap(path, "zombie_close", func(): pass, 10)
	ModMenu.god = false
	t._clear(m)


## The yard from a camera of its own: from the gate, along the graves, the tree. (--views: only these)
func _views(t, path: String, d: Dictionary) -> void:
	var lv: Level = G.level
	var cam := Camera3D.new()
	cam.fov = 70.0
	lv.add_child(cam)
	G.hud.visible = false
	var out := Vector3(float(d.gate), 0, 0)
	var go: Vector3 = d.gate_out
	go.y = lv.cell_y((d.rect as Rect2i).get_center())
	var g: Vector3 = d.graves[0]
	g.y = go.y
	var g2: Vector3 = d.graves[d.graves.size() - 1]
	g2.y = go.y
	var c := Vector3((d.rect as Rect2i).get_center().x, go.y, (d.rect as Rect2i).get_center().y)
	var r := Rect2(d.rect)
	var tz := r.position.y + 0.65 if go.z - r.position.y > r.end.y - go.z else r.end.y - 0.65
	var tree := Vector3(go.x - out.x * 1.4, go.y + 1.4, tz)
	for v in [["gate", go + out * 2.6 + Vector3(0, 1.65, 0.6), go + Vector3(0, 1.3, 0)], ["graves", g + Vector3(0.5, 1.5, 2.4), g + Vector3(0.2, 0.3, -0.6)],
			["graves2", g2 + Vector3(-1.0, 1.1, 1.7), g2 + Vector3(-0.2, 0.35, -0.8)], ["tree", tree + Vector3(-out.x * 2.6, 0.5, signf(c.z - tz) * 2.2), tree + Vector3(0, 0.2, 0)],
			["over", c + out * 6.5 + Vector3(0, 4.5, 3.5), c]]:
		cam.look_at_from_position(v[1], v[2])
		cam.make_current()
		await t._snap(path, "yard_" + v[0], func(): pass, 6)
	G.hud.visible = true
	cam.queue_free()