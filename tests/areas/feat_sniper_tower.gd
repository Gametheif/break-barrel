extends RefCounted
## Sniper tower set piece (feat_sniper_tower.gd) and its sniper (enemy_sniper.gd).
## Run only these:  tests/run.ps1 -GodotArgs '--headless','--path','.','--','--autotest','--area=feat_sniper_tower'
## On a canyon with the tower:  ... '--autotest','--seed=5','--features=sniper_tower','--area=feat_sniper_tower'

const FT := preload("res://scripts/feat_sniper_tower.gd")
const ES := preload("res://scripts/enemy_sniper.gd")
const FW := preload("res://tests/areas/feat_waterfall.gd")   # weigh()
const REACH := 58   # the sniper opens fire within range.y + 6 m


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
		FW.weigh(t, "sniper_tower", lv.features.filter(func(f): return f.name == "sniper_tower")[0])
		t.check("sniper_tower_marker", mk != null and mk.roof and mk.pos.y > 7.0, str(mk))
		if mk != null:
			var top := G.ray(mk.pos + Vector3.UP * 1.5, mk.pos + Vector3.DOWN * 3.0, G.L_WORLD)
			t.check("sniper_tower_platform", not top.is_empty() and absf(top.position.y - mk.tower.y - FT.TOP) < 0.05, str(top.get("position", "none")))
			var sn := _spawn(m, mk.pos)
			await t.frames(40)
			t.check("sniper_holds_platform", is_instance_valid(sn) and sn.global_position.y > mk.tower.y + FT.TOP - 0.2 and sn.global_position.distance_to(mk.pos) < 0.5,
				"at %s" % sn.global_position)
			# under the platform: the legs stand open (you can walk under it)
			var c: Vector3 = mk.tower
			var under := G.ray(Vector3(c.x - 0.5, c.y + 1.0, c.z), Vector3(c.x + 0.5, c.y + 1.0, c.z), G.L_WORLD)
			t.check("sniper_tower_open_legs", under.is_empty() or absf(under.position.x - c.x) > 0.4)
			var near := _report("canyon <6m", _sight_lines(c, _ground(lv, c, 0.0).filter(func(q): return Vector2(q.x - c.x, q.z - c.z).length() < 6.0), _boards(lv.boxes, c)))
			var own := _report("canyon", _sight_lines(c, _ground(lv, c, 6.0), _boards(lv.boxes, c)))
			t.check("sniper_tower_open_view", own < 5.0, "the tower stops %.1f%% of the open lines from 6 m out (%.0f%% nearer)" % [own, near])
			t._clear(m)
			await t.frames(2)
	else:
		print("  (no sniper tower on this map: add --seed=N --features=sniper_tower for the tower checks)")

	# --- what the sniper can see and hit, from a tower built on open ground (runs on any map)
	await _open_tests(t, m, p)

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
	var from := lv.on_ground(Vector3(lv.path_x(c.z + 10.0), 0, c.z + 10.5))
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
	var eye := lv.on_ground(Vector3(lv.path_x(c.z + 12.0), 0, c.z + 12.5)) + Vector3.UP * 1.6
	await _view(t, path, "sniper_view", mk.pos + Vector3.UP * 1.5, eye, sn2, p)
	await _view(t, path, "player_view", eye, mk.pos + Vector3.UP * 1.0, null, p, 22.0)
	var sd: float = -lv.features.filter(func(f): return f.name == "sniper_tower")[0].side   # (towards the road)
	G.hud.visible = false
	await _view(t, path, "from_road", c + Vector3(sd * 6.0, 2.0, 5.0), c + Vector3.UP * 5.2, null, p)
	await _view(t, path, "deck", mk.pos + Vector3(sd * 3.4, 1.6, 2.6), mk.pos + Vector3.UP * 0.7, null, p)
	await _view(t, path, "roof", mk.pos + Vector3(-sd * 3.2, 4.2, 2.8), mk.pos + Vector3.UP * 1.6, null, p)
	await _view(t, path, "feet", c + Vector3(sd * 2.6, 1.6, 2.2), c + Vector3.UP * 1.5, null, p)
	G.hud.visible = true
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


