extends RefCounted
## Stains, trickles, bullet holes and hits, smoke (fx.gd, marks.gd, liquid.gd). Pictures, in Low as the owner plays:
##   GODOT --path . --rendering-method gl_compatibility --rendering-driver opengl3 -- --autotest --area=effects --pics --gfx=1 --shot=C:/x/fx.png

func tests(t, m, p) -> void:
	if "--pics" in OS.get_cmdline_user_args():   # only the pictures
		return
	await t.frames(2)
	# every wall a bullet can hit has a kind, and leaves a hole
	var seen := {}
	var w := _walls()
	for k: String in w:
		var at: Array = w[k]
		var h := G.ray(at[0] + at[1] * 1.5, at[0] - at[1] * 1.5, G.L_WORLD | G.L_PROP)
		if h:
			var had := Marks.of("hole").shown().size()
			Fx.bullet_hit(h, -at[1])
			seen[k] = [Fx.surface(h)[0], Marks.of("hole").shown().size() - had]
	t.check("effects_walls_marked", seen.size() >= 2 and seen.keys().all(func(k: String) -> bool: return seen[k] == [k, 1]), str(seen))
	# only so many are kept, the newest
	var id := 0
	for i in Gfx.holes + 7:
		id = Marks.of("hole").add(Vector3(5, 0, 5), Vector3.UP, Vector3.RIGHT, Vector3.ONE * 0.1, Marks.SAND)
	var ids := Marks.of("hole").shown()
	t.check("effects_marks_limit", ids.size() == Gfx.holes and id in ids, "%d of %d" % [ids.size(), Gfx.holes])
	# an outlaw that misses, or shoots at something, marks it too: the whole of shoot() with a wall in the way
	Marks.of("hole").free()
	p.reset(Vector3(11.5, 0, 66.5))
	var c: Cowboy = m.spawn_cowboy("gunslinger", Vector3(11.5, 0, 60.5), 1, false)
	c.cd = 99.0
	c.T = c.T.duplicate()
	c.T.acc = -9.0   # (always misses)
	await t.frames(3)
	for k in 12:
		c.shoot()
	t.check("effects_outlaw_shots_mark", Marks.of("hole").shown().size() > 0, "holes %d" % Marks.of("hole").shown().size())
	t._clear(m)
	# blood on a wall draws one trickle, longer and longer, not a string of blots
	var lq := Liquid.sim()
	lq.clear()
	Marks.of("blood").free()
	var a: Array = w.values()[0]
	lq.add(a[0] + a[1] * 0.2, -a[1] * 2.0, 0.0085)
	var len := 0.0
	var top := INF
	for k in 200:
		await t.get_tree().physics_frame
		for i in lq.P.size():
			if lq.S[i] == 1:
				top = a[0].y if top == INF else top
				len = maxf(len, a[0].y - lq.P[i].y)
	var marks := Fx.splats.size()
	t.check("effects_trickle", len > 0.12 and marks >= 2 and marks < 12, "ran %.2f m in %d marks" % [len, marks])
	lq.clear()
	# every trickle comes out of a stain that is there, also when old stains make room for new ones
	Marks.of("blood").free()
	for k in 6:
		Fx.blood(a[0] + a[1] * 0.7 + Vector3.UP * 0.3, -a[1], 14, 5.0, 25.0, 0.5)
	await t.frames(150)
	var bl := Marks.of("blood")
	var runs := _loose(bl)
	var root: int = bl.kids.keys().min() if bl.kids.size() > 0 else 0
	var first := maxi(bl.ids.find(root), 0)
	var its: Array = bl.kids.get(root, []).duplicate()
	for k in Gfx.stains - bl.next + first + 1:   # (the first stain with a trickle goes, the rest stay)
		Fx.splat(Vector3(5, 0, 5), Vector3.UP, 0.2)
	await t.frames(60)
	var after := _loose(bl)
	t.check("effects_trickles_joined", runs[0] > 5 and runs[1] == 0 and after[0] > 0 and after[1] == 0 and not bl.has(root) and not its.any(bl.has), "runs %d loose %d, later %d loose %d" % (runs + after))
	lq.clear()


