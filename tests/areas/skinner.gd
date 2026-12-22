extends RefCounted
## The Skinner (gun 6): two vacuum shots, the peeled outlaw, the hides in the barrels and out again.
##   --area=skinner            the checks
##   --area=skinner --pics --shot=C:/path/x.png [--gfx=1|2]     pictures: the peel, the muscle, the hides thrown out

const GUN := 5


func _ready_gun(t, p) -> Dictionary:
	p.select(GUN)
	await t.frames(3)
	p.switch_t = 0.0
	var s: Dictionary = p.guns[GUN]
	s.cool = 0.0
	return s


func _put(t, m, type: String, at: Vector3) -> Cowboy:
	var c: Cowboy = m.spawn_cowboy(type, at, 1, false)
	c.cd = 99.0
	await t.frames(4)
	return c


func _aim(p, c: Cowboy) -> void:
	var to: Vector3 = c.center() - p.cam.global_position
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	p.rotation.y = p.yaw
	p.cam.rotation = Vector3(p.pitch, 0, 0)


func tests(t, m, p) -> void:
	if "--pics" in OS.get_cmdline_user_args():
		return
	ModMenu.god = true
	t._clear(m)
	p.reset(Vector3(11.5, 0, 66.5))
	var s: Dictionary = await _ready_gun(t, p)
	# nobody there: the shell is spent, nothing caught
	p.fire()
	t.check("skinner_misses_clean", s.ammo == 1 and s.sucking == 0 and s.get("hides", {}).is_empty())
	p.reset(Vector3(11.5, 0, 66.5))
	await _ready_gun(t, p)
	var a: Cowboy = await _put(t, m, "gunslinger", Vector3(11.5, 0, 61.0))
	var b: Cowboy = await _put(t, m, "gunslinger", Vector3(12.9, 0, 60.0))
	var was: Mesh = a.meshes.chest
	_aim(p, a)
	p.fire()
	t.check("skinner_takes_the_skin", a.skinned and not b.skinned and a.meshes.chest != was and a.burn_t > 0.0 and a.flames == null, "burn %.1f" % a.burn_t)
	t.check("skinner_leaves_others_dressed", b.meshes.chest != a.meshes.chest)
	var secs := 9.0
	for c in m.get_children():
		if c is Flay and not c.spat and c.victim == a:
			secs = c.secs
	t.check("skinner_is_quick", secs < 0.4, "%.2f s" % secs)
	p.start_reload()
	t.check("skinner_waits_for_the_hide", s.reload == 0.0)
	var said := a.burn_voice.begins_with("fire")
	var from := a.global_position
	await t.frames(62)
	t.check("skinner_hide_in_the_barrel", s.sucking == 0 and s.hides.has(0) and not s.hides.has(1), str(s.hides.keys()))
	var ran := not is_instance_valid(a) or a.global_position.distance_to(from) > 0.4
	t.check("skinned_one_screams_and_runs", said and ran)
	s.cool = 0.0
	_aim(p, b)
	p.fire()
	t.check("skinner_second_barrel", b.skinned and s.ammo == 0)
	var n := Flay.lying.size()
	var hulls := BreakAction.hulls.size()
	var out := false
	for k in 40:
		await t.frames(6)
		out = out or Flay.lying.size() == n + 2
		if s.ammo == 2 and s.reload == 0.0:
			break
	t.check("skinner_reload_throws_hides_out", out and s.hides.is_empty() and BreakAction.hulls.size() >= mini(hulls + 2, BreakAction.MAX_HULLS) and s.ammo == 2)
	var gone := false
	for k in 60:
		await t.frames(6)
		gone = not is_instance_valid(a) and not is_instance_valid(b)
		if gone:
			break
	t.check("skinned_ones_die", gone)
	# every other kind, one of them already knocked down
	var bad := ""
	for type: String in ["brute", "zombie", "guard", "sniper", "gunslinger"]:
		t._clear(m)
		await t.frames(2)
		var c: Cowboy = await _put(t, m, type, Vector3(11.5, 0, 61.0))
		if c.has_method("_finish_rise"):
			c.call("wake")
			for k in 60:
				await t.frames(5)
				if c.can_flay():
					break
		if type == "gunslinger":
			c.ragdoll(Vector3(0, 2, -2))
			await t.frames(5)
		p.reset(Vector3(11.5, 0, 66.5))
		s.cool = 0.0
		_aim(p, c)
		p.fire()
		if not c.skinned:
			bad += type + " kept its skin  "
		for k in 90:
			await t.frames(6)
			if not is_instance_valid(c):
				break
		if is_instance_valid(c):
			bad += type + " still alive  "
	t.check("skinner_works_on_all", bad == "", bad)
	# behind a wall
	t._clear(m)
	p.reset(Vector3(11.5, 0, 66.5))
	ModMenu.god = false
	p.select(0)


func shots(t, m, p, path: String) -> void:
	ModMenu.god = true
	t._clear(m)
	p.reset(Vector3(11.5, 0, 66.5))
	var s: Dictionary = await _ready_gun(t, p)
	await t.frames(20)
	await t._snap(path, "sk_held", func(): pass, 3)
	var a: Cowboy = await _put(t, m, "gunslinger", Vector3(11.5, 0, 62.3))
	a.set_physics_process(false)
	await t.frames(6)
	_aim(p, a)
	p.fire()
	# frozen moments of the peel
	var fl: Flay = null
	for c in m.get_children():
		if c is Flay and not c.spat and c.victim == a:
			fl = c
	fl.set_process(false)
	for u: float in [0.12, 0.25, 0.4, 0.6, 0.8]:
		fl.age = u * fl.secs
		fl._process(0.0)
		await t._snap(path, "sk_peel%02d" % int(u * 100), func(): pass, 2)
	fl.set_process(true)
	await t.frames(20)
	for q: Array in [["front", 0.0], ["side", PI * 0.5], ["back", PI]]:
		a.yaw = q[1] + p.yaw + PI
		a.rotation.y = a.yaw
		p.global_position = a.global_position + (p.global_position - a.global_position).normalized() * 1.9
		await t._snap(path, "sk_muscle_" + q[0], func(): pass, 2)
	s.ammo = 0
	s.ch = [2, 2]
	for k in 60:
		if s.sucking == 0:
			break
		await t.frames(1)
	s.reload = 0.0
	p.start_reload()
	p.hold_reload = true
	(p.views[GUN] as BreakAction).events(s, 0.0, float(s.plan.eject) + 0.001)
	s.reload = s.rtot - float(s.plan.eject) - 0.02
	var out: Flay = Flay.lying[-1]
	out.set_process(false)
	for u: float in [0.12, 0.25, 0.45]:
		out.age = u * HideCloth.DROP_SECS
		out.t = 0.0
		out._process(0.0)
		await t._snap(path, "sk_out%02d" % int(u * 100), func(): pass, 2)
	out.set_process(true)
	p.hold_reload = false
	await t.frames(100)
	p.yaw -= 1.75
	p.pitch = -0.75
	p.rotation.y = p.yaw
	await t._snap(path, "sk_heap", func(): pass, 3)
	p.select(0)
	ModMenu.god = false
