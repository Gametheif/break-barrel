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

	# --- no shot without a clear line: behind a wall, a crate or a barrel it never aims, aiming stops (no
	# parry ring) as soon as you get behind one, and a parry then catches nothing; window glass doesn't stop it
	await _clear_line_tests(t, m, p)
	await _jump_tests(t, m, p)
	p.reset(Vector3(11.5, 0, 66.5))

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
		"advance=%d suppress=%d %s" % [adv, sup, G.cowboys().map(func(k): return [k.type, k.sec, k.global_position, k.at_cover, k.cover_t, k.cover.get("peek"), k.rag != null, k.burn_t, k.panic, k.advance, k.suppress_t, k._want()])])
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
	await _voices(t, m, p)


## What v is playing, as "pool" (its file name without vo_), or "" when silent.
func _saying(v: CharacterVoice) -> String:
	return v.player.stream.resource_path.get_file().get_basename() if v.is_playing() else ""


## --- voices: only the user's recordings (audio/vo), the right ones per enemy, at the right moments
func _voices(t, m, p) -> void:
	Cowboy.PANIC_CHANCE = 0.0
	p.reset(Vector3(11.5, 0, 66.5))
	Cowboy.vo_cache.clear()
	Cowboy.warm_voices()
	var warm := Cowboy.vo_cache.size()
	var reg := {"scared": "vo_enemy_scared", "fire": "vo_enemy_fire", "fire_long": "vo_enemy_fire_long",
		"fall": "vo_enemy_fall", "hurt": "vo_enemy_hurt", "death": "vo_enemy_hurt"}
	var zom := {"fire": "vo_zombie_fire", "grunt": "vo_zombie_grunt", "death": "vo_zombie_grunt"}
	var bad := []
	for type in ["gunslinger", "rifleman", "brute", "guard", "sniper", "zombie"]:
		var c: Cowboy = m.spawn_cowboy(type, Vector3(11.5, 0, 58.0), 1, false)
		var got := {}
		for k in c.vox.pools:
			got[k] = c.vox.pools[k].resource_path.get_file().get_basename()
		if got != (zom if type == "zombie" else reg):
			bad.append("%s pools %s" % [type, got])
		if c.vox_p.get_parent() != c or c.vox_p.max_polyphony != 1 or c.vox.player != c.vox_p:
			bad.append("%s player setup" % type)
		if AudioServer.get_bus_index("Voice") >= 0 and c.vox_p.bus != &"Voice":
			bad.append("%s bus %s" % [type, c.vox_p.bus])
		t._clear(m)
		await t.frames(2)
	t.check("voice_pools", bad.is_empty() and warm == 7 and Cowboy.vo_cache.size() == 7, "%s warmed=%d" % [bad, warm])

	# no enemy script uses the old voices
	var old := []
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd") and (f.begins_with("enemy_") or f in ["cowboy.gd", "ragdoll.gd", "rag_part.gd"]):
			if FileAccess.get_file_as_string("res://scripts/" + f).contains("Sfx.voice"):
				old.append(f)
	t.check("voice_no_old_lines", old.is_empty(), str(old))

	# each trigger, regular enemy
	var said := {}
	var c: Cowboy = await _quiet(t, m, "gunslinger", Vector3(11.5, 0, 58.0))
	c.hurt(5.0, Vector3.BACK, 0.0)
	said.hurt = _saying(c.vox)
	c.start_panic()
	said.panic = _saying(c.vox)
	c.hurt(1.0, Vector3.BACK, 0.0)
	said.panic_hit = _saying(c.vox)      # a hit doesn't cut the scream off
	c.panic = false
	var fires := {}
	for i in 60:
		c.vox.stop_voice()
		c.burn_t = 0.0
		c.ignite()
		fires[_saying(c.vox)] = true
	said.fire = fires.keys()
	said.fire.sort()
	t._clear(m)
	await t.frames(2)
	t.check("voice_triggers", said == {"hurt": "vo_enemy_hurt", "panic": "vo_enemy_scared", "panic_hit": "vo_enemy_scared",
		"fire": ["vo_enemy_fire", "vo_enemy_fire_long"]}, str(said))

	# zombie: its own voice only
	var z: Cowboy = await _quiet(t, m, "zombie", Vector3(11.5, 0, 50.0))
	z._finish_rise()
	z.vis.visible = true
	z.hurt(5.0, Vector3.BACK, 0.0)
	var zs := [_saying(z.vox)]
	z.vox.stop_voice()
	z.vox._last_hurt_time = -1000.0
	z.groan_t = 0.0                      # walking about
	z.groan_next = 0.0
	await t.frames(3)
	zs.append(_saying(z.vox))
	z.ignite()
	zs.append(_saying(z.vox))
	t._clear(m)
	await t.frames(2)
	t.check("voice_zombie", zs == ["vo_zombie_grunt", "vo_zombie_grunt", "vo_zombie_fire"], str(zs))

	# knocked off a 3 m roof: the fall scream; knocked down on flat ground: not
	_wall(Vector3(11.5, 1.5, 58.0), Vector3(3.0, 3.0, 3.0))
	await t.frames(2)
	var r: Cowboy = await _quiet(t, m, "rifleman", Vector3(11.5, 3.05, 58.0), true)
	var g: Cowboy = await _quiet(t, m, "gunslinger", Vector3(11.5, 0, 50.0))
	await t.frames(20)
	var stood := r.global_position.y
	r.ragdoll(Vector3(0, 3, 7))
	g.ragdoll(Vector3(0, 3, -7))
	var rs := ""
	var gs := ""
	for i in 60:
		await t.frames(1)
		rs = _saying(r.vox) if rs == "" else rs
		gs = _saying(g.vox) if gs == "" else gs
	t.check("voice_fall", rs == "vo_enemy_fall" and gs == "", "roof='%s' ground='%s' stood=%.2f" % [rs, gs, stood])
	t._clear(m)
	_unwall()
	await t.frames(2)

	# death: goes on from the corpse after the body is freed; none if the head was blown off
	var res := []
	for type in ["gunslinger", "zombie", "guard"]:
		var d: Cowboy = await _quiet(t, m, type, Vector3(11.5, 0, 58.0))
		if type == "zombie":
			d._finish_rise()
		d.ignite()   # (and it takes over from a burning scream)
		var v := d.vox
		d.hurt(999.0, Vector3.BACK, 1.0)
		var torso = d.rag.torso
		var at0: float = v.player.get_playback_position()
		await t.frames(8)
		var want := "vo_zombie_grunt" if type == "zombie" else "vo_enemy_hurt"
		var ok: bool = not is_instance_valid(d) and is_instance_valid(v) and v.player.get_parent() == torso and _saying(v) == want
		if not ok:
			res.append("%s freed=%s voice=%s at=%.2f" % [type, not is_instance_valid(d), _saying(v) if is_instance_valid(v) else "gone", at0])
		torso.rag.queue_free()
		for b in p.get_tree().get_nodes_in_group("armour_plates"):   # the guard's helmet: later tests count plates
			b.queue_free()
		await t.frames(2)
	t.check("voice_death_outlives_body", res.is_empty(), str(res))
	var hs: Cowboy = await _quiet(t, m, "gunslinger", Vector3(11.5, 0, 58.0))
	var hv := hs.vox
	hs.hurt(5.0, Vector3.BACK, 0.0)
	hs.hurt(999.0, Vector3.BACK, 1.0, true)
	t.check("voice_headshot_silent", not hv.is_playing(), _saying(hv))
	hv.get_parent().rag.queue_free()
	await t.frames(2)

	# six of them on fire: three scream at once, no more
	for i in 6:
		(await _quiet(t, m, "gunslinger", Vector3(8.5 + i * 1.2, 0, 56.0)) as Cowboy).cd = 99.0
	for c6 in G.cowboys():
		c6.ignite()
	var most := 0
	for i in 60:
		await t.frames(1)
		var n := 0
		for v in G.cowboys():
			n += int(v.vox.is_playing())
		most = maxi(most, n)
	t.check("voice_max_three", most == 3, "most at once: %d" % most)
	t._clear(m)
	Cowboy.PANIC_CHANCE = 0.1
	await t.frames(2)


