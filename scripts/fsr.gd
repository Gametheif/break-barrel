class_name Fsr extends CanvasLayer
## FSR 1 for the light (OpenGL) renderer, where Godot has none (High uses Godot's own). The window stops drawing 3D; a
## smaller viewport looks at the same world through the player's own camera, and two shaders enlarge and sharpen its
## picture under the menus and the display, which stay at full size.
## Everything still asks the window for its camera (get_viewport().get_camera_3d()).

var view := SubViewport.new()
var big := TextureRect.new()
var crisp := ColorRect.new()
var _cam: Camera3D
var _root: Window


func _init() -> void:
	layer = -50
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_root = get_tree().root
	view.world_3d = _root.find_world_3d()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.gui_disable_input = true
	view.use_occlusion_culling = _root.use_occlusion_culling
	view.positional_shadow_atlas_size = _root.positional_shadow_atlas_size
	view.positional_shadow_atlas_16_bits = _root.positional_shadow_atlas_16_bits
	add_child(view)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/fsr_upscale.gdshader")
	m.set_shader_parameter("small", view.get_texture())
	big.texture = view.get_texture()
	big.material = m
	big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big.stretch_mode = TextureRect.STRETCH_SCALE
	var m2 := ShaderMaterial.new()
	m2.shader = preload("res://shaders/fsr_sharpen.gdshader")
	crisp.material = m2
	for c: Control in [big, crisp]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.disable_3d = true
	_look()


func _exit_tree() -> void:
	_root.disable_3d = false


func _process(_d: float) -> void:
	if _root.get_camera_3d() != _cam:
		_look()


## The viewport borrows the camera itself, so it is never a frame behind.
func _look() -> void:
	_cam = _root.get_camera_3d()
	if _cam:
		RenderingServer.viewport_attach_camera(view.get_viewport_rid(), _cam.get_camera_rid())


func fit(window: Vector2i, share: float) -> void:
	view.size = Vector2i((Vector2(window) * share).round()).max(Vector2i(64, 64))