## A floor (40 x 40 m unless told otherwise) at y=60, above any canyon rock, so the sniper tests have open ground on any map.
func _floor(size := 40.0) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = G.L_WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(size, 1, size)
	cs.shape = bs
	b.add_child(cs)
	G.main.add_child(b)
	b.global_position = Vector3(G.level.mw / 2.0, 59.5, G.level.mh / 2.0)
	return b


# ---------------------------------------------------------------- what the sniper can see

## Ground points (player's feet) round a tower on this canyon: every open cell from r0 out to its range.
func _ground(lv: Level, c: Vector3, r0: float) -> Array:
	var out := []
	for q: Vector2i in lv.floor_cells:
		var at := lv.on_ground(Vector3(q.x + 0.5, 0, q.y + 0.5))
		var d := Vector2(at.x - c.x, at.z - c.z).length()
		if d >= r0 and d <= REACH and lv.ch(q.x, q.y) in LevelGen.WALK:
			out.append(at)
	return out


## Casts the sight lines between the sniper on tower c and a player standing at each point:
##   sight  its line-of-sight check (Cowboy._has_los: eye 1.5 m up -> your eyes)
##   shot   its bullet (from the shoulder along the rifle -> your chest)
##   aim    yours (your eyes -> its chest)
## Counts those the canyon alone leaves open, and of them the ones the tower's collision or its visible
## boards (`boards`: box transforms) stop. "parts" says which size of piece it was.
func _sight_lines(c: Vector3, pts: Array, boards: Array) -> Dictionary:
	var out := {"n": pts.size()}
	for kind in ["sight", "shot", "aim"]:
		var r := {"open": 0, "col": 0, "mesh": 0, "parts": {}}
		for at: Vector3 in pts:
			var up := {"sight": [1.5, Player.EYE], "shot": [1.32, 1.3], "aim": [1.1, Player.EYE]}
			var from := c + Vector3.UP * (FT.TOP + float(up[kind][0]))
			var to := at + Vector3.UP * float(up[kind][1])
			var d := to - from
			# past the tower's outline: whatever stops the line from there on is the canyon
			var edge := from + d * minf(1.0, 2.0 / Vector2(d.x, d.z).length())
			if not G.ray(edge, to, G.L_WORLD).is_empty():
				continue
			r.open += 1
			var h := G.ray(from, edge, G.L_WORLD)
			if h:
				r.col += 1
				var cs: CollisionShape3D = h.collider.shape_owner_get_owner(h.collider.shape_find_owner(h.shape))
				var part := "col %s" % (cs.shape as BoxShape3D).size.snappedf(0.01)
				r.parts[part] = int(r.parts.get(part, 0)) + 1
			var seen := false
			for xf: Transform3D in boards:
				var inv := xf.affine_inverse()
				if AABB(Vector3.ONE * -0.5, Vector3.ONE).intersects_segment(inv * from, inv * edge) != null:
					seen = true
					var part := "mesh %s" % xf.basis.get_scale().snappedf(0.01)
					r.parts[part] = int(r.parts.get(part, 0)) + 1
			if seen:
				r.mesh += 1
		out[kind] = r
	return out


## Print it, and return the worst share (%) of open lines that the tower itself stops.
func _report(tag: String, s: Dictionary) -> float:
	var worst := 0.0
	for kind in ["sight", "shot", "aim"]:
		var r: Dictionary = s[kind]
		var n := maxf(1.0, r.open)
		worst = maxf(worst, 100.0 * maxi(r.col, r.mesh) / n)
		print("  SIGHT %s %s: samples=%d open=%d tower_col=%d (%.1f%%) tower_mesh=%d (%.1f%%) %s" % [tag, kind, s.n, r.open, r.col, 100.0 * r.col / n, r.mesh, 100.0 * r.mesh / n, r.parts])
	return worst


## The tower's own boards out of a level's box list.
func _boards(all: Array, c: Vector3) -> Array:
	return all.filter(func(x: Transform3D) -> bool:
		var o := x.origin - c
		return absf(o.x) < 2.0 and absf(o.z) < 2.0 and o.y > FT.H - 0.6 and o.y < FT.TOP + 4.0 and x.basis.get_scale().x < 6.0)


