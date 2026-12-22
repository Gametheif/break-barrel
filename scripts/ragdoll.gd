class_name Ragdoll extends Node3D
## Physics body with muscles: 11 rigid bodies (Skel.BONES, the feet fixed to the shins) pinned at the joints. Every
## physics tick each part is turned towards a pose worked out on the spot, so nothing here is a played-back animation:
##   STAND  tries to stay up: leans, takes real steps under its falling weight, grabs the wound, sinks to its knees
##   FALL   lost it: arms out to meet the ground, or whirling with pedalling legs when thrown high
##   DOWN   writhes and holds the wound; the muscles of a dead one fade to nothing
##   LIMP   no muscles (a head shot at once); only the joint limits still work
## A living cowboy gets back up once it settles, a dead one becomes a corpse that sinks into the sand.

enum {STAND, FALL, DOWN, LIMP}

var cb: Cowboy                # owner while alive, null once dead
var torso: RagPart
var parts: Array[RagPart] = []
var hat_mi: MeshInstance3D
var head_mi: MeshInstance3D
var t := 0.0
var corpse := false
var s := 1.0

var state := FALL
var state_t := 0.0
var strength := 1.0           # of all the muscles
var steps := 0                # taken while staggering
var max_steps := 3
var kneel := false            # this one goes down on its knees first
var wound := ""               # bone last hit
var wound_at := Vector3.ZERO  # in that part's own space
var hurt_t := 0.0             # since the last hit
var yaw := 0.0
var stable_t := 0.0
var air_t := 0.0
var tumbling := false         # lost the ground: flails until its feet touch, then goes soft
var hold := 0.0              # a living one that kept its feet nurses the wound at least this long
var numb := false            # feels nothing: never holds a wound (zombies)
var fade := 2.5               # seconds a dying one goes on moving on the ground
var down_t := 1.7             # a living one stays down at least this long
var knee_t := 0.0             # a living one shot in the leg: down on that knee until then (s after the hit)
var last_t := 1.9             # a dying one keeps its feet at most this long
var knees_for := 1.0          # and its knees
var on_knees := 0.0           # so far
var throat := false           # dying, shot high in the chest: both hands to its throat
var crawl := false            # dying face down: drags itself along
var phase := 0.0
var foot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # where each foot stands (left, right)
var foot_a: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]    # a step's start and end
var foot_b: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var swing := -1               # the foot in the air (-1: none)
var swing_t := 0.0
var ground := 0.0
var grounded := false
var mass := 0.0

static var active: Array[Ragdoll] = []       # the ones using their muscles
static var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))

const SIDES := ["_l", "_r"]
const STEP_T := 0.2
const BALLS := ["chest", "head", "arm_l", "arm_r", "leg_l", "leg_r"]
## How far each joint bends, as a turn about the parent's axes (rad): lowest, highest
const LIMITS := {
	"chest": [Vector3(-0.9, -0.6, -0.4), Vector3(0.35, 0.6, 0.4)],
	"head": [Vector3(-0.7, -1.0, -0.5), Vector3(0.6, 1.0, 0.5)],
	"arm_l": [Vector3(-1.0, -1.2, -1.9), Vector3(2.9, 1.2, 0.5)], "arm_r": [Vector3(-1.0, -1.2, -0.5), Vector3(2.9, 1.2, 1.9)],
	"fore_l": [Vector3(0.0, -0.1, -0.1), Vector3(2.4, 0.1, 0.1)], "fore_r": [Vector3(0.0, -0.1, -0.1), Vector3(2.4, 0.1, 0.1)],
	"leg_l": [Vector3(-0.5, -0.5, -0.7), Vector3(2.0, 0.5, 0.3)], "leg_r": [Vector3(-0.5, -0.5, -0.3), Vector3(2.0, 0.5, 0.7)],
	"shin_l": [Vector3(-2.4, -0.08, -0.08), Vector3(0.0, 0.08, 0.08)], "shin_r": [Vector3(-2.4, -0.08, -0.08), Vector3(0.0, 0.08, 0.08)],
}

## name -> [centre (body space), size, mass kg]
const SHAPES := {
	"pelvis": [Vector3(0, 0.92, 0), Vector3(0.36, 0.18, 0.2), 10.0],
	"chest": [Vector3(0, 1.18, 0), Vector3(0.4, 0.36, 0.24), 14.0],
	"head": [Vector3(0, 1.52, 0), Vector3(0.22, 0.24, 0.22), 4.0],
	"arm_l": [Vector3(-0.26, 1.2, 0), Vector3(0.12, 0.25, 0.13), 2.5], "fore_l": [Vector3(-0.26, 0.92, 0), Vector3(0.1, 0.3, 0.1), 2.0],
	"arm_r": [Vector3(0.26, 1.2, 0), Vector3(0.12, 0.25, 0.13), 2.5], "fore_r": [Vector3(0.26, 0.92, 0), Vector3(0.1, 0.3, 0.1), 2.0],
	"leg_l": [Vector3(-0.1, 0.65, 0), Vector3(0.14, 0.34, 0.15), 6.0], "shin_l": [Vector3(-0.1, 0.235, -0.01), Vector3(0.13, 0.45, 0.19), 4.0],
	"leg_r": [Vector3(0.1, 0.65, 0), Vector3(0.14, 0.34, 0.15), 6.0], "shin_r": [Vector3(0.1, 0.235, -0.01), Vector3(0.13, 0.45, 0.19), 4.0],
}

