extends RefCounted
## The living body (scripts/body_anim.gd): walking, crouching, aiming, being hit, getting up, zombies, the sniper.
## Run only these:  tests/run.ps1 -GodotArgs '--headless','--path','.','--','--autotest','--area=body_anim'
## With --shot=C:/dir/a.png (and a window) it also draws sheets of poses: a_walk.png, a_aim.png ... each a row of moments.
## --sheet=walk,hits draws only those and tests nothing. On a hilly canyon (--seed=5) feet are checked against the slope.

const DT := 1.0 / 60.0
const BA := preload("res://scripts/body_anim.gd")
var base := Vector3(11.5, 0, 66.5)


func _spawn(m, type: String, pos: Vector3, face := PI) -> Cowboy:
	var c: Cowboy = m.spawn_cowboy(type, pos, 1, true)
	c.cd = 99.0
	c.yaw = face
	c.rotation.y = face
	c.set_physics_process(false)     # the test moves it
	c.set_process(false)
	return c


## Moves c at v (m/s) for n frames of 1/60 s and draws each; each: called after every frame.
func _go(c: Cowboy, v: Vector3, n: int, each := Callable()) -> void:
	for i in n:
		c.velocity = c.velocity.lerp(v, 0.13)
		c.position += c.velocity * DT
		c.position.y = G.level.ground_at(c.position.x, c.position.z)
		c.walk += Vector2(c.velocity.x, c.velocity.z).length() * DT * 3.4
		c._process(DT)
		if each.is_valid():
			each.call()


func _joint(c: Cowboy, b: String) -> Vector3:
	return (c.bones[b] as Node3D).global_position


## How far a knee or elbow is bent (degrees).
func _bend(c: Cowboy, b: String) -> float:
	var a := (c.bones[b] as Node3D).quaternion.get_angle()
	return rad_to_deg(minf(a, TAU - a))


## The sole of a foot above the ground under it (m).
func _sole(c: Cowboy, b: String) -> float:
	var p := _joint(c, b)
	return p.y - 0.14 * c.s - G.level.ground_at(p.x, p.z)


func tests(t, m, p) -> void:
	if Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--sheet=")):
		return
	Cowboy.PANIC_CHANCE = 0.0
	ModMenu.god = true
	if G.level.terrain:   # the road, a little way in
		var z: float = G.level.mh * 0.72
		base = G.level.on_ground(Vector3(G.level.path_x(z), 0, z))
	p.reset(base)
	await t.frames(2)
	await _walking(t, m)
	await _standing(t, m, p)
	await _aiming(t, m, p)
	await _hits(t, m)
	await _rising(t, m, p)
	await _others(t, m, p)
	await _looks(t, m)
	ModMenu.god = false
	Cowboy.PANIC_CHANCE = 0.1
	t._clear(m)
	await t.frames(2)


func _walking(t, m) -> void:
	for k in [["walk", 1.3, 0.0], ["run", 3.4, 0.0], ["strafe", 1.8, PI / 2], ["back", 1.8, PI]]:
		var c := _spawn(m, "gunslinger", G.level.on_ground(base + Vector3(0, 0, -9)))
		var v := Vector3(sin(float(k[2])), 0, cos(float(k[2]))) * float(k[1])   # (it faces +Z)
		_go(c, v, 40)
		var r := {"knee": 0.0, "straight": 180.0, "elbow": 0.0, "low": 9.0, "slide": 0.0, "slid": 0, "down": 0, "off": 0.0, "last": {}, "lift": 0.0, "hip": [9.0, 0.0]}
		_go(c, v, 100, func() -> void:
			for i in 2:
				var sd := "l" if i == 0 else "r"
				r.knee = maxf(r.knee, _bend(c, "shin_" + sd))
				r.straight = minf(r.straight, _bend(c, "shin_" + sd))
				r.elbow = maxf(r.elbow, _bend(c, "fore_" + sd))
				var so := _sole(c, "foot_" + sd)
				r.low = minf(r.low, so)
				r.lift = maxf(r.lift, so)
				var at := _joint(c, "foot_" + sd)
				if c.body.step[i] < 0.0 and absf(c.body.toe[i]) < 0.02:   # flat on the ground: it may not move
					if r.last.has(sd):
						r.slide = maxf(r.slide, Cowboy._flat(at - r.last[sd]) / DT)
						r.down += 1
						r.off = maxf(r.off, absf(so))
					r.last[sd] = at
				else:
					r.last.erase(sd)
			var hy: float = _joint(c, "pelvis").y - c.global_position.y
			r.hip = [minf(r.hip[0], hy), maxf(r.hip[1], hy)])
		t.check("body_%s" % k[0], r.knee > 35.0 and r.straight < 35.0 and r.elbow > 20.0 and r.low > -0.07 and r.off < 0.07 and r.slide < 0.35 and r.down > 20 and r.lift > 0.05,
			"knees %.0f-%.0f deg elbow %.0f, planted feet slide at most %.2f m/s over %d frames, sole %.3f m off the ground when planted, lowest %.3f highest %.3f, hips %.2f-%.2f" % [
			r.straight, r.knee, r.elbow, r.slide, r.down, r.off, r.low, r.lift, r.hip[0], r.hip[1]])
		t._clear(m)
		await t.frames(1)


