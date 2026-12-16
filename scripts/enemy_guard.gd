extends Cowboy
## Armoured bank guard (feat_bank.gd). Fights like a brute with a shotgun, in a navy uniform with brass
## buttons, and wears steel armour: a helmet, a breastplate, shoulder plates (pauldrons) and thigh plates.
##
## Body parts come from where a shot lands on the guard (in its own unscaled body space): head (above the
## neck), legs (below the belt), arms (out past the shoulders), chest (the rest). A part with its plate on
## takes no damage: the shot sparks and clangs off and wears the plate down (ARMOUR hp, the shot's damage).
## When a plate's hp is gone it is knocked off: a RigidBody thrown along the shot that bounces and lands
## (group "armour_plates", meta "piece"). After that the part takes damage like any outlaw's (ZONE_MUL).
## Blasts, burning and kicks (hurt() directly) go round the armour. Plates still on stay on the ragdoll;
## the helmet comes off when it dies.

const STATS := {"s": 1.08, "hp": 60.0, "speed": 2.2, "range": Vector2(3.5, 9.0), "cd": Vector2(2.0, 3.2), "dmg": 16.0,
		"acc": 0.85, "bounty": 140, "gun": "shotgun"}
## piece -> [body part, armour hp, limb it rides on, centre in that limb's space]
const PIECES := {
	"helmet": ["head", 30.0, "vis", Vector3(0, 1.6, 0)],
	"breastplate": ["chest", 50.0, "vis", Vector3(0, 1.12, 0)],
	"pauldron_l": ["arm_l", 24.0, "arm_l", Vector3(0, -0.02, 0)],
	"pauldron_r": ["arm_r", 24.0, "arm_r", Vector3(0, -0.02, 0)],
	"cuisse_l": ["leg_l", 24.0, "leg_l", Vector3(0, -0.22, 0)],
	"cuisse_r": ["leg_r", 24.0, "leg_r", Vector3(0, -0.22, 0)],
}
const ZONE_MUL := {"head": 1.8, "chest": 1.0, "arm_l": 0.7, "arm_r": 0.7, "leg_l": 0.75, "leg_r": 0.75}
const PLATE := Color(0.6, 0.62, 0.65)
const PLATE_DK := Color(0.4, 0.42, 0.45)
const NAVY := Color(0.15, 0.19, 0.3)
const CLANG := [["n", 0.025, 3200, "bp", 0.8, 4], ["t", 0.55, 1180, 1150, "triangle", 0.16], ["t", 0.5, 1730, 1700, "sine", 0.12],
		["t", 0.4, 2610, 2580, "sine", 0.09], ["t", 0.3, 590, 570, "sine", 0.1]]
const CLUNK := [["n", 0.04, 1500, "bp", 0.9, 2], ["t", 0.35, 640, 600, "triangle", 0.18], ["t", 0.3, 1010, 980, "sine", 0.1],
		["t", 0.25, 1560, 1530, "sine", 0.06], ["n", 0.12, 400, "lp", 0.4]]

static var piece_meshes := {}
var armour := {}          # body part -> {"name", "mi": MeshInstance3D, "hp"}
var cap_mi: MeshInstance3D


func setup(type_: String, sec_: int, _roof: bool) -> void:
	super.setup(type_, sec_, false)   # (the bank's markers say roof only to stay off the map-cell check)


func _ready() -> void:
	EXTRA_TYPES["guard"] = STATS
	if not Sfx.streams.has("clang"):   # metal sounds of our own, rendered once with Sfx's synth
		Sfx.streams["clang"] = Sfx._render(CLANG)
		Sfx.streams["clunk"] = Sfx._render(CLUNK)
	super._ready()
	for m in vis.get_children():
		if m is MeshInstance3D and (m as MeshInstance3D).mesh == meshes.hat:
			cap_mi = m
	_meshes()
	for pname: String in PIECES:
		var p: Array = PIECES[pname]
		var parent: Node3D = vis if p[2] == "vis" else get(p[2])
		var mi := MeshInstance3D.new()
		mi.mesh = piece_meshes[pname]
		mi.material_override = G.mat
		mi.layers = 2
		mi.position = p[3]
		parent.add_child(mi)
		mis.append(mi)
		armour[p[0]] = {"name": pname, "mi": mi, "hp": float(p[1])}
	_cap()