var part := {}                # name -> RagPart


func setup(c: Cowboy, imp: Vector3) -> void:
	cb = c
	s = c.s
	for n: String in SHAPES:
		_part(n, c)
	torso = part.chest
	head_mi = (part.head as RagPart).get_child(0)
	hat_mi = MeshInstance3D.new()
	hat_mi.mesh = c.meshes.hat
	hat_mi.material_override = G.mat
	hat_mi.position = Vector3(0, 1.695, 0)
	hat_mi.layers = 2
	head_mi.add_child(hat_mi)
	for n: String in part:
		var up: String = Skel.BONES[n][0]
		for o: String in part:
			if o != n:
				(part[n] as RagPart).add_collision_exception_with(part[o])
		if up == "":
			continue
		var j: Joint3D
		if n.begins_with("shin") or n.begins_with("fore"):   # knees and elbows are hinges about the upper part's X
			var h := HingeJoint3D.new()
			var a := bend(n)
			h.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)   # (Godot counts the angle from here, the other way round)
			h.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, minf(0.0, a - (LIMITS[n][1] as Vector3).x))
			h.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, maxf(0.0, a - (LIMITS[n][0] as Vector3).x))
			j = h
		else:
			j = PinJoint3D.new()
		add_child(j)
		var ub := (part[up] as RagPart).global_basis
		j.global_transform = Transform3D(Basis(ub.y, ub.z, ub.x), (c.bones[n] as Node3D).global_position)
		j.node_a = j.get_path_to(part[up])
		j.node_b = j.get_path_to(part[n])
	for p in parts:
		p.linear_velocity = c.velocity * 0.5
	_start(c, imp)


## One body part, posed like the bone it takes over. Its first child is the bone's mesh, which keeps its own space.
func _part(n: String, c: Cowboy) -> void:
	var b := RagPart.new()
	b.rag = self
	b.bone = n
	b.mass = SHAPES[n][2]
	b.collision_layer = G.L_RAG
	b.collision_mask = G.L_WORLD | G.L_PROP | G.L_RAG
	b.angular_damp = 2.0
	var ctr: Vector3 = (SHAPES[n][0] as Vector3) - (Skel.BONES[n][1] as Vector3)   # in the bone's space
	var mi := MeshInstance3D.new()
	mi.mesh = c.meshes[Skel.mesh_key(n)]
	mi.material_override = G.mat
	mi.layers = 2
	mi.transform = Transform3D(Basis.from_scale(Vector3.ONE * s), (Skel.mesh_at(n) - ctr) * s)
	b.add_child(mi)
	var extra: Mesh = c.meshes.foot if n.begins_with("shin") else (c.meshes.gun if n == "fore_r" else null)
	if extra:
		var e := MeshInstance3D.new()
		e.mesh = extra
		e.material_override = G.mat
		e.layers = 2
		mi.add_child(e)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = (SHAPES[n][1] as Vector3) * s
	cs.shape = bs
	b.add_child(cs)
	add_child(b)
	var ref: Transform3D = (c.bones[n] as Node3D).global_transform
	b.global_transform = Transform3D(ref.basis.orthonormalized(), ref * ctr)
	parts.append(b)
	part[n] = b

# ---------------------------------------------------------------- starting and being hit

func _start(c: Cowboy, imp: Vector3) -> void:
	for p in parts:
		mass += p.mass
	yaw = c.rotation.y
	phase = randf() * TAU
	fade = randf_range(1.2, 4.0)
	max_steps = randi_range(3, 7)
	kneel = randf() < 0.45
	last_t = randf_range(1.2, 2.6)
	knees_for = randf_range(0.7, 1.8)
	_feel_ground()
	for i in 2:
		var p: RagPart = part["shin" + SIDES[i]]
		var f := p.global_transform * Vector3(0, -0.225 * s, 0)
		foot[i] = Vector3(f.x, _floor(f), f.z)
	if c.last_at != Vector3.INF and c.last_at.distance_to(torso.global_position) < 1.6 * s:
		struck(_nearest(c.last_at), c.last_at)
	push(imp)
	if wound != "":   # the shot itself lands on one part, which whips the rest along
		var w: RagPart = part[wound]
		w.linear_velocity += imp.limit_length(5.0) * 0.5
		var run := c.velocity - c.shoved
		run.y = 0.0
		if _leg_hurt() and run.length() > 2.0:   # shot in the leg at a run: goes headlong
			for p in parts:
				p.linear_velocity += run * (0.6 if p.bone in ["chest", "head"] else 0.35)
			_go(FALL)
		knee_t = randf_range(0.7, 1.3)
	if not make_room():
		_go(LIMP)
		strength = 0.0
	else:
		active.append(self)


