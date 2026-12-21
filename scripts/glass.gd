class_name Glass extends StaticBody3D
## One pane of window glass (a window has four). A hit cracks it from the impact point into a web of
## radial cracks and rings, the way real glass breaks: the small pieces round the hole fly on along the
## bullet, the bigger jagged pieces drop out a moment later under physics, and some stay wedged in the
## frame until they are shot or blown out (as in Half-Life: Alyx). Shots pass on through (G.shot_ray).
## Local axes: X across, Y up, Z out of the wall.

const THICK := 0.008
const MAX_SHARDS := 260     # flying/lying shards at once; past it small pieces only sparkle
const DIRT_SIZE := 2.4     # metres across one tile of smudges and scratches (tools/glass_bake.gd): about 50 panes' worth
static var mat: ShaderMaterial
static var shard_mat: ShaderMaterial
static var made := 0
static var live := 0
# Per-frame budgets, so an explosion that blows out dozens of panes at once doesn't stall the game:
# building a shard (mesh + convex shape + body) costs ~0.1 ms, and each sparkle is its own particle node.
const FRAME_PIECES := 60     # new shards per frame; past it a pane just vanishes (its sparkle covers it)
const FRAME_SPARKS := 6      # glass sparkle bursts per frame
static var budget_frame := -1
static var pieces_left := 0
static var sparks_left := 0
static var crash_log = null   # tests: set to [] and each pane's crash volume factor is appended

var size := Vector2(0.3, 0.38)
var dirt_at := Vector2.ZERO   # the part of the dirt texture on this pane: where its middle lies in the tile, metres
var broken := false
var stuck: Array = []   # pieces still in the frame: [MeshInstance3D, CollisionShape3D, centre Vector2, polygon, area]
var whole: MeshInstance3D
var whole_cs: CollisionShape3D


static func _mats() -> void:
	if mat:
		return
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/glass.gdshader")
	mat.set_shader_parameter("dirt", load("res://textures/glass_dirt.webp"))
	mat.set_shader_parameter("tint", Color(0.58, 0.7, 0.68, 0.11))   # (the user wanted it clearer several times: was 0.3, and drawn twice)
	shard_mat = mat.duplicate()
	shard_mat.set_shader_parameter("tint", Color(0.68, 0.8, 0.78, 0.18))


func setup(sz: Vector2) -> void:
	size = sz
	_mats()
	collision_layer = G.L_PROP
	collision_mask = 0
	add_to_group("glass")
	whole = MeshInstance3D.new()
	made += 1   # spread evenly over the tile, so panes near each other never look alike
	dirt_at = Vector2(fmod(made * 0.7548777, 1.0), fmod(made * 0.5698403, 1.0)) * DIRT_SIZE
	var h := sz / 2.0
	whole.mesh = _mesh(PackedVector2Array([-h, Vector2(h.x, -h.y), h, Vector2(-h.x, h.y)]), dirt_at)
	whole.material_override = mat
	# every building's windows are glass now (hundreds of panes): far off, a pane is a pixel or two
	# over the dark window behind it, so skip drawing it
	whole.visibility_range_end = 55.0
	# clear glass casts no shadow worth drawing: without this, every pane in the sun's shadow range was
	# drawn again into the shadow map each frame
	whole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(whole)
	whole_cs = CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(sz.x, sz.y, 0.03)
	whole_cs.shape = bs
	add_child(whole_cs)


func hit(_dmg: float, dir: Vector3, pos: Vector3, _force: float) -> void:
	if not broken:
		shatter(pos, dir, 1.0)
	else:
		_drop_near(to_local(pos), dir)


## An explosion or blast: the pane bursts and nothing stays in the frame. `vol_k` scales its crash
## (G.explode makes each further pane it breaks quieter); the sound is never dropped as a repeat.
func blast(from: Vector3, power := 2.0, vol_k := 1.0) -> void:
	var dir := (global_position - from).normalized()
	if not broken:
		shatter(global_position - dir * 0.01, dir, power, vol_k, 0.0)
	for e in stuck.duplicate():
		_release(e, dir * randf_range(1.5, 4.0) * power * 0.5)


