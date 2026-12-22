extends RefCounted
## UI area tests: the F1 mod menu (god mode, flying, regenerate map).


func _menu(m) -> ModMenu:
	for c in m.get_children():
		if c is ModMenu:
			return c
	return null


func tests(t, m, p) -> void:
	if "--screens" in OS.get_cmdline_user_args():   # with --shot=: only the pictures of the screens
		return
	# E shoots (while held), Q parries, X takes the last gun
	var press := func(k: Key, down: bool) -> void:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		ev.pressed = down
		p._unhandled_input(ev)
	p.parry_t = 0.0
	p.firing = false
	press.call(KEY_E, true)
	var on: bool = p.firing and p.parry_t <= 0.0
	press.call(KEY_E, false)
	var off: bool = not p.firing
	await t.frames(60)
	press.call(KEY_Q, true)
	t.check("keys_e_shoots_q_parries", on and off and p.parry_t > 0.0, "E down=%s up=%s parry=%.2f state=%s" % [on, off, p.parry_t, G.state])
	await t.frames(60)
	_type_tests(t)
	await _click_tests(t, m)
	var mm := _menu(m)
	t.check("mod_menu_exists", mm != null)
	if mm == null:
		return
	# F1 opens it (game paused, mouse free) and closes it again (game running)
	mm.toggle()
	var opened: bool = mm.is_open() and t.get_tree().paused and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	mm.toggle()
	t.check("mod_menu_toggles", opened and not mm.is_open() and not t.get_tree().paused,
		"opened=%s now_paused=%s" % [opened, t.get_tree().paused])

	# god mode: damage does nothing; off again, it hurts
	p.reset(Vector3(11.5, 0, 66.5))
	mm.set_god(true)
	p.hurt(60.0, p.global_position)
	var hp_god: float = p.hp
	mm.set_god(false)
	p.hurt(10.0, p.global_position)
	t.check("god_mode_blocks_damage", hp_god == 100.0 and p.hp == 90.0, "with god %.0f, without %.0f" % [hp_god, p.hp])
	p.hp = 100.0

	# flying: up in the air with no keys held, you stay there; switched off, you fall
	p.reset(Vector3(11.5, 4.0, 66.5))
	mm.set_fly(true)
	await t.frames(40)
	var y_fly: float = p.global_position.y
	mm.set_fly(false)
	await t.frames(50)
	t.check("flying_hovers", y_fly > 3.9 and p.global_position.y < 1.0, "flying y=%.2f, after y=%.2f" % [y_fly, p.global_position.y])

	# regenerate: a different canyon, and main uses the seed it picked
	var s := ModMenu.pick_new_seed()
	ModMenu.next_seed = s
	var used: int = m._pick_seed()
	t.check("regenerate_new_seed", s != G.level.map_seed and used == s and ModMenu.next_seed == 0, "new %d, current %d" % [s, G.level.map_seed])
	ModMenu.god = false
	ModMenu.fly = false

	# the screen edges flash red at 10% health or under, and only then
	p.reset(Vector3(11.5, 0, 66.5))
	mm.set_god(true)
	var alphas := {}
	for hp: float in [100.0, 11.0, 10.0, 4.0]:
		p.hp = hp
		var lo := 9.0
		var hi := 0.0
		var until := Time.get_ticks_msec() + 750   # real time, longer than one flash
		while Time.get_ticks_msec() < until:
			await t.frames(1)
			lo = minf(lo, G.hud.low.modulate.a)
			hi = maxf(hi, G.hud.low.modulate.a)
		alphas[hp] = [lo, hi]
	p.hp = 100.0
	await t.frames(2)
	# the health bar follows the health, whatever the speed of time
	p.hp = 40.0
	var until2 := Time.get_ticks_msec() + 1200
	while Time.get_ticks_msec() < until2:
		await t.get_tree().process_frame
	var at40: float = G.hud.hp_bar.mat.get_shader_parameter("fill")
	p.hp = 100.0
	t.check("health_bar_follows", absf(at40 - 0.4) < 0.01, "at 40 health it shows %.3f" % at40)
	mm.set_god(false)
	t.check("red_edges_at_low_health", alphas[100.0][1] == 0.0 and alphas[11.0][1] == 0.0 and alphas[10.0][0] < 0.35
		and alphas[10.0][1] > 0.85 and alphas[4.0][1] > 0.85 and G.hud.low.modulate.a == 0.0, "low, high per health: %s" % [alphas])


