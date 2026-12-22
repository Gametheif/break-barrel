extends Cowboy
## Zombie cowboy (graveyard set piece, feat_graveyard.gd). Spawned buried with its section; when you come
## near it bursts out of its grave (dirt, coffin splinters) and climbs up, then shambles at you with its
## arms out and claws you at arm's length. No gun: no glint, nothing to parry. Headshots count extra
## (body shots less); bullets, kicks, blasts and fire all work on it as on any outlaw.
## Voice: the user's zombie recordings only (audio/vo/zombie: fire and grunt; it has no others).

const STATS := {"s": 1.0, "hp": 120.0, "speed": 1.25, "range": Vector2(0, 1.5), "cd": Vector2(1.1, 1.6), "dmg": 14.0,
	"acc": 1.0, "bounty": 60, "gun": "revolver"}   # (gun: Cowboy builds a muzzle node from it; the zombie draws none)
const RISE_R := 9.0          # you within this (flat) of its grave wakes it and the dead near it
const RISE_T := 2.0          # seconds to climb out
const DEPTH := 1.75          # how far under the ground it lies
const REACH := 1.45          # starts a swipe within this
const HIT_R := 1.95          # the swipe lands if you are still this close when it comes down
const WIND := 0.42           # the swipe's wind-up (arms raised: the cue to back off or kick)
const HEAD_MUL := 2.6
const BODY_MUL := 0.75
const SKINS_Z := [Color(0.55, 0.62, 0.47), Color(0.48, 0.56, 0.45), Color(0.6, 0.62, 0.52), Color(0.5, 0.52, 0.4)]
const ROT := Color(0.3, 0.32, 0.22)
const SOCKET := Color(0.07, 0.05, 0.05)
const DEAD_EYE := Color(0.8, 0.78, 0.55)

enum { BURIED, RISING, WALK }
var state := BURIED
var grave := Vector3.ZERO
var rise_t := 0.0
var wake_in := -1.0          # >= 0: rises when this runs out
var buried_t := 0.0
var dirt_t := 0.0
var atk_t := 0.0             # > 0: winding up a swipe
var atk_cd := 0.6
var strike := 0.0            # swipe follow-through animation (1 -> 0)
var groan_t := 0.0
var steer := Vector3.ZERO
var steer_t := 0.0
var side := 1.0
var stuck_t := 0.0
var prog_t := 0.0            # headway check (every 1.5 s)
var prog_at := Vector3.ZERO
var plot := Rect2()          # its graveyard's plot (m), to leave by the gate
var gate := Vector3.INF
const VO_Z := "res://audio/vo/zombie/vo_zombie_%s.tres"
static var groan_next := 0.0  # one groan at a time across all the dead


static func _static_init() -> void:
	Cowboy.EXTRA_TYPES["zombie"] = STATS


func _ready() -> void:
	Cowboy.EXTRA_TYPES["zombie"] = STATS
	super._ready()
	parryable = false
	reckless = true
	roof = false
	panic_armed = false
	glint.visible = false
	side = -1.0 if randf() < 0.5 else 1.0
	groan_t = randf_range(1.0, 4.0)
	grave = Vector3(position.x, 0.0, position.z)
	if G.level:
		grave.y = G.level.ground_at(grave.x, grave.z)
		for d: Dictionary in G.level.features:
			if d.get("name", "") == "graveyard" and d.has("gate_pos"):
				var r := Rect2(d.rect)
				if r.grow(0.5).has_point(Vector2(grave.x, grave.z)):
					plot = r
					gate = d.gate_pos
	_bury()


func _make_anim() -> BodyAnim:
	return Shamble.new(self)


func _bury() -> void:
	state = BURIED
	position = grave - Vector3.UP * DEPTH
	vis.visible = false
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO


## Wakes it (after a delay), and the buried dead near it a moment later each.
func wake(delay := 0.0) -> void:
	if state != BURIED or wake_in >= 0.0:
		return
	wake_in = delay
	for c in G.cowboys():
		if c != self and c.has_method("wake") and c.state == BURIED and c.grave.distance_to(grave) < 10.0:
			c.wake(delay + randf_range(0.25, 1.3))


