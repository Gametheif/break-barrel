class_name Flay extends Node3D
## What the Skinner (gun 6, `"vacuum"` in guns.gd) does to an outlaw: strip() tears clothes and skin off, they fly into the
## barrel, and spit() throws them out of the breech at the next reload. Underneath is a body of bare muscle (muscle()), and
## Cowboy.flay() has it scream and run about like a burning one until it drops.
##
## The cloth is a simulation worked out beforehand (tools/hide_bake.gd, HideCloth) and played back by shaders/hide.gdshader:
## two layers of 510 points each and no work for the processor but where the body's bones are.

const DELAY := 0.07            # the skin follows the clothes, as a share of the clip
const LIE := 40.0              # seconds a hide stays on the ground
const DROP_AT := [Vector3(1.75, 0, 0.8), Vector3(1.75, 0, 0.8)]      # about where the thrown ones land in the clip

const RED := Color(0.56, 0.11, 0.085)
const LIGHT := Color(0.7, 0.2, 0.15)
const DEEP := Color(0.36, 0.055, 0.05)
const SINEW := Color(0.84, 0.68, 0.58)
const GRISTLE := Color(0.62, 0.3, 0.25)      # sinew with flesh showing through: the long lines down the trunk
const TOOTH := Color(0.9, 0.85, 0.72)

static var clip: ImageTexture
static var shader: Shader
static var bodies := {}        # kind -> the bones' meshes without skin
static var lying: Array = []   # hides on the ground, the oldest first

var victim: Cowboy
var done: Callable             # called with {"mesh", "skin", "s"} when all of it is in the barrel
var gun: Callable              # where the muzzle is now
var mats: Array[ShaderMaterial] = []
var mid := Vector3.ZERO
var size := 1.0
var hide := {}
var secs := 0.35              # (the owner found 0.7 far too slow; the sounds "vacuum" and "flay" are timed to it)
var t := 0.0
var age := 0.0
var spat := false
var way := Basis()             # out of the breech: which way it goes, and from where
var breech := Vector3.ZERO


# ------------------------------------------------------------------------------------- off the body

## Tears the clothes and skin off c. muzzle() -> Vector3; into(hide) is called once it has all gone in.
static func strip(c: Cowboy, muzzle: Callable, into: Callable) -> Flay:
	_load()
	var f := Flay.new()
	f.victim = c
	f.gun = muzzle
	f.done = into
	f.size = c.s
	f.mid = c.center()
	f.hide = {"mesh": _coat(c), "skin": c.meshes.skin, "s": c.s}
	f.secs = 0.31 + 0.006 * f.mid.distance_to(muzzle.call())
	G.main.add_child(f)
	f._layers(HideCloth.PULL_FRAMES, randi() % HideCloth.PULL_TAKES * HideCloth.PULL_FRAMES)
	f._bones()
	f._pull(0.0)
	return f


func _layers(frames: int, first: int) -> void:
	for k in 2:
		if k == 1 and Gfx.mode == Gfx.ULTRA and spat:
			break
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("clip", clip)
		m.set_shader_parameter("points", HideCloth.count())
		m.set_shader_parameter("first_row", first)
		m.set_shader_parameter("frames", frames)
		m.set_shader_parameter("thrown", spat)
		if k == 1:
			var sk: Color = hide.skin
			m.set_shader_parameter("skin", Vector4(sk.r, sk.g, sk.b, 1.0))
			m.set_shader_parameter("thin", 0.008)
		var mi := MeshInstance3D.new()
		mi.mesh = hide.mesh
		mi.material_override = m
		mi.layers = 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3.ONE * -300.0, Vector3.ONE * 600.0)    # (its points are placed in the world by the shader)
		add_child(mi)
		mats.append(m)


func _give(nm: String, v: Variant) -> void:
	for m in mats:
		m.set_shader_parameter(nm, v)


