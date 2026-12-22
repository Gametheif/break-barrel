class_name BodyAnim extends RefCounted
## How a living outlaw moves its 13 bones (Skel). Looks only: nothing in here changes where it goes, when it shoots
## or what it is hit for. Cowboy._process() calls update() once a frame.
##
## - Feet: each foot is planted on a spot of the ground (world space) and stays there until it steps; the legs reach
##   for it with two-bone IK, so feet don't slide, follow slopes, and walking sideways or backwards needs no clip.
## - Torso: hips turn towards where it walks, the chest stays on you; bob, sway, counter-twist, leaning.
## - Gun arm: while aiming, the forearm (the gun lies along it) points exactly along Cowboy.arm_a, whatever the chest
##   does; the other hand reaches for the fore-end of a long gun.
## - On top: springs knocked by hits (struck), pain, a hand on the wound, flailing, and getting up (lie).
##
## "Body frame" below: origin at the outlaw's feet (global_position), turned by its yaw, in metres before its scale.
## Every pose is worked out there, then written to the bones.

enum {PELVIS, CHEST, HEAD, ARM_L, FORE_L, ARM_R, FORE_R, LEG_L, SHIN_L, LEG_R, SHIN_R, FOOT_L, FOOT_R}   # as in Skel.BONES
const UP_BONE: Array[int] = [-1, 0, 1, 1, 3, 1, 5, 0, 7, 0, 9, 8, 10]
const THIGH := Skel.KNEE
const SHIN := Skel.ANKLE - Skel.KNEE
const SOLE := Skel.HIP_Y - Skel.ANKLE         # the ankle above the ground
const BALL := 0.1                             # the ball of the foot in front of the ankle
const UPPER := Skel.ELBOW                     # upper arm = forearm (to the fist)
const CHEST_AT := Vector3(0, Skel.WAIST - 0.9, 0)
const HIP_AT := Vector3(0.1, Skel.HIP_Y - 0.9, 0)
const SHOULDER_AT := Vector3(0.26, Skel.SHOULDER_Y - Skel.WAIST, 0)
const NECK_AT := Vector3(0, Skel.NECK - Skel.WAIST, 0)
const KNEEL_UP := 0.1                         # kneeling, the hips stay this much higher and the back bends instead
const NEAR: Array[float] = [24.0, 18.0, 12.0]   # by Gfx.mode: closer than this the feet are planted; further, a plain gait
const FAR: Array[float] = [70.0, 45.0, 30.0]    # up to here every 2nd frame; further, or off screen, every 4th
const STEP_T := 0.26                          # a step on the spot (s)
const CLUTCH_IN := 0.2

static var rng := RandomNumberGenerator.new()

var cb: Cowboy
var node: Array[Node3D] = []
var q: Array[Quaternion] = []                 # each bone's turn in its parent
var hip := Vector3(0, 0.9, 0)                 # the pelvis joint, body frame
var pq := Quaternion.IDENTITY                 # pelvis, chest: turned in the body frame
var cq := Quaternion.IDENTITY
var chest_at := Vector3.ZERO                  # the waist joint, body frame
var two := false                              # a long gun: both hands
var grip := 0.66                              # its fore-end, metres down the gun arm
var keep_hands := false                       # never lets go of the gun (the sniper)
var near := true
var wait := 0.0
var turn_n := 0

# this frame
var clock := 0.0
var sy := 0.0                                 # sin, cos of the yaw
var cy := 1.0
var sp := 0.0                                 # speed on the flat, body metres a second
var fwd := 1.0                                # how much of it is forwards (-1 .. 1)
var w := 0.0                                  # 0 standing .. 1 walking
var run := 0.0                                # 0 walking .. 1 running
var duty := 0.6                               # share of a cycle a foot is on the ground
var cycle := 1.0                              # metres per cycle (two steps)
var aims := false
var aw := 0.0                                 # 0 gun down .. 1 aiming
var pel := Vector3.ZERO                       # pelvis and chest angles (x pitch, y yaw, z roll), body frame
var che := Vector3.ZERO
# carried over
var ph := 0.0                                 # gait phase: the left foot lands at 0, the right one at 0.5
var going := false
var hy := 0.0                                 # hips turned towards where it walks
var acc := Vector3.ZERO
var vel0 := Vector3.ZERO
var air := 0.0
var sink := 0.0                               # hips lowered for the lower foot on a slope
var neck_in := 0.0                            # the neck sinks in when the back bends
var look := Vector2.ZERO                      # head: yaw, pitch
var shoulder_l := SHOULDER_AT * Vector3(-1, 1, 1)
# feet (0 left, 1 right), world space
var plant := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var from := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var step := PackedFloat32Array([-1.0, -1.0])     # -1 planted, else how far through its step
var step0 := PackedFloat32Array([0.0, 0.0])
var f_yaw := PackedFloat32Array([0.0, 0.0])
var f_yaw0 := PackedFloat32Array([0.0, 0.0])
var f_tilt := PackedFloat32Array([0.0, 0.0])     # the slope under it
var toe := PackedFloat32Array([0.0, 0.0])        # heel raised (rad) when it left the ground
var level_floor := true
var fresh := true                             # feet not placed yet
# hits: axis x angle springs (body frame), chest, neck and the two arms
var ch := Vector3.ZERO
var chv := Vector3.ZERO
var nk := Vector3.ZERO
var nkv := Vector3.ZERO
var al := Vector3.ZERO
var alv := Vector3.ZERO
var ar := Vector3.ZERO
var arv := Vector3.ZERO
var ringing := false
var pain_t := 9.0
var pain_v := Vector3.ZERO
var buckle := PackedFloat32Array([0.0, 0.0])     # seconds left, per knee
var wound_t := 9.0
var wound_len := 0.0
var hurting := 0.0                            # 0 .. 1: bent over the wound
var rw := 0.0                                 # the gun hand: 1 on a wounded left arm
var wound_on := CHEST
var wound_at := Vector3.ZERO                  # in that bone
var lw := 0.0                                 # left hand: 0 swings .. 1 at its place (gun, wound, knee)
var lhand := Vector3.ZERO                     # that place, body frame
# hits taken since the last frame (a shotgun blast is many)
var got := 0.0
var got_dir := Vector3.ZERO
var got_at := Vector3.INF
var got_most := 0.0
# out of _reach()
var ik_a := Quaternion.IDENTITY
var ik_b := 0.0
# blending: from a pose kept, and getting up
var old: Array[Quaternion] = []
var old_hip := Vector3.ZERO
var fade := 0.0
var fade_len := 1.0
var lay: Array[Quaternion] = []               # (these three: each bone turned in the body frame, not in its parent)
var lay_hip := Vector3.ZERO
var key: Array[Quaternion] = []
var mid: Array[Quaternion] = []
var key_hip := Vector3.ZERO
var face_up := false
var flail := false


