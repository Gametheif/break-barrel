extends RefCounted
## Graphics modes (scripts/gfx.gd). The speed test needs a window, a canyon and nothing else running:
##   GODOT --path . --rendering-method gl_compatibility --rendering-driver opengl3 -- --autotest --area=graphics --seed=6 --gfx=2 --bench
## (leave the two --rendering options out for --gfx=0)

func tests(t, m, p) -> void:
	if "--fsr-pics" in OS.get_cmdline_user_args() or "--boom" in OS.get_cmdline_user_args():
		return
	if "--bench" in OS.get_cmdline_user_args():
		await _bench(t, m, p)
		return
	var was := Gfx.mode
	var sh: Shader = G.mat.shader
	var seen := []
	for k in [Gfx.HIGH, Gfx.LOW, Gfx.ULTRA, Gfx.HIGH]:
		_mode(k)
		await t.frames(3)
		seen.append([m.sun.shadow_enabled, m.env.ssao_enabled, G.dust.n, Gfx.shards, sh.code == Gfx.full_code, t.get_viewport().msaa_3d])
	t.check("graphics_modes_differ", seen[0][0] and seen[1][0] and not seen[2][0] and seen[0][1] and not seen[1][1]
		and seen[0][2] > seen[1][2] and seen[1][2] > seen[2][2] and seen[2][3] < seen[1][3] and not seen[2][4], str(seen))
	t.check("graphics_back_to_high", seen[3] == seen[0] and seen[0][4], str(seen[3]))
	# a fight in the lowest mode: everything still works with the small limits
	_mode(Gfx.ULTRA)
	for k in 200:
		Fx.splat(p.global_position + Vector3(0, 0, -2), Vector3.UP, 0.3)
	Fx.blood(p.global_position + Vector3(0, 1, -2), Vector3.FORWARD, 60, 5.0)
	G.explode(p.global_position + Vector3(0, 0.5, -14))
	await t.frames(30)
	t.check("graphics_ultra_limits", Fx.splats.size() <= Gfx.stains and Liquid.sim().P.size() <= Gfx.drops, "stains %d drops %d" % [Fx.splats.size(), Liquid.sim().P.size()])
	t.check("graphics_ultra_halved", is_equal_approx(Gfx.fx, 0.175) and Gfx.shards == 25 and Gfx.pieces == 7 and G.dust.n == 175 and Gfx.drops == 250)
	# the lamp oil gun soaks as much ground, with as much fuel, from half the drops
	var oil := []
	for k in [Gfx.HIGH, Gfx.ULTRA]:
		_mode(k)
		var got := [0.0, 0.0]
		for turn in 3:
			Liquid.sim().clear()
			Fire.sim().cells.clear()
			p.reset(Vector3(11.5, 0, 66.5))
			Liquid.spray(p.global_position + Vector3(0, 1.4, -0.6), Vector3(0, -0.1, -1).normalized(), 520, 32.0, 13.0, 1.1, 1)
			await t.frames(90)
			for c in Fire.sim().cells.values():
				got[0] += float(c.fuel)
				got[1] += 1.0
		oil.append(got)
	Liquid.sim().clear()
	Fire.sim().cells.clear()
	t.check("graphics_oil_same", absf(oil[1][0] / oil[0][0] - 1.0) < 0.25 and oil[1][1] / oil[0][1] > 0.65, "High fuel, cells %s, Ultra low %s" % [oil[0], oil[1]])
	_mode(was)
	# the renderer for the next start: only our own line of override.cfg comes and goes
	var path := "user://override_test.cfg"
	var c := ConfigFile.new()
	c.set_value("display", "window/size/mode", 3)
	c.save(path)
	Gfx._write_renderer(Gfx.ULTRA, path)
	c = ConfigFile.new()
	c.load(path)
	var on: bool = c.get_value("rendering", "renderer/rendering_method", "") == Gfx.LIGHT_RENDERER
	Gfx._write_renderer(Gfx.HIGH, path)
	c = ConfigFile.new()
	c.load(path)
	t.check("graphics_renderer_choice", on and not c.has_section("rendering") and c.get_value("display", "window/size/mode", 0) == 3)
	DirAccess.remove_absolute(path)
	# FSR draws fewer lines; in the light renderer through a viewport of our own, which goes away again
	var root: Window = t.get_tree().root
	var fsr_was := Gfx.fsr
	var shares := []
	var own := []
	for k in [Gfx.FSR_OFF, Gfx.FSR_QUALITY, Gfx.FSR_FAST, Gfx.FSR_OFF]:
		Gfx.fsr = k
		Gfx._scale()
		await t.frames(2)
		shares.append(snappedf(root.scaling_3d_scale, 0.01))
		own.append(is_instance_valid(Gfx.upscaler) and root.disable_3d and Gfx.upscaler.view.size.y < root.size.y)
	Gfx.fsr = fsr_was
	Gfx._scale()
	var ours: bool = Gfx.is_light() and DisplayServer.get_name() != "headless"
	t.check("graphics_fsr", (DisplayServer.get_name() == "headless" or (shares[1] < shares[0] and shares[2] < shares[1])) and shares[3] == shares[0]
		and own == [false, ours, ours, false] and not root.disable_3d, "share of lines %s, own upscaler %s" % [shares, own])
	var pickers: Array = t.get_tree().get_nodes_in_group("gfx_pickers")
	t.check("graphics_buttons", pickers.size() == 2 and pickers.all(func(x) -> bool: return x.btns.size() == 3 and x.fsr_btns.size() == 3 and (x.btns + x.fsr_btns).all(func(b) -> bool: return b.text != "")), "on the title/pause screen and in the F1 menu")