## An outlaw that won't shoot and always cries out when hit (no 60% roll), so each check is certain.
func _quiet(t, m, type: String, pos: Vector3, roof := false) -> Cowboy:
	var c: Cowboy = m.spawn_cowboy(type, pos, 1, roof)
	c.cd = 99.0
	c.vox.light_hit_chance = 1.0
	await t.frames(2)
	return c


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


func _clear_line_tests(t, m, p) -> void:
	var fl := StaticBody3D.new()   # open ground high above the map
	fl.collision_layer = G.L_WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(40, 1, 40)
	cs.shape = bs
	fl.add_child(cs)
	m.add_child(fl)
	fl.global_position = Vector3(18, 89.5, 40)
	var at := Vector3(18, 90, 40)
	var res := ""
	var ok := true
	for layer in [G.L_WORLD, G.L_PROP]:
		p.reset(at)
		var e: Cowboy = m.spawn_cowboy("gunslinger", at + Vector3(0, 0, -8), 7, true)
		e.cd = 99.0
		await t.frames(10)
		# in the open it aims
		e.cd = 0.0
		await t.frames(15)
		var open_aim: bool = e.aim_t > 0.0
		# a block drops in between: the aim stops, the raised pan catches nothing
		var w := StaticBody3D.new()
		w.collision_layer = layer
		var wc := CollisionShape3D.new()
		var wb := BoxShape3D.new()
		wb.size = Vector3(3, 3, 0.5)
		wc.shape = wb
		w.add_child(wc)
		m.add_child(w)
		w.global_position = at + Vector3(0, 1.5, -3)
		await t.frames(3)
		var stopped: bool = e.aim_t <= 0.0
		e.cd = 0.0
		var aimed := false
		p.parry_cd = 0.0
		p.try_parry()
		for i in 90:
			await t.frames(1)
			aimed = aimed or e.aim_t > 0.0
		var safe: bool = p.hp == 100.0 and not e.dead and p.pan_glow <= 0.0
		w.queue_free()
		e.los_t = 0.0
		await t.frames(50)
		var again: bool = e.aim_t > 0.0 or e.cd > 0.6   # (aims again, or has already fired)
		res += " [layer %d open=%s stopped=%s aimed_blocked=%s safe=%s again=%s]" % [layer, open_aim, stopped, aimed, safe, again]
		ok = ok and open_aim and stopped and not aimed and safe and again
		e.queue_free()
		await t.frames(2)
	t.check("no_shot_without_clear_line", ok, res)
	fl.queue_free()


