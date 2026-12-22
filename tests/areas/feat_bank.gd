extends RefCounted
## Bank set piece (scripts/feat_bank.gd) and its armoured guards (scripts/enemy_guard.gd).
## The bank itself is only in a procedural canyon that has it: run
##   -- --autotest --area=feat_bank --seed=3 --features=bank   (add --shot=C:/dir/bank.png for pictures)
## On the classic map (the full autotest) the generator and guard tests run, the in-level ones are skipped.

const FB := preload("res://scripts/feat_bank.gd")


func _bank(lv: Level) -> Dictionary:
	for d: Dictionary in lv.features:
		if d.name == "bank":
			return d
	return {}


func tests(t, m, p) -> void:
	_gen_tests(t)
	var bank := _bank(G.level)
	if not bank.is_empty():
		await _level_tests(t, m, p, bank)
	await _guard_tests(t, m, p)


## Generator: the bank is placed in (nearly) every canyon that picks it, the map stays valid, and the
## ground in front of its doors is reachable from the start.
func _gen_tests(t) -> void:
	var tried := 0
	var placed := 0
	var bad := []
	var t0 := Time.get_ticks_msec()
	for s in range(1, 41):
		if not ("bank" in Features.pick(s)):
			continue
		tried += 1
		var out := LevelGen.generate(s)
		var d: Dictionary = {}
		for f: Dictionary in out.get("features", []):
			if f.name == "bank":
				d = f
		if d.is_empty():
			continue
		placed += 1
		var rows: Array = out.rows
		var r: Rect2i = d.rect
		var fi := r.end.x if int(d.face) == 3 else r.position.x - 1
		var door := Vector2i(fi, r.position.y + r.size.y / 2)
		var start := Vector2i(-1, -1)
		for j in rows.size():
			var i := String(rows[j]).find("S")
			if i >= 0:
				start = Vector2i(i, j)
		var cells := 0
		for j in range(r.position.y, r.end.y):
			for i in range(r.position.x, r.end.x):
				cells += 1 if String(rows[j])[i] == FB.CH else 0
		if LevelGen.validate(rows) != "" or not LevelGen._reach(rows, start).has(door) or cells != r.size.x * r.size.y or r.size.x < 5 or r.size.y < 6:
			bad.append(s)
	t.check("bank_generator", tried > 0 and placed >= tried * 0.9 and bad.is_empty(),
		"placed %d of %d canyons that picked it, bad seeds %s, %d ms" % [placed, tried, bad, Time.get_ticks_msec() - t0])


## The bank in this level: big, guards marked, real glass, a roof, and you can walk in through the doors and
## behind the counter.
func _level_tests(t, m, p, bank: Dictionary) -> void:
	var r: Rect2i = bank.rect
	print("BANK seed %d: rect %s face %s guards %d" % [G.level.map_seed, r, bank.face, bank.guards])
	var gm := G.level.markers.filter(func(mk): return mk.get("bank", false))
	t.check("bank_placed", r.size.x >= 5 and r.size.y >= 6 and gm.size() >= 3 and gm.size() <= 5 and gm.all(func(mk): return mk.type == "guard"),
		"rect=%s guards=%d" % [r, gm.size()])
	var panes := 0
	for g: Node3D in p.get_tree().get_nodes_in_group("glass"):
		var gp := g.global_position
		if gp.x > r.position.x - 0.1 and gp.x < r.end.x + 0.1 and gp.z > r.position.y - 0.1 and gp.z < r.end.y + 0.1:
			panes += 1
	t.check("bank_glass", panes >= 24, "panes=%d" % panes)
	# walk in: a person-sized capsule fits at every step from the road through the doors, across the lobby,
	# through the counter's gate and behind it
	var space: PhysicsDirectSpaceState3D = G.main.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.7
	q.shape = cap
	q.collision_mask = G.L_WORLD
	var way: Array = [bank.door_out, bank.portico, bank.lobby, bank.lobby_side, bank.gate, bank.behind]
	var blocked := []
	for k in way.size() - 1:
		var a: Vector3 = way[k]
		var b: Vector3 = way[k + 1]
		var n := int(ceilf(a.distance_to(b) / 0.1))
		for i in n + 1:
			var pt := a.lerp(b, float(i) / maxf(n, 1))
			q.transform = Transform3D(Basis.IDENTITY, pt + Vector3.UP * 1.0)
			if not space.intersect_shape(q, 1).is_empty():
				blocked.append(pt.snapped(Vector3.ONE * 0.1))
				break
	t.check("bank_enterable", blocked.is_empty(), "blocked at %s" % [blocked])
	var lob: Vector3 = bank.lobby
	var up := G.ray(lob + Vector3.UP, lob + Vector3.UP * 8.0, G.L_WORLD)
	var side := G.ray(lob + Vector3.UP * 1.0, lob + Vector3.UP * 1.0 - (FB.frame(bank).n as Vector3) * 9.0, G.L_WORLD)
	t.check("bank_roof_and_walls", up and up.position.y - lob.y > 3.9 and up.position.y - lob.y < 4.3 and side and lob.distance_to(side.position) < 6.0,
		"ceiling %s back %s" % [up.get("position", "none"), side.get("position", "none")])
	# the guards spawn when their section triggers
	var k: int = gm[0].sec
	m.triggered[k] = false
	m.cleared[k] = false
	p.global_position = Vector3(G.level.path_x(Level.SECTIONS[k][1] - 0.5), 0, Level.SECTIONS[k][1] - 0.5)
	for i in 600:
		await t.frames(1)
		if m.pending.is_empty() and i > 20:
			break
	var guards := G.cowboys().filter(func(c): return c.type == "guard")
	t.check("bank_guards_spawn", guards.size() == gm.size() and guards.all(func(c): return c.armour.size() == 6 and not c.roof),
		"guards=%d of %d" % [guards.size(), gm.size()])
	t._clear(m)
	await t.frames(2)


