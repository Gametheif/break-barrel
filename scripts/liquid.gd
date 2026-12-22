class_name Liquid
extends Node3D
## Blood as a liquid: a small droplet simulation (one node, created on first use).
##
## Each drop has a position, velocity and radius (its volume is r^3).
##  - In flight: gravity and air drag (small drops slow down sooner), and cohesion: drops that fly
##    close together drag each other's velocity together (viscosity) and merge when they touch,
##    so a jet stays a stream and breaks up into drops as it spreads.
##  - Hitting a surface: a fast drop splashes (smaller drops thrown along the surface) and leaves a
##    stain stretched the way it was moving. On the ground the rest joins a puddle that spreads out
##    to fit the blood it holds. On a wall a big enough drop sticks and runs down in fits and starts, drawing one
##    thin trickle behind it (Marks.RUN) and losing blood as it goes, until it is too small to move (or runs off
##    an edge and falls).
## Drawn as one MultiMesh of glossy drops stretched along their motion.
##
## Two liquids: kind 0 is blood, kind 1 lamp oil (the Kindling Coach). Oil does not pool or stain red:
## where it lands it soaks in as a dark wet patch and leaves fuel for fire.gd, and it also wets the
## outlaws it hits, so they go up when fire reaches them.

const MAX := 2500
const GRAV := Vector3(0, -9.8, 0)
const DRAG := 0.0014           # terminal speed ~6 m/s for a 5 mm drop
const CELL := 0.05             # cohesion neighbourhood
const MASK := 1 | 8             # G.L_WORLD | G.L_PROP
const THICK := 0.001           # puddle depth: area = volume / THICK
const VIS := 3.0               # drawn bigger than simulated so small drops still read on screen

static var inst = null         # untyped: a scene reload frees it

var P := PackedVector3Array()
var V := PackedVector3Array()
var N := PackedVector3Array()   # surface normal while running down a wall
var R := PackedFloat32Array()
var A := PackedFloat32Array()   # age
var T := PackedFloat32Array()   # distance run since the last trail mark (in flight: bounces so far)
var S := PackedInt32Array()     # 0 flying, 1 running down a surface
var K := PackedInt32Array()     # 0 blood, 1 lamp oil
var M := PackedInt64Array()     # running blood: the trickle it is drawing now (Marks id)
var B := PackedVector3Array()   # where that stretch of it began
var D := PackedVector3Array()   # and which way it goes
var Q := PackedFloat32Array()   # a random number of its own
var H := PackedInt64Array()     # the stain its trickle runs out of (Marks id)
var L := PackedFloat32Array()   # how far it has run in all
const COLORS := [Color(0.5, 0.015, 0.012), Color(0.5, 0.36, 0.1)]
const RUN_COL := Color(0.6, 0.025, 0.02)
const RUN_DEEP := 0.4           # (rock and logs are not flat: what you see lies up to 20 cm off what you hit)
const RUN_VIS := 1.1            # running drops are drawn less enlarged than flying ones
const RUN_MAX := 0.015          # and never wider than this, m
var puddles: Array = []         # [mark or null, pos, volume, radius]: a wet spot shows once enough lands
const POOL_MIN := 9e-7          # m^3 (about one 6 mm drop) before a wet spot shows as a pool
var stains: Array = []          # recent stains [where, size, mark id], so one spot is not stained twice
var emitters: Array = []        # pulsing streams
var mm: MultiMesh



static func sim() -> Liquid:
	if inst == null or not is_instance_valid(inst):
		var l := Liquid.new()
		G.main.add_child(l)
		inst = l
	return inst


## n drops leaving pos along dir (spread in degrees), up to speed m/s. size scales the drops.
static func spray(pos: Vector3, dir: Vector3, n: int, speed: float, spread := 35.0, size := 1.0, kind := 0) -> void:
	var l := sim()
	var d := dir.normalized() if dir.length() > 0.01 else Vector3.UP
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	var x := up.cross(d).normalized()
	var y := d.cross(x)
	var tn := tan(deg_to_rad(clampf(spread, 1.0, 89.0)))
	for i in (ceili(n * Gfx.steady) if kind == 1 else n):   # (fewer drops of oil carry more fuel each: _oil)
		var a := randf() * TAU
		var m := tn * sqrt(randf())
		var dd := (d + (x * cos(a) + y * sin(a)) * m).normalized()
		if spread >= 90.0:
			dd = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
		var r := lerpf(0.0035, 0.011, randf() * randf()) * size
		if randf() < 0.08:
			r *= 1.6
		l.add(pos + dd * randf_range(0.0, 0.05), dd * speed * randf_range(0.35, 1.0), r, kind)