## Where every bone is: what the cloth that has not let go yet lies on.
func _bones() -> void:
	if not is_instance_valid(victim) or victim.dead:
		return
	var to: Vector3 = gun.call() - mid
	var turn := atan2(-to.x, -to.z) - victim.yaw
	var back := cos(turn) < 0.0
	var rows := PackedVector4Array()
	for n: String in HideCloth.BONES:
		if back and n.contains("_"):
			n = n.get_slice("_", 0) + ("_r" if n.ends_with("_l") else "_l")
		var x := _mesh_of(victim, n).global_transform * Transform3D(Basis.IDENTITY, -_root(n))
		for i in 3:
			rows.append(Vector4(x.basis.x[i], x.basis.y[i], x.basis.z[i], x.origin[i]))
	_give("bones", rows)
	_give("turn", Vector2(cos(turn), -sin(turn)))
	_give("flip", -1.0 if back else 1.0)


## The mesh a bone wears, on the living body or its ragdoll (whose feet are part of the shins).
static func _mesh_of(c: Cowboy, n: String) -> Node3D:
	if c.rag:
		return (c.rag.part[n.replace("foot", "shin")] as Node3D).get_child(0)
	return (c.bones[n] as Node3D).get_child(0)


## Limb meshes are measured from their shoulder or hip.
static func _root(n: String) -> Vector3:
	if not n.contains("_"):
		return Vector3.ZERO
	return Skel.BONES[("arm" if n.begins_with("arm") or n.begins_with("fore") else "leg") + n.substr(n.length() - 2)][1]


func _pull(at: float) -> void:
	var mz: Vector3 = gun.call()
	if at < 0.3 and is_instance_valid(victim) and not victim.dead:
		mid = victim.center()
	var to := mz - mid
	var d := maxf(to.length(), 0.1)
	to /= d
	var b := Basis.looking_at(to, Vector3.UP if absf(to.y) < 0.98 else Vector3.RIGHT) * Basis.from_scale(Vector3.ONE * size)
	_axes(b, mid - b * HideCloth.MID)
	for k in mats.size():
		var u := clampf(at - DELAY * k, 0.0, 1.0)
		mats[k].set_shader_parameter("t", u)
		mats[k].set_shader_parameter("shift", to * (d - HideCloth.REACH * size) * smoothstep(0.22, 0.66, u))


func _axes(b: Basis, o: Vector3) -> void:
	_give("ax_x", b.x)
	_give("ax_y", b.y)
	_give("ax_z", b.z)
	_give("origin", o)


func _process(delta: float) -> void:
	age += delta
	if spat:
		if t < 1.0:
			t = minf(1.0, age / HideCloth.DROP_SECS)
			_give("t", t)
			_unfold()
		elif age > LIE:
			lying.erase(self)
			queue_free()
		return
	t = age / secs
	if t < 0.55:
		_bones()
	_pull(t)
	if t >= 1.0 + DELAY:
		done.call(hide)
		queue_free()


# ------------------------------------------------------------------------------------- out of the breech

## Chamber i of a gun (state s) is opened: the hide in it flies out over your right shoulder and falls in a heap.
static func spit(s: Dictionary, i: int, at: Vector3) -> Flay:
	var in_gun: Dictionary = s.get("hides", {})
	if not in_gun.has(i):
		return null
	var f := Flay.new()
	f.hide = in_gun[i]
	in_gun.erase(i)
	f.spat = true
	G.main.add_child(f)
	var take := i % HideCloth.DROP_TAKES
	f._layers(HideCloth.DROP_FRAMES, HideCloth.PULL_TAKES * HideCloth.PULL_FRAMES + take * HideCloth.DROP_FRAMES)
	var cam := G.player.cam.global_basis
	var right := Vector3(cam.x.x, 0, cam.x.z).normalized()
	var back := right.cross(Vector3.UP)
	# a wall beside you: it lands short of it
	var land: Vector3 = DROP_AT[take]
	var out := right * land.x + back * land.z
	var h := G.ray(at, at + out * 1.35, G.L_WORLD)
	var k := clampf((at.distance_to(h.position) - 0.1) / (out.length() * 1.35), 0.12, 1.0) if h else 1.0
	k *= 1.0 if i == 0 else 0.82
	var foot := at + out * k
	var g := G.ray(foot + Vector3.UP * 0.2, foot + Vector3.DOWN * 12.0, G.L_WORLD)
	var y: float = g.position.y if g else G.level.ground_at(foot.x, foot.z)
	f._give("drop", maxf(0.05, (at.y - y - 0.01) / HideCloth.FLOOR))
	f.way = Basis(right * k, Vector3.UP, back * k)
	f.breech = at
	f._unfold()
	f._give("t", 0.0)
	Fx.blood(at, right + Vector3.UP * 0.8 + back * 0.4, 10, 2.6, 30.0, 0.6)
	Sfx.play("gore", 0.3, 0.05, 1.3)
	lying.append(f)
	while lying.size() > (3 if Gfx.mode == Gfx.ULTRA else 8):
		var old = lying.pop_front()     # (may be gone already: a new canyon frees them all)
		if is_instance_valid(old):
			old.queue_free()
	return f


