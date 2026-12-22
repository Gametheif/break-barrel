extends RefCounted
## Train robbery set piece (scripts/feat_train.gd).
## The generator check runs on any map; the build checks and pictures need a canyon that has the train:
##   -- --autotest --area=feat_train --seed=5 --features=train   (add --shot=C:/dir/train.png for pictures)
## walk(), stands(), look() and probe() are shared with feat_camp.gd.

const FT := preload("res://scripts/feat_train.gd")


## The generator with the feature in it: as the canyon's own (picked or forced), or else as the game would place it
## at worst, second, after one of the other set pieces.
class Probe extends LevelGen:
	var script_: Script
	var fname := ""
	var got := {}

	func _tower_section(r0: int, r1: int) -> void:      # (the last step before the set pieces)
		super(r0, r1)
		if fname in Features.pick(map_seed):
			return
		var row := mh - 3
		start = Vector2i(spine[row], row)
		var others := Features.ALL.filter(func(n: String) -> bool: return n != fname)
		Features.script_of(others[map_seed % others.size()]).place(self)
		got = script_.place(self)

	func own() -> Dictionary:
		for d: Dictionary in features:
			if d.name == fname:
				return d
		return got

## Places the feature in 30 canyons. Returns [placed, first problem, sizes as text].
static func probe(sc: Script, fname: String, ch: String) -> Array:
	var placed := 0
	var bad := ""
	var sizes := {}
	for s in range(1, 31):
		var lg := Probe.new()
		lg.script_ = sc
		lg.fname = fname
		lg.map_seed = s
		var out := lg._make(s * 101)
		var why := LevelGen.validate(out.rows)
		if why != "":
			bad = "seed %d: %s" % [s, why]
		var got := lg.own()
		if got.is_empty():
			continue
		placed += 1
		var r: Rect2i = got.rect
		var key := "%dx%d" % [r.size.x, r.size.y]
		if not sizes.has(key):
			sizes[key] = []
		sizes[key].append(s)
		var n := 0
		for j in out.rows.size():
			for i in LevelGen.W:
				var mine := String(out.rows[j])[i] == ch
				if mine != r.has_point(Vector2i(i, j)):
					bad = "seed %d: cells and rect differ" % s
				if mine and (lg.res.has(Vector2i(i, j)) or lg.gates.has(j)):
					bad = "seed %d: on the path or a wall row" % s
				n += 1 if mine else 0
		if n != r.get_area() or r.position.x < 2 or r.end.x > LevelGen.W - 2:
			bad = "seed %d: rect %s" % [s, r]
	return [placed, bad, str(sizes)]


static func data(fname: String) -> Dictionary:
	if G.level:
		for d: Dictionary in G.level.features:
			if d.name == fname:
				return d
	return {}


## Height of the ground at p (the set piece may stand on a hill).
static func ground(p: Vector3) -> float:
	var h := G.ray(p + Vector3.UP * 1.0 + Vector3.UP * 20.0, p + Vector3.DOWN * 20.0, G.L_WORLD)
	return h.position.y if h else 0.0


## Walks a body the size of the player along the points (x, z), with gravity; returns how it went:
## {"ok", "at", "top" (highest it stood)}.
static func walk(t, way: Array, base: float) -> Dictionary:
	var c := CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	c.add_child(cs)
	c.collision_layer = 0
	c.collision_mask = G.L_WORLD | G.L_PROP
	c.position = Vector3(way[0].x, base + 0.1, way[0].z)
	G.main.add_child(c)
	var top := -99.0
	var ok := true
	var at := Vector3.ZERO
	for k in range(1, way.size()):
		var goal: Vector3 = way[k]
		var there := false
		for i in 160:
			await t.frames(1)
			var d := Vector3(goal.x - c.global_position.x, 0, goal.z - c.global_position.z)
			if d.length() < 0.15:
				there = true
				break
			var v := d.normalized() * 3.5
			c.velocity = Vector3(v.x, c.velocity.y - 0.4, v.z)
			c.move_and_slide()
			top = maxf(top, c.global_position.y - maxf(base, G.level.ground_at(c.global_position.x, c.global_position.z)))   # (the road outside may be higher)
		if not there:
			ok = false
			break
	at = c.global_position
	c.queue_free()
	return {"ok": ok, "at": at.snapped(Vector3.ONE * 0.01), "top": snappedf(top, 0.01)}