## A pulsing jet (a cut artery): where() and aim() give its position and direction each tick
## (return Vector3.INF from where() to stop it).
static func stream(where: Callable, aim: Callable, speed: float, dur: float, rate := 140.0) -> void:
	sim().emitters.append([where, aim, speed, dur, rate, 0.0, 0.0])


## Removes every drop, jet and pool (tests).
func clear() -> void:
	# (packed arrays are copied when put in an Array, so each is cleared by name)
	P.clear(); V.clear(); N.clear(); R.clear(); A.clear(); T.clear(); S.clear(); K.clear()
	M.clear(); B.clear(); D.clear(); Q.clear(); H.clear(); L.clear()
	emitters.clear()
	for pd in puddles:
		if pd[0] != null:
			Marks.of("pool").remove(pd[0])
	puddles.clear()


const OIL_ROOM := 260


## Lamp oil leaves a stain and fuel. The gun must burn as well in every graphics mode, however few drops it sprays.
static func _oil(p: Vector3, n: Vector3, size: float, along: Vector3, fuel: float) -> void:
	Fire.sim().soak(p, n, size / sqrt(Gfx.steady), along, fuel / Gfx.steady)


func add(p: Vector3, v: Vector3, r: float, kind := 0) -> void:
	if P.size() >= mini(MAX, Gfx.drops + (OIL_ROOM if kind == 1 else 0)):   # (blood must never leave the oil gun dry)
		return
	P.append(p)
	V.append(v)
	N.append(Vector3.UP)
	R.append(r)
	A.append(0.0)
	T.append(0.0)
	S.append(0)
	K.append(kind)
	M.append(0)
	B.append(p)
	D.append(Vector3.DOWN)
	Q.append(randf())
	H.append(0)
	L.append(0.0)


func _kill(i: int) -> void:
	var last := P.size() - 1
	P[i] = P[last]; V[i] = V[last]; N[i] = N[last]; R[i] = R[last]; A[i] = A[last]; T[i] = T[last]; S[i] = S[last]; K[i] = K[last]
	M[i] = M[last]; B[i] = B[last]; D[i] = D[last]; Q[i] = Q[last]; H[i] = H[last]; L[i] = L[last]
	P.resize(last); V.resize(last); N.resize(last); R.resize(last); A.resize(last); T.resize(last); S.resize(last); K.resize(last)
	M.resize(last); B.resize(last); D.resize(last); Q.resize(last); H.resize(last); L.resize(last)


func _ready() -> void:
	top_level = true
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	var sp := SphereMesh.new()
	sp.radius = 0.5
	sp.height = 1.0
	sp.radial_segments = 8
	sp.rings = 4
	mm.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.12
	mat.metallic_specular = 0.8
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.layers = 2                   # stains never land on the drops themselves
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 1000.0   # the drops are everywhere; never cull the whole set
	add_child(mi)



func _physics_process(dt: float) -> void:
	_emit(dt)
	_cohesion(dt)
	var i := 0
	while i < P.size():
		A[i] += dt
		var alive := _step_fly(i, dt) if S[i] == 0 else _step_run(i, dt)
		if not alive or A[i] > (6.0 if S[i] == 0 else 16.0):
			_kill(i)
		else:
			i += 1
	_grow_puddles(dt)


func _process(_dt: float) -> void:
	var n := P.size()
	mm.visible_instance_count = n
	for i in n:
		var r := R[i] * 2.0 * VIS * (0.45 if K[i] == 1 else 1.0)   # oil: a fine spray, thinner drops
		var b: Basis
		if S[i] == 0:
			var v := V[i]
			var sp := v.length()
			var ax := v / sp if sp > 0.01 else Vector3.UP
			var side := Vector3.UP if absf(ax.y) < 0.95 else Vector3.RIGHT
			var bx := side.cross(ax).normalized()
			# stretched along its motion (what the eye sees of a fast drop) and a little thinner
			b = Basis(bx * r * 0.9, ax * (r + minf(sp * 0.018, 0.22)), ax.cross(bx) * r * 0.9)
		else:   # a bead flattened on the wall, longer down the run
			var nn := N[i]
			var dn := D[i]
			r = R[i] * 2.7 if K[i] == 1 else 0.0001   # (blood: the bead is drawn with its trickle, by the shader)
			b = Basis(nn.cross(dn) * r, dn * r * 1.5, nn * r * 0.4)
		mm.set_instance_transform(i, Transform3D(b, P[i]))
		mm.set_instance_color(i, COLORS[K[i]])