## Armour: a plate turns shots (no damage) until it is shot off, flies off as a RigidBody along the shot and
## lands; then that body part takes damage. Leg, arm and chest zones; dying with plates on.
func _guard_tests(t, m, p) -> void:
	var stage := _stage()   # a floor high over the map: nothing in the way of the flying plates
	var O: Vector3 = stage.position
	p.reset(O + Vector3(0, 0, 4))
	var c: Cowboy = m.spawn_cowboy("guard", O, 1, true)
	await t.frames(3)
	c.set_physics_process(false)   # stand still: the shots go where the plates are
	c.cd = 99.0
	t.check("guard_spawns", c.type == "guard" and c.armour.size() == 6 and not c.roof and c.hp == 120.0,
		"armour=%d hp=%s" % [c.armour.size(), c.hp])
	var zones := {}
	for z: String in c.armour:
		zones[z] = c.zone_of((c.armour[z].mi as Node3D).global_position)
	t.check("guard_zones", zones.keys().all(func(z): return zones[z] == z) and c.zone_of(c.vis.global_transform * Vector3(-0.1, 0.4, 0)) == "leg_l",
		str(zones))
	var dir := Vector3(0, 0, -1)
	var hp0: float = c.hp
	var helm: Node3D = c.armour["head"].mi
	c.hit(12.0, dir, helm.global_position + Vector3(0, 0, 0.1), 1.0)
	t.check("guard_helmet_blocks", c.hp == hp0 and c.armour.has("head") and float(c.armour["head"].hp) < 30.0,
		"hp %s -> %s" % [hp0, c.hp])
	var shots := 1
	var start := helm.global_position
	while c.armour.has("head") and shots < 8:
		c.hit(12.0, dir, helm.global_position + Vector3(0, 0, 0.1), 1.0)
		shots += 1
	var plate: RigidBody3D = null
	for b in p.get_tree().get_nodes_in_group("armour_plates"):
		if b.get_meta("piece") == "helmet":
			plate = b
	t.check("guard_helmet_off", not c.armour.has("head") and shots == 3 and c.hp == hp0 and plate != null and plate.get_child(0) == helm,
		"shots=%d hp=%s plate=%s" % [shots, c.hp, plate])
	c.hit(12.0, dir, c.vis.global_transform * Vector3(0, 1.5, 0.1), 1.0)
	t.check("guard_head_hurts", c.hp < hp0 - 20.0, "hp %s -> %s (12 x 1.8)" % [hp0, c.hp])
	# the breastplate: shots off it, then into the chest
	var hp1: float = c.hp
	var n := 0
	while c.armour.has("chest") and n < 10:
		c.hit(13.0, dir, c.vis.global_transform * Vector3(0.05, 1.1, -0.2), 1.0)
		n += 1
	var hp2: float = c.hp
	c.hit(10.0, dir, c.vis.global_transform * Vector3(0.05, 1.1, -0.2), 1.0)
	t.check("guard_breastplate", n == 4 and hp2 == hp1 and c.hp == hp2 - 10.0, "shots=%d hp %s -> %s -> %s" % [n, hp1, hp2, c.hp])
	# a leg with its plate on, the other plates still there
	c.hit(10.0, dir, c.vis.global_transform * Vector3(0.1, 0.5, -0.1), 1.0)
	t.check("guard_leg_blocks", c.hp == hp2 - 10.0 and c.armour.has("leg_r"), "hp=%s" % c.hp)
	# the plates fly along the shot, bounce and come to rest on the ground
	for i in 240:
		await t.frames(1)
	var rest := []
	for b: RigidBody3D in p.get_tree().get_nodes_in_group("armour_plates"):
		rest.append([b.get_meta("piece"), b.global_position.snapped(Vector3.ONE * 0.01), snappedf(b.linear_velocity.length(), 0.01)])
	var landed: bool = rest.size() == 2 and rest.all(func(e): return e[1].y < O.y + 0.45 and e[1].y > O.y - 0.05 and e[2] < 0.3)
	t.check("guard_plates_land", landed and is_instance_valid(plate) and plate.global_position.z < start.z - 1.0,
		"%s (helmet from %s)" % [rest, start.snapped(Vector3.ONE * 0.01)])
	# dying with plates on: they stay on the ragdoll; the helmet would come off (gone already here)
	var paul: Node3D = c.armour["arm_l"].mi
	c.set_physics_process(true)
	c.hurt(500.0, dir, 2.0)
	await t.frames(2)
	t.check("guard_dies_armoured", (not is_instance_valid(c) or c.dead) and is_instance_valid(paul) and paul.get_parent().get_parent() is RagPart,
		"parent=%s" % (paul.get_parent().get_parent() if is_instance_valid(paul) else null))
	# a fresh guard killed with its helmet on: the helmet flies off
	var c2: Cowboy = m.spawn_cowboy("guard", O + Vector3(-1.5, 0, 0), 1, false)
	await t.frames(2)
	var before: int = p.get_tree().get_nodes_in_group("armour_plates").size()
	c2.hurt(500.0, dir, 2.0)
	await t.frames(2)
	t.check("guard_helmet_flies_on_death", p.get_tree().get_nodes_in_group("armour_plates").size() == before + 1)
	for b in p.get_tree().get_nodes_in_group("armour_plates"):
		b.queue_free()
	t._clear(m)
	await t.frames(2)
	stage.queue_free()
	p.reset(Vector3(11.5, 0, 66.5))


