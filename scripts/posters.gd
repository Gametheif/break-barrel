class_name Posters extends Control
## The title, pause, death and end screens: a printed bill nailed up in front of the canyon, and beside it (title and
## pause) a sheet with the controls. A click anywhere but on a choice carries on.

const BILL_W := 450.0
const MID := BILL_W * 0.5
const TEXT_X := 34.0
const TEXT_W := BILL_W - TEXT_X * 2.0

var bill := Sheet.new(2.0)
var keys := Sheet.new(5.0)
var picker := Gfx.Picker.new()
var lines: Array[String] = []
var msg := ""
var go := ""
var _h := 660.0


func _init() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.025, 0.42)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	keys.print_on = _print_keys
	add_child(keys)
	bill.print_on = _print_bill
	bill.add_child(picker)
	add_child(bill)
	resized.connect(_lay)
	gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			G.main.overlay_click())


## Two lines of about the same length look best in big type.
static func split(title: String) -> Array[String]:
	var w := title.split(" ")
	if w.size() < 2:
		return [title]
	var best := 1
	for k in range(1, w.size()):
		var a := " ".join(w.slice(0, k)).length()
		var b := " ".join(w.slice(k)).length()
		var c := " ".join(w.slice(0, best)).length()
		if maxi(a, b) < maxi(c, title.length() - c - 1):
			best = k
	return [" ".join(w.slice(0, best)), " ".join(w.slice(best))]


func put_up(title: String, m: String, g: String) -> void:
	lines = split(title)
	msg = m
	go = g
	visible = true
	_lay()


func _picture() -> bool:
	return G.state == "menu" or G.state == "won"


func _lay() -> void:
	if lines.is_empty():
		return
	_h = 58.0 + 108.0 * lines.size() + (166.0 if _picture() else 0.0) + (0.0 if G.state == "menu" else 74.0) + 234.0
	var u := maxf(0.5, minf(size.x / 1280.0, minf(size.y / 720.0, size.y / (_h + 30.0))))
	var with_keys := G.state in ["menu", "paused", "play"]
	keys.visible = with_keys
	var x := size.x * 0.5 - (BILL_W + 390.0) * 0.5 * u if with_keys else (size.x - BILL_W * u) * 0.5
	bill.fit(Vector2(x, (size.y - _h * u) * 0.5), Vector2(BILL_W, _h), u, -1.1 if G.state != "over" else 1.4)
	keys.fit(Vector2(x + (BILL_W + 34.0) * u, size.y * 0.5 - 205.0 * u), Vector2(356, 452), u, 1.7)
	picker.fit(u, TEXT_W * u)
	picker.position = Vector2(TEXT_X, _h - 128.0) * u


func _print_bill(_c: Control) -> void:
	var s := bill
	var y := 34.0
	s.frame(13.0, 9.0 if G.state == "over" else 2.0)
	if G.state != "over":
		s.frame(17.5, 0.8)
	var top := "Canyon No. %d" % G.level.map_seed if G.level and G.level.map_seed != 0 else "The old canyon"
	s.words(top, TEXT_X, y + 9.0, 13, TEXT_W, HORIZONTAL_ALIGNMENT_CENTER)
	y += 22.0
	for l in lines:
		s.type(l, MID, y, 94.0, Sheet.INK, TEXT_W)
		y += 106.0
	if _picture():
		s.ink.draw_texture_rect(WoodType.woodcut(Vector2(TEXT_W, TEXT_W * 0.41) * s.u), Rect2(Vector2(TEXT_X, y) * s.u, Vector2(TEXT_W, TEXT_W * 0.41) * s.u), false, Sheet.INK)
		y += 166.0
	s.rule(TEXT_X, y, TEXT_W)
	y += 27.0
	y = s.para(msg, TEXT_X, y, 16, TEXT_W, HORIZONTAL_ALIGNMENT_CENTER)
	if G.state != "menu":
		y += 6.0
		for row: Array in [["Outlaws put down", str(G.kills)], ["Bounty", "$%d" % G.bounty]]:
			s.leader(row[0], row[1], TEXT_X + 40.0, y, 16, TEXT_W - 80.0)
			y += 24.0
	var bottom := _h - 140.0
	s.type(go, MID, lerpf(y - 12.0, bottom, 0.5) - 13.0, 25.0, Sheet.RED, minf(TEXT_W, WoodType.width(go, 25.0)))
	s.hair(TEXT_X, bottom, TEXT_W)


func _print_keys(_c: Control) -> void:
	var s := keys
	s.type("CONTROLS", 178, 34, 34.0)
	s.rule(28, 80, 300)
	var y := 110.0
	for row: Array in [["Walk", "W A S D"], ["Run", "Shift"], ["Jump", "Space"], ["Shoot", "E or left mouse"], ["Parry", "Q or right mouse"], ["Kick", "F"],
			["Reload", "R"], ["Pick a gun", "1 to %d, or wheel" % Guns.LIST.size()], ["Last gun", "X"], ["Pause", "Esc"]]:
		s.leader(row[0], row[1], 28, y, 15, 300)
		y += 22.5
	s.hair(28, y - 9.0, 300)
	y = s.para("A ring closes on your sights when an outlaw is about to shoot. Parry as it shuts and he gets his bullet back.", 28, y + 14.0, 13.5, 300)
	s.para("Red barrels blow up. Kick one at somebody.", 28, y + 5.0, 13.5, 300)