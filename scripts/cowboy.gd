class_name Cowboy extends CharacterBody3D
## Outlaw AI. Keeps its preferred range, strafes, hops over cover, and telegraphs every shot:
## its gun glints for G.AIM seconds before firing. That glint is the player's parry cue.

const TYPES := {
	"gunslinger": {"s": 1.0, "hp": 35.0, "speed": 2.8, "range": Vector2(5, 11), "cd": Vector2(1.8, 3.2), "dmg": 10.0, "acc": 0.8, "bounty": 50, "gun": "revolver"},
	"rifleman": {"s": 1.0, "hp": 30.0, "speed": 2.4, "range": Vector2(9, 18), "cd": Vector2(2.6, 4.0), "dmg": 18.0, "acc": 0.85, "bounty": 80, "gun": "rifle", "coat": true},
	"brute": {"s": 1.25, "hp": 140.0, "speed": 2.0, "range": Vector2(3, 8), "cd": Vector2(2.2, 3.4), "dmg": 24.0, "acc": 0.9, "bounty": 150, "gun": "shotgun", "belly": true},
}
const SHIRTS := [Color(0.7, 0.22, 0.16), Color(0.3, 0.38, 0.62), Color(0.85, 0.78, 0.64), Color(0.38, 0.48, 0.32), Color(0.55, 0.3, 0.45), Color(0.78, 0.55, 0.25)]
const VESTS := [Color(0.15, 0.12, 0.1), Color(0.42, 0.28, 0.16), Color(0.3, 0.3, 0.32), Color(0.5, 0.35, 0.22)]
const HATS := [Color(0.38, 0.26, 0.16), Color(0.14, 0.12, 0.11), Color(0.62, 0.52, 0.38), Color(0.3, 0.2, 0.15)]
const PANTS := [Color(0.22, 0.28, 0.42), Color(0.36, 0.3, 0.25), Color(0.25, 0.22, 0.2), Color(0.42, 0.36, 0.28)]
const SKINS := [Color(0.88, 0.66, 0.52), Color(0.72, 0.5, 0.36), Color(0.52, 0.35, 0.24)]
const BANDANAS := [Color(0.75, 0.12, 0.1), Color(0.15, 0.22, 0.48), Color(0.1, 0.1, 0.1), null]
const HAIRS := [Color(0.2, 0.13, 0.08), Color(0.08, 0.07, 0.06), Color(0.55, 0.5, 0.45), Color(0.5, 0.3, 0.12)]
const LEATHER := Color(0.32, 0.19, 0.1)
const EWOOD := Color(0.45, 0.26, 0.12)
const ESTEEL := Color(0.2, 0.2, 0.22)
const EBRASS := Color(0.8, 0.6, 0.28)
const EGUNS := {
	"revolver": {"muzzle": -0.79, "two": false, "boxes": [
		[0, -0.53, 0.035, 0.035, 0.05, 0.09, EWOOD], [0, -0.565, -0.025, 0.04, 0.07, 0.06, ESTEEL],
		[0, -0.6, -0.03, 0.055, 0.06, 0.065, ESTEEL], [0, -0.7, -0.035, 0.03, 0.17, 0.035, ESTEEL]]},
	"rifle": {"muzzle": -1.14, "two": true, "boxes": [
		[0, -0.36, 0.05, 0.045, 0.22, 0.08, EWOOD], [0, -0.55, -0.01, 0.045, 0.17, 0.065, EBRASS],
		[0, -0.53, 0.05, 0.012, 0.1, 0.04, ESTEEL], [0, -0.88, -0.02, 0.03, 0.52, 0.03, ESTEEL],
		[0, -0.82, 0.012, 0.024, 0.4, 0.024, ESTEEL], [0, -0.72, 0.0, 0.045, 0.16, 0.05, EWOOD]]},
	"shotgun": {"muzzle": -1.03, "two": true, "boxes": [
		[0, -0.38, 0.04, 0.05, 0.2, 0.08, EWOOD], [0, -0.55, -0.01, 0.07, 0.13, 0.07, ESTEEL],
		[-0.017, -0.82, -0.02, 0.032, 0.42, 0.032, ESTEEL], [0.017, -0.82, -0.02, 0.032, 0.42, 0.032, ESTEEL],
		[0, -0.72, 0.012, 0.06, 0.14, 0.04, EWOOD]]},
}
static var variants := {}     # type -> Array of mesh sets (4 random outfits per type)
static var glint_gold: StandardMaterial3D
static var glint_cyan: StandardMaterial3D

