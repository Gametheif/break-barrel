class_name ChunkBoxes extends Boxes
## Boxes, sorted into square tiles of the map by where each box's centre is, so the level is many
## meshes instead of one: Godot then skips every tile outside the camera's view or hidden behind an
## occluder (canyon rock, buildings, house walls). Boxes bigger than a tile (the sand, the far mesas)
## go into one mesh of their own that is always drawn.
## Same interface as Boxes (add, add_xf, keep/kept), then make() adds the MeshInstance3Ds.

const TILE := 8.0            # tile size, m
const MARGIN := 0.1          # cull margin: 10% of a tile's size, so nothing pops in at the edge of view

var tiles := {}              # Vector2i -> Boxes
var big := Boxes.new()
var big_used := false
var far := Boxes.new()       # the buttes on the horizon: always drawn, but too far off to cast a shadow into the canyon


func add_xf(xf: Transform3D, col: Color, mat := 0) -> void:
	xf.origin.y += lift
	if keep:
		kept.append(xf)
	var b := xf.basis
	var ext := Vector3(absf(b.x.x) + absf(b.y.x) + absf(b.z.x), 0.0, absf(b.x.z) + absf(b.y.z) + absf(b.z.z))
	if ext.x > TILE * 0.5 or ext.z > TILE * 0.5:
		big.add_xf(xf, col, mat)
		big_used = true
		return
	_tile(xf.origin).add_xf(xf, col, mat)


func _tile(at: Vector3) -> Boxes:
	var k := Vector2i(floori(at.x / TILE), floori(at.z / TILE))
	if not tiles.has(k):
		tiles[k] = Boxes.new()
	var b: Boxes = tiles[k]
	b.sharp = sharp
	return b


## Round shapes go whole into the tile their middle is in (keep them smaller than half a tile).
func add_loft(e: Array, xf := Transform3D.IDENTITY) -> void:
	var rings: Array = e[3]
	var r: Array = rings[rings.size() / 2]
	xf.origin.y += lift
	_tile(xf * Vector3(e[0] + r[0], e[1] + r[1], e[2] + r[2])).add_loft(e, xf)


func add_blob(c: Vector3, size: Vector3, col: Color, mat := STONE, sd := 0, rough := 0.18, flat := true) -> void:
	c.y += lift
	if maxf(size.x, size.z) > TILE:
		big.add_blob(c, size, col, mat, sd, rough, flat)
		big_used = true
	else:
		_tile(c).add_blob(c, size, col, mat, sd, rough, flat)


## One MeshInstance3D per tile (and one for the big boxes) under `parent`, all with `mat`; glow > 0
## makes them self-lit. Returns them.
func make(parent: Node3D, mat: Material, glow := 0.0) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var all: Array = tiles.values()
	if big_used:
		all.append(big)
	if not far.P.is_empty():
		all.append(far)
	for bx: Boxes in all:
		var mi := MeshInstance3D.new()
		mi.mesh = bx.commit()
		mi.material_override = mat
		mi.extra_cull_margin = TILE * MARGIN
		if bx == far:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		if glow > 0.0:
			mi.set_instance_shader_parameter("glow", glow)
		out.append(mi)
	return out
