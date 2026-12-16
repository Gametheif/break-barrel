extends RefCounted
## Enemies area: the F.E.A.R.-style outlaw brain (goap.gd planner, cover, squad, dodge) and the panic run.
## Run only these:  tests/run.ps1 -GodotArgs '--headless','--path','.','--','--autotest','--area=enemies'

var walls: Array[Node] = []


func _wall(pos: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = G.L_WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	b.add_child(mi)
	G.main.add_child(b)
	b.global_position = pos
	walls.append(b)


func _unwall() -> void:
	for w in walls:
		if is_instance_valid(w):
			w.queue_free()
	walls.clear()


## Takes every loose rigid body (not the player) within r of c out of collision and sight; _unpark puts
## them back as they were, so later tests still find them.
func _park_loose(m, c: Vector3, r: float) -> Array:
	var out: Array = []
	var stack: Array = [m]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is RigidBody3D and (n as Node3D).global_position.distance_to(c) < r:
			var b := n as RigidBody3D
			out.append([b, b.collision_layer, b.collision_mask, b.freeze, b.visible])
			b.freeze = true
			b.collision_layer = 0
			b.collision_mask = 0
			b.visible = false
	return out


func _unpark(parked: Array) -> void:
	for e in parked:
		var b = e[0]
		if is_instance_valid(b):
			b.collision_layer = e[1]
			b.collision_mask = e[2]
			b.freeze = e[3]
			b.visible = e[4]


func tests(t, m, p) -> void:
	# --- the planner on its own: cover then fire; with no cover, fight in the open; lost: search first
	var acts: Array = [
		Goap.Action.new("goto_cover", {}, {"in_cover": true}, 2.0),
		Goap.Action.new("attack_cover", {"in_cover": true, "known": true}, {"enemy_hurt": true}, 1.0),
		Goap.Action.new("attack_open", {"known": true}, {"enemy_hurt": true}, 5.0),
		Goap.Action.new("search", {}, {"known": true}, 1.0),
	]
	var names := func(pl: Array) -> String: return ",".join(pl.map(func(a): return a.name))
	var all_ok := func(_a) -> bool: return true
	var no_cover := func(a) -> bool: return a.name != "goto_cover"
	var cost := func(a) -> float: return a.cost
	var p1: String = names.call(Goap.plan({"known": true}, {"enemy_hurt": true}, acts, all_ok, cost))
	var p2: String = names.call(Goap.plan({"known": true}, {"enemy_hurt": true}, acts, no_cover, cost))
	var p3: String = names.call(Goap.plan({"known": false}, {"enemy_hurt": true}, acts, all_ok, cost))
	check_plan(t, p1, p2, p3)

	# --- takes cover: an outlaw in the open with a wall nearby ends up behind something that hides it
	Cowboy.PANIC_CHANCE = 0.0
	p.reset(Vector3(11.5, 0, 66.5))
	_wall(Vector3(13.0, 1.1, 58.5), Vector3(1.6, 2.2, 0.4))
	_wall(Vector3(9.5, 0.5, 57.5), Vector3(2.0, 1.0, 0.4))
	await t.frames(3)
	var c: Cowboy = m.spawn_cowboy("gunslinger", Vector3(11.5, 0, 56.0), 1, false)
	c.cd = 99.0
	c.reckless = false
	var hid := false
	for i in 300:
		await t.frames(1)
		c.cd = 99.0
		if c.at_cover and c._hidden(c.global_position):
			hid = true
			break
	t.check("outlaw_takes_cover", hid, "act=%s cover=%s pos=%s" % [c.act.name if c.act else "-", c.cover, c.global_position])
	# behind low cover it crouches; behind a wall it stands
	await t.frames(40)
	var crouch_ok: bool = c.crouch > 0.8 if c.cover.get("low", false) else c.crouch < 0.2
	t.check("cover_crouch", hid and crouch_ok, "low=%s crouch=%.2f" % [c.cover.get("low", "-"), c.crouch])

	# --- pops out to fire from cover: the gun comes up (aim glint) while it can see you, then it ducks back
	c.cd = 0.0
	var aimed_seen := false
	for i in 200:
		await t.frames(1)
		if c.aim_t > 0.0:
			aimed_seen = c._has_los()
			c.aim_t = 0.0   # don't actually shoot the player
			c.cd = 99.0
			break
	t.check("fires_from_cover", aimed_seen, "act=%s phase=%d" % [c.act.name if c.act else "-", c.phase])

	# --- cover that no longer hides it (you walked round) is given up
	var old: Vector3 = c.cover.get("pos", c.global_position)
	p.reset(old + Vector3(0, 0, -3.5))   # walk round to the far side of its cover
	await t.frames(30)
	t.check("flanked_cover_dropped", hid and c.cover.get("pos", Vector3.INF) != old, "cover=%s" % c.cover)
	t._clear(m)
	await t.frames(2)

	# --- squad: one in cover too long is sent forward while a mate lays down suppressing fire
	p.reset(Vector3(11.5, 0, 66.5))
	var a: Cowboy = m.spawn_cowboy("gunslinger", Vector3(9.5, 0, 50.0), 3, false)
	var b: Cowboy = m.spawn_cowboy("rifleman", Vector3(13.5, 0, 52.0), 3, false)
	await t.frames(2)
	for k in [a, b]:
		k.set_physics_process(false)
		k.at_cover = true
		k.cover = {"pos": k.global_position, "peek": k.global_position + Vector3.RIGHT, "low": false}
		k.cover_t = 30.0
	Cowboy.squad_next.erase(3)
	a._squad()
	var adv := int(a.advance) + int(b.advance)
	var sup := int(a.suppress_t > 0.0) + int(b.suppress_t > 0.0)
	t.check("squad_advance_and_suppress", adv == 1 and sup == 1 and not ((a.advance and a.suppress_t > 0.0) or (b.advance and b.suppress_t > 0.0)),
		"advance=%d suppress=%d" % [adv, sup])
	t._clear(m)
	await t.frames(2)

	# --- dodge: aimed at, it sidesteps quickly
	p.reset(Vector3(11.5, 0, 66.5))
	var d: Cowboy = m.spawn_cowboy("gunslinger", Vector3(11.5, 0, 59.0), 1, false)
	d.cd = 99.0
	await t.frames(5)
	d.reckless = true
	d.dodge_req = true
	var x0 := d.global_position.x
	await t.frames(30)
	t.check("dodge_sidestep", absf(d.global_position.x - x0) > 0.8, "moved %.2f m sideways" % absf(d.global_position.x - x0))
	t._clear(m)
	await t.frames(2)

	# --- panic: the 5 m roll comes out near 10%, once per approach
	p.reset(Vector3(11.5, 0, 66.5))
	var r: Cowboy = m.spawn_cowboy("gunslinger", Vector3(11.5, 0, 63.0), 1, false)
	r.cd = 99.0
	await t.frames(3)
	r.set_physics_process(false)
	Cowboy.PANIC_CHANCE = 0.1
	var n := 0
	var rolls := 600
	for i in rolls:
		r.panic = false
		r.panic_armed = true
		r._sense(3.5)
		n += int(r.panic)
	r.panic = false
	r.panic_armed = true
	r._sense(3.5)
	var was := r.panic
	r.panic = false
	r._sense(3.5)   # still close, already rolled: no second roll
	var again := r.panic
	t.check("panic_chance_10pct", n > rolls * 0.06 and n < rolls * 0.14 and not again, "%d of %d panicked (%.1f%%) reroll=%s first=%s" % [n, rolls, 100.0 * n / rolls, again, was])
	t._clear(m)
	await t.frames(2)

	# --- panic: an outlaw you see within 5 m runs screaming, arms flailing, to cover ~10 m away.
	# On the classic map, north of the start (z 65-80) is open street; a wall 9 m behind the outlaw is
	# cover it can reach (round the wall's end), so the run has somewhere to go whatever else is near.
	Cowboy.PANIC_CHANCE = 1.0
	p.reset(Vector3(11.5, 0, 60.0))
	p.yaw = PI
	p.rotation.y = PI
	# whatever earlier tests left loose here (barrels, ragdoll parts, shards, debris) is set aside for this
	# run, so the street and the way round the wall are the same every time
	var parked := _park_loose(m, Vector3(11.5, 0, 68.0), 18.0)
	Cowboy.claims.clear()
	_wall(Vector3(11.5, 1.1, 72.5), Vector3(4.0, 2.2, 0.4))
	await t.frames(2)
	var start := Vector3(11.5, 0, 63.5)
	var f: Cowboy = m.spawn_cowboy("gunslinger", start, 1, false)
	f.cd = 99.0
	var panicked := false
	var flailed := false
	var far := 0.0
	for i in 600:
		await t.frames(1)
		f.cd = 99.0
		panicked = panicked or f.panic
		flailed = flailed or (f.panic and f.flail_t > 0.2 and f.arm_l.rotation.x > 1.0)
		far = maxf(far, f.global_position.distance_to(p.global_position))
		if panicked and not f.panic:
			break
	var ran := f.global_position.distance_to(start)
	t.check("panic_runs_to_cover", panicked and flailed and ran > 7.0 and far > 9.0 and not f.panic and f._hidden(f.global_position),
		"panicked=%s flailed=%s ran=%.1f m far=%.1f m over=%s hidden=%s pos=%s cover=%s flee_to=%s retries=%d" % [panicked, flailed, ran, far, not f.panic,
		f._hidden(f.global_position), f.global_position, f.cover, f.flee_to, f.flee_tries])
	Cowboy.PANIC_CHANCE = 0.1
	t._clear(m)
	_unwall()
	_unpark(parked)
	await t.frames(2)


func check_plan(t, p1: String, p2: String, p3: String) -> void:
	t.check("goap_plans", p1 == "goto_cover,attack_cover" and p2 == "attack_open" and p3.begins_with("search"), "%s | %s | %s" % [p1, p2, p3])


## Pictures: an outlaw crouched behind low cover, and one running off in a panic.
func shots(t, m, p, path: String) -> void:
	Cowboy.PANIC_CHANCE = 0.0
	p.reset(Vector3(11.5, 0, 66.5))
	p.pitch = -0.05
	_wall(Vector3(11.0, 0.5, 60.0), Vector3(2.0, 1.0, 0.5))
	await t.frames(2)
	var c: Cowboy = m.spawn_cowboy("gunslinger", Vector3(11.0, 0, 58.5), 1, false)
	c.set_physics_process(false)
	c.crouch = 1.0
	c._apply_crouch()
	await t._snap(path, "crouched_cover", func(): pass, 5)
	t._clear(m)
	_unwall()
	Cowboy.PANIC_CHANCE = 1.0
	var f: Cowboy = m.spawn_cowboy("gunslinger", Vector3(11.5, 0, 63.0), 1, false)
	f.cd = 99.0
	for i in 40:
		await t.frames(1)
		f.cd = 99.0
	await t._snap(path, "panic_run", func(): pass, 2)
	Cowboy.PANIC_CHANCE = 0.1
	t._clear(m)