func _init(c: Cowboy) -> void:
	cb = c
	for b: String in Skel.BONES:
		node.append(c.bones[b])
		q.append(Quaternion.IDENTITY)
	old = q.duplicate()
	two = c.gun_mi != null and Cowboy.EGUNS[c.T.gun].two
	clock = rng.randf() * 60.0
	turn_n = rng.randi() % 4


## Forget steps, hits and blends (it has been a ragdoll, or was moved).
func reset() -> void:
	fresh = true
	going = false
	ch = Vector3.ZERO
	chv = Vector3.ZERO
	nk = Vector3.ZERO
	nkv = Vector3.ZERO
	al = Vector3.ZERO
	alv = Vector3.ZERO
	ar = Vector3.ZERO
	arv = Vector3.ZERO
	acc = Vector3.ZERO
	vel0 = Vector3.ZERO
	buckle[0] = 0.0
	buckle[1] = 0.0
	pain_t = 9.0
	wound_t = 9.0
	hurting = 0.0
	rw = 0.0
	got = 0.0
	got_most = 0.0
	got_at = Vector3.INF
	got_dir = Vector3.ZERO
	fade = 0.0
	aw = 0.0
	air = 0.0
	hy = 0.0


## The pose it has now melts into whatever comes next over t seconds.
func melt(t: float) -> void:
	for i in 13:
		old[i] = q[i]
	old_hip = hip
	fade = t
	fade_len = t


# ------------------------------------------------------------------------------------- every frame

func update(delta: float) -> void:
	var c := cb
	aims = c._aims()
	var to := c.global_position - G.player.cam.global_position
	var dist := to.length()
	var seen := -to.dot(G.player.cam.global_basis.z) > dist * 0.4 - 2.5
	near = seen and dist < NEAR[Gfx.mode]
	if not aims and c.up_t <= 0.0 and not near:
		wait += delta
		turn_n += 1
		if turn_n % (2 if seen and dist < FAR[Gfx.mode] else 4) != 0:
			return
	delta = clampf(delta + wait, 0.0001, 0.1)
	wait = 0.0
	clock += delta
	if got > 0.0:
		_ring(got, got_dir, got_at)
		got = 0.0
		got_most = 0.0
		got_at = Vector3.INF
		got_dir = Vector3.ZERO
	_motion(delta)
	if ringing:
		_springs(delta)
	flail = false
	_torso(delta)
	if near or c.up_t > 0.0:
		_feet(delta)
	else:
		_plain_legs()
	if (c.burn_t > 0.0 or c.panic) and c.up_t <= 0.0:
		_flail()
	else:
		_arms(delta)
	if c.up_t > 0.0:
		_getting_up(1.0 - c.up_t / c.up_len)
	elif fade > 0.0:
		fade -= delta
		var k := 1.0 - maxf(0.0, fade) / fade_len
		k = k * k * (3.0 - 2.0 * k)
		for i in 13:
			q[i] = old[i].slerp(q[i], k)
		hip = old_hip.lerp(hip, k)
		flail = false
	_write()


## Puts the pose on the bones.
func _write() -> void:
	var c := cb
	node[PELVIS].transform = Transform3D(Basis(q[PELVIS]), Vector3(hip.x, hip.y - c.vis.position.y / c.s, hip.z))
	node[CHEST].quaternion = q[CHEST]
	node[HEAD].transform = Transform3D(Basis(q[HEAD]), NECK_AT + Vector3(0, -neck_in, 0))
	if flail:   # (as angles: whoever reads arm_l.rotation gets the raised arm, not its mirror)
		node[ARM_L].rotation = arm_e
		node[ARM_R].rotation = arm_e2
	else:
		node[ARM_L].transform = Transform3D(Basis(q[ARM_L]), shoulder_l)
		node[ARM_R].quaternion = q[ARM_R]
	node[FORE_L].quaternion = q[FORE_L]
	node[FORE_R].quaternion = q[FORE_R]
	for i in range(LEG_L, FOOT_R + 1):
		node[i].quaternion = q[i]


## Speed, gait, leaning.
func _motion(delta: float) -> void:
	var c := cb
	sy = sin(c.yaw)
	cy = cos(c.yaw)
	var v := c.velocity / c.s
	var on := c.is_on_floor() or absf(v.y) < 1.5
	air = move_toward(air, 0.0 if on else 1.0, delta * (9.0 if on else 6.0))
	v.y = 0.0
	sp = v.length()
	var lx := v.x * cy - v.z * sy
	var lf := -(v.x * sy + v.z * cy)
	fwd = lf / sp if sp > 0.05 else 1.0
	w = clampf(sp * 1.1 - 0.1, 0.0, 1.0) * (1.0 - air)
	run = smoothstep(1.5, 2.7, sp)
	duty = 0.6 - 0.25 * run
	var side := absf(lx) / sp if sp > 0.05 else 0.0
	cycle = 2.0 * clampf(0.2 + 0.1 * sp, 0.22, 0.42) / duty * (1.0 - 0.3 * side) * (1.0 - 0.3 * clampf(-fwd, 0.0, 1.0))
	_phase(delta)
	# the hips turn towards where it goes (walking backwards: away from it), the chest doesn't
	var want := 0.0
	if sp > 0.35:
		want = clampf(atan2(-lx, absf(lf)) * (1.0 if lf > -0.2 * sp else -1.0) * 0.7, -0.75, 0.75)
	hy += (want - hy) * minf(1.0, delta * 8.0)
	var a := (v - vel0) / delta
	vel0 = v
	a = Vector3(a.x * cy - a.z * sy, 0, a.x * sy + a.z * cy)
	acc = acc.lerp(a.limit_length(25.0), minf(1.0, delta * 7.0))
	if near and acc.length_squared() > 2.0:   # its own weight: head and arms lag when it sets off, stops or turns
		var pull := Vector3.UP.cross(acc) * delta
		chv -= pull * 1.2
		nkv -= pull * 1.6
		alv -= pull * 2.6
		arv -= pull * 2.6
		ringing = true
	aw += ((1.0 if aims or (c.recoil > 0.6 and c.up_t <= 0.0) else 0.0) - aw) * minf(1.0, delta * 14.0)


