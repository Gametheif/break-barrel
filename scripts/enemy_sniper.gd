extends Cowboy
## The sniper on the sniper tower (feat_sniper_tower.gd). Holds the platform (roof-style, never comes down),
## twice a rifleman's hp, a long scoped rifle and a long reach.
##
## Its shots can't be parried (parryable = false, and it never uses the parry path at all). Instead each
## shot is telegraphed for AIM_T seconds: a red scope glint and a red sight line that follows you, then
## LOCK_T before the shot the line goes solid and stops following: step off it and the round
## misses. Get behind something at any point and it lowers the rifle (Cowboy._can_shoot). Red instead of the usual gold/cyan glint, no parry ring on the HUD (it never sets aim_t),
## and the first time it aims a banner says the pan won't help. Pan and kick can't one-shot it: it is braced
## (no ragdoll, no knock-back off the platform) and a parry hit is capped. Bullets (and blasts) kill it.

const AIM_T := 1.7          # whole telegraph (s)
const LOCK_T := 0.5         # the last part: the line is fixed, step off it
const HIT_R := 0.55         # how close to the locked line your chest must be to be hit (m)
const DMG := 30.0
const PARRY_CAP := 20.0     # most a parry hit could ever take (its rounds never come back, but just in case)

static var glint_red: StandardMaterial3D
static var line_mat: StandardMaterial3D
static var told := false    # the "pan won't help" banner, once per game

var snipe_t := 0.0          # > 0 while aiming (its own timer, not aim_t: no parry ring, no parry slot)
var locked := false
var lock_pos := Vector3.ZERO
var line: MeshInstance3D
var scope: Node3D


func _init() -> void:
	parryable = false
	var r: Dictionary = Cowboy.TYPES.rifleman
	Cowboy.EXTRA_TYPES["sniper"] = {"s": 1.0, "hp": float(r.hp) * 2.0, "speed": 0.0, "range": Vector2(18, 52),
		"cd": Vector2(3.2, 4.6), "dmg": DMG, "acc": 0.95, "bounty": 250, "gun": "rifle", "coat": true}


func _ready() -> void:
	super._ready()
	body.grip = 0.7
	body.keep_hands = true
	muzzle.position = Vector3(0, -1.37 + Skel.ELBOW, -0.03)
	scope = Node3D.new()
	scope.position = Vector3(0, -0.8 + Skel.ELBOW, -0.075)
	bones.fore_r.add_child(scope)
	if glint_red == null:
		glint_red = Fx.glow_mat(Color(2.6, 0.35, 0.22), false, true)
		line_mat = Fx.glow_mat(Color(2.0, 0.15, 0.1, 0.5))
	for q in glint.get_children():
		q.material_override = glint_red
	line = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1, 1, 1)
	line.mesh = bm
	line.top_level = true
	line.visible = false
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.material_override = line_mat.duplicate()
	add_child(line)


# ---------------------------------------------------------------- braced: no knock-down, no parry kill

func tumble() -> void:
	pass


func stagger(_dir: Vector3) -> bool:
	return false   # (braced: it only flinches)


func ragdoll(imp: Vector3) -> void:
	if dead:
		return
	flash = 0.15
	recoil = 1.0    # a flinch, but it keeps its footing on the platform


func launch(_v: Vector3) -> void:
	pass


func parry_hit(imp: Vector3) -> void:
	flash = 0.2
	bleed(center(), imp, PARRY_CAP)
	hurt(minf(PARRY_CAP, hp - 1.0) if hp > 1.0 else 0.0, imp.normalized(), 0.0)


func hurt(dmg: float, dir: Vector3, knock: float, head := false, at := Vector3.INF) -> void:
	super.hurt(dmg, dir, 0.0, head, at)   # no knock-back: it would push it off the tower
	velocity = Vector3.ZERO


# ---------------------------------------------------------------- aiming and the shot

func _start_aim() -> void:
	if snipe_t > 0.0:
		return
	snipe_t = AIM_T
	locked = false
	cd = 99.0    # (set properly when it fires)
	Sfx.play("cock", _vol())
	if not told and G.hud:
		told = true
		G.hud.show_banner("SNIPER", "red glint · the pan can't stop his rounds · get off the red line, or shoot him down", 3.5)


func _aims() -> bool:
	return snipe_t > 0.0


func _target() -> Vector3:
	return G.player.global_position + Vector3.UP * 1.3


