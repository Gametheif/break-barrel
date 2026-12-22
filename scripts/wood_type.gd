class_name WoodType
## Our own wooden poster letters (heavy slabs, thin waists, like the type of the 1870s), written as outlines and
## turned into pictures when first needed, so they look the same on every computer. Capitals, figures and $ . , ' ! -
## `tex(text, size)` gives a white picture to tint; `width(text, h)` is how wide it wants to be.

const H := 100.0
const GAP := 5.0
const PAD := 10.0      # room above and below for $ and the tail of a comma
const SHARP := 1.5     # drawn larger than shown, so a big window stays crisp

static var _glyphs := {}
static var _cache := {}


static func _box(x: float, y: float, w: float, h: float) -> String:
	return "M%f %fh%fv%fh%fz" % [x, y, w, h, -w]


## An upright with a slab at the top and foot, joined by small curves.
static func _stem(x: float, t := 19.0) -> String:
	var a := x - 6.0
	var b := x + t + 6.0
	return "M%f 0H%fV16Q%f 17 %f 28V72Q%f 83 %f 84V100H%fV84Q%f 83 %f 72V28Q%f 17 %f 16Z" % [a, b, x + t, x + t, x + t, b, a, x, x, x, a]


## The round part of B, D, P, R: flat on the left.
static func _bowl(x: float, y: float, w: float, h: float) -> String:
	var r := minf(24.0, h * 0.42)
	var q := maxf(4.0, r - 12.0)
	var x2 := x + w
	var y2 := y + h
	return "M%f %fH%fQ%f %f %f %fV%fQ%f %f %f %fH%fZ" % [x, y, x2 - r, x2, y, x2, y + r, y2 - r, x2, y2, x2 - r, y2, x] \
		+ "M%f %fV%fH%fQ%f %f %f %fV%fQ%f %f %f %fZ" % [x + 6, y + 15, y2 - 15, x2 - 19 - q, x2 - 19, y2 - 15, x2 - 19, y2 - 15 - q, y + 15 + q, x2 - 19, y + 15, x2 - 19 - q, y + 15]


static func _ring(x: float, y: float, w: float, h: float) -> String:
	var r := minf(22.0, h * 0.4)
	var x2 := x + w
	var y2 := y + h
	var i := x + 19.0
	var j := x2 - 19.0
	var k := y + 15.0
	var l := y2 - 15.0
	var q := minf(8.0, (j - i) * 0.5)
	return "M%f %fH%fQ%f %f %f %fV%fQ%f %f %f %fH%fQ%f %f %f %fV%fQ%f %f %f %fZ" % [x + r, y, x2 - r, x2, y, x2, y + r, y2 - r, x2, y2, x2 - r, y2, x + r, x, y2, x, y2 - r, y + r, x, y, x + r, y] \
		+ "M%f %fQ%f %f %f %fV%fQ%f %f %f %fH%fQ%f %f %f %fV%fQ%f %f %f %fZ" % [i + q, k, i, k, i, k + q, l - q, i, l, i + q, l, j - q, j, l, j, l - q, k + q, j, k, j - q, k]


