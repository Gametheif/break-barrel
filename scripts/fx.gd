class_name Fx
## One-shot visual effects: particle bursts, sparks, splinters, tracers, light flashes.

static var quad: QuadMesh
static var mix_mat: StandardMaterial3D
static var add_mat: StandardMaterial3D
static var shrink: Curve
static var grow: Curve
static var fade: Gradient
static var radial: GradientTexture2D
static var color_mats := {}


static func _init_mats() -> void:
	if quad:
		return
	radial = GradientTexture2D.new()
	radial.fill = GradientTexture2D.FILL_RADIAL
	radial.fill_from = Vector2(0.5, 0.5)
	radial.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	radial.gradient = g
	mix_mat = _particle_mat(false)
	add_mat = _particle_mat(true)
	quad = QuadMesh.new()
	shrink = Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0.3))
	grow = Curve.new()            # smoke and dust: swell a little as they drift (was 0.7 -> 2.5)
	grow.max_value = 3.0
	grow.add_point(Vector2(0, 0.6))
	grow.add_point(Vector2(1, 1.4))
	fade = Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))


static func _particle_mat(additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = radial
	return m


## Round soft sprite material for dust (billboarded, keeps instance scale).
static func dust_mat() -> StandardMaterial3D:
	_init_mats()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = radial
	return m


## Bright unshaded additive material (tracers, muzzle flashes, glints).
static func glow_mat(col: Color, on_top := false, billboard := false) -> StandardMaterial3D:
	_init_mats()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	m.no_depth_test = on_top
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.albedo_texture = radial
	return m


static func color_mat(col: Color) -> StandardMaterial3D:
	if not color_mats.has(col):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.9
		color_mats[col] = m
	return color_mats[col]


## Every smoke and dust puff (non-glowing burst) is drawn at this fraction of the size it asks for.
const SMOKE_SCALE := 1.0

static var quads := {}


## A particle quad of the given width. Particles here ignore scale_amount (billboarded CPUParticles3D
## in Godot 4.8 draw every particle at the mesh's own size), so the size has to be in the mesh.
static func sized_quad(size: float) -> QuadMesh:
	var key := snappedf(size, 0.005)
	if not quads.has(key):
		var q := QuadMesh.new()
		q.size = Vector2(maxf(key, 0.005), maxf(key, 0.005))
		quads[key] = q
	return quads[key]


## Generic particle burst. Options: dir, spread (deg), grav, damp, add (bool), grow (bool), radius.
static func burst(pos: Vector3, n: int, col: Color, speed: float, life: float, size: float, o := {}) -> void:
	_init_mats()
	var p := CPUParticles3D.new()
	p.amount = maxi(int(n * Gfx.fx), 1)
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = life
	p.lifetime_randomness = 0.4
	p.local_coords = false
	p.material_override = add_mat if o.get("add", false) else mix_mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.direction = o.get("dir", Vector3.UP)
	p.spread = o.get("spread", 180.0)
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -o.get("grav", 0.0), 0)
	p.damping_min = o.get("damp", 0.0)
	p.damping_max = o.get("damp", 0.0)
	if not o.get("add", false):
		size *= SMOKE_SCALE
	p.mesh = sized_quad(size)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	p.scale_amount_curve = grow if o.get("grow", false) else shrink
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = o.get("radius", 0.05)
	p.color = col
	p.color_ramp = fade
	G.main.add_child(p)
	p.global_position = pos
	p.restart()   # one-shot CPUParticles need an explicit restart to emit (setting emitting alone shows nothing)
	G.main.get_tree().create_timer(life * 1.6 + 0.2, false).timeout.connect(p.queue_free)


## Draws one invisible particle of every effect material in front of the camera, so Godot compiles
## them while the menu is up; otherwise each effect is invisible the first time it is used.
static func prewarm(pos: Vector3) -> void:
	var clear := Color(0, 0, 0, 0)
	burst(pos, 1, clear, 0.0, 0.5, 0.01, {"add": true})
	burst(pos, 1, clear, 0.0, 0.5, 0.01)
	streaks(pos, Vector3.UP, 1, clear, 0.0, 0.5, 0.01)
	streaks(pos, Vector3.UP, 1, clear, 0.0, 0.5, 0.01, {"on_top": true})
	blood(pos, Vector3.UP, 1, 0.0, 10.0, 0.0, clear)
	_init_blood()
	Liquid.sim().add(pos, Vector3.ZERO, 0.0005)   # compiles the drop material; too small to stain


