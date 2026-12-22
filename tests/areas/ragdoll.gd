extends RefCounted
## The muscle-driven ragdoll (ragdoll.gd): do shot outlaws stagger, brace, writhe and go limp, and do the joints hold?
##   --area=ragdoll [--seed=N] [--shot=C:/path/x.png]

func _man(m, pos: Vector3, type := "gunslinger") -> Cowboy:
	var c: Cowboy = m.spawn_cowboy(type, pos, 0, false)
	c.set_physics_process(false)
	return c


## An open, fairly level place on the road.
func _spot(k := 0.72) -> Vector3:
	var lv: Level = G.level
	if lv.terrain == null:
		return Vector3(lv.path_x(lv.mh * k), 0, lv.mh * k)
	var z := lv.mh * k
	return lv.on_ground(Vector3(lv.path_x(z), 0, z))


## Watches a ragdoll: the widest gap at a joint, the worst knee, the fastest part, states gone through.
func _watch(t, r: Ragdoll, frames: int) -> Dictionary:
	return (await _watch_all(t, [r], frames))[0]


func _watch_all(t, rs: Array, frames: int) -> Array:
	var out := []
	for r in rs:
		out.append({"gap": 0.0, "knee": 0.0, "fast": 0.0, "states": [], "steps": 0, "up": 0.0, "bad": false, "low": INF})
	for i in frames:
		await t.get_tree().physics_frame
		for j in rs.size():
			if is_instance_valid(rs[j]):
				_look_at(rs[j], out[j], i)
	return out


func _look_at(r: Ragdoll, o: Dictionary, i: int) -> void:
	if not o.states.has(r.state):
		o.states.append(r.state)
	o.steps = maxi(o.steps, r.steps)
	if r.state == Ragdoll.STAND:
		o.up = i / 60.0
	for n: String in r.part:
		var p: RagPart = r.part[n]
		if not p.global_position.is_finite():
			o.bad = true
			return
		o.fast = maxf(o.fast, p.linear_velocity.length())
		o.low = minf(o.low, p.global_position.y - G.level.ground_at(p.global_position.x, p.global_position.z))
		if n == "pelvis":
			continue
		var off := (Skel.BONES[n][1] as Vector3) - (Ragdoll.SHAPES[n][0] as Vector3)
		o.gap = maxf(o.gap, r._joint(n).distance_to(p.global_transform * (off * r.s)))
		if n.begins_with("shin") and i > 10:
			o.knee = maxf(o.knee, r.bend(n))
	o.h = r.part.pelvis.global_position.y - r.ground
	o.v = r.torso.linear_velocity.length()

## A box to stand on, h high, its edge at `at`, reaching back along +z.
func _ledge(m, at: Vector3, h: float) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = G.L_WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2, h, 2)
	cs.shape = bs
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = Boxes.mesh([[0, 0, 0, 2, h, 2, Color(0.5, 0.36, 0.22)]])
	mi.material_override = G.mat
	b.add_child(mi)
	m.add_child(b)
	b.global_position = at + Vector3(0, h * 0.5, 1.0)
	return b


