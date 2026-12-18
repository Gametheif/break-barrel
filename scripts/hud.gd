class_name Hud extends CanvasLayer
## HUD and menus, built in code. Reads the game state every frame.

const LOW_HP := 10.0    # 10% of the player's 100 health
const LOW_RATE := 1.6   # flashes per second (stay under 3: faster flashing can trigger seizures)

var west := SystemFont.new()
var top: Label
var obj: Label
var hints: Label
var hp_lbl: Label
var hp_bar: ProgressBar
var wname: Label
var wdesc: Label
var ammo: Control
var slots: RichTextLabel
var banner: Label
var banner_small: Label
var parry_lbl: Label
var cross: Control
var hurt: TextureRect
var low: TextureRect   # red edges that flash while the player is nearly dead
var pflash: ColorRect
var overlay: ColorRect
var o_title: Label
var o_msg: Label
var o_go: Label

var banner_t := 0.0
var hit_t := 0.0
var hit_kill := false
var hurt_a := 0.0
var low_t := 0.0
var parry_a := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	west.font_names = PackedStringArray(["Rockwell", "Georgia", "Times New Roman", "serif"])
	hurt = _radial(Color(0.8, 0.08, 0.0, 0.75), 0.35)
	hurt.modulate.a = 0.0
	low = _radial(Color(0.9, 0.03, 0.0, 0.95), 0.62)
	low.modulate.a = 0.0
	pflash = ColorRect.new()
	pflash.color = Color(0.75, 0.97, 1.0, 0.55)
	_full(pflash)
	pflash.modulate.a = 0.0
	cross = Control.new()
	_full(cross)
	cross.draw.connect(_draw_cross)
	top = _label(20, Color.WHITE, true)
	obj = _label(13, Color(1, 1, 1, 0.75))
	hints = _label(12, Color(0.75, 1.0, 1.0, 0.85))
	hints.text = "RIGHT-CLICK  raise the pan when the ring closes\nF  kick barrels, crates & outlaws"
	hp_lbl = _label(12, Color(1, 1, 1, 0.85))
	hp_lbl.text = "HYDRATION"
	hp_bar = ProgressBar.new()
	hp_bar.show_percentage = false
	hp_bar.size = Vector2(260, 14)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	bg.border_color = Color(1, 1, 1, 0.35)
	bg.set_border_width_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.25, 0.65, 1.0)
	hp_bar.add_theme_stylebox_override("background", bg)
	hp_bar.add_theme_stylebox_override("fill", fill)
	add_child(hp_bar)
	wname = _label(26, Color.WHITE, true)
	wdesc = _label(12, Color(1, 1, 1, 0.75))
	ammo = Control.new()
	ammo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo.draw.connect(_draw_ammo)
	add_child(ammo)
	slots = RichTextLabel.new()
	slots.bbcode_enabled = true
	slots.fit_content = true
	slots.scroll_active = false
	slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slots.add_theme_font_size_override("normal_font_size", 16)
	slots.add_theme_font_size_override("bold_font_size", 16)
	add_child(slots)
	banner = _label(54, Color(1.0, 0.9, 0.7), true)
	banner_small = _label(17, Color(1, 1, 1, 0.9))
	parry_lbl = _label(34, Color(0.75, 1.0, 1.0), true)
	parry_lbl.text = "PARRY!"
	parry_lbl.add_theme_color_override("font_shadow_color", Color(0.2, 0.8, 1.0, 0.8))
	_build_overlay()


func _full(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _radial(col: Color, inner: float) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(col.r, col.g, col.b, 0.0))
	g.set_color(1, col)
	g.set_offset(0, inner)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.05, 0.5)
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	_full(r)
	return r