# ------------------------------------------------------------------------------------- getting ready

## It leaves the breech as a wad and opens out on its way down (full size at once would hide the whole view).
func _unfold() -> void:
	_axes(way * Basis.from_scale(Vector3.ONE * lerpf(0.28, 1.0, smoothstep(0.08, 0.5, t))), breech)


static func _load() -> void:
	if clip:
		return
	clip = ImageTexture.create_from_image(load(HideCloth.FILE))
	shader = load("res://shaders/hide.gdshader")


## At startup: everything loaded, and one hide too small to see drawn so that its shader is ready.
static func prewarm(pos: Vector3) -> void:
	_load()
	for k in ["trim", "stout", "gaunt"]:
		muscle(k)
	var f := Flay.new()
	f.spat = true
	f.hide = {"mesh": _sheets(PackedColorArray()), "skin": Color.WHITE, "s": 1.0}
	G.main.add_child(f)
	f._layers(1, HideCloth.PULL_TAKES * HideCloth.PULL_FRAMES)
	f._axes(Basis.from_scale(Vector3.ONE * 0.001), pos)
	f.age = LIE - 0.5
	f.t = 1.0


## Reading an outfit's colours takes a moment: with the gun in hand it is done ahead, one outfit at a time.
static func ready_one() -> void:
	for c: Cowboy in G.cowboys():
		if not c.skinned and not c.meshes.has("coat"):
			_coat(c)
			return


## The cloth in the colours of c's outfit: at every point the colour of whatever sticks out furthest there.
static func _coat(c: Cowboy) -> ArrayMesh:
	var d := c.meshes
	if d.has("coat"):
		return d.coat
	var first := PackedInt32Array()
	var total := 0
	for s: Array in HideCloth.SHEETS:
		first.append(total)
		total += int(s[1]) * int(s[2])
	var pt := HideCloth.points(_profile(kind_of(c)), Cowboy.HEAD)
	var col := PackedColorArray()
	col.resize(total)
	var best := PackedFloat32Array()
	best.resize(total)
	var skin := Color(0, 0, 0)
	var skins := 0
	for b: String in HideCloth.BONES:
		var mesh: ArrayMesh = d.get(Skel.mesh_key(b))
		if mesh == null:
			continue
		var s := 0
		for k in range(1, 6):
			var nm: String = HideCloth.SHEETS[k][0]
			if b == nm or (k > 1 and b.ends_with(nm.substr(3)) and nm.begins_with("arm") == (b.begins_with("arm") or b.begins_with("fore"))):
				s = k
		var w: int = HideCloth.SHEETS[s][1]
		var h: int = HideCloth.SHEETS[s][2]
		var top: Vector3 = pt.axis[first[s]]
		var low: float = pt.axis[first[s] + w * (h - 1)].y
		var root := _root(b)
		for q in mesh.get_surface_count():
			var ar := mesh.surface_get_arrays(q)
			var ps: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
			var cs: PackedColorArray = ar[Mesh.ARRAY_COLOR]
			var us: PackedVector2Array = ar[Mesh.ARRAY_TEX_UV]
			for i in ps.size():
				var p := ps[i] + root
				if s == 1 and int(us[i].x / 10.0) == Boxes.SKIN:
					skin += cs[i]
					skins += 1
				var x := p.x - top.x
				var u := (atan2(x, -p.z) / (PI - 0.12) + 1.0) * 0.5
				var at := first[s] + clampi(roundi((top.y - p.y) / (top.y - low) * (h - 1)), 0, h - 1) * w + clampi(roundi(u * (w - 1)), 0, w - 1)
				var r := x * x + p.z * p.z
				if r > best[at]:
					best[at] = r
					col[at] = cs[i]
	for i in total:        # nothing there: as beside it
		if best[i] == 0.0:
			col[i] = col[i - 1] if i > 0 else Color(0.5, 0.4, 0.3)
	d["skin"] = Color(skin.r / skins, skin.g / skins, skin.b / skins) if skins > 0 else Color(0.72, 0.5, 0.36)
	d["coat"] = _sheets(col, pt)
	return d.coat