static func _make() -> void:
	var c := "M56 36V22Q56 0 34 0H22Q0 0 0 22V78Q0 100 22 100H34Q56 100 56 78V%sV76Q37 85 28 85Q19 85 19 76V24Q19 15 28 15Q37 15 37 24V36Z"
	var s := "M54 34V22Q54 0 32 0H22Q0 0 0 22V34Q0 50 16 55L30 60Q35 62 35 68V77Q35 85 27 85Q19 85 19 77V66H0V78Q0 100 22 100H32Q54 100 54 78V66Q54 50 38 45L24 40Q19 38 19 32V23Q19 15 27 15Q35 15 35 23V34Z"
	var six := "M50 32V22Q50 0 30 0H22Q0 0 0 22V78Q0 100 22 100H30Q52 100 52 78V60Q52 40 32 40Q24 40 19 45V24Q19 16 26 16Q32 16 32 24V32ZM26 84Q33 84 33 77V62Q33 55 26 55Q19 55 19 62V77Q19 84 26 84Z"
	_glyphs = {
		"A": [64, "M19 0H43L59 88H38L31 38L24 88H5Z" + _box(17, 58, 28, 12) + _box(0, 84, 27, 16) + _box(33, 84, 31, 16)],
		"B": [60, _stem(6) + _bowl(14, 0, 43, 55) + _bowl(14, 45, 46, 55)],
		"C": [56, c % "64H37"], "G": [58, c % "50H30V64H37"],
		"D": [62, _stem(6) + _bowl(14, 0, 48, 100)],
		"E": [54, _stem(6) + _box(6, 0, 47, 16) + _box(40, 0, 13, 34) + _box(20, 42, 19, 15) + _box(6, 84, 47, 16) + _box(40, 66, 14, 34)],
		"F": [53, _stem(6) + _box(6, 0, 47, 16) + _box(40, 0, 13, 36) + _box(20, 43, 19, 15)],
		"H": [70, _stem(6) + _stem(45) + _box(20, 42, 30, 15)], "I": [31, _stem(6)],
		"J": [46, _box(14, 0, 32, 16) + "M21 10H40V76Q40 100 20 100Q0 100 0 80V66H16V78Q16 85 18.500000 85Q21 85 21 76Z"],
		"K": [67, _stem(6) + "M22 54L42 12H60L41 48L61 88H40L22 60Z" + _box(36, 0, 28, 15) + _box(36, 85, 31, 15)],
		"L": [53, _stem(6) + _box(6, 84, 46, 16) + _box(39, 60, 14, 40)],
		"M": [84, _stem(6, 17) + _stem(61, 17) + "M8 0H27L42 52L57 0H76L48 86H36Z"],
		"N": [70, _stem(6, 16) + _stem(48, 16) + "M6 0H27L64 100H45Z"],
		"O": [58, _ring(0, 0, 58, 100)], "Q": [62, _ring(0, 0, 58, 100) + "M27 64H42L62 100H44Z"],
		"P": [59, _stem(6) + _bowl(14, 0, 45, 58)],
		"R": [67, _stem(6) + _bowl(14, 0, 44, 56) + "M27 50H46L57 85H67V100H45Z"], "S": [54, s],
		"T": [60, _box(0, 0, 60, 16) + _box(0, 0, 13, 36) + _box(47, 0, 13, 36) + _box(20, 0, 20, 100) + _box(13, 84, 34, 16)],
		"U": [68, "M6 0H25V76Q25 84 33.500000 84Q42 84 42 76V0H61V78Q61 100 39 100H28Q6 100 6 78Z" + _box(0, 0, 31, 15) + _box(36, 0, 31, 15)],
		"V": [66, "M6 0H27L36 62L44 0H61L44 100H26Z" + _box(0, 0, 32, 15) + _box(38, 0, 28, 15)],
		"W": [90, "M5 0H24L30 60L38 8H53L61 60L67 0H85L71 100H54L46 50L37 100H20Z" + _box(0, 0, 29, 14) + _box(62, 0, 28, 14)],
		"X": [66, "M6 0H28L60 100H38Z" + "M42 0H60L25 100H6Z" + _box(0, 0, 32, 14) + _box(37, 0, 28, 14) + _box(0, 86, 29, 14) + _box(33, 86, 33, 14)],
		"Y": [66, "M4 0H25L33 36L41 0H61L43 56V100H23V56Z" + _box(0, 0, 30, 14) + _box(37, 0, 29, 14) + _box(15, 85, 36, 15)],
		"Z": [56, _box(1, 0, 54, 16) + _box(1, 0, 13, 32) + "M35 8H55L21 92H1Z" + _box(1, 84, 54, 16) + _box(42, 66, 13, 34)],
		"0": [54, _ring(0, 0, 54, 100)],
		"1": [40, _box(10, 0, 20, 100) + "M12 0V24L0 32V18Z" + _box(0, 85, 40, 15)],
		"2": [52, "M0 36V22Q0 0 22 0H30Q52 0 52 22V34Q52 46 42 56L25 80H52V100H0V82L28 46Q33 40 33 32V24Q33 16 26 16Q19 16 19 24V36Z"],
		"3": [52, "M0 34V22Q0 0 22 0H30Q52 0 52 22V32Q52 44 43 49Q52 54 52 66V78Q52 100 30 100H22Q0 100 0 78V66H19V77Q19 84 26 84Q33 84 33 77V66Q33 57 24 57H18V42H24Q33 42 33 33V23Q33 16 26 16Q19 16 19 23V34Z"],
		"4": [54, "M28 0H46V62H54V78H46V100H27V78H0V62ZM27 62V28L14 62Z"],
		"5": [52, "M2 0H50V18H20V36Q24 34 30 34Q52 34 52 56V78Q52 100 30 100H22Q0 100 0 78V68H19V77Q19 84 26 84Q33 84 33 77V58Q33 50 26 50Q20 50 19 56H2Z"],
		"6": [52, six], "7": [52, _box(0, 0, 52, 17) + _box(0, 0, 13, 34) + "M33 8H52L30 100H9Z"],
		"8": [52, _ring(2, 0, 48, 55) + _ring(0, 45, 52, 55)], "9": [52, six, "rotate(180 26 50)"],
		"$": [54, s + _box(22, -9, 10, 14) + _box(22, 95, 10, 14)], ".": [19, _box(0, 80, 19, 20)],
		",": [19, "M0 80H19V96L8 110H2L8 100H0Z"], "'": [16, "M0 0H16L12 32H4Z"],
		"!": [24, "M1 0H23L17 66H7Z" + _box(2, 80, 20, 20)], "-": [28, _box(0, 42, 28, 16)], " ": [22, ""],
	}


