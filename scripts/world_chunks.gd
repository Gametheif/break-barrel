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
	var k := Vector2i(floori(xf.origin.x / TILE), floori(xf.origin.z / TILE))
	if not tiles.has(k):
		tiles[k] = Boxes.new()
	(tiles[k] as Boxes).add_xf(xf, col, mat)


## One MeshInstance3D per tile (and one for the big boxes) under `parent`, all with `mat`; glow > 0
## makes them self-lit. Returns them.
func make(parent: Node3D, mat: Material, glow := 0.0) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var all: Array = tiles.values()
	if big_used:
		all.append(big)
	for bx: Boxes in all:
		var mi := MeshInstance3D.new()
		mi.mesh = bx.commit()
		mi.material_override = mat
		mi.extra_cull_margin = TILE * MARGIN
		parent.add_child(mi)
		if glow > 0.0:
			mi.set_instance_shader_parameter("glow", glow)
		out.append(mi)
	return out