## Outlaws of the feature that don't stand on something solid with room for their body ([] = all fine).
static func stands(fname: String, lv: Level = null) -> Array:
	var bad := []
	var space: PhysicsDirectSpaceState3D = G.main.get_world_3d().direct_space_state
	if lv == null:
		lv = G.level
	for mk: Dictionary in lv.markers:
		if mk.get("feat", "") != fname:
			continue
		var at: Vector3 = lv.global_position + (mk.pos as Vector3)
		var s: float = Cowboy.TYPES[mk.type].s
		var q := PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.32 * s
		cap.height = 1.85 * s
		q.shape = cap
		q.collision_mask = G.L_WORLD | G.L_PROP
		q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (0.925 * s + 0.06))
		var hit := space.intersect_shape(q, 1)
		var floor_ := G.ray(at + Vector3.UP * 0.3, at + Vector3.DOWN * 0.3, G.L_WORLD)
		if not hit.is_empty() or floor_.is_empty() or absf(floor_.position.y - at.y) > 0.1:
			bad.append("%s at %s: %s" % [mk.type, (mk.pos as Vector3).snapped(Vector3.ONE * 0.1), "in a wall" if hit else "no floor"])
		if mk.sec != Level.section_of_row(mk.pos.z):
			bad.append("section")
	return bad


## Builds the feature on a bare floor high over the map, so every size of it can be checked on any map.
## Returns [level, its boxes]; free the level afterwards.
static func bench(sc: Script, d: Dictionary) -> Array:
	var lv := Level.new()
	lv.position = Vector3(0, 200, 0)
	G.main.add_child(lv)
	lv.body = StaticBody3D.new()
	lv.body.collision_layer = G.L_WORLD
	lv.body.collision_mask = 0
	lv.add_child(lv.body)
	var bs := BoxShape3D.new()
	bs.size = Vector3(60, 1, 60)
	lv._shape(bs, Vector3(15, -0.5, 25))
	var bx := ChunkBoxes.new()
	bx.keep = true
	var glow := ChunkBoxes.new()
	sc.build(lv, d, bx, glow)
	bx.add(Vector3(15, -0.5, 25), Vector3(60, 1, 60), Color.WHITE)
	return [lv, bx.kept]


## Is there room for a person standing at p?
static func room(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	q.shape = cap
	q.collision_mask = G.L_WORLD | G.L_PROP
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.94)
	return G.main.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## No two box faces in the same plane, anywhere on the map.
static func planes(t, d: Dictionary) -> void:
	var zf: Array = t.zfight(G.level.boxes, Rect2(0, 0, G.level.mw, G.level.mh), t.hills)
	t.check(d.name + "_no_zfighting", zf[0] == 0, "same-plane faces=%d of %d boxes" % [zf[0], G.level.boxes.size()])
	for e in zf[1]:
		print("  ZF ", e)


## The section's outlaws appear; the feature's own hold their spots until you come near, then the ones that
## don't hold start to walk.
static func spawn_test(t, m, p, d: Dictionary, near: Vector3) -> void:
	var mks: Array = G.level.markers.filter(func(mk): return mk.get("feat", "") == d.name)
	t._clear(m)
	await t.frames(2)
	p.reset(Vector3(near.x, near.y + 60.0, near.z))     # far off (above: out of everyone's sight)
	var was := ModMenu.fly
	ModMenu.fly = true
	for mk in mks:
		m.spawn_cowboy(mk.type, mk.pos, mk.sec, mk.roof)
	for c in G.cowboys():
		c.cd = 99.0
	p.global_position += Vector3(30, 0, 0)
	await t.frames(40)
	var still: bool = G.cowboys().all(func(c): return c.roof)
	var upright: int = G.cowboys().filter(func(c): return c.is_on_floor()).size()
	p.global_position = near + Vector3.UP * 20.0
	await t.frames(20)
	var held: int = G.cowboys().filter(func(c): return c.roof).size()
	var want: int = mks.filter(func(mk): return mk.hold).size()
	t.check(d.name + "_outlaws_wake", still and upright == mks.size() and held == want, "outlaws=%d standing=%d waiting=%s holding=%d/%d" % [mks.size(), upright, still, held, want])
	ModMenu.fly = was
	t._clear(m)
	await t.frames(2)