func _emit(dt: float) -> void:
	var k := 0
	while k < emitters.size():
		var e: Array = emitters[k]
		e[5] += dt
		var where: Callable = e[0]
		var aim: Callable = e[1]
		if e[5] > e[3] or not where.is_valid() or not aim.is_valid():
			emitters.remove_at(k)
			continue
		var p: Vector3 = where.call()
		if p == Vector3.INF:
			emitters.remove_at(k)
			continue
		var d: Vector3 = aim.call()
		# heartbeat: strong pulses that weaken as the pressure drops
		var t: float = e[5]
		var dur: float = e[3]
		var beat := sin(t * TAU * 1.7)
		var pulse: float = (0.25 + 0.75 * beat * beat * float(beat > 0.0)) * (1.0 - 0.6 * t / dur)
		e[6] += float(e[4]) * Gfx.steady * pulse * dt
		var sp: float = e[2] * (0.4 + 0.6 * pulse)
		while e[6] >= 1.0:
			e[6] -= 1.0
			var j := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.06
			add(p + j * 0.2, (d + j).normalized() * sp * randf_range(0.85, 1.0), randf_range(0.003, 0.006))
		k += 1


## Drops flying close together pull their velocities together and merge when they touch.
func _cohesion(dt: float) -> void:
	var cells := {}
	for i in P.size():
		if S[i] != 0:
			continue
		var c := Vector3i((P[i] / CELL).floor())
		if cells.has(c):
			(cells[c] as Array).append(i)
		else:
			cells[c] = [i]
	var dead := {}
	for c in cells:
		var ids: Array = cells[c]
		if ids.size() < 2:
			continue
		var mean := Vector3.ZERO
		var w := 0.0
		for i in ids:
			var vol := R[i] * R[i] * R[i]
			mean += V[i] * vol
			w += vol
		mean /= w
		var relax := minf(1.0, 6.0 * dt)   # viscosity
		for i in ids:
			V[i] = V[i].lerp(mean, relax)
		for a in ids.size():
			var i: int = ids[a]
			if dead.has(i):
				continue
			for b in range(a + 1, ids.size()):
				var j: int = ids[b]
				if dead.has(j):
					continue
				if K[i] == K[j] and P[i].distance_to(P[j]) < (R[i] + R[j]) * 1.6 and V[i].distance_to(V[j]) < 2.0:
					# coalesce: volume and momentum kept
					var vi := R[i] * R[i] * R[i]
					var vj := R[j] * R[j] * R[j]
					P[i] = (P[i] * vi + P[j] * vj) / (vi + vj)
					V[i] = (V[i] * vi + V[j] * vj) / (vi + vj)
					R[i] = pow(vi + vj, 1.0 / 3.0)
					dead[j] = true
	if dead.size() > 0:
		var ids := dead.keys()
		ids.sort()
		ids.reverse()
		for j in ids:
			_kill(j)


func _step_fly(i: int, dt: float) -> bool:
	var v := V[i]
	var sp := v.length()
	v += GRAV * dt - v * sp * DRAG / R[i] * dt
	V[i] = v
	var p := P[i]
	var to := p + v * dt
	# oil also lands on outlaws (and soaks them); blood flies past them
	var h := G.ray(p, to + v.normalized() * R[i], MASK | (G.L_ENEMY | G.L_RAG if K[i] == 1 else 0))
	if h:
		var hc: Object = h.collider
		if hc is Cowboy:
			(hc as Cowboy).oil += R[i] * R[i] * R[i] * 4.19
			return false
		if hc is RagPart:
			return false
		return _impact(i, h.position, h.normal)
	P[i] = to
	return true