## Fast bright streaks stretched along their velocity (sparks, hot fragments).
## Options: spread (deg), grav, on_top (bool).
static var streak_mesh: BoxMesh
static var streak_mat: StandardMaterial3D
static var streak_mat_top: StandardMaterial3D   # drawn over everything (sparks off the pan)


static func streaks(pos: Vector3, dir: Vector3, n: int, col: Color, speed: float, life: float, length: float, o := {}) -> void:
	_init_mats()
	if streak_mesh == null:
		streak_mesh = BoxMesh.new()
		streak_mesh.size = Vector3(0.1, 1.0, 0.1)
		streak_mat = StandardMaterial3D.new()
		streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		streak_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		streak_mat.vertex_color_use_as_albedo = true
		streak_mat_top = streak_mat.duplicate()
		streak_mat_top.no_depth_test = true
	var p := CPUParticles3D.new()
	p.amount = maxi(int(n * Gfx.fx), 1)
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = life
	p.lifetime_randomness = 0.5
	p.local_coords = false
	p.mesh = streak_mesh
	p.material_override = streak_mat_top if o.get("on_top", false) else streak_mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.particle_flag_align_y = o.get("align", true)
	p.direction = dir
	p.spread = o.get("spread", 60.0)
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -o.get("grav", 12.0), 0)
	p.damping_min = 1.0
	p.damping_max = 3.0
	p.scale_amount_min = length * 0.6
	p.scale_amount_max = length * 1.2
	p.scale_amount_curve = shrink
	p.color = col
	p.color_ramp = fade
	G.main.add_child(p)
	p.global_position = pos
	p.restart()   # one-shot CPUParticles need an explicit restart to emit (setting emitting alone shows nothing)
	G.main.get_tree().create_timer(life * 1.6 + 0.2, false).timeout.connect(p.queue_free)


## A lead pellet hitting wood, adobe or sand: a few small dark bits of grit thrown off the surface
## plus a small dust puff and a few sparks.
static func impact(pos: Vector3, nrm: Vector3) -> void:
	burst(pos, 4, Color(0.36, 0.28, 0.2, 0.95), 3.5, 0.3, 0.025, {"dir": nrm, "spread": 35.0, "grav": 14.0})
	# a dust puff and a few sparks, the same 5 cm size as the puff off an outlaw's clothes
	burst(pos, 2, Color(0.85, 0.72, 0.55, 0.5), 1.0, 0.5, 0.05, {"dir": nrm, "spread": 40.0, "grow": true})
	burst(pos, 3, Color(2.0, 1.4, 0.6), 5.0, 0.3, 0.05, {"dir": nrm, "spread": 70.0, "grav": 12.0, "add": true})


static func sparks(pos: Vector3, nrm: Vector3, n: int) -> void:
	burst(pos, n, Color(2.0, 1.4, 0.6), 5.0, 0.3, 0.05, {"dir": nrm, "spread": 70.0, "grav": 12.0, "add": true})
	burst(pos, 1, Color(0.85, 0.7, 0.55, 0.2), 0.6, 0.5, 0.07, {"dir": nrm, "spread": 40.0, "grow": true})


## Black-powder blast: a short flash of fire, then mostly smoke, dust and flying debris.
static func explosion(pos: Vector3) -> void:
	burst(pos, 12, Color(1.25, 0.5, 0.15), 6.0, 0.3, 0.38, {"add": true, "damp": 10.0, "grow": true, "radius": 0.25})
	burst(pos + Vector3.UP * 0.4, 12, Color(0.27, 0.24, 0.22, 0.35), 3.0, 2.0, 0.55, {"grow": true, "damp": 1.5, "radius": 0.5})
	burst(pos, 10, Color(0.82, 0.7, 0.54, 0.3), 6.0, 1.1, 0.38, {"grow": true, "damp": 3.0, "dir": Vector3.UP, "spread": 80.0, "radius": 0.4})
	streaks(pos, Vector3.UP, 14, Color(1.5, 0.7, 0.25), 9.0, 0.4, 0.08, {"spread": 75.0, "grav": 12.0})
	splinters(pos, 8, Color(0.72, 0.16, 0.1), 7.0)


