class_name ShellBelt extends Control
## The ammo display: a strip of saddle leather, the size of the health bar's plank, with the gun's name cut into it,
## its loaded shells in loops and the gun numbers below the name. Only redrawn when something on it changes.

const SIZE := Vector2(316, 56)
const LOOP := 25.0

var _seen := ""


func _init() -> void:
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func follow(p: Player) -> void:
	var now := "%d %d" % [p.cur, int(p.guns[p.cur].ammo)]
	if now != _seen:
		_seen = now
		queue_redraw()


func _draw() -> void:
	if G.player == null:
		return
	var cur: int = G.player.cur
	var g: Dictionary = Guns.LIST[cur]
	var rng := RandomNumberGenerator.new()
	rng.seed = 77   # the same hide every time
	var edge := PackedVector2Array()
	for k in 12:
		edge.append(Vector2(k * SIZE.x / 11.0, 5.0 + sin(k * 0.9) * 1.1 + rng.randf_range(-0.5, 0.5)))
	for k in 12:
		edge.append(Vector2(SIZE.x - k * SIZE.x / 11.0, 53.0 + sin(k * 0.7) * 1.0 + rng.randf_range(-0.5, 0.5)))
	var shade := PackedVector2Array()
	for v in edge:
		shade.append(v + Vector2(2, 3))
	draw_colored_polygon(shade, Color(0, 0, 0, 0.4))
	draw_colored_polygon(edge, Color(0.27, 0.145, 0.075))
	# rubbed lighter along the middle, creases and scuffs
	for k in 7:
		draw_rect(Rect2(3, 15 + k * 4, SIZE.x - 6, 4), Color(0.5, 0.29, 0.15, 0.13 - absf(k - 3.0) * 0.03))
	for k in 34:
		var a := Vector2(rng.randf_range(6, SIZE.x - 20), rng.randf_range(9, 49))
		var d := Vector2(rng.randf_range(4, 14), rng.randf_range(-2.5, 2.5))
		draw_line(a, a + d, Color(0.12, 0.06, 0.03, 0.4) if k % 3 else Color(0.6, 0.38, 0.22, 0.3), 1.0, true)
	edge.append(edge[0])
	draw_polyline(edge, Color(0.11, 0.055, 0.03), 1.6, true)
	# waxed thread, each stitch in its own little dent
	for y: float in [10.0, 48.5]:
		var x := 7.0
		while x < SIZE.x - 9.0:
			draw_line(Vector2(x - 1, y + 1), Vector2(x + 6, y + 1), Color(0.09, 0.045, 0.02, 0.8), 2.0)
			draw_line(Vector2(x, y), Vector2(x + 5, y + rng.randf_range(-0.6, 0.6)), Color(0.74, 0.62, 0.42), 1.4, true)
			x += 9.0
	# the name, cut in and rubbed pale
	var mag: int = g.mag
	var loop := minf(LOOP, 130.0 / mag)
	var room := SIZE.x - 34.0 - loop * mag
	var nm := String(g.name)
	var wd := minf(WoodType.width(nm, 14.0), room)
	WoodType.put(self, nm, Vector2(15, 16.6), Vector2(wd, 14), Color(0.06, 0.03, 0.015, 0.9))
	WoodType.put(self, nm, Vector2(14, 15), Vector2(wd, 14), Color(0.83, 0.67, 0.44))
	for i in Guns.LIST.size():
		var at := Vector2(20.0 + i * 21.0, 39.5)
		if i == cur:   # a brass stud under the gun in hand
			draw_circle(at + Vector2(0.8, 1.2), 7.6, Color(0.06, 0.03, 0.015), true, -1.0, true)
			draw_circle(at, 7.2, Color(0.5, 0.36, 0.15), true, -1.0, true)
			draw_circle(at - Vector2(0.6, 0.8), 6.0, Color(0.77, 0.6, 0.3), true, -1.0, true)
		var n := str(i + 1)
		var nw := WoodType.width(n, 9.0)
		WoodType.put(self, n, at - Vector2(nw * 0.5, 4.5), Vector2(nw, 9), Color(0.12, 0.06, 0.03) if i == cur else Color(0.66, 0.47, 0.29))
	# the loops, filled from the right
	var ammo: int = G.player.guns[cur].ammo
	for i in mag:
		var x := SIZE.x - 13.0 - loop * (i + 1)
		_shell(x + loop * 0.5, minf(17.0, loop - 5.0), i < ammo)
		var b := Rect2(x + 1.0, 22, loop - 2.0, 17)
		draw_rect(Rect2(b.position + Vector2(0, 2), b.size), Color(0.06, 0.03, 0.015, 0.7))
		draw_rect(b, Color(0.34, 0.19, 0.1))
		draw_rect(Rect2(b.position + Vector2(loop * 0.22, 0), Vector2(loop * 0.28, b.size.y)), Color(0.5, 0.3, 0.17, 0.55))
		draw_line(b.position, b.position + Vector2(b.size.x, 0), Color(0.55, 0.35, 0.2), 1.0)
		draw_line(Vector2(b.position.x, b.end.y), b.end, Color(0.1, 0.05, 0.03), 1.2)
		for e: float in [b.position.x, b.end.x]:
			draw_line(Vector2(e, 20), Vector2(e, 41), Color(0.1, 0.05, 0.03), 1.4)


## A paper shell with its brass head up, or the dark empty loop.
func _shell(cx: float, w: float, full: bool) -> void:
	var l := cx - w * 0.5
	if not full:
		draw_rect(Rect2(l, 19, w, 4), Color(0.05, 0.025, 0.015))
		draw_rect(Rect2(l + 1, 39, w - 2, 3), Color(0.05, 0.025, 0.015, 0.8))
		return
	draw_rect(Rect2(l + 2, 0, w, 48), Color(0, 0, 0, 0.35))
	for k in 6:   # rounded by shading it in strips
		var t := (k + 0.5) / 6.0
		var lit := 0.55 + 0.6 * exp(-pow(absf(t - 0.33) / 0.27, 2.0))
		var x := l + w * k / 6.0
		var sw := w / 6.0 + 0.3
		draw_rect(Rect2(x, 9, sw, 38), Color(0.5 * lit, 0.13 * lit, 0.085 * lit))
		draw_rect(Rect2(x, -2, sw, 12), Color(0.74 * lit, 0.55 * lit, 0.24 * lit))
	draw_rect(Rect2(l - 1.3, -4, w + 2.6, 3), Color(0.8, 0.62, 0.3))
	draw_line(Vector2(l - 1.3, -1), Vector2(l + w + 1.3, -1), Color(0.25, 0.16, 0.06), 1.0)
	draw_line(Vector2(l, 10), Vector2(l + w, 10), Color(0.2, 0.08, 0.04), 1.0)
	draw_line(Vector2(l, 45), Vector2(l + w, 45), Color(0.2, 0.05, 0.03), 1.0)