func _exit_tree() -> void:
	active.erase(self)


## May one more use its muscles? If all places are taken, a dead one that hardly moves any more gives up its own.
static func make_room() -> bool:
	if active.size() < Gfx.muscled:
		return true
	var weak: Ragdoll = null
	for r in active:
		if r.corpse and r.state == DOWN and r.strength < (weak.strength if weak else 0.7):
			weak = r
	if weak == null:
		return false
	weak._go(LIMP)
	return true


func _leg_hurt() -> bool:
	return wound.begins_with("leg") or wound.begins_with("shin")


## The bullet's own kick, on the part it hit: an arm is flung back, a leg knocked from under it.
func jerk(dir: Vector3) -> void:
	if wound == "" or state == LIMP:
		return
	var d := Vector3(dir.x, 0, dir.z).normalized()
	var w: RagPart = part[wound]
	w.linear_velocity += d * (3.0 if wound.begins_with("arm") or wound.begins_with("fore") else (2.5 if _leg_hurt() else 1.2))
	if (wound.begins_with("arm") or wound.begins_with("fore")) and not numb:   # (time to get the other hand round it)
		hold = maxf(hold, 1.4)
	if _leg_hurt() and not numb:
		hold = maxf(hold, knee_t + 0.4)


## Taken off its feet by a blast of shot from the front of d: legs swept away (low), or thrown on its back.
func knock_down(d: Vector3, low: bool) -> void:
	down_t = randf_range(2.2, 3.4)
	if state != LIMP:
		_go(FALL)
	for p in parts:
		var leg := p.bone.begins_with("leg") or p.bone.begins_with("shin")
		if low:
			p.linear_velocity += d * (3.5 if leg else 0.3)
		else:
			p.linear_velocity += d * (1.4 if leg else (3.3 if p.bone in ["chest", "head"] else 2.4)) + Vector3.UP * 1.0


func _go(st: int) -> void:
	if state == st:
		return
	if corpse and st == FALL:   # at rest before it sinks away
		fade = minf(fade, maxf(1.0, 5.4 - t))
	state = st
	state_t = 0.0
	if st == LIMP:
		active.erase(self)


## Shoves the whole body. A big shove takes it off its feet; a small one it tries to walk off.
func push(v: Vector3) -> void:
	var flat := Vector2(v.x, v.z).length()
	var off := v.y > 2.4 or flat > 6.5 or not grounded
	if not off and state != LIMP and (t == 0.0 or state == STAND):   # what its legs can hope to catch
		v = Vector3(v.x, 0, v.z).limit_length(1.0 + flat * 0.15)
	for p in parts:
		p.linear_velocity += v * randf_range(0.9, 1.1)
	if state == LIMP:
		return
	if off:
		_go(FALL)
		var side := v.cross(Vector3.UP).limit_length(1.0)   # legs swept from under it
		part.pelvis.angular_velocity -= side * minf(4.0, flat * 0.5)
	elif t == 0.0:
		state = STAND
		state_t = 0.0


## Stepped or was knocked off something: carries on at speed v, flailing.
func tumble(v: Vector3) -> void:
	for p in parts:
		p.linear_velocity = v
	tumbling = true
	torso.angular_velocity += Vector3(randf_range(-1.5, 1.5), randf_range(-1, 1), randf_range(-1.5, 1.5))
	if state != LIMP:
		_go(FALL)


## A bullet in one part: the muscles go slack for a moment and that place hurts from now on.
func struck(bone: String, at: Vector3) -> void:
	wound = bone
	wound_at = (part[bone] as RagPart).global_transform.affine_inverse() * at
	hurt_t = 0.0
	if bone == "chest" or bone.begins_with("arm"):   # spun round by it
		torso.angular_velocity += Vector3(randf_range(-2, 2), (4.0 if wound_at.x > 0.0 else -4.0) * randf_range(0.4, 1.0), randf_range(-1, 1))


func _nearest(at: Vector3) -> String:
	var best := "chest"
	var bd := INF
	for n: String in part:
		var p: RagPart = part[n]
		var l := (p.global_transform.affine_inverse() * at).abs() - (SHAPES[n][1] as Vector3) * s * 0.5
		var d := l.max(Vector3.ZERO).length()
		if d < bd:
			bd = d
			best = n
	return best


# ---------------------------------------------------------------- the muscles

func _floor(at: Vector3) -> float:
	var h := G.ray(at + Vector3.UP * 0.6 * s, at + Vector3.DOWN * 0.7 * s, G.L_WORLD | G.L_PROP)
	return (h.position as Vector3).y if h else at.y - 0.7 * s


func _feel_ground() -> void:
	var p: Vector3 = part.pelvis.global_position
	var h := G.ray(p, p + Vector3.DOWN * 1.35 * s, G.L_WORLD | G.L_PROP)
	grounded = not h.is_empty()
	ground = (h.position as Vector3).y if h else p.y - 1.35 * s