func _rise() -> void:
	state = RISING
	rise_t = 0.0
	vis.visible = true
	yaw = atan2(-(G.player.global_position.x - grave.x), -(G.player.global_position.z - grave.z))
	rotation.y = yaw
	_dirt(1.0)
	Fx.splinters(grave + Vector3.UP * 0.15, 3, Color(0.32, 0.24, 0.17), 2.5)   # the coffin lid
	G.dust.push(grave, 1.4, 2.5, 2.0)
	Sfx.play("land", _vol(), 0.0, 0.6)
	Sfx.play("spawn", _vol() * 0.5, 0.0, 0.55)
	_groan(true)


func _finish_rise() -> void:
	state = WALK
	position = grave
	vis.position = Vector3.ZERO
	body.reset()
	body.melt(0.3)
	collision_layer = G.L_ENEMY
	collision_mask = G.L_WORLD | G.L_ENEMY | G.L_PROP | G.L_PLAYER
	velocity = Vector3.ZERO


func _dirt(k: float) -> void:
	Fx.burst(grave + Vector3.UP * 0.12, int(10 * k) + 2, Color(0.5, 0.36, 0.24, 0.95), 3.2 * k + 1.0, 0.9, 0.11,
			{"grav": 9.0, "spread": 55.0, "radius": 0.3})
	Fx.burst(grave + Vector3.UP * 0.2, int(4 * k) + 1, Color(0.78, 0.62, 0.45, 0.3), 1.2, 1.4, 0.3, {"grow": true, "radius": 0.3})


func _groan(force := false) -> void:
	var t := _now()
	if not force and t < groan_next:
		return
	groan_next = t + 1.4
	_say("grunt")


func _voice_pools() -> Dictionary:
	return {"fire": _vo(VO_Z % "fire"), "grunt": _vo(VO_Z % "grunt"), "death": _vo(VO_Z % "grunt")}


func _say_hurt() -> void:
	_say("grunt")


# ---------------------------------------------------------------- damage: only once it is up

func center() -> Vector3:
	if state == BURIED:
		return global_position - Vector3.UP * 50.0   # out of reach of kicks and blasts
	return super.center()


func hit(dmg: float, dir: Vector3, pos: Vector3, force: float) -> void:
	if state == BURIED:
		return
	var head := is_head(pos)
	hurt(dmg * (HEAD_MUL if head else BODY_MUL), dir, force * 0.6, head, pos)


func hurt(dmg: float, dir: Vector3, knock: float, head := false, at := Vector3.INF) -> void:
	if state == BURIED:
		return
	if state == RISING and knock > 0.0:
		knock = 0.0   # half in the ground: not pushed about
	super.hurt(dmg, dir, knock, head, at)


func ragdoll(imp: Vector3) -> void:
	if state == BURIED:
		return
	if state == RISING:
		_finish_rise()
	atk_t = 0.0
	super.ragdoll(imp)


func stagger(dir: Vector3) -> bool:
	if state != WALK:
		return false
	atk_t = 0.0
	if not super.stagger(dir):
		return false
	rag.numb = true   # the dead stumble but feel nothing
	return true


func launch(v: Vector3) -> void:
	if state != WALK:
		return
	super.launch(v)


func ignite() -> void:
	if state == BURIED:
		return
	if state == RISING:
		_finish_rise()
	super.ignite()
	panic = false


func touch_flame() -> void:
	if state != BURIED:
		super.touch_flame()


func start_panic() -> void:
	pass   # the dead don't scare


func stand_up(pos: Vector3) -> void:
	super.stand_up(pos)
	atk_cd = maxf(atk_cd, 0.5)


# ---------------------------------------------------------------- behaviour