## [trickles on show, those whose stain is gone]
func _loose(bl: Marks) -> Array:
	var n := 0
	var bad := 0
	for id: int in bl.shown():
		var root := bl.roots[bl.ids.find(id)]
		if root >= 0:
			n += 1
			bad += 0 if bl.has(root) else 1
	return [n, bad]


## One spot on a wall of each kind, and the way it faces: {kind: [point, normal]}.
func _walls() -> Dictionary:
	var lv: Level = G.level
	var out := {}
	for j in range(lv.mh - 3, 2, -1):
		for i in range(1, lv.mw - 1):
			for dx in [-1, 1]:
				var open := true
				for k in range(1, 5):
					var q := Vector2i(i + dx * k, j)
					open = open and lv.ch(q.x, q.y) == "." and lv.ch(q.x, q.y + 1) in [".", "g"] and lv.ch(q.x, q.y - 1) in [".", "g"]
				if not open:
					continue
				var from := Vector3(i + 0.5 + dx * 2.0, lv.ground_at(i + 0.5 + dx * 2.0, j + 0.5) + 1.45, j + 0.5)
				var h := G.ray(from, from - Vector3(dx * 3.0, 0, 0), G.L_WORLD | G.L_PROP)
				if h and h.collider == lv.body and absf(h.normal.x) > 0.9:
					var kind: String = Fx.surface(h)[0]
					if kind != "cactus" and not out.has(kind):
						out[kind] = [h.position, h.normal]
	return out


func shots(t, m, p, path: String) -> void:
	ModMenu.god = true
	var w := _walls()
	print("WALLS ", w)
	for k: String in w:
		var at: Array = w[k]
		_face(p, at, 2.4)
		p.select(1)
		await t.frames(40)
		await t._snap(path, "hit_%s_a" % k, func(): _fire(p, 1), 5)
		await t._snap(path, "hit_%s_b" % k, func(): pass, 14)
		await t._snap(path, "hit_%s_c" % k, func(): pass, 100)
		var side: Vector3 = Vector3.UP.cross(at[1]) * 0.2
		for q in 5:   # blood against it, close by
			Fx.blood(at[0] + at[1] * 0.7 + side * (q - 2) + Vector3.UP * 0.35, -at[1] + Vector3.UP * 0.1, 14, 5.0, 25.0, 0.5)
		_face(p, at, 1.5)
		await t._snap(path, "run_%s_a" % k, func(): pass, 45)
		await t._snap(path, "run_%s_b" % k, func(): pass, 300)
	var lv: Level = G.level
	p.reset(lv.on_ground(Vector3(11.5, 0, 66.5)))
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.pitch = -0.1
	p.cam.rotation.x = p.pitch
	for q in 60:   # more stains on one stretch of ground than Low could show before
		Fx.splat(lv.on_ground(Vector3(9.0 + (q % 10) * 0.5, 0, 61.0 + (q / 10) * 0.5)), Vector3.UP, 0.4, Vector3.FORWARD)
	await t.frames(10)
	await t._snap(path, "stains", func(): pass, 3)
	Marks.of("blood").free()
	for n in [3, 11, 30, 60]:
		await t._snap(path, "boom_%d" % n, func():
			if n == 3:
				G.explode(lv.on_ground(Vector3(11.5, 0, 58.5)) + Vector3.UP * 0.5), n)
	ModMenu.god = false


func _face(p, at: Array, dist: float) -> void:
	var n: Vector3 = at[1]
	p.reset(G.level.on_ground(at[0] + n * dist))
	p.yaw = atan2(n.x, n.z)
	p.rotation.y = p.yaw
	p.pitch = -0.08
	p.cam.rotation.x = p.pitch


func _fire(p, gun: int) -> void:
	p.switch_t = 0.0
	p.guns[gun].ammo = 2
	p.guns[gun].cool = 0.0
	p.fire()
