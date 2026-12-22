extends RefCounted
## Outlaw camp set piece (scripts/feat_camp.gd).
## The generator check runs on any map; the build checks and pictures need a canyon that has the camp:
##   -- --autotest --area=feat_camp --seed=5 --features=camp   (add --shot=C:/dir/camp.png for pictures)

const FC := preload("res://scripts/feat_camp.gd")
const TT := preload("res://tests/areas/feat_train.gd")   # its helpers
const FW := preload("res://tests/areas/feat_waterfall.gd")   # weigh()


func tests(t, m, p) -> void:
	var t0 := Time.get_ticks_msec()
	var pr := TT.probe(FC, "camp", FC.CH)
	t.check("camp_placed", pr[0] >= 27 and pr[1] == "", "placed %d of 30 %s %dms %s" % [pr[0], pr[2], Time.get_ticks_msec() - t0, pr[1]])
	# every size, both ways round, with different contents, on a bare floor
	var bad_ := []
	for k in FC.SIZES.size() * 2:
		var sz: Vector2i = FC.SIZES[k / 2]
		var dd := {"name": "camp", "rect": Rect2i(Vector2i(10, 20), sz), "side": 1 if k % 2 else -1, "head": 1 if k % 4 < 2 else -1, "variant": k / 2, "seed": 100 + k}
		var be := TT.bench(FC, dd)
		await t.frames(3)
		for e in TT.stands("camp", be[0]):
			bad_.append("%s: %s" % [sz, e])
		var zf: Array = t.zfight(be[1])
		if zf[0] > 0:
			bad_.append("%s: same-plane faces %s" % [sz, zf[1]])
		var pts: Array = [dd.way_in, dd.edge]
		pts.append_array(dd.round)
		for i in pts.size() - 1:
			for s in 9:
				var q: Vector3 = (pts[i] as Vector3).lerp(pts[i + 1], s / 8.0)
				if not TT.room(q + Vector3.UP * 200.0):
					bad_.append("%s: no way through at %s" % [sz, q])
					break
		be[0].queue_free()
		await t.frames(2)
	t.check("camp_all_sizes", bad_.is_empty(), "%d camps %s" % [FC.SIZES.size() * 2, bad_])

	var d := TT.data("camp")
	if d.is_empty():
		print("  (no camp in this canyon: run with --seed=N --features=camp for the build checks)")
		return
	print("INFO camp seed %d: rect %s side %d head %d outlaws %d" % [G.level.map_seed, d.rect, d.side, d.head, d.outlaws])
	FW.weigh(t, "camp", d)
	TT.planes(t, d)
	var base := TT.ground(d.edge)
	# in from the road, up to the fire, round its open side and out again
	var way: Array = [d.way_in, d.edge]
	way.append_array(d.round)
	way.append_array([d.edge, d.way_in])
	var w := await TT.walk(t, way, base)
	t.check("camp_walk_through", w.ok and w.top < 0.2, str(w))
	# the wagon stops a shot at chest height and at the legs' height of someone behind it
	var o := FC.frame(d)
	var side := o.basis.x
	var at: Vector3 = d.wagon
	var chest := G.ray(at + side * 1.1 + Vector3.UP * 1.3, at - side * 1.1 + Vector3.UP * 1.3, G.L_WORLD)
	var low := G.ray(at + side * 1.1 + Vector3.UP * 0.65, at - side * 1.1 + Vector3.UP * 0.65, G.L_WORLD)
	t.check("camp_wagon_cover", not chest.is_empty() and not low.is_empty())
	var kegs := 0
	var sunk := 0
	for b: Node3D in p.get_tree().get_nodes_in_group("barrels"):
		if Rect2(d.rect).has_point(Vector2(b.global_position.x, b.global_position.z)):
			kegs += 1
			sunk += 1 if absf(b.global_position.y - base - 0.45) > 0.08 else 0
	t.check("camp_barrels", kegs >= 2 and sunk == 0, "barrels=%d not standing=%d" % [kegs, sunk])
	var fl: Array = G.level.get_children().filter(func(n: Node) -> bool: return n is FC.Flames)
	t.check("camp_fire", fl.size() == 1 and fl[0].light.global_position.distance_to((d.fire as Vector3) + Vector3.UP * 0.6) < 0.05)
	var bad := TT.stands("camp")
	var n: int = G.level.markers.filter(func(mk): return mk.get("feat", "") == "camp").size()
	t.check("camp_outlaws_stand", bad.is_empty() and n >= 4 and n <= 6, "outlaws=%d %s" % [n, bad])
	await TT.spawn_test(t, m, p, d, d.way_in)


func shots(t, m, p, path: String) -> void:
	var d := TT.data("camp")
	if d.is_empty():
		return
	var base := Vector3.UP * TT.ground(d.edge)
	var o := FC.frame(d)
	var hx := (d.rect as Rect2i).size.x / 2.0
	var hz := (d.rect as Rect2i).size.y / 2.0
	var f: Vector3 = o.affine_inverse() * (d.fire as Vector3)
	f.y = 0.0
	G.hud.visible = false
	ModMenu.fly = true
	for v in [
			["road", Vector3(hx + 3.0, 0.6, 0.5), Vector3(-0.5, 0.8, 0)],
			["high", Vector3(hx + 1.5, 3.6, -hz + 0.5), Vector3(-0.6, 0.3, 0.3)],
			["fire", f + Vector3(1.7, -0.4, -0.7), f + Vector3(0, 0.55, 0)],
			["wagon", Vector3(hx - 1.6, 0.0, -hz + 1.9), Vector3(-hx + 1.2, 1.2, 0.4)],
			["tail", Vector3(-hx + 2.3, 0.0, hz - 0.9), Vector3(-hx + 1.2, 1.2, 0.8)],
			["bed", f + Vector3(0.9, 0.2, 0.2), Vector3(hx - 0.8, 0.0, f.z + 1.0)],
			["front", Vector3(-hx + 2.6, 0.1, -2.6), Vector3(-hx + 1.2, 1.2, -0.6)],
			["stores", Vector3(-hx + 2.6, 0.0, hz - 1.9), Vector3(-hx + 0.8, 0.5, hz - 0.5)],
			["rifles", Vector3(hx - 3.0, -0.2, hz - 2.3), Vector3(hx - 2.55, 0.6, hz - 0.55)],
			["tents", Vector3(0.6, 0.1, -0.9), Vector3(hx - 1.8, 0.7, hz - 1.4)]]:
		TT.look(p, o * (v[1] as Vector3) + base, o * (v[2] as Vector3) + base, o * Vector3(minf(v[1].x, hx - 0.5), v[1].y, v[1].z) + base)
		await t._snap(path, "camp_" + v[0], func(): pass, 12)
	for mk in G.level.markers.filter(func(mk): return mk.get("feat", "") == "camp"):
		var c: Cowboy = m.spawn_cowboy(mk.type, mk.pos, mk.sec, true)
		c.cd = 999.0
	TT.look(p, o * Vector3(hx + 2.5, 1.0, -1.0) + base, o * Vector3(-0.3, 0.7, 0) + base, o * Vector3(hx - 0.2, 1.0, -1.0) + base)
	await t._snap(path, "camp_gang", func(): pass, 20)
	ModMenu.fly = false
	G.hud.visible = true
	t._clear(m)