func _standing(t, m, p) -> void:
	# it breathes and shifts its weight; its feet stay put
	var c := _spawn(m, "gunslinger", G.level.on_ground(base + Vector3(0, 0, -6)))
	_go(c, Vector3.ZERO, 30)
	var f0 := _joint(c, "foot_l")
	var box := AABB(_joint(c, "head"), Vector3.ZERO)
	var worst := 0.0
	for i in 400:
		_go(c, Vector3.ZERO, 1)
		box = box.expand(_joint(c, "head"))
		worst = maxf(worst, _joint(c, "foot_l").distance_to(f0))
	t.check("body_idle", box.size.length() > 0.01 and box.size.length() < 0.15 and worst < 0.02, "head moves %.3f m, foot %.3f m" % [box.size.length(), worst])
	# crouching: the hips go down as they did, the knees fold and both feet are on the ground
	for i in 90:
		c.crouch = minf(1.0, c.crouch + DT * 4.0)
		c._apply_crouch()
		_go(c, Vector3.ZERO, 1)
	var kl := _bend(c, "shin_l")
	var kr := _bend(c, "shin_r")
	var top := (c.head_mi.global_transform * Vector3(0, 1.5, 0)).y - c.global_position.y
	var knee_y := _joint(c, "shin_r").y - G.level.ground_at(_joint(c, "shin_r").x, _joint(c, "shin_r").z)
	t.check("body_crouch", kl > 80.0 and kr > 80.0 and absf(_sole(c, "foot_l")) < 0.05 and _sole(c, "foot_r") > -0.05 and _sole(c, "foot_r") < 0.12 and knee_y > 0.0
		and absf(top - (1.5 - Cowboy.CROUCH_DROP)) < 0.12 and is_equal_approx(c.cap.height, 1.15) and is_equal_approx(c.vis.position.y, -0.6),
		"knees %.0f %.0f deg, soles %.3f %.3f, back knee %.2f m up, head at %.2f (box %.2f)" % [kl, kr, _sole(c, "foot_l"), _sole(c, "foot_r"), knee_y, top, 1.5 - Cowboy.CROUCH_DROP])
	t._clear(m)
	await t.frames(1)


## Where the muzzle was before there were elbows: down a straight arm from the gun shoulder.
func _old_muzzle(c: Cowboy) -> Vector3:
	var l: float = 1.37 if c.type == "sniper" else -float(Cowboy.EGUNS[c.T.gun].muzzle)
	var a := Basis(Vector3.RIGHT, c.arm_a + c.recoil * 0.45)
	return c.vis.global_transform * (Vector3(0.26, 1.32, 0) + a * Vector3(0, -l, -0.03))


func _aiming(t, m, p) -> void:
	for type in ["gunslinger", "rifleman", "brute", "guard", "sniper"]:
		var worst := 0.0
		var off := 0.0
		var hand := 0.0
		var stray := 0.0
		for at in [Vector3(0, 0, -5), Vector3(2, 5, -14)]:
			var floor_ := StaticBody3D.new()   # (the second one stands up on something)
			var cs := CollisionShape3D.new()
			cs.shape = BoxShape3D.new()
			floor_.add_child(cs)
			m.add_child(floor_)
			floor_.global_position = base + at + Vector3.DOWN * 0.5
			var c := _spawn(m, type, base + at)
			await t.frames(2)
			c.set_physics_process(true)
			c.yaw = atan2(-(p.global_position.x - c.global_position.x), -(p.global_position.z - c.global_position.z))
			c._start_aim()
			c.set("snipe_t", 0.9)      # (the sniper takes 1.7 s: shorter here)
			for i in 200:              # to the frame before the shot, in its own time
				await t.frames(1)
				c._process(DT)
				if (c.get("snipe_t") if type == "sniper" else c.aim_t) < 0.03:
					break
			var mz := c.muzzle.global_position
			var line := -(c.bones.fore_r as Node3D).global_basis.y.normalized()
			var to: Vector3 = p.global_position + Vector3.UP * 1.3 - Vector3(c.global_position.x, c._shoulder().y, c.global_position.z)   # (from the middle, as it always was)
			worst = maxf(worst, rad_to_deg(line.angle_to(to)))
			off = maxf(off, mz.distance_to(_old_muzzle(c)) / c.s)
			if c.body.two:
				var fist: Vector3 = (c.bones.fore_l as Node3D).global_transform * Vector3(0, -0.25, 0)
				hand = maxf(hand, fist.distance_to((c.bones.fore_r as Node3D).global_transform * Vector3(0, 0.25 - c.body.grip, 0.04)) / c.s)
				stray = maxf(stray, _bend(c, "fore_l"))
			t._clear(m)
			floor_.queue_free()
			await t.frames(1)
		t.check("body_aim_" + type, worst < 1.5 and off < 0.18 and hand < 0.08, "gun points %.2f deg off you at the shot, muzzle %.3f m from where it was, off hand %.3f m from the fore-end, its elbow %.0f deg" % [worst, off, hand, stray])