func _physics_process(delta: float) -> void:
	if dead:
		return
	if state == BURIED:
		buried_t += delta
		if wake_in >= 0.0:
			wake_in -= delta
			if wake_in < 0.0:
				_rise()
		elif _flat(G.player.global_position - grave) < RISE_R or buried_t > 75.0:
			wake(0.0)
		return
	if state == RISING:
		_rising(delta)
		return
	if burn_t > 0.0:
		_burn(delta)
		if dead:
			return
	if rag:
		global_position = rag.torso.global_position - Vector3.UP * 1.0 * s
		return
	if up_t > 0.0:
		atk_t = 0.0
		strike = 0.0
		_get_up(delta)
		return
	var pp := G.player.global_position
	var to := pp - global_position
	var dist := Vector2(to.x, to.z).length() + 0.001
	pdist = dist
	# where to: out of the plot by its gate if you are outside it, else straight at you
	var tgt := pp
	var me2 := Vector2(global_position.x, global_position.z)
	if gate != Vector3.INF and plot.grow(-0.3).has_point(me2) and not plot.has_point(Vector2(pp.x, pp.z)):
		tgt = gate
	var want := Vector3(tgt.x - global_position.x, 0, tgt.z - global_position.z)
	want = want.normalized() if want.length() > 0.05 else Vector3.ZERO
	var move := _steer(want, delta) if dist > 0.9 else Vector3.ZERO
	sep_t -= delta
	if sep_t <= 0.0:
		sep_t = 0.25
		sep = _separation() * 0.2
	move += sep
	if move.length() > 1.0:
		move = move.normalized()
	# the swipe: wind up (arms up), then rake down; lands if you are still in reach in front of it
	atk_cd -= delta
	strike = maxf(0.0, strike - delta * 3.5)
	var sp: float = T.speed * (0.7 + 0.45 * maxf(0.0, sin(walk)))   # lurching: a surge on each step
	if burn_t > 0.0:
		sp *= 1.3
	if atk_t > 0.0:
		atk_t -= delta
		sp *= 0.25
		if atk_t <= 0.0:
			_swipe(to, dist)
	elif dist < REACH and atk_cd <= 0.0 and G.state == "play":
		atk_t = WIND
		_groan(true)
	var face := Vector3(to.x, 0, to.z) if tgt == pp else move
	if face.length() > 0.01:
		yaw = lerp_angle(yaw, atan2(-face.x, -face.z), minf(1.0, delta * (5.0 if atk_t > 0.0 else 2.6)))
	rotation.y = yaw
	# (some control off the floor too: a zombie wedged against a crate edge never "lands" and would freeze)
	var a := minf(1.0, delta * (6.0 if is_on_floor() else 2.0))
	velocity.x = lerpf(velocity.x, move.x * sp, a)
	velocity.z = lerpf(velocity.z, move.z * sp, a)
	velocity.y -= 22.0 * delta
	move_and_slide()
	if is_on_floor():
		floor_y = global_position.y
		leapt = false
	elif _tumbles():
		tumble()
		rag.numb = true
		return
	# really stuck (no headway for 2 s) against something low (a headstone, the fence, a crate): heave itself over it
	if is_on_wall() and is_on_floor() and move != Vector3.ZERO and atk_t <= 0.0 and Vector2(velocity.x, velocity.z).length() < 0.35:
		stuck_t += delta
		if stuck_t > 2.0:
			stuck_t = 0.0
			side = -side
			if _low_ahead(move.normalized()):
				velocity.y = 6.2
				leapt = true
	else:
		stuck_t = maxf(0.0, stuck_t - delta)
	var hs := Vector2(velocity.x, velocity.z).length()
	walk += hs * delta * 3.0
	if is_on_floor() and hs > 0.6 and randf() < delta * 3.0:
		Fx.burst(global_position + Vector3.UP * 0.05, 1, Color(0.9, 0.75, 0.55, 0.3), 0.4, 0.6, 0.15, {"grow": true})
	groan_t -= delta
	if groan_t <= 0.0:
		groan_t = randf_range(3.5, 7.5)
		if dist < 22.0:
			_groan()


func _swipe(to: Vector3, dist: float) -> void:
	atk_cd = randf_range((T.cd as Vector2).x, (T.cd as Vector2).y)
	strike = 1.0
	Sfx.play("swing", _vol() * 0.8, 0.0, 0.75)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var u := Vector3(to.x, 0, to.z) / dist
	if dist < HIT_R and fwd.dot(u) > 0.35 and absf(to.y) < 1.4 and G.state == "play":
		G.player.hurt(T.dmg, global_position)
		G.player.velocity += u * 2.5