static func _sheets(col: PackedColorArray, pt := {}) -> ArrayMesh:
	if pt.is_empty():
		pt = HideCloth.points(Cowboy.TRIM, Cowboy.HEAD)
	var n: int = pt.rel.size()
	if col.is_empty():
		col.resize(n)
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var nn := PackedVector3Array()
	var cu := PackedFloat32Array()
	for i in n:
		var r: Vector3 = pt.radial[i]
		uv.append(Vector2(pt.sheet[i] * 10.0 + pt.uv[i].x, pt.uv[i].y))
		uv2.append(Vector2(i, pt.rel[i]))
		nn.append(r.normalized())
		cu.append_array([r.x, r.y, r.z, float(pt.bone[i])])
	var ar := []
	ar.resize(Mesh.ARRAY_MAX)
	ar[Mesh.ARRAY_VERTEX] = pt.axis
	ar[Mesh.ARRAY_NORMAL] = nn
	ar[Mesh.ARRAY_COLOR] = col
	ar[Mesh.ARRAY_TEX_UV] = uv
	ar[Mesh.ARRAY_TEX_UV2] = uv2
	ar[Mesh.ARRAY_CUSTOM0] = cu
	ar[Mesh.ARRAY_INDEX] = HideCloth.triangles()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


# ------------------------------------------------------------------------------------- what is underneath

static func kind_of(c: Cowboy) -> String:
	return "stout" if c.T.get("belly", false) else ("gaunt" if c.type == "zombie" else "trim")


static func _profile(kind: String) -> Array:
	return {"stout": Cowboy.STOUT, "gaunt": Cowboy.GAUNT}.get(kind, Cowboy.TRIM)


## The bones' meshes of a body without skin, as Skel.cut() gives them; made once per build of body.
static func muscle(kind: String) -> Dictionary:
	if not bodies.has(kind):
		var k := 1.18 if kind == "stout" else (0.88 if kind == "gaunt" else 1.0)
		bodies[kind] = Skel.cut({"body": _trunk(_profile(kind)), "head": _head(), "hat": [], "leg": _leg(k), "arm_l": _arm(-1.0, k), "arm_r": _arm(1.0, k)})
	return bodies[kind]


## A long muscle: thin ends, a belly in the middle. pts: [x, y, z, width, depth] of the belly's path.
static func _belly(pts: Array, col: Color, sides := 6) -> Array:
	return Boxes.loft(pts, col, Boxes.MUSCLE, 2.2, sides)


