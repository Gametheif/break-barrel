class_name Projectile extends Node3D
## Cinder Burst ammo. A red-hot iron slug flies 1 m past the muzzle (or until it hits something), then bursts
## into jagged fragments of mixed sizes: a few heavy chunks and many fast slivers. Each fragment draws a
## short hot streak while it flies. Glancing hits ricochet and keep their speed; square hits lose most of
## it or stick in the surface. Fragments skid along the ground and lie there glowing until they cool.

const FRAGMENTS := 22
const FRAG_DMG := 10.0          # for a size 1.0 fragment at full speed
const SLUG_SPEED := 34.0
const FRAG_SPEED := 1.4         # multiplier on every fragment's launch speed
const BURST_DIST := 2.0         # the slug bursts this far from the muzzle
const CONE := 12.0              # half-angle (degrees) of the shrapnel cone; most pieces fly near its centre

static var slug_mesh: ArrayMesh          # a lump of cast iron, scored where it will break
static var shard_meshes: Array[ArrayMesh] = []

var vel := Vector3.ZERO
var fireball := true            # true = the slug, false = a fragment
var size := 1.0                 # fragment size: ~0.35 (sliver) .. 1.5 (chunk)
var age := 0.0
var fuse := 0.3
var bounces := 0
var resting := false
var rest_t := 0.0
var ex: Array[RID] = []
var body: Node3D
var streak: MeshInstance3D
var streak_mat: StandardMaterial3D
var spin := Vector3.ZERO
var mat: StandardMaterial3D
var start := Vector3.ZERO       # where the slug was fired from (its dust trail is drawn on burst)


func setup(pos: Vector3, v: Vector3, is_fireball: bool, size_ := 1.0) -> void:
	position = pos
	vel = v
	fireball = is_fireball
	size = size_


func _ready() -> void:
	ex = [G.player.get_rid()]
	start = position
	mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.11, 0.09, 0.08)
	mat.metallic = 0.7
	mat.roughness = 0.5
	mat.emission_enabled = true
	body = Node3D.new()
	add_child(body)
	if slug_mesh == null:
		_make_meshes()
	var mi := MeshInstance3D.new()
	if fireball:
		mi.mesh = slug_mesh
	else:   # flat, uneven shard
		mi.mesh = shard_meshes[randi() % shard_meshes.size()]
		mi.scale = Vector3(randf_range(0.7, 1.5), randf_range(0.35, 0.7), randf_range(0.9, 1.7)) * 0.045 * size
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	body.add_child(mi)
	spin = Vector3(randf_range(-30, 30), randf_range(-30, 30), randf_range(-30, 30))
	streak_mat = Fx.glow_mat(Color(1.3, 0.5, 0.15))
	streak = MeshInstance3D.new()
	streak.mesh = BoxMesh.new()
	streak.material_override = streak_mat
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	streak.top_level = true
	add_child(streak)
	_heat(1.0)
	if fireball:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.45, 0.15)
		l.light_energy = 1.2
		l.omni_range = 3.0
		add_child(l)


static func _make_meshes() -> void:
	var l := [Boxes.blob(Vector3.ZERO, Vector3(0.062, 0.058, 0.072), Color.WHITE, 0, 5, 0.07)]
	for z: float in [-0.013, 0.013]:
		l.append(Boxes.loft([[0, 0, z - 0.0035, 0.056, 0.054], [0, 0, z - 0.002, 0.066, 0.063], [0, 0, z + 0.002, 0.066, 0.063], [0, 0, z + 0.0035, 0.056, 0.054]], Color.WHITE, 0, 2.0, 9))
	slug_mesh = Boxes.mesh(l)
	for k in 4:
		shard_meshes.append(Boxes.mesh([Boxes.blob(Vector3.ZERO, Vector3.ONE, Color.WHITE, 0, 20 + k, 0.36)]))