## Toward want, round whatever is in the way: probes a fan of directions at knee height now and then.
## If it still makes no headway (a dead end behind a wall), it goes off sideways a while, the other way.
func _steer(want: Vector3, delta: float) -> Vector3:
	prog_t += delta
	if prog_t > 1.5:
		var d := _flat(global_position - prog_at)
		prog_t = 0.0
		prog_at = global_position
		if d < 0.6 and detour_t <= 0.0 and want != Vector3.ZERO and pdist > 2.5 and atk_t <= 0.0:
			side = -side
			detour_t = 1.0
			detour = want.rotated(Vector3.UP, side * 1.6)
	if detour_t > 0.0:
		detour_t -= delta
		var from := global_position + Vector3.UP * 0.5
		if G.ray(from, from + detour * 0.8, WALLS).is_empty():
			return detour
		detour = -detour
		return detour
	steer_t -= delta
	if steer_t > 0.0 and steer != Vector3.ZERO:
		return steer if want.dot(steer) > -0.2 else want
	steer_t = 0.25
	steer = want
	if want == Vector3.ZERO:
		return want
	var from := global_position + Vector3.UP * 0.5
	for a in [0.0, 0.55, 1.1, 1.65]:
		for sg in ([1.0] if a == 0.0 else [side, -side]):
			var d: Vector3 = want.rotated(Vector3.UP, a * sg)
			if G.ray(from, from + d * 1.1, WALLS).is_empty():
				steer = d
				return d
	return want


func _rising(delta: float) -> void:
	rise_t += delta
	var u := clampf(rise_t / RISE_T, 0.0, 1.0)
	# hauls itself up in heaves, not a smooth lift
	var e := u * u * (3.0 - 2.0 * u)
	var heave := sin(u * PI * 3.0) * 0.06 * (1.0 - u)
	position = grave - Vector3.UP * (DEPTH * (1.0 - e) - heave)
	if u > 0.35 and collision_layer == 0:
		collision_layer = G.L_ENEMY   # shootable once its chest is out
	dirt_t -= delta
	if dirt_t <= 0.0 and u < 0.85:
		dirt_t = 0.28
		_dirt(0.35)
	if u >= 1.0:
		_finish_rise()
		G.dust.push(grave, 1.0, 1.5, 1.0)


# ---------------------------------------------------------------- looks

func _process(delta: float) -> void:
	if dead or rag:
		return
	if state == BURIED:
		return
	if state == RISING:
		(body as Shamble).climb(clampf(rise_t / RISE_T, 0.0, 1.0), rise_t, (grave.y - position.y) / s)
		return
	super._process(delta)   # hit flash, charring, the big-blast knockdown, then the body (Shamble)