var type := "gunslinger"
var T: Dictionary
var s := 1.0
var hp := 35.0
var sec := 0
var roof := false             # rooftop riflemen hold their spot
var dead := false
var rag: Ragdoll
var meshes: Dictionary
var head_mi: MeshInstance3D
var head_dmg := 0.0     # damage taken to the head (counted up to the hp that was left)
var all_dmg := 0.0      # all damage taken, same counting: a kill with > 40% to the head bursts the head
var splat_t := 0        # last wall stain (ms) and how many in this burst: a shotgun blast makes a few, not nine
var splat_n := 0
var vis: Node3D
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var muzzle: Node3D
var glint: Node3D
var mis: Array[MeshInstance3D] = []
var yaw := PI
var arm_a := 0.0
var recoil := 0.0
var walk := 0.0
var aim_t := 0.0
var pop_t := 0.0
var cd := 2.0
var los := false
var los_t := 0.0
var strafe := 1.0
var strafe_t := 0.0
var wander_t := 0.0
var wander_a := 0.0
# spreading out: each outlaw comes at you from its own side and keeps its own distance, and steps
# away from others that get too close, so they do not bunch up
var flank := 0.0               # angle (rad) its approach curves off the straight line to you
var keep := 0.5                # where in its range (0 near .. 1 far) it likes to stand
var sep := Vector3.ZERO
var sep_t := 0.0
const SEP_R := 3.0             # personal space, metres
# fire: oil soaked up from the Kindling Coach, and burning. A burning outlaw panics: drops its aim,
# runs about wailing and flailing its arms, spreads the fire to oil it runs through, then dies.
var oil := 0.0
var burn_t := 0.0               # seconds of burning left (0 = not on fire)
var burn_dps := 0.0
var burn_anim := 0.0
var burn_tick := 0.0
var wail_t := 0.0
var grunt_cd := 0.0   # a shotgun hit is many pellets: one grunt, not one per pellet
var flames: CPUParticles3D
var block_t := 0.0
var jumps := 0
var free_t := 0.0
var flash := 0.0
var flashing := false
var blast := 0.0
var blast_dir := Vector3.ZERO


func setup(type_: String, sec_: int, roof_: bool) -> void:
	type = type_
	sec = sec_
	roof = roof_


func _ready() -> void:
	flank = randf_range(0.35, 0.9) * (-1.0 if randf() < 0.5 else 1.0)
	keep = randf()
	sep_t = randf() * 0.2
	T = TYPES[type]
	s = T.s
	hp = T.hp
	add_to_group("cowboys")
	collision_layer = G.L_ENEMY
	collision_mask = G.L_WORLD | G.L_ENEMY | G.L_PROP | G.L_PLAYER
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3 * s
	cap.height = 1.85 * s
	cs.shape = cap
	cs.position.y = 0.925 * s
	add_child(cs)
	floor_snap_length = 0.2
	meshes = _variant()
	vis = Node3D.new()
	vis.scale = Vector3.ONE * s
	add_child(vis)
	_mi(vis, meshes.body, Vector3.ZERO)
	head_mi = _mi(vis, meshes.head, Vector3.ZERO)
	_mi(vis, meshes.hat, Vector3(0, 1.695, 0))
	leg_l = _limb(Vector3(-0.1, 0.84, 0), meshes.leg)
	leg_r = _limb(Vector3(0.1, 0.84, 0), meshes.leg)
	arm_l = _limb(Vector3(-0.26, 1.32, 0), meshes.arm_l)
	arm_r = _limb(Vector3(0.26, 1.32, 0), meshes.arm_r)
	muzzle = Node3D.new()
	muzzle.position = Vector3(0, EGUNS[T.gun].muzzle, -0.03)
	arm_r.add_child(muzzle)
	glint = _make_glint()
	cd = randf_range(1.2, 2.6)
	rotation.y = yaw


