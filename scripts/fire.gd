class_name Fire
extends Node3D
## Lamp oil and the fire it feeds (one node, created on first use).
##
## The ground and walls are split into 0.5 m cells. Oil that lands somewhere (see liquid.gd, kind 1)
## leaves a dark, glossy wet stain and adds fuel to its cell. A flame (a lit match, a burning outlaw,
## a neighbouring burning cell) lights a cell that has fuel: it burns for as long as its fuel lasts,
## lights fuelled cells next to it after a moment (so fire runs along the trail of oil), sets alight
## outlaws standing in it, hurts the player, and cooks off barrels. Burnt-out cells leave a scorch.

const CELL := 0.5
const MAX_WET := 500            # wet stains kept; the oldest go first
const MAX_LIGHTS := 6

static var inst = null          # untyped: a scene reload frees it

var cells := {}                 # Vector3i -> Dictionary {pos, fuel, state 0 wet / 1 burning / 2 burnt, t, fx, light, decals}
var wet: Array = []             # all wet stain decals, oldest first
var lights := 0
var tick := 0.0
# sound: one soft whoomp when a fire starts (not one per spot it spreads to), then a looping roar
# with crackles, placed at the middle of the fire and as loud as the fire is big
var roar: AudioStreamPlayer3D
var roar_vol := 0.0
var last_whoomp := -10.0
var wet_tex: Array[ImageTexture] = []
var orm_wet: ImageTexture
var orm_dry: ImageTexture
var flame_mat: StandardMaterial3D
var flame_ramp: Gradient


static func sim() -> Fire:
	if inst == null or not is_instance_valid(inst):
		var f := Fire.new()
		G.main.add_child(f)
		inst = f
	return inst


static func key(p: Vector3) -> Vector3i:
	return Vector3i((p / CELL).floor())


func _ready() -> void:
	top_level = true
	Fx._init_mats()
	for k in 4:
		wet_tex.append(_blot(k))
	orm_wet = _orm(0.05)
	orm_dry = _orm(0.95)
	flame_mat = StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	flame_mat.vertex_color_use_as_albedo = true
	flame_mat.albedo_texture = Fx.radial
	flame_ramp = Gradient.new()
	flame_ramp.set_color(0, Color(1.0, 0.7, 0.3, 0.0))
	flame_ramp.add_point(0.12, Color(1.0, 0.62, 0.22, 0.5))
	flame_ramp.add_point(0.55, Color(0.85, 0.28, 0.05, 0.35))
	flame_ramp.set_color(flame_ramp.get_point_count() - 1, Color(0.4, 0.08, 0.02, 0.0))


## Oil landed at p on a surface with normal n: a wet stain (size m, stretched along `along`) and fuel.
func soak(p: Vector3, n: Vector3, size: float, along: Vector3, fuel: float) -> void:
	var c := _cell(p)
	c.fuel = float(c.fuel) + fuel
	if int(c.state) == 2:
		c.state = 0   # fresh oil on a burnt spot can burn again
	if (c.decals as Array).size() < 10:
		var dc := _wet_decal(p, n, size, along)
		(c.decals as Array).append(dc)
	if int(c.state) == 1:
		c.t = minf(float(c.t), 0.5)


## A flame at p: lights every fuelled cell within radius. Returns whether anything caught.
func ignite_at(p: Vector3, radius := 0.4) -> bool:
	var caught := false
	var k0 := key(p - Vector3.ONE * radius)
	var k1 := key(p + Vector3.ONE * radius)
	for x in range(k0.x, k1.x + 1):
		for y in range(k0.y, k1.y + 1):
			for z in range(k0.z, k1.z + 1):
				var c = cells.get(Vector3i(x, y, z))
				if c != null and int(c.state) == 0 and float(c.fuel) > 0.0 and (c.pos as Vector3).distance_to(p) < radius + CELL * 0.6:
					_light(c)
					caught = true
	return caught


## Is there fire within radius of p?
func burning_near(p: Vector3, radius: float) -> bool:
	var k0 := key(p - Vector3.ONE * radius)
	var k1 := key(p + Vector3.ONE * radius)
	for x in range(k0.x, k1.x + 1):
		for y in range(k0.y, k1.y + 1):
			for z in range(k0.z, k1.z + 1):
				var c = cells.get(Vector3i(x, y, z))
				if c != null and int(c.state) == 1 and (c.pos as Vector3).distance_to(p) < radius:
					return true
	return false


func burning_count() -> int:
	var n := 0
	for k in cells:
		n += int(int(cells[k].state) == 1)
	return n