## Returns whether the drop lives on (as a bead running down a wall).
func _impact(i: int, at: Vector3, n: Vector3) -> bool:
	var v := V[i]
	var vn := v.dot(n)
	var s := -vn
	var vt := v - n * vn
	var r := R[i]
	var p := at + n * 0.003
	if K[i] == 1:   # oil soaks in where it hits (fuel), and bounces once on to a second spot
		_oil(p, n, clampf(r * 30.0 * (1.0 + s * 0.05), 0.1, 0.7), vt, r * r * r * 4.19 * 0.5)
		if T[i] < 1.0 and s > 1.0:
			T[i] = 1.0
			V[i] = vt * 0.6 + n * s * 0.35
			if randf() < 0.3:   # 30%: glances off some random way instead (same speed), always away from the surface
				var rd := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
				if rd.dot(n) < 0.0:
					rd -= n * 2.0 * rd.dot(n)
				V[i] = rd * V[i].length()
			P[i] = p + n * 0.01
			return true
		return n.y <= 0.7 and n.y >= -0.5 and r > 0.0055 and _start_run(i, p, n, r)
	# a fast drop splashes: a crown of smaller drops thrown out along the surface
	if s > 3.0 and r > 0.0035 and P.size() < mini(MAX, Gfx.drops) - 8:
		var m := clampi(int(s * 0.9), 2, 6)
		var rc := r * 0.45
		var left := r * r * r - m * rc * rc * rc
		var t1 := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		var t2 := n.cross(t1)
		for k in m:
			var a := randf() * TAU
			var out := (t1 * cos(a) + t2 * sin(a))
			add(p + n * 0.01, vt * 0.45 + out * s * randf_range(0.2, 0.45) + n * s * randf_range(0.1, 0.3), rc * randf_range(0.8, 1.2), K[i])
		r = pow(maxf(left, 0.0), 1.0 / 3.0)
	var blot := _stain(p, n, r, s, vt)
	if r < 0.0025:
		return false
	if n.y > 0.7:   # floor: the blood gathers into a puddle
		_pool(p, r * r * r)
		return false
	if n.y < -0.5:   # ceiling: drips straight back down
		P[i] = p + n * 0.01
		V[i] = Vector3.ZERO
		R[i] = r * 0.8
		return r > 0.004
	if r < 0.0055:   # too small to run: just the stain
		return false
	# a trickle always runs out of a stain: its own, unless this spot is well inside another
	H[i] = blot if blot > 0 else Fx.splat(p, n, _stain_size(r, s), vt)
	return _start_run(i, p, n, r)


func _start_run(i: int, p: Vector3, n: Vector3, r: float) -> bool:
	S[i] = 1
	N[i] = n
	P[i] = p
	R[i] = r
	V[i] = Vector3.ZERO
	T[i] = 0.0
	A[i] = 0.0
	M[i] = 0
	L[i] = 0.0
	_next_stretch(i)
	return true


## A trickle is drawn as straight stretches, each a little off the last: down, with a slight lean.
func _next_stretch(i: int) -> void:
	var n := N[i]
	var down := (GRAV - n * GRAV.dot(n)).normalized()
	B[i] = P[i]
	D[i] = (down + n.cross(down) * randf_range(-0.16, 0.16)).normalized()
	T[i] = 0.0
	if K[i] == 0:
		if M[i] > 0:
			Marks.of("blood").set_bead(M[i], 0.0)
		M[i] = Marks.of("blood").add(P[i], n, D[i], Vector3(0.01, RUN_DEEP, 0.01), Marks.RUN, Fx.blood_red(RUN_COL), 0.25, randf(), 1.0, H[i])
		_draw_stretch(i)


func _draw_stretch(i: int) -> void:
	# (it gathers: hardly wider than its trail as it leaves the stain, a drop a hand's width further down)
	var w := minf(R[i] * 2.0 * RUN_VIS, RUN_MAX) * lerpf(0.5, 1.0, smoothstep(0.0, 0.08, L[i]))
	var a := B[i] - D[i] * w * 0.5
	var b := P[i] + D[i] * w * 0.5
	Marks.of("blood").move(M[i], (a + b) * 0.5, N[i], D[i], Vector3(a.distance_to(b), RUN_DEEP, w))