## heat 1 = just burst (orange glow), 0 = cooled (dark iron)
func _heat(h: float) -> void:
	mat.emission = Color(0.6, 0.08, 0.02).lerp(Color(1.0, 0.45, 0.12), h)
	mat.emission_energy_multiplier = 0.05 + 3.0 * pow(h, 1.5)


func _physics_process(delta: float) -> void:
	age += delta
	var h := 1.0 if fireball else exp(-age / 1.6)
	_heat(h)
	if resting:
		rest_t -= delta
		if rest_t < 0.6:
			body.scale = Vector3.ONE * maxf(rest_t / 0.6, 0.01)
		if rest_t <= 0.0:
			queue_free()
		return
	body.rotation += spin * delta
	vel.y -= (6.0 if fireball else 12.0) * delta
	var from := global_position
	var to := from + vel * delta
	_update_streak(h)
	var hit := G.shot_ray(from, to, G.SHOT_MASK, ex)
	if fireball:
		if hit or global_position.distance_to(start) >= BURST_DIST or age >= fuse:
			if hit:
				global_position = hit.position - vel.normalized() * 0.1
			_burst()
			queue_free()
		else:
			global_position = to
		return
	if age > 4.0:   # lost (flew off the map or wedged somewhere odd)
		queue_free()
		return
	if hit:
		_impact(hit, delta)
	else:
		global_position = to


## A short hot line behind the fragment, as long as the distance it covers in ~1/60 s.
func _update_streak(h: float) -> void:
	var sp := vel.length()
	if sp < 5.0 or h < 0.15:
		streak.visible = false
		return
	streak.visible = true
	var dir := vel / sp
	var len := clampf(sp * 0.03, 0.05, 1.2)
	var w := 0.02 if fireball else 0.013 * size
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	streak.global_transform = Transform3D(Basis.looking_at(dir, up) * Basis.from_scale(Vector3(w, w, len)), global_position - dir * len * 0.5)
	streak_mat.albedo_color = Color(1.3, 0.5, 0.15, clampf(h * 1.2, 0.0, 1.0) * 0.85)


func _impact(hit: Dictionary, delta: float) -> void:
	var c: Object = hit.collider
	var n: Vector3 = hit.normal
	var sp := vel.length()
	var d := vel / maxf(sp, 0.001)
	if c is Cowboy or c is RagPart:
		c.hit(FRAG_DMG * size * clampf(sp / 25.0, 0.4, 1.2), d, hit.position, 1.2 * size)
		Fx.burst(hit.position, 2, Color(0.85, 0.72, 0.55, 0.5), 2.0, 0.3, 0.05, {"grav": 10.0})
		queue_free()
		return
	if c.has_method("hit"):
		c.hit(4.0 * size, d, hit.position, 0.3)
	# sliding along the ground: friction, then it lies still
	if n.y > 0.6 and absf(vel.y) < 3.0:
		global_position = hit.position + n * 0.01
		vel.y = 0.0
		var f := exp(-6.0 * delta)
		vel.x *= f
		vel.z *= f
		spin *= exp(-5.0 * delta)
		if Vector2(vel.x, vel.z).length() < 0.35:
			_rest()
		return
	var square := absf(d.dot(n))   # 1 = straight into the surface, 0 = grazing
	global_position = hit.position + n * 0.02
	_impact_fx(hit.position, n, sp, square)
	if sp > 9.0:
		Fx.bullet_mark(hit, 0.075 + 0.045 * size)
	if square > 0.75 and randf() < 0.35:   # buried itself in the wall
		_rest()
		return
	var keep := lerpf(0.75, 0.3, square)
	vel = vel.bounce(n) * keep
	vel += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * sp * 0.12 * keep   # rough surface
	spin = Vector3(randf_range(-40, 40), randf_range(-40, 40), randf_range(-40, 40))
	bounces += 1
	if bounces > 6:
		_rest()


