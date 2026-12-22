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
	var shirt := Color(0.55, 0.5, 0.42)
	var vest := Color(0.12, 0.1, 0.09)
	var hat := Color(0.07, 0.065, 0.06)
	var pants := Color(0.2, 0.18, 0.17)
	var red := Color(0.62, 0.08, 0.06)
	var eye := Color(0.08, 0.06, 0.05)
	var body := [
		[0, 0.87, 0, 0.4, 0.07, 0.22, LEATHER], [0, 0.87, -0.115, 0.08, 0.055, 0.015, EBRASS], [0, 0.79, 0, 0.32, 0.1, 0.15, pants],
		[-0.22, 0.74, 0.0, 0.07, 0.22, 0.11, LEATHER],
		[0, 1.12, 0, 0.4, 0.46, 0.22, shirt],
		[-0.115, 1.12, -0.116, 0.14, 0.44, 0.015, vest], [0.115, 1.12, -0.116, 0.14, 0.44, 0.015, vest], [0, 1.12, 0.116, 0.4, 0.44, 0.015, vest],
		[0, 1.37, 0, 0.1, 0.06, 0.1, skin], [0, 1.5, 0, 0.24, 0.25, 0.23, skin],
		[0, 1.5, 0.1, 0.25, 0.22, 0.04, hair], [-0.12, 1.5, 0.03, 0.01, 0.16, 0.14, hair], [0.12, 1.5, 0.03, 0.01, 0.16, 0.14, hair],
		[-0.055, 1.535, -0.117, 0.036, 0.026, 0.006, eye], [0.055, 1.535, -0.117, 0.036, 0.026, 0.006, eye],
		[-0.055, 1.567, -0.117, 0.05, 0.012, 0.006, hair], [0.055, 1.567, -0.117, 0.05, 0.012, 0.006, hair],
		# red mask up to the eyes
		[0, 1.45, -0.119, 0.248, 0.12, 0.012, red], [0, 1.395, -0.126, 0.12, 0.07, 0.008, red],
		# long duster to the shins, and a shoulder cape
		[0, 0.84, 0.125, 0.44, 1.1, 0.03, coat], [-0.215, 0.84, 0, 0.03, 1.1, 0.25, coat], [0.215, 0.84, 0, 0.03, 1.1, 0.25, coat],
		[-0.15, 0.87, -0.125, 0.12, 1.02, 0.02, coat], [0.15, 0.87, -0.125, 0.12, 1.02, 0.02, coat],
		[0, 1.3, 0.005, 0.5, 0.14, 0.3, Boxes.dark(coat, 0.85)],
		# bandolier across the chest
		[0, 1.12, -0.138, 0.06, 0.5, 0.014, LEATHER, 0, 0, 0, 0.7],
	]
	for n in 4:
		var t := -0.15 + n * 0.1
		body.append([t * 0.75, 1.12 - t * 0.85, -0.148, 0.025, 0.045, 0.012, EBRASS, 0, 0, 0, 0.7])
	var hat_l := [[0, -0.05, 0, 0.54, 0.02, 0.5, hat], [0, 0.05, 0, 0.26, 0.18, 0.25, hat], [0, -0.022, 0, 0.266, 0.035, 0.256, red],
		[0, 0.141, 0, 0.255, 0.005, 0.245, Boxes.dark(hat, 0.8)]]
	var leg := [[0, -0.4, 0, 0.14, 0.66, 0.16, pants], [0, -0.77, -0.02, 0.145, 0.14, 0.22, LEATHER], [0, -0.66, 0, 0.15, 0.08, 0.17, LEATHER],
		[0, -0.8, 0.1, 0.02, 0.04, 0.04, ESTEEL]]
	var arm := [[0, -0.22, 0, 0.12, 0.46, 0.13, coat], [0, -0.5, 0, 0.1, 0.1, 0.1, Boxes.dark(LEATHER, 0.7)]]
	var arm_gun := arm.duplicate()
	var blk := Color(0.12, 0.12, 0.13)
	arm_gun.append_array([
		[0, -0.36, 0.05, 0.045, 0.22, 0.08, EWOOD], [0, -0.55, -0.01, 0.045, 0.17, 0.065, ESTEEL],
		[0, -0.53, 0.05, 0.012, 0.1, 0.04, ESTEEL], [0, -0.74, 0.0, 0.046, 0.22, 0.05, EWOOD],
		[0, -1.0, -0.02, 0.028, 0.74, 0.028, ESTEEL],
		# the scope: a long tube on two rings, with wider ends
		[0, -0.62, -0.075, 0.034, 0.38, 0.034, blk], [0, -0.44, -0.075, 0.05, 0.05, 0.05, blk], [0, -0.8, -0.075, 0.052, 0.06, 0.052, blk],
		[0, -0.53, -0.048, 0.016, 0.022, 0.024, ESTEEL], [0, -0.7, -0.048, 0.016, 0.022, 0.024, ESTEEL],
	])
	var head := []
	var torso := []
	for b in body:
		(head if float(b[1]) >= 1.39 else torso).append(b)
	return {"body": torso, "head": head, "hat": hat_l, "leg": leg, "arm_l": arm, "arm_r": arm_gun}
