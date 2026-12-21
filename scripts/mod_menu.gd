class_name ModMenu
extends CanvasLayer
## F1 mod menu (ui area): god mode, a fresh random map, flying. Opening it pauses the game and frees the
## mouse; closing it (F1 again, Esc or the Close button) carries on where you were.
## The toggles are static so they survive "Regenerate map" (which reloads the scene).

static var god := false
static var fly := false
static var next_seed := 0        # set by Regenerate: the seed main.gd uses for the next map
static var autostart := false    # after Regenerate, go straight into play (no title screen)

var panel: PanelContainer
var god_btn: Button
var fly_btn: Button
var badge: Label
var was_paused := false
var was_mouse := Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.08, 0.05, 0.92)
	sb.border_color = Color(0.85, 0.6, 0.3)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(320, 0)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := Label.new()
	title.text = "MOD MENU"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))
	box.add_child(title)
	god_btn = _button(box, func(): set_god(not god))
	fly_btn = _button(box, func(): set_fly(not fly))
	var regen := _button(box, regenerate)
	regen.text = "Regenerate map"
	box.add_child(Gfx.Picker.new())
	var close := _button(box, func(): toggle())
	close.text = "Close  (F1)"
	panel.visible = false
	# a small corner reminder while a cheat is on
	badge = Label.new()
	badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
	badge.position = Vector2(16, 12)
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", Color(1.0, 0.8, 0.45))
	badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	badge.add_theme_constant_override("outline_size", 4)
	add_child(badge)
	_refresh()


func _button(parent: Node, cb: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 38)
	b.add_theme_font_size_override("font_size", 18)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.is_pressed() and not e.is_echo():
		var k := (e as InputEventKey).physical_keycode
		if k == KEY_F1 or (k == KEY_ESCAPE and panel.visible):
			toggle()
			get_viewport().set_input_as_handled()


func is_open() -> bool:
	return panel.visible


## Open or close the menu. Opening pauses the game and shows the mouse; closing puts both back.
func toggle() -> void:
	if not panel.visible:
		was_paused = get_tree().paused
		was_mouse = Input.mouse_mode
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		panel.visible = true
	else:
		panel.visible = false
		get_tree().paused = was_paused
		Input.mouse_mode = was_mouse
	_refresh()


func set_god(on: bool) -> void:
	god = on
	if on and G.player:
		G.player.hp = 100.0
	_refresh()


func set_fly(on: bool) -> void:
	fly = on
	if G.player:
		G.player.velocity = Vector3.ZERO
	_refresh()


## A brand-new random canyon, straight into play (god mode and flying stay as they are).
func regenerate() -> void:
	next_seed = pick_new_seed()
	autostart = true
	get_tree().paused = false
	get_tree().reload_current_scene()


static func pick_new_seed() -> int:
	var cur: int = G.level.map_seed if G.level else -1
	var s := randi_range(1, 999999)
	while s == cur:
		s = randi_range(1, 999999)
	return s


func _refresh() -> void:
	god_btn.text = "God mode:  " + ("ON" if god else "OFF")
	fly_btn.text = "Flying:  " + ("ON" if fly else "OFF")
	god_btn.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6) if god else Color(0.9, 0.85, 0.8))
	fly_btn.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6) if fly else Color(0.9, 0.85, 0.8))
	var tags := []
	if god:
		tags.append("GOD")
	if fly:
		tags.append("FLY  (Space up, Ctrl down)")
	badge.text = "  ·  ".join(tags)
