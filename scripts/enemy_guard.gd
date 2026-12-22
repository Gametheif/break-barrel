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

const STATS := {"s": 1.08, "hp": 120.0, "speed": 2.2, "range": Vector2(3.5, 9.0), "cd": Vector2(2.0, 3.2), "dmg": 16.0,
		"acc": 0.85, "bounty": 140, "gun": "shotgun"}
## piece -> [body part, armour hp, bone it rides on, centre in the space of that bone's mesh (Skel.mesh_at)]
const PIECES := {
	"helmet": ["head", 30.0, "head", Vector3(0, 1.6, 0)],
	"breastplate": ["chest", 50.0, "chest", Vector3(0, 1.12, 0)],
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
	cap_mi = hat_mi
	_meshes()
	for pname: String in PIECES:
		var p: Array = PIECES[pname]
		var parent: Node3D = bones[p[2]]
		var mi := MeshInstance3D.new()
		mi.mesh = piece_meshes[pname]
		mi.material_override = G.mat
		mi.layers = 2
		mi.position = (p[3] as Vector3) + Skel.mesh_at(p[2])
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
	body.struck(minf(dmg, 5.0), dir, pos)   # it jolts under the plate, unhurt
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
		var parent: Node3D = bones[p[2]]
		mi.get_parent().remove_child(mi)
		parent.add_child(mi)
		mi.transform = Transform3D(Basis.IDENTITY, (p[3] as Vector3) + Skel.mesh_at(p[2]))
	_cap()


## The plates still on ride on the ragdoll's parts (each part's mesh keeps its own space, see Skel.mesh_at).
func _onto_rag() -> void:
	if rag == null:
		return
	for z: String in armour:
		var p: Array = PIECES[armour[z].name]
		var mi: MeshInstance3D = armour[z].mi
		var part: Node3D = rag.part[p[2]]
		var host: Node3D = part.get_child(0)
		if mi.get_parent() == host:
			continue
		mi.get_parent().remove_child(mi)
		host.add_child(mi)
		mi.transform = Transform3D(Basis.IDENTITY, p[3])
	_cap()


# ------------------------------------------------------------------------------------- looks

## The uniform: a navy tunic with brass buttons and a high collar, grey trousers with a red stripe, black boots, a
## moustache; a navy cap under the helmet (Cowboy's "hat" slot).
func _build_meshes() -> Dictionary:
	var skin: Color = SKINS.pick_random()
	var hair: Color = HAIRS.pick_random()
	var coat := Boxes.jit(NAVY, 0.08)
	var pants := Boxes.jit(Color(0.3, 0.3, 0.32), 0.06)
	var boot := Color(0.12, 0.1, 0.09)
	var body := torso_parts(TRIM, coat, pants, skin, Color(0.14, 0.1, 0.08))
	body.append(Skel.robe(TRIM, [[0.86, 0.01, 0.016], [0.8, 0.03, 0.03], [0.755, 0.05, 0.04]], 12, coat, 0.01, true))
	body.append(Skel.robe([[1.41, 0.145, 0.15, 0.0], [1.34, 0.19, 0.17, 0.0]], [[1.408, 0.012, 0.0], [1.34, 0.014, 0.008]], 10, Boxes.dark(coat, 0.7), 0.01, true))
	for k in 5:
		var p := Skel.spot(TRIM, 0.95 + k * 0.085, 0.0, 0.0)
		body.append(Boxes.loft([[0, p.y, p.z, 0.026, 0.026], [0, p.y, p.z - 0.009, 0.018, 0.018]], EBRASS, Boxes.BRASS, 2.0, 6))
	var hat_l := [
		Boxes.loft([[0, -0.1, 0.004, 0.236, 0.258], [0, -0.05, 0.0, 0.232, 0.25], [0, 0.0, -0.014, 0.212, 0.216], [0, 0.012, -0.018, 0.19, 0.194]], coat, Boxes.CLOTH, 2.2, 14),
		Boxes.loft([[0, -0.102, 0.004, 0.244, 0.266], [0, -0.078, 0.003, 0.242, 0.264]], EBRASS, Boxes.BRASS, 2.2, 14),
		Boxes.loft([[0, -0.096, -0.1, 0.21, 0.012], [0, -0.103, -0.15, 0.196, 0.012], [0, -0.113, -0.186, 0.13, 0.009], [0, -0.117, -0.196, 0.06, 0.006]], boot, Boxes.LEATHER, 2.6, 8)]
	var leg := leg_parts(pants, boot, 1.0, false)
	for sd in [-1.0, 1.0]:
		leg.append(Boxes.loft([[sd * 0.08, -0.02, 0, 0.012, 0.026], [sd * 0.08, -0.12, 0, 0.012, 0.026], [sd * 0.068, -0.25, 0, 0.012, 0.026], [sd * 0.062, -0.38, 0, 0.012, 0.026], [sd * 0.064, -0.48, 0.004, 0.012, 0.026]], Color(0.65, 0.15, 0.12), Boxes.CLOTH, 3.0, 5))
	var arms := []
	for sd in [-1.0, 1.0]:
		arms.append(arm_parts(sd, coat, skin) + [Boxes.loft([[0, -0.4, 0, 0.105, 0.111], [0, -0.386, 0, 0.105, 0.111]], EBRASS, Boxes.BRASS, 2.4, 8)] + hand_parts(sd, skin))
	return {"body": body, "head": head_parts(skin, hair, "moustache" if randf() < 0.5 else "handlebar"), "hat": hat_l, "leg": leg, "arm_l": arms[0], "arm_r": arms[1] + gun_parts(T.gun)}


## A curved plate round part of a body: rows [y, half the angle it spans, off the body], from the top down, about the
## middle (0 the front, PI the back). keel: a ridge down the middle. Points are moved by -centre.
static func _plate(prof: Array, rows: Array, about: float, cols: int, col: Color, centre: Vector3, keel := 0.0) -> Array:
	var out := []
	for r: Array in rows:
		var row := PackedVector3Array()
		for j in cols + 1:
			var a: float = about + float(r[1]) * (2.0 * j / cols - 1.0)
			var p := Skel.spot(prof, r[0], a, r[2], 2.3)
			p.z -= keel * cos(about) * maxf(0.0, 1.0 - absf(p.x) / 0.09)
			row.append(p - centre)
		out.append(row)
	return Skel.sheet(out, col, Boxes.METAL, false, 0.014, true)


## A rivet's head at p, sticking out along n (x or z).
static func _rivet(p: Vector3, n: Vector3, col := EBRASS) -> Array:
	var q := p + n * 0.008
	return Boxes.loft([[p.x, p.y, p.z, 0.022, 0.022], [q.x, q.y, q.z, 0.013, 0.013]], col, Boxes.BRASS, 2.0, 6)


## Plate meshes, each centred on its piece's centre (so the thrown RigidBody spins about it).
static func _meshes() -> void:
	if not piece_meshes.is_empty():
		return
	var M := Boxes.METAL
	# a kettle helmet: a round skull with a comb, a sloping brim, cheek and neck plates, a nose bar
	var c := Vector3(0, 1.6, 0)
	var brim := []
	for q in [[0.136, 0.144, 0.016], [0.17, 0.182, -0.014], [0.19, 0.204, -0.036]]:
		var row := PackedVector3Array()
		for j in 16:
			var a := TAU * j / 16
			row.append(Vector3(sin(a) * q[0], q[2], -cos(a) * q[1]))
		brim.append(row)
	var helmet := [
		Boxes.loft([[0, 0.0, 0, 0.292, 0.308], [0, 0.05, 0, 0.284, 0.3], [0, 0.098, 0, 0.238, 0.254], [0, 0.13, 0, 0.158, 0.172], [0, 0.144, 0, 0.06, 0.07]], PLATE, M, 2.1, 16),
		Skel.sheet(brim, PLATE_DK, M, true, 0.01, true),
		Boxes.loft([[0, 0.055, -0.148, 0.018, 0.016], [0, 0.1, -0.125, 0.022, 0.03], [0, 0.136, -0.075, 0.024, 0.04], [0, 0.152, 0.0, 0.024, 0.044], [0, 0.136, 0.075, 0.024, 0.04], [0, 0.1, 0.125, 0.022, 0.03], [0, 0.055, 0.148, 0.018, 0.016]], EBRASS, Boxes.BRASS, 2.6, 6),
		_plate(HEAD, [[1.6, 1.95, 0.03], [1.52, 1.95, 0.026], [1.455, 1.75, 0.03], [1.425, 1.35, 0.042]], PI, 10, PLATE, c),
		Boxes.loft([[0, 0.01, -0.158, 0.034, 0.012], [0, -0.05, -0.152, 0.024, 0.012], [0, -0.1, -0.16, 0.034, 0.012], [0, -0.112, -0.161, 0.02, 0.01]], PLATE_DK, M, 3.0, 6)]
	for a in [-1.1, -0.5, 0.5, 1.1]:
		helmet.append(_rivet(Vector3(sin(a) * 0.143, 0.026, -cos(a) * 0.152), Vector3(sin(a), 0, -cos(a))))
	piece_meshes["helmet"] = Skel.mesh(helmet)
	# a cuirass: breast with a keel, back, leather at the sides, a flared fauld
	c = Vector3(0, 1.12, 0)
	var chest := [
		_plate(TRIM, [[1.35, 0.72, 0.018], [1.31, 0.74, 0.026], [1.24, 0.82, 0.034], [1.17, 1.15, 0.036], [1.12, 1.5, 0.034], [1.04, 1.52, 0.032], [0.96, 1.52, 0.026], [0.92, 1.52, 0.034]], 0.0, 12, PLATE, c, 0.018),
		_plate(TRIM, [[1.35, 0.7, 0.018], [1.31, 0.74, 0.024], [1.22, 0.85, 0.03], [1.12, 1.52, 0.03], [0.98, 1.52, 0.028], [0.92, 1.52, 0.034]], PI, 10, PLATE_DK, c),
		_plate(TRIM, [[0.945, 1.56, 0.036], [0.895, 1.56, 0.046], [0.855, 1.5, 0.056]], 0.0, 10, PLATE_DK, c, 0.012)]
	for sd in [-1.0, 1.0]:
		chest.append(_plate(TRIM, [[1.1, 0.3, 0.026], [1.06, 0.3, 0.026]], sd * PI / 2, 3, LEATHER, c))
		for y in [1.27, 1.12, 0.985]:
			var p := Skel.spot(TRIM, y, sd * (0.62 if y > 1.2 else 1.12), 0.036, 2.3) - c
			chest.append(_rivet(p, Vector3(sd * 0.5, 0, -0.86)))
	var bz := Skel.spot(TRIM, 1.21, 0.42, 0.04, 2.3) - c
	chest.append(Boxes.loft([[bz.x, bz.y, bz.z + 0.006, 0.078, 0.078], [bz.x, bz.y, bz.z - 0.008, 0.07, 0.07], [bz.x, bz.y, bz.z - 0.014, 0.03, 0.03]], EBRASS, Boxes.BRASS, 1.5, 8))
	piece_meshes["breastplate"] = Skel.mesh(chest)
	# shoulders: three lames, one under the other
	var paul := [
		Boxes.loft([[0, 0.092, 0, 0.06, 0.06], [0, 0.08, 0, 0.14, 0.15], [0, 0.05, 0, 0.196, 0.206], [0, 0.012, 0, 0.21, 0.222]], PLATE, M, 2.2, 12),
		Boxes.loft([[0, 0.03, 0, 0.18, 0.19], [0, -0.034, 0, 0.206, 0.216]], PLATE_DK, M, 2.2, 12),
		Boxes.loft([[0, -0.02, 0, 0.176, 0.186], [0, -0.078, 0, 0.196, 0.206]], PLATE, M, 2.2, 12),
		_rivet(Vector3(0, 0.034, -0.103), Vector3.FORWARD), _rivet(Vector3(-0.1, 0.034, 0), Vector3.LEFT), _rivet(Vector3(0.1, 0.034, 0), Vector3.RIGHT)]
	piece_meshes["pauldron_l"] = Skel.mesh(paul)
	piece_meshes["pauldron_r"] = Skel.mesh(paul)
	# thighs: a curved plate on two straps, a knee cap
	var thigh := [[0.15, 0.176, 0.194, -0.002], [0.0, 0.158, 0.172, -0.003], [-0.16, 0.132, 0.148, -0.005]]
	var cuisse := [
		_plate(thigh, [[0.145, 1.5, 0.014], [0.12, 1.75, 0.012], [0.0, 1.75, 0.012], [-0.1, 1.6, 0.012], [-0.125, 1.4, 0.016]], 0.0, 10, PLATE, Vector3.ZERO, 0.01),
		Boxes.loft([[0, -0.15, -0.045, 0.152, 0.13], [0, -0.15, -0.085, 0.13, 0.11], [0, -0.152, -0.108, 0.07, 0.06], [0, -0.152, -0.114, 0.02, 0.018]], PLATE_DK, M, 2.2, 10),
		Skel.strap(thigh, 0.09, 0.024, 0.028, LEATHER, 0.0, 0.0, 10, Boxes.LEATHER, 0.0), Skel.strap(thigh, -0.06, 0.024, 0.028, LEATHER, 0.0, 0.0, 10, Boxes.LEATHER, 0.0)]
	for sd in [-1.0, 1.0]:
		cuisse.append(_rivet(Skel.spot(thigh, 0.09, sd * 0.7, 0.028), Vector3(sd * 0.6, 0, -0.8)))
	piece_meshes["cuisse_l"] = Skel.mesh(cuisse)
	piece_meshes["cuisse_r"] = Skel.mesh(cuisse)