func _mi(parent: Node3D, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = G.mat
	m.position = pos
	m.layers = 2            # blood stains (decals, layer 1 only) do not land on outlaws
	parent.add_child(m)
	mis.append(m)
	return m


func _limb(pivot: Vector3, mesh: Mesh) -> Node3D:
	var n := Node3D.new()
	n.position = pivot
	vis.add_child(n)
	_mi(n, mesh, Vector3.ZERO)
	return n


func _variant() -> Dictionary:
	if not variants.has(type):
		var list := []
		for k in 4:
			list.append(_build_meshes())
		variants[type] = list
	return variants[type].pick_random()


func _build_meshes() -> Dictionary:
	var shirt: Color = SHIRTS.pick_random()
	var vest: Color = VESTS.pick_random()
	var hat: Color = HATS.pick_random()
	var pants: Color = PANTS.pick_random()
	var skin: Color = SKINS.pick_random()
	var band = BANDANAS.pick_random()
	var hair: Color = HAIRS.pick_random()
	var coat := Boxes.jit(Color(0.45, 0.34, 0.23), 0.12)
	var sleeve := coat if T.get("coat", false) else shirt
	var eye := Color(0.08, 0.06, 0.05)
	var body := [
		[0, 0.87, 0, 0.4, 0.07, 0.22, LEATHER], [0, 0.87, -0.115, 0.08, 0.055, 0.015, EBRASS],
		[-0.22, 0.74, 0.0, 0.07, 0.22, 0.11, LEATHER], [0.22, 0.8, 0.0, 0.04, 0.06, 0.13, LEATHER],
		[0, 1.12, 0, 0.4, 0.46, 0.22, shirt],
		[-0.115, 1.12, -0.116, 0.14, 0.44, 0.015, vest], [0.115, 1.12, -0.116, 0.14, 0.44, 0.015, vest], [0, 1.12, 0.116, 0.4, 0.44, 0.015, vest],
		[0, 1.37, 0, 0.1, 0.06, 0.1, skin], [0, 1.5, 0, 0.24, 0.25, 0.23, skin],
		[0, 1.5, 0.1, 0.25, 0.22, 0.04, hair], [-0.12, 1.5, 0.03, 0.01, 0.16, 0.14, hair], [0.12, 1.5, 0.03, 0.01, 0.16, 0.14, hair],
		[-0.055, 1.535, -0.117, 0.036, 0.026, 0.006, eye], [0.055, 1.535, -0.117, 0.036, 0.026, 0.006, eye],
		[-0.055, 1.567, -0.117, 0.05, 0.012, 0.006, hair], [0.055, 1.567, -0.117, 0.05, 0.012, 0.006, hair],
		[0, 1.5, -0.12, 0.035, 0.05, 0.02, Boxes.dark(skin, 0.92)],
	]
	if band != null:
		body.append_array([[0, 1.435, -0.119, 0.248, 0.11, 0.012, band], [0, 1.4, -0.124, 0.1, 0.06, 0.008, band]])
	else:
		body.append_array([[0, 1.455, -0.118, 0.11, 0.022, 0.01, hair], [0, 1.365, -0.04, 0.14, 0.05, 0.1, Color(0.75, 0.12, 0.1)]])
	if T.get("coat", false):
		body.append_array([[0, 0.95, 0.125, 0.44, 0.88, 0.03, coat], [-0.215, 0.95, 0, 0.03, 0.88, 0.25, coat], [0.215, 0.95, 0, 0.03, 0.88, 0.25, coat],
			[-0.15, 0.98, -0.125, 0.12, 0.8, 0.02, coat], [0.15, 0.98, -0.125, 0.12, 0.8, 0.02, coat]])
	if T.get("belly", false):
		body.append_array([[0, 1.02, -0.13, 0.36, 0.3, 0.06, shirt], [0, 1.12, -0.14, 0.06, 0.62, 0.02, LEATHER, 0, 0, 0, 0.75]])
	var hat_l := [[0, -0.05, 0, 0.46, 0.025, 0.42, hat], [0, 0.035, 0, 0.25, 0.15, 0.24, hat], [0, -0.025, 0, 0.256, 0.03, 0.246, Boxes.dark(hat, 0.45)],
		[0, 0.112, 0, 0.08, 0.012, 0.245, Boxes.dark(hat, 0.8)], [-0.22, -0.035, 0, 0.03, 0.03, 0.42, hat], [0.22, -0.035, 0, 0.03, 0.03, 0.42, hat]]
	var leg := [[0, -0.4, 0, 0.14, 0.66, 0.16, pants], [0, -0.77, -0.02, 0.145, 0.14, 0.22, LEATHER], [0, -0.66, 0, 0.15, 0.08, 0.17, LEATHER],
		[0, -0.8, 0.1, 0.02, 0.04, 0.04, ESTEEL]]
	var arm := [[0, -0.22, 0, 0.12, 0.46, 0.13, sleeve], [0, -0.5, 0, 0.1, 0.1, 0.1, skin]]
	var arm_gun := arm.duplicate()
	arm_gun.append_array(EGUNS[T.gun].boxes)
	var head := []           # everything above the neck, a separate mesh so it can burst
	var torso := []
	for b in body:
		(head if float(b[1]) >= 1.39 else torso).append(b)
	return {"body": Boxes.mesh(torso), "head": Boxes.mesh(head), "hat": Boxes.mesh(hat_l), "leg": Boxes.mesh(leg), "arm_l": Boxes.mesh(arm), "arm_r": Boxes.mesh(arm_gun)}


func _make_glint() -> Node3D:
	if glint_gold == null:
		glint_gold = Fx.glow_mat(Color(2.0, 1.7, 1.1), false, true)
		glint_cyan = Fx.glow_mat(Color(1.2, 2.0, 2.4), false, true)
	var g := Node3D.new()
	g.top_level = true
	g.visible = false
	add_child(g)
	for sz in [Vector2(6, 0.12), Vector2(0.12, 4), Vector2(0.9, 0.9)]:
		var m := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = sz
		m.mesh = q
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.material_override = glint_gold
		g.add_child(m)
	return g


func center() -> Vector3:
	if rag:
		return rag.torso.global_position
	return global_position + Vector3.UP * 1.1 * s


func is_head(pos: Vector3) -> bool:
	return rag == null and pos.y - global_position.y > 1.38 * s


# ---------------------------------------------------------------- damage

func hit(dmg: float, dir: Vector3, pos: Vector3, force: float) -> void:
	var head := is_head(pos)
	hurt(dmg * (1.8 if head else 1.0), dir, force, head, pos)


## at: where it hit (blood sprays from there); blasts leave it out and bleed from the chest.
func hurt(dmg: float, dir: Vector3, knock: float, head := false, at := Vector3.INF) -> void:
	if dead:
		return
	var eff := minf(dmg, maxf(hp, 0.0))
	all_dmg += eff
	if head:
		head_dmg += eff
	bleed(center() if at == Vector3.INF else at, dir, dmg)
	hp -= dmg
	flash = 0.1
	blast += dmg
	blast_dir = dir
	if knock > 0.0:
		if rag:
			rag.push(dir * knock)
		else:
			velocity += Vector3(dir.x, 0, dir.z) * knock
			velocity.y += knock * 0.3
	Sfx.play("hit", 0.6, 0.05)
	if hp > 0.0 and burn_t <= 0.0 and grunt_cd <= 0.0:
		grunt_cd = randf_range(0.45, 0.9)
		if randf() < 0.75:
			Sfx.voice("grunt", _vol() * 0.5, _voice())
	if hp <= 0.0:
		die(dir * (knock * 1.5 + 2.0) + Vector3.UP * 1.5)
		G.hud.hitmark(true)
	else:
		G.hud.hitmark(false)


func parry_hit(imp: Vector3) -> void:
	flash = 0.2
	all_dmg += minf(160.0, maxf(hp, 0.0))
	bleed(center(), imp, 40.0)
	hp -= 160.0
	if hp <= 0.0:
		die(imp, true)
		G.hud.hitmark(true)
	else:
		ragdoll(imp)


func die(imp: Vector3, parried := false) -> void:
	if dead:
		return
	dead = true
	G.kills += 1
	G.bounty += int(T.bounty) * (2 if parried else 1)
	Sfx.play("kill")
	# a death scream, unless the head went (no voice left) or it already screamed itself out burning
	if burn_t <= 0.0 and burn_anim <= 0.0 and not (all_dmg > 0.0 and head_dmg / all_dmg > 0.4):
		Sfx.voice("death", _vol() * 0.6, _voice())
	G.shake(0.1)
	remove_from_group("cowboys")
	if rag == null:
		_make_rag(imp)
	else:
		rag.push(imp)
	if all_dmg > 0.0 and head_dmg / all_dmg > 0.4:
		rag.burst_head(imp)
	rag.make_corpse()
	queue_free()


## Sets it on fire (standing in flames, touched by a burning match while oily, or by another burning
## outlaw). It burns for a few seconds and then dies: the burning takes exactly what hp it has left.
func ignite() -> void:
	if dead or burn_t > 0.0:
		return
	burn_t = randf_range(2.8, 3.8) + minf(oil * 2e5, 1.0)
	burn_dps = maxf(hp, 1.0) / burn_t
	burn_anim = 0.0
	wail_t = 0.0
	Sfx.play("ignite", _vol())
	flames = _flame_fx(Vector3(0.22, 0.75, 0.14) * s)
	add_child(flames)
	flames.position = Vector3.UP * 0.95 * s
	flames.emitting = true


## A lit match touched it: an oily outlaw goes up; a dry one just gets a small burn.
func touch_flame() -> void:
	if oil > 0.0:
		ignite()
	elif burn_t <= 0.0:
		hp -= 2.0
		all_dmg += 2.0
		flash = 0.1
		if hp <= 0.0:
			die(Vector3.UP)


func _burn(delta: float) -> void:
	burn_t -= delta
	var dmg := minf(burn_dps * delta, maxf(hp, 0.0))
	hp -= burn_dps * delta
	all_dmg += dmg
	wail_t -= delta
	if wail_t <= 0.0:
		# a scream or a sobbing moan, then often a ragged gasp for breath before the next
		var len := Sfx.voice("burn" if randf() < 0.6 else "moan", _vol() * 0.5, _voice())
		wail_t = maxf(len, 0.8) + randf_range(0.05, 0.35)
		if len > 0.0 and randf() < 0.5:
			get_tree().create_timer(len + 0.03).timeout.connect(func() -> void:
				if is_instance_valid(self) and burn_t > 0.0:
					Sfx.voice("gasp", _vol() * 0.45, _voice()))
			wail_t += 0.45
	burn_tick -= delta
	if burn_tick <= 0.0:
		burn_tick = 0.2
		Fire.sim().ignite_at(global_position + Vector3.UP * 0.1, 0.5)   # oil it runs through goes up
		for c in G.cowboys():
			if c != self and c.burn_t <= 0.0 and c.global_position.distance_to(global_position) < 0.9:
				c.ignite()
	if hp <= 0.0 or burn_t <= 0.0:
		burn_t = 0.0
		var corpse_fx := flames
		flames = null
		die(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 1.5 + Vector3.UP * 0.5)
		# the body keeps burning a while where it fell
		if rag and is_instance_valid(rag.torso) and corpse_fx:
			corpse_fx.reparent(rag.torso, false)
			corpse_fx.position = Vector3.ZERO
			corpse_fx.emission_box_extents = Vector3(0.3, 0.2, 0.6) * s
			rag.get_tree().create_timer(3.5, false).timeout.connect(func():
				if is_instance_valid(corpse_fx):
					corpse_fx.emitting = false
					corpse_fx.get_tree().create_timer(1.0, false).timeout.connect(corpse_fx.queue_free))
		elif corpse_fx:
			corpse_fx.queue_free()


func _flame_fx(box: Vector3) -> CPUParticles3D:
	var fs := Fire.sim()
	var p := CPUParticles3D.new()
	p.amount = 22
	p.lifetime = 0.6
	p.lifetime_randomness = 0.4
	p.local_coords = false
	p.mesh = Fx.sized_quad(0.32 * s)
	p.material_override = fs.flame_mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.direction = Vector3.UP
	p.spread = 15.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, 2.0, 0)
	p.color_ramp = fs.flame_ramp
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.6, 0.25)
	l.light_energy = 1.4
	l.omni_range = 4.0
	p.add_child(l)
	return p