func shatter(pos: Vector3, dir: Vector3, power: float, vol_k := 1.0, gap := 0.03) -> void:
	broken = true
	var lp := to_local(pos)
	var c := Vector2(clampf(lp.x, -size.x * 0.42, size.x * 0.42), clampf(lp.y, -size.y * 0.42, size.y * 0.42))
	whole.queue_free()
	whole_cs.queue_free()
	_budget()
	if pieces_left <= 0:   # this frame's shard budget is spent (a big blast): the pane is just gone
		if crash_log is Array:
			crash_log.append(vol_k)
		var v0 := _vol(global_position) * vol_k
		if v0 > 0.0:
			Sfx.play("glass", v0, gap)
		return
	# a web: radial cracks from the impact, crossed by rings; grid points are shared by neighbouring
	# pieces, so they fit together with no gaps
	var nrad := randi_range(6, 9)
	var radii := [0.0, randf_range(0.03, 0.05), randf_range(0.09, 0.14), randf_range(0.2, 0.3), 2.0]
	var off := randf() * TAU
	var angs := []
	for k in nrad:
		angs.append(off + TAU * k / nrad + randf_range(-0.3, 0.3) * TAU / nrad)
	var P := []
	for k in nrad:
		var row := []
		for m in radii.size():
			var a: float = angs[k] + (randf_range(-0.12, 0.12) if m > 0 and m < 4 else 0.0)
			var r: float = radii[m] * (randf_range(0.8, 1.2) if m > 0 and m < 4 else 1.0)
			row.append(c + Vector2(cos(a), sin(a)) * r)
		P.append(row)
	var hx := size.x / 2.0
	var hy := size.y / 2.0
	var rect := PackedVector2Array([Vector2(-hx, -hy), Vector2(hx, -hy), Vector2(hx, hy), Vector2(-hx, hy)])
	for m in radii.size() - 1:
		for k in nrad:
			var k2 := (k + 1) % nrad
			var poly: PackedVector2Array
			if m == 0:
				poly = PackedVector2Array([c, P[k][1], P[k2][1]])
			else:
				poly = PackedVector2Array([P[k][m], P[k2][m], P[k2][m + 1], P[k][m + 1]])
			for part: PackedVector2Array in Geometry2D.intersect_polygons(poly, rect):
				_piece(part, m, dir, power)
	if crash_log is Array:
		crash_log.append(vol_k)
	_budget()
	var v := _vol(global_position) * vol_k
	if v > 0.0:
		Sfx.play("glass", v, gap)
	if _spark():
		Fx.burst(pos, 10, Color(0.85, 0.95, 1.0, 0.8), 3.0 * power, 0.5, 0.012, {"dir": dir, "spread": 45.0, "grav": 9.8, "add": true})


static func _budget() -> void:
	var f := Engine.get_process_frames()
	if f != budget_frame:
		budget_frame = f
		pieces_left = mini(FRAME_PIECES, Gfx.pieces)
		sparks_left = FRAME_SPARKS


static func _spark() -> bool:
	_budget()
	sparks_left -= 1
	return sparks_left >= 0


func _piece(poly: PackedVector2Array, ring: int, dir: Vector3, power: float) -> void:
	var area := absf(_area(poly))
	if area < 0.0002:
		return   # dust: the sparkle burst covers it
	_budget()
	if pieces_left <= 0 or (power > 1.5 and live + mini(FRAME_PIECES, Gfx.pieces) - pieces_left >= mini(MAX_SHARDS, Gfx.shards)):
		return   # over this frame's budget (or a blast with the shard cap full): no piece
	pieces_left -= 1
	var ctr := Vector2.ZERO
	for p in poly:
		ctr += p
	ctr /= poly.size()
	var local := PackedVector2Array()
	for p in poly:
		local.append(p - ctr)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(local, dirt_at + ctr)   # (with the same smudges it had in the pane)
	mi.material_override = shard_mat
	mi.position = Vector3(ctr.x, ctr.y, 0)
	add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for p in local:
		pts.append(Vector3(p.x, p.y, 0.006))
		pts.append(Vector3(p.x, p.y, -0.006))
	sh.points = pts
	cs.shape = sh
	cs.position = mi.position
	add_child(cs)
	var e := [mi, cs, ctr, local, area]
	stuck.append(e)
	var rnd := Vector3(randf_range(-1, 1), randf_range(-0.5, 1), randf_range(-1, 1))
	if ring <= 1:   # round the hole: carried on by the bullet
		_release(e, dir * randf_range(2.5, 5.5) * power + rnd * 0.8)
	elif power > 1.5 or randf() > (0.28 if ring == 2 else 0.42):
		# cracked loose: tips out of the frame a beat later
		var delay := randf_range(0.0, 0.25) * (ring - 1) / power
		var vel := dir * randf_range(0.2, 1.2) * power + rnd * 0.3
		if delay < 0.02:
			_release(e, vel)
		else:
			get_tree().create_timer(delay, false).timeout.connect(_release.bind(e, vel))
	# else: stays wedged in the frame


