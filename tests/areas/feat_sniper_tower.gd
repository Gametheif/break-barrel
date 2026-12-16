extends RefCounted
## Sniper tower set piece (feat_sniper_tower.gd) and its sniper (enemy_sniper.gd).
## Run only these:  tests/run.ps1 -GodotArgs '--headless','--path','.','--','--autotest','--area=feat_sniper_tower'
## On a canyon with the tower:  ... '--autotest','--seed=5','--features=sniper_tower','--area=feat_sniper_tower'

const FT := preload("res://scripts/feat_sniper_tower.gd")
const ES := preload("res://scripts/enemy_sniper.gd")


func _spawn(m, pos: Vector3) -> Cowboy:
	var c: Cowboy = m.spawn_cowboy("sniper", pos, 0, true)
	c.cd = 99.0   # no shots of its own unless a test starts one
	return c


func _aim(p: Player, at: Vector3) -> void:
	var eye := p.cam.global_position
	var d := at - eye
	p.yaw = atan2(-d.x, -d.z)
	p.rotation.y = p.yaw   # (the player only copies yaw into its rotation on mouse input)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())


func tests(t, m, p) -> void:
	# --- generator: placed whenever picked, 2x2 "K" off the 3-wide lane, map still valid
	var picked := 0
	var placed := 0
	var bad := ""
	for s in range(1, 41):
		if not ("sniper_tower" in Features.pick(s)):
			continue
		picked += 1
		var gen := LevelGen.generate(s)
		if not gen.get("features", []).any(func(f): return f.name == "sniper_tower"):
			print("  sniper tower picked but not placed: seed %d" % s)
		for f: Dictionary in gen.get("features", []):
			if f.name != "sniper_tower":
				continue
			placed += 1
			var cell: Vector2i = f.cell
			for dz in 2:
				for dx in 2:
					var q := Vector2i(cell.x + dx, cell.y + dz)
					if String(gen.rows[q.y])[q.x] != "K":
						bad = "seed %d: %s not K" % [s, q]
					if absi(q.x - int(gen.spine.get(q.y, -99))) < 3:
						bad = "seed %d: %s on the lane" % [s, q]
		if LevelGen.validate(gen.rows) != "":
			bad = "seed %d invalid" % s
	t.check("sniper_tower_placed_when_picked", picked > 0 and placed == picked and bad == "", "picked=%d placed=%d %s" % [picked, placed, bad])

	# --- the built tower on this canyon (only when it has one: --seed=N --features=sniper_tower)
	var lv: Level = G.level
	var mk = null
	for x: Dictionary in lv.markers:
		if x.type == "sniper":
			mk = x
	if lv.features.any(func(f): return f.name == "sniper_tower"):
		t.check("sniper_tower_marker", mk != null and mk.roof and mk.pos.y > 7.0, str(mk))
		if mk != null:
			var top := G.ray(mk.pos + Vector3.UP * 1.5, mk.pos + Vector3.DOWN * 3.0, G.L_WORLD)
			t.check("sniper_tower_platform", not top.is_empty() and absf(top.position.y - FT.H) < 0.05, str(top.get("position", "none")))
			var sn := _spawn(m, mk.pos)
			await t.frames(40)
			t.check("sniper_holds_platform", is_instance_valid(sn) and sn.global_position.y > FT.H - 0.2 and sn.global_position.distance_to(mk.pos) < 0.5,
				"at %s" % sn.global_position)
			# under the platform: the legs stand open (you can walk under it)
			var c: Vector3 = mk.tower
			var under := G.ray(Vector3(c.x - 0.5, 1.0, c.z), Vector3(c.x + 0.5, 1.0, c.z), G.L_WORLD)
			t.check("sniper_tower_open_legs", under.is_empty() or absf(under.position.x - c.x) > 0.4)
			t._clear(m)
			await t.frames(2)
	else:
		print("  (no sniper tower on this map: add --seed=N --features=sniper_tower for the tower checks)")

	# --- the sniper itself, on a test floor high above the map (open on any canyon)
	var fl := _floor()
	var B := fl.position + Vector3(0, 0.5, 0)
	p.reset(B)
	var sn := _spawn(m, B + Vector3(0, 0, -7))
	await t.frames(3)
	var rif: float = Cowboy.TYPES.rifleman.hp
	t.check("sniper_hp_double_rifleman", is_equal_approx(sn.hp, rif * 2.0) and is_equal_approx(float(sn.T.hp), rif * 2.0), "hp=%.0f rifleman=%.0f" % [sn.hp, rif])
	t.check("sniper_unparryable", sn.parryable == false)

	# a parry during its shot: the round is not sent back (no pan glow, the sniper is untouched)
	sn._start_aim()
	sn.snipe_t = 0.12   # (inside the lock: the line fixes on you, then fires)
	p.parry_cd = 0.0
	p.try_parry()
	var parrying: bool = p.parry_t > 0.0
	await t.frames(20)
	t.check("sniper_parry_no_reflect", parrying and is_instance_valid(sn) and not sn.dead and sn.rag == null and is_equal_approx(sn.hp, rif * 2.0) and p.pan_glow <= 0.0,
		"parrying=%s sniper_hp=%.0f pan_glow=%.2f player_hp=%.0f" % [parrying, sn.hp, p.pan_glow, p.hp])
	t.check("sniper_shot_hits_through_pan", p.hp < 100.0 and p.hp > 0.0, "player_hp=%.0f (one round, not a one-shot)" % p.hp)

	# the telegraph: when it locks, stepping off the line makes it miss
	p.reset(B)
	sn._start_aim()
	sn.snipe_t = ES.LOCK_T - 0.05
	await t.frames(2)
	p.global_position.x += 1.5
	await t.frames(40)
	t.check("sniper_dodge_the_line", p.hp >= 100.0 and sn.snipe_t <= 0.0, "player_hp=%.0f" % p.hp)

	# pan and kick can't one-shot it (it stays on its feet: no ragdoll off the tower)
	sn.parry_hit(Vector3(0, 5, -11))
	await t.frames(2)
	t.check("sniper_parry_hit_capped", is_instance_valid(sn) and not sn.dead and sn.rag == null, "hp=%.0f" % sn.hp)
	p.reset(B)
	sn.global_position = B + Vector3(0, 0, -1.2)
	await t.frames(2)
	var before: float = sn.hp
	p.kick_cd = 0.0
	p.kick()
	await t.frames(3)
	t.check("sniper_kick_no_oneshot", is_instance_valid(sn) and not sn.dead and sn.rag == null and sn.hp < before, "hp %.0f -> %.0f" % [before, sn.hp])

	# bullets kill it
	sn.global_position = B + Vector3(0, 0, -5)
	await t.frames(2)
	var kills := G.kills
	var gun0: int = p.cur
	p.select(0)   # (the plain shotgun: an earlier test may have left the oil gun or the slug launcher up)
	p.switch_t = 0.0
	for k in 12:
		if not is_instance_valid(sn) or sn.dead:
			break
		_aim(p, sn.center() + Vector3.UP * 0.1)
		await t.frames(1)
		p.guns[p.cur].ammo = Guns.LIST[p.cur].mag
		p.guns[p.cur].cool = 0.0
		p.guns[p.cur].reload = 0.0
		p.fire()
		await t.frames(2)
	t.check("sniper_bullets_kill", not is_instance_valid(sn) or sn.dead, "kills %d -> %d gun was %d hp=%.0f" % [kills, G.kills, gun0, sn.hp if is_instance_valid(sn) else 0.0])
	p.select(gun0)
	p.switch_t = 0.0
	fl.queue_free()
	p.reset(Vector3(11.5, 0, 66.5))


