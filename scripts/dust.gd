class_name Dust extends MultiMeshInstance3D
## Thousands of dust motes lying on the ground (one MultiMesh, simulated on the CPU).
## Anything can kick them up with push(); shockwaves sweep them outward with shock().
## Only moving motes are simulated, so resting dust costs almost nothing.

const N := 2600
var n := N           # how many of them are in use (graphics modes)
const LIFT := 0.55   # scales every upward kick; lower = dust stays closer to the ground
const GRAV := 10.0

var p := PackedVector3Array()
var v := PackedVector3Array()
var sz := PackedFloat32Array()
var awake := PackedByteArray()
var gr := PackedFloat32Array()   # the ground under each mote (kept, so a moving mote looks it up once a step)
var shocks := []     # [centre, r0, r1, strength] added this frame
var cones := []      # [apex, dir, cos half-angle, d0, d1, strength] added this frame


func setup() -> void:
	var lv := G.level
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.instance_count = N
	var q := QuadMesh.new()
	q.material = Fx.dust_mat()
	multimesh.mesh = q
	multimesh.custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(lv.mw + 4, 28, lv.mh + 4))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.resize(N)
	v.resize(N)
	sz.resize(N)
	awake.resize(N)
	gr.resize(N)
	var i := 0
	while i < N:
		var x := randf_range(1.0, lv.mw - 1.0)
		var z := randf_range(1.0, lv.mh - 1.0)
		var h: float = lv.heights.get(Vector2i(floori(x), floori(z)), 0.0)   # what stands there
		if h >= 3.0 or (h > 0.0 and randf() < 0.7):
			continue
		gr[i] = lv.ground_at(x, z)
		p[i] = Vector3(x, h + gr[i], z)
		sz[i] = randf_range(0.05, 0.12)
		var k := randf_range(0.8, 1.1)
		multimesh.set_instance_color(i, Color(0.95 * k, 0.78 * k, 0.56 * k, randf_range(0.45, 0.85)))
		_put(i)
		i += 1


func set_count(k: int) -> void:
	n = clampi(k, 1, N)
	multimesh.visible_instance_count = n


func _put(i: int) -> void:
	multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sz[i]), p[i] + Vector3(0, sz[i] * 0.35, 0)))


func push(c: Vector3, radius: float, strength: float, up: float) -> void:
	var r2 := radius * radius
	for i in n:
		var dx := p[i].x - c.x
		var dz := p[i].z - c.z
		var q := dx * dx + dz * dz
		if q > r2 or absf(p[i].y - c.y) > 1.2:
			continue
		var d := sqrt(q) + 0.01
		var k := 1.0 - d / radius
		v[i] += Vector3(dx / d * strength * k * randf_range(0.6, 1.2), up * LIFT * k * randf_range(0.5, 1.3), dz / d * strength * k * randf_range(0.6, 1.2))
		awake[i] = 1


func shock(c: Vector3, r0: float, r1: float, k: float) -> void:
	shocks.append([c, r0, r1, k])


## A cone blast front between distances d0 and d1 from apex: dust inside the cone flies outward.
func cone_shock(apex: Vector3, dir: Vector3, cos_half: float, d0: float, d1: float, k: float) -> void:
	cones.append([apex, dir, cos_half, d0, d1, k])