## Blood out of the wound: a spray out the far side along the shot, a little back out of the entry,
## and a stain on whatever wall, crate or ground is behind (and sometimes under) the outlaw.
func bleed(at: Vector3, dir: Vector3, dmg: float) -> void:
	var d := dir.normalized() if dir.length() > 0.01 else Vector3.UP
	var n := clampi(int(dmg * 0.7), 4, 16)
	Fx.blood(at + d * 0.12, d + Vector3.UP * 0.15, n, 5.0, 28.0, 0.8)
	Fx.blood(at, -d + Vector3.UP * 0.4, n / 3 + 1, 2.0, 50.0, 0.0)
	var now := Time.get_ticks_msec()
	if now - splat_t > 80:
		splat_t = now
		splat_n = 0
	if splat_n < 3:
		splat_n += 1
		var jit := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.8), randf_range(-1, 1)) * 0.18
		Fx.splat_ray(at + d * 0.25, d + jit, 4.0, clampf(0.6 + dmg * 0.03, 0.6, 1.3))
		if randf() < 0.4:
			Fx.splat_ray(at, Vector3.DOWN + d * 0.6, 3.0, randf_range(0.4, 0.7))


func ragdoll(imp: Vector3) -> void:
	if dead:
		return
	if rag:
		rag.push(imp)
		rag.t = minf(rag.t, 0.3)
		return
	_make_rag(imp)


