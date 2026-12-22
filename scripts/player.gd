class_name Player extends CharacterBody3D
## First-person cowboy: movement, the four shotguns, parry (right-click / Q) and kick (F).

const EYE := 1.6
const SPEED := 4.8
const JUMP := 7.6
const GRAV := 22.0
const PARRY_WIN := 0.22
const PAN_ANIM := 0.42           # seconds (real time) the pan stays up after a parry press
# pan pose in camera space: resting low on the left, and raised like a shield in front of the face
static var PAN_REST := Transform3D(Basis.from_euler(Vector3(-1.2, 0.35, 0.4)), Vector3(-0.34, -0.49, -0.46))
static var PAN_UP := Transform3D(Basis.from_euler(Vector3(0.0, 0.12, 0.2)), Vector3(-0.17, -0.27, -0.5))

var cam: Camera3D
var vm: Node3D                 # viewmodel root (child of the camera)
var views := []                # per gun: {"root", "parts": [[MeshInstance3D, anim]], "flash"}
var boot: MeshInstance3D
var pan: Node3D                # left-hand frying pan, raised to parry
var pan_mesh: MeshInstance3D
var pan_glow := 0.0
var vm_fill := -1.0             # a little light on the shaded side of what you hold: Ultra low has no reflections to show it
var pan_threat: Cowboy = null   # the outlaw the raised pan turns towards
var pan_from := Vector3.INF     # once a bullet is parried: where it came from (world)
var pan_dir := Vector3.FORWARD  # where the pan's flat back faces now (camera space), swung towards the threat
var hold_reload := false       # tests: freeze a reload part-way for screenshots
var guns := []                 # per gun: {"ammo", "cool", "reload", "rtot", "recoil", "ch", "cock", "plan"}
var hp := 100.0
var yaw := 0.0
var pitch := 0.0
var cur := 0
var prev_gun := 1
var switch_t := 0.0
var firing := false
var parry_t := 0.0             # > 0 while a parry is active
var parry_cd := 0.0
var parry_anim := 0.0
var kick_t := 0.0
var kick_cd := 0.0
var punch := 0.0
var fov_kick := 0.0    # degrees added to the field of view for a moment (the Tremor's blast)
var bob := 0.0
var sway := Vector2.ZERO
var flash_t := 0.0


func _ready() -> void:
	collision_layer = G.L_PLAYER
	collision_mask = G.L_WORLD | G.L_ENEMY | G.L_PROP
	floor_snap_length = 0.25   # stay on the ground running downhill
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	cam = Camera3D.new()
	cam.position.y = EYE
	cam.fov = 75.0
	cam.near = 0.07   # (raised from 0.03: 2.3x more depth precision, so surfaces close together stop flickering)
	cam.far = 300.0
	add_child(cam)
	cam.current = true
	vm = Node3D.new()
	cam.add_child(vm)
	for g in Guns.LIST:
		var root := BreakAction.new()
		root.visible = false
		vm.add_child(root)
		root.build(g, G.vm_mat)
		views.append(root)
		var st := {"ammo": g.mag, "cool": 0.0, "reload": 0.0, "rtot": 0.0, "recoil": 0.0}
		root.sync(st, g.mag)
		guns.append(st)
	views[0].visible = true
	boot = _vm_mesh(cam, Guns.mesh(Guns.BOOT))
	boot.visible = false
	pan = Node3D.new()
	cam.add_child(pan)
	pan_mesh = _vm_mesh(pan, Guns.mesh(Guns.PAN))