## How the dead move: bent forward, head lolling, elbows bent and hands out in front, one foot dragging.
class Shamble extends BodyAnim:
	var z: Cowboy      # (its own script's variables are read through get-by-name: this class is inside that script)

	func _init(c: Cowboy) -> void:
		super(c)
		z = c
		two = false

	## In step with its lurching walk (enemy_zombie: a surge every so often), short steps.
	func _phase(_delta: float) -> void:
		cycle = PI / 3.0 / cb.s
		duty = 0.62
		run = 0.0
		ph = fposmod(cb.walk / PI, 1.0)

	## It hurries off the bad leg.
	func _duty(i: int) -> float:
		return 0.68 if i == 0 else 0.5

	func _drag(i: int) -> float:
		return 1.0 if i == 0 else 0.75

	func _clear(i: int) -> float:
		return 1.0 if i == 0 else 0.12

	func _style() -> void:
		var limp := maxf(0.0, -cos(ph * TAU - PI * duty)) * w    # on the bad leg
		pel.x -= 0.1
		pel.z -= 0.1 * limp
		che.x -= 0.2 + 0.05 * limp
		che.z += sin(cb.walk) * 0.09 - 0.06 * limp
		hip.y -= 0.025 + 0.035 * limp
		var atk: float = z.atk_t
		if atk > 0.0:      # rears back, then falls on you with the swipe
			che.x += 0.3 * (1.0 - atk / WIND)
		else:
			che.x -= 0.3 * float(z.strike)

	func _torso(delta: float) -> void:
		super(delta)
		q[HEAD] = q[HEAD] * Quaternion.from_euler(Vector3(-0.08, 0, 0.24 + sin(clock * 0.9) * 0.1))

	func _arms(_delta: float) -> void:
		var wk := cb.walk
		var atk: float = z.atk_t
		var st: float = z.strike
		var a := Vector3(0.85 + sin(wk * 0.5 + 1.0) * 0.14, 0.12, -0.12)
		var b := Vector3(0.68 + sin(wk * 0.5) * 0.18, -0.1, 0.12)
		var ea := 0.6 + sin(wk * 0.5 + 2.1) * 0.12 + sin(clock * 2.3) * 0.05
		var eb := 0.75 + sin(wk * 0.5 + 1.2) * 0.12
		if atk > 0.0:      # both arms up and back, elbows cocked
			var k := smoothstep(0.0, 0.8, 1.0 - atk / WIND)
			a = a.lerp(Vector3(2.45, 0.15, -0.25), k)
			b = b.lerp(Vector3(2.55, -0.15, 0.25), k)
			ea = lerpf(ea, 1.2, k)
			eb = lerpf(eb, 1.1, k)
		elif st > 0.0:     # raked down
			var x := lerpf(0.55, 2.45, st * st)
			a = Vector3(x, 0.3 * st, -0.12)
			b = Vector3(x + 0.15, -0.3 * st, 0.12)
			ea = 0.3 + 0.8 * st * st
			eb = ea
		shoulder_l = SHOULDER_AT * Vector3(-1, 1, 1)
		var ci := cq.inverse()
		q[ARM_L] = ci * _turn(al) * Quaternion.from_euler(a)
		q[ARM_R] = ci * _turn(ar) * Quaternion.from_euler(b)
		q[FORE_L] = Quaternion(Vector3.RIGHT, ea)
		q[FORE_R] = Quaternion(Vector3.RIGHT, eb)

	## Climbing out of the grave: u 0 .. 1, t seconds of it, up: how far above its feet the ground is (body metres).
	## The hands claw at the edge one after the other and push down on it, then a foot comes up over it.
	func climb(u: float, t: float, up: float) -> void:
		clock = t
		got = 0.0
		got_dir = Vector3.ZERO
		got_most = 0.0
		got_at = Vector3.INF
		w = 0.0
		var late := smoothstep(0.7, 1.0, u)
		hip = Vector3(sin(t * 5.0) * 0.03, 0.86, 0.04)
		pq = Quaternion.from_euler(Vector3(-0.4 * (1.0 - u) - 0.12, sin(t * 4.0) * 0.12, sin(t * 5.0) * 0.1))
		cq = Quaternion.from_euler(Vector3(-0.5 * sin(PI * clampf(u, 0.0, 1.0)) - 0.2, sin(t * 4.0 + 0.5) * 0.2 * (1.0 - late), sin(t * 5.0 + 0.7) * 0.12))
		q[PELVIS] = pq
		q[CHEST] = pq.inverse() * cq
		q[HEAD] = cq.inverse() * Quaternion.from_euler(Vector3(0.45 * (1.0 - late), 0, 0.24))
		chest_at = hip + pq * CHEST_AT
		_arms(0.0)
		for i in 2:
			var sd := -1.0 if i == 0 else 1.0
			var claw := sin(t * 7.0 + i * 2.6)
			_reach(chest_at + cq * (SHOULDER_AT * Vector3(sd, 1, 1)), Vector3(0.3 * sd, up + 0.05 + maxf(0.0, claw) * 0.3, -0.36 - 0.12 * claw), Vector3(0.8 * sd, 0.3, 0.5))
			var n := ARM_L + i * 2
			q[n] = (cq.inverse() * ik_a).slerp(q[n], late)
			q[n + 1] = Quaternion(Vector3.RIGHT, ik_b).slerp(q[n + 1], late)
			# hanging below, then up over the edge: the left one first
			var over := 1.0 - (smoothstep(0.42, 0.62, up) if i == 0 else smoothstep(0.06, 0.3, up))
			var hang := Vector3(0.1 * sd, SOLE + 0.03 + 0.05 * sin(t * 6.0 + i * 3.0), 0.1)
			var edge := Vector3(0.13 * sd, up + SOLE, (-0.3 if i == 0 else 0.15) * smoothstep(0.0, 0.4, up) - 0.02)
			_leg(i, hang.lerp(edge, over), 0.0, -0.5 * (1.0 - over))
		_write()


