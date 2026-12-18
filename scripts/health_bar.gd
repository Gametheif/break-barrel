class_name HealthBar extends Control
## The health bar: a weathered plank with iron straps, nails and a tin star, and a trough of blood let into it
## (shaders/blood_bar.gdshader draws the blood). Set `value` (0-100); the blood flows to it.

const SIZE := Vector2(316, 56)
const TROUGH := Rect2(56, 23, 236, 22)

var value := 100.0
var shown := 100.0   # what is drawn, catching up with value
var west: Font
var blood := ColorRect.new()
var mat := ShaderMaterial.new()


func _init(font: Font) -> void:
	west = font
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat.shader = preload("res://shaders/blood_bar.gdshader")
	mat.set_shader_parameter("size", TROUGH.size)
	blood.material = mat
	blood.position = TROUGH.position
	blood.size = TROUGH.size
	blood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(blood)


## `real`: seconds of real time, so slow motion does not slow the blood.
func flow(real: float) -> void:
	shown = value if absf(shown - value) < 0.05 else lerpf(shown, value, 1.0 - exp(-real * 9.0))
	mat.set_shader_parameter("fill", shown / 100.0)
	mat.set_shader_parameter("clock", float(mat.get_shader_parameter("clock") if mat.get_shader_parameter("clock") != null else 0.0) + real)


func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1873   # the same plank every time
	# the plank, ends broken off unevenly
	var edge := PackedVector2Array()
	for x in [2.0, 80.0, 190.0, SIZE.x - 3.0]:
		edge.append(Vector2(x, rng.randf_range(0.0, 2.0)))
	for k in 5:
		edge.append(Vector2(SIZE.x - (1.0 if k % 2 == 0 else 6.0) - rng.randf_range(0, 2), 6.0 + k * 9.5))
	for x in [SIZE.x - 4.0, 200.0, 70.0, 4.0]:
		edge.append(Vector2(x, SIZE.y - rng.randf_range(0.0, 2.0)))
	for k in 5:
		edge.append(Vector2((1.0 if k % 2 == 0 else 5.0) + rng.randf_range(0, 2), SIZE.y - 7.0 - k * 9.0))
	var shade := PackedVector2Array()
	for v in edge:
		shade.append(v + Vector2(2, 3))
	draw_colored_polygon(shade, Color(0, 0, 0, 0.4))
	draw_colored_polygon(edge, Color(0.36, 0.21, 0.11))
	# grain, a knot, and a long crack
	for k in 15:
		var y := 4.0 + k * 3.4
		var line := PackedVector2Array()
		for i in 12:
			line.append(Vector2(7.0 + i * (SIZE.x - 15.0) / 11.0, y + sin(i * 0.8 + k * 0.6) * 1.1))
		draw_polyline(line, Color(0.2, 0.11, 0.05, rng.randf_range(0.2, 0.6)) if k % 3 else Color(0.52, 0.33, 0.18, 0.4), 1.0, true)
	for r in [5.0, 3.4, 1.6]:
		draw_arc(Vector2(226, 11), r, 0, TAU, 16, Color(0.17, 0.09, 0.04, 0.75), 1.0, true)
	draw_polyline(PackedVector2Array([Vector2(296, 51), Vector2(262, 52), Vector2(240, 51), Vector2(214, 52)]), Color(0.1, 0.05, 0.02, 0.8), 1.2, true)
	edge.append(edge[0])
	draw_polyline(edge, Color(0.15, 0.08, 0.04), 1.5, true)
	# HEALTH, burnt into the wood: a light lower lip under dark letters
	draw_string(west, Vector2(57, 18), "HEALTH", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.62, 0.42, 0.25, 0.7))
	draw_string(west, Vector2(56, 17), "HEALTH", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.09, 0.04, 0.02))
	# the trough's iron rim
	draw_rect(TROUGH.grow(3), Color(0.1, 0.09, 0.085))
	draw_rect(TROUGH.grow(3), Color(0.36, 0.33, 0.3), false, 1.0)
	# iron straps round the plank, with nails
	for x: float in [44.0, 297.0]:
		draw_rect(Rect2(x, -1, 8, SIZE.y + 2), Color(0.17, 0.155, 0.15))
		draw_line(Vector2(x + 1, -1), Vector2(x + 1, SIZE.y + 1), Color(0.42, 0.39, 0.36), 1.0)
		draw_line(Vector2(x + 7.5, -1), Vector2(x + 7.5, SIZE.y + 1), Color(0.06, 0.05, 0.05), 1.0)
		for y: float in [6.0, SIZE.y - 6.0]:
			draw_circle(Vector2(x + 4.5, y + 0.8), 2.6, Color(0.05, 0.04, 0.04), true, -1.0, true)
			draw_circle(Vector2(x + 4, y), 2.3, Color(0.5, 0.46, 0.42), true, -1.0, true)
			draw_circle(Vector2(x + 3.4, y - 0.7), 0.8, Color(0.8, 0.76, 0.7), true, -1.0, true)
	_star(Vector2(24.5, 28), 16.5)


## A lawman's tin star: five points with balls on the tips, each point with a lit and a shaded half.
func _star(c: Vector2, r: float) -> void:
	var tin := Color(0.72, 0.6, 0.34)
	for pass_i in 2:   # its shadow first
		var at := c + (Vector2(1.5, 2.0) if pass_i == 0 else Vector2.ZERO)
		for k in 5:
			var tip := at + Vector2.from_angle(-PI / 2 + k * TAU / 5.0) * r
			var a := at + Vector2.from_angle(-PI / 2 + (k - 0.5) * TAU / 5.0) * r * 0.46
			var b := at + Vector2.from_angle(-PI / 2 + (k + 0.5) * TAU / 5.0) * r * 0.46
			if pass_i == 0:
				draw_colored_polygon(PackedVector2Array([at, a, tip, b]), Color(0, 0, 0, 0.45))
				draw_circle(tip, 2.6, Color(0, 0, 0, 0.45), true, -1.0, true)
				continue
			for half: Array in [[a, -0.25], [b, 0.25]]:
				var facing := Vector2.from_angle(-PI / 2 + (k + float(half[1])) * TAU / 5.0)
				var light := 0.75 + 0.4 * facing.dot(Vector2(-0.55, -0.83)) + (0.1 if half[1] < 0.0 else -0.1)
				draw_colored_polygon(PackedVector2Array([at, half[0], tip]), Color(tin.r * light, tin.g * light, tin.b * light))
			draw_polyline(PackedVector2Array([a, tip, b]), Color(0.2, 0.14, 0.06), 1.0, true)
			draw_circle(tip, 2.4, Color(0.25, 0.18, 0.08), true, -1.0, true)
			draw_circle(tip - Vector2(0.3, 0.4), 1.7, Color(0.85, 0.74, 0.46), true, -1.0, true)
	draw_arc(c, r * 0.3, 0, TAU, 24, Color(0.28, 0.2, 0.09), 1.0, true)
