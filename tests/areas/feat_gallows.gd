extends RefCounted
## Set piece "gallows" (scripts/feat_gallows.gd). The placement check runs on any map; the rest needs a canyon with one:
##   -- --autotest --area=feat_gallows --seed=5 --features=gallows      (add --shot=C:/dir/g.png for pictures; --pics: only those)

const FG := preload("res://scripts/feat_gallows.gd")
const MT := preload("res://tests/areas/feat_mine.gd")     # the helpers both set pieces' tests use


func tests(t, m, p) -> void:
	preload("res://tests/areas/feat_bank.gd").looks_tests(t, "gallows")
	if "--looks" in OS.get_cmdline_user_args():
		return
	if "--pics" in OS.get_cmdline_user_args():
		return
	var res := MT.try_many(FG, "gallows", FG.CH)
	t.check("gallows_placed", int(res[0]) >= 27 and res[1] == "", "placed %d of 30 canyons, %d ms%s" % [res[0], res[2], res[1]])
	var d := MT.find("gallows")
	if d.is_empty():
		print("  (no gallows in this canyon: run with --seed=N --features=gallows for the build checks)")
		return
	var lv: Level = G.level
	var r: Rect2i = d.rect
	var base: float = (lv.get_node("Gallows") as Node3D).global_position.y
	var up := Vector3.UP * base
	print("  INFO gallows seed %d rect %s face %d section %d outlaws %d" % [lv.map_seed, r, d.face, d.sec, d.outlaws])
	var mks := lv.markers.filter(func(mk): return mk.get("feat", "") == "gallows")
	t.check("gallows_outlaws", mks.size() >= 3 and mks.size() <= 4 and mks[0].type == "brute" and absf(mks[0].pos.y - base - FG.H) < 0.01
		and mks.all(func(mk): return mk.sec == d.sec and Rect2(r).has_point(Vector2(mk.pos.x, mk.pos.z))), "%d" % mks.size())
	var bs := MT.bad_spots(mks, base)
	t.check("gallows_outlaws_on_ground", bs == "", bs)
	var zf := MT.flicker(t, r)
	t.check("gallows_no_zfighting", zf[0] == 0, "%s" % [zf])
	# up the steps on foot (no jump), behind the trapdoor, then down through it and out from under the deck
	ModMenu.god = true
	p.reset(d.foot + Vector3.UP * 0.05)
	await t.frames(5)
	var ok: bool = await MT.walk(t, p, d.top)
	t.check("gallows_steps", ok and absf(p.global_position.y - base - FG.H) < 0.08, "at %s, wanted %s" % [p.global_position, d.top])
	ok = await MT.walk(t, p, d.behind_trap)
	t.check("gallows_deck", ok and absf(p.global_position.y - base - FG.H) < 0.05, "at %s" % p.global_position)
	ok = await MT.walk(t, p, d.trap, 2.0)
	await t.frames(40)
	var down: float = p.global_position.y - base
	ok = await MT.walk(t, p, d.under_out)
	t.check("gallows_trapdoor", down < 0.1 and ok, "fell to %.2f, out at %s" % [down, p.global_position])
	# shots pass under the deck between the posts
	var c: Vector3 = d.trap - Vector3.UP * (FG.H - 1.0)
	var n: Vector3 = FG.FB.frame(d).n
	var side: Vector3 = FG.FB.frame(d).t * 0.4
	t.check("gallows_open_under", G.ray(c + side + n * 1.6, c + side - n * 1.7, G.SHOT_MASK).is_empty())
	# the hangman sees you on the ground in front, and stays up there; the others let go of their posts
	var let: Array = await MT.sentries(t, m, p, mks, d.front)
	t.check("gallows_sentries_let_go", let == [mks.size(), mks.size() - 1], "held %d of %d, let go %d" % [let[0], mks.size(), let[1]])
	var hang: Array = G.cowboys().filter(func(b): return b.type == "brute")
	# (from clear spots all over the ground in front, but for those hidden by things standing on the road)
	var saw := 0
	var spots := 0
	var blind := []
	for dd: float in [0.3, -1.0, -2.5, -4.0]:
		for u: float in [-3.0, -1.5, 0.0, 1.5, 3.0]:
			var at: Vector3 = lv.on_ground(FG.FB._p(FG.FB.frame(d), u, 0, dd))
			if not G.ray(at + Vector3.UP * 4.0, at + Vector3.UP * 0.3, G.L_WORLD | G.L_PROP).is_empty():
				continue
			spots += 1
			p.global_position = at
			if hang[0]._can_shoot():
				saw += 1
			else:
				var h := G.ray(hang[0]._shoulder(), at + Vector3.UP * 1.3, G.L_WORLD | G.L_PROP)     # what is in the way
				var x: Vector3 = h.position - up - FG.FB.frame(d).c if h else Vector3.ZERO
				if h and x.dot(-n) < 0.0:
					spots -= 1
					continue
				blind.append("%s: %s" % [Vector2(u, dd), Vector3(x.dot(FG.FB.frame(d).t), x.y, -x.dot(n)).snapped(Vector3.ONE * 0.01) if h else "its eyes"])
	t.check("gallows_hangman", hang.size() == 1 and hang[0].roof and hang[0].global_position.y > base + FG.H - 0.1 and spots >= 5 and saw >= spots * 0.6,
		"sees you from %d of %d spots, not from %s" % [saw, spots, blind])
	var got: Array = await MT.outlaws_appear(t, m, p, mks)
	t.check("gallows_outlaws_appear", got[0] == got[1], "%d of the section's %d" % got)
	ModMenu.god = false
	t._clear(m)
	await t.frames(2)