## Grey-green skin, sunken dead eyes, a slack jaw, torn and faded clothes, a battered hat or none.
func _build_meshes() -> Dictionary:
	var skin: Color = Boxes.jit(SKINS_Z.pick_random(), 0.04)
	var shirt: Color = (SHIRTS.pick_random() as Color).lerp(Color(0.42, 0.42, 0.37), 0.55).darkened(0.25)
	var torn := Boxes.dark(shirt, 0.75)
	var vest: Color = (VESTS.pick_random() as Color).darkened(0.15)
	var pants: Color = (PANTS.pick_random() as Color).lerp(Color(0.3, 0.3, 0.27), 0.4).darkened(0.2)
	var hair: Color = (HAIRS.pick_random() as Color).lerp(Color(0.4, 0.4, 0.36), 0.4)
	var dirt := Color(0.36, 0.27, 0.19)
	var G_ := GAUNT
	var body := torso_parts(G_, shirt, pants, skin, Boxes.dark(LEATHER, 0.75), Boxes.dark(EBRASS, 0.6))
	# the shirt hangs open over grey ribs, its hem in rags over the belt
	body.append(Skel.strip(G_, [[1.33, 0.0, 0.03], [1.25, 0.012, 0.055], [1.14, 0.03, 0.075], [1.05, 0.045, 0.062], [0.985, 0.05, 0.012]], 0.007, skin, Boxes.SKIN, false, 0.0))
	for k in 4:
		var y := 1.2 - k * 0.048
		var ring := []
		for x in [-0.03, 0.03, 0.085]:
			var p := Skel.spot(G_, y - absf(x - 0.02) * 0.2, Skel.angle_at(G_, y, x), 0.008)
			ring.append([p.x, p.y, p.z, 0.016, 0.017 if x == 0.03 else 0.008])
		body.append(Skel.open(Boxes.loft(ring, Boxes.dark(skin, 0.7), Boxes.SKIN, 2.0, 4)))
	for sd in [-1.0, 1.0]:     # the torn edges
		body.append(Skel.strip(G_, [[1.33, 0.035 * sd, 0.012], [1.25, 0.012 + 0.062 * sd, 0.012], [1.14, 0.03 + 0.082 * sd, 0.014], [1.05, 0.045 + 0.066 * sd, 0.012], [0.98, 0.05 + 0.015 * sd, 0.01]], 0.014, torn, Boxes.CLOTH, false, 0.008))
	body.append(Skel.robe(G_, [[0.945, 0.02, 0.006], [0.895, 0.035, 0.026], [0.815, 0.05, 0.036]], 11, torn, 0.006, true, 0, Boxes.CLOTH, 0.035))
	body.append(Skel.strip(G_, [[1.27, 0.1, 0.03], [1.2, 0.07, 0.06], [1.1, 0.06, 0.03]], 0.007, dirt, Boxes.CLOTH, true, 0.0))
	if randf() < 0.6:   # what's left of a vest: one side of it
		body.append(Skel.robe(G_, [[1.335, 0.075, 0.012], [1.25, 0.08, 0.016], [1.12, 0.09, 0.018], [1.0, 0.09, 0.02], [0.93, 0.08, 0.03]], 6, vest, 0.01, false, -1, Boxes.CLOTH, 0.03))
	var hat_l := []
	if randf() < 0.6:   # a battered hat
		hat_l = hat_parts((HATS.pick_random() as Color).lerp(Color(0.3, 0.29, 0.26), 0.4), "slouch", Color(-1, 0, 0), 0.94)
	else:   # bare-headed: a few wisps on a grey scalp
		hat_l = [Boxes.loft([[0, -0.085, 0.012, 0.2, 0.216], [0, -0.05, 0.012, 0.15, 0.16], [0, -0.028, 0.01, 0.06, 0.07]], Boxes.dark(skin, 0.94), Boxes.SKIN, 2.3, 9),
			Boxes.loft([[-0.04, -0.04, -0.05, 0.04, 0.02], [-0.07, -0.04, 0.03, 0.05, 0.022], [-0.08, -0.1, 0.1, 0.04, 0.014]], hair, 0, 2.2, 6),
			Boxes.loft([[0.04, -0.034, -0.03, 0.03, 0.02], [0.07, -0.045, 0.05, 0.05, 0.022], [0.06, -0.12, 0.11, 0.03, 0.014]], hair, 0, 2.2, 6)]
	var leg := [
		Skel.open(Boxes.loft([[0, 0.05, 0, 0.12, 0.14], [0, 0.0, 0, 0.158, 0.176], [0, -0.1, -0.002, 0.152, 0.168], [0, -0.24, -0.004, 0.13, 0.142], [0, -0.33, -0.006, 0.122, 0.136], [0, -0.42, 0.002, 0.116, 0.128], [0, -0.5, 0.004, 0.122, 0.136]], pants, Boxes.CLOTH, 2.3, 8), 1),
		Skel.robe([[-0.47, 0.12, 0.134, 0.004], [-0.62, 0.142, 0.16, 0.004]], [[-0.47, 0.0, 0.0], [-0.605, 0.0, 0.004]], 9, Boxes.dark(pants, 0.85), 0.006, true, 0, Boxes.CLOTH, 0.03),
		Skel.open(Boxes.loft([[0, -0.5, 0.002, 0.075, 0.085], [0, -0.66, 0.004, 0.066, 0.078]], skin, Boxes.SKIN, 2.2, 7)),
		Skel.open(Boxes.loft([[0, -0.35, -0.06, 0.08, 0.075], [0, -0.35, -0.08, 0.055, 0.05]], skin, Boxes.SKIN, 2.2, 7), 2)]      # a bare knee
	leg.append_array(leg_parts(pants, Boxes.dark(LEATHER, 0.75), 1.0, false).slice(1))
	var arms := []
	for sd in [-1.0, 1.0]:
		var arm := [
			Skel.open(Boxes.loft([[-0.034 * sd, 0.026, 0, 0.056, 0.064], [-0.026 * sd, 0.014, 0, 0.106, 0.108], [-0.014 * sd, -0.024, 0, 0.128, 0.13], [-0.003 * sd, -0.09, 0, 0.114, 0.12], [0, -0.2, 0, 0.1, 0.106], [0, -0.3, 0, 0.104, 0.11]], shirt, Boxes.CLOTH, 2.2, 8), 1),
			Skel.robe([[-0.27, 0.108, 0.114, 0.0], [-0.34, 0.124, 0.13, 0.0]], [[-0.275, 0.0, 0.002], [-0.34, 0.0, 0.004]], 8, torn, 0.006, true, 0, Boxes.CLOTH, 0.035),
			Skel.open(Boxes.loft([[0, -0.28, 0.0, 0.074, 0.08], [0, -0.35, 0, 0.066, 0.07], [0, -0.44, 0, 0.044, 0.05], [0, -0.47, 0, 0.046, 0.052]], skin, Boxes.SKIN, 2.3, 7)),
			Skel.open(Boxes.loft([[0, -0.46, 0, 0.044, 0.052], [0, -0.505, 0, 0.05, 0.09], [0, -0.55, -0.002, 0.036, 0.084]], skin, Boxes.SKIN, 2.6, 7), 2)]
		for k in 4:      # bony fingers, half curled, dark nails
			var z := -0.036 + k * 0.024
			var l := 0.085 - absf(k - 1.3) * 0.012
			arm.append(Skel.open(Boxes.loft([[0, -0.54, z, 0.02, 0.02], [sd * 0.006, -0.54 - l * 0.55, z * 1.15, 0.021, 0.021], [-sd * 0.02, -0.545 - l, z * 1.2, 0.01, 0.01]], Boxes.dark(skin, 0.86), Boxes.SKIN, 2.0, 5), 2))
		arm.append(Skel.open(Boxes.loft([[-sd * 0.012, -0.485, -0.036, 0.022, 0.024], [-sd * 0.03, -0.53, -0.062, 0.02, 0.02], [-sd * 0.036, -0.562, -0.066, 0.008, 0.008]], Boxes.dark(skin, 0.86), Boxes.SKIN, 2.0, 5), 2))
		arms.append(arm)
	return {"body": body, "head": _dead_head(skin, hair), "hat": hat_l, "leg": leg, "arm_l": arms[0], "arm_r": arms[1]}