func _phase(delta: float) -> void:
	ph = fposmod(ph + sp * delta / cycle, 1.0)


func _torso(delta: float) -> void:
	var c := cb
	var th := ph * TAU
	var cr := c.crouch
	neck_in = 0.04 * cr
	var still := 1.0 - w
	var mid := cos(th - PI * duty)              # +1: middle of the left foot's stance, -1: of the right one's
	var lean := (0.04 * w + 0.13 * run) * fwd + clampf(-acc.z * 0.016, -0.2, 0.22)
	var tilt := clampf(-acc.x * 0.012, -0.16, 0.16)
	var swing := cos(th) * w * fwd
	var br := sin(clock * 1.7)
	var idle := sin(clock * 0.43) * still * (1.0 - aw)
	pel = Vector3(-lean * 0.5 - 0.15 * cr, hy - (0.09 + 0.1 * run) * swing, tilt - 0.045 * mid * w - 0.035 * idle)
	che = Vector3(-lean + br * 0.012 - 0.5 * cr, 0.12 * swing + 0.12 * run * swing, tilt + 0.025 * mid * w + 0.02 * idle)
	hip = Vector3((-0.02 * mid * (1.0 - 0.5 * run)) * w + 0.03 * idle, 0.0, 0.05 * cr)
	hip.y = 0.9 - (Cowboy.CROUCH_DROP - KNEEL_UP) * cr - 0.012 - 0.04 * w - 0.035 * run * w \
		+ cos(2.0 * (th - PI * duty)) * w * lerpf(0.016, -0.028, run) - sink * (1.0 - 0.75 * cr)
	if aw > 0.01:   # behind a long gun the left shoulder comes forward; with a revolver the right one
		pel.y += (-0.25 if two else 0.1) * aw
		che.y += (-0.55 if two else 0.25) * aw
		che.x += c.recoil * 0.08 * aw
	for i in 2:   # a knee giving way
		if buckle[i] > 0.0:
			buckle[i] -= delta
			var b := sin(PI * clampf(buckle[i] / 0.4, 0.0, 1.0)) * (1.0 - 0.65 * aw)
			var sd := -1.0 if i == 0 else 1.0
			hip.y -= 0.14 * b * (1.0 - 0.6 * cr)
			hip.x += 0.05 * sd * b
			pel.z -= 0.22 * sd * b
			che.x -= 0.14 * b
	hurting = move_toward(hurting, 1.0 if wound_t < 9.0 else 0.0, delta * 3.0)
	if hurting > 0.0:   # bent over the wound, breathing hard; a hurt leg gives at every step
		var e := hurting * (1.0 - 0.7 * aw)
		var legs := wound_on == LEG_L or wound_on == LEG_R
		var fold := 0.6 if legs or wound_on == PELVIS else 0.42
		che.x -= (fold + sin(clock * 10.0) * 0.035) * e
		pel.x -= fold * 0.3 * e
		hip.y -= 0.05 * e
		hip.z += 0.06 * e
		if legs:
			var sd := -1.0 if wound_on == LEG_L else 1.0
			var on_it := maxf(0.0, -mid * sd) * w
			hip.y -= (0.05 + 0.07 * on_it) * e
			pel.z -= 0.13 * sd * on_it * e
	var bad := maxf(c.lame[0], c.lame[1])
	if bad > 0.0:   # a limp: dips and leans over the bad leg, and is quickly off it again
		var sd := -1.0 if c.lame[0] >= c.lame[1] else 1.0
		var on_it := maxf(0.0, -mid * sd) * w * bad
		hip.y -= (0.02 * w + 0.06 * on_it) * (1.0 - 0.6 * cr)
		pel.z -= 0.1 * sd * on_it
		che.x -= (0.06 + 0.1 * on_it) * bad * (1.0 - aw)
		che.z += 0.12 * sd * on_it * (1.0 - aw)
		hip.x -= 0.03 * sd * bad * still * (1.0 - cr)      # standing: its weight on the good one
	_style()
	var knock := ch
	if pain_t < 1.7:
		pain_t += delta
		var e := smoothstep(0.0, 0.2, pain_t) * (1.0 - smoothstep(0.2, 1.7, pain_t))
		knock += pain_v * e
		pel.x += pain_v.x * e * 0.3
	pq = Quaternion.from_euler(pel)
	cq = Quaternion.from_euler(che)
	if knock != Vector3.ZERO:
		cq = _turn(knock) * cq
	q[PELVIS] = pq
	q[CHEST] = pq.inverse() * cq
	chest_at = hip + pq * CHEST_AT
	# the head: on you while it knows where you are, else looking about; ahead when it runs off
	var ly := 0.0
	var lp := 0.0
	if c.run_face or c.burn_t > 0.0 or c.up_t > 0.0:
		lp = 0.0
	elif c.los or c.under_fire > 0.0 or aims:
		var d := G.player.global_position - c.global_position
		ly = atan2(-(d.x * cy - d.z * sy), -(d.x * sy + d.z * cy))
		lp = atan2(d.y + 1.55 - (hip.y + 0.6) * c.s, Vector2(d.x, d.z).length() + 0.3)
		ly = clampf(ly, -1.1, 1.1) if absf(ly) < 2.2 else 0.0
	else:
		ly = sin(clock * 0.6) * 0.45
	var k := minf(1.0, delta * 8.0)
	look.x += (ly - look.x) * k
	look.y += (clampf(lp, -0.7, 0.6) - look.y) * k
	var hq := Quaternion.from_euler(Vector3(look.y, look.x, che.z * 0.4 - (0.12 * aw if two else 0.0)))
	if knock != Vector3.ZERO or nk != Vector3.ZERO:
		hq = _turn(nk + knock * 0.4) * hq
	q[HEAD] = cq.inverse() * hq


## For other kinds of enemies: change pel, che and hip before they are used.
func _style() -> void:
	pass


static func _turn(v: Vector3) -> Quaternion:
	var l := v.length()
	return Quaternion(v / l, l) if l > 0.0005 else Quaternion.IDENTITY


# ------------------------------------------------------------------------------------- legs