func _make_rag(imp: Vector3) -> void:
	rag = Ragdoll.new()
	G.main.add_child(rag)
	rag.setup(self, imp)
	vis.visible = false
	glint.visible = false
	collision_layer = 0
	collision_mask = 0
	aim_t = 0.0


func stand_up(pos: Vector3) -> void:
	var h := G.ray(pos + Vector3.UP, pos + Vector3.DOWN * 4.0, G.L_WORLD | G.L_PROP)
	global_position = Vector3(pos.x, h.position.y if h else 0.0, pos.z)
	rag = null
	vis.visible = true
	collision_layer = G.L_ENEMY
	collision_mask = G.L_WORLD | G.L_ENEMY | G.L_PROP | G.L_PLAYER
	velocity = Vector3.ZERO
	cd = randf_range(0.8, 1.6)
	arm_a = 0.0
	G.dust.push(global_position, 1.2, 1.5, 1.0)


## Shockwave hit: thrown into the air (still standing, not ragdolled).
func launch(v: Vector3) -> void:
	if rag:
		rag.push(v)
		return
	velocity = v
	aim_t = 0.0


# ---------------------------------------------------------------- AI

func _aim_slots() -> int:
	var aiming := 0
	for c in G.cowboys():
		if c.aim_t > 0.0:
			aiming += 1
	return 1 + int((G.main.section + 1) / 2.0) - aiming