func _hits(t, m) -> void:
	# the chest: kicked one way at 3-6 rad/s, on its way back within 0.15 s, settled in the end; the outlaw itself unchanged
	var c := _spawn(m, "brute", G.level.on_ground(base + Vector3(0, 0, -6)))
	c.stagger_cd = 1000.0   # (the flinch only; the stumble is tested in ragdoll.gd)
	_go(c, Vector3.ZERO, 30)
	var q0: Quaternion = (c.bones.chest as Node3D).global_basis.get_rotation_quaternion()
	var cd := c.cd
	c.hurt(14.0, Vector3(0.3, 0, -1).normalized(), 0.0, false, c.global_position + Vector3(0.1, 1.2 * c.s, 0.15))
	var hp := c.hp
	var speed := 0.0
	var top := 0.0
	var top_i := 0
	var was := 0.0
	var clutch := 9.0
	var kick := 0.0                          # (the snap alone, without the pain lean that follows it)
	var kick_i := 0
	for i in 290:
		_go(c, Vector3.ZERO, 1)
		var a := absf(Skel.turn(q0, (c.bones.chest as Node3D).global_basis.get_rotation_quaternion()).length())
		if c.body.ch.length() > kick:
			kick = c.body.ch.length()
			kick_i = i
		if i < 10:
			speed = maxf(speed, (a - was) / DT)
			if a > top:
				top = a
				top_i = i
		was = a
		if i > 20 and i < 80:
			var fist: Vector3 = (c.bones.fore_l as Node3D).global_transform * Vector3(0, -0.25, 0)
			clutch = minf(clutch, fist.distance_to((c.bones.chest as Node3D).global_transform * Vector3(0.0, 0.18, -0.12)) / c.s)
	t.check("body_hit_chest", speed > 2.0 and speed < 7.0 and top > 0.08 and kick_i >= 2 and kick_i <= 6 and was < 0.06 and c.hp == hp and c.cd == cd and c.velocity.length() < 0.01,
		"%.1f rad/s, the snap turns back after %.2f s (%.2f rad); with the pain lean %.2f rad at %.2f s, %.3f rad left after 4.8 s" % [speed, (kick_i + 1) * DT, kick, top, (top_i + 1) * DT, was])
	t.check("body_hit_clutch", clutch < 0.2, "free hand %.2f m from the wound" % clutch)
	# a leg: that knee gives way
	var hip0 := _joint(c, "pelvis").y
	var k0 := _bend(c, "shin_l")
	c.hurt(8.0, Vector3(0, 0, -1), 0.0, false, c.global_position - c.global_basis.x * 0.12 * c.s + Vector3.UP * 0.5 * c.s)
	var low := 9.0
	var bent := 0.0
	_go(c, Vector3.ZERO, 12)
	for i in 20:
		_go(c, Vector3.ZERO, 1)
		low = minf(low, _joint(c, "pelvis").y)
		bent = maxf(bent, _bend(c, "shin_l"))
	_go(c, Vector3.ZERO, 270)
	t.check("body_hit_leg", hip0 - low > 0.07 and bent > k0 + 20.0 and absf(_joint(c, "pelvis").y - hip0) < 0.03, "hips drop %.2f m, knee %.0f -> %.0f deg" % [hip0 - low, k0, bent])
	# while it aims, a hit doesn't turn the gun
	c.set_physics_process(false)
	c.aim_t = 0.5
	c.arm_a = PI / 2
	_go(c, Vector3.ZERO, 60)
	var g0 := -(c.bones.fore_r as Node3D).global_basis.y.normalized()
	var turned := 0.0
	c.hurt(14.0, Vector3(1, 0, -0.4).normalized(), 0.0, false, c.global_position + c.global_basis.x * 0.27 * c.s + Vector3.UP * 1.2 * c.s)
	for i in 40:
		_go(c, Vector3.ZERO, 1)
		turned = maxf(turned, rad_to_deg(g0.angle_to(-(c.bones.fore_r as Node3D).global_basis.y)))
	t.check("body_hit_aim_steady", turned < 0.6, "gun turned %.2f deg" % turned)
	t._clear(m)
	await t.frames(1)


## Where the ragdoll's bones are: the joints, turned as the parts are.
static func bones_of(rag: Ragdoll) -> Dictionary:
	var out := {}
	for n: String in rag.part:
		var ctr: Vector3 = (Ragdoll.SHAPES[n][0] as Vector3) - (Skel.BONES[n][1] as Vector3)
		var x: Transform3D = (rag.part[n] as Node3D).global_transform
		out[n] = Transform3D(x.basis, x * (-ctr * rag.s))
	return out