## Hurt but alive: stumbles as a physics body, holds the place, and goes on holding it once it is itself again.
func _pain(t, m, at: Vector3) -> void:
	for w in [["chest", Vector3(0.05, 1.2, -0.1)], ["belly", Vector3(0.0, 0.95, -0.1)], ["leg", Vector3(0.1, 0.62, -0.05)], ["left arm", Vector3(-0.27, 1.2, 0)], ["right arm", Vector3(0.27, 1.2, 0)]]:
		var near_rag := []
		var near_after := []
		var kept := 0
		var jump := 0.0
		var cs := []
		for i in 3:
			var c := _man(m, G.level.on_ground(at + Vector3(0, 0, i * 2.8 - 4.0)))
			c.yaw = PI
			c.rotation.y = PI
			cs.append(c)
		await t.frames(8)
		for c: Cowboy in cs:
			c.hit(15.0, Vector3(0, 0, -1), c.global_position + c.global_basis * ((w[1] as Vector3) * c.s), 0.4)
		await t.frames(3)
		var n := cs.filter(func(c): return c.rag != null and not c.dead).size()
		var last := {}
		var best := {}
		var after := {}
		for i in 270:
			await t.get_tree().physics_frame
			for c: Cowboy in cs:
				if c.rag:
					var r: Ragdoll = c.rag
					last[c] = [(r.part.chest as RagPart).global_position, r.state]
					var hd: String = r._wound_hand()
					if hd != "" and r.state == Ragdoll.STAND:
						var fist: Vector3 = (r.part["fore" + hd] as RagPart).global_transform * Vector3(0, -0.1 * r.s, 0)
						best[c] = minf(best.get(c, INF), fist.distance_to(r._wound_pos()))
				elif last.has(c) and not after.has(c):
					after[c] = i
					if last[c][1] == Ragdoll.STAND:
						kept += 1
						await t.get_tree().process_frame
						jump = maxf(jump, ((c.bones.chest as Node3D).global_transform * Vector3(0, 0.18, 0)).distance_to(last[c][0]))
						near_after.append(c.body.wound_t < 9.0 and c.body.wound_len > 1.5)
		for c in best:
			near_rag.append(snappedf(best[c], 0.01))
		var info := "stumbled %d/3, kept their feet %d, hand to wound %s m, still nursing it %s, jump %.2f m" % [n, kept, near_rag, near_after, jump]
		t.check("pain_%s" % String(w[0]).replace(" ", "_"), n == 3 and near_rag.size() >= 2 and near_rag.min() < 0.16 and near_after.all(func(a): return a) and jump < 0.2, info)
		t._clear(m)
		await t.frames(2)


func _falls(t, m, at: Vector3) -> void:
	for h in [0.3, 0.7, 1.6]:
		var b := _ledge(m, at, h)
		var c: Cowboy = m.spawn_cowboy("gunslinger", at + Vector3(0, h + 0.02, 0.6), 0, false)
		await t.frames(12)
		c.set_physics_process(false)
		var began := -1
		var arms := 0.0
		var soft := false
		for i in 60:   # walked off the edge by hand
			await t.get_tree().physics_frame
			if c.rag:
				began = i
				break
			c.velocity = Vector3(0, c.velocity.y - 22.0 / 60.0, -2.5)
			c.move_and_slide()
			if c.is_on_floor():
				c.floor_y = c.global_position.y
			elif c._tumbles():
				c.tumble()
		if c.rag:
			var r: Ragdoll = c.rag
			for i in 90:
				await t.get_tree().physics_frame
				if not is_instance_valid(r):
					break
				if r.tumbling:
					for a in ["arm_l", "arm_r"]:
						arms = maxf(arms, (r.part[a] as RagPart).angular_velocity.length())
				soft = soft or (not r.tumbling and r.strength < 0.5)
		c.set_physics_process(true)
		await t.frames(170)
		var up: bool = is_instance_valid(c) and c.rag == null and not c.dead
		if h < 0.4:
			t.check("small_step_no_fall", began < 0, "%.1f m" % h)
		else:
			t.check("falls_%.1f_m" % h, began >= 0 and arms > 4.0 and soft and up, "ragdoll after %d ticks, arms whirl %.1f rad/s, soft landing %s, up again %s" % [began, arms, soft, up])
		t._clear(m)
		b.queue_free()
		await t.frames(2)