func _physics_process(delta: float) -> void:
	var arm0 := arm_a
	super._physics_process(delta)
	if dead or rag:
		snipe_t = 0.0
		return
	if snipe_t <= 0.0:
		return
	if burn_t > 0.0 or G.state != "play":
		snipe_t = 0.0
		cd = 1.5
		return
	if not _can_shoot():   # you got behind something: it lowers the rifle and waits for you
		snipe_t = 0.0
		locked = false
		cd = randf_range(0.6, 1.2)
		return
	snipe_t -= delta
	if not locked and snipe_t <= LOCK_T:
		locked = true
		lock_pos = _target()
		Sfx.play("break_close", _vol() * 0.8)
	var aim_to := lock_pos if locked else _target()
	var dist := Vector2(aim_to.x - global_position.x, aim_to.z - global_position.z).length() + 0.001
	var pitch := atan2(aim_to.y - (global_position.y + 1.32 * s), dist)
	arm_a = arm0 + (PI / 2 + pitch - arm0) * minf(1.0, delta * 14.0)
	if snipe_t <= 0.0:
		snipe_t = 0.0
		shoot()
		var cdr: Vector2 = T.cd
		cd = randf_range(cdr.x, cdr.y)


func shoot() -> void:
	var mz := muzzle.global_position
	var tgt := lock_pos if locked else _target()
	locked = false
	var d := (tgt - mz).normalized()
	recoil = 1.0
	Sfx.play("eshot", _vol())
	Sfx.play("sniper", _vol() * 0.5)
	Fx.flash(mz, Color(1, 0.75, 0.4), 2.2, 6.0, 0.06)
	Fx.burst(mz, 4, Color(1.2, 0.75, 0.3), 2.4, 0.08, 0.1, {"add": true, "dir": d, "spread": 15.0})
	Fx.burst(mz, 4, Color(0.82, 0.8, 0.76, 0.22), 0.8, 1.2, 0.15, {"grow": true, "dir": d, "spread": 25.0})
	var ex: Array[RID] = [get_rid()]
	var far := mz + d * (mz.distance_to(tgt) + 30.0)
	# the player: hit if the chest is still close to the locked line (and nothing solid is in between)
	var chest := _target()
	var along := (chest - mz).dot(d)
	var off := (mz + d * along).distance_to(chest)
	if along > 0.0 and off < HIT_R:
		var wall := G.shot_ray(mz, chest - d * 0.4, G.L_WORLD | G.L_PROP, ex)
		if not wall:
			_shot_trail(mz, chest - d * 0.6)
			G.player.hurt(DMG, global_position)
			if G.player.parry_t > 0.0 and G.hud:   # tried to parry it: tell them why that failed
				G.hud.show_banner("NO PARRY", "a sniper round goes clean through the pan", 1.8)
			return
	var h := G.shot_ray(mz, far, G.L_WORLD | G.L_PROP, ex)
	var end: Vector3 = h.position if h else far
	_shot_trail(mz, end)
	if h:
		Fx.sparks(end, h.normal, 5)
		if h.collider.has_method("hit"):
			h.collider.hit(12.0, d, end, 0.5)
	Sfx.play("ricochet", 1.0, 0.05)


# ---------------------------------------------------------------- visuals

func _process(delta: float) -> void:
	super._process(delta)
	if dead or rag or snipe_t <= 0.0 or burn_t > 0.0:
		line.visible = false
		if not dead and rag == null and burn_t <= 0.0:
			glint.visible = false
		return
	var cam_pos: Vector3 = G.player.cam.global_position
	var k := 1.0 - snipe_t / AIM_T
	var sp := scope.global_position
	glint.visible = true
	glint.global_position = sp
	var pulse := 0.5 + 0.5 * sin(G.time * 30.0) if locked else 0.0
	var size := (0.16 + 0.22 * k + (0.35 + 0.2 * pulse if locked else 0.0)) * maxf(1.0, sp.distance_to(cam_pos) / 10.0)
	glint.scale = Vector3.ONE * size
	for q in glint.get_children():
		q.material_override = glint_red
	# the sight line: faint and wavering while it tracks, solid once locked; stops short of your eye
	var mz := muzzle.global_position
	var to := lock_pos if locked else _target()
	var full := mz.distance_to(to)
	var ln := maxf(0.1, full - 1.6)
	var dir := (to - mz) / maxf(full, 0.01)
	var w := (0.02 if locked else 0.012) * maxf(1.0, full / 25.0)
	line.visible = true
	var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT)
	line.global_transform = Transform3D(b * Basis.from_scale(Vector3(w, w, ln)), mz + dir * ln / 2.0)
	var a := 0.9 if locked else (0.15 + 0.35 * k) * (0.7 + 0.3 * sin(G.time * 17.0))
	(line.material_override as StandardMaterial3D).albedo_color = Color(2.0, 0.15, 0.1, a)


