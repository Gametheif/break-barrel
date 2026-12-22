extends RefCounted
## The player's guns, the loading hand, the pan and the boot: checks and pictures.
##   --area=guns --shot=C:/path/x.png --seed=6 [--only=0,2] [--no-hands]
## Pictures per gun: held, left / right / top / muzzle side views, open, being loaded. Then the pan and the boot.
## Prints TRIS (triangles drawn for each gun) and COVER (how much of the screen the held gun hides).

const NAMES := ["quad", "coach", "tremor", "cinder", "kindling", "skinner"]
const MAX_TRIS := 12000
## Where things sit on each gun. The models may change, these may not.
const FIXED := [
	{"hinge": Vector3(0, -0.036, -0.168), "muzzle": Vector3(0, 0.012, -0.62), "open": 0.62},
	{"hinge": Vector3(0, -0.022, -0.168), "muzzle": Vector3(0, 0.012, -0.5), "open": 0.72},
	{"hinge": Vector3(0, -0.02, -0.168), "muzzle": Vector3(0, 0.015, -0.66), "open": 0.8},
	{"hinge": Vector3(0, -0.034, -0.168), "muzzle": Vector3(0, 0.016, -0.53), "open": 0.7},
	{"hinge": Vector3(0, -0.022, -0.168), "muzzle": Vector3(0, 0.012, -0.6), "open": 0.66},
	{"hinge": Vector3(0, -0.03, -0.168), "muzzle": Vector3(0, 0.016, -0.54), "open": 0.72},
]


func _meshes(n: Node, out: Array) -> Array:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)
	return out


