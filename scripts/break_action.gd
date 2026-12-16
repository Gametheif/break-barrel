class_name BreakAction
extends Node3D
## One first-person break-action shotgun (data from Guns.LIST[i].action) and its reload.
##
## A reload goes the way the real thing does:
##   1. the gun is tipped towards you and the lever is thrown (top lever pushed right, side lever down,
##      rotary underlever swung aside...), and the barrels fall open on the hinge pin
##   2. as the barrels swing open the ejectors kick: the fired hulls pop out of the chambers, up and back
##      past your right shoulder, and land and roll on the floor (unfired shells stay in)
##   3. the left hand brings fresh shells up (two at a time between the fingers, or one) and pushes them in
##   4. the barrels are swung up and snap shut, the lever springs back
##   5. on hammer guns the thumb draws back each hammer that fell
## Only the empty chambers are reloaded, so a part-fired gun reloads faster. Hulls are real little
## rigid bodies that land and stay in the world.
##
## Per-gun state lives in the player's gun dictionary: "ch" (per chamber 0 empty, 1 loaded, 2 fired),
## "cock" (per hammer), "reload" (seconds left), "rtot" (total) and "plan".

const T_OPEN := 0.3     # lever thrown and barrels fallen open
const T_POP := 0.19     # when the fired hulls pop: the barrels are most of the way open
const T_TRIP := 0.42    # one trip of the left hand
const T_CLOSE := 0.24
const T_COCK := 0.22
const MAX_HULLS := 40
const HAND_ROLL := 1.05

static var hulls: Array = []

var a: Dictionary
var muzzle_z := 0.0
var frame: MeshInstance3D
var barrels: Node3D
var extractor: Node3D
var lever: Node3D
var hammers: Array = []         # Node3D per hammer
var chamber_shells: Array = []  # Node3D per chamber (children of the extractor)
var hand: Node3D
var hand_shells: Array = []     # one shell node per chamber, shown in the hand during its trip
var flash: MeshInstance3D
var hand_k := 0.0               # 0..1: how much the left hand is busy (the pan goes down)


func build(g: Dictionary, mat: Material) -> void:
	a = g.action
	muzzle_z = g.muzzle.z
	frame = _mesh(self, a.frame, Vector3.ZERO, mat)
	barrels = Node3D.new()
	barrels.position = a.hinge
	add_child(barrels)
	_mesh(barrels, a.barrels, a.hinge, mat)
	extractor = Node3D.new()
	barrels.add_child(extractor)
	var bore: float = a.bore
	var sl: float = a.shell
	# the extractor leg: a plate between the chambers that rides out with the shells
	var cs: Array = a.chambers
	var mid := Vector3.ZERO
	for c: Vector3 in cs:
		mid += c
	mid /= cs.size()
	if cs.size() > 1:
		_mesh(extractor, [[mid.x, mid.y, Guns.ZB - 0.012, 0.01, 0.01, 0.034, Guns.CASE, Boxes.METAL]], a.hinge, mat)
	for i in cs.size():
		var sh := _mesh(null, Guns.shell(sl, bore, a.hulls[i]), Vector3.ZERO, mat)
		var n := Node3D.new()
		n.position = (cs[i] as Vector3) - (a.hinge as Vector3)
		n.add_child(sh)
		extractor.add_child(n)
		chamber_shells.append(n)
	var lv: Dictionary = a.lever
	lever = Node3D.new()
	lever.position = lv.pivot
	add_child(lever)
	_mesh(lever, lv.boxes, lv.pivot, mat)
	for hm: Dictionary in a.hammers:
		var hn := Node3D.new()
		hn.position = hm.pivot
		add_child(hn)
		_mesh(hn, hm.boxes, hm.pivot, mat)
		hammers.append(hn)
	hand = Node3D.new()
	hand.visible = false
	add_child(hand)
	_mesh(hand, Guns.HAND, Vector3.ZERO, mat)
	for i in cs.size():
		var hs := _mesh(hand, Guns.shell(sl, bore, a.hulls[i]), Vector3.ZERO, mat)
		hs.visible = false
		hand_shells.append(hs)
	flash = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.05, 0.12)
	flash.mesh = bm
	flash.material_override = Fx.glow_mat(Color(1.2, 0.8, 0.35), true)
	flash.position = g.muzzle + Vector3(0, 0, -0.08)
	flash.visible = false
	add_child(flash)