func _drop_near(lp: Vector3, dir: Vector3) -> void:
	var p := Vector2(lp.x, lp.y)
	var any := false
	for e in stuck.duplicate():
		if (e[2] as Vector2).distance_to(p) < 0.16 or randf() < 0.3:
			_release(e, dir * randf_range(1.0, 3.0) + Vector3(randf_range(-0.5, 0.5), 0.3, randf_range(-0.5, 0.5)))
			any = true
	if any:
		Sfx.play("glass", _vol(global_position) * 0.6, 0.03)


func _release(e: Array, vel: Vector3) -> void:
	if not stuck.has(e) or not is_inside_tree():
		return
	stuck.erase(e)
	var mi: MeshInstance3D = e[0]
	var cs: CollisionShape3D = e[1]
	var xf := global_transform * mi.transform
	cs.queue_free()
	if live >= mini(MAX_SHARDS, Gfx.shards):
		if _spark():
			Fx.burst(xf.origin, 3, Color(0.85, 0.95, 1.0, 0.8), 1.0, 0.4, 0.012, {"grav": 9.8, "add": true})
		mi.queue_free()
		return
	remove_child(mi)
	var b := Shard.new()
	b.area = e[4]
	b.mass = clampf(float(e[4]) * 20.0, 0.02, 0.5)
	b.collision_layer = 0
	b.collision_mask = G.L_WORLD | G.L_PROP
	b.continuous_cd = true
	b.contact_monitor = true
	b.max_contacts_reported = 1
	var sc := CollisionShape3D.new()
	sc.shape = cs.shape
	b.add_child(sc)
	mi.transform = Transform3D.IDENTITY
	b.add_child(mi)
	b.mi = mi
	G.main.add_child(b)
	b.global_transform = xf
	b.linear_velocity = vel
	b.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))


static func _vol(p: Vector3) -> float:
	if G.player == null:
		return 0.5
	return clampf(1.0 - p.distance_to(G.player.global_position) / 30.0, 0.15, 1.0)


static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		a += p[i].x * q.y - q.x * p[i].y
	return a * 0.5


## A flat piece of glass: front, back and edges. `at`: where its middle lies in the dirt texture, metres.
static func _mesh(poly: PackedVector2Array, at: Vector2) -> ArrayMesh:
	var idx := Geometry2D.triangulate_polygon(poly)
	if idx.is_empty():
		var hull := Geometry2D.convex_hull(poly)
		hull.resize(hull.size() - 1)
		poly = hull
		idx = Geometry2D.triangulate_polygon(poly)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := THICK / 2.0
	for t in range(0, idx.size(), 3):
		for side in [1.0, -1.0]:
			st.set_normal(Vector3(0, 0, side))
			var tri := [idx[t], idx[t + 2], idx[t + 1]] if side > 0 else [idx[t], idx[t + 1], idx[t + 2]]   # (clockwise from outside: lit from the right side)
			for i: int in tri:
				st.set_uv(Vector2(at.x + poly[i].x, -at.y - poly[i].y) / DIRT_SIZE)
				st.add_vertex(Vector3(poly[i].x, poly[i].y, h * side))
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var n := Vector3(b.y - a.y, a.x - b.x, 0).normalized()
		st.set_normal(n)
		for v: Vector3 in [Vector3(a.x, a.y, h), Vector3(b.x, b.y, h), Vector3(b.x, b.y, -h), Vector3(a.x, a.y, h), Vector3(b.x, b.y, -h), Vector3(a.x, a.y, -h)]:
			st.set_uv(Vector2(at.x + v.x, -at.y - v.y) / DIRT_SIZE)
			st.add_vertex(v)
	return st.commit()


## A loose piece of glass: tinkles when it lands, may smash again on a hard landing, fades after a while.
class Shard extends RigidBody3D:
	var area := 0.0
	var age := 0.0
	var hits := 0
	var mi: MeshInstance3D

	func _ready() -> void:
		Glass.live += 1
		body_entered.connect(_on_hit)

	func _exit_tree() -> void:
		Glass.live -= 1

	func _on_hit(_b: Node) -> void:
		hits += 1
		var sp := linear_velocity.length()
		if hits <= 3 and sp > 0.5:
			Sfx.play("tinkle", clampf(sp * 0.2, 0.12, 0.6) * Glass._vol(global_position), 0.03)
		if sp > 3.0 and area > 0.003 and randf() < 0.5:   # smashes again on the ground
			Fx.burst(global_position, 6, Color(0.85, 0.95, 1.0, 0.8), 1.6, 0.45, 0.012, {"grav": 9.8, "add": true, "dir": Vector3.UP, "spread": 70.0})
			queue_free()

	func _physics_process(dt: float) -> void:
		age += dt
		if age > 9.0:
			mi.scale = Vector3.ONE * maxf(0.0, 1.0 - (age - 9.0))
			if age > 10.0:
				queue_free()