## A skull under tight skin: deep sockets, cheekbones, a hole for a nose, the jaw hanging open.
static func _dead_head(skin: Color, hair: Color) -> Array:
	var dk := Boxes.dark(skin, 0.82)
	const SKULL := [[1.668, 0.07, 0.08, 0.01], [1.65, 0.145, 0.16, 0.008], [1.612, 0.196, 0.216, 0.005], [1.568, 0.208, 0.234, 0.0], [1.527, 0.2, 0.212, 0.008],
		[1.495, 0.188, 0.21, 0.004], [1.465, 0.15, 0.196, 0.0], [1.45, 0.128, 0.18, 0.0]]
	var tooth := Color(0.74, 0.69, 0.5)
	var out := [Skel.open(Skel.trunk(SKULL, skin, Boxes.SKIN, 12, 2.5), 2),
		Skel.open(Boxes.loft([[0, 1.47, 0.0, 0.112, 0.16], [0, 1.405, -0.008, 0.108, 0.146]], SOCKET, 0, 2.4, 9)),          # the open mouth
		Boxes.loft([[0, 1.43, 0.022, 0.156, 0.09], [0, 1.4, 0.0, 0.158, 0.13], [0, 1.385, -0.018, 0.142, 0.162], [0, 1.362, -0.026, 0.108, 0.13], [0, 1.352, -0.03, 0.05, 0.06]], skin, Boxes.SKIN, 2.5, 10),
		Boxes.loft([[0, 1.545, -0.106, 0.024, 0.024], [0, 1.515, -0.117, 0.022, 0.022], [0, 1.502, -0.112, 0.02, 0.014]], dk, Boxes.SKIN, 2.2, 5),
		Skel.open(Boxes.loft([[0, 1.497, -0.095, 0.034, 0.028], [0, 1.495, -0.107, 0.024, 0.02]], SOCKET, 0, 2.2, 6), 2),
		Skel.robe(HEAD, [[1.61, 0.085, 0.004], [1.56, 0.1, 0.006], [1.5, 0.102, 0.008], [1.42, 0.09, 0.016]], 8, hair, 0.008, false, 0, 0, 0.035)]
	for k in 5:      # a few teeth, some gone
		var x := (k - 2) * 0.018
		if k != 1:
			out.append(Skel.open(Boxes.loft([[x, 1.468, -0.09 + absf(x) * 0.25, 0.015, 0.014], [x, 1.444 + 0.004 * (k % 2), -0.092 + absf(x) * 0.25, 0.011, 0.009]], tooth, 0, 40.0, 4), 2))
		if k != 3:
			out.append(Skel.open(Boxes.loft([[x, 1.41, -0.086 + absf(x) * 0.25, 0.01, 0.009], [x, 1.388, -0.086 + absf(x) * 0.25, 0.014, 0.014]], tooth, 0, 40.0, 4), 1))
	for sd in [-1.0, 1.0]:
		var e := Vector3(sd * 0.047, 1.526, 0.0)
		out.append(Skel.open(Boxes.loft([[e.x, e.y, -0.085, 0.064, 0.05], [e.x, e.y, -0.101, 0.052, 0.04]], SOCKET, 0, 2.2, 8), 2))
		out.append(Skel.open(Boxes.loft([[e.x, e.y, -0.095, 0.03, 0.03], [e.x, e.y, -0.108, 0.022, 0.022], [e.x, e.y, -0.112, 0.008, 0.008]], DEAD_EYE, 0, 2.0, 6), 2))
		out.append(Skel.open(Boxes.loft([[sd * 0.01, 1.55, -0.108, 0.026, 0.022], [sd * 0.05, 1.558, -0.108, 0.03, 0.026], [sd * 0.092, 1.54, -0.082, 0.026, 0.02]], skin, Boxes.SKIN, 2.2, 5)))
		out.append(Skel.open(Boxes.loft([[sd * 0.026, 1.49, -0.1, 0.02, 0.016], [sd * 0.062, 1.495, -0.094, 0.03, 0.026], [sd * 0.096, 1.505, -0.05, 0.03, 0.022]], skin, Boxes.SKIN, 2.2, 5)))
		out.append(Boxes.loft([[sd * 0.104, 1.49, 0.006, 0.018, 0.02], [sd * 0.112, 1.515, 0.004, 0.02, 0.038], [sd * 0.108, 1.545 if sd > 0.0 else 1.53, 0.006, 0.012, 0.02]], dk, Boxes.SKIN, 2.0, 5))
	out.append(Boxes.loft([[0.078, 1.462, -0.04, 0.02, 0.05], [0.082, 1.43, -0.034, 0.012, 0.04]], ROT, Boxes.SKIN, 2.0, 6))
	return out