func shots(t, m, p, path: String) -> void:
	var d := MT.find("gallows")
	if d.is_empty():
		return
	ModMenu.god = true
	var fr := FG.FB.frame(d)
	var up := Vector3.UP * (G.level.get_node("Gallows") as Node3D).global_position.y
	var D: float = fr.D
	var s := signf(((d.foot as Vector3) - fr.c).dot(fr.t))
	var P := func(u: float, y: float, dd: float) -> Vector3: return FG.FB._p(fr, u * s, y, dd) + up
	var F := func(u: float, y: float, dd: float) -> Vector3: return FG.FB._p(fr, u * s, y, dd)
	await preload("res://tests/areas/feat_bank.gd").studio(t, m, p, d, [["s_front", F.call(0.5, 1.8, -4.0), F.call(-0.4, 2.2, 4)], ["s_steps", F.call(5.2, 1.8, -0.3), F.call(0.2, 1.8, 4)],
		["s_deck", F.call(0.2, 4.0, D - 0.6), F.call(-1.6, 3.4, D - 2.4)], ["s_noose", F.call(-0.3, 4.1, D - 3.3), F.call(-1.0, 4.2, D - 1.7)], ["s_under", F.call(-3.2, 1.4, 0.8), F.call(0.2, 1.4, D - 0.8)],
		["s_trap", F.call(0.3, 3.3, D - 3.0), F.call(-1.3, 2.1, D - 1.5)], ["s_bench", F.call(1.8, 1.5, -0.2), F.call(0.3, 0.3, D - 3.6)], ["s_coffin", F.call(3.6, 1.6, 0.6), F.call(2.0, 0.2, D - 2.4)],
		["s_back", F.call(2.5, 2.4, D + 3.6), F.call(-0.6, 1.8, D - 1.0)], ["s_high", F.call(4.0, 6.5, -2.5), F.call(-0.3, 1.8, 4)]], path)
	if "--looks" in OS.get_cmdline_user_args():
		return
	var views := [["front", P.call(0.3, 0.2, -3.0), P.call(-0.5, 2.0, 4)], ["steps", P.call(4.2, 0.3, 0.3), P.call(-0.5, 1.8, 4)], ["far", P.call(-5.0, 0.3, -1.5), P.call(0, 2.0, 4)],
			["high", P.call(3.0, 5.5, -2.5), P.call(-0.3, 1.8, 4)], ["deck", (d.top as Vector3), P.call(-3.5, 2.8, D - 2.2)], ["under", P.call(-2.2, 0, 1.0), P.call(0.5, 1.2, D)]]
	for v: Array in views:
		await MT.look(t, p, v[1], v[2])
		await t._snap(path, v[0], func(): pass, 12)
	for mk in G.level.markers.filter(func(mk): return mk.get("feat", "") == "gallows"):
		var c: Cowboy = m.spawn_cowboy(mk.type, mk.pos, mk.sec, true)
		c.cd = 99.0
	await MT.look(t, p, P.call(0.8, 0, -3.0), P.call(-0.5, 2.0, 4))
	await t._snap(path, "held", func(): pass, 20)
	ModMenu.fly = false
	ModMenu.god = false
	t._clear(m)