## Puts the (flying) player's eye near pos, looking at t; pulled in towards rom if something is in the way.
static func look(p, pos: Vector3, at: Vector3, from: Vector3) -> void:
	var up := Vector3.UP * Player.EYE
	var h := G.ray(from + up, pos + up, G.L_WORLD | G.L_PROP)
	if h:
		pos = (h.position as Vector3) - up + (from - pos).normalized() * 0.45
	p.reset(pos)
	var dir: Vector3 = at - (pos + Vector3.UP * Player.EYE)
	p.yaw = atan2(-dir.x, -dir.z)
	p.rotation.y = p.yaw
	p.pitch = atan2(dir.y, Vector2(dir.x, dir.z).length())
	p.cam.rotation.x = p.pitch


func tests(t, m, p) -> void:
	preload("res://tests/areas/feat_bank.gd").looks_tests(t, "train")
	if "--looks" in OS.get_cmdline_user_args():
		return
	var t0 := Time.get_ticks_msec()
	var pr := probe(FT, "train", FT.CH)
	t.check("train_placed", pr[0] >= 27 and pr[1] == "", "placed %d of 30 %s %dms %s" % [pr[0], pr[2], Time.get_ticks_msec() - t0, pr[1]])
	# every size, both ways round, on a bare floor
	var bad_ := []
	for vi in FT.VARIANTS.size():
		var v: Array = FT.VARIANTS[vi]
		var way_ := 1 if vi % 2 else -1
		var dd := {"name": "train", "rect": Rect2i(10, 20, v[0], v[1]), "side": way_, "head": 1 if vi % 4 < 2 else -1, "variant": vi, "cars": v[2], "seed": 100 + vi}
		var be := bench(FT, dd)
		await t.frames(3)
		for e in stands("train", be[0]):
			bad_.append("%d: %s" % [vi, e])
		var zf: Array = t.zfight(be[1])
		if zf[0] > 0:
			bad_.append("%d: same-plane faces %s" % [vi, zf[1]])
		if vi == 0:
			var go := await walk(t, [dd.door_out, dd.ramp_foot, dd.inside], 200.0)
			if not go.ok:
				bad_.append("ramp %s" % go)
		be[0].queue_free()
		await t.frames(2)
	t.check("train_all_sizes", bad_.is_empty(), "%d sizes %s" % [FT.VARIANTS.size(), bad_])

	var d := data("train")
	if d.is_empty():
		print("  (no train in this canyon: run with --seed=N --features=train for the build checks)")
		return
	print("INFO train seed %d: rect %s side %d head %d cars %s" % [G.level.map_seed, d.rect, d.side, d.head, d.cars])
	planes(t, d)
	var base := ground(d.ramp_foot)
	var o := FT.frame(d)
	var z: float = (o.affine_inverse() * (d.box as Vector3)).z
	# from the road up the ramp, to the bottle, through and out of the far door if there is room
	var way := [d.door_out, d.ramp_foot, d.inside, o * Vector3(0.05, 0, z + 0.9), d.inside]
	if (d.rect as Rect2i).size.x >= 5:
		way.append(o * Vector3(-1.75, 0, z))
	var w := await walk(t, way, base)
	t.check("train_boxcar_walk_in", w.ok and absf(w.top - FT.FL) < 0.12, str(w))
	var roof := G.ray((d.roof as Vector3) + Vector3.UP, (d.inside as Vector3), G.L_WORLD)
	t.check("train_roof", roof and absf(roof.position.y - base - FT.ROOF_Y) < 0.05, "at %s" % roof.get("position", "none"))
	var room := G.ray((d.inside as Vector3) + Vector3.UP * 0.1, (d.inside as Vector3) + Vector3.UP * 5.0, G.L_WORLD)
	t.check("train_headroom", room and room.position.y - base - FT.FL > 2.1, "ceiling %s" % room.get("position", "none"))
	var bad := stands("train")
	var n: int = G.level.markers.filter(func(mk): return mk.get("feat", "") == "train").size()
	t.check("train_outlaws_stand", bad.is_empty() and n >= 4 and n <= 5, "outlaws=%d %s" % [n, bad])
	await spawn_test(t, m, p, d, d.door_out)