## A foot's place when it stands, body frame (x, z).
func _rest(i: int) -> Vector2:
	var sd := -1.0 if i == 0 else 1.0
	var cr := cb.crouch
	var x := sd * (0.125 + 0.01 * cr - 0.02 * w)
	var z := -0.02 + sd * 0.03 + sd * 0.1 * aw * (1.0 if two else -0.5)
	z += (-0.26 if i == 0 else 0.22) * cr
	return Vector2(x * cos(hy) + z * sin(hy), -x * sin(hy) + z * cos(hy))


func _ground(x: float, z: float) -> float:
	var y := cb.global_position.y
	return y if level_floor else clampf(G.level.terrain.at(x, z), y - 0.5, y + 0.5)


## Steps: when a foot lifts, where it lands, and the legs reaching for both.
func _feet(delta: float) -> void:
	var c := cb
	var s := c.s
	var at := c.global_position
	level_floor = G.level.terrain == null or absf(G.level.terrain.at(at.x, at.z) - at.y) > 0.35
	if fresh or at.distance_squared_to((plant[0] + plant[1]) * 0.5) > 1.7 * s * s or air >= 1.0:
		fresh = false
		going = false
		for i in 2:
			var r := _rest(i) * s
			var x := at.x + r.x * cy + r.y * sy
			var z := at.z - r.x * sy + r.y * cy
			plant[i] = Vector3(x, _ground(x, z), z)
			step[i] = -1.0
			f_yaw[i] = c.yaw + hy
			f_tilt[i] = 0.0
			toe[i] = 0.0
	var go := sp > 0.35 and c.up_t <= 0.0
	if go and not going:   # setting off: carry on with the foot in the air, or lift the one further back
		if step[0] >= 0.0:
			ph = duty + step[0] * (1.0 - duty)
		elif step[1] >= 0.0:
			ph = fposmod(duty + step[1] * (1.0 - duty) + 0.5, 1.0)
		else:
			ph = duty if (plant[0] - plant[1]).dot(c.velocity) < 0.0 else fposmod(duty + 0.5, 1.0)
		_phase(0.0)
	going = go
	var freq := maxf(sp / cycle, 0.2)
	var low := 0.0
	for i in 2:
		var phi := fposmod(ph + 0.5 * i, 1.0)
		var r := _rest(i) * s
		var du := _duty(i)
		var goal := Vector3(at.x + r.x * cy + r.y * sy, 0.0, at.z - r.x * sy + r.y * cy)
		var yaw := c.yaw + hy - (0.16 if i == 1 else -0.16)
		if go:
			if step[i] < 0.0:
				if phi >= du:
					_lift(i, (phi - du) / (1.0 - du))
			elif phi < du * 0.5:
				step[i] = -1.0
				toe[i] = 0.0
			if step[i] >= 0.0:
				step[i] = maxf(step[i], (phi - du) / (1.0 - du))
				var ahead := (1.0 - step[i]) * (1.0 - du) / freq + du / freq * (lerpf(0.43, 0.34, run) + 0.12 * maxf(-fwd, 0.0))
				goal += Vector3(c.velocity.x, 0, c.velocity.z) * ahead * _drag(i)
		elif step[i] >= 0.0:
			step[i] += delta / (STEP_T * (0.7 if c.crouch > 0.05 else 1.0))
			if step[i] >= 1.0:
				step[i] = -1.0
				toe[i] = 0.0
		elif step[1 - i] < 0.0 and c.up_t <= 0.0:   # standing: a small step when it has turned or been shoved off its feet
			var ex := goal.x - plant[i].x
			var ez := goal.z - plant[i].z
			if ex * ex + ez * ez > (0.0144 if c.crouch < 0.05 else 0.0036) * s * s or absf(angle_difference(f_yaw[i], yaw)) > 0.5:
				_lift(i, 0.0)
		# where the foot is now
		var p := plant[i]
		var heel := 0.0
		var up := 0.0
		if step[i] >= 0.0:
			goal.y = _ground(goal.x, goal.z)
			if not level_floor:
				var ny := c.yaw + hy
				f_tilt[i] = clampf(atan2(_ground(goal.x - sin(ny) * 0.16, goal.z - cos(ny) * 0.16) - goal.y, 0.16), -0.6, 0.6)
			else:
				f_tilt[i] = 0.0
			plant[i] = goal   # (it lands here)
			var k := clampf((step[i] - step0[i]) / maxf(1.0 - step0[i], 0.05), 0.0, 1.0)
			var e := k * k * (3.0 - 2.0 * k)
			p = from[i].lerp(goal, e)
			if not level_floor:
				p.y = _ground(p.x, p.z)
			f_yaw[i] = lerp_angle(f_yaw0[i], yaw, e)
			var hop := sin(PI * pow(k, 0.8))
			low = minf(low, (goal.y - at.y) / s * k)
			up = hop * (lerpf(0.055, 0.2, run) if go else 0.07) * _clear(i)
			heel = maxf(toe[i], 0.0) * (1.0 - smoothstep(0.0, 0.75, k)) + 0.5 * run * hop - 0.22 * w * maxf(fwd, 0.0) * smoothstep(0.6, 1.0, k) * _clear(i)
			heel += 0.5 * w * maxf(-fwd, 0.0) * smoothstep(0.5, 1.0, k)
		elif go:   # on the ground: the heel comes up before it leaves; just landed, the toes come down
			var k := phi / du
			heel = smoothstep(0.55, 1.0, k) * lerpf(0.5, 0.75, run) * clampf(fwd + 0.4, 0.0, 1.0) * w * maxf(_clear(i), 0.5)
			heel -= 0.22 * w * maxf(fwd, 0.0) * (1.0 - smoothstep(0.0, 0.2, k)) * _clear(i)
			heel += 0.5 * w * maxf(-fwd, 0.0) * ((1.0 - smoothstep(0.0, 0.45, k)) - 0.4 * smoothstep(0.6, 1.0, k))
			toe[i] = heel
		if i == 1:
			heel = maxf(heel, 1.0 * c.crouch)   # kneeling: the back foot stands on its toes
		if buckle[i] > 0.0:
			heel = maxf(heel, 0.4 * sin(PI * buckle[i] / 0.4))
		var dx := (p.x - at.x) / s
		var dz := (p.z - at.z) / s
		var gy := (p.y - at.y) / s
		low = minf(low, gy)
		var fy := f_yaw[i] - c.yaw
		var ank := Vector3(dx * cy - dz * sy, gy + up + SOLE, dx * sy + dz * cy)
		if heel > 0.0:   # it pivots on the ball of the foot
			var adv := BALL - (BALL * cos(heel) - SOLE * sin(heel))
			ank += Vector3(-sin(fy) * adv, SOLE * (cos(heel) - 1.0) + BALL * sin(heel), -cos(fy) * adv)
		elif heel < 0.0:   # and rolls down off the back of the heel as it lands
			var adv := SOLE * sin(heel)
			ank += Vector3(-sin(fy) * adv, -0.06 * sin(heel), -cos(fy) * adv)
		if air > 0.0:
			var sd := -1.0 if i == 0 else 1.0
			ank = ank.lerp(Vector3(sd * 0.12, hip.y - 0.62, 0.1 * sd + 0.05), air)
			heel = lerpf(heel, 0.4, air)
		_leg(i, ank, fy, f_tilt[i] - heel)
	sink += (clampf(-low, 0.0, 0.35) - sink) * minf(1.0, delta * 12.0)


