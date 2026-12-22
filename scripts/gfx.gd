class_name Gfx
## Graphics modes (title and pause screen, F1 menu): how much the game asks of the computer.
##   HIGH   everything, Godot's Forward+ renderer
##   LOW    the light "Compatibility" (OpenGL) renderer: shadows, lamps and wood grain stay, the costly extras go
##   ULTRA  for very old laptops: flat colours, no shadows or lamps, a sixth of the particles, 480 lines
## Measured on a GeForce 930MX at 1280x720 (tests/areas/graphics.gd, --bench): see docs/PROJECT_NOTES.md.
##
## The choice is kept in user://graphics.cfg. A renderer can only be picked when the program starts, so going to or
## from HIGH restarts the game: the renderer is written to override.cfg next to project.godot (Godot reads it at
## startup; not in git), and the new run opens on the same canyon.
##
## Tests always run in HIGH's settings, whatever the player chose; `--gfx=0|1|2` picks another. (For its renderer too:
## GODOT --rendering-method gl_compatibility --rendering-driver opengl3 ...)

enum {HIGH, LOW, ULTRA}
const NAMES := ["High", "Low", "Ultra low"]
enum {FSR_OFF, FSR_QUALITY, FSR_FAST}
const FSR_NAMES := ["Off", "Quality", "Performance"]
const FSR_SHARE := [1.0, 0.667, 0.5]      # lines drawn, of the window's
const FILE := "user://graphics.cfg"
const LIGHT_RENDERER := "gl_compatibility"

static var mode := HIGH
static var fsr := FSR_QUALITY     # draw the 3D picture smaller, then enlarge and sharpen it
static var upscaler: Fsr          # in the light renderer only
static var started := false
static var resume_seed := 0      # after a restart: the canyon you were in

# what other scripts ask for (set by _limits)
static var fx := 1.0             # share of particles and blood drops
static var steady := 1.0         # the same for flames, smoke, jets and lamp oil, which fall apart if thinned as far as the rest
static var drops := 2500         # liquid drops in flight
static var shards := 260         # glass shards at once
static var pieces := 60          # new glass shards per frame
static var stains := 1000        # blood stains kept
static var wet := 500            # oil stains kept
static var holes := 400          # bullet holes kept
static var fire_lights := 6
static var muscled := 8          # ragdolls using their muscles at once (the rest just drop)
static var waves := true         # the bent-air rings are drawn

static var full_code := ""       # world.gdshader as written


## Which mode this run is in. Called by whoever needs it first (the ambience, before main); once per launch.
static func start() -> void:
	if started:
		return
	started = true
	mode = HIGH
	fsr = FSR_OFF if testing() else FSR_QUALITY
	resume_seed = 0
	var args := OS.get_cmdline_user_args()
	if not testing():
		var c := ConfigFile.new()
		if c.load(FILE) == OK:
			mode = clampi(int(c.get_value("graphics", "mode", HIGH)), HIGH, ULTRA)
			fsr = clampi(int(c.get_value("graphics", "fsr", FSR_QUALITY)), FSR_OFF, FSR_FAST)
			resume_seed = int(c.get_value("graphics", "resume_seed", 0))
			if resume_seed != 0:   # (only for this one start)
				c.set_value("graphics", "resume_seed", 0)
				c.save(FILE)
	for a in args:
		if a.begins_with("--gfx="):
			mode = clampi(a.substr(6).to_int(), HIGH, ULTRA)
		if a.begins_with("--fsr="):
			fsr = clampi(a.substr(6).to_int(), FSR_OFF, FSR_FAST)
	_limits()


static func testing() -> bool:
	var args := OS.get_cmdline_user_args()
	return "--autotest" in args or "--gentest" in args


static func is_light() -> bool:
	return RenderingServer.get_current_rendering_method() == LIGHT_RENDERER


## Would this mode need the other renderer, so a restart?
static func needs_restart(m: int) -> bool:
	return (m != HIGH) != is_light() and DisplayServer.get_name() != "headless"


static func choose(m: int) -> void:
	var again := needs_restart(m)
	mode = m
	_save(G.level.map_seed if again and G.level else 0)
	_limits()
	if again:
		_write_renderer(m)
		_restart(m)
	else:
		apply()


static func choose_fsr(k: int) -> void:
	fsr = k
	_save(0)
	_scale()


static func _save(resume: int) -> void:
	var c := ConfigFile.new()
	c.set_value("graphics", "mode", mode)
	c.set_value("graphics", "fsr", fsr)
	c.set_value("graphics", "resume_seed", resume)
	c.save(FILE)