## The cap shows once the helmet is gone.
func _cap() -> void:
	if cap_mi:
		cap_mi.visible = not armour.has("head")
	if rag and rag.hat_mi:
		rag.hat_mi.visible = not armour.has("head")


## Body part hit at a world point.
func zone_of(pos: Vector3) -> String:
	var lp := vis.global_transform.affine_inverse() * pos
	if lp.y > 1.38:
		return "head"
	if lp.y < 0.86:
		return "leg_l" if lp.x < 0.0 else "leg_r"
	if absf(lp.x) > 0.2:
		return "arm_l" if lp.x < 0.0 else "arm_r"
	return "chest"


func hit(dmg: float, dir: Vector3, pos: Vector3, force: float) -> void:
	if dead or rag:
		super.hit(dmg, dir, pos, force)
		return
	var z := zone_of(pos)
	if armour.has(z):
		_clank(z, dmg, dir, pos)
		return
	hurt(dmg * float(ZONE_MUL[z]), dir, force, z == "head", pos)


## A shot off a plate: sparks and a clang, no damage; it wears the plate and knocks it off when spent.
func _clank(z: String, dmg: float, dir: Vector3, pos: Vector3) -> void:
	var a: Dictionary = armour[z]
	a.hp = float(a.hp) - dmg
	Fx.sparks(pos, (-dir + Vector3.UP * 0.3).normalized(), 7)
	Sfx.play("clang", _vol() * 0.7, 0.05, randf_range(0.9, 1.15))
	if randf() < 0.3:
		Sfx.play("ricochet", _vol() * 0.35, 0.1)
	under_fire = 2.5
	_know(G.player.global_position)
	velocity += Vector3(dir.x, 0, dir.z) * 0.4
	G.hud.hitmark(false)
	if float(a.hp) <= 0.0:
		knock_off(z, dir)


## Knocks the plate on body part z off, thrown along dir; returns the RigidBody (null if none).
func knock_off(z: String, dir: Vector3) -> RigidBody3D:
	if not armour.has(z):
		return null
	var a: Dictionary = armour[z]
	armour.erase(z)
	var mi: MeshInstance3D = a.mi
	mis.erase(mi)
	var xf := mi.global_transform
	var b := RigidBody3D.new()
	b.collision_layer = G.L_DEBRIS
	b.collision_mask = G.L_WORLD | G.L_PROP
	b.mass = 1.5 if z == "chest" else 0.8
	b.continuous_cd = true
	b.angular_damp = 1.5
	b.linear_damp = 0.3
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.35
	pm.friction = 0.7
	b.physics_material_override = pm
	mi.get_parent().remove_child(mi)
	mi.transform = Transform3D(Basis.from_scale(xf.basis.get_scale()), Vector3.ZERO)
	b.add_child(mi)
	var ab := mi.mesh.get_aabb()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = (ab.size * xf.basis.get_scale()).max(Vector3.ONE * 0.04)
	cs.shape = bs
	cs.position = ab.get_center() * xf.basis.get_scale()
	b.add_child(cs)
	b.contact_monitor = true
	b.max_contacts_reported = 2
	b.body_entered.connect(func(_o: Node) -> void:
		var sp := b.linear_velocity.length()
		if sp > 1.2:
			Sfx.play("clunk", clampf(sp / 8.0, 0.15, 0.6), 0.06, randf_range(0.9, 1.2)))
	b.add_to_group("armour_plates")
	b.set_meta("piece", a.name)
	G.main.add_child(b)
	b.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
	var d := Vector3(dir.x, 0, dir.z).normalized() if Vector2(dir.x, dir.z).length() > 0.05 else Vector3.FORWARD
	b.linear_velocity = d * randf_range(3.5, 5.0) + Vector3.UP * randf_range(2.5, 3.5) + velocity * 0.5
	b.angular_velocity = Vector3(randf_range(-10, 10), randf_range(-6, 6), randf_range(-10, 10))
	G.main.get_tree().create_timer(45.0, false).timeout.connect(b.queue_free)
	Fx.sparks(xf.origin, -dir, 14)
	Sfx.play("clunk", _vol() * 0.8, 0.0, 0.85)
	if z == "head":
		_cap()
	return b


func ragdoll(imp: Vector3) -> void:
	super.ragdoll(imp)
	_onto_rag()