## The share of a cycle this foot is on the ground.
func _duty(i: int) -> float:
	return duty - 0.13 * cb.lame[i]


## (zombies drag a foot: how far forward it comes, and how high)
func _drag(i: int) -> float:
	return 1.0 - 0.3 * cb.lame[i]


func _clear(i: int) -> float:
	return 1.0 - 0.55 * cb.lame[i]


func _lift(i: int, k: float) -> void:
	from[i] = plant[i]
	f_yaw0[i] = f_yaw[i]
	step[i] = k
	step0[i] = k


## Leg i from its hip to the ankle at `to` (body frame), the foot turned by yaw and pitched (toes up) by pitch.
func _leg(i: int, to: Vector3, yaw: float, pitch: float) -> void:
	var v := pq.inverse() * (to - hip) - Vector3(HIP_AT.x * (i * 2 - 1), HIP_AT.y, 0.0)
	var l := v.length()
	var d := clampf(l, 0.1, (THIGH + SHIN) * 0.998)
	var y := -v / l if l > 0.001 else Vector3.UP
	var x := (Vector3.RIGHT - y * y.x).normalized()
	var a1 := acos(clampf((THIGH * THIGH + d * d - SHIN * SHIN) / (2.0 * THIGH * d), -1.0, 1.0))
	var a2 := PI - acos(clampf((THIGH * THIGH + SHIN * SHIN - d * d) / (2.0 * THIGH * SHIN), -1.0, 1.0))
	var t := Quaternion(Basis(x, y, x.cross(y)).orthonormalized()) * Quaternion(Vector3.RIGHT, a1)
	var k := Quaternion(Vector3.RIGHT, -a2)
	var n := LEG_L + i * 2
	q[n] = t
	q[n + 1] = k
	q[FOOT_L + i] = (pq * t * k).inverse() * Quaternion.from_euler(Vector3(pitch, yaw, 0))


## Far off: thighs and knees swing with the gait, no planting.
func _plain_legs() -> void:
	fresh = true
	var cr := cb.crouch
	var pi := pq.inverse()
	for i in 2:
		var a := ph * TAU + PI * i
		var th := cos(a) * (0.42 + 0.2 * run) * w * fwd
		var kn := 0.06 + (0.12 + maxf(0.0, -sin(a)) * (0.6 + 0.5 * run)) * w
		th += kn * 0.45
		if cr > 0.0:   # one knee up, the other down
			th = lerpf(th, 1.75 if i == 0 else 0.55, cr)
			kn = lerpf(kn, 1.95 if i == 0 else 2.1, cr)
		var n := LEG_L + i * 2
		q[n] = pi * Quaternion.from_euler(Vector3(th, hy, 0))
		q[n + 1] = Quaternion(Vector3.RIGHT, -kn)
		q[FOOT_L + i] = Quaternion(Vector3.RIGHT, (kn - th) * 0.8 - (1.0 if i == 1 else 0.0) * cr)


# ------------------------------------------------------------------------------------- arms

## Arm from the shoulder s to the fist at t, the elbow towards pole. Leaves the upper arm (body frame) in ik_a and
## the elbow's bend in ik_b.
func _reach(s: Vector3, t: Vector3, pole: Vector3) -> void:
	var v := t - s
	var l := v.length()
	var u := v / l if l > 0.001 else Vector3.DOWN
	var a := acos(clampf(l / (2.0 * UPPER), 0.12, 0.9995))
	var p := (pole - u * pole.dot(u)).normalized()
	var y := -(u * cos(a) + p * sin(a))
	var z := (p - y * p.dot(y)).normalized()
	ik_a = Quaternion(Basis(y.cross(z), y, z).orthonormalized())
	ik_b = 2.0 * a


