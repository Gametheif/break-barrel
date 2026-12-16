extends Node
## Global state and shared helpers (autoload "G"). main.gd fills in the scene references.

const L_WORLD := 1       # level geometry
const L_PLAYER := 2
const L_ENEMY := 4       # standing cowboys
const L_PROP := 8        # barrels and crates
const L_RAG := 16        # ragdoll body parts
const L_DEBRIS := 32     # splinters, hats, tumbleweeds
const SHOT_MASK := L_WORLD | L_ENEMY | L_PROP | L_RAG
const AIM := 0.55        # outlaw wind-up before a shot; the parry window is its last Player.PARRY_WIN seconds

var main: Node3D
var level: Level
var player: Player
var dust: Dust
var hud: Hud
var mat: ShaderMaterial        # shared box material (world.gdshader)
var level_mat: ShaderMaterial  # same, plus building doors/windows
var vm_mat: ShaderMaterial     # same, drawn as the first-person viewmodel

var state := "menu"            # menu, play, paused, over, won
var bounty := 0
var kills := 0
var trauma := 0.0              # screen shake, 0..1
var slowmo := 0.0              # seconds of parry slow motion left (real time)
var wind := 0.6                # wind angle for dust and tumbleweeds
var time := 0.0


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	time += real
	wind = -1.3 + sin(time * 0.04) * 1.2
	trauma = maxf(0.0, trauma - real * 1.6)
	if slowmo > 0.0:
		slowmo -= real
		Engine.time_scale = 0.25 if slowmo > 0.0 else 1.0


func shake(amount: float) -> void:
	trauma = minf(1.0, trauma + amount)


func ray(from: Vector3, to: Vector3, mask: int, exclude: Array[RID] = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, exclude)
	return main.get_world_3d().direct_space_state.intersect_ray(q)


## A shot: like ray(), but goes on through window glass, breaking each pane it crosses.
func shot_ray(from: Vector3, to: Vector3, mask: int, exclude: Array[RID] = []) -> Dictionary:
	var d := (to - from).normalized()
	for k in 6:
		var h := ray(from, to, mask, exclude)
		if h and h.collider is Glass:
			(h.collider as Glass).hit(10.0, d, h.position, 1.0)
			exclude.append((h.collider as Glass).get_rid())
			continue
		return h
	return {}


func cowboys() -> Array:
	return get_tree().get_nodes_in_group("cowboys").filter(func(c): return not c.dead)


## Red barrel blast: ragdolls outlaws, hurts the player, smashes crates, chains other red barrels.
func explode(pos: Vector3) -> void:
	Sfx.play("boom")
	var pd := pos.distance_to(player.global_position + Vector3.UP)
	shake(0.8 * clampf(1.0 - pd / 22.0, 0.0, 1.0))
	Fx.flash(pos + Vector3.UP * 0.3, Color(1.0, 0.6, 0.3), 5.0, 10.0, 0.25)
	Fx.explosion(pos)
	var gy := level.height_at(pos.x, pos.z)
	var sw := Shockwave.new()
	sw.setup(Vector3(pos.x, gy, pos.z), 6.0, 32.0, true)
	main.add_child(sw)
	dust.push(Vector3(pos.x, gy, pos.z), 5.5, 8.0, 4.5)
	# windows nearby blow out, nearest first: the first pane to break crashes at full volume and each
	# further one 30% quieter (100, 70, 40, 10 %), the rest break silently
	var panes := get_tree().get_nodes_in_group("glass").filter(func(gl: Node3D) -> bool: return gl.global_position.distance_to(pos) < 6.0)
	panes.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(pos) < b.global_position.distance_to(pos))
	var breaking := 0
	for gl in panes:
		var fresh: bool = not gl.broken
		gl.blast(pos, 2.5, maxf(0.0, 1.0 - 0.3 * breaking) if fresh else 1.0)
		if fresh:
			breaking += 1
	for c in cowboys():
		var cc: Vector3 = c.center()
		var d := cc.distance_to(pos)
		if d > 4.2:
			continue
		var k := 1.0 - d / 4.2
		var dir := Vector3(cc.x - pos.x, 0, cc.z - pos.z).normalized()
		c.ragdoll(dir * (4.0 + 10.0 * k) + Vector3.UP * (4.0 + 6.0 * k))
		c.hurt(15.0 + 85.0 * k, dir, 0.0)
	for p in get_tree().get_nodes_in_group("ragparts"):
		var d2: float = p.global_position.distance_to(pos)
		if d2 < 4.5:
			p.linear_velocity += (p.global_position - pos).normalized() * 10.0 * (1.0 - d2 / 4.5) + Vector3.UP * 4.0
	if pd < 3.8:
		var k := 1.0 - pd / 3.8
		var dir := Vector3(player.global_position.x - pos.x, 0, player.global_position.z - pos.z).normalized()
		player.velocity += dir * 9.0 * k + Vector3.UP * 7.0 * k
		player.hurt(round(35.0 * k), pos)
	for j in range(floori(pos.z - 2.5), floori(pos.z + 2.5) + 1):
		for i in range(floori(pos.x - 2.5), floori(pos.x + 2.5) + 1):
			if Vector2(i + 0.5 - pos.x, j + 0.5 - pos.z).length() < 2.6:
				level.hit_cell(Vector2i(i, j), 120.0)
	for b in get_tree().get_nodes_in_group("barrels"):
		if b.dead:
			continue
		var off: Vector3 = b.global_position - pos
		var d3 := off.length()
		if d3 > 4.0 or d3 < 0.01:
			continue
		var k := 1.0 - d3 / 4.0
		if b.explosive:
			b.ignite(randf_range(0.12, 0.25))
		else:
			b.hit(45.0 * k, off / d3, b.global_position, 0.0)
		b.linear_velocity += Vector3(off.x, 0, off.z).normalized() * 12.0 * k + Vector3.UP * 6.0 * k
	for t in get_tree().get_nodes_in_group("tumbles"):
		var off2: Vector3 = t.global_position - pos
		if off2.length() < 6.0:
			t.apply_central_impulse((off2.normalized() * 4.0 + Vector3.UP * 3.0) * t.mass)