func shots(t, m, p, path: String) -> void:
	var lv: Level = G.level
	var mk = null
	for x: Dictionary in lv.markers:
		if x.type == "sniper":
			mk = x
	if mk == null:   # classic map: a sniper on open ground, close up, aiming
		p.reset(Vector3(11.5, 0, 66.5))
		var sn := _spawn(m, Vector3(11.5, 0, 62.5))
		await t.frames(10)
		_aim(p, sn.center())
		await t._snap(path, "sniper_close", func(): pass, 10)
		sn._start_aim()
		sn.snipe_t = 1.0
		await t._snap(path, "sniper_aim", func(): pass, 3)
		return
	G.hud.show_banner("", "", 0.0)
	var c: Vector3 = mk.tower
	var sn2 := _spawn(m, mk.pos)
	await t.frames(20)
	# from the road, about 14 m off, looking up at it
	var from := Vector3(lv.path_x(c.z + 10.0), 0, c.z + 10.5)
	p.reset(from)
	await t.frames(2)
	_aim(p, c + Vector3.UP * 5.0)
	await t._snap(path, "tower", func(): pass, 15)
	_aim(p, mk.pos + Vector3.UP * 1.2)
	sn2._start_aim()
	sn2.snipe_t = 1.0
	await t._snap(path, "tower_aim", func(): pass, 4)
	sn2.snipe_t = ES.LOCK_T - 0.1
	await t._snap(path, "tower_lock", func(): pass, 3)
	sn2.snipe_t = 0.0
	sn2.cd = 99.0
	# close up of the sniper (from the platform's height, beside it, flying so you stay up there)
	ModMenu.fly = true
	p.reset(mk.pos + Vector3(0, 0, 0))
	await t.frames(1)
	p.global_position = mk.pos + Vector3(2.4, 0.2, 0.6)
	await t.frames(3)
	p.global_position = mk.pos + Vector3(2.4, 0.2, 0.6)
	_aim(p, sn2.center() + Vector3.UP * 0.3)
	await t._snap(path, "sniper_close", func(): pass, 4)
	ModMenu.fly = false


## A 40 x 40 m floor at y=60, above any canyon rock, so the sniper tests have open ground on any map.
func _floor() -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = G.L_WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(40, 1, 40)
	cs.shape = bs
	b.add_child(cs)
	G.main.add_child(b)
	b.global_position = Vector3(G.level.mw / 2.0, 59.5, G.level.mh / 2.0)
	return b
