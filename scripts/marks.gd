class_name Marks extends MultiMeshInstance3D
## Everything painted onto the world: blood stains and trickles, pools, oil and scorch, bullet holes.
## One node (one draw call) per kind, however many marks it holds. Godot's own Decals are not used: the light renderer (Low,
## Ultra low) shows at most 8 of them on a mesh, and a whole 8 m tile of the level is one mesh.
## A mark is a thin box laid over the surface; shaders/marks.gdshader paints what lies inside it. When something breaks or
## rolls away, its marks simply have nothing left to show on.
## add() returns an id. When a kind is full the oldest mark goes, and its id does nothing from then on.

const MAX := {"blood": 1000, "pool": 200, "wet": 500, "hole": 400}
const RUN := 50                  # not a picture: a trickle, drawn by the shader
# pictures, 128 x 128 each. +x is the way the drops flew; for a hole on a wall, x is level and y down
const SPLAT := 0                 # 5 kinds
const POOL := 5
const WET := 6                   # 4 kinds
const WOOD := 10                 # 3 kinds
const STONE := 13                # 3 kinds
const METAL := 16
const SAND := 17

static var all_kinds := {}          # kind -> Marks (a scene reload frees them)
static var mat: ShaderMaterial

var kind := ""
var ids := PackedInt64Array()    # which mark sits in each place (0 = none)
var at := PackedVector3Array()
var roots := PackedInt64Array()  # the stain a trickle runs out of (-1: not a trickle)
var next := 0
var kids := {}                   # a stain's id -> the trickles that run out of it: they go when it goes
static var last_id := 0


static func of(k: String) -> Marks:
	var l = all_kinds.get(k)
	if l == null or not is_instance_valid(l):
		var m := Marks.new()
		m.kind = k
		G.main.add_child(m)
		all_kinds[k] = m
		return m
	return l


## How many of this kind are kept in this graphics mode.
func room() -> int:
	match kind:
		"blood": return mini(MAX.blood, Gfx.stains)
		"wet": return mini(MAX.wet, Gfx.wet)
		"hole": return mini(MAX.hole, Gfx.holes)
	return MAX[kind]


func _ready() -> void:
	top_level = true
	var n: int = MAX[kind]
	ids.resize(n)
	at.resize(n)
	roots.resize(n)
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = load("res://shaders/marks.gdshader")
		mat.set_shader_parameter("tiles", _pictures())
		mat.render_priority = -1   # under smoke, flames and glass
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	var box := BoxMesh.new()
	multimesh.mesh = box
	multimesh.instance_count = n
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3(-100, -50, -100), Vector3(500, 150, 500))
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## size: length along x, how far in front of and behind the surface it still paints, width.
func add(pos: Vector3, nrm: Vector3, along: Vector3, size: Vector3, tile: int, col := Color.WHITE, rough := 0.9, seed_ := 0.0, bead := 0.0, root := 0) -> int:
	var most := room()
	if next >= most:
		next = 0
	var i := next
	if root > 0 and ids[i] == root:   # the oldest mark is the very stain this trickle hangs from: both go
		remove(root)
		return 0
	next += 1
	_drop_kids(ids[i])
	last_id += 1
	ids[i] = last_id
	roots[i] = root if tile == RUN else -1
	if root > 0:
		if not kids.has(root):
			kids[root] = []
		(kids[root] as Array).append(last_id)
	_put(i, pos, nrm, along, size)
	multimesh.set_instance_color(i, col)
	multimesh.set_instance_custom_data(i, Color(tile, rough, seed_, bead))
	multimesh.visible_instance_count = mini(maxi(multimesh.visible_instance_count, i + 1), most)
	return last_id


func _put(i: int, pos: Vector3, nrm: Vector3, along: Vector3, size: Vector3) -> void:
	at[i] = pos
	var y := nrm.normalized()
	var x := along - y * along.dot(y)
	if x.length() < 0.0001:
		x = y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT)
	x = x.normalized()
	multimesh.set_instance_transform(i, Transform3D(Basis(x * size.x, y * size.y, x.cross(y) * size.z), pos))


## (the ids are handed out in order, but not every one is of this kind: looked up)
func _place(id: int) -> int:
	return ids.find(id) if id > 0 else -1


func move(id: int, pos: Vector3, nrm: Vector3, along: Vector3, size: Vector3) -> void:
	var i := _place(id)
	if i >= 0:
		_put(i, pos, nrm, along, size)


func paint(id: int, col: Color, rough: float) -> void:
	var i := _place(id)
	if i >= 0:
		multimesh.set_instance_color(i, col)
		var c := multimesh.get_instance_custom_data(i)
		c.g = rough
		multimesh.set_instance_custom_data(i, c)


func set_bead(id: int, k: float) -> void:
	var i := _place(id)
	if i >= 0:
		var c := multimesh.get_instance_custom_data(i)
		c.a = k
		multimesh.set_instance_custom_data(i, c)


func has(id: int) -> bool:
	return _place(id) >= 0


func _drop_kids(id: int) -> void:
	if kids.has(id):
		var gone: Array = kids[id]
		kids.erase(id)
		for k: int in gone:
			remove(k)


func remove(id: int) -> void:
	_drop_kids(id)
	var i := _place(id)
	if i >= 0:
		ids[i] = 0
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -40, 0)))


## The ids on show now.
func shown() -> Array:
	return Array(ids.slice(0, mini(room(), ids.size()))).filter(func(id: int) -> bool: return id > 0)


# ------------------------------------------------------------------------------------- the pictures