func _mesh(parent: Node, boxes: Array, origin: Vector3, mat: Material) -> MeshInstance3D:
	var l := []
	for b: Array in boxes:
		var c := b.duplicate()
		c[0] = float(c[0]) - origin.x
		c[1] = float(c[1]) - origin.y
		c[2] = float(c[2]) - origin.z
		l.append(c)
	var mi := MeshInstance3D.new()
	mi.mesh = Boxes.mesh(l)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if parent:
		parent.add_child(mi)
	return mi


# ---------------------------------------------------------------- state

## Keep the chamber list in step with the ammo count (anything may set "ammo" directly, e.g. a reset):
## the first chambers in firing order are the fired ones.
func sync(s: Dictionary, mag: int) -> void:
	if not s.has("ch") or (s.ch as Array).size() != mag:
		s.ch = []
		s.ch.resize(mag)
		s.ch.fill(1)
		s.cock = []
		s.cock.resize(hammers.size())
		s.cock.fill(true)
	var live := (s.ch as Array).count(1)
	if live != int(s.ammo) and float(s.reload) <= 0.0:
		for i in mag:
			s.ch[i] = 2 if i < mag - int(s.ammo) else 1
		if int(s.ammo) == mag:
			s.cock.fill(true)


## Fire the next loaded barrel: returns its chamber index (or -1). Its hammer falls.
func fire(s: Dictionary) -> int:
	var i := (s.ch as Array).find(1)
	if i < 0:
		return -1
	s.ch[i] = 2
	s.ammo = int(s.ammo) - 1
	for h in hammers.size():
		if int(a.hammers[h].chamber) == i:
			s.cock[h] = false
	return i


## Where the flash and shot leave from, for chamber i (gun space).
func muzzle_of(i: int) -> Vector3:
	var c: Vector3 = a.chambers[maxi(i, 0)]
	return Vector3(c.x, c.y, muzzle_z)


## Work out the reload: which chambers get shells, in how many trips. Returns its length in seconds.
func plan(s: Dictionary) -> float:
	var need := []
	for i in (s.ch as Array).size():
		if int(s.ch[i]) != 1:
			need.append(i)
	var trips := []
	for t: Array in a.trips:
		var tt := t.filter(func(i: int) -> bool: return need.has(i))
		if not tt.is_empty():
			trips.append(tt)
	var cock := []
	for h in hammers.size():
		if not s.cock[h]:
			cock.append(h)
	var eject_t := T_POP
	var load_t := T_OPEN + 0.1
	var close_t := load_t + trips.size() * T_TRIP
	var total := close_t + T_CLOSE + (T_COCK if not cock.is_empty() else 0.06)
	s.plan = {"trips": trips, "cock": cock, "eject": eject_t, "load": load_t, "close": close_t, "total": total}
	return total


## Run what happens between reload time t0 and t1 (seconds since the reload began): sounds, hulls
## thrown out, shells going into the chambers.
func events(s: Dictionary, t0: float, t1: float) -> void:
	var p: Dictionary = s.plan
	var at := func(t: float) -> bool: return t0 < t and t <= t1
	if at.call(0.02):
		Sfx.play("break_open", 0.8)
	if at.call(p.eject):
		var n := 0
		for i in (s.ch as Array).size():
			if int(s.ch[i]) == 2:
				_throw_hull(i, n)
				s.ch[i] = 0
				n += 1
		if n > 0:
			Sfx.play("hull", 0.7)
	for k in (p.trips as Array).size():
		if at.call(float(p.load) + (k + 0.68) * T_TRIP):
			for i: int in p.trips[k]:
				if int(s.ch[i]) != 1:
					s.ch[i] = 1
					s.ammo = int(s.ammo) + 1
			Sfx.play("shell_in", 0.8)
	if at.call(float(p.close) + 0.11):
		Sfx.play("break_close", 0.9)
	for k in (p.cock as Array).size():
		if at.call(float(p.close) + T_CLOSE + T_COCK * (0.5 + 0.4 * k / maxf(1.0, (p.cock as Array).size() - 1.0)) * 0.9):
			s.cock[p.cock[k]] = true
			Sfx.play("cock", 0.7)


## A reload ended (finished, or cut short by changing guns): whatever is still empty stays empty.
func finish(s: Dictionary, done: bool) -> void:
	if done:
		for i in (s.ch as Array).size():
			if int(s.ch[i]) != 1:
				s.ch[i] = 1
		s.cock.fill(true)
		s.ammo = (s.ch as Array).size()
	hand.visible = false
	hand_k = 0.0