func _label(size: int, col: Color, western := false, parent: Node = self) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_y", 2)
	if western:
		l.add_theme_font_override("font", west)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _build_overlay() -> void:
	overlay = ColorRect.new()
	overlay.color = Color(0.25, 0.12, 0.05, 0.72)
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			G.main.overlay_click())
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 14)
	cc.add_child(vb)
	o_title = _label(84, Color(1.0, 0.89, 0.66), true, vb)
	o_title.add_theme_color_override("font_shadow_color", Color(0.42, 0.23, 0.08))
	o_title.add_theme_constant_override("shadow_offset_y", 5)
	o_msg = _label(18, Color(0.98, 0.93, 0.82), false, vb)
	o_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	o_msg.custom_minimum_size.x = 640
	var keys := _label(14, Color(0.98, 0.93, 0.82, 0.9), false, vb)
	keys.text = "WASD move · Shift sprint · Space jump · Mouse look · hold Left Mouse to fire\n" \
		+ "Right-click / E  PARRY: when an outlaw's gun flashes a ring closes on your crosshair; parry as it closes to send the bullet back\n" \
		+ "F  KICK: send barrels flying into outlaws (they ragdoll), smash crates, boot outlaws\n" \
		+ "Red barrels explode when shot, kicked hard, or caught in a blast\n" \
		+ "1-5 / wheel  Quad Barrel · Coach Gun · Tremor Single · Cinder Burst · Kindling Coach · R reload · Esc pause"
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	keys.custom_minimum_size.x = 640
	o_go = _label(16, Color(1.0, 0.81, 0.5), false, vb)
	for l in [o_title, o_msg, keys, o_go]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func show_overlay(title: String, msg: String, go: String) -> void:
	o_title.text = title
	o_msg.text = msg
	o_go.text = go
	overlay.visible = true


func hide_overlay() -> void:
	overlay.visible = false


func show_banner(text: String, small: String, t := 2.6) -> void:
	banner.text = text
	banner_small.text = small
	banner_t = t


func hitmark(kill: bool) -> void:
	hit_kill = kill
	hit_t = 0.3 if kill else 0.15


func parry_fx() -> void:
	parry_a = 1.0
	pflash.modulate.a = 0.55