## Turns a part towards a rotation (world space). k: how fast it goes for it, r: how firmly. Its parent feels the
## opposite, so arms and legs swing the trunk about too.
func _drive(n: String, want: Quaternion, k: float, r: float, dt: float) -> void:
	var b: RagPart = part[n]
	var up: RagPart = part.get(Skel.BONES[n][0])
	var w := (Skel.turn(b.global_basis.get_rotation_quaternion(), want) * k).limit_length(16.0)
	if up:
		w += up.angular_velocity * 0.5
	var dv := (w - b.angular_velocity) * (1.0 - exp(-r * strength * dt))
	b.angular_velocity = (b.angular_velocity + dv).limit_length(20.0)
	if up:
		up.angular_velocity -= dv * minf(0.35, b.mass / up.mass * 0.3)


## Towards a pose relative to the part it hangs from (a turn about x, y, z).
func _pose(n: String, rot: Vector3, k: float, r: float, dt: float) -> void:
	var up: RagPart = part[Skel.BONES[n][0]]
	_drive(n, up.global_basis.get_rotation_quaternion() * Quaternion.from_euler(rot), k, r, dt)


## Where a part's upper joint is now.
func _joint(n: String) -> Vector3:
	var up: String = Skel.BONES[n][0]
	return (part[up] as RagPart).global_transform * (((Skel.BONES[n][1] as Vector3) - (SHAPES[up][0] as Vector3)) * s)


func _reach(upper: String, lower: String, to: Vector3, l1: float, l2: float, right: Vector3, bend: float, k: float, r: float, dt: float) -> void:
	var a := Skel.reach(_joint(upper), to, l1 * s, l2 * s, right, bend)
	var q: Quaternion = a[0]
	_drive(upper, q, k, r, dt)
	_drive(lower, q * Quaternion(Vector3.RIGHT, float(a[1])), k, r, dt)


func _hand(side: String, to: Vector3, k: float, r: float, dt: float) -> void:
	_reach("arm" + side, "fore" + side, to, Skel.ELBOW, Skel.HAND - Skel.ELBOW, torso.global_basis.x, -1.0, k, r, dt)


## How far a knee (negative) or elbow (positive) is bent, counted on past half a turn on the side it can bend to.
func bend(n: String) -> float:
	var y := ((part[Skel.BONES[n][0]] as RagPart).global_basis.inverse() * (part[n] as RagPart).global_basis).y
	var a := atan2(y.z, y.y)
	if n.begins_with("shin"):
		return a - TAU if a > 1.9 else a
	return a + TAU if a < -1.9 else a


## The ball joints' limits (the knees and elbows are hinges with limits of their own).
func _limits(dt: float) -> void:
	for n: String in BALLS:
		var b: RagPart = part[n]
		var up: RagPart = part[Skel.BONES[n][0]]
		var ub := up.global_basis
		var v := Skel.turn(Quaternion.IDENTITY, ub.get_rotation_quaternion().inverse() * b.global_basis.get_rotation_quaternion())
		var over := v - v.clamp(LIMITS[n][0], LIMITS[n][1])
		var l := over.length()
		if l < 0.04:
			continue
		var ax := ub * (over / l)
		var rel := (b.angular_velocity - up.angular_velocity).dot(ax)
		var want := -minf(14.0, l * 26.0)
		if rel > want:
			var dv := ax * (want - rel) * minf(1.0, dt * 60.0)
			var share := b.mass / (b.mass + up.mass)
			b.angular_velocity += dv * (1.0 - share)
			up.angular_velocity -= dv * share


## The hand that goes to the wound: the other side's for an arm, the nearer one otherwise. "" if it can't be reached.
func _wound_hand() -> String:
	if wound == "" or numb or hurt_t < 0.15 or (wound == "head" and corpse):
		return ""
	var low := wound.begins_with("leg") or wound.begins_with("shin")
	if wound.ends_with("_l"):
		return "_l" if low else "_r"
	if wound.ends_with("_r"):
		return "_r" if low else "_l"
	return "_l" if wound_at.x < 0.0 else "_r"


func _wound_pos() -> Vector3:
	var p: RagPart = part[wound]
	if throat:
		return torso.global_transform * (Vector3(0, 0.22, -0.1) * s)
	if wound.begins_with("shin"):   # as far down as it gets: the knee
		return _joint(wound) - (part["leg" + wound.right(2)] as RagPart).global_basis.z * 0.1 * s
	if wound.begins_with("arm") or wound.begins_with("fore"):   # it is held against the chest; the other hand closes round it
		var fore: RagPart = part["fore" + wound.right(2)]
		return p.global_position.lerp(fore.global_position, 0.65) - torso.global_basis.z * 0.05 * s
	var at := wound_at
	at.z = minf(at.z, -(SHAPES[wound][1] as Vector3).z * 0.5 * s) - 0.05 * s   # on the front of it
	return p.global_transform * at


# ---------------------------------------------------------------- staying up