func _arms(delta: float) -> void:
	var c := cb
	var swing := cos(ph * TAU) * w * fwd
	var amp := 0.3 + 0.35 * run
	var ready := clampf(c.arm_a / 0.5, 0.0, 1.0) * (1.0 - w * 0.4)
	var br := sin(clock * 1.7 - 0.4) * 0.006
	var hang := -che.x * 0.75      # the arms hang down even when the back leans
	# ---- the gun arm
	var sr := chest_at + cq * (SHOULDER_AT + Vector3(0, br, 0))
	var f := Quaternion.IDENTITY   # forearm, body frame: the gun lies along it
	var e := Vector3.ZERO          # elbow
	if aw < 0.999:
		var a: Quaternion
		if two:   # held low across the body
			var bob := 0.07 * w * sin(ph * TAU * 2.0)
			a = cq * Quaternion.from_euler(Vector3(hang - 0.12 + bob + 0.25 * ready, 0, 0.14))
			f = cq * Quaternion.from_euler(Vector3(1.12 + 0.12 * ready + bob + hang * 0.6 + 0.35 * c.crouch, 0.85 - 0.25 * ready, 0))
		else:
			var u := swing * amp + 0.05 - 0.25 * run * w
			u = lerpf(u, 0.12, ready)
			a = cq * Quaternion.from_euler(Vector3(u + hang, 0, 0.09 + 0.05 * run))
			f = a * Quaternion(Vector3.RIGHT, lerpf(0.22 + 0.2 * w + 0.75 * run * w + 0.2 * maxf(swing, 0.0), 0.95, ready) + 0.7 * c.crouch)
		if ar != Vector3.ZERO:
			var th := _turn(ar)
			a = th * a
			f = _turn(ar * 1.5) * f
		rw = move_toward(rw, 1.0 if wound_t > CLUTCH_IN and wound_t < 9.0 and wound_on == ARM_L and not aims else 0.0, delta * 6.0)
		if rw > 0.0:   # the gun hand across the chest to the other arm
			_reach(sr, chest_at + cq * Vector3(-0.2, 0.14, -0.16), Vector3(0.3, -0.7, -0.8))
			a = a.slerp(ik_a, rw)
			f = f.slerp(ik_a * Quaternion(Vector3.RIGHT, ik_b), rw)
		e = sr - a * Vector3(0, UPPER, 0)
	if aw > 0.001:
		# As it always was: from the gun shoulder, along arm_a. The arm is bent a little and a long gun sits nearer the
		# cheek, so the muzzle is a hand's breadth further back, but its direction is the same to the degree.
		var fa := Quaternion(Vector3.RIGHT, c.arm_a + c.recoil * 0.45)
		var line := fa * Vector3.DOWN
		var s0 := Vector3(0.26, Skel.SHOULDER_Y - Cowboy.CROUCH_DROP * c.crouch, 0)
		var ea := s0 + (Vector3(-0.06, -0.02, 0) + line * 0.114 if two else Vector3(0, -0.05, 0) + line * 0.23)
		e = e.lerp(ea, aw) if aw < 0.999 else ea
		f = f.slerp(fa, aw) if aw < 0.999 else fa
	var y := (sr - e).normalized()
	var x := f * Vector3.RIGHT
	x = (x - y * x.dot(y)).normalized()
	var up := Quaternion(Basis(x, y, x.cross(y)).orthonormalized())
	e = sr - y * UPPER
	q[ARM_R] = cq.inverse() * up
	q[FORE_R] = up.inverse() * f
	# ---- the other arm: on the gun, on the wound, on the knee, or swinging
	var want := 0.0
	var pole := Vector3(-0.7, -0.6, 0.35)
	if wound_t < 9.0:
		wound_t += delta
		if wound_t > wound_len:
			wound_t = 9.0
	if c.up_t > 0.0:
		want = 1.0
		lhand = hip + pq * Vector3(-0.1, HIP_AT.y, 0) + (pq * q[LEG_L]) * Vector3(0, -THIGH + 0.03, -0.12)
	elif wound_on == ARM_L and wound_t < 9.0 and not (two and aims):   # that arm hangs
		want = 0.0
	elif wound_t > CLUTCH_IN and wound_t < 9.0 and not (two and aims):
		want = 1.0
		match wound_on:
			CHEST:
				lhand = chest_at + cq * wound_at
			ARM_R:
				lhand = sr.lerp(e, 0.7) + cq * Vector3(-0.09, 0, -0.13)
				pole = Vector3(-0.2, -0.5, -1.0)   # round the front of the chest
			HEAD:
				lhand = chest_at + cq * Vector3(-0.1, 0.48, -0.16)
			_:
				lhand = hip + pq * wound_at
	elif two:
		want = 1.0
		lhand = e + f * Vector3(0, UPPER - grip, 0.04)
		pole = Vector3(-0.55, -0.8, 0.1)
	lw = move_toward(lw, want, delta * (7.0 if want > 0.0 else 4.0))
	var fk := 0.0
	if two:
		fk = lw * (0.6 + 0.4 * aw)
	shoulder_l = Vector3(-SHOULDER_AT.x + 0.07 * fk, SHOULDER_AT.y + br, -0.09 * fk)   # the shoulder blade comes forward
	var sl := chest_at + cq * shoulder_l
	var ci := cq.inverse()
	if lw < 1.0:
		var u := -swing * amp + 0.04 - 0.25 * run * w
		var a := cq * Quaternion.from_euler(Vector3(u + hang, 0, -0.09 - 0.06 * run))
		if al != Vector3.ZERO:
			a = _turn(al) * a
		q[ARM_L] = ci * a
		q[FORE_L] = Quaternion(Vector3.RIGHT, 0.2 + 0.2 * w + 0.75 * run * w + 0.2 * maxf(-swing, 0.0) + al.length() * 0.5)
	if lw > 0.0:
		_reach(sl, lhand, pole)
		var k := lw * lw * (3.0 - 2.0 * lw)
		var a := ci * ik_a
		if al != Vector3.ZERO:
			a = _turn(al * (1.0 - aw)) * a
		q[ARM_L] = a if lw >= 1.0 else q[ARM_L].slerp(a, k)
		var b := Quaternion(Vector3.RIGHT, ik_b)
		q[FORE_L] = b if lw >= 1.0 else q[FORE_L].slerp(b, k)


var arm_e := Vector3.ZERO
var arm_e2 := Vector3.ZERO


## Panic or on fire: both arms thrown up and whirling, out of step with each other. Cowering: arms over the head.
func _flail() -> void:
	var c := cb
	flail = true
	lw = 0.0
	var b := c.flail_t
	arm_e = Vector3(2.2 + sin(b * 17.0) * 1.1, sin(b * 9.0) * 0.5, -0.5 + sin(b * 13.0) * 0.7)
	arm_e2 = Vector3(2.0 + sin(b * 15.0 + 1.7) * 1.2, sin(b * 11.0 + 0.6) * 0.5, 0.5 + sin(b * 12.0 + 2.2) * 0.7)
	var bl := 0.8 + sin(b * 14.0 + 0.8) * 0.65
	var br := 0.75 + sin(b * 12.5 + 2.9) * 0.6
	var k := smoothstep(0.5, 1.0, c.crouch)
	if k > 0.0:
		var sh := sin(b * 31.0) * 0.04
		arm_e = arm_e.lerp(Vector3(2.35 + sh, 0.35, -0.1), k)
		arm_e2 = arm_e2.lerp(Vector3(2.2 - sh, -0.35, 0.1), k)
		bl = lerpf(bl, 1.75, k)
		br = lerpf(br, 1.6, k)
	q[ARM_L] = Quaternion.from_euler(arm_e)
	q[ARM_R] = Quaternion.from_euler(arm_e2)
	q[FORE_L] = Quaternion(Vector3.RIGHT, bl)
	q[FORE_R] = Quaternion(Vector3.RIGHT, br)


# ------------------------------------------------------------------------------------- hits

## It was hit (Cowboy.hurt): felt on the next frame, all the pellets of a blast together. at: INF for blasts and kicks.
func struck(dmg: float, dir: Vector3, at: Vector3) -> void:
	got += dmg
	got_dir += dir * dmg
	if at != Vector3.INF and dmg >= got_most:
		got_most = dmg
		got_at = at


