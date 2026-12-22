extends Node3D
## Builds the whole game in code and runs the flow: menu → five sections → win.
## Each section is a checkpoint; dying restarts the current section.

const TUMBLEWEEDS := 10

var section := -1
var triggered := []
var cleared := []
var cp_bounty := 0
var pending := []      # outlaws about to appear: {"t", "type", "pos", "sec", "roof", "swirl"}
var win_t := 0.0
var env: Environment            # (Gfx turns their costly parts on and off)
var sun: DirectionalLight3D


func _ready() -> void:
	if "--gentest" in OS.get_cmdline_user_args():   # generator checks only, see tests/gentest.gd
		set_process(false)
		add_child(load("res://tests/gentest.gd").new())
		return
	G.main = self
	Gfx.start()
	Fx.splats.clear()    # static: would otherwise still list the stains the last scene freed
	G.state = "menu"
	G.bounty = 0
	G.kills = 0
	G.slowmo = 0.0
	Engine.time_scale = 1.0
	for s in Level.SECTIONS:
		triggered.append(false)
		cleared.append(false)
	var sh := load("res://shaders/world.gdshader")
	G.mat = ShaderMaterial.new()
	G.mat.shader = sh
	G.level_mat = G.mat.duplicate()
	G.level_mat.set_shader_parameter("details", true)
	G.vm_mat = G.mat.duplicate()
	G.vm_mat.set_shader_parameter("pat", 14.0)
	G.vm_mat.set_shader_parameter("viewmodel", true)
	_environment()
	G.level = Level.new()
	G.level.map_seed = _pick_seed()
	add_child(G.level)
	G.level.build()
	G.dust = Dust.new()
	add_child(G.dust)
	G.dust.setup()
	G.player = Player.new()
	add_child(G.player)
	G.player.reset(G.level.spawn)
	Fx.prewarm(G.player.cam.global_position + Vector3(0, 0, -2))
	Flay.prewarm(G.player.cam.global_position + Vector3(0, 0, -2))
	Cowboy.warm_voices()   # load the recordings now, not when the first enemy appears
	for i in TUMBLEWEEDS:
		var t := Tumbleweed.new()
		t.position = G.level.random_floor_near(G.level.spawn.z - 10.0, 14.0) + Vector3.UP * 0.5
		add_child(t)
	G.hud = Hud.new()
	add_child(G.hud)
	G.hud.show_overlay("BREAK BARREL", "Outlaws hold the canyon road to the town's last water tower. Fight your way north through five sections.%s" % ("" if G.level.map_seed == 0 else "\n\nCanyon #%d" % G.level.map_seed), "CLICK TO DRAW")
	add_child(ModMenu.new())   # F1
	Gfx.apply()
	if ModMenu.autostart:   # "Regenerate map" from the mod menu: straight into the new canyon
		ModMenu.autostart = false
		start_game.call_deferred()
	if "--autotest" in OS.get_cmdline_user_args():
		add_child(load("res://tests/autotest.gd").new())


func _environment() -> void:
	env = Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	var soft := FastNoiseLite.new()
	soft.seed = 3
	soft.frequency = 0.012
	soft.fractal_octaves = 4
	var puffs := soft.get_seamless_image(256, 256)
	puffs.generate_mipmaps()
	sm.set_shader_parameter("clouds", ImageTexture.create_from_image(puffs))
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.25        # gentle: only really hot things glow
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.4
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.95, 0.68, 0.48)
	env.fog_density = 0.012
	env.fog_aerial_perspective = 0.4
	env.fog_sky_affect = 0.2
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	var to_sun := Vector3(0.55, 0.62, -0.56).normalized()
	sun.transform = Transform3D(Basis.looking_at(-to_sun, Vector3.UP), Vector3.ZERO)
	sun.light_color = Color(1.0, 0.82, 0.6)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)


## --seed=N plays canyon N (0 = the hand-made classic map). The smoke test uses the classic map
## unless a seed is given. Otherwise every run (and every "ride again") is a new canyon.
func _pick_seed() -> int:
	if ModMenu.next_seed != 0:   # chosen by the mod menu's "Regenerate map"
		var s := ModMenu.next_seed
		ModMenu.next_seed = 0
		return s
	if Gfx.resume_seed != 0:     # the game restarted to change its graphics mode: the same canyon
		var s := Gfx.resume_seed
		Gfx.resume_seed = 0
		return s
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			return a.substr(7).to_int()
	if "--autotest" in OS.get_cmdline_user_args():
		return 0
	return randi_range(1, 999999)


# ---------------------------------------------------------------- flow