func _stand(dt: float) -> void:
	var com := Vector3.ZERO
	var vel := Vector3.ZERO
	for p in parts:
		com += p.global_position * p.mass
		vel += p.linear_velocity * p.mass
	com /= mass
	vel /= mass
	var h := maxf(0.4, com.y - ground)
	var om := sqrt(gravity / h)
	var leg_hurt := _leg_hurt()
	var kneeling := kneel and (steps >= 1 or state_t > 0.5) and swing < 0
	var one_knee := leg_hurt and not corpse and not numb and swing < 0 and hurt_t > 0.1 and hurt_t < knee_t
	if kneeling:
		on_knees += dt
	# where its weight will come to rest: a foot has to get there before it does
	var cap := Vector3(com.x + vel.x / om, 0, com.z + vel.z / om)
	var mid := (foot[0] + foot[1]) * 0.5
	if swing >= 0:
		mid = foot[1 - swing]
	mid.y = 0.0
	var out := cap - mid
	if swing < 0 and not kneeling and out.length() > 0.14 * s and steps < 12:
		_step(cap, out * exp(om * STEP_T * 0.8))   # (it goes on falling while the foot is in the air)
	if swing >= 0:
		swing_t += dt / STEP_T
		var u := minf(1.0, swing_t)
		foot[swing] = foot_a[swing].lerp(foot_b[swing], u * u * (3.0 - 2.0 * u)) + Vector3.UP * sin(u * PI) * 0.12 * s
		if u >= 1.0:
			swing = -1
	# an inverted pendulum: the feet can push back only as far as they reach, past that the body tips over
	var cop := mid + out.limit_length((0.1 if swing >= 0 else 0.17) * s)
	var push_ := Vector3(com.x - cop.x, 0, com.z - cop.z) * om * om * dt * (0.8 if corpse else 0.55)
	var tall := 0.9 * s
	if kneeling:
		tall = 0.5 * s
	elif one_knee:
		tall = 0.56 * s
	elif leg_hurt:
		tall = 0.8 * s
	elif wound == "pelvis":
		tall = 0.82 * s
	if corpse:
		tall -= minf(0.2, state_t * 0.1) * s
	var pelvis: RagPart = part.pelvis
	var rise := clampf((ground + tall - pelvis.global_position.y) * 9.0, -2.5, 2.5)
	var lift := gravity * dt * strength + (rise - vel.y) * 0.25 * strength
	for p in parts:
		p.linear_velocity += push_ * strength + Vector3.UP * lift
	# the trunk: upright, leaning with the fall, folded over a gut wound
	yaw = lerp_angle(yaw, pelvis.global_rotation.y, dt * 3.0)
	var q := Quaternion(Vector3.UP, yaw)
	var lean := (q.inverse() * Vector3(vel.x, 0, vel.z)).limit_length(3.0) * 0.1
	_drive("pelvis", q * Quaternion.from_euler(Vector3(lean.z, 0, -lean.x)), 9.0, 14.0, dt)
	var slack := clampf(hurt_t / 0.4, 0.15, 1.0)
	var bow := -0.1
	if wound == "pelvis" or (wound == "chest" and wound_at.y < -0.04):
		bow = -0.75
	elif wound == "chest":
		bow = -0.4
	elif leg_hurt:
		bow = -0.6
	if corpse:   # sagging as it goes
		bow -= on_knees * 0.3
	if not corpse and wound != "" and not numb:   # doubled up, breathing hard
		bow = bow * 1.15 - 0.05 + sin(t * 11.0) * 0.04
	_pose("chest", Vector3(bow + lean.z * 0.8, 0, -lean.x * 0.8), 8.0, 12.0 * slack, dt)
	_pose("head", Vector3(-0.25 + sin(phase + t * 5.0) * 0.12, sin(phase + t * 3.0) * 0.2, 0), 8.0, 8.0 * slack, dt)
	for i in 2:
		var sd: String = SIDES[i]
		var firm := 24.0
		if leg_hurt and wound.ends_with(sd):
			firm = 7.0
		if kneeling:   # shins back along the ground, thighs under the hips
			_drive("leg" + sd, q * Quaternion.from_euler(Vector3(0.1, 0, 0)), 12.0, firm, dt)
			_drive("shin" + sd, q * Quaternion.from_euler(Vector3(-1.5, 0, 0)), 12.0, firm, dt)
		elif one_knee and wound.ends_with(sd):   # down on the shot leg's knee, the other foot stays where it is
			_drive("leg" + sd, q * Quaternion.from_euler(Vector3(-0.15, 0, 0)), 12.0, 20.0, dt)
			_drive("shin" + sd, q * Quaternion.from_euler(Vector3(-1.45, 0, 0)), 12.0, 20.0, dt)
			var ft: Vector3 = (part["shin" + sd] as RagPart).global_transform * Vector3(0, -0.225 * s, 0)
			foot[i] = Vector3(ft.x, ground, ft.z)
		else:
			_reach("leg" + sd, "shin" + sd, foot[i], Skel.KNEE, Skel.HIP_Y - Skel.KNEE, pelvis.global_basis.x, 1.0, 14.0, firm, dt)
	# arms: one to the wound, the free one out for balance, whirling when it is about to go
	var hand := _wound_hand()
	var danger := clampf((out.length() / s - 0.2) * 2.5, 0.0, 1.0)
	for i in 2:
		var sd: String = SIDES[i]
		if hand != "" and (sd == hand or ((wound == "pelvis" or throat) and hurt_t > 0.3)):   # (both hands on the belly)
			_hand(sd, _wound_pos(), 14.0, (12.0 if corpse else 22.0) * slack, dt)
			continue
		var o := -1.0 if i == 0 else 1.0
		if hand != "" and wound.ends_with(sd) and (wound.begins_with("arm") or wound.begins_with("fore")):   # cradled
			_pose("arm" + sd, Vector3(0.45, o * 0.75, 0), 9.0, 12.0 * slack, dt)
			_pose("fore" + sd, Vector3(1.5, 0, 0), 9.0, 12.0 * slack, dt)
			continue
		var c := t * 7.0 + phase + i * 2.3
		_pose("arm" + sd, Vector3(0.35 + sin(c) * 0.9 * danger, 0, o * (0.3 + 0.8 * danger + cos(c) * 0.4 * danger)), 9.0, 9.0 * slack, dt)
		_pose("fore" + sd, Vector3(0.7 + 0.3 * sin(c), 0, 0), 9.0, 9.0 * slack, dt)
	# still up?
	var tilt := 1.0 - pelvis.global_basis.y.y
	var give := 1.0 if corpse else 1.35   # the living fight to stay up
	var done := not grounded or tilt > 0.6 * give or pelvis.global_position.y - ground < 0.33 * s or out.length() > (1.5 if swing >= 0 else 1.15) * give * s
	if corpse:
		done = done or steps > max_steps or on_knees > knees_for or (not kneeling and (state_t > last_t or (not kneel and stable_t > 0.6)))
	if done:
		tumbling = not grounded
		_go(FALL)
		return
	stable_t = stable_t + dt if vel.length() < 0.5 and swing < 0 else 0.0


