class_name Hud extends CanvasLayer
## What is on the screen during play, built in code; reads the game state every frame. Everything is a real thing of
## the 1870s: scraps of paper (sheet.gd), a leather shell belt (shell_belt.gd), the health plank (health_bar.gd). No clean
## boxes, glows or see-through panels. The title, pause and death screens are posters.gd.

const LOW_HP := 10.0    # 10% of the player's 100 health
const LOW_RATE := 1.6   # flashes per second (stay under 3: faster flashing can trigger seizures)
const PLACE := Vector2(286, 72)
const TIPS := Vector2(196, 40)

var west := SystemFont.new()
var place := Sheet.new(7.0, 0.0)          # where you are, who is left, the bounty
var tips := Sheet.new(11.0, 0.0, false)   # parry and kick, until the first section is cleared
var strip := Sheet.new(3.0, 0.0, false)   # arriving somewhere, a section cleared
var hp_bar: HealthBar
var belt := ShellBelt.new()
var parry_lbl := Control.new()
var cross: Control
var hurt: TextureRect
var low: TextureRect   # red edges that flash while the player is nearly dead
var pflash: ColorRect
var overlay := Posters.new()

var banner_big := ""
var banner_small := ""
var banner_t := 0.0
var banner_age := 0.0
var hit_t := 0.0
var hit_kill := false
var hurt_a := 0.0
var low_t := 0.0
var parry_a := 0.0
var _left := 0
var _count_t := 0.0
var _said := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	west.font_names = PackedStringArray(["Rockwell", "Georgia", "Times New Roman", "serif"])
	hurt = _radial(Color(0.8, 0.08, 0.0, 0.75), 0.35)
	hurt.modulate.a = 0.0
	low = _radial(Color(0.9, 0.03, 0.0, 0.95), 0.62)
	low.modulate.a = 0.0
	pflash = ColorRect.new()
	pflash.color = Color(1.0, 0.95, 0.84, 0.5)
	_full(pflash)
	pflash.modulate.a = 0.0
	cross = Control.new()
	_full(cross)
	cross.draw.connect(_draw_cross)
	place.print_on = _print_place
	tips.print_on = _print_tips
	strip.print_on = _print_strip
	add_child(place)
	place.fit(Vector2(18, 14), PLACE, 1.0, -0.8)
	add_child(tips)
	hp_bar = HealthBar.new(west)
	add_child(hp_bar)
	add_child(belt)
	add_child(strip)
	strip.visible = false
	parry_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parry_lbl.draw.connect(func() -> void:
		var s := Vector2(WoodType.width("PARRY!", 42.0), 42)
		WoodType.put(parry_lbl, "PARRY!", s * -0.5 + Vector2(2.5, 3.5), s, Color(0.08, 0.04, 0.03, 0.85))
		WoodType.put(parry_lbl, "PARRY!", s * -0.5, s, Sheet.BONE))
	parry_lbl.rotation = deg_to_rad(-4.0)
	add_child(parry_lbl)
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false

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


func show_overlay(title: String, msg: String, go: String) -> void:
	overlay.put_up(title, msg, go)


func hide_overlay() -> void:
	overlay.visible = false


