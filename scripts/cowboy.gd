class_name Cowboy extends CharacterBody3D
## Outlaw AI, built like F.E.A.R.'s soldiers (Orkin, GDC 2006): sensors fill a working memory (sees you,
## where you were last seen, being shot at, being aimed at, is my cover still hiding me), the most
## relevant goal (flee > dodge > kill > search) is handed to a GOAP planner (goap.gd), which picks the
## cheapest chain of actions: run to cover then pop out to fire from it, fight in the open,
## search your last known spot, dodge, flee. Cover spots are found on the fly: a spot behind a wall or
## crate that hides it from you, with a corner to lean out of or low enough to stand up and fire over.
## Each spot is claimed by one outlaw. A squad (outlaws of one section) shares what it sees, and every so
## often one outlaw advances to closer cover while another lays down suppressing fire: the "flanking"
## players remember from F.E.A.R. is mostly this cover-to-cover advance. No grenades.
## Every shot is telegraphed: its gun glints for G.AIM seconds before firing. That glint is the player's
## parry cue. It only aims and fires with a clear line to you (_can_shoot: walls, crates and barrels block it,
## window glass doesn't); lose that line while it aims and it lowers the gun, so no ring and no parry. Up close (under 5 m, in your view) an outlaw has a PANIC_CHANCE to lose its nerve: it runs
## screaming and flailing to cover about 10 m away, cowers a moment, then fights on.

