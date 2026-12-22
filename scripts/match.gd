class_name Match
extends Node3D
## A lit match thrown from the Kindling Coach's second barrel. It flies, tumbles, bounces off
## whatever it hits and lies burning for a few seconds. Anything oily it touches catches fire:
## a patch of spilt oil (fire.gd), or an outlaw soaked in it.

const LIT := 4.0                # seconds it keeps burning
const MASK := 1 | 4 | 8         # G.L_WORLD | G.L_ENEMY | G.L_PROP

static var stick_mesh: CylinderMesh
static var head_mesh: SphereMesh
static var stick_mat: StandardMaterial3D
static var head_mat: StandardMaterial3D
static var flame_mat: StandardMaterial3D

var vel := Vector3.ZERO
var spin := Vector3.ZERO
var t := 0.0
var resting := false
var flame: MeshInstance3D
var light: OmniLight3D


func setup(pos: Vector3, v: Vector3) -> void:
	position = pos
	vel = v
	spin = Vector3(randf_range(-25, 25), randf_range(-25, 25), randf_range(-25, 25))


func _ready() -> void:
	if stick_mesh == null:
		stick_mesh = CylinderMesh.new()   # a split stick: five-sided, a little thinner at the end you hold
		stick_mesh.top_radius = 0.0034
		stick_mesh.bottom_radius = 0.0027
		stick_mesh.height = 0.062
		stick_mesh.radial_segments = 5
		stick_mesh.rings = 0
		head_mesh = SphereMesh.new()
		head_mesh.radius = 0.0062
		head_mesh.height = 0.0165
		head_mesh.radial_segments = 8
		head_mesh.rings = 4
		stick_mat = Fx.color_mat(Color(0.85, 0.72, 0.5))
		head_mat = Fx.color_mat(Color(0.25, 0.08, 0.05))
		flame_mat = Fx.glow_mat(Color(1.6, 0.9, 0.35, 0.9), false, true)
	var s := MeshInstance3D.new()
	s.mesh = stick_mesh
	s.material_override = stick_mat
	s.rotation.x = -PI * 0.5   # its top towards -Z, where the head is
	add_child(s)
	var h := MeshInstance3D.new()
	h.mesh = head_mesh
	h.material_override = head_mat
	h.position = Vector3(0, 0, -0.03)
	h.rotation.x = -PI * 0.5
	add_child(h)
	flame = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.1)
	flame.mesh = q
	flame.material_override = flame_mat
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.65, 0.3)
	light.light_energy = 0.7
	light.omni_range = 2.2
	add_child(light)


func _physics_process(dt: float) -> void:
	t += dt
	var lit := t < LIT
	if not resting:
		# a match is light: air drag slows it hard, so even a fast one lands within ~8-10 m
		vel += Vector3(0, -9.8, 0) * dt - vel * vel.length() * 0.2 * dt
		var to := global_position + vel * dt
		var h := G.ray(global_position, to + vel.normalized() * 0.03, MASK)
		if h:
			var c: Object = h.collider
			if c is Cowboy:
				if lit:
					(c as Cowboy).touch_flame()
				vel = vel.bounce(h.normal) * 0.2
			elif h.normal.y > 0.6 and vel.length() < 3.0:
				resting = true
				global_position = h.position + h.normal * 0.006
				rotation = Vector3(0, randf() * TAU, 0)
			else:   # bounce off, losing most of its speed
				vel = vel.bounce(h.normal) * 0.35
				global_position = h.position + h.normal * 0.02
				spin *= 0.5
		else:
			global_position = to
			rotation += spin * dt
	if lit:
		# the flame (always upright), flickering; touching oil lights it
		flame.global_transform = Transform3D(Basis(), global_position + Vector3.UP * 0.035)
		var f := 0.75 + randf() * 0.5
		flame.scale = Vector3(f, f * (1.2 if not resting else 1.0), f)
		light.light_energy = 0.5 + randf() * 0.35
		Fire.sim().ignite_at(global_position, 0.35)
	elif flame.visible:
		flame.visible = false
		light.visible = false
		Fx.burst(global_position, 1, Color(0.6, 0.6, 0.6, 0.2), 0.3, 1.0, 0.05, {"grow": true, "dir": Vector3.UP, "spread": 10.0})
	if t > LIT + 4.0:
		queue_free()