static func _trunk(prof0: Array) -> Array:
	var prof := []
	for r: Array in prof0:
		prof.append([r[0], float(r[1]) * 0.93, float(r[2]) * 0.91, r[3]])
	var g := Skel.girth(prof, 0.89)
	var on := func(y: float, x: float, out: float) -> Vector3: return Skel.spot(prof, y, Skel.angle_at(prof, y, x), out)
	var l := [
		Skel.open(Skel.trunk(prof, DEEP, Boxes.MUSCLE, 12)),
		Skel.open(Boxes.loft([[0, 0.885, g.z, g.x, g.y], [0, 0.835, g.z * 0.6, 0.335, 0.2], [0, 0.775, 0.0, 0.29, 0.17], [0, 0.735, 0.0, 0.17, 0.11]], DEEP, Boxes.MUSCLE, 2.6, 12), 2),
		# the neck: a core and the two cords down to the collarbones
		Skel.open(Boxes.loft([[0, 1.32, 0.004, 0.1, 0.105], [0, 1.43, -0.004, 0.09, 0.1]], DEEP, Boxes.MUSCLE, 2.0, 8)),
		Skel.strip(prof, [[1.31, 0.0, 0.012], [1.22, 0.0, 0.009], [1.1, 0.0, 0.006], [0.9, 0.0, 0.007]], 0.006, GRISTLE, Boxes.MUSCLE),
		Skel.strip(prof, [[1.34, 0.0, 0.014], [1.1, 0.0, 0.01], [0.9, 0.0, 0.012]], 0.007, GRISTLE, Boxes.MUSCLE, true),
		# hip band of sinew
		Skel.strap(prof, 0.878, 0.022, 0.005, Boxes.dark(GRISTLE, 0.8), 0.0, -0.012, 12, Boxes.MUSCLE, 0.005),
	]
	for sd: float in [-1.0, 1.0]:
		l.append(_belly([[sd * 0.018, 1.335, -0.055, 0.014, 0.014], [sd * 0.034, 1.38, -0.045, 0.026, 0.024], [sd * 0.05, 1.44, -0.005, 0.018, 0.02]], LIGHT))
		# collarbone and the shoulder's slope behind it
		l.append(_belly([[sd * 0.02, 1.33, -0.07, 0.016, 0.014], [sd * 0.1, 1.345, -0.07, 0.016, 0.014], [sd * 0.19, 1.345, -0.03, 0.016, 0.014]], SINEW, 5))
		l.append(_belly([[sd * 0.03, 1.42, 0.03, 0.03, 0.03], [sd * 0.09, 1.365, 0.03, 0.07, 0.05], [sd * 0.18, 1.345, 0.015, 0.05, 0.035]], RED))
		# the breast: three bundles fanning out from the breastbone to the arm
		for q: Array in [[1.285, 1.315, 0.05], [1.235, 1.29, 0.055], [1.185, 1.262, 0.05]]:
			var a: Vector3 = on.call(q[0], sd * 0.02, -0.006)
			var b: Vector3 = on.call(lerpf(q[0], q[1], 0.45), sd * 0.1, 0.0)
			var c: Vector3 = on.call(q[1], sd * 0.19, -0.012)
			l.append(_belly([[a.x, a.y, a.z, 0.016, 0.03], [b.x, b.y, b.z, 0.034, q[2]], [c.x, c.y, c.z, 0.02, 0.022]], RED if q[0] == 1.235 else LIGHT, 7))
		# the belly's blocks, with the sinew under them showing between
		for y: float in [1.118, 1.052, 0.984]:
			var p: Vector3 = on.call(y, sd * 0.042, -0.004)
			l.append(Boxes.loft([[p.x, p.y + 0.029, p.z + 0.004, 0.05, 0.016], [p.x, p.y + 0.015, p.z, 0.066, 0.03], [p.x, p.y - 0.015, p.z, 0.066, 0.03], [p.x, p.y - 0.029, p.z + 0.004, 0.05, 0.016]], RED, Boxes.MUSCLE, 3.0, 7))
		l.append(Skel.strip(prof, [[1.15, sd * 0.045, 0.036], [0.93, sd * 0.045, 0.036]], 0.003, Boxes.dark(GRISTLE, 0.8), Boxes.MUSCLE))
		# ribs: bands slanting round the side
		for k in 4:
			var y0 := 1.17 - k * 0.05
			var rib := []
			for u: float in [0.0, 0.5, 1.0]:
				var p := Skel.spot(prof, y0 + 0.045 * u, sd * lerpf(0.95, 1.95, u), 0.0)
				rib.append([p.x, p.y, p.z, 0.02 if u != 0.5 else 0.028, 0.02 if u != 0.5 else 0.03])
			l.append(_belly(rib, LIGHT if k % 2 == 0 else RED, 5))
		# the back: a broad wing, and a cord either side of the spine
		l.append(Skel.strip(prof, [[1.28, sd * 0.12, 0.06], [1.16, sd * 0.11, 0.055], [1.02, sd * 0.07, 0.03]], 0.007, RED, Boxes.MUSCLE, true))
		l.append(Skel.strip(prof, [[1.1, sd * 0.036, 0.018], [0.9, sd * 0.04, 0.022]], 0.012, LIGHT, Boxes.MUSCLE, true))
	return l