## Knocks c down so that it ends on its front or back; returns the pose, with c standing there again.
func _down(t, c: Cowboy, back: bool) -> Dictionary:
	var f := -c.global_basis.z
	c.ragdoll(Vector3.UP)
	for part: RigidBody3D in c.rag.parts:   # tip it over the way it should land: the head fast, the feet hardly
		part.linear_velocity = f * (-1.0 if back else 1.0) * (part.global_position.y - c.global_position.y) * 3.5
		part.angular_velocity = c.global_basis.x * (3.5 if back else -3.5)
	c.rag.set_physics_process(false)         # (it doesn't stand it up by itself)
	await t.frames(110)
	var rag := c.rag
	var pose := bones_of(rag)
	c.stand_up(rag.torso.global_position)
	rag.queue_free()
	return pose


func _rising(t, m, p) -> void:
	for back in [false, true]:
		var c := _spawn(m, "gunslinger", G.level.on_ground(base + Vector3(0, 0, -7)))
		await t.frames(1)
		var pose: Dictionary = await _down(t, c, back)
		c.pose_from_rag({})
		var none := c.up_t == 0.0
		c.pose_from_rag(pose)
		c._process(0.0)
		var gap := 0.0
		var turned := 0.0
		for n: String in pose:
			gap = maxf(gap, _joint(c, n).distance_to((pose[n] as Transform3D).origin))
			turned = maxf(turned, rad_to_deg((c.bones[n] as Node3D).global_basis.get_rotation_quaternion().angle_to((pose[n] as Transform3D).basis.get_rotation_quaternion())))
		var on_back := c.body.face_up
		# in its own time, wanting to shoot: it may not until it stands
		c.set_physics_process(true)
		c.cd = 0.0
		var start := c.global_position
		var jump := 0.0
		var acted := false
		var low := 9.0
		var n := 0
		var last := {}
		while c.up_t > 0.0 and n < 200:
			await t.frames(1)
			c._process(DT)
			n += 1
			c.cd = 0.0
			acted = acted or (c.up_t > 0.0 and c.aim_t > 0.0)
			for b in ["head", "pelvis", "fore_l", "foot_l", "foot_r", "shin_l", "shin_r"]:
				var at := _joint(c, b)
				low = minf(low, at.y - G.level.ground_at(at.x, at.z))
				if last.has(b):
					jump = maxf(jump, at.distance_to(last[b]))
				last[b] = at
		var moved := Cowboy._flat(c.global_position - start)
		c.cd = 99.0
		c.set_physics_process(false)
		_go(c, Vector3.ZERO, 40)
		var up := (_joint(c, "head") - _joint(c, "pelvis")).normalized().y
		t.check("body_gets_up_" + ("back" if back else "front"), none and (on_back == back or G.level.terrain != null) and gap < 0.08 and turned < 3.0 and n > 40 and n < 70 and jump < 0.16 and not acted and moved < 0.1
			and low > -0.05 and up > 0.95 and absf(_joint(c, "pelvis").y - c.global_position.y - 0.88) < 0.06,
			"first frame %.3f m %.1f deg from the ragdoll, on its back=%s, %d frames, fastest joint %.2f m a frame, lowest %.2f m, walked %.2f m, aimed=%s, upright %.2f" % [gap, turned, on_back, n, jump, low, moved, acted, up])
		t._clear(m)
		await t.frames(1)


func _others(t, m, p) -> void:
	# a zombie: elbows bent, hands out in front, the right foot hardly lifts
	var z := _spawn(m, "zombie", base + Vector3(0, 0, -6))
	z._finish_rise()
	z.vis.visible = true
	var r := {"l": 0.0, "r": 0.0, "elbow": 180.0, "reach": 9.0, "at": ""}
	_go(z, Vector3(0, 0, 1.2), 60)
	_go(z, Vector3(0, 0, 1.2), 120, func() -> void:
		r.l = maxf(r.l, _sole(z, "foot_l"))
		if _sole(z, "foot_r") > r.r:
			r.r = _sole(z, "foot_r")
			r.at = "step %.2f toe %.2f sink %.2f phase %.2f" % [z.body.step[1], z.body.toe[1], z.body.sink, z.body.ph]
		r.elbow = minf(r.elbow, _bend(z, "fore_l"))
		r.reach = minf(r.reach, ((z.bones.fore_l as Node3D).global_transform * Vector3(0, -0.25, 0) - _joint(z, "chest")).z))
	t.check("body_zombie", r.elbow > 20.0 and r.reach > 0.25 and r.l > r.r * 1.3, "elbow at least %.0f deg, hands %.2f m in front, feet lift %.2f and %.2f m; %s" % [r.elbow, r.reach, r.l, r.r, r.at])
	t._clear(m)
	await t.frames(1)
	# flailing: elbows bend too
	var c := _spawn(m, "gunslinger", base + Vector3(0, 0, -6))
	c.panic = true
	var el := [180.0, 0.0]
	_go(c, Vector3(0, 0, 3.0), 60, func() -> void:
		el[0] = minf(el[0], _bend(c, "fore_l"))
		el[1] = maxf(el[1], _bend(c, "fore_l")))
	t.check("body_flail", el[1] - el[0] > 40.0 and c.arm_l.rotation.x > 0.9, "elbow %.0f-%.0f deg" % el)
	t._clear(m)
	await t.frames(1)