## Steps to where the weight is heading. The far foot goes; one that is dying steps short.
func _step(cap: Vector3, out: Vector3) -> void:
	var i := 0 if Vector2(foot[0].x - cap.x, foot[0].z - cap.z).length() > Vector2(foot[1].x - cap.x, foot[1].z - cap.z).length() else 1
	var right := Basis(Vector3.UP, yaw).x
	var short := 0.95 - 0.07 * steps if corpse else 1.1
	var mid := (foot[0] + foot[1]) * 0.5
	var to := mid + out.limit_length(0.95 * s) * short + right * (-0.1 if i == 0 else 0.1) * s
	to.y = ground
	to.y = _floor(to)
	if absf(to.y - ground) > 0.5 * s:   # a drop or a wall: nothing to stand on there
		to.y = ground
	foot_a[i] = foot[i]
	foot_b[i] = to
	swing = i
	swing_t = 0.0
	steps += 1


# ---------------------------------------------------------------- falling and lying

func _fall(dt: float) -> void:
	var v := torso.linear_velocity
	var high := torso.global_position.y - ground
	air_t = air_t + dt if not grounded or high > 1.5 * s else 0.0
	var pel: RagPart = part.pelvis
	var hands_k := strength * ((0.15 if on_knees > 0.3 else 0.6) if corpse else 1.0)   # (off its knees it goes flat on its face)
	if tumbling:
		_feel_ground()
	if tumbling and grounded and pel.global_position.y - ground < 0.84 * s:
		tumbling = false
		strength = minf(strength, 0.45)   # lands soft: the legs fold, the hands only half catch it
		state_t = 0.0
	var whip := 26.0 if tumbling else 14.0
	if tumbling or air_t > 0.1:   # nothing under it: legs pedal, arms windmill
		for i in 2:
			var sd: String = SIDES[i]
			var o := -1.0 if i == 0 else 1.0
			var c := t * (15.0 if tumbling else 10.0) + phase + i * PI * 0.9
			_pose("leg" + sd, Vector3(0.6 + sin(c) * 0.8, 0, o * 0.15), 14.0, whip, dt)
			_pose("shin" + sd, Vector3(-0.9 - cos(c) * 0.7, 0, 0), 14.0, whip, dt)
			_pose("arm" + sd, Vector3(1.3 + sin(c * 0.8) * 1.2, 0, o * (1.0 + cos(c * 0.8) * 0.7)), 16.0, whip, dt)
			_pose("fore" + sd, Vector3(0.6 + sin(c) * 0.4, 0, 0), 14.0, whip, dt)
	else:   # going down: hands to the ground on the side it falls to, chin in, knees giving
		var q := torso.global_basis
		var fwd := -q.z
		var to_front := fwd.y < 0.15 and Vector3(v.x, 0, v.z).dot(Vector3(fwd.x, 0, fwd.z)) > -0.6
		var ahead := Vector3(v.x, 0, v.z).limit_length(1.0) * 0.3 * s
		for i in 2:
			var sd: String = SIDES[i]
			var o := -1.0 if i == 0 else 1.0
			var sh := _joint("arm" + sd)
			var to := Vector3(sh.x, ground, sh.z) + ahead + q.x * o * 0.12 * s
			if not to_front:
				to -= Vector3(q.y.x, 0, q.y.z) * 0.3 * s
			_hand(sd, to, 11.0, 14.0 * hands_k * clampf((state_t - i * 0.07) / 0.15, 0.0, 1.0), dt)
			_pose("leg" + sd, Vector3(0.45, 0, o * 0.08), 6.0, 4.0, dt)
			_pose("shin" + sd, Vector3(-0.75, 0, 0), 6.0, 4.0, dt)
		_pose("head", Vector3(0.35 if to_front else -0.55, 0, 0), 8.0, 9.0, dt)
		_pose("chest", Vector3(0.05 if to_front else -0.35, 0, 0), 7.0, 7.0, dt)
	if state_t > 0.25 and grounded and pel.global_position.y - ground < 0.42 * s and v.length() < 2.2:
		_go(DOWN)
	elif state_t > 5.0:
		_go(DOWN)