## A 30 m square floor 40 m over the middle of the map (world layer), for tests that need open ground.
func _stage() -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = G.L_WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(30, 1, 30)
	cs.shape = bs
	cs.position = Vector3.DOWN * 0.5
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bs.size
	mi.mesh = bm
	mi.position = cs.position
	mi.material_override = Fx.color_mat(Color(0.75, 0.62, 0.48))
	b.add_child(mi)
	G.main.add_child(b)
	b.global_position = Vector3(G.level.mw / 2.0, 40.0, G.level.mh / 2.0)
	return b


func _look(p: Player, from: Vector3, at: Vector3) -> void:
	p.reset(from)
	await G.main.get_tree().physics_frame
	var to := at - p.cam.global_position
	p.yaw = atan2(-to.x, -to.z)
	p.rotation.y = p.yaw
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	p.cam.rotation.x = p.pitch


func shots(t, m, p, path: String) -> void:
	var bank := _bank(G.level)
	if not bank.is_empty():
		var fr := FB.frame(bank)
		var n: Vector3 = fr.n
		var tt: Vector3 = fr.t
		var front: Vector3 = fr.c
		var down := front + n * 2.2 + tt * 5.5
		await _look(p, down, front + Vector3.UP * 2.6)
		await t._snap(path, "bank_out", func(): pass, 20)
		await _look(p, front + n * 2.2 - tt * 1.5, front + Vector3.UP * 4.0)
		await t._snap(path, "bank_portico", func(): pass, 10)
		await _look(p, bank.portico, (bank.vault as Vector3) + Vector3.DOWN * 0.4)
		await t._snap(path, "bank_in", func(): pass, 15)
		await _look(p, bank.behind, (bank.behind as Vector3) - tt * signf(((bank.behind as Vector3) - front).dot(tt)) * 3.0 + Vector3.UP * 1.0)
		await t._snap(path, "bank_behind", func(): pass, 15)
		# the guards at their posts
		for mk in G.level.markers.filter(func(mk): return mk.get("bank", false)):
			var g: Cowboy = m.spawn_cowboy("guard", mk.pos, mk.sec, true)
			g.cd = 99.0
		await _look(p, front + n * 2.4 - tt * 2.5, front + Vector3.UP * 1.2 - n * 0.5)
		await t._snap(path, "bank_guards", func(): pass, 20)
		t._clear(m)
		await t.frames(2)
	# armour flying off a guard (on the open floor over the map)
	var stage := _stage()
	var O: Vector3 = stage.position
	var c: Cowboy = m.spawn_cowboy("guard", O, 1, false)
	await t.frames(3)
	c.set_physics_process(false)
	await _look(p, O + Vector3(1.0, 0, 3.2), O + Vector3(0, 1.1, 0))
	await t._snap(path, "guard", func(): pass, 10)
	var dir := Vector3(-0.3, 0, -1).normalized()
	for z in ["head", "chest", "arm_r"]:
		while c.armour.has(z):
			c.hit(15.0, dir, (c.armour[z].mi as Node3D).global_position, 1.0)
	await t._snap(path, "guard_armour_flying", func(): pass, 4)
	await t._snap(path, "guard_armour_flying2", func(): pass, 8)
	for i in 120:
		await t.frames(1)
	await _look(p, O + Vector3(1.5, 0, 2.5), O + Vector3(-0.8, 0.2, -2.5))
	await t._snap(path, "guard_armour_landed", func(): pass, 3)
	for b in p.get_tree().get_nodes_in_group("armour_plates"):
		b.queue_free()
	t._clear(m)
	stage.queue_free()