func _at(c: Control, pos: Vector2, width: float, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	c.position = pos
	c.size.x = width
	if c is Label:
		c.horizontal_alignment = align


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	var vs := get_viewport().get_visible_rect().size
	var playing := G.state != "menu" and G.player != null
	for c in [top, obj, hints, hp_lbl, hp_bar, wname, wdesc, ammo, slots, cross, low]:
		c.visible = playing
	if not playing:
		banner.modulate.a = 0.0
		banner_small.modulate.a = 0.0
		o_go.modulate.a = 0.6 + 0.4 * sin(G.time * 4.0)
		return
	o_go.modulate.a = 0.6 + 0.4 * sin(G.time * 4.0)
	var m = G.main
	var k := maxi(0, m.section)
	var p := G.player
	top.text = "SECTION %d/%d  ·  BOUNTY $%d" % [k + 1, Level.SECTIONS.size(), G.bounty]
	_at(top, Vector2(0, 12), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	var status := "CLEAR OUT THE OUTLAWS"
	if m.cleared[k]:
		status = "THE WATER IS SAFE" if k == Level.SECTIONS.size() - 1 else "CLEARED · PUSH NORTH"
	obj.text = "%s · %s" % [String(Level.SECTIONS[k][0]).to_upper(), status]
	_at(obj, Vector2(0, 42), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	_at(hints, Vector2(24, vs.y - 112), 420)
	_at(hp_lbl, Vector2(24, vs.y - 60), 260)
	hp_bar.position = Vector2(24, vs.y - 38)
	hp_bar.size = Vector2(260, 14)
	hp_bar.value = p.hp
	var g: Dictionary = Guns.LIST[p.cur]
	wname.text = g.name
	wdesc.text = g.desc
	_at(wname, Vector2(vs.x - 426, vs.y - 128), 400, HORIZONTAL_ALIGNMENT_RIGHT)
	_at(wdesc, Vector2(vs.x - 426, vs.y - 92), 400, HORIZONTAL_ALIGNMENT_RIGHT)
	ammo.position = Vector2(vs.x - 426, vs.y - 70)
	ammo.size = Vector2(400, 26)
	ammo.queue_redraw()
	var sl := ""
	for i in Guns.LIST.size():
		sl += ("[color=#ffaa3c][b] %d [/b][/color] " if i == p.cur else "[color=#ffffffa0] %d [/color] ") % (i + 1)
	slots.text = "[right]" + sl + "[/right]"
	slots.position = Vector2(vs.x - 426, vs.y - 38)
	slots.size = Vector2(400, 24)
	if banner_t > 0.0:
		banner_t -= real
	var ba := clampf(banner_t * 2.0, 0.0, 1.0)
	banner.modulate.a = ba
	banner_small.modulate.a = ba
	_at(banner, Vector2(0, vs.y * 0.22), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	_at(banner_small, Vector2(0, vs.y * 0.22 + 74), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	parry_a = maxf(0.0, parry_a - real * 1.2)
	parry_lbl.modulate.a = parry_a
	_at(parry_lbl, Vector2(0, vs.y * 0.58), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	pflash.modulate.a = maxf(0.0, pflash.modulate.a - real * 1.6)
	hurt_a = maxf(0.0, hurt_a - real * 1.8)
	hurt.modulate.a = hurt_a * 0.9
	# nearly dead: the edges flash red (real time, so slow motion does not slow it), starting at full strength
	if p.hp <= LOW_HP:
		low.modulate.a = 0.15 + 0.85 * (0.5 + 0.5 * cos(low_t * TAU * LOW_RATE))
		low_t += real
	else:
		low.modulate.a = 0.0
		low_t = 0.0
	hit_t -= real
	cross.queue_redraw()


func _draw_ammo() -> void:
	var p := G.player
	var g: Dictionary = Guns.LIST[p.cur]
	var s: Dictionary = p.guns[p.cur]
	var x := ammo.size.x
	for i in range(int(g.mag) - 1, -1, -1):
		x -= 13.0
		var full := i < int(s.ammo)
		if full:
			ammo.draw_rect(Rect2(x, 0, 9, 8), Color(0.91, 0.63, 0.25))
			ammo.draw_rect(Rect2(x, 8, 9, 14), Color(0.71, 0.16, 0.1))
		else:
			ammo.draw_rect(Rect2(x, 0, 9, 22), Color(1, 1, 1, 0.15))
	if float(s.reload) > 0.0:
		ammo.draw_string(west, Vector2(x - 110, 17), "RELOADING", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.81, 0.5))


func _draw_cross() -> void:
	var c := cross.size / 2.0
	var p := G.player
	var g: Dictionary = Guns.LIST[p.cur]
	var rad := float(g.spread) * cross.size.y / (2.0 * tan(deg_to_rad(p.cam.fov) / 2.0)) * 1.2
	cross.draw_arc(c, rad, 0, TAU, 48, Color(1, 1, 1, 0.5), 1.5, true)
	cross.draw_circle(c, 2.0, Color.WHITE)
	# parry cue: a ring that closes on the crosshair while an outlaw aims at you
	var e = null
	for cb in G.cowboys():
		if cb.aim_t > 0.0 and (e == null or cb.aim_t < e.aim_t):
			e = cb
	if e != null and G.state == "play":
		var now: bool = e.aim_t < Player.PARRY_WIN
		var col := Color(0.75, 1.0, 1.0) if now else Color(1.0, 0.81, 0.35)
		var r: float = (30.0 + 190.0 * e.aim_t / G.AIM) / 2.0
		cross.draw_arc(c, r, 0, TAU, 64, col, 3.0, true)
		cross.draw_arc(c, 15.0, 0, TAU, 32, Color(0.63, 0.94, 1.0, 0.6), 2.0, true)
		var off: Vector3 = e.global_position - p.global_position
		var rx := off.x * cos(p.yaw) - off.z * sin(p.yaw)
		var fz := -off.x * sin(p.yaw) - off.z * cos(p.yaw)
		var ang := atan2(rx, fz)
		var dir := Vector2(sin(ang), -cos(ang))
		var tip := c + dir * (r + 16.0)
		var side := Vector2(-dir.y, dir.x) * 8.0
		cross.draw_colored_polygon(PackedVector2Array([tip, c + dir * (r + 4.0) + side, c + dir * (r + 4.0) - side]), col)
	if hit_t > 0.0:
		var hc := Color(1.0, 0.35, 0.23) if hit_kill else Color.WHITE
		for d in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			cross.draw_line(c + d * 4.0, c + d * 10.0, hc, 2.0)