## Dying on its belly: arm over arm, one leg pushing, a few hand's breadths before it gives out.
func _crawl(dt: float) -> void:
	var d := Vector3(torso.global_basis.y.x, 0, torso.global_basis.y.z).normalized()
	var c := t * 3.4 + phase
	_pose("chest", Vector3(0.2, sin(c) * 0.25, 0), 6.0, 6.0, dt)
	_pose("head", Vector3(0.5 * strength, sin(c * 0.5) * 0.3, 0), 6.0, 6.0, dt)
	for i in 2:
		var sd: String = SIDES[i]
		var o := -1.0 if i == 0 else 1.0
		var u := sin(c + i * PI)
		var sh := _joint("arm" + sd)
		var to := Vector3(sh.x, ground + 0.04, sh.z) + d * (0.22 + 0.24 * u) * s + torso.global_basis.x * o * 0.1 * s
		_hand(sd, to, 9.0, 10.0 * strength, dt)
		var push_ := 0.0 if _leg_hurt() and wound.ends_with(sd) else maxf(0.0, u)
		_pose("leg" + sd, Vector3(0.1 + 0.6 * push_, 0, o * (0.1 + 0.4 * push_)), 6.0, 5.0, dt)
		_pose("shin" + sd, Vector3(-0.1 - 1.0 * push_, 0, 0), 6.0, 5.0, dt)
	var want := d * 0.45 * absf(cos(c)) * minf(1.0, strength * 1.5)
	for p in parts:
		p.linear_velocity += Vector3(want.x - p.linear_velocity.x, 0, want.z - p.linear_velocity.z) * minf(1.0, dt * 5.0)


func _down(dt: float) -> void:
	if crawl and strength > 0.2 and torso.global_basis.z.y > 0.5:
		_crawl(dt)
		return
	var c := t * TAU * 0.9 + phase
	var k := strength * (0.7 + 0.3 * sin(t * 2.6 + phase))
	var hand := _wound_hand()
	var curl := 0.5 + 0.35 * sin(phase)
	_pose("chest", Vector3(-0.45 * curl + sin(c) * 0.2 * k, sin(c * 0.6) * 0.45 * k, 0), 8.0, 9.0, dt)
	if not numb:   # rolls from side to side with the pain
		var roll := torso.global_basis.y * sin(c * 0.45) * 1.6 * k
		for n in ["pelvis", "chest"]:
			(part[n] as RagPart).angular_velocity += roll * minf(1.0, dt * 6.0)
	_pose("head", Vector3(-0.2 + sin(c * 0.8) * 0.3 * k, sin(c * 0.5) * 0.5 * k, 0), 6.0, 5.0, dt)
	for i in 2:
		var sd: String = SIDES[i]
		var o := -1.0 if i == 0 else 1.0
		var hurts := wound.ends_with(sd) and (wound.begins_with("leg") or wound.begins_with("shin"))
		var leg := (1.2 if hurts else 0.5 * curl + (0.5 * k if i == (0 if phase < PI else 1) else 0.0)) + sin(c * 0.7 + i * 2.6) * 0.5 * k
		_pose("leg" + sd, Vector3(leg, 0, o * 0.1), 8.0, 20.0, dt)
		_pose("shin" + sd, Vector3(-leg * 1.4 - 0.1, 0, 0), 8.0, 20.0, dt)
		for n in ["leg" + sd, "shin" + sd]:   # (the muscles carry the leg; turning it alone would not lift it)
			(part[n] as RagPart).linear_velocity.y += gravity * dt * 0.85 * strength
		if sd == hand:
			_hand(sd, _wound_pos(), 11.0, 16.0 * strength, dt)
		else:
			_pose("arm" + sd, Vector3(0.5 + sin(c * 0.6 + i) * 0.5 * k, 0, o * 0.5), 5.0, 4.0, dt)
			_pose("fore" + sd, Vector3(0.9 + sin(c * 0.9) * 0.4 * k, 0, 0), 5.0, 4.0, dt)