# ------------------------------------------------------------------------------------- pictures

var cam: Camera3D
var strip: Array[Image] = []


## One moment, seen from the side `from` (offset from the outlaw), cut to the outlaw.
func _pic(t, c: Node3D, from: Vector3, up := 0.95) -> void:
	var at := c.global_position + Vector3.UP * up
	cam.global_position = at + from
	cam.look_at(at)
	await t.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var im: Image = t.get_viewport().get_texture().get_image()
	var h := im.get_height()
	var wd := int(h * 0.8)
	im = im.get_region(Rect2i((im.get_width() - wd) / 2, 0, wd, h))
	im.resize(320, 400, Image.INTERPOLATE_BILINEAR)
	im.convert(Image.FORMAT_RGB8)
	strip.append(im)


func _save(path: String, tag: String, cols := 6) -> void:
	var rows := ceili(strip.size() / float(cols))
	var out := Image.create(320 * mini(cols, strip.size()), 400 * rows, false, Image.FORMAT_RGB8)
	for i in strip.size():
		out.blit_rect(strip[i], Rect2i(0, 0, 320, 400), Vector2i(320 * (i % cols), 400 * (i / cols)))
	strip.clear()
	var f := path.get_basename() + "_" + tag + ".png"
	out.save_png(f)
	print("SCREENSHOT ", f)


func shots(t, m, p, path: String) -> void:
	Cowboy.PANIC_CHANCE = 0.0
	ModMenu.god = true
	if G.level.terrain:
		var z: float = G.level.mh * 0.72
		base = G.level.on_ground(Vector3(G.level.path_x(z), 0, z))
	p.reset(base)
	await t.frames(20)
	p.set_physics_process(false)
	p.set_process(false)
	p.vm.visible = false
	G.hud.visible = false
	cam = Camera3D.new()
	cam.fov = 42.0
	m.add_child(cam)
	cam.current = true
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sheet="):
			only = a.substr(8) if a != "--sheet=all" else ""
	for n in ["walk", "limp", "run", "sides", "idle", "crouch", "aim", "hits", "front", "back", "zombie", "climb", "panic", "slope", "fight", "faces", "hands", "looks"]:
		if only == "" or n in only.split(","):
			t._clear(m)
			await t.frames(1)
			await call("_s_" + n, t, m, p, path)
	cam.queue_free()
	p.set_physics_process(true)
	p.set_process(true)
	p.vm.visible = true
	p.cam.current = true
	G.hud.visible = true
	ModMenu.god = false
	Cowboy.PANIC_CHANCE = 0.1
	t._clear(m)


const SIDE := Vector3(-3.0, 0.15, 0.0)
const FRONT := Vector3(1.5, 0.3, 2.7)


func _s_walk(t, m, _p, path: String) -> void:
	var c := _spawn(m, "gunslinger", base + Vector3(0, 0, -9))
	_go(c, Vector3(0, 0, 1.4), 60)
	for i in 6:
		_go(c, Vector3(0, 0, 1.4), 8)
		await _pic(t, c, SIDE)
	for i in 6:
		_go(c, Vector3(0, 0, 1.4), 8)
		await _pic(t, c, FRONT)
	_save(path, "walk")


## Shot in the left leg, walking on.
func _s_limp(t, m, _p, path: String) -> void:
	var c := _spawn(m, "gunslinger", base + Vector3(0, 0, -9))
	c.lame[0] = 1.0
	_go(c, Vector3(0, 0, 1.4), 60)
	for from in [SIDE, FRONT]:
		for i in 6:
			_go(c, Vector3(0, 0, 1.4), 8)
			await _pic(t, c, from)
	_save(path, "limp")


func _s_run(t, m, _p, path: String) -> void:
	for type in ["gunslinger", "rifleman"]:
		var c := _spawn(m, type, base + Vector3(0, 0, -11))
		_go(c, Vector3(0, 0, 3.4), 40)
		for i in 6:
			_go(c, Vector3(0, 0, 3.4), 6)
			await _pic(t, c, SIDE)
		for i in 6:
			_go(c, Vector3(0, 0, 3.4), 6)
			await _pic(t, c, FRONT)
		t._clear(m)
		await t.frames(1)
	_save(path, "run")