static func has(text: String) -> bool:
	if _glyphs.is_empty():
		_make()
	for ch in text.to_upper():
		if not _glyphs.has(ch):
			return false
	return true


static func _units(text: String) -> float:
	if _glyphs.is_empty():
		_make()
	var w := 0.0
	for ch in text.to_upper():
		w += float(_glyphs.get(ch, _glyphs[" "])[0]) + GAP
	return maxf(1.0, w - GAP)


static func width(text: String, h: float) -> float:
	return _units(text) * h / H


## The line of type as a white picture, stretched to `size` (which leaves out the padding above and below).
static func tex(text: String, size: Vector2) -> Texture2D:
	var key := "%s|%d|%d" % [text, roundi(size.x), roundi(size.y)]
	if _cache.has(key):
		return _cache[key]
	var w := _units(text)
	var body := ""
	var x := 0.0
	for ch in text.to_upper():
		var g: Array = _glyphs.get(ch, _glyphs[" "])
		if g[1] != "":
			body += "<g transform=\"translate(%f %f)\"><path fill=\"#fff\" d=\"%s\"%s/></g>" % [x, PAD, g[1], " transform=\"%s\"" % g[2] if g.size() > 2 else ""]
		x += float(g[0]) + GAP
	var t := _svg(body, Vector2(w, H + PAD * 2.0), Vector2(size.x, size.y * (H + PAD * 2.0) / H) * SHARP)
	if _cache.size() > 160:
		_cache.clear()
	_cache[key] = t
	return t


static func _svg(body: String, box: Vector2, px: Vector2) -> Texture2D:
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" viewBox=\"0 0 %f %f\" preserveAspectRatio=\"none\">%s</svg>" % [maxi(1, roundi(px.x)), maxi(1, roundi(px.y)), box.x, box.y, body]
	var img := Image.new()
	if img.load_svg_from_string(svg, 1.0) != OK or img.is_empty():
		img = Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	return ImageTexture.create_from_image(img)


## Prints the line on `c` with its top left at `at`.
static func put(c: CanvasItem, text: String, at: Vector2, size: Vector2, col: Color) -> void:
	var pad := size.y * PAD / H
	c.draw_texture_rect(tex(text, size), Rect2(at - Vector2(0, pad), size + Vector2(0, pad * 2.0)), false, col)