func _tris(mesh: Mesh) -> int:
	var n := 0
	for i in mesh.get_surface_count():
		n += (mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n


## All of a gun's triangles; the loading hand and the shells in it are counted apart.
func _count(v: BreakAction) -> Array:
	var all := 0
	for mi: MeshInstance3D in _meshes(v, []):
		if mi != v.flash:
			all += _tris(mi.mesh)
	var hand := 0
	for mi: MeshInstance3D in _meshes(v.hand, []):
		hand += _tris(mi.mesh)
	return [all - hand, hand]


func tests(t, _m, p) -> void:
	var ok := true
	var info := ""
	var same := true
	for i in Guns.LIST.size():
		var c := _count(p.views[i])
		info += "%s %d + hand %d  " % [NAMES[i], c[0], c[1]]
		ok = ok and c[0] + c[1] <= MAX_TRIS
		var a: Dictionary = Guns.LIST[i].action
		same = same and a.hinge == FIXED[i].hinge and Guns.LIST[i].muzzle == FIXED[i].muzzle and a.open == FIXED[i].open
	t.check("gun_triangles", ok, info + " pan %d boot %d" % [_tris(p.pan_mesh.mesh), _tris(p.boot.mesh)])
	t.check("gun_positions_kept", same)
	# nothing on a gun reaches past its muzzle or far below the barrels' line
	var bad := ""
	for i in Guns.LIST.size():
		var v: BreakAction = p.views[i]
		for mi: MeshInstance3D in _meshes(v, []):
			if mi == v.flash or v.hand.is_ancestor_of(mi):
				continue
			var box: AABB = (v.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
			if box.position.z < FIXED[i].muzzle.z - 0.006:
				bad += "%s reaches z %.3f  " % [NAMES[i], box.position.z]
	t.check("gun_ends_at_muzzle", bad == "", bad)


func _arg(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


## The part of the screen the gun hides, in percent (painted magenta for one picture).
func _cover(t, v: BreakAction) -> float:
	for mi: MeshInstance3D in _meshes(v, []):
		mi.set_instance_shader_parameter("tint", Color(1, 0, 1, 1))
	await t.frames(3)
	await RenderingServer.frame_post_draw
	var im: Image = t.get_viewport().get_texture().get_image()
	var n := 0
	for y in range(0, im.get_height(), 2):
		for x in range(0, im.get_width(), 2):
			var c := im.get_pixel(x, y)
			if c.r > c.g + 0.25 and c.b > c.g + 0.25:
				n += 1
	for mi: MeshInstance3D in _meshes(v, []):
		mi.set_instance_shader_parameter("tint", Color(0, 0, 0, 0))
	return 400.0 * n / (im.get_width() * im.get_height())


func shots(t, _m, p, path: String) -> void:
	var lv: Level = G.level
	ModMenu.god = true
	var z: float = lv.mh * 0.72
	p.reset(lv.on_ground(Vector3(lv.path_x(z), 0, z)))
	await t.frames(20)
	var only := _arg("--only=")
	for i in Guns.LIST.size():
		if only != "" and not str(i) in only.split(","):
			continue
		p.select(i)
		await t.frames(8)
		p.switch_t = 0.0
		var tag: String = NAMES[i] + "_"
		await t._snap(path, tag + "held", func(): pass, 4)
		var v: BreakAction = p.views[i]
		print("COVER %s %.2f%%  TRIS %s" % [NAMES[i], await _cover(t, v), _count(v)])
		var s: Dictionary = p.guns[i]
		s.ammo = 0
		v.sync(s, Guns.LIST[i].mag)
		s.cock.fill(false)
		p.start_reload()
		p.hold_reload = true
		for ph in [["open", float(s.plan.eject) - 0.01], ["load", float(s.plan.load) + BreakAction.T_TRIP * 0.5]]:
			s.reload = s.rtot - ph[1]
			await t._snap(path, tag + ph[0], func(): pass, 3)
		p.hold_reload = false
		v.finish(s, true)
		s.reload = 0.0
		v.sync(s, Guns.LIST[i].mag)
		v.animate(s, -1.0)
		p.set_physics_process(false)
		p.set_process(false)
		p.pan.visible = false
		# turned about in front of the camera
		for a in [["left", Vector3(0.12, 1.35, 0.0), 0.5], ["right", Vector3(0.12, -1.35, 0.0), 0.5], ["top", Vector3(0.95, 0.35, 0.0), 0.5], ["muzzle", Vector3(0.25, 2.5, 0.0), 0.5],
				["breech", Vector3(0.35, 0.8, 0.0), 0.27]]:
			await t._snap(path, tag + a[0], func():
				var b: Basis = Basis(Vector3.RIGHT, a[1].x) * Basis(Vector3.UP, a[1].y)
				var mid := Vector3(0, 0, -0.18 if a[2] > 0.3 else -0.03)
				p.vm.transform = Transform3D(b.scaled(Vector3.ONE * 0.72), Vector3(0, 0.0, -a[2]) - b * mid * 0.72), 3)
		p.pan.visible = true
		p.set_physics_process(true)
		p.set_process(true)
	if _arg("--no-hands") == "" and not "--no-hands" in OS.get_cmdline_user_args():
		await _hands(t, p, path)
		await _small(t, p, path)
	p.select(0)
	ModMenu.god = false


## A match, the Cinder Burst slug, four of its fragments and two fired hulls, held still close to the camera.
func _small(t, p, path: String) -> void:
	p.set_physics_process(false)
	p.set_process(false)
	p.vm.visible = false
	p.pan.visible = false
	var made := []
	var place := func(n: Node3D, at: Vector3, b: Basis) -> void:
		n.global_transform = p.cam.global_transform * Transform3D(b, at)
		made.append(n)
	var mt := Match.new()
	mt.setup(Vector3.ZERO, Vector3.ZERO)
	G.main.add_child(mt)
	mt.set_physics_process(false)
	place.call(mt, Vector3(-0.12, 0.03, -0.25), Basis(Vector3.UP, 1.1))
	mt.flame.global_transform = Transform3D(Basis(), mt.global_position + Vector3.UP * 0.035)
	for k in 5:
		var pr := Projectile.new()
		pr.setup(Vector3.ZERO, Vector3.ZERO, k == 0, [1.0, 1.4, 1.0, 0.8, 0.4][k])
		G.main.add_child(pr)
		pr.set_physics_process(false)
		pr.streak.visible = false
		pr._heat(0.0 if k > 0 else 1.0)
		place.call(pr, Vector3(-0.02 if k == 0 else -0.14 + k * 0.055, 0.03 if k == 0 else -0.06, -0.25), Basis())
	for k in 2:
		var hl := MeshInstance3D.new()
		hl.mesh = Guns.mesh(Guns.shell(0.092, 0.027, [Guns.RED_HULL, Guns.BRASS][k], true))
		hl.material_override = G.mat
		G.main.add_child(hl)
		place.call(hl, Vector3(0.09 + k * 0.06, 0.02, -0.28), Basis(Vector3.UP, [2.4, 0.6][k]) * Basis(Vector3.RIGHT, 0.35))
	await t._snap(path, "small", func(): pass, 6)
	for n: Node in made:
		n.queue_free()
	p.vm.visible = true
	p.pan.visible = true
	p.set_physics_process(true)
	p.set_process(true)


## The loading hand by itself, the pan at rest, raised and turned about, and the boot.
func _hands(t, p, path: String) -> void:
	p.select(1)
	await t.frames(8)
	p.switch_t = 0.0
	p.pan_from = Vector3.INF
	p.pan_threat = null
	p.set_physics_process(false)
	p.set_process(false)
	p.parry_anim = Player.PAN_ANIM * 0.62
	for k in 30:
		p._animate_viewmodel(0.0, 0.02, Guns.LIST[1], p.guns[1])
	await t._snap(path, "pan_up", func(): pass, 3)
	p.parry_anim = 0.0
	p.kick_t = 0.19
	p._animate_viewmodel(0.0, 0.0, Guns.LIST[1], p.guns[1])
	await t._snap(path, "boot", func(): pass, 3)
	p.kick_t = 0.0
	p._animate_viewmodel(0.0, 0.0, Guns.LIST[1], p.guns[1])
	p.vm.visible = false
	var views := [["back", Vector3(0, 0.3, 0)], ["front", Vector3(0.2, 2.7, 0)], ["side", Vector3(0.1, 1.4, 0)]]
	for a in views:
		await t._snap(path, "pan_" + a[0], func():
			var b: Basis = Basis(Vector3.RIGHT, a[1].x) * Basis(Vector3.UP, a[1].y)
			p.pan.transform = Transform3D(b, Vector3(0, 0, -0.55) - b * Vector3(0, 0.08, 0)), 3)
	p.pan.visible = false
	p.boot.visible = true
	for a in views:
		await t._snap(path, "boot_" + a[0], func():
			var b: Basis = Basis(Vector3.RIGHT, a[1].x) * Basis(Vector3.UP, a[1].y)
			p.boot.transform = Transform3D(b, Vector3(0, 0, -0.85) - b * Vector3(0, 0.2, 0)), 3)
	p.boot.visible = false
	var hand := MeshInstance3D.new()
	hand.mesh = Guns.mesh(Guns.HAND)
	hand.material_override = G.vm_mat
	p.cam.add_child(hand)
	var sh := MeshInstance3D.new()
	sh.mesh = Guns.mesh(Guns.shell(0.092, 0.027, Guns.RED_HULL))
	sh.material_override = G.vm_mat
	sh.position = Vector3(0.0095, 0.0165, 0)   # (a pair as it lies in the turned hand)
	hand.add_child(sh)
	var sh2 := sh.duplicate()
	sh2.position = -sh.position
	hand.add_child(sh2)
	for a in views:
		await t._snap(path, "hand_" + a[0], func():
			var b: Basis = Basis(Vector3.RIGHT, a[1].x) * Basis(Vector3.UP, a[1].y)
			hand.transform = Transform3D(b, Vector3(0, 0, -0.32) - b * Vector3(0, -0.04, 0)), 3)
	hand.queue_free()
	p.pan.visible = true
	p.vm.visible = true
	p.set_physics_process(true)
	p.set_process(true)