## Shot with the guns' own force, a handful of pellets in one frame: what a real blast does.
func _blasts(t, m, at: Vector3) -> void:
	for w in [["body", Vector3(0.03, 1.15, -0.1), 4], ["legs", Vector3(0.1, 0.55, -0.05), 4], ["dead", Vector3(0.03, 1.15, -0.1), 9]]:
		var cs := []
		for i in 4:
			var c := _man(m, G.level.on_ground(at + Vector3(0, 0, i * 2.8 - 5.5)), "rifleman")
			c.yaw = PI
			c.rotation.y = PI
			c.hp = 70.0
			cs.append(c)
		await t.frames(8)
		var from := cs.map(func(c): return c.global_position)
		var rs := []
		for c: Cowboy in cs:
			var spot := c.global_position + c.global_basis * ((w[1] as Vector3) * c.s)
			for k in int(w[2]):
				if not c.dead:
					c.hit(12.0, Vector3(0, 0, -1), spot, 3.0)
			if not c.dead:
				c._process(1.0 / 60.0)
			rs.append(c.rag)
		var got: Array = await _watch_all(t, rs, 100)
		var far := 0.0
		var stood := 0
		var fell := 0
		var fast := 0.0
		for i in 4:
			if is_instance_valid(rs[i]):
				far = maxf(far, Cowboy._flat((rs[i] as Ragdoll).torso.global_position - from[i]))
			stood += 1 if Ragdoll.STAND in got[i].states else 0
			fell += 1 if Ragdoll.DOWN in got[i].states else 0
			fast = maxf(fast, got[i].fast)
		var info := "on their feet first %d/4, down after 1.7 s %d/4, moved at most %.1f m, fastest part %.1f m/s" % [stood, fell, far, fast]
		if w[0] == "dead":
			t.check("blast_dies_on_its_feet", stood >= 3 and far < 3.0, info)
		else:
			for i in 220:
				await t.get_tree().physics_frame
			var up := cs.filter(func(c): return is_instance_valid(c) and not c.dead and c.rag == null).size()
			var limps := cs.filter(func(c): return is_instance_valid(c) and c.lame[1] > 0.9 and c._speed() < 0.6 * float(c.T.speed)).size()
			t.check("blast_%s_floors" % w[0], fell >= 3 and far < 4.0 and up >= 3 and limps == (4 if w[0] == "legs" else 0), info + ", up again %d, limping %d" % [up, limps])
		for r in rs:
			if is_instance_valid(r):
				r.queue_free()
		t._clear(m)
		await t.frames(2)
	# a guard's plates go along when it stumbles
	var g := _man(m, at, "guard")
	await t.frames(4)
	var plates: int = g.get("armour").size()
	g.stagger(Vector3(0, 0, -1))
	var on := (g.get("armour") as Dictionary).values().filter(func(a): return g.rag.is_ancestor_of(a.mi)).size()
	t.check("guard_keeps_plates", plates == 6 and on == plates, "%d of %d on the stumbling body" % [on, plates])
	t._clear(m)
	await t.frames(2)


