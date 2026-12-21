class_name Shockwave extends Node3D
## Expanding ring of bent light. Four kinds:
##  - Cone (setup_cone): the Tremor's blast. A wave front of bent air leaves the barrel and travels
##    out in a cone, throwing outlaws, barrels, tumbleweeds and dust inside the cone as it reaches them.
##  - Tremor (visual = false): ground ring that throws outlaws, barrels, tumbleweeds and dust.
##  - Explosion (visual = true): ground ring that only moves dust.
##  - Muzzle blast (setup_muzzle): small ring around a gun barrel, facing along the shot.

var r := 0.3
var prev := 0.0
var max_r := 12.0
var speed := 38.0
var visual := false
var muzzle := false
var cone := false
var half := 24.0               # cone half-angle, degrees
var cos_half := 0.9
var blue := false
var dir := Vector3.FORWARD
var hit := {}
var disc: MeshInstance3D       # refracting ring (on the ground, or across the barrel)
var wall: MeshInstance3D       # refracting band of air standing on a ground ring
var height := 1.5
var m_travel := 1.5
var m_strength := 0.03
var m_width := 0.06
static var shader: Shader
const RING_PAD := 1.25          # discs are drawn this much bigger than their ring (the shader puts the ring at 80%)


func setup(pos: Vector3, max_r_: float, speed_: float, visual_: bool) -> void:
	position = pos
	max_r = max_r_
	speed = speed_
	visual = visual_


## travel: m/s the ring flies forward along d. strength/width: how hard and how thick the bend is.
func setup_muzzle(pos: Vector3, d: Vector3, size := 0.75, cold := false, travel := 1.5, strength := 0.03, width := 0.06) -> void:
	m_travel = travel
	m_strength = strength
	m_width = width
	blue = cold
	position = pos
	dir = d.normalized()
	muzzle = true
	visual = true
	r = 0.05
	max_r = size
	speed = size * 9.0


func setup_cone(apex: Vector3, d: Vector3, max_d := 12.0, speed_ := 32.0, half_deg := 24.0) -> void:
	position = apex
	dir = d.normalized()
	cone = true
	visual = false
	r = 0.25
	max_r = max_d
	speed = speed_
	half = half_deg
	cos_half = cos(deg_to_rad(half_deg))


func _ready() -> void:
	if shader == null:
		shader = load("res://shaders/shockwave.gdshader")
	var tint := Color(1.0, 0.65, 0.35) if visual and not blue else Color(0.65, 0.88, 1.0)
	var pm := PlaneMesh.new()
	pm.size = Vector2(2, 2)
	disc = _part(pm, false, tint)
	if not cone and not muzzle and G.level and G.level.terrain:   # a ground ring lies along the slope
		basis = Basis(Quaternion(Vector3.UP, G.level.terrain.normal(position.x, position.z)))
	if cone:   # the wave front: a disc across the cone, its refracting rim on the cone's edge
		var upc := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
		var xc := upc.cross(dir).normalized()
		disc.transform.basis = Basis(xc, dir, xc.cross(dir))
		disc.material_override.set_shader_parameter("strength", 0.05)
		disc.material_override.set_shader_parameter("tint", Color.BLACK)
		return
	if muzzle:
		var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
		var x := up.cross(dir).normalized()
		disc.transform.basis = Basis(x, dir, x.cross(dir))   # plane normal (Y) along the shot
		disc.material_override.set_shader_parameter("width", m_width)
		disc.material_override.set_shader_parameter("strength", m_strength)
		disc.material_override.set_shader_parameter("tint", Color.BLACK)   # pure bent air, no glow
		return
	height = 2.0 if visual else 1.5
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 64
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	wall = _part(cm, true, tint)