## A bead on a wall runs down it: it creeps, lets go, and slows again, leaving a thin trickle and losing blood as it goes.
func _step_run(i: int, dt: float) -> bool:
	var n := N[i]
	if (GRAV - n * GRAV.dot(n)).length() < 0.5:
		return false
	var r := R[i]
	var sp := clampf((r - 0.0042) * 85.0, 0.0, 0.5)
	if sp < 0.012:
		return false   # stuck: the trickle ends here, in a drop
	var t := A[i] * (1.4 + Q[i]) + Q[i] * 20.0
	var go := sin(t) * 0.6 + sin(t * 2.7) * 0.4
	sp *= 0.12 + 1.1 * maxf(go, 0.0)
	var dir := D[i]
	var p := P[i]
	var step := dir * sp * dt
	# reaching a floor or ledge below: join the puddle there
	var below := G.ray(p, p + step + dir * 0.02, MASK)
	if below and below.normal.y > 0.7:
		if K[i] == 1:
			_oil(below.position, below.normal, r * 30.0, dir, r * r * r * 4.19)
		else:
			_pool(below.position, r * r * r)
		return false
	p += step
	# off the edge of the wall: falls as a drop again
	if not G.ray(p + n * 0.03, p - n * 0.05, MASK):
		S[i] = 0
		V[i] = dir * sp
		P[i] = p
		A[i] = 0.0
		return true
	P[i] = p
	T[i] += sp * dt
	L[i] += sp * dt
	if K[i] == 1:
		if T[i] > 0.03:
			T[i] = 0.0
			_oil(p - n * 0.003, n, r * 12.0, dir, r * r * r * 0.15)
			R[i] = r * 0.965
		return true
	if not Marks.of("blood").has(H[i]):
		return false   # its stain was cleared away, and the trickle with it
	R[i] = r * exp(-sp * dt * 1.1)
	if T[i] > 0.09 + 0.16 * Q[i]:
		_next_stretch(i)
	else:
		_draw_stretch(i)
	return true

func _stain_size(r: float, s: float) -> float:
	return clampf(r * 24.0 * (1.0 + s * 0.12), 0.08, 0.6)


## Returns the stain this spot lies well inside of (a new one, or one already there), or 0.
func _stain(p: Vector3, n: Vector3, r: float, s: float, vt: Vector3) -> int:
	if r < 0.0018:
		return 0
	var size := _stain_size(r, s)
	var near := false
	for q: Array in stains:
		var d := (q[0] as Vector3).distance_to(p)
		if d < float(q[1]) * 0.07 and Marks.of("blood").has(q[2]):
			return q[2]
		near = near or d < size * 0.3
	if near:
		return 0
	var id := Fx.splat(p, n, size, vt)
	stains.append([p, size, id])
	if stains.size() > 600:
		stains.pop_front()
	return id


func _pool(p: Vector3, vol: float) -> void:
	var vol_m3 := vol * 4.19   # 4/3 pi r^3
	var best = null
	var bd := 1e9
	for pd in puddles:
		var d := (pd[1] as Vector3).distance_to(p)
		if d < maxf(0.35, float(pd[3]) * 1.2) and d < bd and absf((pd[1] as Vector3).y - p.y) < 0.15:
			best = pd
			bd = d
	if best == null:
		if puddles.size() >= 200:
			var old: Array = puddles.pop_front()
			if old[0] != null:
				Marks.of("pool").remove(old[0])
		best = [null, p, 0.0, 0.01]
		puddles.append(best)
	best[2] = float(best[2]) + vol_m3
	if best[0] == null and float(best[2]) >= POOL_MIN:   # enough blood here: it shows as a pool
		best[0] = Marks.of("pool").add(best[1], Vector3.UP, Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)), Vector3(0.02, POOL_DEEP, 0.02), Marks.POOL, Fx.blood_red(Color(1.25, 1.0, 1.0)), 0.14)
		best.append(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)))   # which way round it lies


const POOL_DEEP := 0.16

## Puddles spread out (quickly, then slower) to the area their blood covers.
func _grow_puddles(dt: float) -> void:
	for pd in puddles:
		if pd[0] == null:
			continue
		var target := clampf(sqrt(float(pd[2]) / THICK / PI), 0.05, 1.2)
		var cur: float = pd[3]
		if cur < target:
			cur = minf(target, cur + (target - cur) * dt * 2.5 + 0.02 * dt)
			pd[3] = cur
			Marks.of("pool").move(pd[0], pd[1], Vector3.UP, pd[4], Vector3(cur * 2.0, POOL_DEEP, cur * 2.0))


## A pool: round blot with a few lobes, darker in the middle where it is deeper.
static func puddle_image() -> Image:
	var img := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	var lobes: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for k in 7:
		var a := rng.randf() * TAU
		var d := rng.randf_range(10, 26)
		lobes.append(Vector3(64 + cos(a) * d, 64 + sin(a) * d, rng.randf_range(18, 30)))
	lobes.append(Vector3(64, 64, 40))
	for y in 128:
		for x in 128:
			var f := 0.0
			for l in lobes:
				var dd := Vector2(x - l.x, y - l.y).length() / l.z
				f = maxf(f, 1.0 - dd)
			var a := clampf(f * 5.0, 0.0, 1.0) * 0.96
			var dark := 0.32 + 0.12 * clampf(1.0 - f * 2.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(dark, 0.012, 0.01, a))
	return img
