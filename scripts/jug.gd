class_name Jug extends Node3D
## Floating bottle of green glass with black liquid in it: heals 30 health, comes back after 20 s.

## Outlines turned round the y axis, from the bottom up: [radius, height] (m), the middle of the bottle at 0.
const GLASS := [[0.0, -0.25], [0.105, -0.25], [0.12, -0.235], [0.12, 0.03], [0.105, 0.075], [0.05, 0.13], [0.038, 0.16], [0.038, 0.235],
	[0.05, 0.24], [0.05, 0.265], [0.034, 0.27]]
const LIQUID := [[0.0, -0.232], [0.1, -0.232], [0.106, -0.225], [0.106, -0.005], [0.0, -0.005]]   # below the shoulder: green glass shows above
const CORK := [[0.0, 0.22], [0.03, 0.22], [0.034, 0.31], [0.0, 0.31]]
static var meshes: Array = []   # [mesh, material] for liquid, cork, glass behind the liquid, glass in front of it

var active := true
var t := 0.0
var ph := randf() * TAU
var base_y := 0.6


func _ready() -> void:
	base_y = position.y
	if meshes.is_empty():
		meshes = [[_lathe(LIQUID), _mat(Color(0.004, 0.004, 0.005), 0.12)], [_lathe(CORK), _mat(Color(0.55, 0.38, 0.22), 0.9)], [_lathe(GLASS), _glass(true)], [_lathe(GLASS), _glass(false)]]
	for m: Array in meshes:
		var mi := MeshInstance3D.new()
		mi.mesh = m[0]
		mi.material_override = m[1]
		mi.layers = 1 << 4   # its own layer, so its own light below does not turn the glass neon
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if m[1].transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
	var l := OmniLight3D.new()
	l.light_color = Color(0.35, 1.0, 0.4)
	l.light_energy = 0.3
	l.omni_range = 2.5
	l.light_cull_mask = ~(1 << 4)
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
		Fx.burst(global_position, 16, Color(0.01, 0.012, 0.01), 4.0, 0.6, 0.08, {"grav": 10.0})   # black drops


static func _mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic_specular = 0.15   # (the black liquid must not mirror the purple sky)
	return m


## The glass behind the liquid is strongly green, the glass in front of it thin: so the bottle is green and the liquid
## still black, not green too.
static func _glass(behind: bool) -> StandardMaterial3D:
	var m := _mat(Color(0.0, 0.5, 0.1, 0.72) if behind else Color(0.0, 0.42, 0.09, 0.2), 0.08)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic_specular = 0.5 if behind else 1.0
	m.cull_mode = BaseMaterial3D.CULL_FRONT if behind else BaseMaterial3D.CULL_BACK
	m.render_priority = 0 if behind else 1
	m.emission_enabled = true   # a faint glow of its own: the warm sunlight turns plain green glass brown
	m.emission = Color(0.0, 0.32, 0.05) if behind else Color(0.0, 0.1, 0.02)
	return m


## Turns an outline round the y axis into a smooth round mesh.
static func _lathe(line: Array, sides := 20) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in line.size() - 1:
		var a := Vector2(line[i][0], line[i][1])
		var b := Vector2(line[i + 1][0], line[i + 1][1])
		var out := Vector2(b.y - a.y, a.x - b.x).normalized()   # points away from the axis
		for k in sides:
			var d0 := Vector2.from_angle(TAU * k / sides)
			var d1 := Vector2.from_angle(TAU * (k + 1) / sides)
			for v: Array in [[a, d0], [b, d1], [b, d0], [a, d0], [a, d1], [b, d1]]:
				var r: Vector2 = v[0]
				var d: Vector2 = v[1]
				st.set_normal(Vector3(d.x * out.x, out.y, d.y * out.x))
				st.add_vertex(Vector3(d.x * r.x, r.y, d.y * r.x))
	return st.commit()