## Voice pitch: bigger outlaws sound deeper, and each one a little different.
func _voice() -> float:
	return clampf(1.0 / s, 0.92, 1.08) * (0.96 + 0.08 * keep)   # small range: more shifts the mouth too


func _vol() -> float:
	return clampf(1.0 - global_position.distance_to(G.player.global_position) / 35.0, 0.3, 1.0)


## Push away from nearby outlaws: stronger the closer they are.
func _separation() -> Vector3:
	var push := Vector3.ZERO
	for c in G.cowboys():
		if c == self or c.rag:
			continue
		var d: Vector3 = global_position - c.global_position
		d.y = 0.0
		var l := d.length()
		if l < SEP_R:
			if l < 0.05:
				d = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
				l = 0.05
			push += d / l * (1.0 - l / SEP_R)
	return push * 2.5


func _physics_process(delta: float) -> void:
	if dead:
		return
	grunt_cd -= delta
	if burn_t > 0.0:
		_burn(delta)
		if dead:
			return
	if rag:
		global_position = rag.torso.global_position - Vector3.UP * 1.0 * s
		return
	var to := G.player.global_position - global_position
	var dist := Vector2(to.x, to.z).length() + 0.001
	yaw = lerp_angle(yaw, atan2(-to.x, -to.z), minf(1.0, delta * 7.0))
	rotation.y = yaw
	wander_t -= delta
	strafe_t -= delta
	los_t -= delta
	pop_t -= delta
	if los_t <= 0.0:
		los = _has_los()
		los_t = 0.25
	if strafe_t <= 0.0:
		strafe = -1.0 if randf() < 0.5 else 1.0
		strafe_t = randf_range(1.0, 2.5)
	var rng: Vector2 = T.range
	var move := Vector3.ZERO
	if aim_t > 0.0:
		aim_t -= delta
		if aim_t <= 0.0:
			aim_t = 0.0
			shoot()
			var cdr: Vector2 = T.cd
			cd = randf_range(cdr.x, cdr.y) * maxf(0.6, 1.0 - G.main.section * 0.06)
	else:
		cd -= delta
		if cd <= 0.0 and burn_t <= 0.0 and los and dist < rng.y + 6.0 and is_on_floor() and G.state == "play" and _aim_slots() > 0:
			aim_t = G.AIM
			pop_t = 0.14
			Sfx.play("cock", _vol())
		if not roof:
			var u := Vector3(to.x, 0, to.z) / dist
			var want := lerpf(rng.x + 1.0, rng.y - 1.0, keep)
			if wander_t > 0.0:
				move = Vector3(cos(wander_a), 0, sin(wander_a))
			elif not los or dist > rng.y:
				# come in on a curve from its own side (straight on once close, so it still gets there)
				move = u.rotated(Vector3.UP, flank * clampf((dist - want) / 8.0, 0.0, 1.0))
			elif dist < rng.x:
				move = -u
			elif absf(dist - want) > 1.5:
				move = u * signf(dist - want) * 0.7 + Vector3(-u.z, 0, u.x) * strafe * 0.5
			else:
				move = Vector3(-u.z, 0, u.x) * strafe
			sep_t -= delta
			if sep_t <= 0.0:
				sep_t = 0.2
				sep = _separation()
			if sep != Vector3.ZERO:
				move += sep
				if move.length() > 1.0:
					move = move.normalized()
	if burn_t > 0.0:   # panic: run wildly about, turning every so often
		aim_t = 0.0
		if wander_t <= 0.0:
			wander_t = randf_range(0.35, 0.8)
			wander_a = randf() * TAU
		move = Vector3(cos(wander_a), 0, sin(wander_a))
		yaw = lerp_angle(yaw, atan2(-move.x, -move.z), minf(1.0, delta * 10.0))
		rotation.y = yaw
	var sp: float = 0.0 if aim_t > 0.0 else T.speed * (1.35 if burn_t > 0.0 else 1.0)
	if is_on_floor():
		var a := minf(1.0, delta * 8.0)
		velocity.x = lerpf(velocity.x, move.x * sp, a)
		velocity.z = lerpf(velocity.z, move.z * sp, a)
	velocity.y -= 22.0 * delta
	var was_floor := is_on_floor()
	var vy := velocity.y
	move_and_slide()
	if is_on_floor() and not was_floor and vy < -6.0:
		G.dust.push(global_position, 1.2, 1.5, 1.0)
	if is_on_wall() and is_on_floor() and aim_t <= 0.0 and move != Vector3.ZERO:
		block_t += delta
		free_t = 0.0
		if block_t > 0.25:
			velocity.y = 7.6
			block_t = 0.0
			jumps += 1
			if jumps >= 2:
				wander_t = 1.2
				wander_a = randf() * TAU
				jumps = 0
				strafe = -strafe
	else:
		block_t = 0.0
		free_t += delta
		if free_t > 1.5:
			jumps = 0
	var hs := Vector2(velocity.x, velocity.z).length()
	walk += hs * delta * 3.4
	if is_on_floor() and hs > 1.0 and randf() < delta * 6.0:
		Fx.burst(global_position + Vector3.UP * 0.05, 2, Color(0.9, 0.75, 0.55, 0.35), 0.5, 0.6, 0.15, {"grow": true})
	var aim_pitch := atan2((G.player.global_position.y + 1.3) - (global_position.y + 1.32 * s), dist)
	var target := PI / 2 + aim_pitch if aim_t > 0.0 else (0.5 if cd < 0.6 else 0.0)
	arm_a += (target - arm_a) * minf(1.0, delta * 14.0)