# ------------------------------------------------------------------------------------- the settings

static func _limits() -> void:
	var u := mode == ULTRA
	fx = 0.175 if u else 1.0
	steady = 0.5 if u else 1.0
	drops = 250 if u else 2500
	shards = 25 if u else 260
	pieces = 7 if u else 60
	stains = 120 if u else (400 if mode == LOW else 1000)
	wet = 100 if u else 500
	holes = 100 if u else (250 if mode == LOW else 400)
	fire_lights = 1 if u else 6
	muscled = 3 if u else (5 if mode == LOW else 8)
	waves = not u
	Engine.max_physics_steps_per_frame = 3 if u else 8   # too slow a computer: slow motion, not a slideshow


## Everything that can change while the game runs.
static func apply() -> void:
	var m = G.main
	var light := is_light()
	var env: Environment = m.env
	env.ssao_enabled = mode == HIGH
	env.glow_enabled = mode == HIGH
	env.tonemap_exposure = 0.95 if light else 1.1       # (the light renderer comes out brighter)
	var sun: DirectionalLight3D = m.sun
	sun.light_energy = 1.2 if light else 1.5
	sun.shadow_enabled = mode != ULTRA
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if mode == HIGH else DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 60.0 if mode == HIGH else 32.0
	RenderingServer.directional_shadow_atlas_set_size(4096 if mode == HIGH else 2048, true)
	var vp: Viewport = m.get_viewport()
	vp.msaa_3d = Viewport.MSAA_4X if mode == HIGH else Viewport.MSAA_DISABLED
	if not vp.size_changed.is_connected(_scale):
		vp.size_changed.connect(_scale)
	_scale()
	_shader()
	for l: OmniLight3D in G.level.find_children("*", "OmniLight3D", true, false):
		if not l.has_meta("fade"):
			l.set_meta("fade", [l.distance_fade_enabled, l.distance_fade_begin, l.distance_fade_length])
		var was: Array = l.get_meta("fade")
		l.visible = mode != ULTRA
		l.distance_fade_enabled = was[0] or mode != HIGH
		l.distance_fade_begin = was[1] if mode == HIGH else 16.0
		l.distance_fade_length = was[2] if mode == HIGH else 4.0
	G.dust.set_count(Dust.N if mode == HIGH else (1400 if mode == LOW else 175))
	for p: CPUParticles3D in G.level.find_children("*", "CPUParticles3D", true, false):   # campfire, chimney and engine smoke
		if not p.has_meta("full"):
			p.set_meta("full", p.amount)
		var n := ceili(int(p.get_meta("full")) * steady)
		if p.amount != n:
			p.amount = n
	(G.level.get_node("Grass") as Grass).set_detail([1.0, 0.7, 0.35][mode], [Grass.FAR, 30.0, 18.0][mode], mode == HIGH)


## Fewer pixels: how large the 3D picture is drawn. Without FSR it is simply stretched (ULTRA 480 lines, LOW 900 at most);
## with it, it is drawn smaller still, then enlarged and sharpened. The text on top always stays sharp.
static func _scale() -> void:
	var win := G.main.get_tree().root as Window
	var h := maxf(1.0, win.size.y)
	var share := 1.0 if mode == HIGH else minf(1.0, (480.0 if mode == ULTRA else 900.0) / h)
	var on := fsr != FSR_OFF
	if on:
		share = clampf(minf(share, FSR_SHARE[fsr]), minf(1.0, 360.0 / h), 1.0)
	var own := on and is_light() and share < 1.0 and DisplayServer.get_name() != "headless"
	if own and not is_instance_valid(upscaler):
		upscaler = Fsr.new()
		G.main.add_child(upscaler)
	elif not own and is_instance_valid(upscaler):
		upscaler.free()
	if own:
		upscaler.fit(win.size, share)
	win.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if on and not is_light() else Viewport.SCALING_3D_MODE_BILINEAR
	win.fsr_sharpness = 0.2
	win.scaling_3d_scale = clampf(share, 0.25, 1.0)

## ULTRA draws every box in its plain colour, lit per corner, without the wood grain, planks and rock layers.
static func _shader() -> void:
	var sh: Shader = G.mat.shader
	if full_code == "":
		full_code = sh.code
	var code := full_code
	if mode == ULTRA:
		code = full_code.substr(0, full_code.find("void fragment()")).replace("render_mode diffuse_burley, specular_schlick_ggx;",
			"render_mode diffuse_lambert, specular_disabled, vertex_lighting;") + """void fragment() {
	vec3 base = lin(COLOR.rgb) * 0.9;
	ALBEDO = mix(base, tint.rgb, tint.a);
	EMISSION = base * glow + tint.rgb * tint.a * 0.5;
	ROUGHNESS = 0.9;
}
"""
	if sh.code != code:
		sh.code = code