## Look: a long charcoal duster with a shoulder cape, a flat-crowned black hat with a red band, a red mask,
## a brass bandolier; a long rifle with a scope.
func _build_meshes() -> Dictionary:
	var skin: Color = SKINS.pick_random()
	var hair: Color = HAIRS.pick_random()
	var coat := Boxes.jit(Color(0.2, 0.19, 0.18), 0.05)
	var pants := Color(0.2, 0.18, 0.17)
	var red := Color(0.62, 0.08, 0.06)
	var glove := Boxes.dark(LEATHER, 0.7)
	var body := torso_parts(TRIM, Color(0.55, 0.5, 0.42), pants, skin, LEATHER, EBRASS, false)
	var d := coat_parts(coat, 0.36)
	body.append_array(d.body)
	# the cape: over the tops of the arms, open in front
	const CAPE := [[1.392, 0.17, 0.165, 0.008], [1.375, 0.3, 0.22, 0.006], [1.345, 0.53, 0.275, 0.004], [1.28, 0.64, 0.31, 0.004], [1.18, 0.66, 0.34, 0.008]]
	body.append(Skel.robe(CAPE, [[1.39, 0.05, 0.0], [1.372, 0.06, 0.0], [1.335, 0.075, 0.0], [1.27, 0.09, 0.0], [1.19, 0.115, 0.0]], 14, Boxes.dark(coat, 0.8), 0.012, true, 0, Boxes.CLOTH, 0.006))
	# a bandolier from the right shoulder to the left hip, with rifle rounds
	body.append(Skel.strap(COAT, 1.13, 0.05, 0.012, LEATHER, 0.13, 0.0, 20))
	for n in 7:
		var a := -0.72 + n * 0.17
		var p := Skel.spot(COAT, 1.13 + 0.13 * sin(a), a, 0.021)
		body.append(Boxes.loft([[p.x, p.y - 0.028, p.z, 0.018, 0.018], [p.x, p.y + 0.014, p.z, 0.017, 0.017], [p.x, p.y + 0.034, p.z, 0.006, 0.006]], EBRASS, Boxes.BRASS, 2.0, 6))
	var arms := []
	for sd in [-1.0, 1.0]:
		arms.append(arm_parts(sd, coat, glove, 1.06) + hand_parts(sd, glove, 1.03))
	var blk := Color(0.13, 0.13, 0.14)
	var gun := gun_parts("rifle")
	gun.append_array([
		Boxes.rod(Vector3(0, -1.09, -0.03), Vector3(0, -1.37, -0.03), 0.0145, 0.012, ESTEEL, Boxes.METAL, 8),
		# the scope: a long tube on two rings, with wider ends
		Boxes.loft([[0, -0.41, -0.078, 0.046, 0.046], [0, -0.47, -0.078, 0.048, 0.048], [0, -0.49, -0.078, 0.034, 0.034], [0, -0.75, -0.078, 0.034, 0.034], [0, -0.785, -0.078, 0.052, 0.052], [0, -0.83, -0.078, 0.054, 0.054]], blk, Boxes.METAL, 2.0, 10),
		Boxes.rod(Vector3(0, -0.6, -0.078), Vector3(0.0, -0.6, -0.106), 0.012, 0.011, blk, Boxes.METAL, 6)])
	for y in [-0.53, -0.71]:
		gun.append(Boxes.loft([[0, y - 0.009, -0.078, 0.044, 0.044], [0, y + 0.009, -0.078, 0.044, 0.044]], EBRASS, Boxes.BRASS, 2.0, 8))
		gun.append(Boxes.loft([[0, y, -0.03, 0.014, 0.024], [0, y, -0.066, 0.014, 0.018]], ESTEEL, Boxes.METAL, 3.0, 5))
	d.merge({"body": body, "head": head_parts(skin, hair, "mask", red), "hat": hat_parts(Color(0.1, 0.092, 0.085), "gambler", red, 1.13), "leg": leg_parts(pants, Boxes.jit(LEATHER, 0.1)),
		"arm_l": arms[0], "arm_r": arms[1] + gun}, true)
	return d