func _has_los() -> bool:
	var from := global_position + Vector3.UP * 1.5 * s
	var to := G.player.global_position + Vector3.UP * Player.EYE
	return G.ray(from, to, G.L_WORLD).is_empty()


func shoot() -> void:
	var mz := muzzle.global_position
	var tgt := G.player.global_position + Vector3.UP * 1.3
	var dist := mz.distance_to(tgt)
	var d := (tgt - mz) / dist
	recoil = 1.0
	Sfx.play("eshot", _vol())
	Fx.flash(mz, Color(1, 0.75, 0.4), 1.8, 5.0, 0.05)
	Fx.burst(mz, 3, Color(1.2, 0.75, 0.3), 2.0, 0.08, 0.1, {"add": true, "dir": d, "spread": 20.0})
	Fx.burst(mz, 3, Color(0.82, 0.8, 0.76, 0.22), 0.8, 1.0, 0.13, {"grow": true, "dir": d, "spread": 30.0})   # powder smoke
	var ex: Array[RID] = [get_rid()]
	var hit_ := G.shot_ray(mz, tgt - d * 0.4, G.L_WORLD | G.L_PROP, ex)
	if hit_:
		_shot_trail(mz, hit_.position)
		Fx.sparks(hit_.position, hit_.normal, 4)
		if hit_.collider.has_method("hit"):
			hit_.collider.hit(12.0, d, hit_.position, 0.5)
		return
	if G.player.parry_t > 0.0:
		G.player.parried(self, mz)
		return
	var hspeed := Vector2(G.player.velocity.x, G.player.velocity.z).length()
	var chance: float = T.acc - dist * 0.012 - (0.2 if hspeed > 3.0 else 0.0) - (0.0 if G.player.is_on_floor() else 0.15)
	if randf() < chance:
		_shot_trail(mz, tgt - d * 0.6)
		G.player.hurt(T.dmg, global_position)
	else:
		var side := G.player.global_transform.basis.x * randf_range(0.5, 1.1) * (1.0 if randf() < 0.5 else -1.0)
		var md := (tgt + side + Vector3.UP * randf_range(-0.3, 0.5) - mz).normalized()
		var h2 := G.shot_ray(mz, mz + md * 60.0, G.L_WORLD | G.L_PROP, ex)
		var end: Vector3 = h2.position if h2 else mz + md * 60.0
		_shot_trail(mz, end)
		if h2:
			Fx.sparks(end, h2.normal, 4)
		Sfx.play("ricochet", 1.0, 0.05)


