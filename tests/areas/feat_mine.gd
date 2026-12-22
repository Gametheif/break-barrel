extends RefCounted
## Set piece "mine" (scripts/feat_mine.gd). The placement check runs on any map; the rest needs a canyon with one:
##   -- --autotest --area=feat_mine --seed=5 --features=mine      (add --shot=C:/dir/mine.png for pictures)

const FM := preload("res://scripts/feat_mine.gd")


## A generator that also places set piece `fname` right after the canyon's own (unless --features already did):
## the same moment Features.place_all does it.
class Gen extends LevelGen:
	var sc: Script
	var fname := ""
	var data := {}
	var done := false

	func _outcrops(r0: int, r1: int, n: int) -> void:
		if not done:
			done = true
			for f: Dictionary in features:
				if f.name == fname:
					data = f
			if data.is_empty():
				data = sc.place(self)
		super(r0, r1, n)


## Tries 30 canyons: returns [placed, what is wrong ("" = nothing), ms].
static func try_many(sc: Script, fname: String, ch: String) -> Array:
	var placed := 0
	var bad := ""
	var t0 := Time.get_ticks_msec()
	for s in range(1, 31):
		var g: Gen
		var out := {}
		for attempt in 30:   # (as LevelGen.generate does)
			g = Gen.new()
			g.map_seed = s
			g.sc = sc
			g.fname = fname
			out = g._make(s * 101 + attempt)
			if LevelGen.validate(out.rows) == "":
				break
		if LevelGen.validate(out.rows) != "":
			bad += " seed %d: %s" % [s, LevelGen.validate(out.rows)]
		if g.data.is_empty():
			print("  INFO %s did not fit in canyon %d" % [fname, s])
			continue
		placed += 1
		var r: Rect2i = g.data.rect
		for j in out.rows.size():
			for i in LevelGen.W:
				var mine := String(out.rows[j])[i] == ch
				if mine != r.has_point(Vector2i(i, j)):
					bad += " seed %d: cell %d,%d" % [s, i, j]
				if mine and (g.res.has(Vector2i(i, j)) or g.gates.has(j)):
					bad += " seed %d: on the path or a gate" % s
	return [placed, bad, Time.get_ticks_msec() - t0]


static func find(fname: String) -> Dictionary:
	for d: Dictionary in G.level.features:
		if d.name == fname:
			return d
	return {}


## The outlaws' spots: solid ground at their feet, and room for their body (nothing solid in it).
static func bad_spots(mks: Array, base: float) -> String:
	var bad := ""
	var space: PhysicsDirectSpaceState3D = G.main.get_world_3d().direct_space_state
	for mk: Dictionary in mks:
		var s: float = Cowboy.TYPES[mk.type].s
		var pos: Vector3 = mk.pos
		var h := G.ray(pos + Vector3.UP, pos + Vector3.DOWN * 3.0, G.L_WORLD)
		if h.is_empty() or absf(h.position.y - pos.y) > 0.06:
			bad += " %s at %s: ground %s" % [mk.type, pos, h.get("position", "none")]
		var q := PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.3 * s
		cap.height = 1.85 * s
		q.shape = cap
		q.collision_mask = G.L_WORLD | G.L_PROP
		q.transform = Transform3D(Basis.IDENTITY, pos + Vector3.UP * (cap.height / 2.0 + 0.06))
		if not space.intersect_shape(q, 1).is_empty():
			bad += " %s at %s (%.1f up) is in something" % [mk.type, pos, pos.y - base]
	return bad


## Walks the real player to `to` (level distance); false if it doesn't get there in time.
static func walk(t, p: Player, to: Vector3, speed := 4.0) -> bool:
	for i in 300:
		var d := to - p.global_position
		d.y = 0.0
		if d.length() < 0.15:
			return true
		var v := d.normalized() * minf(speed, d.length() * 12.0) / 0.8     # (the player's own damping takes a fifth)
		p.velocity.x = v.x
		p.velocity.z = v.z
		await t.frames(1)
	return false