func _s_sides(t, m, _p, path: String) -> void:
	for v in [Vector3(1.8, 0, 0), Vector3(0, 0, -1.8)]:
		var c := _spawn(m, "rifleman", base + Vector3(-2, 0, -6))
		_go(c, v, 30)
		for i in 6:
			_go(c, v, 9)
			await _pic(t, c, Vector3(0.6, 0.2, 3.0) if v.x != 0.0 else SIDE)
		t._clear(m)
		await t.frames(1)
	_save(path, "sides")


func _s_idle(t, m, _p, path: String) -> void:
	for type in ["gunslinger", "rifleman", "brute", "guard", "sniper", "zombie"]:
		var c := _spawn(m, type, base + Vector3(0, 0, -6))
		if type == "zombie":
			c._finish_rise()
			c.vis.visible = true
		_go(c, Vector3.ZERO, 40)
		await _pic(t, c, FRONT)
		t._clear(m)
		await t.frames(1)
	_save(path, "idle")


func _s_crouch(t, m, _p, path: String) -> void:
	for type in ["gunslinger", "rifleman"]:
		var c := _spawn(m, type, base + Vector3(0, 0, -6))
		_go(c, Vector3.ZERO, 20)
		for i in 60:
			c.crouch = minf(1.0, c.crouch + DT * 4.0)
			c._apply_crouch()
			_go(c, Vector3.ZERO, 1)
			if i == 7:
				await _pic(t, c, SIDE, 0.7)
		await _pic(t, c, SIDE, 0.7)
		await _pic(t, c, FRONT, 0.7)
		t._clear(m)
		await t.frames(1)
	_save(path, "crouch")


func _s_aim(t, m, _p, path: String) -> void:
	for from in [SIDE, Vector3(-1.9, 0.3, 2.4)]:
		for type in ["gunslinger", "rifleman", "brute", "guard", "sniper"]:
			var c := _spawn(m, type, base + Vector3(0, 0, -6))
			c.los = true
			if type == "sniper":
				c.set("snipe_t", 1.0)
			else:
				c.aim_t = 0.5
			for i in 40:
				c.arm_a += (PI / 2 - c.arm_a) * 0.21
				_go(c, Vector3.ZERO, 1)
			c.glint.visible = false
			await _pic(t, c, from)
			t._clear(m)
			await t.frames(1)
	_save(path, "aim", 5)


func _s_hits(t, m, _p, path: String) -> void:
	for k in [["gunslinger", Vector3(0.05, 1.15, 0.12)], ["rifleman", Vector3(-0.1, 0.5, 0.1)], ["gunslinger", Vector3(0.27, 1.1, 0.0)]]:   # chest, a leg, an arm
		var c := _spawn(m, k[0], base + Vector3(0, 0, -6))
		c.los = true
		_go(c, Vector3.ZERO, 30)
		c.hurt(14.0, Vector3(0.15, 0, -1).normalized(), 0.0, false, c.global_position + (k[1] as Vector3) * Vector3(-1, 1, 1))
		for n in [4, 6, 8, 12, 25, 100]:
			_go(c, Vector3.ZERO, n)
			await _pic(t, c, Vector3(2.2, 0.2, 2.2))
		t._clear(m)
		await t.frames(1)
	_save(path, "hits")


func _get_up(t, m, back: bool, path: String, tag: String) -> void:
	for type in ["gunslinger", "rifleman"]:
		var c := _spawn(m, type, base + Vector3(0, 0, -7))
		await t.frames(1)
		var pose: Dictionary = await _down(t, c, back)
		c.pose_from_rag(pose)
		var from := c.global_basis.x * 3.0 + Vector3.UP * 0.5
		await _pic(t, c, from, 0.6)
		for i in 7:
			for n in 9:
				c.up_t = maxf(0.0, c.up_t - DT)
				c.crouch = 1.0 - smoothstep(0.5, 1.0, 1.0 - c.up_t / c.up_len)
				c._apply_crouch()
				c._process(DT)
			await _pic(t, c, from, 0.6)
		t._clear(m)
		await t.frames(1)
	_save(path, tag, 8)


func _s_front(t, m, _p, path: String) -> void:
	await _get_up(t, m, false, path, "front")


func _s_back(t, m, _p, path: String) -> void:
	await _get_up(t, m, true, path, "back")


func _s_zombie(t, m, _p, path: String) -> void:
	var z := _spawn(m, "zombie", base + Vector3(0, 0, -7))
	z._finish_rise()
	z.vis.visible = true
	_go(z, Vector3(0, 0, 1.2), 40)
	for i in 6:
		_go(z, Vector3(0, 0, 1.2), 9)
		await _pic(t, z, SIDE if i < 3 else FRONT)
	for a in [0.3, 0.1, 0.02]:
		z.atk_t = a
		_go(z, Vector3.ZERO, 2)
		await _pic(t, z, SIDE)
	z.atk_t = 0.0
	for a in [0.8, 0.45, 0.15]:
		z.strike = a
		_go(z, Vector3.ZERO, 2)
		await _pic(t, z, SIDE)
	_save(path, "zombie")