## Dust swirl that warns an outlaw is about to appear.
static func swirl(pos: Vector3) -> void:
	_init_mats()
	var p := CPUParticles3D.new()
	p.amount = 36
	p.lifetime = 0.7
	p.local_coords = false
	p.material_override = mix_mat
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.7
	p.emission_ring_inner_radius = 0.3
	p.emission_ring_height = 0.2
	p.tangential_accel_min = 6.0
	p.tangential_accel_max = 9.0
	p.mesh = sized_quad(0.14)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.2
	p.scale_amount_curve = grow
	p.color = Color(0.95, 0.75, 0.5, 0.6)
	p.color_ramp = fade
	G.main.add_child(p)
	p.global_position = pos
	p.emitting = true
	G.main.get_tree().create_timer(1.0, false).timeout.connect(func(): p.emitting = false)
	G.main.get_tree().create_timer(2.0, false).timeout.connect(p.queue_free)


## Physical wood splinters (small rigid bodies that bounce and settle).
static func splinters(pos: Vector3, n: int, col: Color, speed := 5.0, flat := false) -> void:
	for i in ceili(n * Gfx.fx):
		var size := Vector3(0.5, 0.04, 0.5) if flat else Vector3(randf_range(0.15, 0.5), randf_range(0.03, 0.06), randf_range(0.06, 0.14))
		var b := RigidBody3D.new()
		b.collision_layer = G.L_DEBRIS
		b.collision_mask = G.L_WORLD | G.L_PROP
		b.mass = 0.3
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = color_mat(col)
		b.add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		b.add_child(cs)
		G.main.add_child(b)
		b.global_position = pos + Vector3(randf_range(-0.35, 0.35), randf_range(-0.3, 0.3), randf_range(-0.35, 0.35))
		b.linear_velocity = Vector3(randf_range(-speed, speed), randf_range(1.0, speed * 1.2), randf_range(-speed, speed))
		b.angular_velocity = Vector3(randf_range(-12, 12), randf_range(-12, 12), randf_range(-12, 12))
		G.main.get_tree().create_timer(randf_range(3.0, 5.0), false).timeout.connect(b.queue_free)


static func tracer(a: Vector3, b: Vector3, w: float, col: Color, life: float) -> void:
	var len := a.distance_to(b)
	if len < 0.05:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, w, len)
	mi.mesh = bm
	var m := glow_mat(col)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	G.main.add_child(mi)
	var dir := (b - a) / len
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(dir, up), (a + b) * 0.5)
	var tw := mi.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, life)
	tw.tween_callback(mi.queue_free)


## The path a bullet took, drawn the way air and dust show it: a faint line of soft puffs
## that spreads, drifts with the wind and fades over a second or so. No glowing beam.
static func air_trail(a: Vector3, b: Vector3, strength := 1.0) -> void:
	_init_mats()
	var len := a.distance_to(b)
	if len < 0.1:
		return
	# seen end-on (your own shots, or an outlaw's shot coming at you) every puff along the line stacks
	# up on the same spot and reads as one big cloud: fade the trail out the more end-on it is
	var cam := G.main.get_viewport().get_camera_3d()
	if cam:
		var to_mid := ((a + b) * 0.5 - cam.global_position).normalized()
		var side := sqrt(maxf(0.0, 1.0 - pow(to_mid.dot((b - a) / len), 2.0)))   # sin of the view angle
		strength *= clampf((side - 0.12) / 0.3, 0.0, 1.0)
		if strength < 0.05:
			return
	var p := CPUParticles3D.new()
	p.amount = clampi(int(len * 9.0 * strength * Gfx.fx), 4, 240)
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 1.1 + 0.4 * strength
	p.lifetime_randomness = 0.5
	p.local_coords = false
	p.material_override = mix_mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.012, 0.012, len * 0.5)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.03
	p.initial_velocity_max = 0.2
	p.gravity = Vector3(cos(G.wind), 0.25, sin(G.wind)) * 0.25
	p.damping_min = 0.2
	p.damping_max = 0.5
	p.mesh = sized_quad(0.09 * sqrt(strength))
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	p.scale_amount_curve = grow
	p.color = Color(0.9, 0.85, 0.76, 0.22 * minf(strength, 1.5))
	p.color_ramp = fade
	G.main.add_child(p)
	var dir := (b - a) / len
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	p.global_transform = Transform3D(Basis.looking_at(dir, up), (a + b) * 0.5)
	p.emitting = true
	G.main.get_tree().create_timer(p.lifetime * 1.6 + 0.3, false).timeout.connect(p.queue_free)