## A picture through a camera of its own (hide: the node whose eyes it looks through).
func _view(t, path: String, tag: String, from: Vector3, at: Vector3, hide: Node3D, p: Player, fov := 75.0) -> void:
	var cam := Camera3D.new()
	G.main.add_child(cam)
	cam.fov = fov
	cam.look_at_from_position(from, at)
	if hide:
		hide.visible = false
	p.visible = false
	cam.make_current()
	await t._snap(path, tag, func(): pass, 5)
	p.cam.make_current()
	p.visible = true
	if hide:
		hide.visible = true
	cam.queue_free()


## A tower of its own on a wide empty floor high over the map: every direction and distance is open, so
## whatever stops a line is the tower.
func _open_tests(t, m, p: Player) -> void:
	var lv: Level = G.level
	var fl := _floor(140.0)
	var up := fl.position + Vector3(0, 0.5, 0)
	# build() puts its collision in lv.body and reads/writes the level's lists: lend it a body up here
	var body := lv.body
	var cells := lv.floor_cells.duplicate()
	var marks := lv.markers.duplicate()
	var rig := StaticBody3D.new()
	rig.collision_layer = G.L_WORLD
	rig.collision_mask = 0
	m.add_child(rig)
	rig.global_position = Vector3(0, up.y, 0)
	lv.body = rig
	var bx := ChunkBoxes.new()
	bx.keep = true
	var glow := ChunkBoxes.new()
	var cell := Vector2i(int(up.x), int(up.z))
	FT.build(lv, {"cell": cell, "side": 1}, bx, glow)
	lv.body = body
	lv.floor_cells = cells
	lv.markers = marks
	await t.frames(3)
	var c := Vector3(cell.x + 1, up.y, cell.y + 1)
	var pts := []
	for i in range(-REACH, REACH + 1):
		for j in range(-REACH, REACH + 1):
			var d := Vector2(i, j).length()
			if d >= 6.0 and d <= REACH:
				pts.append(c + Vector3(i + 0.31, 0, j + 0.17))
	var boards := _boards(bx.kept.map(func(x: Transform3D): return Transform3D(x.basis, x.origin + Vector3.UP * up.y)), c)
	var s := _sight_lines(c, pts, boards)
	var own := _report("open ground", s)
	t.check("sniper_tower_open_view_all_round", own < 5.0 and s.sight.open == pts.size() and boards.size() > 10, "the tower stops %.1f%% of %d lines from 6 m out" % [own, pts.size()])

	# it aims and fires by itself at a player standing in the open, and you can hit it from there
	var info := ""
	var good := true
	var gun0: int = p.cur
	p.select(0)
	for at: Vector3 in [Vector3(6, 0, 9), Vector3(-19, 0, 8), Vector3(5, 0, -34)]:
		p.reset(c + at)
		p.switch_t = 0.0
		var sn := _spawn(m, c + Vector3.UP * (FT.TOP + 0.05))
		await t.frames(20)
		var hp0: float = sn.hp
		# your line of fire to its chest is clear, and (near enough for the spread) your shots do hurt it
		var ex: Array[RID] = [p.get_rid()]
		var h := G.ray(p.cam.global_position, sn.center(), G.SHOT_MASK, ex)
		var clear: bool = not h.is_empty() and h.collider == sn
		for k in (12 if at.length() < 15.0 else 0):
			_aim(p, sn.center())
			await t.frames(1)
			p.guns[0].ammo = Guns.LIST[0].mag
			p.guns[0].cool = 0.0
			p.guns[0].reload = 0.0
			p.fire()
			if sn.hp < hp0:
				break
		var hurt: bool = clear and (sn.hp < hp0 or at.length() >= 15.0)
		p.hp = 100.0
		sn.cd = 0.0
		var aimed := false
		for k in 200:
			await t.frames(1)
			aimed = aimed or sn.snipe_t > 0.0
			if p.hp < 100.0:
				break
		info += "%.0f m: aimed=%s hit_you=%s you_hit_it=%s  " % [Vector2(at.x, at.z).length(), aimed, p.hp < 100.0, hurt]
		good = good and aimed and p.hp < 100.0 and hurt
		t._clear(m)
		await t.frames(2)
	t.check("sniper_fires_from_tower", good, info)
	p.select(gun0)
	p.switch_t = 0.0
	rig.queue_free()
	fl.queue_free()
	await t.frames(2)