static func _head() -> Array:
	var prof := []
	for r: Array in Cowboy.HEAD:
		prof.append([r[0], float(r[1]) * 0.93, float(r[2]) * 0.93, r[3]])
	var l := [
		Skel.open(Skel.trunk(prof, RED, Boxes.MUSCLE, 12, 2.7), 2),
		# a cap of sinew over the skull
		Skel.open(Boxes.loft([[0, 1.622, 0.006, 0.192, 0.21], [0, 1.648, 0.008, 0.148, 0.162], [0, 1.664, 0.008, 0.06, 0.07]], Boxes.dark(SINEW, 0.86), Boxes.MUSCLE, 2.6, 12), 2),
		# where the nose was, and bare teeth
		Boxes.loft([[0, 1.548, -0.098, 0.014, 0.012], [0, 1.515, -0.108, 0.022, 0.012], [0, 1.496, -0.106, 0.03, 0.01]], Color(0.12, 0.02, 0.02), 0, 2.2, 6),
		Boxes.loft([[0, 1.55, -0.1, 0.018, 0.02], [0, 1.53, -0.112, 0.012, 0.014]], SINEW, Boxes.MUSCLE, 2.2, 5),
		Boxes.loft([[-0.05, 1.45, -0.082, 0.02, 0.05], [-0.025, 1.452, -0.103, 0.02, 0.05], [0.025, 1.452, -0.103, 0.02, 0.05], [0.05, 1.45, -0.082, 0.02, 0.05]], Color(0.1, 0.015, 0.015), 0, 3.0, 6),
	]
	for y: float in [1.4635, 1.439]:
		for k in 6:
			var x := (k - 2.5) * 0.0155
			l.append(Boxes.loft([[x, y + 0.0095, -0.108 + absf(x) * 0.3, 0.0128, 0.016], [x, y - 0.0095, -0.108 + absf(x) * 0.3, 0.0115, 0.014]], TOOTH, 0, 4.0, 4))
	for sd: float in [-1.0, 1.0]:
		# a ring of muscle round a lidless eye
		l.append(_belly([[sd * 0.012, 1.552, -0.1, 0.02, 0.018], [sd * 0.05, 1.562, -0.101, 0.024, 0.024], [sd * 0.088, 1.543, -0.08, 0.02, 0.018]], LIGHT, 5))
		l.append(Skel.open(Boxes.loft([[sd * 0.046, 1.522, -0.084, 0.05, 0.05], [sd * 0.046, 1.522, -0.103, 0.044, 0.044], [sd * 0.046, 1.522, -0.113, 0.024, 0.024]], Color(0.92, 0.88, 0.8), 0, 2.0, 9), 2))
		l.append(Skel.open(Boxes.loft([[sd * 0.045, 1.521, -0.108, 0.019, 0.019], [sd * 0.045, 1.521, -0.1165, 0.015, 0.015]], Color(0.1, 0.07, 0.05), 0, 2.0, 7), 2))
		# cheek: strands from the cheekbone to the mouth and the jaw
		l.append(_belly([[sd * 0.088, 1.51, -0.066, 0.02, 0.02], [sd * 0.074, 1.485, -0.088, 0.022, 0.022], [sd * 0.054, 1.462, -0.098, 0.012, 0.012]], LIGHT, 5))
		l.append(_belly([[sd * 0.098, 1.505, -0.03, 0.02, 0.05], [sd * 0.096, 1.46, -0.03, 0.026, 0.06], [sd * 0.078, 1.42, -0.032, 0.02, 0.04]], RED, 6))
		l.append(_belly([[sd * 0.09, 1.6, 0.0, 0.016, 0.1], [sd * 0.099, 1.56, 0.0, 0.022, 0.08], [sd * 0.098, 1.515, -0.012, 0.014, 0.03]], LIGHT, 6))
	return l