static func _pictures() -> Texture2DArray:
	var out: Array[Image] = []
	for k in 5:
		out.append(Fx.splat_image(k))
	out.append(Liquid.puddle_image())
	for k in 4:
		out.append(Fire.blot_image(k))
	for k in 3:
		out.append(_wood_hole(k))
	for k in 3:
		out.append(_stone_hole(k))
	out.append(_metal_hole())
	out.append(_sand_hole())
	for img in out:
		if img.get_width() != 128:
			img.resize(128, 128, Image.INTERPOLATE_CUBIC)
		img.generate_mipmaps()
	var t := Texture2DArray.new()
	t.create_from_images(out)
	return t


static func _over(under: Color, c: Color, a: float) -> Color:
	var oa := a + under.a * (1.0 - a)
	if oa < 0.001:
		return Color(c, 0.0)
	var m := c * (a / oa) + under * (under.a * (1.0 - a) / oa)
	m.a = oa
	return m


## Wood: a dark ragged hole, torn longer along the grain, with pale fresh splinters lying off it to both sides.
static func _wood_hole(k: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 300 + k
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	var left := []
	var right := []
	var tone := []
	for y in 64:   # rows two pixels high: each a splinter of its own length and shade
		if y % 2 == 0 or left.is_empty():
			var c := 1.0 - absf(y - 31.5) / 15.0
			left.append(maxf(0.0, c) * rng.randf_range(0.25, 1.0) * 0.95)
			right.append(maxf(0.0, c) * rng.randf_range(0.25, 1.0) * 0.95)
			tone.append(rng.randf_range(0.72, 1.12))
		else:
			left.append(left[-1])
			right.append(right[-1])
			tone.append(tone[-1])
	var ph := rng.randf() * TAU
	for y in 64:
		for x in 64:
			var u := (x - 31.5) / 32.0
			var v := (y - 31.5) / 32.0
			var c := Color(0.5, 0.36, 0.22, 0.0)
			var reach: float = left[y] if u < 0.0 else right[y]
			var s := clampf((reach - absf(u)) * 12.0, 0.0, 1.0)
			var f: float = tone[y]
			c = _over(c, Color(0.8 * f, 0.61 * f, 0.4 * f), s * 0.9)
			var ang := atan2(v, u)
			var r := 0.23 + 0.04 * sin(ang * 3.0 + ph) + 0.03 * sin(ang * 7.0 + ph * 2.0)
			var d := Vector2(u * 0.72, v * 1.1).length()
			c = _over(c, Color(0.3, 0.2, 0.12), clampf((r * 1.35 - d) * 14.0, 0.0, 1.0) * 0.8)
			c = _over(c, Color(0.045, 0.03, 0.022), clampf((r - d) * 16.0, 0.0, 1.0))
			img.set_pixel(x, y, c)
	return img


## Rock and plaster: a shallow pale bowl knocked out of the surface (dark under its upper lip, light on its lower one), the
## bullet's hole in the middle and a few short cracks. Tinted by the mark's colour.
static func _stone_hole(k: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 400 + k
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	var amp := []
	for q in 4:
		amp.append([rng.randf() * TAU, rng.randf_range(0.02, 0.06)])
	var cracks := []
	for q in rng.randi_range(3, 5):
		cracks.append([rng.randf() * TAU, rng.randf_range(0.65, 0.98), rng.randf() * TAU])
	for y in 64:
		for x in 64:
			var p := Vector2(x - 31.5, y - 31.5) / 32.0
			var ang := p.angle()
			var d := p.length()
			var r := 0.52
			for q in 4:
				r += float(amp[q][1]) * sin(ang * (q + 2) + float(amp[q][0]))
			var c := Color(0.55, 0.5, 0.45, 0.0)
			for cr: Array in cracks:
				var off := absf(angle_difference(ang + 0.12 * sin(d * 14.0 + float(cr[2])), cr[0])) * d
				if d < float(cr[1]):
					c = _over(c, Color(0.2, 0.17, 0.15), clampf(1.0 - off / 0.028, 0.0, 1.0) * clampf((float(cr[1]) - d) * 5.0, 0.0, 1.0) * 0.8)
			var bowl := clampf((r - d) * 14.0, 0.0, 1.0)
			var slope := smoothstep(0.15, r, d)              # steepest near its rim
			var lit := 0.86 + 0.42 * (p.y / maxf(d, 0.01)) * slope + 0.05 * sin(x * 1.9 + y * 0.7) * sin(y * 2.3)
			c = _over(c, Color(lit * 0.9, lit * 0.86, lit * 0.8).clamp(), bowl * 0.94)
			c = _over(c, Color(0.09, 0.075, 0.065), clampf((0.17 + 0.25 * (r - 0.52) - d) * 16.0, 0.0, 1.0))
			img.set_pixel(x, y, c)
	return img


## Iron: a small dark dent, bare bright metal round it.
static func _metal_hole() -> Image:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p := Vector2(x - 31.5, y - 31.5) / 32.0
			var d := p.length()
			var c := Color(0.6, 0.6, 0.6, 0.0)
			c = _over(c, Color(0.66, 0.66, 0.68) * (0.85 + 0.3 * p.y), clampf((0.42 + 0.04 * sin(p.angle() * 5.0) - d) * 10.0, 0.0, 1.0) * 0.8)
			c = _over(c, Color(0.1, 0.1, 0.1), clampf((0.27 - d) * 8.0, 0.0, 1.0))
			img.set_pixel(x, y, c)
	return img


## Sand: a small dimple.
static func _sand_hole() -> Image:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p := Vector2(x - 31.5, y - 31.5) / 32.0
			var d := p.length() * (1.0 + 0.1 * sin(p.angle() * 3.0 + 1.0))
			img.set_pixel(x, y, Color(0.36, 0.25, 0.16, smoothstep(0.75, 0.1, d) * 0.6))
	return img