func _s_climb(t, m, _p, path: String) -> void:
	var z := _spawn(m, "zombie", base + Vector3(0, 0, -7))
	z._rise()
	z.yaw = PI
	z.rotation.y = PI
	for i in 12:
		for n in 10:
			if z.state == 1:
				z._rising(DT)
			z._process(DT)
		cam.global_position = z.grave + SIDE
		await _pic(t, z, SIDE + Vector3.UP * (z.grave.y - z.global_position.y), 0.9)
	_save(path, "climb")


func _s_panic(t, m, _p, path: String) -> void:
	var c := _spawn(m, "gunslinger", base + Vector3(0, 0, -9))
	c.panic = true
	c.run_face = true
	_go(c, Vector3(0, 0, 3.6), 30)
	for i in 4:
		_go(c, Vector3(0, 0, 3.6), 7)
		await _pic(t, c, FRONT)
	for i in 60:
		c.crouch = minf(1.0, c.crouch + DT * 4.0)
		c._apply_crouch()
		_go(c, Vector3.ZERO, 1)
	await _pic(t, c, SIDE, 0.7)
	await _pic(t, c, FRONT, 0.7)
	_save(path, "panic")


## Up and down a hill (only on a canyon with hills).
func _s_slope(t, m, _p, path: String) -> void:
	if G.level.terrain == null:
		return
	var best := base
	var steep := 0.0
	for i in 400:   # the steepest bit of open road near by
		var x: float = base.x + (i % 20) * 0.5 - 5.0
		var z: float = base.z + (i / 20) * 1.0 - 14.0
		var d: float = absf(G.level.ground_at(x, z + 0.7) - G.level.ground_at(x, z - 0.7))
		if d > steep and G.level.height_at(x, z) == G.level.ground_at(x, z):
			steep = d
			best = Vector3(x, 0, z)
	for dir in [1.0, -1.0]:
		var c := _spawn(m, "gunslinger", G.level.on_ground(best - Vector3(0, 0, dir * 1.6)), PI if dir > 0.0 else 0.0)
		var from := SIDE
		for a in 16:   # from where the ground and houses leave a clear view, as much from the side as can be
			var d := Vector3(2.8, 1.0, 0.0).rotated(Vector3.UP, (a / 2) * 0.35 + (PI if a % 2 == 1 else 0.0))
			var o: Vector3 = G.level.on_ground(best) + Vector3.UP * 0.6
			if G.ray(o, o + d * 1.1, G.L_WORLD | G.L_PROP).is_empty() and G.ray(o + Vector3(0, 0, 1), o + d + Vector3(0, 0, 1), G.L_WORLD | G.L_PROP).is_empty():
				from = d
				break
		_go(c, Vector3(0, 0, dir * 1.3), 40)
		for i in 5:
			_go(c, Vector3(0, 0, dir * 1.3), 9)
			await _pic(t, c, from)
		_go(c, Vector3.ZERO, 40)
		await _pic(t, c, from)
		t._clear(m)
		await t.frames(1)
	_save(path, "slope")


## A real fight, everything in its own time: the outlaws think, run, aim, get shot and knocked down.
func _s_fight(t, m, p, path: String) -> void:
	p.global_position = base
	cam.global_position = base + Vector3(0.0, 1.6, 0.0)
	cam.look_at(base + Vector3(0, 1.0, -7))
	p.cam.global_transform = cam.global_transform
	for x in [["gunslinger", Vector3(-2.5, 0, -7)], ["rifleman", Vector3(2, 0, -9)], ["brute", Vector3(0, 0, -8)], ["guard", Vector3(3.5, 0, -6)]]:
		(m.spawn_cowboy(x[0], G.level.on_ground(base + (x[1] as Vector3)), 1, false) as Cowboy).reckless = true
	var k := 0
	for i in 12:
		await t.frames(22)
		if i % 3 == 1:
			for c in G.cowboys():
				if c.rag == null and k < 9:
					k += 1
					c.hit(9.0, Vector3(0, 0, -1), c.global_position + Vector3(0.05, 1.1, 0.1), 1.0)
		if i == 4:
			G.cowboys()[0].ragdoll(Vector3(0, 3, -4))
		await RenderingServer.frame_post_draw
		var im: Image = t.get_viewport().get_texture().get_image()
		im.resize(640, 360, Image.INTERPOLATE_BILINEAR)
		im.convert(Image.FORMAT_RGB8)
		strip.append(im)
	var out := Image.create(640 * 3, 360 * 4, false, Image.FORMAT_RGB8)
	for i in strip.size():
		out.blit_rect(strip[i], Rect2i(0, 0, 640, 360), Vector2i(640 * (i % 3), 360 * (i / 3)))
	strip.clear()
	out.save_png(path.get_basename() + "_fight.png")
	print("SCREENSHOT ", path.get_basename() + "_fight.png")