func _impact_fx(p: Vector3, n: Vector3, sp: float, square: float) -> void:
	Fx.streaks(p, n.lerp(vel.bounce(n).normalized(), 0.5), int(2.0 + sp * 0.2 * size), Color(1.6, 0.75, 0.25), sp * 0.25, 0.25, 0.05, {"spread": 50.0, "grav": 14.0})
	Fx.burst(p, 1, Color(0.7, 0.62, 0.5, 0.18), 1.0, 0.4, 0.05, {"dir": n, "spread": 40.0, "grow": true})
	if n.y > 0.5:
		G.dust.push(p, 0.3, 0.8, 0.6)
	var vol := clampf(1.0 - p.distance_to(G.player.global_position) / 30.0, 0.1, 1.0) * 0.7
	if sp > 12.0 and square < 0.6:
		Sfx.play("ricochet", vol, 0.03)
	else:
		Sfx.play("frag", vol, 0.02)


func _rest() -> void:
	resting = true
	rest_t = randf_range(3.0, 5.0)
	vel = Vector3.ZERO
	streak.visible = false


func _burst() -> void:
	var pos := global_position
	Sfx.play("burst")
	G.shake(0.5 * clampf(1.0 - pos.distance_to(G.player.global_position) / 18.0, 0.0, 1.0))
	Fx.flash(pos, Color(1.0, 0.55, 0.25), 2.0, 5.0, 0.06)
	for c in G.cowboys():
		var cc: Vector3 = c.center()
		var dist := cc.distance_to(pos)
		# the blast is directional too: full force ahead, a quarter of it to the sides and behind
		var ahead := clampf((cc - pos).normalized().dot(vel.normalized()) * 1.5, 0.25, 1.0)
		if dist < 2.5:
			c.hurt((8.0 + 16.0 * (1.0 - dist / 2.5)) * ahead, (cc - pos).normalized(), 4.0 * ahead)
	for b in get_tree().get_nodes_in_group("barrels"):
		if b.global_position.distance_to(pos) < 1.6:
			b.hit(15.0, Vector3.ZERO, pos, 0.0)
	var d := vel.normalized()
	Fx.air_trail(start, pos, 0.35)   # the path it flew (particles trailing the slug pile up into a blob head-on)
	var ring := Shockwave.new()     # the pressure pop: a quick ring of bent air
	ring.setup_muzzle(pos, d, 0.9)
	G.main.add_child(ring)
	Fx.streaks(pos, d, 26, Color(1.7, 0.85, 0.3), 16.0, 0.22, 0.09, {"spread": CONE * 2.0, "grav": 10.0})
	Fx.burst(pos, 2, Color(1.1, 0.5, 0.18), 0.5, 0.06, 0.15, {"add": true})
	Fx.burst(pos, 3, Color(0.78, 0.7, 0.6, 0.12), 3.5, 0.8, 0.14, {"grow": true, "damp": 2.5, "radius": 0.15, "dir": d, "spread": 35.0})
	var gy := G.level.height_at(pos.x, pos.z)
	if pos.y - gy < 1.5:
		G.dust.push(Vector3(pos.x, gy, pos.z), 1.6, 2.5, 1.5)
	for i in FRAGMENTS:
		# 4 heavy chunks, 7 mid pieces, the rest small fast slivers
		var s := (1.4 if i < 4 else (0.8 if i < 11 else 0.4)) * randf_range(0.8, 1.2)
		var speed := FRAG_SPEED * randf_range(26.0, 36.0) * lerpf(1.35, 0.8, clampf((s - 0.3) / 1.2, 0.0, 1.0))
		# a point in the cone around d, bunched towards the centre (so it is aimable but still spreads)
		var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
		var up := side.cross(d)
		var a := randf() * TAU
		var r := tan(deg_to_rad(CONE)) * pow(randf(), 0.75)
		var v := (d + (side * cos(a) + up * sin(a)) * r).normalized() * speed
		var p := Projectile.new()
		p.setup(pos, v, false, s)
		G.main.add_child(p)