func _vm_mesh(parent: Node, mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = G.vm_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func reset(pos: Vector3) -> void:
	pos.y = maxf(pos.y, G.level.ground_at(pos.x, pos.z) if G.level else 0.0)   # never inside a hill
	global_position = pos
	velocity = Vector3.ZERO
	hp = 100.0
	yaw = 0.0
	pitch = 0.0
	rotation.y = 0.0
	firing = false
	for i in guns.size():
		guns[i].ammo = Guns.LIST[i].mag
		guns[i].cool = 0.0
		guns[i].hides = {}
		guns[i].sucking = 0
		if guns[i].reload > 0.0:
			views[i].finish(guns[i], true)
		guns[i].reload = 0.0
		views[i].sync(guns[i], Guns.LIST[i].mag)


# ---------------------------------------------------------------- input

func _unhandled_input(e: InputEvent) -> void:
	if G.state != "play":
		return
	if e is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var m := e as InputEventMouseMotion
			yaw -= m.relative.x * 0.0022
			pitch = clampf(pitch - m.relative.y * 0.0022, -1.5, 1.5)
			rotation.y = yaw
			sway.x = clampf(sway.x - m.relative.x * 0.00012, -0.03, 0.03)
			sway.y = clampf(sway.y + m.relative.y * 0.00012, -0.03, 0.03)
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if b.pressed:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		match b.button_index:
			MOUSE_BUTTON_LEFT:
				firing = b.pressed
			MOUSE_BUTTON_RIGHT:
				if b.pressed:
					try_parry()
			MOUSE_BUTTON_MIDDLE:
				if b.pressed:
					kick()
			MOUSE_BUTTON_WHEEL_UP:
				if b.pressed:
					select((cur + Guns.LIST.size() - 1) % Guns.LIST.size())
			MOUSE_BUTTON_WHEEL_DOWN:
				if b.pressed:
					select((cur + 1) % Guns.LIST.size())
	elif e is InputEventKey and (e as InputEventKey).physical_keycode == KEY_E:   # shoots like the left button: hold to keep firing
		firing = e.is_pressed()
	elif e is InputEventKey and e.is_pressed() and not e.is_echo():
		var k := (e as InputEventKey).physical_keycode
		match k:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6: select(k - KEY_1)
			KEY_X: select(prev_gun)
			KEY_R: start_reload()
			KEY_Q: try_parry()
			KEY_F, KEY_V: kick()
			KEY_ESCAPE: G.main.pause()


func _k(code: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(code) else 0.0


# ---------------------------------------------------------------- movement

func _physics_process(delta: float) -> void:
	if G.state != "play":
		return
	var ix := _k(KEY_D) - _k(KEY_A) + _k(KEY_RIGHT) - _k(KEY_LEFT)
	var iz := _k(KEY_W) - _k(KEY_S) + _k(KEY_UP) - _k(KEY_DOWN)
	var b := global_transform.basis
	var wish := b.x * ix - b.z * iz
	wish.y = 0.0
	var sprint := Input.is_physical_key_pressed(KEY_SHIFT)
	if ModMenu.fly:   # flying (F1 mod menu): no gravity, move where you look, Space up, Ctrl down
		var cbas := cam.global_transform.basis
		var fdir := -cbas.z * iz + cbas.x * ix + Vector3.UP * (_k(KEY_SPACE) - _k(KEY_CTRL) - _k(KEY_C))
		var fspeed := SPEED * 2.2 * (2.0 if sprint else 1.0)
		var want := fdir.normalized() * fspeed if fdir.length() > 0.01 else Vector3.ZERO
		velocity = velocity.lerp(want, minf(1.0, delta * 8.0))
		move_and_slide()
		return
	if wish.length() > 0.01:
		wish = wish.normalized() * SPEED * (1.6 if sprint else 1.0)
	var acc := minf(1.0, delta * (12.0 if is_on_floor() else 2.5))
	velocity.x = lerpf(velocity.x, wish.x, acc)
	velocity.z = lerpf(velocity.z, wish.z, acc)
	if Input.is_physical_key_pressed(KEY_SPACE) and is_on_floor():
		velocity.y = JUMP
	velocity.y -= GRAV * delta
	var vy := velocity.y
	var was_floor := is_on_floor()
	move_and_slide()
	if is_on_floor() and not was_floor and vy < -9.0:
		G.shake(0.2)
		G.dust.push(global_position, 1.4, 2.5, 1.5)
		Sfx.play("land")
	for i in get_slide_collision_count():   # shove barrels when walking into them
		var c := get_slide_collision(i)
		if c.get_collider() is RigidBody3D:
			(c.get_collider() as RigidBody3D).apply_central_impulse(-c.get_normal() * 3.0)
	if is_on_floor() and Vector2(velocity.x, velocity.z).length() > 2.0 and randf() < delta * 8.0:
		G.dust.push(global_position, 0.6, 1.5, 0.8)


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	fov_kick = move_toward(fov_kick, 0.0, delta * 40.0)
	cam.fov = 75.0 + fov_kick
	vm.visible = G.state == "play" or G.state == "paused"
	if G.state != "play":
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	for st in guns:
		st.cool = maxf(0.0, st.cool - delta)
		st.recoil = st.recoil * exp(-delta * 9.0)
	switch_t = maxf(0.0, switch_t - delta)
	parry_t = maxf(0.0, parry_t - delta)
	parry_cd = maxf(0.0, parry_cd - delta)
	parry_anim = maxf(0.0, parry_anim - real)
	kick_t = maxf(0.0, kick_t - real)
	kick_cd = maxf(0.0, kick_cd - delta)
	punch *= exp(-delta * 7.0)
	sway *= exp(-delta * 6.0)
	var g: Dictionary = Guns.LIST[cur]
	var s: Dictionary = guns[cur]
	var view: BreakAction = views[cur]
	view.sync(s, g.mag)
	if s.reload > 0.0 and parry_anim <= 0.0 and not hold_reload:   # (raising the pan holds the reload: it needs that hand)
		var t0: float = s.rtot - s.reload
		s.reload -= delta
		view.events(s, t0, s.rtot - s.reload)
		if s.reload <= 0.0:
			s.reload = 0.0
			view.finish(s, true)
	if s.ammo == 0 and s.reload == 0.0 and s.cool == 0.0 and switch_t == 0.0:
		start_reload()
	if firing:
		fire()
	if g.get("vacuum", false) and Engine.get_process_frames() % 20 == 0:
		Flay.ready_one()
	_animate_viewmodel(delta, real, g, s)
	var sh := G.trauma * G.trauma
	var t := G.time
	cam.rotation = Vector3(pitch + punch + sh * 0.05 * sin(t * 41.7 + 1.0), sh * 0.05 * sin(t * 37.1), sh * 0.04 * sin(t * 29.3 + 2.0))


func _animate_viewmodel(delta: float, real: float, g: Dictionary, s: Dictionary) -> void:
	var moving := is_on_floor() and Vector2(velocity.x, velocity.z).length() > 0.5
	if moving:
		bob += delta * (13.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 9.0)
	var bx := sin(bob) * 0.012 if moving else 0.0
	var by := -absf(cos(bob)) * 0.012 if moving else 0.0
	var reload: float = s.reload
	var recoil: float = s.recoil
	var drop := switch_t / 0.28
	var pp := 1.0 - parry_anim / PAN_ANIM if parry_anim > 0.0 else 1.0
	var pa := smoothstep(0.0, 0.14, pp) * (1.0 - smoothstep(0.6, 1.0, pp))   # pan up fast, hold, lower
	var ka := sin((1.0 - kick_t / 0.38) * PI) if kick_t > 0.0 else 0.0
	var b := Basis(Vector3.UP, -pa * 0.15) * Basis(Vector3.BACK, -pa * 0.2) * Basis(Vector3.RIGHT, recoil * 0.22 + ka * 0.15) \
		* Basis(Vector3.UP, 0.05 + sway.x * 2.0)
	vm.transform = Transform3D(b.scaled(Vector3.ONE * 0.72), Vector3(0.2 + bx + sway.x + pa * 0.05 + ka * 0.05,
		-0.2 + by + sway.y - drop * 0.3 - pa * 0.06 + ka * 0.05, -0.4 + recoil * 0.07))
	var view: BreakAction = views[cur]
	view.animate(s, s.rtot - reload if reload > 0.0 else -1.0)
	var hk := view.hand_k * (1.0 - pa)
	view.hand.visible = view.hand.visible and pa < 0.5
	var fl: MeshInstance3D = view.flash
	fl.visible = flash_t > 0.0
	fl.rotation.z = randf() * 3.0
	flash_t -= real
	var pr_xf := PAN_REST.interpolate_with(_pan_up(real), pa) if pa > 0.0 else PAN_REST
	pr_xf.origin += Vector3(bx * 0.7 + sway.x, by * 0.7 + sway.y - drop * 0.05 - ka * 0.1 - hk * 0.45, 0)
	pan.transform = pr_xf
	pan_glow = maxf(0.0, pan_glow - real * 2.5)
	var fill := 0.5 if Gfx.mode == Gfx.ULTRA else 0.0
	if fill != vm_fill:
		vm_fill = fill
		boot.set_instance_shader_parameter("glow", fill)
		for mi: MeshInstance3D in vm.find_children("*", "MeshInstance3D", true, false):
			if mi.material_override == G.vm_mat:
				mi.set_instance_shader_parameter("glow", fill)
	pan_mesh.set_instance_shader_parameter("glow", maxf(pan_glow * 0.9, fill))
	boot.visible = ka > 0.0
	if ka > 0.0:
		# the knee comes up, then the sole goes forward: toes up, the leg running back under you
		boot.transform = Transform3D(Basis(Vector3.UP, 0.06) * Basis(Vector3.RIGHT, 0.75 + ka * 0.95), Vector3(-0.06, -0.85 + ka * 0.5, -0.25 - ka * 0.5))


# ---------------------------------------------------------------- weapons

func select(i: int) -> void:
	if i == cur or i < 0 or i >= Guns.LIST.size():
		return
	if guns[cur].reload > 0.0:
		views[cur].finish(guns[cur], false)
	guns[cur].reload = 0.0
	views[cur].visible = false
	prev_gun = cur
	cur = i
	switch_t = 0.28
	views[cur].visible = true


func start_reload() -> void:
	var s: Dictionary = guns[cur]
	if s.reload > 0.0 or s.ammo >= Guns.LIST[cur].mag or switch_t > 0.0 or s.get("sucking", 0) > 0:
		return
	s.rtot = (views[cur] as BreakAction).plan(s)
	s.reload = s.rtot


func fire() -> void:
	var g: Dictionary = Guns.LIST[cur]
	var s: Dictionary = guns[cur]
	if s.cool > 0.0 or s.reload > 0.0 or switch_t > 0.0:
		return
	if s.ammo <= 0:
		Sfx.play("empty")
		s.cool = 0.3
		start_reload()
		return
	var view: BreakAction = views[cur]
	view.sync(s, g.mag)
	var chamber := view.fire(s)
	view.flash.position = view.muzzle_of(chamber) + Vector3(0, 0, -0.08)
	s.cool = g.cooldown
	s.recoil = g.recoil
	var oil_shot: bool = g.get("oil", false) and chamber == 0   # Kindling Coach: chamber 0 is the oil barrel
	Sfx.play("match" if g.get("oil", false) and not oil_shot else g.sound)
	var cb := cam.global_transform.basis
	var f := -cb.z
	var r := cb.x
	var u := cb.y
	var eye := cam.global_position
	var muzzle := eye + f * 0.7 + r * 0.17 - u * 0.14
	if g.get("vacuum", false):
		_vacuum(g, s, chamber, eye, f)
		return
	flash_t = 0.05
	Fx.flash(muzzle, Color(1.0, 0.75, 0.4), 2.2, 7.0, 0.06)
	G.shake(g.shake)
	punch += g.kick
	if g.get("oil", false):
		if oil_shot:
			# a fast spray of coal oil, a cone that reaches about 8 m and wets whatever it lands on
			# (each drop bounces once, wetting a second spot)
			Liquid.spray(muzzle + f * 0.15, (f + Vector3.UP * 0.04).normalized(), 520, 32.0, 13.0, 1.1, 1)
			Fx.burst(muzzle + f * 0.3, 2, Color(0.75, 0.62, 0.35, 0.12), 2.0, 0.4, 0.12, {"grow": true, "dir": f, "spread": 15.0})
		else:
			# a fan of lit matches, flaring as they leave the barrel
			# (as fast as the oil spray; the light matches slow down in the air about as quickly)
			for k in 14:
				var md := (f + r * randf_range(-0.11, 0.11) + u * randf_range(-0.04, 0.1)).normalized()
				var mt := Match.new()
				mt.setup(muzzle + f * 0.1, md * 32.0 * randf_range(0.35, 1.0) + Vector3(velocity.x, 0, velocity.z) * 0.5)
				G.main.add_child(mt)
			Fx.burst(muzzle + f * 0.15, 8, Color(1.6, 0.9, 0.35), 4.0, 0.15, 0.05, {"add": true, "dir": f, "spread": 20.0})
			Fire.sim().ignite_at(muzzle + f * 0.5, 0.6)
		return
	if g.get("projectile", false):
		var mb := Shockwave.new()   # small blast ring at the barrel
		mb.setup_muzzle(muzzle, f, 0.45)
		G.main.add_child(mb)
		# black powder: a thick cloud of grey-white smoke and a few burning grains out of the bell
		# (starts a little ahead and rolls away, so it never fills the screen)
		Fx.burst(muzzle + f * 0.9, 3, Color(0.86, 0.84, 0.8, 0.08), 4.0, 0.8, 0.08, {"grow": true, "dir": f, "spread": 20.0, "damp": 2.0, "radius": 0.05})
		Fx.streaks(muzzle, f, 8, Color(1.5, 0.7, 0.25), 9.0, 0.3, 0.05, {"spread": 18.0, "grav": 8.0})
		var pr := Projectile.new()
		pr.setup(muzzle, f * Projectile.SLUG_SPEED + Vector3(velocity.x, 0, velocity.z) * 0.5 + Vector3.UP * 0.5, true)
		G.main.add_child(pr)
		return
	var ex: Array[RID] = [get_rid()]
	for k in int(g.pellets):
		var a := randf() * TAU
		var m := sqrt(randf()) * float(g.spread)
		var d := (f + r * cos(a) * m + u * sin(a) * m).normalized()
		var end := eye + d * 45.0
		var h := G.shot_ray(eye, end, G.SHOT_MASK, ex)
		if h:
			end = h.position
			var dmg: float = g.dmg * clampf(1.35 - eye.distance_to(end) / 14.0, 0.25, 1.0)
			var c: Object = h.collider
			if c.has_method("hit"):
				c.hit(dmg, d, end, g.knock)
			if not (c is Cowboy or c is RagPart):
				Fx.impact(end, h.normal)
				if h.normal.y > 0.5:
					G.dust.push(end, 0.25, 0.6, 0.6)
			else:
				Fx.burst(end, 2, Color(0.85, 0.72, 0.55, 0.5), 2.5, 0.35, 0.05, {"grav": 10.0})
		if k % 2 == 0:
			Fx.tracer(muzzle + d * 1.5, end, 0.014, Color(1.6, 1.3, 0.85, 0.9), 0.09)
		if k % 3 == 0:
			Fx.air_trail(muzzle, end, 0.45)
	var push: float = g.get("push", 0.0)
	if push > 0.0:
		velocity.x -= f.x * push
		velocity.z -= f.z * push
		if f.y < -0.2:   # shotgun jump
			velocity.y = maxf(velocity.y, 0.0) - f.y * push * 1.25
	if g.get("shock", false):
		# the blast leaves the gun's mouth: a tight ring of bent air at the barrel, then a wave front
		# travels out in a cone along the shot, throwing what is inside it; the view kicks wide
		var mb := Shockwave.new()
		mb.setup_muzzle(muzzle + f * 0.1, f, 0.6, true, 4.0, 0.06, 0.08)
		G.main.add_child(mb)
		var sw := Shockwave.new()
		sw.setup_cone(muzzle, f, 12.0, 32.0, 24.0)
		G.main.add_child(sw)
		fov_kick = 7.0


## The Skinner: no lead and no flash. Air rushes into the barrel, and whoever you point it at loses clothes and skin to it
## (Cowboy.flay, Flay): they fly into this barrel and stay there until the reload throws them out.
func _vacuum(g: Dictionary, s: Dictionary, chamber: int, eye: Vector3, f: Vector3) -> void:
	var view: BreakAction = views[cur]
	var mouth := func() -> Vector3: return view.global_transform * view.muzzle_of(chamber)
	G.shake(g.shake)
	punch += g.kick
	fov_kick = -5.0
	var at: Vector3 = mouth.call()
	var c := _vacuum_target(eye, f)
	var far := eye.distance_to(c.center()) if c else 7.0
	# dust and air drawn in from all round the line of the shot
	for k in 5:
		var from := eye + f * minf(far, 9.0) * randf_range(0.35, 1.0) + Vector3(randf_range(-1, 1), randf_range(-0.8, 0.8), randf_range(-1, 1)) * 0.9
		var to := at - from
		Fx.burst(from, 3, Color(0.8, 0.7, 0.55, 0.16), to.length() * 2.2, 0.4, 0.05, {"dir": to.normalized(), "spread": 3.0, "grav": 0.0, "radius": 0.3})
	for k in 3:
		Fx.air_trail(eye + f * minf(far, 12.0) + Vector3(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5), randf_range(-0.5, 0.5)), at, 0.5)
	if c == null:
		return
	var hides: Dictionary = s.get_or_add("hides", {})
	s.sucking = int(s.get("sucking", 0)) + 1
	Sfx.play("flay")
	Fx.blood(c.center(), (at - c.center()).normalized() + Vector3.UP * 0.15, 26, 6.0, 40.0, 0.8)
	Flay.strip(c, mouth, func(hide: Dictionary) -> void:
		hides[chamber] = hide
		s.sucking = maxi(int(s.sucking) - 1, 0)
		s.recoil = maxf(float(s.recoil), 0.35)      # the gun jerks as it swallows
		Sfx.play("thunk", 0.8))
	c.flay(at)


## The outlaw the Skinner is pointed at: the one nearest the crosshair within a narrow cone, with nothing solid between.
func _vacuum_target(eye: Vector3, f: Vector3) -> Cowboy:
	var near := []
	for c: Cowboy in G.cowboys():
		if not c.can_flay():
			continue
		var to := c.center() - eye
		var along := to.dot(f)
		if along < 0.2 or along > 32.0:
			continue
		# how far the line of sight passes from its body: an upright one is tall
		var off := to - f * along
		off.y = signf(off.y) * maxf(absf(off.y) - 0.7 * c.s, 0.0) if c.rag == null else off.y
		var room := 0.32 + along * 0.055
		if off.length() < room:
			near.append([off.length() / room, c])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in near:
		for y: float in [0.0, 0.5]:      # its middle, or its head over cover
			var p: Vector3 = (e[1] as Cowboy).center() + Vector3.UP * y * (e[1] as Cowboy).s
			if not G.shot_ray(eye, p, G.L_WORLD | G.L_PROP):
				return e[1]
	return null


# ---------------------------------------------------------------- parry & kick

## The raised pan's pose (camera space): its flat back turned to face the incoming bullet, the pan held
## out along that direction (in front of the face for a shot from ahead, out to the side for one from the
## side), handle down. It swings round quickly rather than snapping.
func _pan_up(real: float) -> Transform3D:
	var target := Vector3.FORWARD
	var src := pan_from
	if src == Vector3.INF and is_instance_valid(pan_threat) and not pan_threat.dead:
		src = pan_threat.muzzle.global_position
	if src != Vector3.INF:
		var d := cam.global_basis.inverse() * (src - cam.global_position)
		if d.length() > 0.01:
			target = d.normalized()
	# an arm can bring the pan round to the side but not behind the head
	if target.z > 0.35:
		target = Vector3(target.x, target.y, 0.35).normalized()
	pan_dir = pan_dir.slerp(target, 1.0 - exp(-real * 22.0)).normalized() if pan_dir.dot(target) > -0.99 else target
	var up := Vector3.UP if absf(pan_dir.y) < 0.95 else Vector3.BACK
	var b := (Basis.looking_at(pan_dir, up) * Basis(Vector3.BACK, 0.2)).orthonormalized()   # back faces the shot, a slight tilt
	var centre := pan_dir * 0.5 + Vector3(-0.08, -0.04, 0) * maxf(0.0, -pan_dir.z)
	return Transform3D(b, centre - b.y * 0.27)


# ---------------------------------------------------------------- parry & kick

func try_parry() -> void:
	if parry_cd > 0.0 or G.state != "play":
		return
	parry_t = PARRY_WIN
	parry_cd = 0.45
	parry_anim = PAN_ANIM
	Sfx.play("swing")
	# the pan goes up against whoever is about to fire first (or straight ahead if no one is aiming)
	pan_threat = null
	pan_from = Vector3.INF
	for c in G.cowboys():
		if c.aim_t > 0.0 and (pan_threat == null or c.aim_t < pan_threat.aim_t):
			pan_threat = c


## Called by an outlaw whose shot arrives while parry_t > 0: the bullet goes back at them.
func parried(e: Cowboy, mz: Vector3) -> void:
	parry_t = 0.0
	pan_glow = 1.0
	pan_from = mz   # the pan squares up to where the bullet came from
	G.slowmo = 0.5
	G.hud.parry_fx()
	var cb := cam.global_transform.basis
	var from := pan.global_transform * Vector3(0, 0.27, -0.03)   # the middle of the pan's back
	var chest := e.center()
	# the bullet's path in and back out: dust trails, no beams of light
	Fx.air_trail(mz, from, 0.7)
	Fx.air_trail(from, chest, 1.4)
	Fx.tracer(from, chest, 0.006, Color(1.1, 0.95, 0.75, 0.6), 0.05)
	# metal-on-metal: a spray of sparks off the pan towards the shooter, plus a few dropping straight down
	var to_e := (chest - from).normalized()
	Fx.streaks(from, to_e, 30, Color(2.0, 1.1, 0.35), 9.0, 0.45, 0.07, {"spread": 70.0, "grav": 16.0, "on_top": true})
	Fx.streaks(from, -cb.y, 10, Color(1.8, 0.8, 0.25), 3.0, 0.5, 0.05, {"spread": 50.0, "grav": 16.0, "on_top": true})
	Fx.flash(from, Color(1.0, 0.7, 0.4), 1.2, 3.0, 0.1)
	Fx.burst(chest, 6, Color(0.8, 0.7, 0.58, 0.3), 2.0, 0.8, 0.14, {"grow": true, "dir": to_e, "spread": 60.0})
	Sfx.play("parry")
	G.shake(0.35)
	hp = minf(100.0, hp + 5.0)
	var d := Vector3(chest.x - global_position.x, 0, chest.z - global_position.z).normalized()
	e.parry_hit(d * 11.0 + Vector3.UP * 5.0)


func kick() -> void:
	if kick_cd > 0.0 or G.state != "play":
		return
	kick_cd = 0.55
	kick_t = 0.38
	var f := -cam.global_transform.basis.z
	var fh := Vector3(f.x, 0, f.z).normalized()
	var hit_any := false
	for b in get_tree().get_nodes_in_group("barrels"):
		var off: Vector3 = b.global_position - global_position
		var dh := Vector2(off.x, off.z)
		if dh.length() < 1.8 and dh.normalized().dot(Vector2(fh.x, fh.z)) > 0.45 and off.y > -0.6 and off.y < 1.6:
			b.kicked(fh * 15.0 + Vector3.UP * (3.0 + maxf(0.0, f.y) * 9.0))
			hit_any = true
	for c in G.cowboys():
		var off: Vector3 = c.center() - global_position
		var dh := Vector2(off.x, off.z)
		if dh.length() < 1.6 and dh.normalized().dot(Vector2(fh.x, fh.z)) > 0.4 and absf(off.y - 1.1) < 1.4:
			c.ragdoll(fh * 10.0 + Vector3.UP * 4.5)
			c.hurt(15.0, fh, 0.0)
			hit_any = true
	var from := global_position + Vector3.UP * 0.6
	var h := G.ray(from, from + fh * 1.3, G.L_PROP)
	if h and h.collider is Breakable:
		h.collider.hit(34.0, fh, h.position, 0.0)
		hit_any = true
	if hit_any:
		Sfx.play("kick")
		G.shake(0.15)
	else:
		Sfx.play("swing")


func hurt(amount: float, _from: Vector3) -> void:
	if G.state != "play" or amount <= 0.0 or ModMenu.god:   # god mode (F1 mod menu): nothing hurts
		return
	hp -= amount
	G.hud.hurt_a = 1.0
	G.shake(0.4)
	Sfx.play("hurt")
	if hp <= 0.0:
		hp = 0.0
		G.main.on_death()