func _physics_process(dt: float) -> void:
	var lv := G.level
	if lv == null:
		return
	var wx := cos(G.wind)
	var wz := sin(G.wind)
	for g in 4:   # gusts
		var j := randi() % n
		v[j] += Vector3(wx * randf_range(0.3, 1.0), randf_range(0.3, 1.0) * LIFT, wz * randf_range(0.3, 1.0))
		awake[j] = 1
	var tol := 1.5 if lv.terrain == null else 2.6     # (a ring runs up and down slopes)
	var climb := 0.01 if lv.terrain == null else 0.3  # what a mote slides up over rather than bounces off
	for s in shocks:
		var c: Vector3 = s[0]
		var r0: float = s[1] - 0.25
		var r1: float = s[2]
		var k: float = s[3]
		for i in n:
			if absf(p[i].y - c.y) > tol:
				continue
			var dx := p[i].x - c.x
			var dz := p[i].z - c.z
			var d := sqrt(dx * dx + dz * dz) + 0.01
			if d >= r0 and d < r1:
				var f := (9.0 * k + 2.0) * randf_range(0.7, 1.3)
				v[i] += Vector3(dx / d * f, (4.0 * k + 0.8) * LIFT * randf_range(0.4, 1.4), dz / d * f)
				awake[i] = 1
	shocks.clear()
	for s in cones:
		var a: Vector3 = s[0]
		var cd: Vector3 = s[1]
		var ch: float = s[2]
		var d0: float = s[3] - 0.3
		var d1: float = s[4]
		var k: float = s[5]
		for i in n:
			var w := p[i] - a
			var along := w.dot(cd)
			if along < d0 or along >= d1 or w.length() < 0.01 or w.normalized().dot(cd) < ch:
				continue
			var hz := Vector2(w.x, w.z).normalized()
			var f := (10.0 * k + 3.0) * randf_range(0.7, 1.3)
			v[i] += Vector3(hz.x * f, (3.5 * k + 0.8) * LIFT * randf_range(0.4, 1.4), hz.y * f)
			awake[i] = 1
	cones.clear()
	var ka := exp(-dt * 1.4)
	var kg := exp(-dt * 6.0)
	var hs := lv.heights
	var ty := lv.terrain.y if lv.terrain else PackedFloat32Array()   # (Terrain.at, written out below: this runs for every moving mote)
	var tn := lv.terrain.w + 1 if lv.terrain else 0
	for i in n:
		if awake[i] == 0:
			continue
		var pi := p[i]
		var vi := v[i]
		var gy := gr[i]
		var g: float = gy + hs.get(Vector2i(floori(pi.x), floori(pi.z)), 0.0)
		var over := pi.y - gy + climb   # (what stands in the way is compared from the ground here: one lookup)
		if pi.y > g + 0.001 or vi.y > 0.0:
			vi.y -= GRAV * dt
			vi.x *= ka
			vi.z *= ka
		else:
			vi.x *= kg
			vi.z *= kg
			if absf(vi.x) + absf(vi.z) < 0.02:
				v[i] = Vector3.ZERO
				awake[i] = 0
				continue
		var nx := pi.x + vi.x * dt
		if hs.get(Vector2i(floori(nx), floori(pi.z)), 0.0) > over:
			vi.x *= -0.35
		else:
			pi.x = nx
		var nz := pi.z + vi.z * dt
		if hs.get(Vector2i(floori(pi.x), floori(nz)), 0.0) > over:
			vi.z *= -0.35
		else:
			pi.z = nz
		pi.y += vi.y * dt
		var ci := floori(pi.x)
		var cj := floori(pi.z)
		if tn > 0:
			var c := cj * tn + ci
			if ci < 0 or cj < 0 or ci >= tn - 1 or c + tn + 1 >= ty.size():
				gy = lv.ground_at(pi.x, pi.z)
			else:
				var fx := pi.x - ci
				var fz := pi.z - cj
				if fx >= fz:
					gy = ty[c] + (ty[c + 1] - ty[c]) * fx + (ty[c + tn + 1] - ty[c + 1]) * fz
				else:
					gy = ty[c] + (ty[c + tn] - ty[c]) * fz + (ty[c + tn + 1] - ty[c + tn]) * fx
			gr[i] = gy
		var g2: float = gy + hs.get(Vector2i(ci, cj), 0.0)
		if pi.y < g2:
			pi.y = g2
			vi.y = -vi.y * 0.2 if vi.y < -1.5 else 0.0
		p[i] = pi
		v[i] = vi
		_put(i)