# ---------------------------------------------------------------- animation

## Pose everything for reload time t (or t < 0: not reloading) and the per-gun state.
func animate(s: Dictionary, t: float) -> void:
	var ch: Array = s.ch
	var opened := 0.0
	var lever_k := 0.0
	var pose_k := 0.0
	var flick := 0.0
	var jolt := 0.0
	var cock_draw := {}   # hammer -> 0..1 drawn back
	var in_hand := -1     # trip being carried
	var trip_p := 0.0
	var p: Dictionary = s.get("plan", {})
	if t >= 0.0 and not p.is_empty():
		var close_t: float = p.close
		lever_k = smoothstep(0.0, 0.09, t) if t < close_t + 0.11 else 0.0
		opened = _ease_out_back(clampf((t - 0.05) / (T_OPEN - 0.05), 0.0, 1.0))
		if t > close_t:
			opened = 1.0 - pow(clampf((t - close_t) / 0.11, 0.0, 1.0), 2.0)
		pose_k = smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(close_t + 0.06, float(p.total), t))
		# the kick of the ejector springs goes through the gun
		var kt := t - float(p.eject)
		flick = exp(-kt * 25.0) * 0.12 if kt > 0.0 else 0.0
		var jt := t - (close_t + 0.11)
		jolt = exp(-jt * 22.0) * sin(jt * 40.0) if jt > 0.0 else 0.0
		var load_t: float = p.load
		if t > load_t - 0.1 and t < close_t + 0.05:
			in_hand = clampi(floori((t - load_t) / T_TRIP), 0, (p.trips as Array).size() - 1)
			trip_p = clampf((t - load_t) / T_TRIP - in_hand, 0.0, 1.0)
		hand_k = smoothstep(float(p.load) - 0.25, float(p.load), t) * (1.0 - smoothstep(close_t, close_t + 0.2, t))
		var cs: Array = p.cock
		for k in cs.size():
			var c0 := close_t + T_CLOSE + T_COCK * 0.4 * k / maxf(1.0, cs.size() - 1.0)
			cock_draw[cs[k]] = clampf((t - c0) / (T_COCK * 0.55), 0.0, 1.0)
	else:
		hand_k = 0.0
	# whole gun: tipped towards you and over to the left so the breech shows, a flick of the
	# wrist to drop hulls, a jolt as it shuts
	var e := pose_k
	transform = Transform3D(Basis(Vector3.UP, 0.5 * e) * Basis(Vector3.BACK, 0.1 * e) * Basis(Vector3.RIGHT, 0.05 * e + 0.5 * flick + 0.05 * jolt),
		Vector3(-0.09 * e, 0.025 * e + 0.03 * flick, 0.0))
	var lv: Dictionary = a.lever
	lever.basis = Basis(lv.axis, float(lv.angle) * lever_k)
	barrels.basis = Basis(Vector3.RIGHT, -float(a.open) * opened)
	var sl: float = a.shell
	extractor.position = Vector3(0, 0, sl * 0.32 * smoothstep(0.45, 1.0, clampf(opened, 0.0, 1.0)))
	for i in ch.size():
		(chamber_shells[i] as Node3D).visible = int(ch[i]) != 0
	for h in hammers.size():
		var down := 0.0 if s.cock[h] else 1.0
		if cock_draw.has(h):
			down = 1.0 - smoothstep(0.0, 1.0, cock_draw[h])
		(hammers[h] as Node3D).basis = Basis(Vector3.RIGHT, -0.55 * down)
	_pose_hand(s, in_hand, trip_p)