func die(imp: Vector3, parried := false) -> void:
	if dead:
		return
	super.die(imp, parried)
	_onto_rag()
	knock_off("head", imp.normalized() if imp.length() > 0.1 else Vector3.UP)
	if rag and rag.hat_mi:
		rag.hat_mi.visible = false   # (the cap goes with the helmet: one flying thing is enough)


func stand_up(pos: Vector3) -> void:
	var r := rag
	super.stand_up(pos)
	if r == null:
		return
	for z: String in armour:
		var p: Array = PIECES[armour[z].name]
		var mi: MeshInstance3D = armour[z].mi
		var parent: Node3D = vis if p[2] == "vis" else get(p[2])
		mi.get_parent().remove_child(mi)
		parent.add_child(mi)
		mi.transform = Transform3D(Basis.IDENTITY, p[3])
	_cap()


## The plates still on ride on the ragdoll's parts (same spaces: torso = body space, limbs = limb space).
func _onto_rag() -> void:
	if rag == null:
		return
	var idx := {"vis": 0, "leg_l": 1, "leg_r": 2, "arm_l": 3, "arm_r": 4}
	for z: String in armour:
		var p: Array = PIECES[armour[z].name]
		var mi: MeshInstance3D = armour[z].mi
		var part: Node3D = rag.parts[idx[p[2]]]
		var host: Node3D = part.get_child(0)
		if mi.get_parent() == host:
			continue
		mi.get_parent().remove_child(mi)
		host.add_child(mi)
		mi.transform = Transform3D(Basis.IDENTITY, p[3])
	_cap()


# ------------------------------------------------------------------------------------- looks

## The uniform: navy coat with brass buttons, grey trousers, black boots, a moustache; a navy cap under the
## helmet (Cowboy's "hat" slot).
func _build_meshes() -> Dictionary:
	var skin: Color = SKINS.pick_random()
	var hair: Color = HAIRS.pick_random()
	var coat := Boxes.jit(NAVY, 0.08)
	var pants := Boxes.jit(Color(0.3, 0.3, 0.32), 0.06)
	var boot := Color(0.1, 0.08, 0.07)
	var eye := Color(0.08, 0.06, 0.05)
	var body := [
		[0, 0.87, 0, 0.4, 0.07, 0.22, LEATHER], [0, 0.87, -0.115, 0.08, 0.055, 0.015, EBRASS],
		[-0.22, 0.74, 0.0, 0.07, 0.22, 0.11, LEATHER], [0.22, 0.8, 0.0, 0.04, 0.06, 0.13, LEATHER],
		[0, 1.12, 0, 0.4, 0.46, 0.22, coat], [0, 1.355, 0, 0.26, 0.04, 0.2, Boxes.dark(coat, 0.7)],
		[0, 1.37, 0, 0.1, 0.06, 0.1, skin], [0, 1.5, 0, 0.24, 0.25, 0.23, skin],
		[0, 1.5, 0.1, 0.25, 0.22, 0.04, hair], [-0.12, 1.5, 0.03, 0.01, 0.16, 0.14, hair], [0.12, 1.5, 0.03, 0.01, 0.16, 0.14, hair],
		[-0.055, 1.535, -0.117, 0.036, 0.026, 0.006, eye], [0.055, 1.535, -0.117, 0.036, 0.026, 0.006, eye],
		[-0.055, 1.567, -0.117, 0.05, 0.012, 0.006, hair], [0.055, 1.567, -0.117, 0.05, 0.012, 0.006, hair],
		[0, 1.5, -0.12, 0.035, 0.05, 0.02, Boxes.dark(skin, 0.92)], [0, 1.455, -0.119, 0.13, 0.025, 0.012, hair],
	]
	for k in 5:
		body.append([0, 0.96 + k * 0.08, -0.114, 0.03, 0.03, 0.008, EBRASS])
	var hat_l := [[0, -0.06, 0, 0.25, 0.09, 0.245, coat], [0, -0.095, 0, 0.255, 0.02, 0.25, EBRASS],
		[0, -0.1, -0.14, 0.2, 0.015, 0.08, boot]]
	var leg := [[0, -0.4, 0, 0.14, 0.66, 0.16, pants], [0.072, -0.4, 0, 0.006, 0.62, 0.03, Color(0.65, 0.15, 0.12)],
		[0, -0.77, -0.02, 0.145, 0.14, 0.22, boot], [0, -0.66, 0, 0.15, 0.08, 0.17, boot]]
	var arm := [[0, -0.22, 0, 0.12, 0.46, 0.13, coat], [0, -0.43, 0, 0.125, 0.04, 0.135, EBRASS], [0, -0.5, 0, 0.1, 0.1, 0.1, skin]]
	var arm_gun := arm.duplicate()
	arm_gun.append_array(EGUNS[T.gun].boxes)
	var head := []
	var torso := []
	for b in body:
		(head if float(b[1]) >= 1.39 else torso).append(b)
	return {"body": Boxes.mesh(torso), "head": Boxes.mesh(head), "hat": Boxes.mesh(hat_l), "leg": Boxes.mesh(leg),
		"arm_l": Boxes.mesh(arm), "arm_r": Boxes.mesh(arm_gun)}