func shots(t, m, p, path: String) -> void:
	var d := data("train")
	if d.is_empty():
		return
	var base := Vector3.UP * ground(d.ramp_foot)
	var o := FT.frame(d)
	var L := float((d.rect as Rect2i).size.y)
	var zl: float = (o.affine_inverse() * (d.loco as Vector3)).z
	var zb: float = (o.affine_inverse() * (d.box as Vector3)).z
	var flat_o := Transform3D(o.basis, Vector3(o.origin.x, 0, o.origin.z))
	var views := []
	for v in [["face", Vector3(3.6, 1.7, zl + 5.2), Vector3(0, 1.35, zl + 0.7)], ["loco", Vector3(4.6, 1.8, zl + 0.8), Vector3(0, 1.3, zl)], ["gear", Vector3(2.2, 0.9, zl + 0.6), Vector3(0.4, 0.75, zl - 0.2)],
			["cab", Vector3(2.4, 2.1, zl - 3.4), Vector3(0, 1.5, zl - 1.3)], ["top", Vector3(3.0, 4.6, zl + 3.0), Vector3(0, 1.5, zl)], ["long", Vector3(9.5, 2.6, 1.0), Vector3(0, 1.0, -0.5)],
			["box", Vector3(5.2, 1.9, zb + 0.8), Vector3(0, 1.8, zb)], ["rear", Vector3(3.6, 2.2, -L / 2.0 - 1.6), Vector3(0, 1.0, -L / 2.0 + 2.6)], ["inside", Vector3(0.2, 2.35, zb + 0.9), Vector3(-0.15, 1.2, zb - 1.9)],
			["inside2", Vector3(0.1, 2.4, zb - 0.9), Vector3(-0.1, 1.3, zb + 2.0)], ["high", Vector3(5.5, 6.5, -L / 2.0 - 1.0), Vector3(0, 0.8, 0)], ["logs", Vector3(1.9, 1.5, L / 2.0 + 1.2), Vector3(0, 0.3, L / 2.0 - 0.7)]]:
		views.append([v[0], flat_o * (v[1] as Vector3), flat_o * (v[2] as Vector3)])
	await preload("res://tests/areas/feat_bank.gd").studio(t, m, p, d, views, path)
	if "--looks" in OS.get_cmdline_user_args():
		return
	ModMenu.fly = true
	for mk in G.level.markers.filter(func(mk): return mk.get("feat", "") == "train"):
		var c: Cowboy = m.spawn_cowboy(mk.type, mk.pos, mk.sec, true)
		c.cd = 999.0
	for v in [
			["side", Vector3(8.5, 1.2, 0.5), Vector3(0, 1.2, 0)],
			["front", Vector3(3.4, 0.3, L / 2.0 + 1.0), Vector3(0, 1.4, zl)],
			["rear", Vector3(3.8, 1.0, -L / 2.0 - 0.6), Vector3(0, 1.4, zb)],
			["door", Vector3(4.0, 0, zb - 0.6), Vector3(0, 1.7, zb)],
			["inside", Vector3(0.1, FT.FL, zb + 0.9), Vector3(-0.1, 1.1, zb - 2.0)],
			["inside2", Vector3(0.1, FT.FL, zb - 0.9), Vector3(-0.1, 1.2, zb + 2.0)],
			["loco", Vector3(2.3, 0.2, zl + 0.6), Vector3(0, 1.4, zl)],
			["cab", Vector3(2.1, 0.5, zl - 2.9), Vector3(0, 1.4, zl - 1.4)],
			["high", Vector3(4.5, 5.0, -L / 2.0 + 0.5), Vector3(0, 0.6, 0)]]:
		var pos: Vector3 = v[1]
		look(p, o * pos + base, o * (v[2] as Vector3) + base, o * Vector3(minf(pos.x, 2.2), minf(pos.y, 3.5), clampf(pos.z, -L / 2.0 + 1.0, L / 2.0 - 0.5)) + base)
		await t._snap(path, "train_" + v[0], func(): pass, 12)
	ModMenu.fly = false
	t._clear(m)