## The woodcut on the poster: the town's water tower over the canyon, 400 x 170.
static func woodcut(size: Vector2) -> Texture2D:
	var key := "cut|%d" % roundi(size.x)
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1873
	var b := ""
	var line := func(x1: float, y1: float, x2: float, y2: float, w: float) -> String:
		return "<path stroke=\"#fff\" stroke-width=\"%f\" fill=\"none\" d=\"M%f %fL%f %f\"/>" % [w, x1, y1, x2, y2]
	# the sky: ruled lines, broken where the light is
	for k in 15:
		var y := 5.0 + k * 6.4
		var x := 0.0
		while x < 400.0:
			var n := rng.randf_range(24.0, 95.0)
			var mid := x + n * 0.5
			var glow := Vector2(mid - 292.0, (y - 74.0) * 1.3).length()
			if glow > 62.0:
				b += line.call(x, y, minf(400.0, x + n), y + rng.randf_range(-0.6, 0.6), clampf(glow / 120.0, 0.5, 1.9))
			x += n + rng.randf_range(2.0, 8.0)
	# the sun
	b += "<circle cx=\"292\" cy=\"74\" r=\"25\" stroke=\"#fff\" stroke-width=\"2\" fill=\"none\"/>"
	for k in 22:
		var d := Vector2.from_angle(k * TAU / 22.0)
		b += line.call(292 + d.x * 31, 74 + d.y * 31, 292 + d.x * (43 + 9 * (k % 2)), 74 + d.y * (43 + 9 * (k % 2)), 1.6)
	# canyon walls left and right, solid, with cut lines left white by drawing them as strips
	for side in 2:
		var x := 0.0
		while x < 118.0:
			var wd := rng.randf_range(5.0, 11.0)
			var top := 24.0 + floorf(x / 31.0) * 31.0 + rng.randf_range(-2.0, 2.0) + (9.0 if fmod(x, 31.0) > 23.0 else 0.0)
			var a := x if side == 0 else 400.0 - x - wd
			b += "<path fill=\"#fff\" d=\"M%f 150L%f %fL%f %fL%f 150Z\"/>" % [a, a + 1.0, top, a + wd - 0.9, top + rng.randf_range(-1.0, 2.0), a + wd - rng.randf_range(0.8, 2.4)]
			x += wd
	# ground
	for k in 6:
		var y := 151.0 + k * 3.4
		var x := rng.randf_range(0.0, 20.0)
		while x < 400.0:
			var n := rng.randf_range(20.0, 70.0)
			b += line.call(x, y, minf(400.0, x + n), y, 1.8 - k * 0.12)
			x += n + rng.randf_range(4.0, 22.0)
	# the tower: legs, braces, platform, tank with staves, roof
	for l: Array in [[168, 180, 6], [232, 220, 6], [190, 193, 4], [211, 208, 4]]:
		b += line.call(l[0], 152, l[1], 92, l[2])
	for l: Array in [[169, 146, 226, 112], [231, 146, 174, 112], [173, 128, 227, 128], [177, 110, 223, 110]]:
		b += line.call(l[0], l[1], l[2], l[3], 2.4)
	b += "<path fill=\"#fff\" d=\"M160 88H240V95H160ZM171 34L200 13L229 34L233 39H167ZM198 6H202V15H198Z\"/>"
	for k in 11:
		var x := 171.0 + k * 5.35
		var lit := k > 5 and k < 9
		b += "<path fill=\"#fff\" d=\"M%f 41H%fV87H%fZ\"/>" % [x, x + (1.6 if lit else 4.4), x]
	b += line.call(169, 52, 231, 52, 2.6) + line.call(169, 76, 231, 76, 2.6)
	b += line.call(229, 90, 252, 90, 3.0) + line.call(251, 89, 251, 104, 3.0)
	var t := _svg(b, Vector2(400, 170), size * SHARP)
	_cache[key] = t
	return t