## Plate meshes, each centred on its piece's centre (so the thrown RigidBody spins about it).
static func _meshes() -> void:
	if not piece_meshes.is_empty():
		return
	var M := Boxes.METAL
	piece_meshes["helmet"] = Boxes.mesh([
		[0, 0.035, 0, 0.29, 0.1, 0.28, PLATE, M], [0, 0.1, 0, 0.22, 0.05, 0.21, PLATE, M], [0, -0.012, 0, 0.34, 0.02, 0.33, PLATE_DK, M],
		[0, 0.135, 0, 0.035, 0.05, 0.24, EBRASS, M], [-0.145, -0.06, -0.02, 0.02, 0.13, 0.17, PLATE, M], [0.145, -0.06, -0.02, 0.02, 0.13, 0.17, PLATE, M],
		[0, -0.055, -0.152, 0.03, 0.11, 0.012, PLATE_DK, M], [0, -0.07, 0.145, 0.26, 0.1, 0.02, PLATE, M]])
	piece_meshes["breastplate"] = Boxes.mesh([
		[0, 0.0, -0.137, 0.42, 0.44, 0.03, PLATE, M], [0, 0.0, 0.137, 0.42, 0.44, 0.03, PLATE_DK, M],
		[-0.218, 0, 0, 0.02, 0.38, 0.25, PLATE_DK, M], [0.218, 0, 0, 0.02, 0.38, 0.25, PLATE_DK, M],
		[0, 0.02, -0.156, 0.04, 0.38, 0.01, PLATE, M], [0, 0.235, -0.02, 0.3, 0.05, 0.27, PLATE, M],
		[0, -0.245, -0.125, 0.44, 0.06, 0.06, PLATE_DK, M], [0.1, 0.1, -0.157, 0.07, 0.07, 0.008, EBRASS, M],
		[0.1, 0.1, -0.162, 0.07, 0.07, 0.008, EBRASS, M, 0, 0, PI / 4],
		[-0.17, 0.17, -0.156, 0.025, 0.025, 0.01, EBRASS, M], [0.17, -0.17, -0.156, 0.025, 0.025, 0.01, EBRASS, M],
		[-0.17, -0.17, -0.156, 0.025, 0.025, 0.01, EBRASS, M]])
	var paul := [[0, 0.04, 0, 0.19, 0.05, 0.19, PLATE, M], [0, -0.01, 0, 0.21, 0.06, 0.215, PLATE_DK, M],
		[0, -0.07, 0, 0.19, 0.06, 0.2, PLATE, M], [0, 0.07, -0.06, 0.03, 0.015, 0.03, EBRASS, M]]
	piece_meshes["pauldron_l"] = Boxes.mesh(paul)
	piece_meshes["pauldron_r"] = Boxes.mesh(paul)
	var cuisse := [[0, 0, -0.005, 0.175, 0.3, 0.195, PLATE, M], [0, -0.17, -0.1, 0.12, 0.08, 0.04, PLATE_DK, M],
		[0, 0.1, 0, 0.18, 0.02, 0.2, LEATHER, 0], [0, 0.1, -0.102, 0.03, 0.03, 0.01, EBRASS, M]]
	piece_meshes["cuisse_l"] = Boxes.mesh(cuisse)
	piece_meshes["cuisse_r"] = Boxes.mesh(cuisse)