## No hopping: something in the way is walked round; a jump only when stuck behind something low enough.
func _jump_tests(t, m, p) -> void:
	var at := Vector3(18, 90, 40)
	var fl := _block(m, G.L_WORLD, at - Vector3(0, 0.5, 0), Vector3(60, 1, 60))
	p.reset(at + Vector3(0, 0, 14))
	var w := _block(m, G.L_WORLD, at + Vector3(0, 1.5, -6), Vector3(3, 3, 0.4))
	var e: Cowboy = m.spawn_cowboy("brute", at + Vector3(0, 0, -8), 7, false)
	e.reckless = true
	e.keep = 0.0
	var hops := 0
	var far := 0.0
	for i in 420:
		await t.frames(1)
		e.cd = 99.0
		hops += int(e.velocity.y > 4.0)
		far = maxf(far, e.global_position.z - at.z)
	t.check("walks_round_no_hop", hops == 0 and far > -5.0, "hop frames=%d got to z %+.1f (wall at -6)" % [hops, far])
	# stuck for 2 s: jumps a crate, doesn't jump at a tall wall
	e.set_physics_process(false)
	var res := []
	for h in [1.0, 3.0]:
		var b := _block(m, G.L_PROP, e.global_position + Vector3(0, h / 2.0, 0.9), Vector3(2, h, 0.5))
		await t.frames(2)
		e.velocity = Vector3.ZERO
		e.at_cover = false
		e.aim_t = 0.0
		e.stuck = 1
		e.prog_s = 1.0
		e.prog_d = 0.0
		e._headway(Vector3(0, 0, 1), 0.0, 0.1)
		res.append(e.velocity.y > 4.0)
		b.queue_free()
		await t.frames(2)
	t.check("jumps_only_low_things", res == [true, false], "crate, tall wall: %s" % [res])
	e.queue_free()
	w.queue_free()
	fl.queue_free()
	await t.frames(2)


func _block(m, layer: int, pos: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	m.add_child(b)
	b.global_position = pos
	return b
