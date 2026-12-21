extends RefCounted
## Pictures of the Coach Gun (gun 2): held, close from three sides, open and being loaded.
##   --area=coach_gun --shot=C:/path/x.png --seed=6
const GUN := 1

func shots(t, m, p, path: String) -> void:
	var lv: Level = G.level
	ModMenu.god = true
	var z: float = lv.mh * 0.72
	p.reset(lv.on_ground(Vector3(lv.path_x(z), 0, z)))
	p.select(GUN)
	await t.frames(50)
	await t._snap(path, "coach_held", func(): pass, 4)
	var s: Dictionary = p.guns[GUN]
	s.ammo = 0
	s.ch = [2, 2]
	s.cock = [false, false]
	var v: BreakAction = p.views[GUN]
	v.sync(s, Guns.LIST[GUN].mag)
	p.start_reload()
	p.hold_reload = true
	for ph in [["open", float(s.plan.eject) - 0.01], ["load", float(s.plan.load) + BreakAction.T_TRIP * 0.52]]:
		s.reload = s.rtot - ph[1]
		await t.frames(4)
		await t._snap(path, "coach_" + ph[0], func(): pass, 3)
	p.hold_reload = false
	v.finish(s, true)
	s.reload = 0.0
	s.ammo = 2
	v.sync(s, 2)
	s.cock = [true, false]   # one hammer drawn, one fallen on its pin
	v.animate(s, -1.0)
	# turned about in front of the camera
	p.set_physics_process(false)
	p.set_process(false)
	for a in [["left", Vector3(0.12, 1.35, 0.0)], ["right", Vector3(0.12, -1.35, 0.0)], ["top", Vector3(0.95, 0.35, 0.0)], ["butt", Vector3(0.5, 0.75, 0.0)]]:
		await t._snap(path, "coach_" + a[0], func():
			var b: Basis = Basis(Vector3.RIGHT, a[1].x) * Basis(Vector3.UP, a[1].y)
			p.vm.transform = Transform3D(b.scaled(Vector3.ONE * 0.72), Vector3(0, 0.0, -0.42) - b * Vector3(0, 0, -0.1) * 0.72), 4)
	s.cock = [true, true]
	p.set_physics_process(true)
	p.set_process(true)
	ModMenu.god = false