const TYPES := {
	"gunslinger": {"s": 1.0, "hp": 70.0, "speed": 2.8, "range": Vector2(5, 11), "cd": Vector2(1.8, 3.2), "dmg": 10.0, "acc": 0.8, "bounty": 50, "gun": "revolver"},
	"rifleman": {"s": 1.0, "hp": 60.0, "speed": 2.4, "range": Vector2(9, 18), "cd": Vector2(2.6, 4.0), "dmg": 18.0, "acc": 0.85, "bounty": 80, "gun": "rifle", "coat": true},
	"brute": {"s": 1.25, "hp": 280.0, "speed": 2.0, "range": Vector2(3, 8), "cd": Vector2(2.2, 3.4), "dmg": 24.0, "acc": 0.9, "bounty": 150, "gun": "shotgun", "belly": true},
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
const EGUNS := {   # (what they look like: gun_parts)
	"revolver": {"muzzle": -0.79, "two": false},
	"rifle": {"muzzle": -1.14, "two": true},
	"shotgun": {"muzzle": -1.03, "two": true},
}
# bodies for Skel.robe() and its kind: [height, width, depth, z], from the top down
const TRIM := [[1.378, 0.13, 0.12, 0.0], [1.362, 0.27, 0.16, 0.0], [1.338, 0.43, 0.185, 0.0], [1.28, 0.476, 0.22, -0.002], [1.2, 0.452, 0.24, -0.008],
	[1.1, 0.395, 0.226, -0.005], [1.0, 0.345, 0.208, 0.0], [0.93, 0.35, 0.212, 0.0], [0.87, 0.365, 0.222, 0.002]]
const STOUT := [[1.38, 0.17, 0.15, 0.0], [1.362, 0.31, 0.19, 0.0], [1.336, 0.47, 0.23, 0.0], [1.27, 0.51, 0.285, -0.008], [1.18, 0.482, 0.335, -0.03],
	[1.08, 0.468, 0.39, -0.058], [1.0, 0.462, 0.4, -0.064], [0.93, 0.445, 0.36, -0.05], [0.87, 0.42, 0.3, -0.026]]
const GAUNT := [[1.378, 0.12, 0.11, 0.01], [1.355, 0.22, 0.145, 0.012], [1.322, 0.38, 0.18, 0.012], [1.27, 0.436, 0.2, 0.006], [1.18, 0.4, 0.212, -0.002],
	[1.08, 0.315, 0.185, 0.0], [1.0, 0.28, 0.165, 0.006], [0.93, 0.295, 0.178, 0.004], [0.87, 0.33, 0.2, 0.0]]
const COAT := [[1.392, 0.16, 0.15, 0.01], [1.372, 0.29, 0.2, 0.005], [1.342, 0.445, 0.235, 0.0], [1.285, 0.505, 0.262, 0.0], [1.2, 0.495, 0.28, 0.0],
	[1.1, 0.44, 0.27, 0.0], [1.0, 0.41, 0.262, 0.004], [0.9, 0.43, 0.285, 0.008], [0.8, 0.455, 0.315, 0.012], [0.65, 0.49, 0.355, 0.02], [0.35, 0.54, 0.41, 0.03]]
const HEAD := [[1.668, 0.07, 0.08, 0.008], [1.652, 0.145, 0.16, 0.006], [1.615, 0.2, 0.218, 0.004], [1.57, 0.215, 0.24, 0.0], [1.527, 0.214, 0.222, 0.006],
	[1.48, 0.206, 0.226, 0.002], [1.435, 0.184, 0.2, -0.01], [1.4, 0.142, 0.146, -0.03], [1.382, 0.08, 0.08, -0.042]]
static var variants := {}     # type -> Array of mesh sets (4 random outfits per type, made as they come)
static var EXTRA_TYPES := {}  # types added by enemy_<type>.gd scripts (features.gd), same keys as TYPES
var parryable := true         # false: a parry doesn't send its bullet back (the shot just hits or misses)
static var glint_gold: StandardMaterial3D
static var glint_cyan: StandardMaterial3D

var type := "gunslinger"
var T: Dictionary
var s := 1.0
var hp := 70.0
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
var stagger_cd := 0.0            # until the next hit can make it stumble again
var shoved := Vector3.ZERO       # by this frame's bullets
var lame := PackedFloat32Array([0.0, 0.0])   # 0 .. 1, left and right leg: shot there, it limps from then on
var arm_hurt := 0.0              # seconds its shot gun arm still spoils its aim
var last_at := Vector3.INF     # where the last bullet went in (INF: a blast), for the ragdoll
var bones := {}           # bone name (Skel.BONES) -> Node3D; the limbs above are some of them
var body: BodyAnim        # moves them (looks only)
var up_t := 0.0           # seconds left of getting up off the ground (pose_from_rag); it can't do anything else then
var up_len := 1.0
var gun_mi: MeshInstance3D      # in the right hand (null: bare hands)
var hat_mi: MeshInstance3D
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
var flames: CPUParticles3D
var detour := Vector3.ZERO         # the way round something in its path (_around)
var detour_t := 0.0
var probe_t := 0.0
var round_side := 1.0             # which side it goes round
var stuck := 0                     # seconds in a row without getting anywhere
var prog_s := 0.0
var prog_d := 0.0
var flash := 0.0
var flashing := false
var blast := 0.0
var blast_dir := Vector3.ZERO
# ---- the F.E.A.R.-style brain (goals, a GOAP plan, cover, squad) ----
static var PANIC_CHANCE := 0.1      # chance an outlaw seen within 5 m panics (tests set it to 0 or 1)
static var claims := {}            # instance id -> the cover spot it claimed
static var squad_next := {}        # section -> next squad tick (s)
static var search_frame := -1      # cover searches are rays: at most 2 per physics frame in all
static var search_n := 0
static var ACTIONS: Array = []
const WALLS := 1 | 8               # G.L_WORLD | G.L_PROP: what hides an outlaw
const CROUCH_DROP := 0.6           # how far (x s) the body sinks when crouched
const GOAL_STATE := {"flee": {"safe": true}, "dodge": {"dodged": true}, "kill": {"enemy_hurt": true}, "search": {"known": true}}
var cap: CapsuleShape3D
var col: CollisionShape3D
var crouch := 0.0                  # 0 standing .. 1 crouched behind low cover
var crouch_want := 0.0
var goal := ""
var plan: Array = []
var act: Goap.Action               # the action being run (null: plan again)
var act_t := 0.0
var phase := 0
var cover: Dictionary = {}         # {pos, peek (Vector3.INF if none), low}
var next_cover: Dictionary = {}    # found by the planner's check, taken by goto_cover
var at_cover := false
var cover_t := 0.0
var cover_bad := false
var bad_spots: Array = []          # [pos, until]: spots that failed (blocked, flanked)
var known_pos := Vector3.ZERO      # where it thinks you are
var known_t := -99.0
var under_fire := 0.0
var suppress_t := 0.0              # squad order: lay down fire (shoots faster)
var advance := false               # squad order: move up to closer cover
var reckless := false              # some outlaws fight in the open rather than hide
var dodge_cd := 0.0
var dodge_req := false
var dodge_dir := Vector3.ZERO
var panic := false
var panic_armed := true
var flee_to := Vector3.ZERO
var flee_via := Vector3.ZERO      # waypoint round the cover on the way there
var flail_t := 0.0
# ---- voice: the user's recordings, and nothing else (audio/vo/<character>/, played by CharacterVoice) ----
const VO := "res://audio/vo/regular_enemy/vo_enemy_%s.tres"
static var vo_cache := {}
const FALL_DROP := 2.0             # ground this far (m) under where it last stood: it is falling off something
var vox: CharacterVoice            # plays through vox_p; both move to the ragdoll when it dies
var vox_p: AudioStreamPlayer3D
var skinned := false               # the Skinner has been at it (flay)
var burn_voice := "fire"           # this burn's scream: one action, so calling it again never cuts it off
var floor_y := NAN                 # height it last stood at
var fell := false                  # has screamed for this fall
var leapt := false                 # in the air by its own jump


func setup(type_: String, sec_: int, roof_: bool) -> void:
	type = type_
	sec = sec_
	roof = roof_


func _ready() -> void:
	flank = randf_range(0.35, 0.9) * (-1.0 if randf() < 0.5 else 1.0)
	keep = randf()
	sep_t = randf() * 0.2
	reckless = randf() < 0.2
	dodge_cd = randf_range(1.0, 3.0)
	known_pos = G.player.global_position   # a section's outlaws come out knowing where you are
	known_t = _now()
	if ACTIONS.is_empty():
		ACTIONS = [
			Goap.Action.new("goto_cover", {}, {"in_cover": true}, 2.0),
			Goap.Action.new("attack_cover", {"in_cover": true, "known": true}, {"enemy_hurt": true}, 1.0),
			Goap.Action.new("attack_open", {"known": true}, {"enemy_hurt": true}, 5.0),
			Goap.Action.new("search", {}, {"known": true}, 1.0),
			Goap.Action.new("dodge", {}, {"dodged": true}, 1.0),
			Goap.Action.new("flee", {}, {"safe": true}, 1.0),
		]
	T = TYPES[type] if TYPES.has(type) else EXTRA_TYPES[type]
	s = T.s
	hp = T.hp
	add_to_group("cowboys")
	collision_layer = G.L_ENEMY
	collision_mask = G.L_WORLD | G.L_ENEMY | G.L_PROP | G.L_PLAYER
	col = CollisionShape3D.new()
	cap = CapsuleShape3D.new()
	cap.radius = 0.3 * s
	cap.height = 1.85 * s
	col.shape = cap
	col.position.y = 0.925 * s
	add_child(col)
	_make_voice()
	floor_snap_length = 0.2
	meshes = _variant()
	vis = Node3D.new()
	vis.scale = Vector3.ONE * s
	add_child(vis)
	_make_bones()
	muzzle = Node3D.new()
	muzzle.position = Vector3(0, float(EGUNS[T.gun].muzzle) + Skel.ELBOW, -0.03)
	bones.fore_r.add_child(muzzle)
	body = _make_anim()
	glint = _make_glint()
	cd = randf_range(1.2, 2.6)
	rotation.y = yaw


## Action -> recordings. There is no death take, so dying uses the hurt ones (but always sounds, over anything).
func _voice_pools() -> Dictionary:
	return {"scared": _vo(VO % "scared"), "fire": _vo(VO % "fire"), "fire_long": _vo(VO % "fire_long"),
		"fall": _vo(VO % "fall"), "hurt": _vo(VO % "hurt"), "death": _vo(VO % "hurt")}


## Loads every voice in the game now (about 50 ms), so the first enemy to appear does not cost a hitch.
static func warm_voices() -> void:
	for n in ["scared", "fire", "fire_long", "fall", "hurt"]:
		_vo(VO % n)
	for n in ["fire", "grunt"]:
		_vo("res://audio/vo/zombie/vo_zombie_%s.tres" % n)


## Loads recordings once and keeps them: dropped with the last enemy, they would be read from disk again
## (a hitch) at the next one.
static func _vo(path: String) -> AudioStream:
	if not vo_cache.has(path):
		vo_cache[path] = load(path)
	return vo_cache[path]


func _make_voice() -> void:
	vox_p = AudioStreamPlayer3D.new()
	vox_p.name = "VoicePlayer"
	vox_p.bus = &"Voice"      # (made by Sfx; plays on Master if it isn't there)
	vox_p.max_polyphony = 1
	vox_p.position.y = 1.5 * s
	add_child(vox_p)          # directly under the body: CharacterVoice is a plain Node and has no position
	vox = CharacterVoice.new()
	vox.name = "CharacterVoice"
	vox.player = vox_p
	vox.pools = _voice_pools()
	add_child(vox)


## Says it if this character has that voice (the zombie has no "scared" or "fall").
func _say(action: String) -> void:
	if vox.pools.has(action):
		vox.play_voice(action)


func _say_hurt() -> void:
	_say("hurt")


func _mi(parent: Node3D, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = G.mat
	m.position = pos
	m.layers = 2            # blood stains (decals, layer 1 only) do not land on outlaws
	parent.add_child(m)
	mis.append(m)
	return m


## One Node3D per bone, each under its parent bone and turning about its joint.
func _make_bones() -> void:
	for b: String in Skel.BONES:
		var up: String = Skel.BONES[b][0]
		var at: Vector3 = Skel.BONES[b][1]
		var n := Node3D.new()
		n.position = at - (Skel.BONES[up][1] as Vector3) if up != "" else at
		((bones[up] as Node3D) if up != "" else vis).add_child(n)
		bones[b] = n
		var mi := _mi(n, meshes[Skel.mesh_key(b)], Skel.mesh_at(b))
		if b == "head":
			head_mi = mi
	hat_mi = _mi(bones.head, meshes.hat, Vector3(0, 1.695, 0) + Skel.mesh_at("head"))
	if meshes.gun:
		gun_mi = _mi(bones.fore_r, meshes.gun, Skel.mesh_at("fore_r"))
	leg_l = bones.leg_l
	leg_r = bones.leg_r
	arm_l = bones.arm_l
	arm_r = bones.arm_r


func _make_anim() -> BodyAnim:
	return BodyAnim.new(self)


## Is the gun up and pointing at you?
func _aims() -> bool:
	return aim_t > 0.0


func _variant() -> Dictionary:
	if not variants.has(type):
		variants[type] = []
	var list: Array = variants[type]
	if list.size() < 4:      # the first four each get a new one (one at a time: no long hitch)
		list.append(Skel.cut(_build_meshes()))
		return list[-1]
	return list.pick_random()


## Lists of one outfit: a torso, a head, a hat and straight limbs (Skel.cut makes the joints).
func _build_meshes() -> Dictionary:
	var shirt: Color = Boxes.jit(SHIRTS.pick_random(), 0.06)
	var vest: Color = VESTS.pick_random()
	var hat: Color = Boxes.jit(HATS.pick_random(), 0.08)
	var pants: Color = Boxes.jit(PANTS.pick_random(), 0.06)
	var skin: Color = SKINS.pick_random()
	var band = BANDANAS.pick_random()
	var hair: Color = HAIRS.pick_random()
	var coat := Boxes.jit(Color(0.45, 0.34, 0.23), 0.12)
	var long_coat: bool = T.get("coat", false)
	var stout: bool = T.get("belly", false)
	var prof: Array = STOUT if stout else TRIM
	var body := torso_parts(prof, shirt, pants, skin, LEATHER, EBRASS, not long_coat)
	var d := {}
	if long_coat:
		d = coat_parts(coat, 0.47)
		body.append_array(d.body)
	elif stout:
		for sd in [-1.0, 1.0]:      # braces over a big belly
			body.append(Skel.strip(prof, [[1.335, sd * 0.1, 0.018], [1.25, sd * 0.105, 0.018], [1.12, sd * 0.105, 0.018], [0.99, sd * 0.1, 0.018], [0.9, sd * 0.09, 0.018]], 0.016, LEATHER, Boxes.LEATHER))
			body.append(Skel.strip(prof, [[1.335, sd * 0.1, 0.018], [1.18, sd * 0.07, 0.018], [0.9, sd * 0.07, 0.018]], 0.016, LEATHER, Boxes.LEATHER, true))
	else:
		body.append_array(vest_parts(prof, vest))
	if band == null:
		body.append_array(scarf_parts(prof, Color(0.75, 0.12, 0.1) if randf() < 0.6 else Color(0.8, 0.72, 0.55)))
	else:
		body.append_array(collar_parts(prof, shirt))
	var face: String = "mask" if band != null else ["beard", "handlebar", "stubble"].pick_random()
	var kind: String = ["cattleman", "gambler", "slouch"].pick_random()
	var cuff := coat if long_coat else shirt
	var bare := stout          # sleeves rolled up over thick forearms
	var arms := []
	for sd in [-1.0, 1.0]:
		arms.append(arm_parts(sd, cuff, skin, 1.2 if stout else (1.08 if long_coat else 1.0), bare) + hand_parts(sd, skin, 1.1 if stout else 1.0))
	d.merge({"body": body, "head": head_parts(skin, hair, face, band), "hat": hat_parts(hat, kind), "leg": leg_parts(pants, Boxes.jit(LEATHER, 0.15), 1.2 if stout else 1.0),
		"arm_l": arms[0], "arm_r": arms[1] + gun_parts(T.gun)}, true)
	return d


# ------------------------------------------------------------------------------------- the parts of an outfit
# All in body space (feet at y = 0, facing -Z), limbs from their shoulder or hip down. Also used by enemy_<type>.gd.

## Trunk, neck, hips, belt with buckle, a holster and a pouch.
static func torso_parts(prof: Array, shirt: Color, pants: Color, skin: Color, belt := LEATHER, buckle := EBRASS, holster := true, sides := 12) -> Array:
	var g := Skel.girth(prof, 0.89)
	var out := [
		Skel.open(Skel.trunk(prof, shirt, Boxes.CLOTH, sides)),
		Skel.open(Boxes.loft([[0, 1.33, 0.002, 0.115, 0.12], [0, 1.43, -0.004, 0.106, 0.12]], Boxes.dark(skin, 0.93), Boxes.SKIN, 2.0, 8)),
		# the seat of the trousers: goes on inside the thighs
		Skel.open(Boxes.loft([[0, 0.885, g.z, g.x - 0.006, g.y - 0.006], [0, 0.835, g.z * 0.6, maxf(0.372, g.x - 0.024), maxf(0.232, g.y - 0.03)], [0, 0.775, 0.0, 0.33, 0.2], [0, 0.735, 0.0, 0.2, 0.13]], pants, Boxes.CLOTH, 2.6, 12), 2),
		Skel.strap(prof, 0.872, 0.056, 0.014, belt, 0.012, 0.0, 12, Boxes.LEATHER, 0.01 if holster else 0.0),
	]
	var f := Skel.spot(prof, 0.872, 0.0, 0.016)
	out.append(Skel.slab(Vector3(0, 0.872, f.z), Vector3(0.076, 0.06, 0.018), buckle, Boxes.BRASS))
	out.append(Skel.slab(Vector3(0, 0.872, f.z - 0.006), Vector3(0.04, 0.028, 0.012), Boxes.dark(belt, 0.6)))
	if not holster:      # (under a coat)
		return out
	var x := g.x * 0.5 + 0.022
	out.append(Boxes.loft([[-x, 0.89, 0.012, 0.044, 0.1], [-x - 0.004, 0.8, 0.0, 0.052, 0.112], [-x - 0.003, 0.7, -0.012, 0.042, 0.07], [-x, 0.655, -0.018, 0.034, 0.048]], Boxes.dark(belt, 0.85), Boxes.LEATHER, 2.6, 7))
	out.append(Boxes.loft([[-x - 0.006, 0.815, -0.06, 0.06, 0.016], [-x - 0.006, 0.815, 0.062, 0.06, 0.016]], belt, Boxes.LEATHER, 40.0, 4))
	out.append(Boxes.loft([[x + 0.004, 0.875, 0.02, 0.05, 0.085], [x + 0.008, 0.82, 0.02, 0.056, 0.092], [x + 0.004, 0.785, 0.02, 0.04, 0.07]], Boxes.dark(belt, 0.85), Boxes.LEATHER, 3.4, 6))
	return out


## An open waistcoat: V neck, darker edges, buttons.
static func vest_parts(prof: Array, vest: Color) -> Array:
	var out := [Skel.robe(prof, [[1.35, 0.075, 0.014], [1.32, 0.075, 0.016], [1.27, 0.063, 0.017], [1.19, 0.036, 0.017], [1.1, 0.013, 0.018], [0.95, 0.018, 0.018], [0.895, 0.05, 0.022]], 12, vest, 0.012)]
	for sd in [-1.0, 1.0]:     # lapels
		out.append(Skel.strip(prof, [[1.33, sd * 0.09, 0.016], [1.25, sd * 0.082, 0.027], [1.17, sd * 0.052, 0.022], [1.125, sd * 0.026, 0.008]], 0.024, Boxes.dark(vest, 0.72)))
	for i in 3:
		var p := Skel.spot(prof, 1.09 - i * 0.055, 0.1, 0.018)
		out.append(Skel.open(Boxes.loft([[p.x, p.y, p.z, 0.019, 0.019], [p.x, p.y, p.z - 0.01, 0.014, 0.014]], EBRASS, Boxes.BRASS, 2.0, 5), 2))
	return out


## A long coat: the chest part goes on over the skirt at the waist, the skirt over the tails, and the tails ride on the
## thighs, so it bends and swings with the body. hem: how low the tails hang.
static func coat_parts(coat: Color, hem: float, lapels := true, cols := 12) -> Dictionary:
	var dk := Boxes.dark(coat, 0.78)
	var body := [
		Skel.robe(COAT, [[1.37, 0.07, 0.0], [1.335, 0.07, 0.0], [1.28, 0.07, 0.0], [1.18, 0.06, 0.0], [1.08, 0.055, 0.0], [0.86, 0.072, 0.0], [0.755, 0.09, 0.004]], cols, coat, 0.014),
		# the collar, standing up at the back
		Skel.robe([[1.425, 0.2, 0.2, 0.0], [1.35, 0.25, 0.19, 0.004], [1.32, 0.36, 0.22, 0.0]], [[1.42, 0.05, 0.004], [1.355, 0.05, 0.0], [1.325, 0.075, 0.012]], 6, dk, 0.012, true),
	]
	for sd in [-1.0, 1.0]:
		if lapels:
			body.append(Skel.strip(COAT, [[1.34, sd * 0.095, 0.022], [1.26, sd * 0.1, 0.04], [1.17, sd * 0.088, 0.034], [1.1, sd * 0.066, 0.01]], 0.012, dk, Boxes.CLOTH, false, 0.01))
		body.append(Skel.strip(COAT, [[0.885, sd * 0.155, 0.042], [0.848, sd * 0.157, 0.042]], 0.012, dk, Boxes.CLOTH, false, 0.01))      # pocket flaps
	var out := {"body": body}
	for sd: int in [-1, 1]:
		var rows := [[0.82, 0.095, -0.014], [0.68, 0.1, -0.002], [hem, 0.115, 0.0]]
		var tail := Skel.robe(COAT, rows, cols / 2, Boxes.dark(coat, 0.96), 0.012, true, sd, Boxes.CLOTH, 0.006)
		var moved := []
		for r: PackedVector3Array in tail[4]:
			var q := PackedVector3Array()
			for p in r:
				q.append(p - Vector3(0.1 * sd, Skel.HIP_Y, 0.0))
			moved.append(q)
		tail[4] = moved
		out["tail_l" if sd < 0 else "tail_r"] = [tail]
	return out


## A neckerchief: a roll round the neck and a corner hanging in front, with its knot.
static func scarf_parts(prof: Array, col: Color) -> Array:
	var f := Skel.spot(prof, 1.27, 0.0, 0.02).z
	return [
		Skel.open(Boxes.loft([[0, 1.33, -0.002, 0.2, 0.18], [0, 1.352, -0.006, 0.205, 0.19], [0, 1.385, -0.008, 0.168, 0.17], [0, 1.402, -0.006, 0.125, 0.13]], col, Boxes.CLOTH, 2.0, 10), 0),
		Boxes.loft([[0, 1.37, -0.085, 0.13, 0.02], [0, 1.325, f * 0.93, 0.115, 0.022], [0, 1.265, f, 0.06, 0.018], [0, 1.225, f - 0.002, 0.012, 0.01]], Boxes.dark(col, 0.9), Boxes.CLOTH, 2.4, 6),
		Boxes.loft([[-0.02, 1.352, -0.108, 0.02, 0.022], [0, 1.352, -0.114, 0.034, 0.032], [0.02, 1.352, -0.108, 0.02, 0.022]], col, Boxes.CLOTH, 2.0, 5)]


## A shirt collar and its button strip.
static func collar_parts(prof: Array, shirt: Color) -> Array:
	return [Skel.robe([[1.41, 0.15, 0.155, 0.0], [1.34, 0.19, 0.17, 0.0]], [[1.4, 0.02, 0.0], [1.345, 0.045, 0.012]], 7, Boxes.dark(shirt, 0.86), 0.01, true),
		Skel.strip(prof, [[1.32, 0, 0.014], [1.2, 0, 0.014], [1.05, 0, 0.014]], 0.013, Boxes.dark(shirt, 0.88))]


## A head with jaw, nose, brows, eyes and ears. face: "mask" (a bandana in the colour band), "beard", "handlebar", "stubble", "moustache".
## bald: no hair on top (always under a cap).
static func head_parts(skin: Color, hair: Color, face: String, band = null, bald := false) -> Array:
	var shade := Boxes.dark(skin, 0.8)
	var out := [Skel.open(Skel.trunk(HEAD, skin, Boxes.SKIN, 12, 2.7), 2)]
	# hair: over the ears and down the neck, and the top of the head (seen when the hat is off)
	var locks := [[1.61, 0.094, 0.01], [1.57, 0.099, 0.012], [1.52, 0.1005, 0.012], [1.475, 0.1, 0.013]]
	if face != "mask":
		locks.append([1.425, 0.084, 0.02])
	out.append(Skel.robe(HEAD, locks, 6, hair, 0.012, false, 0, Boxes.PLAIN))
	if not bald:
		out.append(Skel.open(Boxes.loft([[0, 1.6, 0.004, 0.226, 0.246], [0, 1.658, 0.007, 0.168, 0.182], [0, 1.68, 0.008, 0.07, 0.08]], hair, 0, 2.7, 12), 2))
	for sd in [-1.0, 1.0]:
		out.append(Boxes.loft([[sd * 0.113, 1.482, 0.004, 0.016, 0.02], [sd * 0.119, 1.535, 0.002, 0.026, 0.05], [sd * 0.115, 1.557, 0.004, 0.014, 0.026]], shade, Boxes.SKIN, 2.0, 6))
		out.append(Skel.open(Boxes.loft([[sd * 0.048, 1.523, -0.094, 0.05, 0.03], [sd * 0.048, 1.523, -0.106, 0.036, 0.018]], Color(0.86, 0.82, 0.74), 0, 2.2, 8), 2))
		out.append(Skel.open(Boxes.loft([[sd * 0.047, 1.523, -0.1, 0.018, 0.019], [sd * 0.047, 1.523, -0.1085, 0.015, 0.017]], Color(0.09, 0.06, 0.05), 0, 2.0, 6), 2))
		# the brow bone hangs over the eye, the eyebrow on it
		out.append(Skel.open(Boxes.loft([[sd * 0.012, 1.546, -0.104, 0.026, 0.018], [sd * 0.05, 1.549, -0.106, 0.026, 0.022], [sd * 0.088, 1.541, -0.088, 0.022, 0.016]], skin, Boxes.SKIN, 2.2, 5)))
		out.append(Boxes.loft([[sd * 0.02, 1.556, -0.116, 0.012, 0.012], [sd * 0.052, 1.563, -0.118, 0.014, 0.016], [sd * 0.088, 1.553, -0.1, 0.01, 0.009]], hair, 0, 2.2, 4))
	if face == "mask":
		var cloth: Color = band
		out.append(Skel.open(Boxes.loft([[0, 1.502, 0.0, 0.222, 0.244], [0, 1.465, -0.004, 0.219, 0.246], [0, 1.42, -0.018, 0.192, 0.204], [0, 1.375, -0.04, 0.14, 0.142], [0, 1.31, -0.082, 0.02, 0.02]], cloth, Boxes.CLOTH, 2.3, 12), 2))
		out.append(Boxes.loft([[0, 1.51, -0.106, 0.028, 0.026], [0, 1.489, -0.117, 0.046, 0.036], [0, 1.45, -0.11, 0.076, 0.026]], cloth, Boxes.CLOTH, 2.2, 6))
		out.append(Boxes.loft([[0, 1.545, -0.106, 0.026, 0.03], [0, 1.5, -0.112, 0.032, 0.034]], skin, Boxes.SKIN, 2.2, 6))
		out.append(Boxes.loft([[0, 1.485, 0.12, 0.05, 0.04], [0, 1.43, 0.135, 0.05, 0.02], [0, 1.375, 0.14, 0.028, 0.012]], Boxes.dark(cloth, 0.85), Boxes.CLOTH, 2.4, 5))   # tied behind
		return out
	out.append(Boxes.loft([[0, 1.553, -0.102, 0.022, 0.022], [0, 1.52, -0.113, 0.027, 0.03], [0, 1.493, -0.121, 0.044, 0.044], [0, 1.479, -0.117, 0.036, 0.036]], Boxes.dark(skin, 0.95), Boxes.SKIN, 2.3, 7))
	out.append(Boxes.loft([[-0.036, 1.437, -0.093, 0.016, 0.006], [0, 1.44, -0.104, 0.016, 0.011], [0.036, 1.437, -0.093, 0.016, 0.006]], Boxes.dark(skin, 0.5), Boxes.SKIN, 2.2, 4))
	if face == "stubble" or face == "handlebar":
		out.append(Skel.open(Skel.trunk([[1.464, 0.208, 0.226, -0.002], [1.434, 0.19, 0.207, -0.0105], [1.399, 0.148, 0.152, -0.0305], [1.379, 0.08, 0.08, -0.043]], skin.lerp(hair, 0.28), Boxes.SKIN, 12, 2.7), 2))
	if face == "beard":
		out.append(Skel.trunk([[1.47, 0.216, 0.236, -0.001], [1.44, 0.204, 0.224, -0.01], [1.4, 0.174, 0.186, -0.032], [1.36, 0.125, 0.125, -0.056], [1.325, 0.055, 0.06, -0.076]], hair, 0, 12, 2.7))
	if face != "stubble":
		var w := 0.075 if face == "handlebar" else 0.058
		var tip := 1.456 if face == "handlebar" else 1.428
		out.append(Boxes.loft([[-w, tip, -0.086, 0.01, 0.01], [-w * 0.62, 1.443, -0.103, 0.026, 0.026], [0, 1.461, -0.111, 0.026, 0.024], [w * 0.62, 1.443, -0.103, 0.026, 0.026], [w, tip, -0.086, 0.01, 0.01]], Boxes.dark(hair, 0.9), 0, 2.2, 5))
	return out


## A hat round its own middle (it sits at 1.695 on the head): a curved brim, a band and a crown with a crease.
## kind: "cattleman" (long crease, pinched in front, brim rolled up at the sides), "gambler" (flat top), "slouch" (dented, drooping).
static func hat_parts(col: Color, kind := "cattleman", band := Color(-1, 0, 0), wide := 1.0) -> Array:
	const N := 14
	var ribbon := Boxes.dark(col, 0.45) if band.r < 0.0 else band
	var curl: float = {"cattleman": 0.075, "gambler": 0.018, "slouch": 0.03}[kind]
	var droop: float = {"cattleman": 0.022, "gambler": 0.004, "slouch": 0.045}[kind]
	var brim := []
	for q in [[0.9, 0.0], [0.62, 0.3], [0.0, 1.0]]:     # [how far in, share of the curl]
		var row := PackedVector3Array()
		for j in N:
			var a := TAU * j / N
			var x := sin(a) * lerpf(0.232 * wide, 0.11, q[0])
			var z := -cos(a) * lerpf(0.222 * wide, 0.12, q[0])
			row.append(Vector3(x, -0.052 + (curl * sin(a) * sin(a) - droop * cos(a) * cos(a)) * float(q[1]) + (0.012 * sin(a * 3.0 + 1.0) * float(q[1]) if kind == "slouch" else 0.0), z))
		brim.append(row)
	var crown := []
	var top: float = {"cattleman": 0.108, "gambler": 0.1, "slouch": 0.092}[kind]
	for q in [[-0.055, 1.0, 0.0], [0.045, 0.94, 0.08], [top - 0.012, 0.88, 0.75], [top, 0.78, 1.0], [top - 0.006, 0.55, 1.0], [top - 0.03, 0.03, 0.0]]:
		var row := PackedVector3Array()
		var inner := maxf(0.0, (0.8 - float(q[1])) / 0.6)
		for j in N:
			var a := TAU * j / N
			var front := maxf(0.0, cos(a))
			var x := sin(a) * 0.122 * float(q[1])
			var z := -cos(a) * 0.13 * float(q[1])
			var y: float = q[0]
			if kind == "cattleman":
				x *= 1.0 - 0.34 * float(q[2]) * front - 0.1 * float(q[2])       # pinched in front
				z *= 1.0 + 0.16 * inner
				y += float(q[2]) * 0.012 * cos(a) - 0.018 * inner * (1.0 - absf(cos(a)))
			elif kind == "gambler":
				y += 0.022 * inner + (0.006 if q[1] == 0.78 else 0.0)
				x *= 1.0 + 0.03 * float(q[2])
			else:
				y += float(q[2]) * (0.016 * sin(a * 2.0 + 0.6) - 0.014 * front)
			row.append(Vector3(x, y, z))
		crown.append(row)
	var rib := []
	for y in [-0.012, -0.044]:
		var row := PackedVector3Array()
		for j in N:
			var a := TAU * j / N
			row.append(Vector3(sin(a) * 0.125, y, -cos(a) * 0.133))
		rib.append(row)
	return [Skel.sheet(brim, col, Boxes.LEATHER, true, 0.013, true), Skel.sheet(crown, col, Boxes.LEATHER, true), Skel.sheet(rib, ribbon, Boxes.LEATHER, true)]


## A sleeve with folds and a cuff (rolled up if bare). sd: -1 left, 1 right. The hand is made by hand_parts().
static func arm_parts(sd: float, sleeve: Color, skin: Color, fat := 1.0, bare := false, sides := 8) -> Array:
	var k := fat
	var rings := [[-0.034 * sd, 0.026, 0, 0.06, 0.07], [-0.026 * sd, 0.014, 0, 0.116, 0.118 * k], [-0.014 * sd, -0.024, 0, 0.142 * k, 0.142 * k], [-0.003 * sd, -0.09, 0, 0.134 * k, 0.14 * k],
		[0, -0.19, 0.002, 0.112 * k, 0.12 * k], [0, -0.235, 0.004, 0.118 * k, 0.124 * k], [0, -0.285, 0.0, 0.104 * k, 0.11 * k]]
	if bare:
		rings.append([0, -0.3, 0, 0.108 * k, 0.114 * k])
		return [Skel.open(Boxes.loft(rings, sleeve, Boxes.CLOTH, 2.2, 8), 1),
			Boxes.loft([[0, -0.29, 0, 0.116 * k, 0.12 * k], [0, -0.33, 0, 0.12 * k, 0.124 * k]], Boxes.dark(sleeve, 0.85), Boxes.CLOTH, 2.2, 8),
			Skel.open(Boxes.loft([[0, -0.3, 0, 0.092 * k, 0.098 * k], [0, -0.37, 0, 0.088 * k, 0.09 * k], [0, -0.46, 0, 0.062 * k, 0.066 * k]], skin, Boxes.SKIN, 2.2, 8))]
	rings.append([0, -0.41, 0, 0.088 * k, 0.094 * k])
	return [Skel.open(Boxes.loft(rings, sleeve, Boxes.CLOTH, 2.2, sides), 1),
		Boxes.loft([[0, -0.392, 0, 0.096 * k, 0.102 * k], [0, -0.437, 0, 0.1 * k, 0.106 * k]], Boxes.dark(sleeve, 0.82), Boxes.CLOTH, 2.3, 8)]


## A mitten hand round what lies along the arm: palm, a block of fingers and a thumb. The fist is 0.5 down the arm.
static func hand_parts(sd: float, skin: Color, k := 1.0) -> Array:
	var dk := Boxes.dark(skin, 0.94)
	return [
		Skel.open(Boxes.loft([[0, -0.425, 0.0, 0.054 * k, 0.062 * k], [sd * 0.006, -0.478, 0.008, 0.074 * k, 0.092 * k], [sd * 0.008, -0.52, 0.014, 0.076 * k, 0.1 * k], [sd * 0.008, -0.542, 0.018, 0.06 * k, 0.084 * k]], skin, Boxes.SKIN, 2.8, 8), 2),
		Boxes.loft([[sd * -0.004, -0.548, -0.026, 0.05 * k, 0.03 * k], [sd * -0.004, -0.55, -0.012, 0.074 * k, 0.044 * k], [sd * -0.004, -0.548, 0.04, 0.074 * k, 0.042 * k], [sd * -0.004, -0.544, 0.062, 0.05 * k, 0.03 * k]], dk, Boxes.SKIN, 3.0, 6),
		Skel.open(Boxes.loft([[sd * -0.022, -0.474, -0.022, 0.03 * k, 0.034 * k], [sd * -0.038, -0.505, -0.034, 0.03 * k, 0.032 * k], [sd * -0.035, -0.55, -0.041, 0.018 * k, 0.018 * k]], dk, Boxes.SKIN, 2.2, 5), 2)]


## Trousers tucked into tall boots or hanging over them; boots with shaft, heel, toe, sole and spur.
static func leg_parts(pants: Color, boot: Color, fat := 1.0, spur := true, sides := 8) -> Array:
	var over := randf() < 0.4
	var k := fat
	var sole := Boxes.dark(boot, 0.5)
	var rings := [[0, 0.05, 0, 0.13 * k, 0.15 * k], [0, 0.0, 0, 0.17 * k, 0.186 * k], [0, -0.1, -0.002, 0.168 * k, 0.182 * k], [0, -0.24, -0.004, 0.142 * k, 0.156 * k],
		[0, -0.33, -0.006, 0.13 * k, 0.146 * k], [0, -0.41, 0.0, 0.126 * k, 0.138 * k], [0, -0.47, 0.004, 0.134 * k, 0.142 * k]]
	if over:
		rings.append_array([[0, -0.57, 0.004, 0.134 * k, 0.148 * k], [0, -0.68, 0.002, 0.15 * k, 0.17 * k]])
	else:
		rings.append_array([[0, -0.52, 0.004, 0.15 * k, 0.158 * k], [0, -0.555, 0.004, 0.118 * k, 0.126 * k]])
	var out := [Skel.open(Boxes.loft(rings, pants, Boxes.CLOTH, 2.3, sides), 1)]
	if over:
		out.append(Skel.open(Boxes.loft([[0, -0.65, 0.004, 0.11, 0.126], [0, -0.76, 0.0, 0.102, 0.14]], boot, Boxes.LEATHER, 2.3, 8)))
	else:
		out.append(Skel.open(Boxes.loft([[0, -0.505, 0.004, 0.146 * k, 0.154 * k], [0, -0.6, 0.008, 0.128 * k, 0.138 * k], [0, -0.76, 0.0, 0.102, 0.14]], boot, Boxes.LEATHER, 2.3, 8)))
	out.append(Boxes.loft([[0, -0.775, 0.072, 0.06, 0.07], [0, -0.772, 0.05, 0.092, 0.1], [0, -0.772, -0.01, 0.1, 0.1], [0, -0.788, -0.06, 0.106, 0.074], [0, -0.799, -0.112, 0.09, 0.05], [0, -0.804, -0.141, 0.05, 0.032]], boot, Boxes.LEATHER, 2.6, 7))
	out.append(Boxes.loft([[0, -0.826, 0.03, 0.084, 0.012], [0, -0.829, -0.075, 0.112, 0.018], [0, -0.826, -0.147, 0.058, 0.014]], sole, Boxes.LEATHER, 3.0, 6))
	out.append(Skel.open(Boxes.loft([[0, -0.805, 0.043, 0.09, 0.07], [0, -0.839, 0.04, 0.08, 0.058]], sole, Boxes.LEATHER, 3.0, 6), 2))
	if spur:
		out.append(Skel.open(Boxes.loft([[0, -0.752, 0.07, 0.03, 0.014], [0, -0.75, 0.108, 0.014, 0.012]], ESTEEL, Boxes.METAL, 40.0, 4)))
		out.append(Boxes.loft([[-0.005, -0.75, 0.112, 0.04, 0.04], [0.005, -0.75, 0.112, 0.04, 0.04]], EBRASS, Boxes.BRASS, 2.0, 6))
	return out


## A round bar down the arm at (x, z), its near end open (it sits in something).
static func _bar(x: float, z: float, y0: float, y1: float, r0: float, r1: float, col: Color, mat := Boxes.METAL, sides := 8) -> Array:
	return Skel.open(Boxes.loft([[x, y0, z, r0 * 2.0, r0 * 2.0], [x, y1, z, r1 * 2.0, r1 * 2.0]], col, mat, 2.0, sides), 2)


## The gun in the right hand: it lies along the arm, its top towards -Z.
static func gun_parts(kind: String, long := 0.0) -> Array:
	var W := Boxes.GUNWOOD
	var M := Boxes.METAL
	if kind == "revolver":
		return [
			Boxes.loft([[0, -0.548, -0.012, 0.03, 0.042], [0, -0.53, 0.03, 0.032, 0.042], [0, -0.516, 0.084, 0.038, 0.05]], EWOOD, W, 2.6, 7),
			Boxes.loft([[0, -0.53, -0.032, 0.026, 0.034], [0, -0.55, -0.028, 0.034, 0.066], [0, -0.63, -0.03, 0.034, 0.062], [0, -0.638, -0.032, 0.026, 0.044]], ESTEEL, M, 3.4, 6),
			Boxes.loft([[0, -0.567, -0.032, 0.06, 0.06], [0, -0.618, -0.032, 0.058, 0.058]], Color(0.27, 0.27, 0.3), M, 2.0, 9),
			_bar(0, -0.036, -0.63, -0.788, 0.0155, 0.014, ESTEEL),
			_bar(0, -0.014, -0.635, -0.72, 0.007, 0.007, ESTEEL, M, 5),
			Skel.open(Boxes.loft([[0, -0.6, 0.004, 0.014, 0.007], [0, -0.595, 0.03, 0.014, 0.007], [0, -0.565, 0.034, 0.014, 0.007], [0, -0.552, 0.012, 0.014, 0.007]], EBRASS, Boxes.BRASS, 40.0, 4)),
			Boxes.loft([[0, -0.54, -0.045, 0.012, 0.018], [0, -0.525, -0.068, 0.014, 0.012]], ESTEEL, M, 40.0, 4),
			Boxes.loft([[0, -0.768, -0.048, 0.005, 0.02], [0, -0.782, -0.048, 0.005, 0.02]], ESTEEL, M, 40.0, 4)]
	var two := kind == "shotgun"
	var out := [
		Boxes.loft([[0, -0.24, 0.082, 0.042, 0.118], [0, -0.33, 0.066, 0.04, 0.094], [0, -0.42, 0.04, 0.034, 0.062], [0, -0.49, 0.018, 0.034, 0.05], [0, -0.52, 0.006, 0.036, 0.054]], EWOOD, W, 2.5, 8),
		Boxes.loft([[0, -0.228, 0.083, 0.036, 0.108], [0, -0.242, 0.083, 0.044, 0.122]], Boxes.dark(EWOOD, 0.55), W, 2.6, 8),
		Boxes.loft([[0, -0.49, -0.012, 0.034, 0.052], [0, -0.505, -0.01, 0.046, 0.068], [0, -0.632, -0.013, 0.044, 0.064]], Color(0.3, 0.29, 0.29) if two else EBRASS, M if two else Boxes.BRASS, 3.6, 8),
		# the lever (or guard) under the grip
		Skel.open(Boxes.loft([[0, -0.6, 0.018, 0.014, 0.008], [0, -0.59, 0.05, 0.014, 0.008], [0, -0.55, 0.056, 0.014, 0.008], [0, -0.53, 0.036, 0.014, 0.008]], ESTEEL, M, 40.0, 4)),
	]
	if two:
		for x in [-0.017, 0.017]:
			out.append(_bar(x, -0.024, -0.62, -1.03, 0.0185, 0.0165, ESTEEL))
			out.append(Boxes.loft([[x, -0.51, -0.04, 0.012, 0.018], [x, -0.495, -0.062, 0.013, 0.012]], ESTEEL, M, 40.0, 4))
		out.append(Boxes.loft([[0, -0.63, 0.006, 0.05, 0.036], [0, -0.66, 0.01, 0.062, 0.042], [0, -0.77, 0.004, 0.056, 0.036], [0, -0.8, -0.004, 0.034, 0.02]], EWOOD, W, 2.6, 8))
		out.append(Boxes.loft([[0, -1.01, -0.042, 0.007, 0.014], [0, -1.02, -0.042, 0.007, 0.014]], EBRASS, Boxes.BRASS, 40.0, 4))
	else:
		out.append(_bar(0, -0.03, -0.62, -1.14 - long, 0.0155, 0.013, ESTEEL))
		out.append(_bar(0, -0.002, -0.62, -1.07, 0.0115, 0.0115, ESTEEL, M, 6))
		out.append(Boxes.loft([[0, -0.63, -0.008, 0.042, 0.052], [0, -0.7, -0.006, 0.047, 0.054], [0, -0.826, -0.008, 0.038, 0.046]], EWOOD, W, 2.6, 8))
		out.append(Boxes.loft([[0, -0.82, -0.014, 0.041, 0.055], [0, -0.838, -0.014, 0.041, 0.055]], ESTEEL, M, 2.4, 8))
		out.append(Boxes.loft([[0, -0.505, -0.044, 0.012, 0.018], [0, -0.488, -0.062, 0.013, 0.012]], ESTEEL, M, 40.0, 4))
		out.append(Boxes.loft([[0, -1.105 - long, -0.048, 0.005, 0.016], [0, -1.125 - long, -0.048, 0.005, 0.016]], ESTEEL, M, 40.0, 4))
	return out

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
	return global_position + Vector3.UP * (1.1 - CROUCH_DROP * crouch) * s


func is_head(pos: Vector3) -> bool:
	return rag == null and pos.y - global_position.y > (1.38 - CROUCH_DROP * crouch) * s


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
	last_at = at
	hp -= dmg
	if at != Vector3.INF:
		_wounded(dmg, at)
	under_fire = 2.5
	_know(G.player.global_position)
	if act != null and act.name == "attack_open":
		act = null   # shot at in the open: think again (cover now looks better)
	flash = 0.1
	blast += dmg
	blast_dir = dir
	body.struck(dmg, dir, at)
	if knock > 0.0:
		if rag:
			rag.push(dir * knock)
		elif at != Vector3.INF:   # bullets: a shove it can stumble with, however many pellets there are
			var was := shoved
			shoved = (shoved + Vector3(dir.x, 0, dir.z) * knock * 0.4).limit_length(2.6)
			velocity += shoved - was
		else:
			velocity += Vector3(dir.x, 0, dir.z) * knock
			velocity.y += knock * 0.3
	Sfx.play("hit", 0.6, 0.05)
	if hp > 0.0:
		_say_hurt()
	if hp <= 0.0:
		var imp := dir * (knock * 1.5 + 2.0) + Vector3.UP * 1.5
		if at != Vector3.INF:   # shot: thrown back only from close by, otherwise it dies on its feet, stumbling
			var thrown := knock >= 2.0 and global_position.distance_to(G.player.global_position) < 4.0 and randf() < 0.75
			imp = dir * 7.0 + Vector3.UP * 1.5 if thrown else Vector3(dir.x, 0, dir.z) * (2.0 + knock * 0.35)
		die(imp)
		G.hud.hitmark(true)
	else:
		G.hud.hitmark(false)


## The bone (roughly) at a world point, while it stands.
func bone_at(at: Vector3) -> String:
	var p := vis.global_transform.affine_inverse() * at
	if p.y > 1.38:
		return "head"
	if p.y < 0.86:
		return "leg_l" if p.x < 0.0 else "leg_r"
	if absf(p.x) > 0.2:
		return "arm_l" if p.x < 0.0 else "arm_r"
	return "chest"


## What a wound does to it afterwards: a shot leg limps for good, a shot gun arm aims badly for a while.
func _wounded(dmg: float, at: Vector3) -> void:
	if gun_mi == null:   # (the dead feel nothing)
		return
	var b := rag.wound if rag else bone_at(at)
	if b.begins_with("leg") or b.begins_with("shin"):
		var i := 0 if b.ends_with("_l") else 1
		lame[i] = minf(1.0, lame[i] + dmg / 25.0)
	elif b == "arm_r" or b == "fore_r":
		arm_hurt = 5.0


func _speed() -> float:
	return float(T.speed) * (1.0 - 0.45 * maxf(lame[0], lame[1]))


func parry_hit(imp: Vector3) -> void:
	flash = 0.2
	all_dmg += minf(PARRY_DMG, maxf(hp, 0.0))
	bleed(center(), imp, 40.0)
	hp -= PARRY_DMG
	if hp <= 0.0:
		die(imp, true)
		G.hud.hitmark(true)
	else:
		_say_hurt()
		ragdoll(imp)


func die(imp: Vector3, parried := false) -> void:
	if dead:
		return
	dead = true
	G.kills += 1
	G.bounty += int(T.bounty) * (2 if parried else 1)
	Sfx.play("kill")
	G.shake(0.1)
	_release()
	remove_from_group("cowboys")
	if rag == null:
		_make_rag(imp)
	else:
		rag.push(imp)
	# this body is freed below: the voice goes on from the corpse
	vox_p.reparent(rag.torso, false)
	vox_p.position = Vector3.ZERO
	vox.reparent(rag.torso, false)
	if all_dmg > 0.0 and head_dmg / all_dmg > 0.4:
		vox.stop_voice()   # no head, no voice
		rag.burst_head(imp)
	else:
		_say("death")      # (cuts off a burning scream too)
	rag.make_corpse()
	queue_free()


## Sets it on fire (standing in flames, touched by a burning match while oily, or by another burning
## outlaw). It burns for a few seconds and then dies: the burning takes exactly what hp it has left.
func ignite() -> void:
	if dead or burn_t > 0.0:
		return
	_agony(minf(oil * 2e5, 1.0))
	Sfx.play("ignite", _vol())
	flames = _flame_fx(Vector3(0.22, 0.75, 0.14) * s)
	add_child(flames)
	flames.position = Vector3.UP * 0.95 * s
	flames.emitting = true


## The end of it, on fire or without its skin: a few seconds of running about, screaming and flailing.
func _agony(more := 0.0) -> void:
	burn_t = randf_range(2.8, 3.8) + more
	burn_dps = maxf(hp, 1.0) / burn_t
	burn_anim = 0.0
	panic = false
	burn_voice = "fire_long" if vox.pools.has("fire_long") and randf() < 0.2 else "fire"
	_say(burn_voice)
	_release()
	crouch_want = 0.0
	act = null


## The Skinner's shot: clothes, hat and skin are gone at once (flay.gd shows them being torn off) and it dies of it
## as if it burnt. gun: where they fly to. False: there is nothing to take.
func flay(gun: Vector3) -> bool:
	if not can_flay():
		return false
	skinned = true
	var to := (gun - center()).normalized()
	if has_method("knock_off"):       # a guard's plates go first
		for z: String in get("armour").keys():
			call("knock_off", z, to)
	var hat: MeshInstance3D = rag.hat_mi if rag else hat_mi
	if hat and hat.visible and hat.mesh:
		Fx.loose_hat(hat.mesh, hat.global_transform, to * 2.2 + Vector3.UP * 3.0)
		hat.visible = false
	var bare := Flay.muscle(Flay.kind_of(self)).duplicate()
	bare.gun = meshes.gun
	bare.hat = null
	meshes = bare
	for n: String in bones:
		((bones[n] as Node3D).get_child(0) as MeshInstance3D).mesh = bare[Skel.mesh_key(n)]
		if rag and rag.part.has(n):
			var mi: MeshInstance3D = (rag.part[n] as Node3D).get_child(0)
			mi.mesh = bare[Skel.mesh_key(n)]
			if n.begins_with("shin"):
				(mi.get_child(0) as MeshInstance3D).mesh = bare.foot
	if burn_t <= 0.0:
		_agony()
	return true


func can_flay() -> bool:
	return not dead and not skinned and (rag != null or collision_layer != 0)   # (the last: a zombie still in its grave)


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
		else:
			_say_hurt()


func _burn(delta: float) -> void:
	burn_t -= delta
	var dmg := minf(burn_dps * delta, maxf(hp, 0.0))
	hp -= burn_dps * delta
	all_dmg += dmg
	_scream(burn_voice, delta)
	burn_tick -= delta
	if burn_tick <= 0.0:
		burn_tick = 0.2
		if skinned:
			Fx.blood(center() + Vector3(randf_range(-0.2, 0.2), randf_range(-0.5, 0.3), randf_range(-0.2, 0.2)) * s, Vector3.DOWN, 2, 1.2, 70.0, 0.0)
		if flames:
			Fire.sim().ignite_at(global_position + Vector3.UP * 0.1, 0.5)   # oil it runs through goes up
		for c in (G.cowboys() if flames else []):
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


## Burning or panicking: when one scream ends, a breath, then the next.
func _scream(action: String, delta: float) -> void:
	if vox.is_playing():
		wail_t = randf_range(0.1, 0.4)
		return
	wail_t -= delta
	if wail_t <= 0.0:
		wail_t = 0.2   # (the limiter may say no: ask again shortly)
		_say(action)


## Is it falling, with nothing under its feet for half a metre? (Not when it jumped, and not running down a slope.)
func _tumbles() -> bool:
	if velocity.y > -1.0 or leapt or rag != null or dead or is_nan(floor_y):
		return false
	var at := global_position + Vector3.UP * 0.2
	return G.ray(at, at + Vector3.DOWN * (0.2 + 0.4 * s), WALLS).is_empty()


## Lost the ground, if only for a short drop: arms and legs flail at once and it lands as a soft ragdoll.
func tumble() -> void:
	var v := velocity
	_make_rag(Vector3.ZERO)
	rag.tumble(v)


## Knocked or walked off a roof or tower: screams once, as soon as there is only a long drop under it.
func _fall_check(at: Vector3) -> void:
	if fell or is_nan(floor_y):
		return
	var h := G.ray(at, at + Vector3.DOWN * 60.0, WALLS)
	if h.is_empty() or h.position.y < floor_y - FALL_DROP:
		fell = true
		_say("fall")


func _flame_fx(box: Vector3) -> CPUParticles3D:
	var fs := Fire.sim()
	var p := CPUParticles3D.new()
	p.amount = ceili(22 * Gfx.steady)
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


## A bullet that hurts but doesn't kill: for a second or so its body is all physics (ragdoll.gd). It stumbles, holds the
## place, and carries on if it kept its feet. False: it stays as it is (too many bodies using their muscles already).
func stagger(dir: Vector3) -> bool:
	if dead or rag or not Ragdoll.make_room():
		return false
	_make_rag(Vector3(dir.x, 0, dir.z).normalized() * 1.5)
	rag.hold = randf_range(0.7, 1.3)
	rag.kneel = false
	rag.jerk(dir)
	stagger_cd = randf_range(2.2, 3.2)
	return true


## A whole blast of shot that didn't kill: off its feet, legs swept away or thrown on its back, and slow to get up.
func _floored(dir: Vector3) -> void:
	var low := bone_at(last_at).begins_with("leg")
	var d := Vector3(dir.x, 0, dir.z).normalized()
	ragdoll(d * 1.5)
	if rag:   # (the sniper is braced)
		rag.knock_down(d, low)


func _make_rag(imp: Vector3) -> void:
	rag = Ragdoll.new()
	G.main.add_child(rag)
	rag.setup(self, imp)
	vis.visible = false
	flash = 0.0
	glint.visible = false
	collision_layer = 0
	collision_mask = 0
	aim_t = 0.0
	up_t = 0.0
	_release()
	act = null


func stand_up(pos: Vector3) -> void:
	var h := G.ray(pos + Vector3.UP, pos + Vector3.DOWN * 4.0, G.L_WORLD | G.L_PROP)
	global_position = Vector3(pos.x, h.position.y if h else G.level.ground_at(pos.x, pos.z), pos.z)
	rag = null
	vis.visible = true
	collision_layer = G.L_ENEMY
	collision_mask = G.L_WORLD | G.L_ENEMY | G.L_PROP | G.L_PLAYER
	velocity = Vector3.ZERO
	floor_y = global_position.y
	fell = false
	cd = randf_range(0.8, 1.6)
	arm_a = 0.0
	crouch = 0.0
	crouch_want = 0.0
	_apply_crouch()
	act = null
	up_t = 0.0
	body.reset()
	G.dust.push(global_position, 1.2, 1.5, 1.0)


const PARRY_DMG := 320.0          # a bullet sent back kills anyone but the sniper
const STAGGER_DMG := 8.5          # a hit this hard (one frame's pellets together) makes it stumble and hold the wound
const UP_FRONT := 0.9             # getting up off its front, off its back (s)
const UP_BACK := 1.0


## Call right after stand_up() with where the ragdoll's bones were as it ended (bone name -> global Transform3D at the
## joint; some may be missing): it gets up from that very pose, in about a second. Off its front it pushes itself up
## on its hands; off its back it sits up and rolls over a hip; then one knee, and up. Until then it doesn't walk, aim
## or shoot. An empty p does nothing: it just stands there.
func pose_from_rag(p: Dictionary) -> void:
	if dead or rag != null or not (p.has("chest") or p.has("pelvis")):
		return
	var tb: Basis = ((p.chest if p.has("chest") else p.pelvis) as Transform3D).basis.orthonormalized()
	var on_back := tb.z.y < 0.0        # (it faces -Z)
	# off its front it comes up facing where its head points, off its back where its feet point
	var head := Vector3(tb.y.x, 0, tb.y.z) * (-1.0 if on_back else 1.0)
	if head.length() > 0.2:
		yaw = atan2(-head.x, -head.z)
		rotation.y = yaw
	up_len = UP_BACK if on_back else UP_FRONT
	up_t = up_len
	aim_t = 0.0
	arm_a = 0.0
	recoil = 0.0
	crouch = 1.0
	crouch_want = 0.0
	_apply_crouch()
	body.lie(p, on_back)


## Getting up: it stays where it is (it can still be shoved, shot, burnt or knocked down again).
func _get_up(delta: float) -> void:
	up_t = maxf(0.0, up_t - delta)
	crouch = 1.0 - smoothstep(0.5, 1.0, 1.0 - up_t / up_len)
	_apply_crouch()
	aim_t = 0.0
	if is_on_floor():
		var a := minf(1.0, delta * 8.0)
		velocity.x = lerpf(velocity.x, 0.0, a)
		velocity.z = lerpf(velocity.z, 0.0, a)
	velocity.y -= 22.0 * delta
	move_and_slide()
	if is_on_floor():
		floor_y = global_position.y
		fell = false
	else:
		_fall_check(global_position + Vector3.UP * 0.3)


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


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _know(pos: Vector3) -> void:
	known_pos = pos
	known_t = _now()


func _knows() -> bool:
	return los or _now() - known_t < 6.0


## Where in its range it likes to fight; hurt outlaws hang back.
func _want() -> float:
	var rng: Vector2 = T.range
	return lerpf(rng.x + 1.0, rng.y - 1.0, keep) + (4.0 if hp < float(T.hp) * 0.35 else 0.0)


func _may_fire() -> bool:
	return G.state == "play" and is_on_floor() and _aim_slots() > 0


func _start_aim() -> void:
	aim_t = G.AIM
	pop_t = 0.14
	Sfx.play("cock", _vol())


var run_face := false     # this frame's action runs away (faces where it goes, not you)
var run_sp := 1.0
var act_max := 0.0
var pdist := 99.0


func _physics_process(delta: float) -> void:
	if dead:
		return
	if burn_t > 0.0:
		_burn(delta)
		if dead:
			return
	if rag:
		global_position = rag.torso.global_position - Vector3.UP * 1.0 * s
		_fall_check(rag.torso.global_position)
		return
	if up_t > 0.0:
		_get_up(delta)
		return
	var to := G.player.global_position - global_position
	var dist := Vector2(to.x, to.z).length() + 0.001
	pdist = dist
	wander_t -= delta
	strafe_t -= delta
	los_t -= delta
	pop_t -= delta
	under_fire -= delta
	suppress_t -= delta
	dodge_cd -= delta
	act_t += delta
	if los_t <= 0.0:
		los_t = 0.25
		_sense(dist)
	if strafe_t <= 0.0:
		strafe = -1.0 if randf() < 0.5 else 1.0
		strafe_t = randf_range(1.0, 2.5)
	if aim_t > 0.0 and not _can_shoot():   # you got behind something: lower the gun (the parry ring goes too)
		aim_t = 0.0
		cd = randf_range(0.3, 0.6)
	elif aim_t > 0.0:
		aim_t -= delta
		if aim_t <= 0.0:
			aim_t = 0.0
			shoot()
			var cdr: Vector2 = T.cd
			cd = randf_range(cdr.x, cdr.y) * maxf(0.6, 1.0 - G.main.section * 0.06)
	else:
		cd -= delta * (1.6 if suppress_t > 0.0 else 1.0)
	var move := Vector3.ZERO
	var face := Vector3(to.x, 0, to.z)
	var turn := 7.0
	var sp := _speed()
	arm_hurt -= delta
	if burn_t > 0.0:   # on fire: run wildly about, turning every so often
		aim_t = 0.0
		if wander_t <= 0.0:
			wander_t = randf_range(0.35, 0.8)
			wander_a = randf() * TAU
		move = Vector3(cos(wander_a), 0, sin(wander_a))
		face = move
		turn = 10.0
		sp *= 1.35
	elif roof:   # rooftop riflemen hold their spot and shoot
		if aim_t <= 0.0 and cd <= 0.0 and los and dist < (T.range as Vector2).y + 6.0 and _may_fire() and _can_shoot():
			_start_aim()
	else:
		_squad()
		_brain()
		move = _run(delta, to, dist)
		if act == null or act.name != "dodge":
			move = _around(move, delta)
		if run_face and move != Vector3.ZERO:
			face = move
			turn = 10.0
		sp *= run_sp
		sep_t -= delta
		if sep_t <= 0.0:
			sep_t = 0.2
			sep = _separation()
		if sep != Vector3.ZERO and not (at_cover and move == Vector3.ZERO):
			move += sep
			if move.length() > 1.0:
				move = move.normalized()
	yaw = lerp_angle(yaw, atan2(-face.x, -face.z), minf(1.0, delta * turn))
	rotation.y = yaw
	crouch = move_toward(crouch, crouch_want, delta * 4.0)
	_apply_crouch()
	if aim_t > 0.0:
		sp = 0.0
	if is_on_floor():
		var a := minf(1.0, delta * 8.0)
		velocity.x = lerpf(velocity.x, move.x * sp, a)
		velocity.z = lerpf(velocity.z, move.z * sp, a)
	velocity.y -= 22.0 * delta
	var was_floor := is_on_floor()
	var vy := velocity.y
	move_and_slide()
	if is_on_floor():
		floor_y = global_position.y
		fell = false
		leapt = false
	else:
		_fall_check(global_position + Vector3.UP * 0.3)
		if _tumbles():
			tumble()
			return
	if is_on_floor() and not was_floor and vy < -6.0:
		G.dust.push(global_position, 1.2, 1.5, 1.0)
	var hs := Vector2(velocity.x, velocity.z).length()
	if burn_t > 0.0 and is_on_wall():
		wander_t = minf(wander_t, 0.1)   # ran into something: off another way
	_headway(move, hs, delta)
	walk += hs * delta * 3.4
	if is_on_floor() and hs > 1.0 and randf() < delta * 6.0:
		Fx.burst(global_position + Vector3.UP * 0.05, 2, Color(0.9, 0.75, 0.55, 0.35), 0.5, 0.6, 0.15, {"grow": true})
	var aim_pitch := atan2((G.player.global_position.y + 1.3) - (global_position.y + (1.32 - CROUCH_DROP * crouch) * s), dist)
	var target := PI / 2 + aim_pitch if aim_t > 0.0 else (0.5 if cd < 0.6 else 0.0)
	arm_a += (target - arm_a) * minf(1.0, delta * 14.0)


## Where it wants to go, or the way round if something solid is in its path: every now and then it feels
## ahead at knee height, straight first, then further and further to the side (the same side as last time
## first, so it doesn't dither). It does not jump to get past things: see _headway().
func _around(want: Vector3, delta: float) -> Vector3:
	var l := want.length()
	detour_t -= delta
	probe_t -= delta
	if l < 0.3 or at_cover or aim_t > 0.0:
		detour_t = 0.0
		return want
	if detour_t > 0.0:
		return detour * l
	if probe_t > 0.0:
		return want
	probe_t = 0.12
	var dir := want / l
	var reach := 0.9
	if act != null and act.name == "goto_cover" and not cover.is_empty():   # its spot is right behind a wall: not past it
		reach = minf(reach, _flat((cover.via if phase == 1 else cover.pos) - global_position))
	for a in [0.0, 0.6, 1.2, 1.8]:
		for sg in ([1.0] if a == 0.0 else [round_side, -round_side]):
			var d := dir.rotated(Vector3.UP, a * sg)
			if not _walkable(global_position, global_position + d * reach):
				continue
			if a > 0.0:
				round_side = sg
				detour = d
				detour_t = 0.3
				return d * l
			return want
	return want


## Once a second: is it getting anywhere? Stuck for a second: it tries the other side. Stuck for two: it
## jumps, but only if something low enough to clear is right in front; otherwise it goes off another way.
func _headway(move: Vector3, hs: float, delta: float) -> void:
	if burn_t > 0.0 or roof or at_cover or aim_t > 0.0 or move.length() < 0.5 or not is_on_floor():
		prog_s = 0.0
		prog_d = 0.0
		return
	prog_s += delta
	prog_d += hs * delta
	if prog_s < 1.0:
		return
	stuck = stuck + 1 if prog_d < 0.35 else 0
	prog_s = 0.0
	prog_d = 0.0
	if stuck == 0:
		return
	round_side = -round_side
	strafe = -strafe
	if stuck < 2:
		return
	stuck = 0
	if _low_ahead(move.normalized()):
		velocity.y = 7.6
		leapt = true
		return
	wander_t = 1.0
	wander_a = randf() * TAU
	if act != null and act.name == "goto_cover":   # can't get there: pick another spot
		cover_bad = true


## Something solid right in front that a jump gets it over (knee to waist high, nothing above it)?
func _low_ahead(dir: Vector3) -> bool:
	var p := global_position
	var foot := false
	var gr := G.level.ground_rids()   # a slope is not an obstacle
	for y in [0.25, 0.6]:
		foot = foot or not G.ray(p + Vector3.UP * y, p + Vector3.UP * y + dir * 0.9, WALLS, gr).is_empty()
	return foot and G.ray(p + Vector3.UP * 1.2, p + Vector3.UP * 1.2 + dir * 1.4, WALLS).is_empty() \
		and G.ray(p + Vector3.UP, p + Vector3.UP * 3.0, WALLS).is_empty()


## Crouching sinks the body (the legs fold forward) and shortens the collision capsule.
func _apply_crouch() -> void:
	vis.position.y = -CROUCH_DROP * crouch * s
	cap.height = (1.85 - 0.7 * crouch) * s
	col.position.y = cap.height * 0.5


# ---------------------------------------------------------------- sensors

func _sense(dist: float) -> void:
	los = _has_los()
	if los:
		_know(G.player.global_position)
	var cam: Camera3D = G.player.cam
	var to_me := center() - cam.global_position
	var d := to_me.length()
	var look := (-cam.global_basis.z).dot(to_me / maxf(d, 0.01))
	# being aimed at: like F.E.A.R.'s soldiers it may dive out of the line of fire
	if los and aim_t <= 0.0 and not at_cover and not panic and not roof and dodge_cd <= 0.0 and d < 22.0 and look > 0.9975 and is_on_floor():
		dodge_cd = 0.8
		if randf() < 0.4:
			dodge_req = true
	# seen up close: a chance to lose its nerve, rolled once each time it comes within 5 m
	if not roof and burn_t <= 0.0 and not panic:
		if los and dist < 5.0 and look > 0.6:
			if panic_armed:
				panic_armed = false
				if randf() < PANIC_CHANCE:
					start_panic()
		elif dist > 7.0:
			panic_armed = true
	# is the cover still between us? (you walked round it, or came right up to it)
	if not cover.is_empty() and not panic and (dist < 3.0 or not _hidden(cover.pos)):
		cover_bad = true


func _has_los() -> bool:
	var from := global_position + Vector3.UP * (1.5 - CROUCH_DROP * crouch) * s
	var to := G.player.global_position + Vector3.UP * Player.EYE
	return _clear(from, to)


## Nothing solid between two points: walls, crates and barrels block, window glass doesn't (it sees and
## shoots through that).
func _clear(from: Vector3, to: Vector3) -> bool:
	var ex: Array[RID] = []
	for k in 6:
		var h := G.ray(from, to, WALLS, ex)
		if h.is_empty():
			return true
		if not h.collider is Glass:
			return false
		ex.append(h.rid)
	return false


## Where its shots start: the gun shoulder, so a barrel poking through a thin wall doesn't count as clear.
func _shoulder() -> Vector3:
	var d := G.player.global_position - global_position   # (as it stands when turned to you)
	return global_position + Vector3.UP * (1.32 - CROUCH_DROP * crouch) * s + Vector3(-d.z, 0, d.x).normalized() * 0.26 * s


## May it shoot at you right now: it sees your eyes, and the bullet's way to your chest is clear.
func _can_shoot() -> bool:
	var sh := _shoulder()
	var mid := Vector3(global_position.x, sh.y, global_position.z)
	return _has_los() and _clear(mid, sh) and _clear(sh, G.player.global_position + Vector3.UP * 1.3)


## A spot hides an outlaw if both its head (crouched) and its legs are out of your sight.
func _hidden(p: Vector3) -> bool:
	var eye := G.player.global_position + Vector3.UP * Player.EYE
	return not G.ray(eye, p + Vector3.UP * 1.0 * s, WALLS).is_empty() and not G.ray(eye, p + Vector3.UP * 0.45 * s, WALLS).is_empty()


# ---------------------------------------------------------------- goals and planning

func _best_goal() -> String:
	if panic:
		return "flee"
	if dodge_req:
		return "dodge"
	return "kill" if _knows() else "search"


func _brain() -> void:
	var g := _best_goal()
	if g == goal and act != null and not cover_bad:
		return
	var f := Engine.get_physics_frames()
	if search_frame != f:
		search_frame = f
		search_n = 0
	if search_n >= 3:   # planning may search for cover (many rays): a few outlaws per frame, the rest next
		return
	search_n += 1
	if cover_bad:
		cover_bad = false
		if not cover.is_empty():
			_mark_bad(cover.pos)
		_release()
		crouch_want = 0.0
	if advance and at_cover:   # squad order: leave this cover for one nearer you
		_release()
	goal = g
	var st := {"in_cover": at_cover and not cover.is_empty(), "known": _knows()}
	plan = []
	for gn in [g, "kill", "search"]:
		plan = Goap.plan(st, GOAL_STATE[gn], ACTIONS, _valid, _cost)
		if not plan.is_empty():
			break
	_next()


func _valid(a: Goap.Action) -> bool:
	match a.name:
		"goto_cover":
			if pdist < 3.5:
				return false   # too close for cover to help: fight
			next_cover = _find_cover(1 if advance else 0)
			if next_cover.is_empty():
				advance = false
			return not next_cover.is_empty()
		"attack_cover":
			var cv: Dictionary = cover if at_cover and not cover.is_empty() else next_cover   # the cover it is in, or is about to run to
			return cv.get("peek", Vector3.INF) != Vector3.INF
		"flee":
			return panic
		"dodge":
			return dodge_req
		"search":
			return not _knows()
	return true


func _cost(a: Goap.Action) -> float:
	match a.name:
		"attack_cover":
			return 1.0 + (3.0 if under_fire > 0.0 else 0.0)
		"attack_open":
			return 2.5 if reckless or pdist < (T.range as Vector2).x else 6.0
	return a.cost


func _next() -> void:
	act = plan.pop_front() if not plan.is_empty() else null
	act_t = 0.0
	phase = 0
	if act != null and act.name in ["attack_open", "search", "dodge"]:
		_release()
		crouch_want = 0.0


func _done() -> void:
	_next()


func _toward(p: Vector3) -> Vector3:
	var d := p - global_position
	d.y = 0.0
	var l := d.length()
	return Vector3.ZERO if l < 0.06 else d / l * minf(1.0, l * 3.0)


# ---------------------------------------------------------------- actions

func _run(delta: float, to: Vector3, dist: float) -> Vector3:
	run_face = false
	run_sp = 1.0
	if act == null:
		return Vector3.ZERO
	var u := Vector3(to.x, 0, to.z) / dist
	match act.name:
		"goto_cover":
			if phase == 0:
				if next_cover.is_empty():
					_done()
					return Vector3.ZERO
				_claim(next_cover)
				var via: Vector3 = cover.via
				act_max = (_flat(via - global_position) + _flat(cover.pos - via)) / _speed() * 1.8 + 1.5
				phase = 1 if _flat(via - cover.pos) > 0.1 else 2
			crouch_want = 0.0
			if phase == 1:   # round the corner first
				var dv: Vector3 = cover.via - global_position
				dv.y = 0.0
				if dv.length() < 0.5:
					phase = 2
				else:
					if act_t > act_max:
						cover_bad = true
					return dv.normalized()
			var d: Vector3 = cover.pos - global_position
			d.y = 0.0
			if d.length() < 0.3:
				at_cover = true
				cover_t = 0.0
				advance = false
				crouch_want = 1.0 if cover.low else 0.0
				_done()
				return Vector3.ZERO
			if act_t > act_max:
				cover_bad = true
			return _toward(cover.pos)
		"attack_cover":
			return _fire_from_cover(delta)
		"attack_open":
			if aim_t <= 0.0 and cd <= 0.0 and los and dist < (T.range as Vector2).y + 6.0 and _may_fire() and _can_shoot():
				_start_aim()
				phase = 1
			if aim_t <= 0.0 and (phase == 1 or act_t > 2.5):
				_done()
				return Vector3.ZERO
			return _open_move(u, dist)
		"search":   # go and look where it last knew you were
			run_sp = 0.85
			var d := known_pos - global_position
			d.y = 0.0
			if d.length() < 1.2 or act_t > 8.0:
				known_pos = G.player.global_position   # it hears you somewhere: try there next
				_done()
				return Vector3.ZERO
			return d.normalized()
		"dodge":   # a quick sidestep out of your sights
			if phase == 0:
				phase = 1
				dodge_dir = Vector3(-u.z, 0, u.x) * (1.0 if randf() < 0.5 else -1.0)
				if not G.ray(global_position + Vector3.UP * 0.5, global_position + Vector3.UP * 0.5 + dodge_dir * 2.5, WALLS).is_empty():
					dodge_dir = -dodge_dir
			run_sp = 2.6
			if act_t > 0.4:
				dodge_req = false
				dodge_cd = randf_range(3.0, 6.0)
				_done()
			return dodge_dir
		"flee":
			return _flee(delta)
	return Vector3.ZERO


## The old way of fighting: keep its range, strafe, come at you on a curve from its own side.
func _open_move(u: Vector3, dist: float) -> Vector3:
	var rng: Vector2 = T.range
	var want := _want()
	if wander_t > 0.0:
		return Vector3(cos(wander_a), 0, sin(wander_a))
	if not los or dist > rng.y:
		var k := known_pos - global_position
		k.y = 0.0
		var ku := k.normalized() if k.length() > 0.5 else u
		return ku.rotated(Vector3.UP, flank * clampf((dist - want) / 8.0, 0.0, 1.0))
	if dist < rng.x:
		return -u
	if absf(dist - want) > 1.5:
		return u * signf(dist - want) * 0.7 + Vector3(-u.z, 0, u.x) * strafe * 0.5
	return Vector3(-u.z, 0, u.x) * strafe


## In cover: stay hidden (crouched behind low cover) until the gun is ready, then lean out of the corner
## or stand up over the cover, aim (the glint), fire, and duck back.
func _fire_from_cover(_delta: float) -> Vector3:
	cover_t += _delta
	var spot: Vector3 = cover.pos
	var low: bool = cover.low
	match phase:
		0:
			crouch_want = 1.0 if low else 0.0
			if cd <= 0.0 and _may_fire():
				phase = 1
				act_t = 0.0
			elif act_t > 6.0:
				_done()   # think again now and then
			return _toward(spot)
		1:
			var peek: Vector3 = cover.peek
			var tgt := spot
			if peek != Vector3.INF:
				tgt = peek
			crouch_want = 0.0
			var d := tgt - global_position
			d.y = 0.0
			if d.length() < 0.3 and absf(crouch - crouch_want) < 0.1:
				if _can_shoot():
					_start_aim()
					phase = 2
				elif act_t > 1.5:
					cover_bad = true   # the way out no longer sees you
				return Vector3.ZERO
			if act_t > 2.5:
				cover_bad = true
			return _toward(tgt)
		2:
			if aim_t <= 0.0:
				phase = 3
			return Vector3.ZERO
	crouch_want = 1.0 if low else 0.0
	if _flat(spot - global_position) < 0.2:
		_done()
	return _toward(spot)


## Lost its nerve: runs screaming, arms flailing, to cover about 10 m away, cowers there, then fights on.
func start_panic() -> void:
	if panic or dead or burn_t > 0.0:
		return
	panic = true
	aim_t = 0.0
	_release()
	crouch_want = 0.0
	_say("scared")
	flail_t = 0.0
	flee_tries = 0
	_flee_target()
	act = null
	goal = ""


var flee_tries := 0
var flee_chk := Vector3.ZERO      # where it was at the last progress check
var flee_chk_t := 0.0


## Where to run: cover about 10 m away on the far side from you, or failing that 10 m straight away
## (short of any wall).
func _flee_target() -> void:
	_release()
	var away := global_position - G.player.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else global_basis.z
	var c := _find_cover(2)
	if not c.is_empty():
		_claim(c)
		flee_to = c.pos
		flee_via = c.via
	else:
		var from := global_position + Vector3.UP * 0.5
		var h := G.ray(from, from + away * 10.0, WALLS)
		flee_to = (h.position - away * 0.6) if h else from + away * 10.0
		flee_to = _level_with(flee_to)
		flee_via = flee_to
	flee_chk = global_position
	flee_chk_t = 0.0


func _flee(delta: float) -> Vector3:
	_scream("scared", delta)
	if phase == 0:
		run_face = true
		run_sp = 1.35
		var dv := flee_via - global_position
		dv.y = 0.0
		if dv.length() < 0.5:
			flee_via = flee_to
		var d := (flee_via if _flat(flee_via - flee_to) > 0.1 else flee_to) - global_position
		d.y = 0.0
		# stuck (something in the way the rays missed)? look again from here, twice at most
		flee_chk_t += delta
		if flee_chk_t > 0.6:
			var moved := _flat(global_position - flee_chk)
			flee_chk = global_position
			flee_chk_t = 0.0
			if moved < 0.5 and d.length() > 0.4:
				if not cover.is_empty():
					_mark_bad(cover.pos)
				flee_tries += 1
				if flee_tries <= 2:
					_flee_target()
					return Vector3.ZERO
				d = Vector3.ZERO   # give up and cower where it is
		if d.length() > 0.25 and act_t < 7.0:
			return d.normalized() * minf(1.0, d.length() * 2.0 + 0.2)   # slows on the last steps, stops on the spot
		phase = 1
		act_t = 0.0
		at_cover = not cover.is_empty()
		cover_t = 0.0
	crouch_want = 1.0   # cower, still (no steering: pressing on the wall would make it hop)
	if act_t > 2.5:
		panic = false
		crouch_want = 1.0 if cover.get("low", false) else 0.0
		_done()
	return Vector3.ZERO


# ---------------------------------------------------------------- cover

## Looks for a cover spot: walks rings of sample points, and from each one that it can walk to
## straight, looks towards you for a wall or crate within 2 m; the spot just behind it is cover if it
## hides a crouched outlaw from your eye. Corner cover needs a free spot beside it to lean out from;
## low cover lets it stand up to fire. mode 0: fight at its range, 1: advance (nearer you), 2: flee
## (about 10 m away, further from you).
func _find_cover(mode: int) -> Dictionary:
	var pp := G.player.global_position
	var eye := pp + Vector3.UP * Player.EYE
	var me := global_position
	var knee := Vector3.UP * 0.5
	var cur_d := _flat(me - pp)
	var want := _want()
	var center_ := me
	var r0 := 1.5
	var r1 := 9.0
	if mode == 1:
		var u := pp - me
		u.y = 0.0
		center_ = me + u.normalized() * minf(4.0, cur_d * 0.4)
		r0 = 1.0
		r1 = 6.0
	elif mode == 2:
		r0 = 6.0
		r1 = 13.0
	var others: Array = G.cowboys().filter(func(c) -> bool: return c != self)
	var best := {}
	var best_s := INF
	var a0 := randf() * TAU
	var n := 12
	var rings := 3
	var back := me - pp   # fleeing: only spots behind it as seen from you
	back.y = 0.0
	back = back.normalized() if back.length() > 0.01 else global_basis.z
	if mode == 2:   # rare, and it has to work: look harder
		n = 24
		rings = 5
	for ring in rings:
		var r := lerpf(r0, r1, (ring + 0.5) / float(rings))
		for i in n:
			var a := a0 + TAU * (i + 0.5 * ring) / n
			var q := center_ + Vector3(cos(a), 0, sin(a)) * r
			q = _level_with(q)
			var dir := pp - q
			dir.y = 0.0
			var dl := dir.length()
			if dl < 2.5:
				continue
			dir /= dl
			var h := G.ray(q + knee, q + knee + dir * 2.0, WALLS)
			if h.is_empty():
				continue
			var node: Vector3 = h.position - dir * 0.55
			node = _level_with(node)
			var dp := _flat(node - pp)
			var travel := _flat(node - me)
			var sc := travel * 0.3
			match mode:
				0:
					sc += absf(dp - want)
				1:
					if dp > cur_d - 1.5 or dp < (T.range as Vector2).x:
						continue
					sc += absf(dp - want) * 0.5
				2:
					# away from you (within 60 deg of straight back), about 10 m off
					var bn := node - pp
					bn.y = 0.0
					if dp < cur_d + 3.0 or travel < 7.0 or travel > 14.0 or bn.normalized().dot(back) < 0.5:
						continue
					sc = absf(travel - 10.0)
			for c in others:
				if _flat(c.global_position - node) < 2.2:
					sc += 5.0
			if sc >= best_s or _is_bad(node) or _taken(node, 2.0):
				continue
			var via := _route(me, node, dir)
			var direct := via == node
			if via == Vector3.INF:
				continue
			if via != node:   # the way round costs a little extra
				if mode == 2 and _flat(via - pp) < cur_d:
					continue   # never runs towards you to get round it
				sc += (_flat(via - me) + _flat(node - via) - travel) * 0.3
				if sc >= best_s:
					continue
			var gr := G.ray(node + Vector3.UP * 0.6, node + Vector3.DOWN * 1.0, WALLS)
			if gr.is_empty() or absf(gr.position.y - node.y) > 0.35:
				continue
			node.y = gr.position.y
			# hidden on the spot and a little to either side: it never stops exactly on it
			var slack := Vector3(-dir.z, 0, dir.x) * 0.35
			if not (_hidden(node) and _hidden(node + slack) and _hidden(node - slack)):
				continue
			var low := G.ray(eye, node + Vector3.UP * 1.55 * s, WALLS).is_empty() \
				and G.ray(pp + Vector3.UP * 1.3, node + Vector3.UP * 1.25 * s, WALLS).is_empty()   # and can fire over it
			var peek := node if low else _peek(node, dir, eye)
			if peek == Vector3.INF and mode != 2:
				sc += 4.0
				if sc >= best_s:
					continue
			best_s = sc
			if direct:
				via = node
			best = {"pos": node, "peek": peek, "low": low, "via": via}
	return best


## How to walk there with no navmesh: straight (returns the spot itself), or round the end of the
## cover through one waypoint beside it (returns the waypoint); Vector3.INF if neither is clear.
func _route(me: Vector3, node: Vector3, dir: Vector3) -> Vector3:
	if _walkable(me, node):
		return node
	var perp := Vector3(-dir.z, 0, dir.x)
	for w in [1.6, 2.6, 3.6]:
		for sd: Vector3 in [perp, -perp]:
			var v: Vector3 = node + sd * w
			v = _level_with(v)
			if _walkable(me, v) and _walkable(v, node):
				return v
	return Vector3.INF


## Is a straight walk from a to b clear for its body? Three knee-high rays: the middle and both sides of
## the capsule (a single thin ray slips past corners the body would catch on).
func _walkable(a: Vector3, b: Vector3) -> bool:
	var knee := Vector3.UP * 0.5
	var d := b - a
	d.y = 0.0
	if d.length() < 0.01:
		return true
	var side := Vector3(-d.z, 0, d.x).normalized() * 0.28 * s
	# hills: the rays leave the ground itself out (every slope is walkable) and, where it bends away from the
	# straight line, follow it in 2 m steps
	var steps := 1
	if G.level.terrain:
		var n2 := ceili(d.length() / 2.0)
		var y0 := G.level.ground_at(a.x, a.z)
		var y1 := G.level.ground_at(b.x, b.z)
		for n in range(1, n2):
			var k := float(n) / n2
			if absf(G.level.ground_at(a.x + d.x * k, a.z + d.z * k) - lerpf(y0, y1, k)) > 0.2:
				steps = n2
				break
	var ground := G.level.ground_rids()
	var from := a
	for n in steps:
		var to := b if n == steps - 1 else _level_with(a + d * (n + 1.0) / steps)
		if steps > 1 or G.level.terrain:
			to = _level_with(to)
		for o: Vector3 in [Vector3.ZERO, side, -side]:
			if not G.ray(from + knee + o, to + knee + o, WALLS, ground).is_empty():
				return false
		from = to
	return true


## p at the height it would stand at there: on the ground, or on the same floor if it is up on something.
func _level_with(p: Vector3) -> Vector3:
	var up := global_position.y - G.level.ground_at(global_position.x, global_position.z)
	return Vector3(p.x, G.level.ground_at(p.x, p.z) + (up if up > 0.6 or G.level.terrain == null else 0.0), p.z)


## A free spot beside corner cover (its own flank side first) from which it can see you.
func _peek(node: Vector3, dir: Vector3, eye: Vector3) -> Vector3:
	var perp := Vector3(-dir.z, 0, dir.x) * (1.0 if flank >= 0.0 else -1.0)
	var knee := Vector3.UP * 0.5
	var gun := (Vector3.UP * 1.32 + Vector3(-dir.z, 0, dir.x) * 0.26) * s
	for k in [1.0, -1.0]:
		var sd: Vector3 = perp * k
		for w in [0.9, 1.3, 1.7, 2.1]:
			var p := _level_with(node + sd * w)
			# it must see you from there and from a little short of there (it never stops exactly on the spot)
			if G.ray(node + knee, p + knee + sd * 0.3, WALLS).is_empty() and G.ray(eye, p + Vector3.UP * 1.5 * s, WALLS).is_empty() \
					and G.ray(eye, p - sd * 0.35 + Vector3.UP * 1.5 * s, WALLS).is_empty() \
					and G.ray(eye - Vector3.UP * (Player.EYE - 1.3), p - sd * 0.35 + gun, WALLS).is_empty():   # its gun clears the corner too
				return p
	return Vector3.INF


func _claim(c: Dictionary) -> void:
	cover = c
	claims[get_instance_id()] = c.pos


func _release() -> void:
	claims.erase(get_instance_id())
	cover = {}
	at_cover = false


func _taken(p: Vector3, r: float) -> bool:
	var me := get_instance_id()
	for id in claims:
		if id != me and _flat((claims[id] as Vector3) - p) < r:
			return true
	return false


func _mark_bad(p: Vector3) -> void:
	bad_spots.append([p, _now() + 6.0])


func _is_bad(p: Vector3) -> bool:
	var t := _now()
	bad_spots = bad_spots.filter(func(b) -> bool: return float(b[1]) > t)
	for b in bad_spots:
		if _flat((b[0] as Vector3) - p) < 1.0:
			return true
	return false


func _exit_tree() -> void:
	claims.erase(get_instance_id())


# ---------------------------------------------------------------- squad

## Once every half second per section: the squad shares what any of it sees, and if one of them has sat
## in cover long enough (or is further off than it wants), it is sent forward to closer cover while
## another lays down suppressing fire to keep your head down.
func _squad() -> void:
	var t := _now()
	if t < float(squad_next.get(sec, 0.0)):
		return
	squad_next[sec] = t + 0.5
	var mates: Array = G.cowboys().filter(func(c) -> bool: return c.sec == sec and c.rag == null and c.burn_t <= 0.0)
	var seen := mates.any(func(c) -> bool: return c.los)
	if seen:
		for c in mates:
			c._know(G.player.global_position)
	if mates.any(func(c) -> bool: return c.advance):
		return
	var hid: Array = mates.filter(func(c) -> bool: return c.at_cover and not c.roof and not c.panic and c.cover_t > 2.5)
	var mover: Cowboy = null
	var best_v := 2.5
	for c: Cowboy in hid:
		var v := _flat(c.global_position - G.player.global_position) - c._want()
		if c.cover_t > c.keep * 6.0 + 8.0:
			v += 3.0
		if v > best_v:
			best_v = v
			mover = c
	if mover == null:
		return
	mover.advance = true
	mover.act = null
	for c: Cowboy in hid:
		if c != mover and c.cover.get("peek", Vector3.INF) != Vector3.INF:
			c.suppress_t = 4.0
			break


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
	var hit_ := G.shot_ray(_shoulder(), tgt, G.L_WORLD | G.L_PROP, ex)   # (breaks window glass on the way; _can_shoot says the rest is clear)
	if hit_:
		_shot_trail(mz, hit_.position)
		Fx.bullet_hit(hit_, d, 0.15)
		if hit_.collider.has_method("hit"):
			hit_.collider.hit(12.0, d, hit_.position, 0.5)
		return
	if parryable and G.player.parry_t > 0.0:
		G.player.parried(self, mz)
		return
	var hspeed := Vector2(G.player.velocity.x, G.player.velocity.z).length()
	var chance: float = (T.acc - dist * 0.012 - (0.2 if hspeed > 3.0 else 0.0) - (0.0 if G.player.is_on_floor() else 0.15) - (0.25 if arm_hurt > 0.0 else 0.0))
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
			Fx.bullet_hit(h2, md, 0.15)
		Sfx.play("ricochet", 1.0, 0.05)


# ---------------------------------------------------------------- visuals

func _process(delta: float) -> void:
	shoved = Vector3.ZERO
	if dead or rag:
		blast = 0.0   # (shot while down: that isn't saved up for when it stands)
		return
	flash -= delta
	recoil *= exp(-delta * 7.0)
	if blast >= 40.0 and hp > 0.0:   # one big shotgun blast knocks them flat
		if last_at != Vector3.INF:
			_floored(blast_dir)
		else:
			ragdoll(Vector3(blast_dir.x, 0, blast_dir.z).normalized() * 7.0 + Vector3.UP * 3.5)
		blast = 0.0
		return
	stagger_cd -= delta
	if blast >= STAGGER_DMG and hp > 0.0 and stagger_cd <= 0.0 and burn_t <= 0.0 and up_t <= 0.0:
		blast = 0.0
		if stagger(blast_dir):
			return
	blast = 0.0
	if burn_t > 0.0 and flames:   # charring as it burns
		var ch := clampf(burn_anim / 3.0, 0.0, 0.8)
		for m in mis:
			m.set_instance_shader_parameter("tint", Color(0.04, 0.03, 0.025, ch))
	elif (flash > 0.0) != flashing:
		flashing = flash > 0.0
		for m in mis:
			m.set_instance_shader_parameter("tint", Color(1, 1, 1, 0.7) if flashing else Color(0, 0, 0, 0))
	if burn_t > 0.0 or panic:
		if burn_t > 0.0:
			burn_anim += delta
		flail_t += delta
	body.update(delta)
	if burn_t > 0.0 or panic:
		glint.visible = false
		return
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