## The same view with each FSR choice; --fsr-pics takes only these.
func _fsr_shots(t, m, p, path: String) -> void:
	var lv: Level = G.level
	ModMenu.god = true
	m.set_process(false)
	var z: float = lv.mh * 0.72
	p.reset(lv.on_ground(Vector3(lv.path_x(z), 0, z)))
	var c = m.spawn_cowboy("gunslinger", lv.on_ground(Vector3(lv.path_x(z - 5.5), 0, z - 5.5)), 0, true)
	c.cd = 99.0
	await t.frames(40)
	t.get_tree().paused = true
	G.state = "play"
	for k in 3:
		Gfx.fsr = k
		Gfx._scale()
		await t._snap(path, "fsr%d" % k, func(): pass, 6)
	t.get_tree().paused = false
	ModMenu.god = false


func shots(t, m, p, path: String) -> void:
	if "--boom" in OS.get_cmdline_user_args():      # an explosion, blood and broken glass
		p.reset(Vector3(11.5, 0, 66.5))
		ModMenu.god = true
		await t.frames(30)
		G.explode(p.global_position + Vector3(0.5, 0.5, -7))
		Fx.blood(p.global_position + Vector3(-1.2, 1.3, -4), Vector3(0.6, 0.4, -0.2), 40, 5.0)
		await t.frames(7)
		await t._snap(path, "boom", func(): pass, 1)
		await t.frames(25)
		await t._snap(path, "boom_late", func(): pass, 1)
		return
	if "--fsr-pics" in OS.get_cmdline_user_args():
		await _fsr_shots(t, m, p, path)
		return
	var lv: Level = G.level
	ModMenu.god = true
	var z: float = lv.mh * 0.72
	p.reset(lv.on_ground(Vector3(lv.path_x(z), 0, z)))
	var c = m.spawn_cowboy("gunslinger", lv.on_ground(Vector3(lv.path_x(z - 5.5), 0, z - 5.5)), 0, true)
	c.cd = 99.0
	await t.frames(20)
	p.pitch = -0.12
	Fx.blood(c.center(), Vector3(0.3, 0.2, -1), 30, 5.0)
	for k in 5:
		Fx.splat(p.global_position + Vector3(-1.2 + k * 0.4, 0, -2.6), Vector3.UP, 0.7, Vector3.FORWARD)
	await t.frames(50)
	await t._snap(path, "gfx_road", func(): pass, 4)
	G.explode(p.global_position + Vector3(1.5, 0.5, -8))
	await t.frames(3)
	await t._snap(path, "gfx_boom", func(): pass, 1)
	var h: Dictionary = lv.houses[0]
	var dc: Vector2i = h.door[0]
	p.reset(Vector3(dc.x + 0.5, lv.cell_y(dc), dc.y + 0.5))
	await t.frames(10)
	await t._snap(path, "gfx_house", func(): pass, 4)
	G.hud.show_overlay("PAUSED", "You stopped in Main Street.", "CLICK TO GO ON")
	await t._snap(path, "gfx_menu", func(): pass, 4)
	G.hud.hide_overlay()
	ModMenu.god = false