const KINDS := ["gunslinger", "rifleman", "brute", "guard", "sniper", "zombie"]


## Outfits are made one by one as outlaws come: makes the rest of the four.
static func _all(c: Cowboy) -> void:
	while (Cowboy.variants[c.type] as Array).size() < 4:
		c._variant()


## Every outfit stays within the triangle budget (docs/LOOK.md), and making one costs no hitch worth the name.
func _looks(t, m) -> void:
	for type in KINDS:
		Cowboy.variants.erase(type)
		var t0 := Time.get_ticks_usec()
		var c := _spawn(m, type, base + Vector3(0, 0, -6))
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		_all(c)
		var most := 0
		for set_: Dictionary in Cowboy.variants[type]:
			var n := 0
			for b: String in Skel.BONES:
				n += _tris(set_[Skel.mesh_key(b)])
			most = maxi(most, n + (_tris(set_.hat) if type != "guard" else 0) + _tris(set_.gun))      # (the guard's cap shows once the helmet is off)
		if OS.get_cmdline_user_args().has("--parts"):
			var by := {}
			for set_: Dictionary in Cowboy.variants[type]:
				for k: String in set_:
					by[k] = maxi(int(by.get(k, 0)), _tris(set_[k]))
			print(type, by)
			if type == "guard":
				for k: String in c.piece_meshes:
					print(k, _tris(c.piece_meshes[k]))
		if type == "guard":
			for pc: Mesh in c.piece_meshes.values():
				most += _tris(pc)
		t.check("body_tris_" + type, most > 500 and most <= 4000, "%d triangles at most, %d meshes, first one made in %.0f ms" % [most, c.mis.size(), ms])
		t._clear(m)
		await t.frames(1)


static func _tris(me: Mesh) -> int:
	return (me as ArrayMesh).surface_get_array_index_len(0) / 3 if me and me.get_surface_count() > 0 else 0


func _dressed(m, type: String, k: int) -> Cowboy:
	var c := _spawn(m, type, base + Vector3(0, 0, -6))
	if k >= 0:      # outfit k of the four
		_all(c)
		var set_: Dictionary = Cowboy.variants[type][k]
		c.meshes = set_
		for b: String in Skel.BONES:
			for mi in (c.bones[b] as Node3D).get_children():
				if mi is MeshInstance3D and mi.position.is_equal_approx(Skel.mesh_at(b)) and mi != c.gun_mi and mi in c.mis:
					mi.mesh = set_[Skel.mesh_key(b)]
					break
		c.hat_mi.mesh = set_.hat
	if type == "zombie":
		c._finish_rise()
		c.vis.visible = true
	return c


## Every outfit of every type, close, from the front.
func _s_faces(t, m, _p, path: String) -> void:
	cam.fov = 26.0
	for type in KINDS:
		for k in 4:
			var c := _dressed(m, type, k)
			_go(c, Vector3.ZERO, 20)
			if type == "guard" and k > 1:
				c.knock_off("head", Vector3.BACK)
			await _pic(t, c, Vector3(0.45 if k % 2 == 0 else -0.8, 0.12, 1.25) * c.s, 1.52 * c.s)
			t._clear(m)
			for b in t.get_tree().get_nodes_in_group("armour_plates"):
				b.free()
			await t.frames(1)
	cam.fov = 42.0
	_save(path, "faces", 8)


func _s_hands(t, m, _p, path: String) -> void:
	cam.fov = 26.0
	for type in KINDS:
		for aim in [false, true]:
			var c := _dressed(m, type, 0)
			c.los = aim
			for i in 40:
				if aim and type != "zombie":
					c.aim_t = 0.5
					c.set("snipe_t", 1.0)
					c.arm_a += (PI / 2 - c.arm_a) * 0.21
				_go(c, Vector3.ZERO, 1)
			c.glint.visible = false
			var hand: Vector3 = (c.bones.fore_r as Node3D).global_transform * Vector3(0, -0.25, 0) - c.global_position
			await _pic(t, c, Vector3(-1.0, 0.35, 1.0) if aim else Vector3(-0.5, 0.2, 1.4), hand.y)
			await _pic(t, c, Vector3(1.5, 0.2, 0.3), hand.y)
			t._clear(m)
			await t.frames(1)
	cam.fov = 42.0
	_save(path, "hands", 8)


## Every outfit from head to foot, front and back.
func _s_looks(t, m, _p, path: String) -> void:
	for type in KINDS:
		for k in 4:
			var c := _dressed(m, type, k)
			if k == 3:
				c.yaw = 0.0
				c.rotation.y = 0.0
			_go(c, Vector3.ZERO, 30)
			await _pic(t, c, Vector3(1.0, 0.2, 2.6) * c.s, 0.95 * c.s)
			t._clear(m)
			await t.frames(1)
	_save(path, "looks", 8)