## Overlapping same-plane faces in and round the set piece.
static func flicker(t, r: Rect2i) -> Array:
	var near := Rect2(r).grow(2.0)
	var list := G.level.boxes.filter(func(x: Transform3D) -> bool: return near.has_point(Vector2(x.origin.x, x.origin.z)))
	return t.zfight(list, Rect2(r).grow(1.0), t.hills)


static func outlaws_appear(t, m, p, mks: Array) -> Array:
	var k: int = mks[0].sec
	t._clear(m)
	await t.frames(2)
	m.triggered[k] = false
	m.cleared[k] = false
	p.reset(Vector3(G.level.path_x(Level.SECTIONS[k][1] - 0.5), mks[0].pos.y, Level.SECTIONS[k][1] - 0.5))
	for i in 700:
		await t.frames(1)
		if m.pending.is_empty() and i > 20:
			break
	return [G.cowboys().size(), G.level.markers.filter(func(mk): return mk.sec == k).size()]


## The outlaws at their posts with you far away, then you at `near`: returns [holding while you were far, let go].
static func sentries(t, m, p, mks: Array, near: Vector3) -> Array:
	t._clear(m)
	var lv: Level = G.level
	var far := lv.spawn if absf(lv.spawn.z - near.z) > 25.0 else Vector3(lv.path_x(8.0), 0, 8.5)
	p.reset(far + Vector3.UP * 0.5)
	await t.frames(2)
	var all := []
	for mk: Dictionary in mks:
		all.append(m.spawn_cowboy(mk.type, mk.pos, mk.sec, mk.roof))
	await t.frames(30)
	var held := all.filter(func(c): return c.roof).size()
	for c: Cowboy in all:
		c.cd = 99.0
	p.reset(near)
	await t.frames(20)
	return [held, all.filter(func(c): return is_instance_valid(c) and not c.roof).size()]