static func _arm(sd: float, k: float) -> Array:
	return [
		Skel.open(Boxes.loft([[-0.02 * sd, 0.0, 0, 0.08 * k, 0.08 * k], [0, -0.08, 0, 0.088 * k, 0.09 * k], [0, -0.2, 0.002, 0.08 * k, 0.084 * k], [0, -0.26, 0, 0.076 * k, 0.078 * k], [0, -0.32, 0, 0.078 * k, 0.08 * k], [0, -0.44, 0, 0.05 * k, 0.054 * k]], DEEP, Boxes.MUSCLE, 2.2, 8), 1),
		# shoulder cap in three heads, biceps, triceps
		_belly([[-0.03 * sd, 0.012, -0.022, 0.04, 0.04], [0.012 * sd, -0.03, -0.034 * k, 0.056 * k, 0.05 * k], [0.02 * sd, -0.11, -0.012, 0.02, 0.02]], LIGHT, 7),
		_belly([[-0.024 * sd, 0.022, 0.004, 0.05, 0.05], [0.026 * sd, -0.03, 0.004, 0.06 * k, 0.058 * k], [0.03 * sd, -0.12, 0.0, 0.02, 0.02]], RED, 7),
		_belly([[-0.03 * sd, 0.01, 0.028, 0.04, 0.04], [0.01 * sd, -0.035, 0.036 * k, 0.054 * k, 0.05 * k], [0.02 * sd, -0.11, 0.016, 0.02, 0.02]], LIGHT, 7),
		_belly([[-0.004 * sd, -0.05, -0.028, 0.024, 0.02], [-0.004 * sd, -0.13, -0.036 * k, 0.062 * k, 0.05 * k], [0, -0.21, -0.028, 0.03, 0.022], [0, -0.235, -0.028, 0.014, 0.012]], RED, 8),
		_belly([[0.004 * sd, -0.05, 0.03, 0.028, 0.022], [0.004 * sd, -0.12, 0.036 * k, 0.064 * k, 0.046 * k], [0, -0.21, 0.034, 0.024, 0.014]], LIGHT, 8),
		# forearm: two bundles that run out in sinews to the wrist
		_belly([[0.02 * sd, -0.262, -0.014, 0.026, 0.03], [0.028 * sd, -0.32, -0.014, 0.038 * k, 0.05 * k], [0.018 * sd, -0.4, -0.012, 0.018, 0.022]], LIGHT, 7),
		_belly([[-0.018 * sd, -0.262, 0.01, 0.026, 0.03], [-0.026 * sd, -0.325, 0.01, 0.036 * k, 0.05 * k], [-0.014 * sd, -0.405, 0.008, 0.016, 0.02]], RED, 7),
		_belly([[0.018 * sd, -0.385, -0.014, 0.01, 0.01], [0.022 * sd, -0.49, -0.008, 0.009, 0.009]], SINEW, 4),
		_belly([[-0.012 * sd, -0.39, -0.018, 0.01, 0.01], [-0.004 * sd, -0.475, -0.024, 0.009, 0.009]], SINEW, 4),
	] + _hand(sd, k)


static func _hand(sd: float, k: float) -> Array:
	var h := Cowboy.hand_parts(sd, RED, 0.92 * k)
	for e: Array in h:
		e[5] = Boxes.MUSCLE
	return h


