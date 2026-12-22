class_name Sheet extends Control
## A piece of old paper with print on it: shadow, paper (shaders/paper.gdshader) and an ink layer (shaders/ink.gdshader)
## that `print_on.call(ink)` draws. Sizes are in design pixels times `u`. Set it up with fit().

const INK := Color(0.115, 0.075, 0.055)
const RED := Color(0.47, 0.095, 0.06)
const BONE := Color(0.94, 0.88, 0.75)

static var _body: SystemFont

var u := 1.0
var ink := Control.new()
var print_on: Callable
var _papers: Array[ColorRect] = []
var _ink_mat := ShaderMaterial.new()


static func body() -> Font:
	if _body == null:
		_body = SystemFont.new()
		_body.font_names = PackedStringArray(["Century Schoolbook", "Bookman Old Style", "Georgia", "Times New Roman", "serif"])
	return _body


func _init(seed_n := 1.0, folds := 1.0, nails := true) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in 2:
		var r := ColorRect.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/paper.gdshader")
		m.set_shader_parameter("seed", seed_n)
		m.set_shader_parameter("folds", folds)
		m.set_shader_parameter("shadow", 1.0 if k == 0 else 0.0)
		r.material = m
		add_child(r)
		_papers.append(r)
	_ink_mat.shader = preload("res://shaders/ink.gdshader")
	ink.material = _ink_mat
	ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ink.draw.connect(func() -> void:
		if print_on.is_valid():
			print_on.call(ink))
	add_child(ink)
	if nails:
		var top := Control.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.draw.connect(func() -> void:
			for x: float in [minf(26.0, size.y / u * 0.24) * u, size.x - minf(27.0, size.y / u * 0.24) * u]:
				var c := Vector2(x, minf(27.0, size.y / u * 0.24) * u)
				top.draw_circle(c + Vector2(2, 3) * u, 5.0 * u, Color(0, 0, 0, 0.35), true, -1.0, true)
				top.draw_circle(c, 4.6 * u, Color(0.13, 0.11, 0.1), true, -1.0, true)
				top.draw_circle(c - Vector2(0.8, 1.0) * u, 2.6 * u, Color(0.36, 0.32, 0.29), true, -1.0, true))
		add_child(top)


## `s`: size in design pixels; `at`: top left on the screen, in real pixels.
func fit(at: Vector2, s: Vector2, unit: float, tilt := 0.0) -> void:
	u = unit
	position = at
	size = s * u
	pivot_offset = size * 0.5
	rotation = deg_to_rad(tilt)
	for k in 2:
		_papers[k].position = Vector2(3, 5) * u if k == 0 else Vector2.ZERO
		_papers[k].size = size
		_papers[k].material.set_shader_parameter("size", size)
		_papers[k].material.set_shader_parameter("unit", u)
	_ink_mat.set_shader_parameter("unit", u)
	ink.size = size
	for c in get_children():
		if c is Control:
			(c as Control).queue_redraw()
	ink.queue_redraw()


## Wooden type `h` high, centred on `cx` (or stretched to fill `fill`), in design pixels.
func type(text: String, cx: float, y: float, h: float, col := INK, fill := 0.0) -> void:
	var w := fill if fill > 0.0 else WoodType.width(text, h)
	WoodType.put(ink, text, Vector2(cx - w * 0.5, y) * u, Vector2(w, h) * u, col)


## Book type; `y` is the baseline.
func words(text: String, x: float, y: float, px: float, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, col := INK) -> void:
	ink.draw_string(body(), Vector2(x, y) * u, text, align, w * u if w > 0.0 else -1.0, roundi(px * u), col)


## Lines broken to `w`. Returns the baseline after the last one.
func para(text: String, x: float, y: float, px: float, w: float, align := HORIZONTAL_ALIGNMENT_LEFT) -> float:
	var row := ""
	for word in text.split(" "):
		var longer := (row + " " + word) if row != "" else word
		if row != "" and body().get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(px * u)).x > w * u:
			words(row, x, y, px, w, align)
			y += px * 1.35
			longer = word
		row = longer
	words(row, x, y, px, w, align)
	return y + px * 1.35


## "Shoot . . . . . . E": what on the left, a row of dots, the answer on the right.
func leader(left: String, right: String, x: float, y: float, px: float, w: float) -> void:
	var f := body()
	var fs := roundi(px * u)
	var a := f.get_string_size(left, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / u
	var b := f.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / u
	words(left, x, y, px)
	words(right, x + w - b, y, px)
	var dx := x + w - b - 9.0
	while dx > x + a + 5.0:
		ink.draw_circle(Vector2(dx, y - 1.5) * u, 0.9 * u, INK, true, -1.0, true)
		dx -= 7.0

## A printer's rule: a thick line over a thin one.
func rule(x: float, y: float, w: float) -> void:
	ink.draw_rect(Rect2(Vector2(x, y) * u, Vector2(w, 3.2) * u), INK)
	hair(x, y + 5.2, w)


## One thin line, never thinner than the screen can show.
func hair(x: float, y: float, w: float) -> void:
	ink.draw_rect(Rect2(Vector2(x, y) * u, Vector2(w * u, maxf(1.5, 1.2 * u))), INK)


func frame(inset: float, t: float) -> void:
	ink.draw_rect(Rect2(Vector2(inset, inset) * u, size - Vector2(inset, inset) * 2.0 * u), INK, false, maxf(1.4, t * u))


## A choice on the paper. `kind`: "ring" (a pen ring round the chosen one) or "box" (a box with a cross in it).
class Choice extends Button:
	var kind := "box"
	var on := false:
		set(v):
			on = v
			queue_redraw()

	func _init(k := "box") -> void:
		kind = k
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_theme_font_override("font", Sheet.body())
		for st in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
			var e := StyleBoxEmpty.new()
			if k == "box":
				e.content_margin_left = 34.0
			add_theme_stylebox_override(st, e)
		for c in ["font_color", "font_pressed_color", "font_hover_pressed_color"]:
			add_theme_color_override(c, Sheet.INK)
		add_theme_color_override("font_hover_color", Sheet.RED)
		if k != "ring":
			alignment = HORIZONTAL_ALIGNMENT_LEFT
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var pen := Color(0.42, 0.07, 0.05, 0.9)
		if kind == "box":
			var b := Rect2(8, size.y * 0.5 - 8.0, 16, 16)
			draw_rect(b, Sheet.INK, false, 1.6)
			if on:
				draw_polyline(PackedVector2Array([b.position + Vector2(-2, 1), b.position + Vector2(9, 8), b.end + Vector2(4, 1)]), pen, 2.6, true)
				draw_polyline(PackedVector2Array([b.position + Vector2(18, -3), b.position + Vector2(7, 9), b.position + Vector2(-1, 18)]), pen, 2.3, true)
		elif kind == "ring" and on:
			# one and a bit turns of the pen, never quite meeting
			var pts := PackedVector2Array()
			for i in 45:
				var a := -2.3 + i * 0.162
				var k := 1.0 + 0.05 * sin(a * 2.0 + 1.0) + 0.0022 * i
				pts.append(size * 0.5 + Vector2(cos(a) * size.x * 0.46, sin(a) * size.y * 0.42) * k)
			draw_polyline(pts, pen, 2.2, true)
		if is_hovered() and not (kind == "ring" and on):
			var x0 := 34.0 if kind == "box" else size.x * 0.2
			draw_line(Vector2(x0, size.y * 0.86), Vector2(size.x * (0.6 if kind == "box" else 0.8), size.y * 0.84), Sheet.RED, 1.4, true)