func tests(t, m, p) -> void:
	preload("res://tests/areas/feat_bank.gd").looks_tests(t, "mine")
	if "--looks" in OS.get_cmdline_user_args():
		return
	if "--pics" in OS.get_cmdline_user_args():     # (only the pictures: with --shot=)
		return
	var res := try_many(FM, "mine", FM.CH)
	t.check("mine_placed", int(res[0]) >= 27 and res[1] == "", "placed %d of 30 canyons, %d ms%s" % [res[0], res[2], res[1]])
	var d := find("mine")
	if d.is_empty():
		print("  (no mine in this canyon: run with --seed=N --features=mine for the build checks)")
		return
	var lv: Level = G.level
	var r: Rect2i = d.rect
	var fr := FM.FB.frame(d)
	var base: float = (lv.get_node("Mine") as Node3D).global_position.y
	var up := Vector3.UP * base
	print("  INFO mine seed %d rect %s face %d section %d outlaws %d" % [lv.map_seed, r, d.face, d.sec, d.outlaws])
	var mks := lv.markers.filter(func(mk): return mk.get("feat", "") == "mine")
	t.check("mine_outlaws", mks.size() >= 3 and mks.size() <= 5 and mks.all(func(mk): return mk.sec == d.sec and Rect2(r).has_point(Vector2(mk.pos.x, mk.pos.z)))
		and mks.any(func(mk): return (FM.FB._p(fr, 0, 0, FM.AP + FM.TUN) + up).distance_to(mk.pos) < 4.5), "%d" % mks.size())
	var bs := bad_spots(mks, base)
	t.check("mine_outlaws_on_ground", bs == "", bs)
	# closed: from the chamber and the tunnel every ray that doesn't go out of the adit hits rock, within a few metres
	var leaks := []
	for from: Vector3 in [d.chamber + Vector3.UP * 1.5, d.tunnel_end + Vector3.UP * 1.5, d.jug + Vector3.UP]:
		for i in 400:
			var y := 1.0 - 2.0 * (i + 0.5) / 400.0
			var a := i * 2.399963
			var dir := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
			var h := G.ray(from, from + dir * 30.0, G.L_WORLD)
			var out := h.is_empty()
			if not out:
				out = not Rect2(r).grow(0.1).has_point(Vector2(h.position.x, h.position.z)) or h.position.y > base + 3.6
			if out:   # fine only through the adit: under its lintel, between its posts
				var df := (FM.FB._p(fr, 0, 0, FM.AP) - from).dot(fr.n) / maxf(1e-6, dir.dot(fr.n))
				var at := from + dir * df - FM.FB._p(fr, 0, 0, FM.AP)
				if dir.dot(fr.n) <= 0.0 or absf(at.dot(fr.t)) > 1.3 or at.y > base + 2.8:
					leaks.append(dir.snapped(Vector3.ONE * 0.01))
	t.check("mine_closed", leaks.is_empty(), "%d ways out %s" % [leaks.size(), leaks.slice(0, 4)])
	# headroom for the brute, and the clear width between the posts
	var low := 9.0
	for k in 20:
		var at := (d.yard as Vector3).lerp(d.tunnel_end, k / 19.0)
		var h := G.ray(at + Vector3.UP * 0.3, at + Vector3.UP * 6.0, G.L_WORLD)
		if h:
			low = minf(low, h.position.y - base)
	var thin := 9.0
	for k in 30:
		var at := (d.mouth as Vector3).lerp(d.tunnel_end, k / 30.0) + Vector3.UP * 1.2
		var h1 := G.ray(at, at + fr.t * 5.0, G.L_WORLD)
		var h2 := G.ray(at, at - fr.t * 5.0, G.L_WORLD)
		if h1 and h2:
			thin = minf(thin, h1.position.distance_to(h2.position))
	t.check("mine_tunnel_size", low >= 2.35 and thin >= 1.6, "height %.2f width %.2f" % [low, thin])
	var zf := flicker(t, r)
	t.check("mine_no_zfighting", zf[0] == 0, "%s" % [zf])
	# walk in from the yard, round the cart, to the drink at the back, which heals
	t._clear(m)
	ModMenu.god = true
	p.reset(d.yard + Vector3.UP * 0.05)
	await t.frames(5)
	var ok := true
	for to: Vector3 in [d.mouth, d.tunnel_end, d.chamber, FM.FB._p(fr, 0, 0, FM.AP + 6.2) + up]:
		ok = ok and await walk(t, p, to)
	p.hp = 50.0
	ok = ok and await walk(t, p, d.jug)
	for i in 10:
		await t.get_tree().process_frame
	t.check("mine_walk_in", ok and absf(p.global_position.y - base) < 0.1, "at %s, wanted %s" % [p.global_position, d.jug])
	t.check("mine_drink", p.hp > 50.0, "hp %.0f" % p.hp)
	# the outlaws come with their section and hold the mine; the yard's sentries let go when you come near
	var got: Array = await outlaws_appear(t, m, p, mks)
	t.check("mine_outlaws_appear", got[0] == got[1], "%d of the section's %d" % got)
	var yard := mks.filter(func(mk): return (mk.pos - fr.c).dot(-fr.n) < FM.AP).size()
	var let: Array = await sentries(t, m, p, mks, d.yard)
	t.check("mine_sentries_let_go", let == [mks.size(), yard], "held %d of %d, let go %d of the %d in the yard" % [let[0], mks.size(), let[1], yard])
	t._clear(m)
	await t.frames(2)
	# the red barrel in the chamber gets the outlaws round it
	var hit := []
	for mk in mks:
		if (mk.pos - fr.c).dot(-fr.n) > FM.AP + 5.5:
			var c: Cowboy = m.spawn_cowboy(mk.type, mk.pos, mk.sec, true)
			c.cd = 99.0
			hit.append(c)
	p.reset(d.yard)
	await t.frames(5)
	var br: Barrel = d.barrels[0]
	br.hit(50.0, Vector3.ZERO, br.global_position, 0.0)
	await t.frames(5)
	t.check("mine_barrel_ambush", hit.size() == 2 and hit.all(func(c): return not is_instance_valid(c) or c.dead or c.rag != null))
	ModMenu.god = false
	t._clear(m)
	await t.frames(2)