func tests(t, m, p) -> void:
	if "--pics" in OS.get_cmdline_user_args():
		return
	var was_god: bool = ModMenu.god
	ModMenu.god = true
	t._clear(m)
	var at := _spot()
	p.reset(at + Vector3(0, 0, 11))
	await t.frames(20)
	for b: Node3D in t.get_tree().get_nodes_in_group("barrels"):   # (a body thrown against a powder barrel sets it off)
		if b.global_position.distance_to(at) < 12.0:
			b.queue_free()
	if not "--deaths" in OS.get_cmdline_user_args():
		if not "--blasts" in OS.get_cmdline_user_args():   # (--pain --blasts: only the real guns' blasts)
			await _pain(t, m, at)
			await _falls(t, m, at)
		await _blasts(t, m, at)
	if "--pain" in OS.get_cmdline_user_args():
		ModMenu.god = was_god
		return
	# shot dead in different places
	var got := {}
	for w in [["chest", 1.2], ["belly", 0.95], ["leg", 0.6], ["head", 1.52]]:
		var ups := []
		var stp := 0
		var worst := {"gap": 0.0, "knee": 0.0, "fast": 0.0, "low": INF}
		var limp := 0
		var bad := false
		var rs := []
		for i in 4:   # four at once, well apart along the road
			var c := _man(m, G.level.on_ground(at + Vector3(0, 0, i * 2.6 - 5.0)))
			await t.frames(2)
			var x := 0.1 if w[0] == "leg" else 0.03
			c.hit(400.0, Vector3(0, 0, -1) if i % 2 == 0 else Vector3(0, 0, 1), c.global_position + Vector3(x, float(w[1]) * c.s, 0.05), 0.6)
			rs.append(c.rag)
		for o: Dictionary in await _watch_all(t, rs, 390):
			ups.append(o.up)
			stp += o.steps
			bad = bad or o.bad
			for k in ["gap", "knee", "fast"]:
				worst[k] = maxf(worst[k], o[k])
			worst.low = minf(worst.low, o.low)
			limp += 1 if o.states.back() == Ragdoll.LIMP and o.v < 0.6 and o.h < 0.6 else 0
		for r in rs:
			if is_instance_valid(r):
				r.queue_free()
		await t.frames(2)
		got[w[0]] = ups
		var info := "on its feet %s s, steps %d, joint gap %.3f, knee back %.2f, fastest %.1f, lowest %.2f, at rest %d/4" % [ups.map(func(a): return "%.2f" % a), stp, worst.gap, worst.knee, worst.fast, worst.low, limp]
		t.check("rag_%s_joints" % w[0], not bad and worst.gap < 0.12 and worst.knee < 0.35 and worst.fast < 14.0 and worst.low > -0.1, info)
		t.check("rag_%s_comes_to_rest" % w[0], limp == 4, info)
		if w[0] == "chest":
			t.check("rag_staggers", stp >= 4 and ups.max() > 0.4, info)
	t.check("rag_headshot_drops_at_once", got.head.max() < 0.1, str(got.head))
	# a kick: flies, comes down, gets back up
	var k := _man(m, at)
	await t.frames(4)
	k.ragdoll(Vector3(0, 4.5, -10))
	var kr: Ragdoll = k.rag
	var ko: Dictionary = await _watch(t, kr, 400)
	t.check("rag_kicked_gets_up", is_instance_valid(k) and k.rag == null and not k.dead and k.vis.visible and not ko.bad, str(ko))
	t.check("rag_kicked_joints", ko.gap < 0.2, "gap %.3f" % ko.gap)
	t._clear(m)
	# the same with its wits about it: it gets up from where it lay, with no jump, and only then acts again
	k = m.spawn_cowboy("gunslinger", at, 0, false)
	await t.frames(20)
	k.ragdoll(Vector3(0, 3.0, -7))
	var lay := Vector3.INF
	var jump := -1.0
	var acted := false
	var low := INF
	for i in 420:
		await t.get_tree().physics_frame
		if not is_instance_valid(k) or k.dead:
			break
		if k.rag:
			lay = k.rag.part.pelvis.global_position
			continue
		if jump < 0.0:
			await t.get_tree().process_frame
			jump = (k.bones.pelvis as Node3D).global_position.distance_to(lay + Vector3(0, -0.02, 0))
			low = (k.bones.pelvis as Node3D).global_position.y - k.global_position.y
		if k.up_t > 0.0:
			acted = acted or k.aim_t > 0.0
		else:
			break
	await t.frames(30)
	var tall: float = (k.bones.pelvis as Node3D).global_position.y - k.global_position.y
	t.check("rag_gets_up_from_where_it_lay", jump >= 0.0 and jump < 0.15 and low < 0.6 and not acted and tall > 0.7, "jump %.2f m, hips %.2f m -> %.2f m" % [jump, low, tall])
	t._clear(m)
	# a light shove: keeps its feet, or at worst gets back up
	k = _man(m, at)
	await t.frames(4)
	k.ragdoll(Vector3(1.6, 0, 0))
	ko = await _watch(t, k.rag, 300)
	t.check("rag_light_shove", is_instance_valid(k) and k.rag == null and ko.steps >= 1, str(ko))
	print("  shove kept its feet: ", not ko.states.has(Ragdoll.FALL))
	t._clear(m)
	# many at once: only so many use their muscles
	var rags := []
	for i in Gfx.muscled + 3:
		var c := _man(m, at + Vector3((i % 4) * 1.3 - 2.0, 0, -(i / 4) * 1.4))
		c.hit(400.0, Vector3(0, 0, -1), c.global_position + Vector3(0, 1.2, 0), 0.6)
		rags.append(c.rag)
	var full := Ragdoll.active.size()
	var t0 := Time.get_ticks_usec()
	for i in 10:
		for r: Ragdoll in rags:
			r._live(0.00001)
	var us := float(Time.get_ticks_usec() - t0) / full / 10.0
	t.check("rag_limit", full == Gfx.muscled, "%d of %d use muscles, %.0f us each per tick" % [full, rags.size(), us])
	for r in rags:
		r.queue_free()
	await t.frames(3)
	t.check("rag_none_left", Ragdoll.active.is_empty(), str(Ragdoll.active.size()))
	ModMenu.god = was_god