# ---------------------------------------------------------------- visuals

func _process(delta: float) -> void:
	if dead or rag:
		return
	flash -= delta
	recoil *= exp(-delta * 7.0)
	if blast >= 40.0 and hp > 0.0:   # one big shotgun blast knocks them flat
		ragdoll(Vector3(blast_dir.x, 0, blast_dir.z).normalized() * 7.0 + Vector3.UP * 3.5)
		blast = 0.0
		return
	blast = 0.0
	if burn_t > 0.0:   # charring as it burns
		var ch := clampf(burn_anim / 3.0, 0.0, 0.8)
		for m in mis:
			m.set_instance_shader_parameter("tint", Color(0.04, 0.03, 0.025, ch))
	elif (flash > 0.0) != flashing:
		flashing = flash > 0.0
		for m in mis:
			m.set_instance_shader_parameter("tint", Color(1, 1, 1, 0.7) if flashing else Color(0, 0, 0, 0))
	var hs := minf(1.0, Vector2(velocity.x, velocity.z).length() / 1.5)
	var sw := sin(walk) * 0.55 * hs
	leg_l.rotation.x = sw
	leg_r.rotation.x = -sw
	if burn_t > 0.0:   # flailing: both arms thrown up and whirling, out of step with each other
		burn_anim += delta
		var b := burn_anim
		arm_l.rotation = Vector3(2.2 + sin(b * 17.0) * 1.1, sin(b * 9.0) * 0.5, -0.5 + sin(b * 13.0) * 0.7)
		arm_r.rotation = Vector3(2.0 + sin(b * 15.0 + 1.7) * 1.2, sin(b * 11.0 + 0.6) * 0.5, 0.5 + sin(b * 12.0 + 2.2) * 0.7)
		vis.rotation.z = sin(b * 7.0) * 0.12
		glint.visible = false
		return
	var two: bool = EGUNS[T.gun].two and aim_t > 0.0
	var aim_k := clampf((arm_a - 0.5) / 1.1, 0.0, 1.0)
	arm_l.rotation = Vector3(arm_a * 0.92 if two else -sw * 0.7, -0.45 * aim_k if two else 0.0, 0)
	arm_r.rotation.x = arm_a + recoil * 0.45 + (sw * 0.6 if arm_a < 0.3 else 0.0)
	glint.visible = aim_t > 0.0
	if glint.visible:
		var k := 1.0 - aim_t / G.AIM
		var pop := maxf(0.0, pop_t / 0.14)
		var cam_pos := G.player.cam.global_position
		var size := (0.1 + 0.5 * pop + 0.16 * k) * maxf(1.0, muzzle.global_position.distance_to(cam_pos) / 10.0)
		glint.global_position = muzzle.global_position
		glint.scale = Vector3.ONE * size
		var m := glint_cyan if aim_t < Player.PARRY_WIN else glint_gold
		for q in glint.get_children():
			q.material_override = m


## Where a bullet went: a faint dust trail plus a split-second thin streak.
func _shot_trail(a: Vector3, b: Vector3) -> void:
	Fx.air_trail(a, b, 0.7)
	Fx.tracer(a, b, 0.006, Color(1.1, 0.95, 0.75, 0.6), 0.04)