func _live(dt: float) -> void:
	hurt_t += dt
	state_t += dt
	if state == LIMP:
		if t < 4.0:
			_limits(dt)
		return
	if Engine.get_physics_frames() % 2 == 0:
		_feel_ground()
	if corpse and state != STAND:
		strength = maxf(0.0, strength - dt / fade)
	match state:
		STAND: _stand(dt)
		FALL: _fall(dt)
		DOWN: _down(dt)
	_limits(dt)
	if strength <= 0.02:
		_go(LIMP)


## Every bone's place right now (what the living body gets up from).
func _snapshot() -> Dictionary:
	var out := {}
	for n: String in part:
		var p: RagPart = part[n]
		var off := (Skel.BONES[n][1] as Vector3) - (SHAPES[n][0] as Vector3)
		out[n] = Transform3D(p.global_basis, p.global_transform * (off * s))
	return out

## The head bursts: a big spray and mist, small gibs, stains all around, the hat flies off, and the
## neck spurts a few more times.
func burst_head(imp: Vector3) -> void:
	if head_mi == null or not head_mi.visible:
		return
	var hp := head_mi.global_transform * Vector3(0, 1.5, 0)
	var d := imp.normalized() if imp.length() > 0.1 else Vector3.UP
	head_mi.visible = false
	_go(LIMP)          # no head, no muscles: it drops where it stands
	Sfx.play("gore")
	Fx.blood(hp, d + Vector3.UP * 0.5, 60, 7.0, 60.0, 2.5)
	Fx.blood(hp, Vector3.UP, 30, 4.5, 180.0, 0.0)
	Fx.gibs(hp, 7, d)
	for i in 8:
		var r := d + Vector3(randf_range(-0.9, 0.9), randf_range(-0.5, 0.7), randf_range(-0.9, 0.9))
		Fx.splat_ray(hp, r, 4.5, randf_range(0.7, 1.4))
	Fx.splat_ray(hp, Vector3.DOWN, 3.0, 1.5)
	if hat_mi.visible:
		hat_mi.visible = false
		Fx.loose_hat(hat_mi.mesh, hat_mi.global_transform, d * 3.0 + Vector3.UP * 5.0)
	# the neck pumps blood in pulses for a few seconds, a jet that follows the body as it falls
	Liquid.stream(func() -> Vector3:
			if not is_instance_valid(torso):
				return Vector3.INF
			return (torso.get_child(0) as Node3D).global_transform * Vector3(0, 1.4, 0),
		func() -> Vector3:
			return torso.global_basis.y if is_instance_valid(torso) else Vector3.UP,
		3.2, 2.6)


func make_corpse() -> void:
	corpse = true
	throat = wound == "chest" and wound_at.y > 0.08 * s and not numb and randf() < 0.6
	crawl = wound != "head" and randf() < 0.45
	if crawl:
		fade = 3.8
	t = 0.0
	cb = null
	for p in parts:
		p.add_to_group("ragparts")
	if hat_mi.visible:   # the hat flies off
		var xf := hat_mi.global_transform
		hat_mi.visible = false
		var h := RigidBody3D.new()
		h.collision_layer = G.L_DEBRIS
		h.collision_mask = G.L_WORLD | G.L_PROP
		h.mass = 0.3
		var mi := MeshInstance3D.new()
		mi.mesh = hat_mi.mesh
		mi.material_override = G.mat
		mi.scale = Vector3.ONE * s
		h.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.46, 0.18, 0.42) * s
		cs.shape = bs
		h.add_child(cs)
		G.main.add_child(h)
		h.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
		h.linear_velocity = torso.linear_velocity * 0.4 + Vector3(randf_range(-1, 1), randf_range(4, 6.5), randf_range(-1, 1))
		h.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
		G.main.get_tree().create_timer(8.0, false).timeout.connect(h.queue_free)


func _physics_process(delta: float) -> void:
	_live(delta)
	t += delta
	if corpse:
		if t > 7.0:
			for p in parts:
				p.freeze = true
				p.global_position.y -= 0.35 * delta
		if t > 9.0:
			queue_free()
	elif (state == STAND and ((stable_t > 0.3 and t > hold) or t > 4.0)) or (t > down_t and state != STAND and torso.linear_velocity.length() < 1.5):
		if is_instance_valid(cb) and not cb.dead:
			var pose := _snapshot()
			var at := torso.global_position
			if state == STAND:   # it kept its feet: just goes on from here
				at = part.pelvis.global_position
				cb.yaw = yaw
				cb.rotation.y = yaw
			cb.stand_up(at)
			if state != STAND:
				cb.pose_from_rag(pose)
			else:
				cb.body.take(pose)
			if wound != "" and not numb:
				cb.body.nurse(wound, wound_at / s)
		queue_free()