func _cell(p: Vector3) -> Dictionary:
	var k := key(p)
	if not cells.has(k):
		cells[k] = {"pos": p, "fuel": 0.0, "state": 0, "t": 0.0, "fx": null, "light": null, "decals": [], "spread": false}
	return cells[k]


func _light(c: Dictionary) -> void:
	c.state = 1
	# burn time grows with the oil there: a light wetting flares briefly, a soaked spot burns on
	c.t = clampf(2.0 + float(c.fuel) * 9000.0, 2.0, 9.0)
	c.spread = false
	c.age = 0.0
	var now := Time.get_ticks_msec() / 1000.0
	if now - last_whoomp > 1.2:
		Sfx.play("ignite", 0.5)
	last_whoomp = now   # spreading keeps it quiet: only a fresh fire whoomps
	var p := CPUParticles3D.new()
	p.amount = 12
	p.lifetime = 0.75
	p.lifetime_randomness = 0.4
	p.local_coords = false
	p.mesh = Fx.sized_quad(0.42)
	p.material_override = flame_mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.22, 0.04, 0.22)
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.5
	p.gravity = Vector3(cos(G.wind) * 0.4, 1.8, sin(G.wind) * 0.4)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	p.color_ramp = flame_ramp
	add_child(p)
	p.global_position = c.pos
	p.emitting = true
	c.fx = p
	if lights < mini(MAX_LIGHTS, Gfx.fire_lights):
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.6, 0.25)
		l.light_energy = 1.6
		l.omni_range = 4.5
		l.shadow_enabled = false
		add_child(l)
		l.global_position = (c.pos as Vector3) + Vector3.UP * 0.5
		c.light = l
		lights += 1
	for dc in c.decals:
		if is_instance_valid(dc):
			(dc as Decal).modulate = Color(0.35, 0.2, 0.08, 0.85)


func _out(c: Dictionary) -> void:
	c.state = 2
	c.fuel = 0.0
	if c.fx != null and is_instance_valid(c.fx):
		var p: CPUParticles3D = c.fx
		p.emitting = false
		get_tree().create_timer(1.0, false).timeout.connect(p.queue_free)
	c.fx = null
	if c.light != null and is_instance_valid(c.light):
		(c.light as Node).queue_free()
		lights -= 1
	c.light = null
	for dc in c.decals:   # the oil is gone: a dry black scorch is left
		if is_instance_valid(dc):
			var d: Decal = dc
			d.modulate = Color(0.05, 0.045, 0.04, 0.8)
			d.size *= 1.15


func _physics_process(dt: float) -> void:
	tick -= dt
	var hurt_tick := tick <= 0.0
	if hurt_tick:
		tick = 0.2
	var to_light: Array = []
	var burning: Array = []
	_sound(dt)
	for k in cells:
		var c: Dictionary = cells[k]
		if int(c.state) != 1:
			continue
		burning.append(c)
		c.t = float(c.t) - dt
		c.age = float(c.get("age", 0.0)) + dt
		if c.light != null and is_instance_valid(c.light):
			(c.light as OmniLight3D).light_energy = 1.3 + randf() * 0.7
		# after a moment the fire runs on to fuelled cells around it
		if not c.spread and float(c.age) > 0.18:
			c.spread = true
			for x in range(-1, 2):
				for y in range(-1, 2):
					for z in range(-1, 2):
						var n = cells.get(k + Vector3i(x, y, z))
						if n != null and int(n.state) == 0 and float(n.fuel) > 0.0:
							to_light.append(n)
		if float(c.t) <= 0.0:
			_out(c)
	for c in to_light:
		if int(c.state) == 0:
			_light(c)
	if hurt_tick and burning.size() > 0:
		_burn_things(burning)


## Whatever stands in the flames: outlaws catch fire, the player is scorched, barrels heat up.
func _burn_things(burning: Array) -> void:
	for e in G.cowboys():
		var cp: Vector3 = e.global_position
		for c in burning:
			var d: Vector3 = cp - (c.pos as Vector3)
			if Vector2(d.x, d.z).length() < 0.75 and d.y > -0.6 and d.y < 1.6:
				e.ignite()
				break
	var pp := G.player.global_position
	for c in burning:
		var d: Vector3 = pp - (c.pos as Vector3)
		if Vector2(d.x, d.z).length() < 0.6 and d.y > -0.6 and d.y < 1.2:
			G.player.hurt(4.0, c.pos)
			break
	for b in get_tree().get_nodes_in_group("barrels"):
		for c in burning:
			if (b.global_position as Vector3).distance_to(c.pos) < 0.9:
				b.hit(4.0, Vector3.UP, b.global_position, 0.0)
				break