## A world direction or offset in the body frame (not scaled).
func _local(v: Vector3) -> Vector3:
	return Vector3(v.x * cy - v.z * sy, v.y, v.x * sy + v.z * cy)


func _ring(dmg: float, dir: Vector3, at: Vector3) -> void:
	var c := cb
	sy = sin(c.yaw)
	cy = cos(c.yaw)
	var d := _local(dir)
	d.y = 0.0
	d = d.normalized() if d.length() > 0.01 else Vector3(0, 0, 1)
	var hard := clampf(2.6 + dmg * 0.14, 3.0, 6.0)     # rad/s
	var where := CHEST
	var p := Vector3(0, 1.15, 0)
	if at != Vector3.INF:
		p = _local(at - c.global_position) / c.s
		p.y += Cowboy.CROUCH_DROP * c.crouch
		if p.y > 1.38:
			where = HEAD
		elif p.y < 0.86:
			where = LEG_L if p.x < 0.0 else LEG_R
		elif absf(p.x) > 0.2:
			where = ARM_L if p.x < 0.0 else ARM_R
	var axis := (Vector3.UP.cross(d) + Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))).normalized()
	var spin := clampf((p.z * d.x - p.x * d.z) * 4.0, -1.0, 1.0) + rng.randf_range(-0.3, 0.3)
	var share := 1.0 if where == CHEST else (0.8 if where == HEAD else 0.6)
	chv = (chv + (axis + Vector3(0, spin * 0.7, 0)) * hard * share).limit_length(7.0)
	nkv = (nkv + axis * hard * (1.8 if where == HEAD else -0.7)).limit_length(12.0)   # (the head stays behind, then follows)
	match where:
		LEG_L, LEG_R:
			buckle[0 if where == LEG_L else 1] = 0.4
		ARM_L:
			alv += (axis * 2.4 + Vector3(0, spin, 0)) * hard
		ARM_R:
			arv += (axis * 2.4 + Vector3(0, spin, 0)) * hard
	ringing = true
	if dmg < 6.0:
		return
	var k := clampf(dmg / 22.0, 0.4, 1.0)
	var bend := Vector3(-0.3, 0, 0.12 * signf(-p.x) if where != CHEST else rng.randf_range(-0.1, 0.1)) * k
	pain_v = bend + Vector3(0, bend.length() * 0.5 * (1.0 if spin > 0.0 else -1.0), 0)
	pain_t = 0.0
	if at != Vector3.INF and c.gun_mi != null:
		wound_on = where
		wound_t = 0.0
		wound_len = CLUTCH_IN + lerpf(2.0, 3.5, k)
		if where == CHEST:
			wound_at = Vector3(clampf(p.x, -0.13, 0.13), clampf(p.y - Skel.WAIST, -0.02, 0.25), -0.17)
		elif where == LEG_L or where == LEG_R:
			wound_at = Vector3(HIP_AT.x * (-1.0 if where == LEG_L else 1.0), -0.17, -0.12)


## Damped springs: the kick turns round after about 0.08 s and has rung out in half a second.
func _springs(delta: float) -> void:
	var left := minf(delta, 0.1)
	while left > 0.0:
		var h := minf(left, 0.02)
		left -= h
		chv += (ch * -256.0 - chv * 11.0) * h
		ch += chv * h
		nkv += (nk * -170.0 - nkv * 9.0) * h
		nk += nkv * h
		alv += (al * -90.0 - alv * 9.0) * h
		al += alv * h
		arv += (ar * -90.0 - arv * 9.0) * h
		ar += arv * h
	if ch.length_squared() + nk.length_squared() + al.length_squared() + ar.length_squared() < 0.00002 \
			and chv.length_squared() + nkv.length_squared() + alv.length_squared() + arv.length_squared() < 0.002:
		ringing = false
		ch = Vector3.ZERO
		nk = Vector3.ZERO
		al = Vector3.ZERO
		ar = Vector3.ZERO
		chv = Vector3.ZERO
		nkv = Vector3.ZERO
		alv = Vector3.ZERO
		arv = Vector3.ZERO


# ------------------------------------------------------------------------------------- getting up

## It lies as the ragdoll left it (bone -> global transform); the outlaw already stands there, turned the way it will
## get up. Keeps that pose, and works out the one on the way: on hands and knees, or sitting up propped on a hand.
func lie(p: Dictionary, on_back: bool) -> void:
	var c := cb
	face_up = on_back
	sy = sin(c.yaw)
	cy = cos(c.yaw)
	var back := Quaternion(Vector3.UP, -c.yaw)
	var all: Array[Quaternion] = []
	var flat := q.duplicate()
	var i := 0
	for b: String in Skel.BONES:
		var up := UP_BONE[i]
		var above := all[up] if up >= 0 else Quaternion.IDENTITY
		var mine := above
		if p.has(b):
			mine = (back * (p[b] as Transform3D).basis.orthonormalized().get_rotation_quaternion()).normalized()
		elif up < 0:
			mine = (back * (p.get("chest", c.global_transform) as Transform3D).basis.orthonormalized().get_rotation_quaternion()).normalized()
		all.append(mine)
		flat[i] = (above.inverse() * mine).normalized()
		i += 1
	if p.has("pelvis"):
		lay_hip = _local((p.pelvis as Transform3D).origin - c.global_position) / c.s
	else:
		lay_hip = _local((p.chest as Transform3D).origin - c.global_position) / c.s - all[PELVIS] * CHEST_AT
	# the pose on the way
	var gun := c.gun_mi != null
	shoulder_l = SHOULDER_AT * Vector3(-1, 1, 1)
	if on_back:
		hip = Vector3(0, 0.17, 0.0)
		pq = Quaternion.from_euler(Vector3(0.4, 0.15, 0.08))
		cq = Quaternion.from_euler(Vector3(0.05, 0.3, 0.12))
		_leg(0, Vector3(-0.15, SOLE, -0.44), 0.15, 0.0)
		_leg(1, Vector3(0.14, SOLE, -0.5), -0.1, 0.0)
	else:
		hip = Vector3(0, 0.47, 0.3)
		pq = Quaternion.from_euler(Vector3(-1.3, 0, 0))
		cq = Quaternion.from_euler(Vector3(-1.42, 0.0, 0.08))
		_leg(0, Vector3(-0.13, 0.1, 0.64), 0.0, -1.35)
		_leg(1, Vector3(0.13, 0.1, 0.68), 0.0, -1.35)
	chest_at = hip + pq * CHEST_AT
	var ci := cq.inverse()
	_reach(chest_at + cq * shoulder_l, Vector3(-0.36, 0.07, 0.3) if on_back else Vector3(-0.3, 0.06, -0.24), Vector3(-0.6, 0.2, 0.8))
	q[ARM_L] = ci * ik_a
	q[FORE_L] = Quaternion(Vector3.RIGHT, ik_b)
	if gun or on_back:   # the gun hand keeps the barrel off the ground
		var a := Quaternion.from_euler(Vector3(0.15 if on_back else 0.1, 0, 0.25))
		q[ARM_R] = ci * a
		q[FORE_R] = a.inverse() * Quaternion.from_euler(Vector3(1.75, 0.25, 0))
	else:
		_reach(chest_at + cq * SHOULDER_AT, Vector3(0.3, 0.06, -0.24), Vector3(0.6, 0.2, 0.8))
		q[ARM_R] = ci * ik_a
		q[FORE_R] = Quaternion(Vector3.RIGHT, ik_b)
	q[PELVIS] = pq
	q[CHEST] = pq.inverse() * cq
	q[HEAD] = ci * Quaternion.from_euler(Vector3(-0.1 if on_back else -0.45, 0, 0))
	lay = all
	mid = all.duplicate()
	key = q.duplicate()
	key_hip = hip
	for n in 13:
		if n > 0:
			key[n] = (key[UP_BONE[n]] * q[n]).normalized()
	for n in 13:
		q[n] = flat[n]
	hip = lay_hip
	neck_in = 0.0
	look = Vector2.ZERO
	lw = 1.0
	_write()