func _type_tests(t) -> void:
	# every name shown in poster type can be set in it, and comes out as a real picture
	var miss := []
	for s in Level.SECTIONS:
		if not WoodType.has(s[0]):
			miss.append(s[0])
	for g in Guns.LIST:
		if not WoodType.has(g.name):
			miss.append(g.name)
	var img: Image = WoodType.tex("BREAK 0123456789", Vector2(400, 40)).get_image()
	var solid := 0
	for x in img.get_width():
		solid += int(img.get_pixel(x, img.get_height() / 2).a > 0.5)
	t.check("poster_type", miss.is_empty() and solid > 100 and solid < img.get_width() - 60, "missing %s, inked %d of %d" % [miss, solid, img.get_width()])


## A click on the paper carries on; a click on a graphics choice only makes that choice.
func _click_tests(t, m) -> void:
	var click := func(c: Control) -> void:
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = c.get_global_transform_with_canvas() * (c.size * 0.5)
			e.global_position = e.position
			t.get_viewport().push_input(e, true)
	if DisplayServer.get_name() == "headless":   # its window is 64 pixels wide
		t.get_window().size = Vector2i(1280, 720)
	m.pause()
	for i in 3:
		await t.get_tree().process_frame
	var ov: Posters = G.hud.overlay
	click.call(ov.picker.btns[Gfx.mode])
	var stays: bool = G.state == "paused" and ov.visible
	var pressed := [0]
	ov.picker.btns[Gfx.mode].pressed.connect(func() -> void: pressed[0] += 1, CONNECT_ONE_SHOT)
	click.call(ov.picker.btns[Gfx.mode])
	click.call(ov.keys)
	t.check("poster_clicks", stays and pressed[0] == 1 and G.state == "play" and not ov.visible, "stays=%s pressed=%d then %s" % [stays, pressed[0], G.state])
	m.resume()


func shots(t, m, p, path: String) -> void:
	# every screen, in the states that show it
	p.reset(Vector3(11.5, 0, 66.5))
	G.bounty = 340
	G.kills = 11
	for s: Array in [["title", "menu", "BREAK BARREL", "Outlaws hold the road to the town's last water tower. Clear them out, all the way north.", "CLICK TO START"],
			["paused", "paused", "PAUSED", "You stopped in Main Street.", "CLICK TO GO ON"], ["dead", "over", "SIX FEET UNDER", "Shot dead in Main Street.", "CLICK TO TRY AGAIN"],
			["won", "won", "THE WATER IS SAFE", "The town can drink again. Collect your pay.", "CLICK FOR A NEW CANYON"]]:
		t.get_tree().paused = true
		G.state = s[1]
		G.hud.show_overlay(s[2], s[3], s[4])
		await t._snap(path, "ui_" + s[0], func(): pass, 5)
	G.state = "play"
	t.get_tree().paused = false
	G.hud.hide_overlay()
	p.select(4)
	G.hud.show_banner("MAIN STREET", "6 outlaws", 9.0)
	await t.get_tree().create_timer(0.7).timeout
	await t._snap(path, "ui_banner", func(): pass, 2)
	G.hud.show_banner("", "", 0.0)
	p.select(0)
	p.guns[0].ammo = 3
	await t.get_tree().create_timer(0.6).timeout
	await t._snap(path, "ui_play", func(): G.hud.parry_a = 0.8, 1)
	if "--screens" in OS.get_cmdline_user_args():
		var menu := _menu(m)
		menu.set_god(true)
		await t._snap(path, "ui_mod", func(): menu.toggle(), 5)
		menu.toggle()
		await t._snap(path, "ui_badge", func(): pass, 2)
		# the first section as you meet it: who is left, the tips, the ring closing
		for k in Level.SECTIONS.size():
			m.triggered[k] = k == 0
			m.cleared[k] = false
		m.section = 0
		var c: Cowboy = m.spawn_cowboy("bandit" if Cowboy.TYPES.has("bandit") else Cowboy.TYPES.keys()[0], p.global_position + Vector3(2.0, 0, -9.0), 0, true)
		c.cd = 99.0
		await t.get_tree().create_timer(0.8).timeout
		if is_instance_valid(c):
			c.aim_t = 0.45
		await t._snap(path, "ui_fight", func(): pass, 1)
		menu.set_god(false)
		return
	var mm := _menu(m)
	mm.set_god(true)
	await t.frames(3)
	await t._snap(path, "mod_menu", func(): mm.toggle(), 3)
	mm.toggle()
	mm.set_god(false)
	# no vignette at full health; red edges at their brightest at 10% health
	p.reset(Vector3(11.5, 0, 66.5))
	p.hp = 100.0
	await t._snap(path, "edges_full_health", func(): pass, 3)
	await t._snap(path, "edges_low_health", func(): p.hp = 10.0, 2)
	p.hp = 100.0
	# the health bar close up: full, half, low, empty
	for hp: float in [100.0, 55.0, 12.0, 0.0]:
		p.hp = hp
		await t.get_tree().process_frame
		G.hud.hp_bar.shown = hp
		await t._snap(path, "health_%d" % int(hp), func(): pass, 2)
	p.hp = 100.0