func _sound(dt: float) -> void:
	var centre := Vector3.ZERO
	var n := 0
	for k in cells:
		if int(cells[k].state) == 1:
			centre += cells[k].pos
			n += 1
	var want := clampf(0.25 + n * 0.06, 0.0, 1.0) if n > 0 else 0.0
	roar_vol = move_toward(roar_vol, want, dt * (1.5 if want > roar_vol else 0.6))
	if roar_vol <= 0.01:
		if roar and roar.playing:
			roar.stop()
		return
	if roar == null:
		roar = AudioStreamPlayer3D.new()
		roar.stream = _roar_stream()
		roar.unit_size = 6.0
		add_child(roar)
	if n > 0:
		roar.global_position = centre / n
	roar.volume_db = linear_to_db(roar_vol) - 6.0
	if not roar.playing:
		roar.play()


## Two seconds of fire that loops: a soft low rush of burning air plus random crackles and pops.
static func _roar_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 2
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var lp := 0.0
	var lp2 := 0.0
	var pop := 0.0
	var pop_f := 0.0
	var ph := 0.0
	for i in n:
		var w := randf() * 2.0 - 1.0
		lp += (w - lp) * 0.06
		lp2 += (lp - lp2) * 0.08
		var rush := lp2 * 2.2 * (0.8 + 0.2 * sin(i * TAU * 3.0 / n))   # slow breathing of the flames
		if randf() < 0.0009:   # a crackle: a short bright tick
			pop = randf_range(0.25, 0.6)
			pop_f = randf_range(0.25, 0.6)
		pop *= 0.992
		ph += pop_f
		var crack := pop * sin(ph) * (randf() * 2.0 - 1.0)
		# fade the ends into each other so the loop has no click
		var edge := clampf(minf(i, n - i) / 400.0, 0.0, 1.0)
		bytes.encode_s16(i * 2, int(tanh((rush + crack * 0.5) * edge) * 26000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = bytes
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = n
	return s


func _wet_decal(p: Vector3, n: Vector3, size: float, along: Vector3) -> Decal:
	var y := n.normalized()
	var x := along - y * along.dot(y)
	if x.length() < 0.05:
		x = y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).rotated(y, randf() * TAU)
	x = x.normalized()
	var dc := Decal.new()
	dc.texture_albedo = wet_tex.pick_random()
	# a wet look: the surface darkens towards oil-brown. (No gloss: in Godot 4.8 a decal with an ORM
	# texture draws nothing at all.)
	dc.albedo_mix = 0.6
	dc.modulate = Color(0.2, 0.13, 0.05, 0.85)
	dc.size = Vector3(size * 1.4, 0.4, size)
	dc.upper_fade = 0.3
	dc.lower_fade = 0.3
	dc.cull_mask = 1
	add_child(dc)
	dc.global_transform = Transform3D(Basis(x, y, x.cross(y)), p)
	wet.append(dc)
	while wet.size() > mini(MAX_WET, Gfx.wet):
		var old = wet.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	return dc


## Removes all oil and fire (tests).
func clear() -> void:
	for k in cells:
		var c: Dictionary = cells[k]
		for n in [c.fx, c.light]:
			if n != null and is_instance_valid(n):
				(n as Node).queue_free()
	for dc in wet:
		if is_instance_valid(dc):
			dc.queue_free()
	cells.clear()
	wet.clear()
	lights = 0


## A soft white blot with a few lobes and droplets (tinted by the decal's modulate).
func _blot(k: int) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + k
	var img := Image.create_empty(96, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var blobs: Array[Vector3] = [Vector3(40, 48, rng.randf_range(16, 22))]
	for i in rng.randi_range(4, 7):
		var a := rng.randf_range(-PI, PI)
		var r := rng.randf_range(8, 18)
		blobs.append(Vector3(40 + cos(a) * r, 48 + sin(a) * r, rng.randf_range(7, 13)))
	for i in rng.randi_range(8, 14):
		var a := rng.randf_range(-0.8, 0.8)
		var r := rng.randf_range(22, 44)
		blobs.append(Vector3(40 + cos(a) * r, 48 + sin(a) * r, rng.randf_range(1.5, 4.0)))
	for y in 96:
		for x in 96:
			var f := 0.0
			for b in blobs:
				f = maxf(f, 1.0 - Vector2(x - b.x, y - b.y).length() / b.z)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(f * 4.0, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


## ORM (occlusion, roughness, metallic) for the stains. Must be the same size as the stain texture:
## a decal whose ORM texture is a different size draws nothing at all.
func _orm(rough: float) -> ImageTexture:
	var img := Image.create_empty(96, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color(1.0, rough, 0.0, 1.0))
	return ImageTexture.create_from_image(img)