func show_banner(text: String, small: String, t := 2.6) -> void:
	banner_big = text.to_upper()
	banner_small = small
	banner_t = t
	banner_age = 0.0
	strip.visible = text != ""
	if text == "":
		return
	var vs := get_viewport().get_visible_rect().size
	var w := maxf(WoodType.width(banner_big, 46.0), Sheet.body().get_string_size(small, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x) + 84.0
	strip.fit(Vector2((vs.x - w) * 0.5, vs.y * 0.17), Vector2(w, 112.0 if small != "" else 84.0), 1.0, -1.2)


func _print_strip(_c: Control) -> void:
	var mid := strip.size.x * 0.5
	strip.type(banner_big, mid, 20, 46.0)
	if banner_small != "":
		strip.words(banner_small, 0, 92, 17, strip.size.x, HORIZONTAL_ALIGNMENT_CENTER)


## Place name; below it a pen stroke per section (crossed when cleared) and who is left; the bounty in red.
func _print_place(_c: Control) -> void:
	var m = G.main
	if m == null or m.cleared.is_empty():
		return
	var k := maxi(0, m.section)
	var pay := "$%d" % G.bounty
	var pw := WoodType.width(pay, 21.0)
	var nm := String(Level.SECTIONS[k][0])
	var nw := minf(WoodType.width(nm, 21.0), PLACE.x - 72.0 - pw)
	WoodType.put(place.ink, nm, Vector2(28, 15), Vector2(nw, 21), Sheet.INK)
	WoodType.put(place.ink, pay, Vector2(PLACE.x - 28.0 - pw, 15), Vector2(pw, 21), Sheet.RED)
	var n := Level.SECTIONS.size()
	for i in n:
		var x := PLACE.x - 30.0 - (n - 1 - i) * 11.0
		var y := 44.0
		if m.cleared[i]:
			place.ink.draw_line(Vector2(x - 4, y + 1), Vector2(x + 4.5, y + 12), Sheet.RED, 2.4, true)
			place.ink.draw_line(Vector2(x + 4, y), Vector2(x - 4.5, y + 13), Sheet.RED, 2.0, true)
		else:
			place.ink.draw_line(Vector2(x + 1.5, y), Vector2(x - 1, y + 13), Color(Sheet.INK, 1.0 if i == k else 0.45), 3.0 if i == k else 2.0, true)
	var say := "%d outlaw%s left" % [_left, "" if _left == 1 else "s"]
	if m.cleared[k]:
		say = "The water is safe" if k == n - 1 else "Clear. Go north."
	elif not m.triggered[k]:
		say = "Go north."
	place.words(say, 28, 55, 15)


func _print_tips(_c: Control) -> void:
	tips.words("Q  parry          F  kick", 0, 25, 15, TIPS.x, HORIZONTAL_ALIGNMENT_CENTER)

func hitmark(kill: bool) -> void:
	hit_kill = kill
	hit_t = 0.3 if kill else 0.15


func parry_fx() -> void:
	parry_a = 1.0
	pflash.modulate.a = 0.55


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	var vs := get_viewport().get_visible_rect().size
	var playing := G.state != "menu" and G.player != null
	# behind a poster only the world is seen
	for c in [place, hp_bar, belt, cross]:
		c.visible = playing and not overlay.visible
	low.visible = playing
	parry_lbl.visible = playing and parry_a > 0.0
	strip.visible = playing and banner_t > 0.0 and banner_big != "" and not overlay.visible
	if not playing:
		tips.visible = false
		return
	var m = G.main
	var p := G.player
	tips.visible = not overlay.visible and not m.cleared[0]
	var tip_at := Vector2(24, vs.y - HealthBar.SIZE.y - 66.0)
	if tips.position != tip_at:
		tips.fit(tip_at, TIPS, 1.0, 1.3)
	_count_t -= real
	if _count_t <= 0.0:
		_count_t = 0.2
		var k := maxi(0, m.section)
		_left = G.cowboys().filter(func(c) -> bool: return c.sec == k and not c.dead).size() \
			+ m.pending.filter(func(s) -> bool: return s.sec == k).size()
	var now := "%d %d %d %s %s" % [m.section, G.bounty, _left, m.cleared, m.triggered]
	if now != _said:
		_said = now
		place.ink.queue_redraw()
	hp_bar.position = Vector2(20, vs.y - HealthBar.SIZE.y - 16.0)
	hp_bar.value = p.hp
	hp_bar.flow(real)
	belt.position = Vector2(vs.x - ShellBelt.SIZE.x - 20.0, vs.y - ShellBelt.SIZE.y - 16.0)
	belt.follow(p)
	if banner_t > 0.0:
		banner_t -= real
		banner_age += real
	strip.modulate.a = clampf(minf(banner_t * 3.0, banner_age * 9.0), 0.0, 1.0)
	parry_a = maxf(0.0, parry_a - real * 1.2)
	parry_lbl.modulate.a = minf(1.0, parry_a * 2.5)
	parry_lbl.position = Vector2(vs.x * 0.5, vs.y * 0.63)
	parry_lbl.scale = Vector2.ONE * (1.0 + 0.35 * maxf(0.0, parry_a - 0.85) / 0.15)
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


func _draw_cross() -> void:
	var c := cross.size / 2.0
	var p := G.player
	var g: Dictionary = Guns.LIST[p.cur]
	var rad := float(g.spread) * cross.size.y / (2.0 * tan(deg_to_rad(p.cam.fov) / 2.0)) * 1.2
	# four worn strokes where the shot will spread, with a dark edge to show on bright sand
	for pass_i in 2:
		var dark := pass_i == 0
		for q in 4:
			var a := q * PI * 0.5 + PI * 0.25
			cross.draw_arc(c, rad, a - 0.34, a + 0.34, 14, Color(0.07, 0.04, 0.03, 0.55) if dark else Color(Sheet.BONE, 0.85), 4.0 if dark else 2.0, true)
		cross.draw_circle(c, 3.0 if dark else 1.9, Color(0.07, 0.04, 0.03, 0.6) if dark else Sheet.BONE, true, -1.0, true)
	# parry cue: a ring that closes on the crosshair while an outlaw aims at you
	var e = null
	for cb in G.cowboys():
		if cb.aim_t > 0.0 and (e == null or cb.aim_t < e.aim_t):
			e = cb
	if e != null and G.state == "play":
		var now: bool = e.aim_t < Player.PARRY_WIN
		var col := Color(1.0, 0.97, 0.88) if now else Color(0.9, 0.6, 0.2)
		var r: float = (30.0 + 190.0 * e.aim_t / G.AIM) / 2.0
		cross.draw_arc(c, r, 0, TAU, 64, Color(0.07, 0.04, 0.03, 0.6), 7.5, true)
		cross.draw_arc(c, r, 0, TAU, 64, col, 5.0 if now else 3.5, true)
		cross.draw_arc(c, 15.0, 0, TAU, 32, Color(Sheet.BONE, 0.7), 2.0, true)
		var off: Vector3 = e.global_position - p.global_position
		var rx := off.x * cos(p.yaw) - off.z * sin(p.yaw)
		var fz := -off.x * sin(p.yaw) - off.z * cos(p.yaw)
		var ang := atan2(rx, fz)
		var dir := Vector2(sin(ang), -cos(ang))
		var tip := c + dir * (r + 16.0)
		var side := Vector2(-dir.y, dir.x) * 8.0
		cross.draw_colored_polygon(PackedVector2Array([tip, c + dir * (r + 4.0) + side, c + dir * (r + 4.0) - side]), col)
	if hit_t > 0.0:
		var hc := Color(0.78, 0.13, 0.08) if hit_kill else Sheet.BONE
		for d in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			cross.draw_line(c + d * 4.0, c + d * 10.0, hc, 2.6, true)