func start_game() -> void:
	G.player.reset(G.level.spawn)
	resume()


func resume() -> void:
	G.state = "play"
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	G.hud.hide_overlay()


func pause() -> void:
	G.state = "paused"
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	G.hud.show_overlay("PAUSED", "Take a breath, partner.", "CLICK TO RESUME")


func overlay_click() -> void:
	match G.state:
		"menu": start_game()
		"paused": resume()
		"over":
			respawn()
			resume()
		"won":
			get_tree().paused = false
			get_tree().reload_current_scene()


func on_death() -> void:
	G.state = "over"
	Sfx.play("player_death")
	get_tree().paused = true
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	G.hud.show_overlay("SIX FEET UNDER", "Gunned down in %s." % Level.SECTIONS[maxi(0, section)][0], "CLICK TO RETRY FROM CHECKPOINT")


## Back to the start of the current section with the bounty you had when you entered it.
func respawn() -> void:
	var k := maxi(0, section)
	for c in get_tree().get_nodes_in_group("cowboys"):
		if c.rag:
			c.rag.queue_free()
		c.queue_free()
	pending.clear()
	for i in range(k, Level.SECTIONS.size()):
		triggered[i] = false
		cleared[i] = false
	section = k - 1
	G.bounty = cp_bounty
	G.player.reset(G.level.checkpoint(k))


func spawn_cowboy(type: String, pos: Vector3, sec: int, roof: bool) -> Cowboy:
	var ep := "res://scripts/enemy_%s.gd" % type   # feature enemies (features.gd) have their own script
	var c: Cowboy = load(ep).new() if ResourceLoader.exists(ep) else Cowboy.new()
	c.setup(type, sec, roof)
	c.position = pos
	add_child(c)
	return c


func _process(delta: float) -> void:
	if G.state == "menu":   # slow fly-through behind the title screen
		var t := G.time
		var z := G.level.spawn.z - 3.0 - fmod(t * 0.6, 20.0)
		var gz := lerpf(G.player.global_position.y, G.level.ground_at(G.level.path_x(z), z), minf(1.0, delta * 1.5))   # (glides over the hills)
		G.player.global_position = Vector3(G.level.path_x(z), gz, z)
		G.player.cam.rotation = Vector3(0.02, sin(t * 0.07) * 0.5, 0)
		return
	if G.state != "play":
		return
	_sections()
	for i in range(pending.size() - 1, -1, -1):
		var s: Dictionary = pending[i]
		s.t -= delta
		if s.t < 1.0 and not s.swirl:
			s.swirl = true
			Fx.swirl(s.pos)
		if s.t <= 0.0:
			spawn_cowboy(s.type, s.pos, s.sec, s.roof)
			G.dust.push(s.pos, 1.8, 4.0, 3.0)
			Sfx.play("spawn")
			pending.remove_at(i)
	if win_t > 0.0:
		win_t -= delta
		if win_t <= 0.0:
			G.state = "won"
			get_tree().paused = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			G.hud.show_overlay("THE WATER IS SAFE", "You cleared the canyon: %d outlaws down, $%d in bounties." % [G.kills, G.bounty], "CLICK TO RIDE AGAIN")


func _sections() -> void:
	var pz := G.player.global_position.z
	for k in Level.SECTIONS.size():
		if triggered[k] or pz >= Level.SECTIONS[k][1]:
			continue
		triggered[k] = true
		if k > section:
			section = k
			cp_bounty = G.bounty
		var n := 0
		for m in G.level.markers:
			if m.sec == k:
				pending.append({"t": 0.8 + n * 0.35, "type": m.type, "pos": m.pos, "sec": k, "roof": m.roof, "swirl": false})
				n += 1
		var tip := " · Q as the ring closes to parry · F to kick" if k == 0 else ""
		G.hud.show_banner(String(Level.SECTIONS[k][0]).to_upper(), "%d outlaws%s" % [n, tip], 4.5 if k == 0 else 2.6)
		Sfx.play("wave")
	for k in Level.SECTIONS.size():
		if not triggered[k] or cleared[k]:
			continue
		if G.cowboys().any(func(c): return c.sec == k) or pending.any(func(s): return s.sec == k):
			continue
		cleared[k] = true
		Sfx.play("clear")
		if k == Level.SECTIONS.size() - 1:
			G.hud.show_banner("THE WATER IS SAFE", "the tower is yours, partner", 4.0)
			win_t = 3.5
		else:
			G.hud.show_banner(String(Level.SECTIONS[k][0]).to_upper() + " CLEARED", "push north", 2.4)