# ------------------------------------------------------------------------------------- restarting

static func _folder() -> String:
	return OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://").trim_suffix("/")


## Which renderer the next start uses. Only our own line in override.cfg is touched.
static func _write_renderer(m: int, path := _folder() + "/override.cfg") -> void:
	var c := ConfigFile.new()
	c.load(path)
	if m == HIGH:
		if c.has_section_key("rendering", "renderer/rendering_method"):
			c.erase_section_key("rendering", "renderer/rendering_method")
	else:
		c.set_value("rendering", "renderer/rendering_method", LIGHT_RENDERER)
	if c.get_sections().is_empty():
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	elif c.save(path) != OK:
		push_warning("Could not write %s: this mode keeps the old renderer" % path)


static func _restart(m: int) -> void:
	var args := PackedStringArray()
	if not OS.has_feature("template"):
		args.append_array(["--path", _folder()])
	args.append_array(["--rendering-method", "forward_plus" if m == HIGH else LIGHT_RENDERER])
	OS.set_restart_on_exit(true, args)
	G.main.get_tree().quit()


# ------------------------------------------------------------------------------------- the buttons

## "Graphics  High  Low  Ultra low", the chosen one ringed in pen. It sits on paper (Sheet), on the title and pause
## posters and in the F1 menu.
class Picker extends VBoxContainer:
	var btns: Array[Button] = []
	var fsr_btns: Array[Button] = []
	var head := Label.new()
	var head2 := Label.new()
	var note := Label.new()
	var asked := -1      # a restart in the middle of a game asks first

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)
		row.add_child(head)
		head.text = "Graphics"
		for m in Gfx.NAMES.size():
			var b := Sheet.Choice.new("ring")
			b.pressed.connect(press.bind(m))
			row.add_child(b)
			btns.append(b)
		var row2 := HBoxContainer.new()
		row2.alignment = BoxContainer.ALIGNMENT_CENTER
		row2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row2)
		row2.add_child(head2)
		head2.text = "FSR"
		for k in Gfx.FSR_NAMES.size():
			var b := Sheet.Choice.new("ring")
			b.text = Gfx.FSR_NAMES[k]
			b.pressed.connect(func() -> void:
				Gfx.choose_fsr(k)
				get_tree().call_group("gfx_pickers", "refresh"))
			row2.add_child(b)
			fsr_btns.append(b)
		add_child(note)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		for l: Label in [head, head2, note]:
			l.add_theme_font_override("font", Sheet.body())
			l.add_theme_color_override("font_color", Sheet.INK)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		visibility_changed.connect(func() -> void:
			asked = -1
			refresh())
		fit(1.0, 380.0)
		refresh()

	## `u`: screen pixels per design pixel.
	func fit(u: float, w: float) -> void:
		add_theme_constant_override("separation", roundi(1 * u))
		for l: Label in [head, head2]:
			l.add_theme_font_size_override("font_size", roundi(15 * u))
			l.custom_minimum_size.x = 66 * u
		note.add_theme_font_size_override("font_size", roundi(12 * u))
		for b: Button in btns + fsr_btns:
			b.add_theme_font_size_override("font_size", roundi(16 * u))
			b.custom_minimum_size = Vector2(100, 30) * u
		custom_minimum_size.x = w
		size = Vector2(w, 0)

	func press(m: int) -> void:
		if m == Gfx.mode:
			asked = -1
		elif Gfx.needs_restart(m) and G.state != "menu" and asked != m:
			asked = m
		else:
			asked = -1
			Gfx.choose(m)
		get_tree().call_group("gfx_pickers", "refresh")

	func _enter_tree() -> void:
		add_to_group("gfx_pickers")

	func refresh() -> void:
		for m in btns.size():
			btns[m].text = "Restart?" if asked == m else Gfx.NAMES[m]
			(btns[m] as Sheet.Choice).on = m == Gfx.mode
		for k in fsr_btns.size():
			(fsr_btns[k] as Sheet.Choice).on = k == Gfx.fsr
		if note:
			note.text = "Click again and the game starts over at the beginning of this canyon." if asked >= 0 else "Low and Ultra low are for slow computers. High needs a restart. FSR draws a smaller picture and sharpens it, for more speed."
