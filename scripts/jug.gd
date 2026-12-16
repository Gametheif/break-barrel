class_name Jug extends Node3D
## Floating water jug: heals 30 hydration, comes back after 20 s.

const WATER := Color(0.35, 0.7, 1.0)
static var mesh: ArrayMesh

var active := true
var t := 0.0
var ph := randf() * TAU
var base_y := 0.6
var mi: MeshInstance3D


func _ready() -> void:
	base_y = position.y
	if mesh == null:
		mesh = Boxes.mesh([[0, 0, 0, 0.3, 0.32, 0.3, WATER], [0, 0.2, 0, 0.13, 0.1, 0.13, WATER], [0, 0.27, 0, 0.1, 0.05, 0.1, Color(0.55, 0.38, 0.22)],
			[0.17, 0.04, 0, 0.04, 0.2, 0.05, WATER], [0, -0.05, 0, 0.31, 0.04, 0.31, Color(0.2, 0.45, 1.0)]])
	mi = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = G.mat
	add_child(mi)
	mi.set_instance_shader_parameter("glow", 0.8)
	var l := OmniLight3D.new()
	l.light_color = Color(0.4, 0.7, 1.0)
	l.light_energy = 0.8
	l.omni_range = 2.5
	add_child(l)


func _process(delta: float) -> void:
	if not active:
		t -= delta
		if t <= 0.0:
			active = true
			visible = true
		return
	position.y = base_y + sin(G.time * 3.0 + ph) * 0.08
	rotation.y += delta * 1.2
	var pl := G.player
	if G.state == "play" and pl.hp < 100.0 and Vector2(pl.global_position.x - global_position.x, pl.global_position.z - global_position.z).length() < 0.75 \
			and absf(global_position.y - (pl.global_position.y + 0.9)) < 1.2:
		active = false
		visible = false
		t = 20.0
		pl.hp = minf(100.0, pl.hp + 30.0)
		Sfx.play("water")
		Fx.burst(global_position, 16, Color(0.4, 0.8, 1.4), 4.0, 0.6, 0.08, {"grav": 10.0, "add": true})