func _part(m: Mesh, is_wall: bool, tint: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	var sm := ShaderMaterial.new()
	sm.shader = shader
	sm.set_shader_parameter("wall", is_wall)
	sm.set_shader_parameter("tint", tint)
	sm.set_shader_parameter("strength", 0.03 if is_wall else 0.045)
	mi.material_override = sm
	mi.visible = Gfx.waves
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _physics_process(delta: float) -> void:
	prev = r
	r += speed * delta * (1.0 - 0.5 * r / max_r)   # fast at first, easing off
	var k := clampf(1.0 - r / max_r, 0.0, 1.0)
	if cone:
		_cone_step(k)
		return
	if muzzle:
		position += dir * m_travel * delta
		var fm := pow(k, 0.6)
		disc.scale = Vector3((r + 0.08) * RING_PAD, 1, (r + 0.08) * RING_PAD)
		disc.material_override.set_shader_parameter("width", minf(m_width, r * 0.22))   # thin while small
		disc.material_override.set_shader_parameter("fade", fm)
		disc.material_override.set_shader_parameter("radius", (r + 0.08) * RING_PAD)
		if r >= max_r * 0.97:
			queue_free()
		return
	var c := global_position
	G.dust.shock(c, prev, r, k)
	if not visual:
		for e in G.cowboys():
			if hit.has(e) or absf(_above(e.global_position) - _above(c)) > 1.6:
				continue
			var off := Vector3(e.global_position.x - c.x, 0, e.global_position.z - c.z)
			if off.length() < r + 0.25:
				hit[e] = true
				var d := off.normalized()
				var f := 1.0 / sqrt(e.s)
				e.launch(d * (5.0 + 7.0 * k) * f + Vector3.UP * (5.0 + 6.0 * k) * f)
				e.hurt(12.0 + 38.0 * k, d, 0.0)
		for b in get_tree().get_nodes_in_group("barrels") + get_tree().get_nodes_in_group("tumbles"):
			if hit.has(b) or absf(_above(b.global_position) - _above(c)) > 1.5:
				continue
			var off2 := Vector3(b.global_position.x - c.x, 0, b.global_position.z - c.z)
			if off2.length() < r:
				hit[b] = true
				b.linear_velocity += off2.normalized() * (4.0 + 8.0 * k) + Vector3.UP * (3.0 + 4.0 * k)
	var fade := pow(k, 0.7) * minf(1.0, r / 0.8)   # snap in, fade out towards max_r
	var h := height * (0.6 + 0.4 * k)
	disc.scale = Vector3((r + 0.3) * RING_PAD, 1, (r + 0.3) * RING_PAD)
	disc.position.y = 0.04
	wall.scale = Vector3(r, h, r)
	wall.position.y = h * 0.5
	for mi in [disc, wall]:
		mi.material_override.set_shader_parameter("fade", fade)
	disc.material_override.set_shader_parameter("radius", (r + 0.3) * RING_PAD)
	if r >= max_r * 0.97:
		queue_free()

## Height over the ground there: a ring runs along the ground, uphill and down.
func _above(p: Vector3) -> float:
	return p.y - G.level.ground_at(p.x, p.z)


## One step of the cone blast: everything between the last and the current front distance, inside
## the cone, is thrown outward along its line from the barrel.
func _cone_step(k: float) -> void:
	var apex := global_position
	var rad := tan(deg_to_rad(half)) * r
	disc.position = dir * r
	disc.scale = Vector3.ONE * (rad + 0.1) * RING_PAD
	disc.scale.y = 1.0
	var m: ShaderMaterial = disc.material_override
	m.set_shader_parameter("radius", (rad + 0.1) * RING_PAD)
	m.set_shader_parameter("width", clampf(rad * 0.22, 0.05, 0.6))
	m.set_shader_parameter("fade", pow(k, 0.7) * minf(1.0, r / 0.5))
	G.dust.cone_shock(apex, dir, cos(deg_to_rad(half + 8.0)), prev, r, k)
	for e in G.cowboys():
		if not hit.has(e) and _in_cone(e.center(), apex, 0.4):
			hit[e] = true
			var out := _out(e.center() - apex)
			var f := 1.0 / sqrt(e.s)
			e.launch(out * (6.0 + 8.0 * k) * f + Vector3.UP * (4.0 + 5.0 * k) * f)
			e.hurt(12.0 + 38.0 * k, out, 0.0)
	for b in get_tree().get_nodes_in_group("barrels") + get_tree().get_nodes_in_group("tumbles") + get_tree().get_nodes_in_group("ragparts"):
		if not hit.has(b) and _in_cone(b.global_position, apex, 0.3):
			hit[b] = true
			b.linear_velocity += _out(b.global_position - apex) * (5.0 + 9.0 * k) + Vector3.UP * (3.0 + 4.0 * k)
	if r >= max_r * 0.97:
		queue_free()


func _in_cone(p: Vector3, apex: Vector3, pad: float) -> bool:
	var v := p - apex
	var along := v.dot(dir)
	if along < prev - pad or along > r + pad:
		return false
	# a little wider than the drawn cone near the barrel, so point-blank targets are not missed
	return v.normalized().dot(dir) > cos_half - 0.12 * clampf(1.0 - along / 3.0, 0.0, 1.0) or v.length() < 1.0


## Outward along the line from the barrel, kept fairly level so things fly away rather than into the ground.
func _out(v: Vector3) -> Vector3:
	var h := Vector3(v.x, maxf(v.y, 0.0) * 0.5, v.z)
	return h.normalized() if h.length() > 0.01 else dir