static func look(t, p, from: Vector3, at: Vector3) -> void:
	ModMenu.fly = true
	p.reset(from)
	await t.frames(2)
	t._look(p, at)


func shots(t, m, p, path: String) -> void:
	var d := find("mine")
	if d.is_empty():
		return
	ModMenu.god = true
	var fr := FM.FB.frame(d)
	var F := func(u: float, y: float, dd: float) -> Vector3: return FM.FB._p(fr, u, y, dd)
	await preload("res://tests/areas/feat_bank.gd").studio(t, m, p, d, [["s_front", F.call(0.6, 1.9, -3.4), F.call(0, 2.6, 3)], ["s_left", F.call(-3.0, 1.7, -1.4), F.call(0.4, 1.3, 3)],
		["s_right", F.call(3.0, 1.7, -1.4), F.call(-0.4, 1.3, 3)], ["s_mouth", F.call(0.2, 1.7, 1.2), F.call(0, 1.6, 8)], ["s_end", F.call(0.3, 1.8, 5.6), F.call(-0.1, 1.2, 9)],
		["s_cart", F.call(0.95, 1.6, 6.3), F.call(0, 0.6, 7.55)], ["s_a", F.call(2.0, 1.8, 6.5), F.call(-1.6, 1.0, 9.6)], ["s_b", F.call(-2.0, 1.8, 6.5), F.call(1.6, 1.0, 9.6)],
		["s_out", F.call(0.7, 1.7, 9.4), F.call(-0.2, 1.3, 4)], ["s_tools", F.call(1.2, 1.2, 1.0), F.call(2.4, 0.6, 2.8)], ["s_tools2", F.call(-1.2, 1.2, 1.0), F.call(-2.4, 0.6, 2.8)], ["s_high", F.call(4.0, 10.5, -4.5), F.call(0, 3.0, 6)]], path)
	if "--looks" in OS.get_cmdline_user_args():
		return
	var up := Vector3.UP * (G.level.get_node("Mine") as Node3D).global_position.y
	var P := func(u: float, y: float, dd: float) -> Vector3: return FM.FB._p(fr, u, y, dd) + up
	for v: Array in [["front", P.call(0.6, 0.2, -2.6), P.call(0, 2.0, 3)], ["left", P.call(-3.2, 0.1, -1.0), P.call(0.4, 1.3, 3)], ["right", P.call(3.2, 0.1, -1.0), P.call(-0.4, 1.3, 3)],
			["high", P.call(3.0, 5.5, -3.5), P.call(0, 2.0, 4)], ["mouth", P.call(0, 0, 2.2), P.call(0, 1.3, 8)], ["tunnel_end", P.call(0.3, 0, 5.8), P.call(-0.1, 1.0, 9)],
			["chamber_a", P.call(2.0, 0, 6.6), P.call(-1.5, 1.0, 9.4)], ["chamber_b", P.call(-2.0, 0, 6.6), P.call(1.5, 1.0, 9.4)], ["out", P.call(0.7, 0, 9.3), P.call(-0.2, 1.3, 4)],
			["ceiling", P.call(-1.8, 0, 9.0), P.call(1.0, 3.4, 6.5)], ["top", P.call(0, 13, -2), P.call(0, 5, 6)]]:
		await look(t, p, v[1], v[2])
		await t._snap(path, v[0], func(): pass, 12)
	for mk in G.level.markers.filter(func(mk): return mk.get("feat", "") == "mine"):
		var c: Cowboy = m.spawn_cowboy(mk.type, mk.pos, mk.sec, true)
		c.cd = 99.0
	await look(t, p, P.call(0.3, 0, -1.5), P.call(0, 1.4, 5))
	await t._snap(path, "held", func(): pass, 25)
	await look(t, p, P.call(0.2, 0, 4.6), P.call(0, 1.2, 9))
	await t._snap(path, "ambush", func(): pass, 25)
	ModMenu.fly = false
	ModMenu.god = false
	t._clear(m)