## The left hand on trip k at progress q: up from below to behind the chambers, push the shells in,
## back down for the next ones.
func _pose_hand(s: Dictionary, k: int, q: float) -> void:
	hand.visible = hand_k > 0.01
	for hs: MeshInstance3D in hand_shells:
		hs.visible = false
	if not hand.visible:
		return
	var low := Transform3D(Basis(Vector3.RIGHT, 0.3) * Basis(Vector3.UP, -0.3), Vector3(-0.1, -0.36, -0.05))
	if k < 0:
		hand.transform = low
		return
	var p: Dictionary = s.plan
	var trip: Array = p.trips[k]
	var sl: float = a.shell
	var bx := barrels.transform * extractor.transform
	var mid := Vector3.ZERO
	for i: int in trip:
		mid += a.chambers[i]
	mid /= trip.size()
	var rim := bx * (mid - (a.hinge as Vector3))     # where the shells' rims end up
	var back := bx.basis.z.normalized()
	# the hand turned about the shells' axis so the forearm hangs down to the left, out of the view
	var hb := bx.basis * Basis(Vector3.BACK, -HAND_ROLL)
	var aim := Transform3D(hb, rim + back * (sl * 1.15) + Vector3(0, 0.012, 0))
	var push := Transform3D(hb, rim)
	var xf: Transform3D
	if q < 0.45:
		var u := smoothstep(0.0, 1.0, q / 0.45)
		xf = low.interpolate_with(aim, u)
	elif q < 0.7:
		xf = aim.interpolate_with(push, smoothstep(0.0, 1.0, (q - 0.45) / 0.25))
	else:
		xf = push.interpolate_with(low, smoothstep(0.0, 1.0, (q - 0.7) / 0.3))
	hand.transform = xf
	if q < 0.68:
		for i: int in trip:
			var hs: MeshInstance3D = hand_shells[i]
			hs.visible = true
			hs.position = Basis(Vector3.BACK, HAND_ROLL) * ((a.chambers[i] as Vector3) - mid)
			(chamber_shells[i] as Node3D).visible = false


static func _ease_out_back(x: float) -> float:
	var c := 1.4
	var y := x - 1.0
	return 1.0 + (c + 1.0) * y * y * y + c * y * y


# ---------------------------------------------------------------- hulls

## A fired hull leaves chamber i: ejectors throw it back over your shoulder, otherwise it drops out.
func _throw_hull(i: int, n: int) -> void:
	var node: Node3D = chamber_shells[i]
	var gx := node.global_transform
	var sc := gx.basis.get_scale().x
	var h := RigidBody3D.new()
	h.collision_layer = 0
	h.collision_mask = G.L_WORLD | G.L_PROP
	h.mass = 0.03
	h.continuous_cd = true   # small and fast: never tunnel through the floor
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.35
	pm.friction = 0.7
	h.physics_material_override = pm
	h.linear_damp = 0.15
	h.angular_damp = 1.2
	h.contact_monitor = true
	h.max_contacts_reported = 1
	h.body_entered.connect(func(_b: Node):   # a brass-and-paper clink as it lands and bounces
		if h.linear_velocity.length() > 0.8:
			Sfx.play("hull", clampf(h.linear_velocity.length() * 0.12, 0.15, 0.5), 0.05, randf_range(0.9, 1.15)))
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	var sl: float = a.shell
	var bore: float = a.bore
	bs.size = Vector3(bore, bore, sl) * sc
	cs.shape = bs
	cs.position = Vector3(0, 0, -sl * 0.5 * sc)
	h.add_child(cs)
	var l := []
	for b: Array in Guns.shell(sl, bore, a.hulls[i]):
		var c := b.duplicate()
		for j in 6:
			c[j] = float(c[j]) * sc
		l.append(c)
	var mi := MeshInstance3D.new()
	mi.mesh = Boxes.mesh(l)
	mi.material_override = G.mat
	h.add_child(mi)
	G.main.add_child(h)
	h.global_transform = Transform3D(gx.basis.orthonormalized(), gx.origin)
	var cam := get_viewport().get_camera_3d()
	var up := cam.global_basis.y if cam else Vector3.UP
	var right := cam.global_basis.x if cam else Vector3.RIGHT
	var back := gx.basis.z.normalized()
	var pv: Vector3 = G.player.velocity if G.player else Vector3.ZERO
	# popped out by the ejector: up and back past the right shoulder, a little different each time,
	# so the hulls arc through the view and land beside you
	h.linear_velocity = back * randf_range(1.6, 2.4) + up * randf_range(2.0, 2.8) + right * randf_range(0.8, 1.4) + right * 0.25 * n + pv
	h.angular_velocity = Vector3(randf_range(-14, 14), randf_range(-6, 6), randf_range(-14, 14))
	hulls.append(h)
	while hulls.size() > MAX_HULLS:
		var old = hulls.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	h.get_tree().create_timer(40.0).timeout.connect(func():
		if is_instance_valid(h):
			hulls.erase(h)
			h.queue_free())
