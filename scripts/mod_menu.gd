class_name ModMenu
extends CanvasLayer
## F1 mod menu (ui area): god mode, a fresh random map, flying. Opening it pauses the game and frees the
## mouse; closing it (F1 again, Esc or the Close button) carries on where you were.
## The toggles are static so they survive "Regenerate map" (which reloads the scene).

static var god := false
static var fly := false
static var next_seed := 0        # set by Regenerate: the seed main.gd uses for the next map
static var autostart := false    # after Regenerate, go straight into play (no title screen)

const W := 430.0
const TALL := 412.0

var panel := Sheet.new(4.0)
var god_btn: Sheet.Choice
var fly_btn: Sheet.Choice
var badge: Label
var was_paused := false
var was_mouse := Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel.print_on = func(_c: Control) -> void:
		panel.type("MOD MENU", W * 0.5, 34, 38.0)
		panel.rule(32, 84, W - 64.0)
		panel.hair(32, 272, W - 64.0)
	add_child(panel)
	var box := VBoxContainer.new()
	box.position = Vector2(38, 98)
	box.custom_minimum_size.x = W - 76.0
	panel.add_child(box)
	god_btn = _button(box, func(): set_god(not god))
	god_btn.text = "God mode"
	fly_btn = _button(box, func(): set_fly(not fly))
	fly_btn.text = "Flying (Space up, Ctrl down)"
	var regen := _button(box, regenerate, "plain")
	regen.text = "Make a new canyon"
	var close := _button(box, func(): toggle(), "plain")
	close.text = "Close (F1)"
	var pick := Gfx.Picker.new()
	pick.fit(1.0, W - 60.0)
	pick.position = Vector2(30, 282)
	panel.add_child(pick)
	_centre()
	get_viewport().size_changed.connect(_centre)
	panel.visible = false
	# a small corner reminder while a cheat is on
	badge = Label.new()
	badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
	badge.position = Vector2(24, 90)
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_font_override("font", Sheet.body())
	badge.add_theme_color_override("font_color", Sheet.BONE)
	badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	badge.add_theme_constant_override("outline_size", 4)
	add_child(badge)
	_refresh()


func _centre() -> void:
	var vs := get_viewport().get_visible_rect().size
	panel.fit((vs - Vector2(W, TALL)) * 0.5, Vector2(W, TALL), 1.0, -0.9)


func _button(parent: Node, cb: Callable, kind := "box") -> Sheet.Choice:
	var b := Sheet.Choice.new(kind)
	b.custom_minimum_size = Vector2(0, 38)
	b.add_theme_font_size_override("font_size", 19)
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
	god_btn.on = god
	fly_btn.on = fly
	var tags := []
	if god:
		tags.append("God mode")
	if fly:
		tags.append("Flying: Space up, Ctrl down")
	badge.text = "\n".join(tags)