## It stumbled as a ragdoll but kept its feet (bone -> global transform): goes on from that very pose.
func take(p: Dictionary) -> void:
	var c := cb
	sy = sin(c.yaw)
	cy = cos(c.yaw)
	var back := Quaternion(Vector3.UP, -c.yaw)
	var all: Array[Quaternion] = []
	var i := 0
	for b: String in Skel.BONES:
		var above := all[UP_BONE[i]] if i > 0 else Quaternion.IDENTITY
		var mine := (back * (p[b] as Transform3D).basis.orthonormalized().get_rotation_quaternion()).normalized() if p.has(b) else above
		all.append(mine)
		q[i] = (above.inverse() * mine).normalized()
		i += 1
	hip = _local((p.pelvis as Transform3D).origin - c.global_position) / c.s
	shoulder_l = SHOULDER_AT * Vector3(-1, 1, 1)
	neck_in = 0.0
	flail = false
	_write()
	melt(0.45)


## Goes on holding a wound the ragdoll had (Ragdoll.wound, wound_at in that part's space, not scaled).
func nurse(bone: String, at: Vector3) -> void:
	if cb.gun_mi == null:
		return
	wound_t = CLUTCH_IN
	wound_len = rng.randf_range(2.8, 5.5)
	hurting = 1.0
	lw = 1.0
	match bone:
		"head":
			wound_on = HEAD
		"arm_l", "fore_l":
			wound_on = ARM_L
			lw = 0.0
			rw = 1.0
		"arm_r", "fore_r":
			wound_on = ARM_R
		"leg_l", "shin_l", "leg_r", "shin_r":
			wound_on = LEG_L if bone.ends_with("_l") else LEG_R
			wound_at = Vector3(HIP_AT.x * (-1.0 if wound_on == LEG_L else 1.0), -0.17, -0.12)
		"pelvis":
			wound_on = PELVIS
			wound_at = Vector3(clampf(at.x, -0.12, 0.12), 0.04, -0.16)
		_:
			wound_on = CHEST
			wound_at = Vector3(clampf(at.x, -0.13, 0.13), clampf(at.y + 0.18, -0.02, 0.25), -0.17)


## u: 0 lying as it fell .. 1 standing. The pose worked out for this frame (kneeling, then rising as the crouch
## runs out) is blended in on top.
func _getting_up(u: float) -> void:
	var k1 := smoothstep(0.0, 0.45, u)
	var k2 := smoothstep(0.38, 0.92, u)
	hip = lay_hip.lerp(key_hip, k1).lerp(hip, k2)
	neck_in *= k2
	for i in 13:   # (first every limb goes its own shortest way, whatever knot the fall left it in)
		mid[i] = lay[i].slerp(key[i], k1)
		var m := mid[i] if i == 0 else mid[UP_BONE[i]].inverse() * mid[i]
		q[i] = m.normalized().slerp(q[i], k2)
	shoulder_l = (SHOULDER_AT * Vector3(-1, 1, 1)).lerp(shoulder_l, k2)
	if face_up:   # it rolls over its left hip to get its knees under it
		var r := smoothstep(0.3, 0.55, u) * (1.0 - smoothstep(0.55, 0.9, u))
		q[PELVIS] = Quaternion.from_euler(Vector3(0, 0.75 * r, 0.3 * r)) * q[PELVIS]
	# nothing goes into the ground on the way
	var low := 0.0
	var qp := q[PELVIS]
	for i in 2:
		var hj := hip + qp * Vector3(HIP_AT.x * (i * 2 - 1), HIP_AT.y, 0)
		var ql := qp * q[LEG_L + i * 2]
		var kn := hj + ql * Vector3(0, -THIGH, 0)
		ql = ql * q[SHIN_L + i * 2]
		low = minf(low, minf(_over(hj), minf(_over(kn), _over(kn + ql * Vector3(0, -SHIN, 0)))) - 0.075)
	var ql2 := qp * q[CHEST]
	var sh := hip + qp * CHEST_AT + ql2 * shoulder_l
	ql2 = ql2 * q[ARM_L]
	sh += ql2 * Vector3(0, -UPPER, 0)
	low = minf(low, _over(sh) - 0.04)
	sh += (ql2 * q[FORE_L]) * Vector3(0, -UPPER, 0)
	low = minf(low, _over(sh) - 0.04)
	hip.y -= low * smoothstep(0.0, 0.3, u)


## How high a point (body frame) is above the ground below it.
func _over(p: Vector3) -> float:
	if level_floor:
		return p.y
	var at := cb.global_position
	var s := cb.s
	return p.y - (_ground(at.x + (p.x * cy + p.z * sy) * s, at.z + (p.z * cy - p.x * sy) * s) - at.y) / s