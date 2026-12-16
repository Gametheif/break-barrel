extends RefCounted
## UI area tests: the F1 mod menu (god mode, flying, regenerate map).


func _menu(m) -> ModMenu:
	for c in m.get_children():
		if c is ModMenu:
			return c
	return null


func tests(t, m, p) -> void:
	var mm := _menu(m)
	t.check("mod_menu_exists", mm != null)
	if mm == null:
		return
	# F1 opens it (game paused, mouse free) and closes it again (game running)
	mm.toggle()
	var opened: bool = mm.is_open() and t.get_tree().paused and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	mm.toggle()
	t.check("mod_menu_toggles", opened and not mm.is_open() and not t.get_tree().paused,
		"opened=%s now_paused=%s" % [opened, t.get_tree().paused])

	# god mode: damage does nothing; off again, it hurts
	p.reset(Vector3(11.5, 0, 66.5))
	mm.set_god(true)
	p.hurt(60.0, p.global_position)
	var hp_god: float = p.hp
	mm.set_god(false)
	p.hurt(10.0, p.global_position)
	t.check("god_mode_blocks_damage", hp_god == 100.0 and p.hp == 90.0, "with god %.0f, without %.0f" % [hp_god, p.hp])
	p.hp = 100.0

	# flying: up in the air with no keys held, you stay there; switched off, you fall
	p.reset(Vector3(11.5, 4.0, 66.5))
	mm.set_fly(true)
	await t.frames(40)
	var y_fly: float = p.global_position.y
	mm.set_fly(false)
	await t.frames(50)
	t.check("flying_hovers", y_fly > 3.9 and p.global_position.y < 1.0, "flying y=%.2f, after y=%.2f" % [y_fly, p.global_position.y])

	# regenerate: a different canyon, and main uses the seed it picked
	var s := ModMenu.pick_new_seed()
	ModMenu.next_seed = s
	var used: int = m._pick_seed()
	t.check("regenerate_new_seed", s != G.level.map_seed and used == s and ModMenu.next_seed == 0, "new %d, current %d" % [s, G.level.map_seed])
	ModMenu.god = false
	ModMenu.fly = false


func shots(t, m, p, path: String) -> void:
	var mm := _menu(m)
	mm.set_god(true)
	await t.frames(3)
	await t._snap(path, "mod_menu", func(): mm.toggle(), 3)
	mm.toggle()
	mm.set_god(false)