func _mode(k: int) -> void:
	Gfx.mode = k
	Gfx._limits()
	Gfx.apply()


func _bench(t, m, p) -> void:
	var lv: Level = G.level
	ModMenu.god = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	m.set_process(false)
	while Sfx.ambience and not Sfx.ambience.ready_all() and Time.get_ticks_msec() < 60000:   # (its render keeps a core or more busy)
		await t.get_tree().process_frame
	print("BENCH ambience ready %s, %.0f s after launch" % [Sfx.ambience.ready_all(), Time.get_ticks_msec() / 1000.0])
	var sweep: String = t._arg("--sweep=")   # --sweep=1,0.5: the same again with the 3D picture drawn at these shares of the window
	if sweep == "":
		await _course(t, m, p)
	for s in sweep.split(",", false):
		if s.begins_with("fsr"):      # fsr0, fsr1, fsr2: off, Quality, Performance
			Gfx.fsr = s.to_int()
			Gfx._scale()
		else:
			t.get_viewport().scaling_3d_scale = s.to_float()
		print("BENCH 3D picture at %s" % s)
		await _course(t, m, p)
	ModMenu.god = false


func _course(t, m, p) -> void:
	var lv: Level = G.level
	var rid: RID = (Gfx.upscaler.view if is_instance_valid(Gfx.upscaler) else t.get_viewport()).get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var calm := []
	for f in [0.9, 0.7, 0.5, 0.3]:   # standing about, two outlaws in sight
		var z: float = lv.mh * f
		p.reset(lv.on_ground(Vector3(lv.path_x(z), 0, z)))
		for k in 2:
			m.spawn_cowboy("gunslinger", lv.on_ground(Vector3(lv.path_x(z - 7.0 - k), 0, z - 7.0 - k)), 0, false)
		await _times(t, 0.6)
		calm.append_array(await _times(t, 2.0))
		t._clear(m)
	var z: float = lv.mh * 0.6       # a fight: eight outlaws, blasts, blood, broken windows
	p.reset(lv.on_ground(Vector3(lv.path_x(z), 0, z)))
	for k in 8:
		m.spawn_cowboy("gunslinger", lv.on_ground(Vector3(lv.path_x(z - 6.0 - k), 0, z - 6.0 - k)), 0, false)
	await _times(t, 1.0)
	var fight := []
	for k in 6:
		var at := lv.on_ground(Vector3(lv.path_x(z - 6.0 - k), 0, z - 6.0 - k)) + Vector3.UP * 0.6
		Fx.blood(at, Vector3.UP, 40, 6.0)
		G.explode(at)
		fight.append_array(await _times(t, 1.0))
	print("BENCH %s, %s: calm %s | fight %s | video memory %d MB" % [Gfx.NAMES[Gfx.mode], RenderingServer.get_current_rendering_method(), _say(calm), _say(fight), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576])
	print("BENCH last frame: drawing %.1f ms on the graphics chip, %.1f ms preparing it" % [RenderingServer.viewport_get_measured_render_time_gpu(rid), RenderingServer.viewport_get_measured_render_time_cpu(rid)])
	t._clear(m)


## Frame times (ms) over some seconds.
func _times(t, secs: float) -> Array:
	var out := []
	var t0 := Time.get_ticks_usec()
	var last := t0
	while Time.get_ticks_usec() - t0 < secs * 1e6:
		await t.get_tree().process_frame
		var now := Time.get_ticks_usec()
		out.append((now - last) / 1000.0)
		last = now
	return out


func _say(ms: Array) -> String:
	var sum := 0.0
	for x: float in ms:
		sum += x
	ms.sort()
	return "%.0f fps (slowest 5%%: %.0f fps)" % [1000.0 * ms.size() / sum, 1000.0 / ms[int(ms.size() * 0.95)]]