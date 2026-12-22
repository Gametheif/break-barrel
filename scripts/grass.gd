class_name Grass extends Node3D
## Dry beige grass: patches of tufts here and there on open ground, thicker at the foot of rock, with bare
## sand between them. Never in buildings, set pieces, water or the gaps in the town walls.
## Only looks: no collision, it hides nobody (knee height), and it bends in the wind (shaders/grass.gdshader).
## One MultiMesh per 8 m tile, so what is out of view is not drawn.

const TILE := 8
const FAR := 48.0                # m: further off the tufts are not drawn
const OPEN := ".Wgrb"            # map cells it can grow in
static var tuft: ArrayMesh
static var mat: ShaderMaterial

var count := 0
var cells := {}                  # Vector2i -> tufts in it (tests)


func build(lv: Level) -> void:
	name = "Grass"
	var rng := RandomNumberGenerator.new()
	rng.seed = lv.map_seed * 409 + 11
	var patch := FastNoiseLite.new()
	patch.seed = lv.map_seed + 77
	patch.frequency = 0.11
	var bare := {}   # rows of the town walls: feet keep the gaps clear
	for s: Array in Level.SECTIONS.slice(1):
		bare[int(s[1])] = true
	var tiles := {}
	for c: Vector2i in lv.floor_cells:
		if not (lv.ch(c.x, c.y) in OPEN) or bare.has(c.y) or lv.in_feature(c):
			continue
		var by_rock := false
		for d: Vector2i in Houses.DIRS:
			by_rock = by_rock or lv.is_rock(c.x + d.x, c.y + d.y)
		var k := patch.get_noise_2d(c.x, c.y) + (0.16 if by_rock else 0.0)
		var n := 0
		if k > 0.2:
			n = rng.randi_range(3, 5) + int(k * 8.0)
		elif rng.randf() < 0.035:   # a lone tuft
			n = 1
		if absi(c.x - int(lv.spine.get(c.y, -9))) <= 1:
			n = n / 3               # the road is trodden thin
		if n == 0:
			continue
		cells[c] = n
		count += n
		var tk := Vector2i(c.x / TILE, c.y / TILE)
		if not tiles.has(tk):
			tiles[tk] = []
		for t in n:
			var x := c.x + rng.randf_range(0.08, 0.92)
			var z := c.y + rng.randf_range(0.08, 0.92)
			var s := rng.randf_range(0.65, 1.25) * (1.0 + clampf(k, 0.0, 0.5) * 0.5)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.75, 1.2), s))
			(tiles[tk] as Array).append([Transform3D(b, Vector3(x, lv.ground_at(x, z) - 0.02, z)), rng.randf()])
	if tuft == null:
		tuft = _tuft()
		mat = ShaderMaterial.new()
		mat.shader = load("res://shaders/grass.gdshader")
	for tk: Vector2i in tiles:
		var list: Array = tiles[tk]
		for i in range(list.size() - 1, 0, -1):   # mixed, so drawing only the first part thins the tile evenly
			var j := rng.randi_range(0, i)
			var x: Array = list[i]
			list[i] = list[j]
			list[j] = x
		var mid := Vector3((tk.x + 0.5) * TILE, 0, (tk.y + 0.5) * TILE)   # (view distance is measured from here)
		mid.y = lv.ground_at(mid.x, mid.z)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = tuft
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, (list[i][0] as Transform3D).translated(-mid))
			mm.set_instance_custom_data(i, Color(list[i][1], 0, 0))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.position = mid
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = FAR
		mi.visibility_range_end_margin = 6.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mi)


## Graphics modes: the share of tufts drawn, how far, and whether they fade out (or just stop).
func set_detail(share: float, far: float, fade: bool) -> void:
	for mi: MultiMeshInstance3D in find_children("*", "MultiMeshInstance3D", false, false):
		mi.multimesh.visible_instance_count = ceili(mi.multimesh.instance_count * share)
		mi.visibility_range_end = far
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if fade else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


## A tuft: thin blades leaning out from one spot, each bent once. UV.y runs from the root (0) to the tip (1).
static func _tuft() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 11:
		var a := TAU * k / 11.0 + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * rng.randf_range(0.009, 0.014)
		var tall := k % 4 == 0    # a few stand up straight, the rest hang over
		var hh := rng.randf_range(0.42, 0.56) if tall else rng.randf_range(0.2, 0.36)
		var lean := rng.randf_range(0.04, 0.12) if tall else rng.randf_range(0.16, 0.3)
		var p0 := out * rng.randf_range(0.0, 0.05)
		var p1 := p0 + out * lean * (0.35 if tall else 0.42) + Vector3.UP * hh * (0.6 if tall else 0.78)
		var p2 := p0 + out * lean + Vector3.UP * hh
		var shade := rng.randf()
		for v: Array in [[p0 - side, 0.0], [p0 + side, 0.0], [p1 + side * 0.8, 0.6], [p0 - side, 0.0], [p1 + side * 0.8, 0.6], [p1 - side * 0.8, 0.6],
				[p1 - side * 0.8, 0.6], [p1 + side * 0.8, 0.6], [p2, 1.0]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(shade, v[1]))
			st.add_vertex(v[0])
	return st.commit()