## --only=chest,leg: just these pictures.
func _wanted(n: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			return n in a.substr(7).split(",")
	return true


## Pictures of living ones: hurt in five places, and off a ledge. (--pics --pain)
func _pain_pics(t, m, p, path: String) -> void:
	var at := _spot(0.6)
	for w in [["chest", Vector3(0.05, 1.2, -0.1)], ["belly", Vector3(0.0, 0.95, -0.1)], ["leg", Vector3(0.1, 0.62, -0.05)], ["larm", Vector3(-0.27, 1.2, 0)], ["rarm", Vector3(0.27, 1.2, 0)], ["floored", Vector3(0.03, 1.15, -0.1)], ["fall", Vector3.ZERO]]:
		if not _wanted(w[0]):
			continue
		seed(3)
		var b: Node3D = null
		var c := _man(m, at)
		c.yaw = atan2(-1.9, -1.5)
		if w[0] == "fall":
			b = _ledge(m, at + Vector3(0, 0, -0.4), 1.2)
			c.global_position = at + Vector3(0, 1.3, -0.65)
			c.yaw = 0.0
		c.rotation.y = c.yaw
		await t.frames(20)
		if w[0] == "fall":
			c.velocity = Vector3(0, 0, -2.6)
			c.tumble()
		else:
			c.hit(45.0 if w[0] == "floored" else 15.0, c.global_basis.z, c.global_position + c.global_basis * ((w[1] as Vector3) * c.s), 0.4)
		var pel := at
		for i in 9:
			for f in 4 if w[0] == "fall" else 13:
				await t.get_tree().physics_frame
			pel = (c.rag.part.pelvis as Node3D).global_position if c.rag else (c.bones.pelvis as Node3D).global_position
			p.cam.global_position = pel + Vector3(1.9, 0.6, 1.5) * (1.4 if b else 0.8)
			p.cam.look_at(pel + Vector3.UP * 0.1)
			await t._snap(path, "pain_%s_%d" % [w[0], i], func(): pass, 1)
		if b:
			b.queue_free()
		t._clear(m)
		await t.frames(3)


func shots(t, m, p, path: String) -> void:
	ModMenu.god = true
	t._clear(m)
	var at := _spot()
	p.reset(at + Vector3(1.5, 0, 4.4))
	p.set_process(false)
	p.set_physics_process(false)
	p.vm.visible = false
	G.hud.visible = false
	if "--pain" in OS.get_cmdline_user_args():
		await _pain_pics(t, m, p, path)
		p.vm.visible = true
		G.hud.visible = true
		p.set_process(true)
		p.set_physics_process(true)
		ModMenu.god = false
		return
	for w in [["chest", 1.2, Vector3(0.25, 0, -1), 0.6], ["belly", 0.98, Vector3(0, 0, 1), 0.4], ["leg", 0.6, Vector3(1, 0, 0.2), 0.8], ["blast", 1.1, Vector3(-0.1, 0.7, 0.9), 5.0]]:
		if not _wanted(w[0]):
			continue
		seed(7)
		var c := _man(m, at)
		c.rotation.y = 2.6
		c.yaw = 2.6
		await t.frames(8)
		p.cam.global_position = c.global_position + Vector3(1.9, 1.6, 1.5)
		p.cam.look_at(c.global_position + Vector3.UP * 0.9)
		await t.frames(2)
		if w[0] == "blast":
			c.ragdoll((w[2] as Vector3) * 5.0)
		else:
			c.hit(400.0, (w[2] as Vector3).normalized(), c.global_position + Vector3(0.06, float(w[1]) * c.s, 0) - (w[2] as Vector3).normalized() * 0.12, w[3])
		var r: Ragdoll = c.rag
		if w[0] != "blast":
			r.max_steps = 4
			r.kneel = w[0] == "belly"
		var pel: Vector3 = at
		for i in 14 if w[0] == "blast" else 9:
			await t._snap(path, "rag_%s_%d" % [w[0], i], func(): pass, 1)
			if is_instance_valid(r):   # the camera keeps beside it
				pel = r.part.pelvis.global_position
			elif is_instance_valid(c):
				pel = (c.bones.pelvis as Node3D).global_position
			if true:
				var look := pel
				p.cam.global_position = look + Vector3(1.9, 0.7, 1.5)
				p.cam.look_at(look)
			for f in 13:
				await t.get_tree().physics_frame
		if is_instance_valid(r):
			r.queue_free()
		t._clear(m)
		await t.frames(3)
	p.vm.visible = true
	G.hud.visible = true
	p.set_process(true)
	p.set_physics_process(true)
	ModMenu.god = false