static func _leg(k: float) -> Array:
	return [
		Skel.open(Boxes.loft([[0, 0.04, 0, 0.12 * k, 0.14 * k], [0, -0.05, 0, 0.142 * k, 0.156 * k], [0, -0.2, -0.002, 0.13 * k, 0.144 * k], [0, -0.33, -0.004, 0.104 * k, 0.116 * k], [0, -0.39, 0, 0.1 * k, 0.11 * k], [0, -0.48, 0.006, 0.098 * k, 0.108 * k], [0, -0.62, 0.004, 0.068, 0.076], [0, -0.76, 0.0, 0.064, 0.08]], DEEP, Boxes.MUSCLE, 2.2, 8), 1),
		# thigh: the long one down the middle, one either side above the knee, hamstrings behind
		_belly([[0, 0.02, -0.052, 0.03, 0.03], [0, -0.12, -0.062 * k, 0.062 * k, 0.05 * k], [0, -0.26, -0.052 * k, 0.05 * k, 0.034 * k], [0, -0.325, -0.05, 0.02, 0.014]], LIGHT, 8),
		_belly([[0.046, -0.02, -0.02, 0.03, 0.04], [0.054 * k, -0.17, -0.03, 0.05 * k, 0.07 * k], [0.032, -0.3, -0.038, 0.03, 0.03], [0.02, -0.335, -0.04, 0.012, 0.012]], RED, 8),
		_belly([[-0.046, -0.06, -0.016, 0.03, 0.04], [-0.052 * k, -0.2, -0.026, 0.046 * k, 0.066 * k], [-0.034, -0.31, -0.036, 0.036, 0.034], [-0.022, -0.342, -0.036, 0.012, 0.012]], RED, 8),
		_belly([[0.022, -0.02, 0.056, 0.05, 0.03], [0.026, -0.17, 0.062 * k, 0.056 * k, 0.044 * k], [0.034, -0.34, 0.044, 0.018, 0.016]], RED, 7),
		_belly([[-0.024, -0.02, 0.056, 0.05, 0.03], [-0.026, -0.17, 0.062 * k, 0.054 * k, 0.044 * k], [-0.034, -0.34, 0.044, 0.018, 0.016]], LIGHT, 7),
		# kneecap and its sinew, shin bone, the two heads of the calf and the heel's cord
		Boxes.loft([[0, -0.345, -0.05, 0.03, 0.012], [0, -0.362, -0.056, 0.044, 0.026], [0, -0.38, -0.052, 0.028, 0.014]], SINEW, Boxes.MUSCLE, 2.2, 7),
		_belly([[0, -0.385, -0.05, 0.018, 0.012], [-0.006, -0.45, -0.05, 0.015, 0.014], [-0.006, -0.72, -0.034, 0.012, 0.012]], SINEW, 5),
		_belly([[0.026, -0.4, -0.022, 0.024, 0.03], [0.034, -0.48, -0.022, 0.036 * k, 0.046 * k], [0.022, -0.64, -0.022, 0.014, 0.016]], LIGHT, 6),
		_belly([[0.022, -0.385, 0.036, 0.03, 0.026], [0.028, -0.475, 0.05 * k, 0.05 * k, 0.046 * k], [0.014, -0.59, 0.036, 0.018, 0.016]], RED, 7),
		_belly([[-0.022, -0.385, 0.036, 0.03, 0.026], [-0.027, -0.49, 0.05 * k, 0.048 * k, 0.046 * k], [-0.012, -0.61, 0.036, 0.018, 0.016]], LIGHT, 7),
		_belly([[0, -0.58, 0.04, 0.02, 0.012], [0, -0.69, 0.04, 0.014, 0.014], [0, -0.79, 0.052, 0.022, 0.02]], SINEW, 5),
		# foot
		Boxes.loft([[0, -0.805, 0.062, 0.04, 0.05], [0, -0.795, 0.035, 0.066, 0.076], [0, -0.785, -0.02, 0.068, 0.082], [0, -0.805, -0.08, 0.08, 0.05], [0, -0.814, -0.125, 0.07, 0.03]], RED, Boxes.MUSCLE, 2.6, 8),
		_belly([[0.012, -0.748, -0.03, 0.01, 0.01], [0.02, -0.784, -0.085, 0.009, 0.009], [0.026, -0.806, -0.13, 0.008, 0.008]], SINEW, 4),
		_belly([[-0.008, -0.748, -0.03, 0.01, 0.01], [-0.014, -0.784, -0.085, 0.009, 0.009], [-0.018, -0.806, -0.13, 0.008, 0.008]], SINEW, 4),
	]