## Brief point light: muzzle flashes and explosions light up nearby walls.
static func flash(pos: Vector3, col: Color, energy: float, range_: float, life: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = range_
	G.main.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, life)
	tw.tween_callback(l.queue_free)

# ------------------------------------------------------------------------------------- blood

const BLOOD := Color(0.42, 0.02, 0.02)
const MAX_SPLATS := 1000         # oldest stains are removed past this
static var drop_mesh: BoxMesh
static var drop_mat: StandardMaterial3D
static var drop_fade: Gradient
static var splat_tex: Array[ImageTexture] = []
static var splats: Array = []


static func _init_blood() -> void:
	if drop_mat:
		return
	_init_mats()
	drop_mesh = BoxMesh.new()
	drop_mesh.size = Vector3(0.03, 0.09, 0.03)
	drop_mat = StandardMaterial3D.new()
	drop_mat.vertex_color_use_as_albedo = true
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.roughness = 0.2
	drop_fade = Gradient.new()
	drop_fade.set_color(0, Color(1, 1, 1, 1))
	drop_fade.set_color(1, Color(1, 1, 1, 0))
	drop_fade.add_point(0.8, Color(1, 1, 1, 1))
	for k in 5:
		splat_tex.append(_splat_texture(k))


## Blood leaving a wound: liquid drops (see liquid.gd: they fly, merge, splash, stain, run down walls
## and pool) along dir (spread in degrees), plus a little red mist.
static func blood(pos: Vector3, dir: Vector3, n: int, speed: float, spread := 35.0, mist := 1.0, col := BLOOD) -> void:
	_init_blood()
	var d := dir.normalized() if dir.length() > 0.01 else Vector3.UP
	if col.a > 0.0:
		Liquid.spray(pos, d, int(n * 1.6 * Gfx.fx) + 1, speed * 1.3, spread)
	if mist > 0.0:
		burst(pos, int(3 * mist) + 1, Color(0.5, 0.04, 0.03, 0.25), maxf(speed * 0.2, 0.3), 0.35, 0.06 * mist, {"grow": true, "dir": d, "spread": 45.0, "damp": 4.0})


## A stain where the ray from pos along dir first meets a wall, crate, barrel or the ground.
static func splat_ray(pos: Vector3, dir: Vector3, reach: float, size: float) -> bool:
	if dir.length() < 0.01:
		return false
	var h := G.ray(pos, pos + dir.normalized() * reach, G.L_WORLD | G.L_PROP)
	if not h:
		return false
	# smaller and fainter the further the spray had to travel
	var k := 1.0 - 0.5 * pos.distance_to(h.position) / reach
	splat(h.position, h.normal, size * k, dir)
	return true


## A red stain decal on the surface at pos (normal nrm), stretched along the spray direction.
static func splat(pos: Vector3, nrm: Vector3, size: float, along := Vector3.ZERO) -> void:
	_init_blood()
	var y := nrm.normalized()
	var x := along - y * along.dot(y)
	if x.length() < 0.05:
		x = y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).rotated(y, randf() * TAU)
	x = x.normalized()
	var dc := Decal.new()
	dc.texture_albedo = splat_tex.pick_random()
	dc.size = Vector3(size * 1.5, 0.5, size)
	dc.modulate = Color(1, 1, 1, randf_range(0.8, 1.0))
	dc.upper_fade = 0.3
	dc.lower_fade = 0.3
	dc.cull_mask = 1                # only the level and props, not outlaws or the viewmodel
	dc.transform = Transform3D(Basis(x, y, x.cross(y)), pos)
	G.main.add_child(dc)
	splats.append(dc)
	# splats can hold freed stains (a scene reload frees them all), so never assign one to a typed var
	while splats.size() > mini(MAX_SPLATS, Gfx.stains):
		var old = splats.pop_front()
		if is_instance_valid(old):
			old.queue_free()


## Splatter texture: a main blot, lobes, and droplets flung towards +x (the spray direction).
static func _splat_texture(k: int) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7000 + k
	var img := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_disc(img, 50, 64, rng.randf_range(14, 20), rng)
	for i in rng.randi_range(5, 8):
		var a := rng.randf_range(-PI, PI)
		var r := rng.randf_range(8, 18)
		_disc(img, 50 + cos(a) * r, 64 + sin(a) * r, rng.randf_range(6, 11), rng)
	for i in rng.randi_range(18, 30):
		var a := rng.randf_range(-0.9, 0.9) if rng.randf() < 0.75 else rng.randf_range(-PI, PI)
		var r := rng.randf_range(20, 70)
		_disc(img, 50 + cos(a) * r, 64 + sin(a) * r * 0.8, rng.randf_range(1.2, 4.5) * (1.0 - r / 120.0), rng)
	return ImageTexture.create_from_image(img)


static func _disc(img: Image, cx: float, cy: float, r: float, rng: RandomNumberGenerator) -> void:
	var shade := rng.randf_range(0.8, 1.1)
	for y in range(maxi(0, int(cy - r - 1)), mini(127, int(cy + r + 1)) + 1):
		for x in range(maxi(0, int(cx - r - 1)), mini(127, int(cx + r + 1)) + 1):
			var d := Vector2(x - cx, y - cy).length()
			if d > r:
				continue
			var a := clampf((r - d) * 1.2, 0.0, 1.0) * 0.95
			var old := img.get_pixel(x, y)
			if a > old.a:
				img.set_pixel(x, y, Color(0.5 * shade, 0.02, 0.015, a))

## Small wet chunks thrown from a burst head (rigid bodies that bounce and settle, then vanish).
static func gibs(pos: Vector3, n: int, dir: Vector3) -> void:
	for i in n:
		var size := Vector3(randf_range(0.04, 0.09), randf_range(0.03, 0.07), randf_range(0.04, 0.09))
		var b := RigidBody3D.new()
		b.collision_layer = G.L_DEBRIS
		b.collision_mask = G.L_WORLD | G.L_PROP
		b.mass = 0.1
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.layers = 2
		mi.material_override = color_mat(Color(0.4, 0.03, 0.03) if randf() < 0.7 else Color(0.62, 0.4, 0.32))
		b.add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		b.add_child(cs)
		G.main.add_child(b)
		b.global_position = pos + Vector3(randf_range(-0.1, 0.1), randf_range(-0.1, 0.1), randf_range(-0.1, 0.1))
		b.linear_velocity = (dir + Vector3(randf_range(-0.8, 0.8), randf_range(0.2, 1.2), randf_range(-0.8, 0.8))) * randf_range(2.5, 5.5)
		b.angular_velocity = Vector3(randf_range(-15, 15), randf_range(-15, 15), randf_range(-15, 15))
		G.main.get_tree().create_timer(randf_range(4.0, 6.0), false).timeout.connect(b.queue_free)


## A hat knocked off: flies, tumbles and lands, then vanishes after a while.
static func loose_hat(mesh: Mesh, xf: Transform3D, v: Vector3) -> void:
	var b := RigidBody3D.new()
	b.collision_layer = G.L_DEBRIS
	b.collision_mask = G.L_WORLD | G.L_PROP
	b.mass = 0.2
	var sc := xf.basis.get_scale()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = G.mat
	mi.layers = 2
	mi.scale = sc
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.44, 0.16, 0.4) * sc
	cs.shape = sh
	b.add_child(cs)
	G.main.add_child(b)
	b.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
	b.linear_velocity = v
	b.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-4, 4), randf_range(-8, 8))
	G.main.get_tree().create_timer(10.0, false).timeout.connect(b.queue_free)
