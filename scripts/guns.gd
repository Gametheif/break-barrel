class_name Guns
## The six player shotguns: stats + first-person models. All six are break-actions, as built in the
## 1860s-90s (blued steel, case-hardened actions, oiled walnut, a little brass; nothing glows), each with
## a different way of opening:
##   0 Quad Barrel     4 barrels in a block, top lever, hammerless, ejectors throw the fired hulls out
##   1 Coach Gun       short side-by-side, rotary underlever round the trigger guard, two hammers
##   2 Tremor Single   one heavy 10-bore barrel, side lever, one hammer, ejector
##   3 Cinder Burst    brass over-under with bell mouths, snap underlever, brass shells
##   4 Kindling Coach  side-by-side with a copper oil tank, top lever, two hammers
##   5 Skinner         black side-by-side with two fat barrels, blued fittings, rotary underlever, two hammers
## All have ejectors: the fired hulls pop out as the gun breaks open.
## Models are part lists for Guns.mesh() (box lists, see boxes.gd, plus turned() and group()) in gun space
## (camera space before the viewmodel's scale). "action" describes the moving parts for BreakAction:
##   frame / barrels  boxes: the stock + standing breech, and everything that tips down on the hinge
##   hinge, open      hinge pin position and how far the barrels drop (radians)
##   lever            {pivot, axis, angle, boxes}: the opening lever and how it is thrown
##   hammers          [{pivot, chamber, boxes}] drawn cocked; they fall forward when their barrel fires
##   chambers         breech-end centre of each barrel, in firing order; trips: shells per hand trip
##   bore, shell      shell diameter and length; hull colours per chamber

const WALNUT := Color(0.4, 0.23, 0.11)
const DWALNUT := Color(0.27, 0.15, 0.07)
const BLUED := Color(0.13, 0.14, 0.17)       # blued steel: near black with a cold tint
const DBLUED := Color(0.07, 0.07, 0.09)
const CASE := Color(0.4, 0.37, 0.34)         # case-hardened action: mottled grey-brown
const BRASS := Color(0.7, 0.53, 0.27)
const BORE := Color(0.03, 0.025, 0.02)
const COPPER := Color(0.6, 0.34, 0.19)
const TIN := Color(0.55, 0.56, 0.55)
const RED_HULL := Color(0.55, 0.13, 0.09)
const GREEN_HULL := Color(0.2, 0.33, 0.2)
const PAPER := Color(0.72, 0.62, 0.42)
const W := Boxes.GUNWOOD
const MT := Boxes.METAL
const ZB := -0.1        # breech face: barrels end here, the standing breech starts here
const BRASSM := Boxes.BRASS
const HARD := Boxes.CASEHARD
# (rounded parts catch less light than flat tops, so the models use lighter colours than the ones above)
const STEEL := Color(0.66, 0.63, 0.6)
const BLUE := Color(0.2, 0.22, 0.27)
const GOLD := Color(0.86, 0.67, 0.33)

static var LIST := [
	{
		"name": "Quad Barrel", "desc": "Four barrels · tight spread", "pellets": 9, "spread": 0.06, "dmg": 13.0,
		"cooldown": 0.42, "mag": 4, "kick": 0.045, "recoil": 1.0, "shake": 0.28, "knock": 3.0,
		"sound": "quad", "muzzle": Vector3(0, 0.012, -0.62),
		"action": _quad(),
	},
	{
		"name": "Coach Gun", "desc": "Two shells · huge spread · kicks you back", "pellets": 16, "spread": 0.12, "dmg": 10.0,
		"cooldown": 0.28, "mag": 2, "kick": 0.09, "recoil": 1.6, "shake": 0.45, "knock": 5.0, "push": 7.5,
		"sound": "double", "muzzle": Vector3(0, 0.012, -0.5),
		"action": _coach(),
	},
	{
		"name": "Tremor Single", "desc": "One heavy shell · slams a shockwave from the muzzle", "pellets": 9, "spread": 0.05, "dmg": 11.0,
		"cooldown": 0.4, "mag": 1, "kick": 0.1, "recoil": 1.6, "shake": 0.75, "knock": 3.5, "shock": true,
		"sound": "quake", "muzzle": Vector3(0, 0.015, -0.66),
		"action": _tremor(),
	},
	{
		"name": "Cinder Burst", "desc": "Brass over-under · red-hot slug bursts into shrapnel", "projectile": true, "pellets": 14, "spread": 0.03,
		"dmg": 9.0, "cooldown": 0.55, "mag": 2, "kick": 0.085, "recoil": 1.6, "shake": 0.4, "knock": 0.0,
		"sound": "fireball", "muzzle": Vector3(0, 0.016, -0.53),
		"action": _cinder(),
	},
	{
		# side-by-side converted for fire: the left barrel fed from a copper coal-oil reservoir slung
		# under it (a hand pump forces the oil out in a spray), the right one loaded with paper
		# cartridges of strike-anywhere matches lit by the cap. A tin match safe rides on top.
		"name": "Kindling Coach", "desc": "Left barrel sprays lamp oil · right barrel throws lit matches", "oil": true,
		"pellets": 0, "spread": 0.0, "dmg": 0.0,
		"cooldown": 0.175, "mag": 2, "kick": 0.06, "recoil": 1.2, "shake": 0.25, "knock": 0.0,
		"sound": "spray", "muzzle": Vector3(0, 0.012, -0.6),
		"action": _kindling(),
	},
	{
		# (it sucks instead of blowing: the gun jumps forward, so recoil and kick are negative)
		"name": "Skinner", "desc": "Two vacuum shells · tears the hide off whoever you point it at", "vacuum": true,
		"pellets": 0, "spread": 0.07, "dmg": 0.0,
		"cooldown": 0.55, "mag": 2, "kick": -0.035, "recoil": -1.1, "shake": 0.4, "knock": 0.0,
		"sound": "vacuum", "muzzle": Vector3(0, 0.016, -0.54),
		"action": _skinner(),
	},
]


## A mesh from a gun part list: a box list that may also hold the hollow turned shapes of turned() and whole lists
## moved and turned by group().
static func mesh(list: Array, origin := Vector3.ZERO) -> ArrayMesh:
	var bx := Boxes.new()
	_put(bx, list, Transform3D(Basis.IDENTITY, -origin))
	return bx.commit()


static func _put(bx: Boxes, list: Array, xf: Transform3D) -> void:
	for e: Array in list:
		if e[3] is Dictionary:
			var d: Dictionary = e[3]
			if d.has("list"):
				_put(bx, d.list, xf * (d.xf as Transform3D))
			else:
				bx.add_bored(Vector3(e[0], e[1], e[2]), d.axis, d.prof, d.col, d.mat, d.sides, d.facet, xf)
		else:
			bx.add_list([e], xf)


static func turned(c: Vector3, axis: Vector3, prof: Array, col: Color, mat := MT, sides := 16, facet := false) -> Array:
	return [c.x, c.y, c.z, {"axis": axis, "prof": prof, "col": col, "mat": mat, "sides": sides, "facet": facet}]


static func group(list: Array, xf: Transform3D) -> Array:
	return [0.0, 0.0, 0.0, {"list": list, "xf": xf}]


# ---------------------------------------------------------------- parts the guns share

## A barrel at (x, y), bored through: outside = [[z, width], ...] from the breech to the muzzle.
static func _barrel(x: float, y: float, outside: Array, bore: float, col: Color, mat := MT, sides := 20) -> Array:
	var r := bore * 0.5
	var z0: float = -outside[0][0]
	var z1: float = -outside[-1][0]
	var prof := [[z0 + 0.06, 0.0, BORE], [z0 + 0.06, r, BORE], [z0, r]]
	for o: Array in outside:
		prof.append([-o[0], o[1] * 0.5])
	prof.append_array([[z1, r, BORE], [z1 - 0.05, r, BORE], [z1 - 0.05, 0.0]])
	return turned(Vector3(x, y, 0), Vector3.FORWARD, prof, col, mat, sides)


## A band round a barrel.
static func _band(x: float, y: float, z: float, d: float, w: float, col: Color, mat := MT, sides := 20) -> Array:
	return turned(Vector3(x, y, z), Vector3.FORWARD, [[-w * 0.5, d * 0.47], [-w * 0.3, d * 0.5], [w * 0.3, d * 0.5], [w * 0.5, d * 0.47]], col, mat, sides)


## A slotted screw head on a side of the gun (sx = 1 right, -1 left).
static func _screw(sx: float, x: float, y: float, z: float, d := 0.0065, turn := 0.4) -> Array:
	return group([turned(Vector3.ZERO, Vector3.RIGHT * sx, [[-0.003, d * 0.5], [0.0008, d * 0.5], [0.0014, d * 0.36], [0.0014, 0.0]], BLUE, MT, 10),
		[sx * 0.0012, 0, 0, 0.0009, 0.0011, d * 0.86, BORE, 0, turn, 0, 0]], Transform3D(Basis.IDENTITY, Vector3(sx * x, y, z)))


## A round-headed tack or rivet pointing along n.
static func _tack(p: Vector3, n: Vector3, d: float, col := GOLD, mat := BRASSM, sides := 8) -> Array:
	return turned(p, n, [[-0.001, d * 0.5], [d * 0.12, d * 0.46], [d * 0.26, d * 0.28], [d * 0.32, 0.0]], col, mat, sides)


## A star or sunburst let into a side plate at x: every second ray is short (short = 1 makes them all alike).
static func _star(x: float, y: float, z: float, r: float, rays: int, short: float, col: Color) -> Array:
	var l := []
	var c := Vector3(x, y, z)
	for k in rays:
		var a := TAU * k / rays
		var q := r * (short if k % 2 == 1 else 1.0)
		l.append(Boxes.loft([[x, y, z, 0.0016, r * 0.36], [x, y + cos(a) * q * 0.4, z + sin(a) * q * 0.4, 0.0016, r * 0.3], [x, y + cos(a) * q, z + sin(a) * q, 0.0012, 0.0005]], col, BRASSM, 3.0, 6))
	l.append(_tack(c, Vector3(signf(x), 0, 0), r * 0.5, col))
	return group(l, Transform3D.IDENTITY)


## A curved trigger; z = where it leaves the frame, h = its length.
static func _trigger(x: float, y: float, z: float, h: float) -> Array:
	return Boxes.loft([[x, y, z, 0.006, 0.009], [x, y - h * 0.4, z + 0.002, 0.0056, 0.0066], [x, y - h * 0.75, z, 0.0052, 0.0052],
		[x, y - h, z - 0.0055, 0.0048, 0.0036]], STEEL, MT, 3.0, 8)


static func _bead(y: float, z: float, d: float) -> Array:
	return turned(Vector3(0, y, z), Vector3.UP, [[-0.004, d * 0.25], [0.0, d * 0.3], [d * 0.25, d * 0.5], [d * 0.6, d * 0.5], [d * 0.9, d * 0.25], [d, 0.0]], GOLD, BRASSM, 10)


# ---------------------------------------------------------------- the six guns

## The Quad Barrel: a square block of four slim barrels held by steel yokes, a tall slab-sided hammerless action, a top
## lever with a thumb pad, a brass safety slide, and a capped pistol grip on dark walnut.
static func _quad() -> Dictionary:
	var wood := Color(0.42, 0.25, 0.14)
	var cut := Color(0.36, 0.22, 0.12)
	var body := Color(0.31, 0.32, 0.37)      # a blued action: the darkest of the five, pale plates let into it
	var frame := [
		Boxes.loft([[0, 0.001, -0.1, 0.074, 0.092], [0, 0.001, -0.095, 0.077, 0.095], [0, 0.0005, -0.05, 0.077, 0.094], [0, -0.0015, -0.018, 0.071, 0.087], [0, -0.0055, 0.012, 0.058, 0.072],
			[0, -0.01, 0.04, 0.048, 0.057], [0, -0.0125, 0.056, 0.0445, 0.051]], body, MT, 5.0, 24),
		Boxes.loft([[0, -0.036, -0.095, 0.072, 0.026], [0, -0.036, -0.162, 0.07, 0.026]], body, MT, 6.0, 16),      # action bar
		Boxes.loft([[-0.036, -0.036, -0.168, 0.029, 0.029], [0.036, -0.036, -0.168, 0.029, 0.029]], body, MT, 2.0, 16),   # hinge knuckle
		_screw(1, 0.0365, -0.036, -0.168, 0.013), _screw(-1, 0.0365, -0.036, -0.168, 0.013),
		# raised top strap running back into the wrist, the lever's boss, the safety slide
		Boxes.loft([[0, 0.0465, -0.099, 0.034, 0.01], [0, 0.0465, -0.06, 0.032, 0.01], [0, 0.0415, -0.015, 0.024, 0.009], [0, 0.029, 0.018, 0.017, 0.008], [0, 0.015, 0.048, 0.013, 0.006],
			[0, 0.0045, 0.088, 0.009, 0.005]], STEEL, HARD, 3.5, 14),
		turned(Vector3(0, 0.05, -0.085), Vector3.UP, [[-0.002, 0.0125], [0.0025, 0.0125], [0.0035, 0.011], [0.0035, 0.0]], BLUE, MT, 16),
		Boxes.loft([[0, 0.034, 0.013, 0.009, 0.007], [0, 0.0305, 0.021, 0.011, 0.0085], [0, 0.0265, 0.029, 0.009, 0.007]], GOLD, BRASSM, 3.0, 10),
		# trigger guard with a long tail let into the grip
		Boxes.loft([[0, -0.045, -0.052, 0.014, 0.005], [0, -0.058, -0.045, 0.012, 0.0042], [0, -0.0725, -0.031, 0.011, 0.0042], [0, -0.0765, -0.01, 0.0125, 0.0042],
			[0, -0.0755, 0.012, 0.0125, 0.0042], [0, -0.067, 0.03, 0.011, 0.0042], [0, -0.054, 0.04, 0.01, 0.0042], [0, -0.043, 0.054, 0.01, 0.004]], BLUE, MT, 3.5, 10),
		_trigger(0.004, -0.043, -0.018, 0.027), _trigger(-0.004, -0.041, 0.009, 0.027),
		# the stock: a slim wrist, a comb that rises again, a deep butt
		Boxes.loft([[0, -0.013, 0.05, 0.0435, 0.049], [0, -0.0165, 0.075, 0.038, 0.043], [0, -0.0205, 0.1, 0.037, 0.043], [0, -0.0265, 0.125, 0.04, 0.052],
			[0, -0.033, 0.15, 0.0445, 0.067], [0, -0.0395, 0.19, 0.048, 0.079], [0, -0.0475, 0.268, 0.052, 0.098]], wood, W, 2.6, 22),
		Boxes.loft([[0, -0.024, 0.062, 0.036, 0.04], [0, -0.05, 0.078, 0.034, 0.041], [0, -0.0705, 0.0885, 0.036, 0.043], [0, -0.0765, 0.0915, 0.037, 0.044]], wood, W, 2.4, 18),    # pistol grip
		Boxes.loft([[0, -0.0755, 0.091, 0.038, 0.045], [0, -0.0805, 0.0935, 0.037, 0.044], [0, -0.0825, 0.0945, 0.028, 0.034]], BLUE, MT, 2.4, 16),
		Boxes.loft([[0, -0.0305, 0.066, 0.0368, 0.0418], [0, -0.05, 0.078, 0.0352, 0.0424], [0, -0.067, 0.0868, 0.0368, 0.0436]], cut, Boxes.CHECKER, 2.4, 18),
		Boxes.loft([[0, -0.0475, 0.267, 0.055, 0.103], [0, -0.048, 0.274, 0.0545, 0.103], [0, -0.049, 0.28, 0.046, 0.094]], DBLUED, MT, 2.6, 18),
	]
	var barrels := [
		# matted rib in the valley between the top barrels, thin fillets in the others
		Boxes.loft([[0, 0.0475, -0.102, 0.0145, 0.0115], [0, 0.047, -0.3, 0.012, 0.011], [0, 0.046, -0.606, 0.0095, 0.0105]], DBLUED, MT, 6.0, 12),
		Boxes.loft([[0, 0.012, -0.12, 0.069, 0.01], [0, 0.012, -0.602, 0.064, 0.009]], DBLUED, MT, 5.0, 12),
		Boxes.loft([[0, -0.0215, -0.2, 0.012, 0.01], [0, -0.02, -0.602, 0.01, 0.009]], DBLUED, MT, 5.0, 10),
		_bead(0.0512, -0.597, 0.0075),
		[0, -0.034, -0.135, 0.03, 0.022, 0.062, BLUE, MT],     # the lump
		# fore-end: iron, a full hand-filling walnut tray, a steel tip
		Boxes.loft([[0, -0.0325, -0.181, 0.071, 0.045], [0, -0.0325, -0.199, 0.07, 0.044]], STEEL, HARD, 3.6, 20),
		Boxes.loft([[0, -0.0325, -0.198, 0.07, 0.044], [0, -0.034, -0.24, 0.0745, 0.047], [0, -0.034, -0.31, 0.073, 0.046], [0, -0.031, -0.362, 0.066, 0.039], [0, -0.028, -0.38, 0.06, 0.032]], wood, W, 3.0, 22),
		Boxes.loft([[0, -0.0335, -0.218, 0.0738, 0.0468], [0, -0.0342, -0.25, 0.0758, 0.0484], [0, -0.0342, -0.31, 0.0744, 0.0474], [0, -0.033, -0.336, 0.0712, 0.044]], cut, Boxes.CHECKER, 3.0, 22),
		Boxes.loft([[0, -0.0285, -0.377, 0.062, 0.034], [0, -0.027, -0.388, 0.058, 0.029], [0, -0.0255, -0.394, 0.046, 0.02]], STEEL, HARD, 3.0, 18),
	]
	for z: float in [-0.418, -0.585]:   # the yokes that hold the block together
		barrels.append(Boxes.loft([[0, 0.012, z + 0.0065, 0.0725, 0.0725], [0, 0.012, z + 0.005, 0.075, 0.075], [0, 0.012, z - 0.005, 0.075, 0.075], [0, 0.012, z - 0.0065, 0.0725, 0.0725]], STEEL, HARD, 3.6, 24))
	barrels.append(Boxes.loft([[0, 0.012, -0.1025, 0.0755, 0.0755], [0, 0.012, -0.116, 0.0755, 0.0755], [0, 0.012, -0.119, 0.073, 0.073]], STEEL, HARD, 3.6, 24))
	for sx: float in [1.0, -1.0]:
		for y: float in [0.03, -0.006]:
			barrels.append(_barrel(0.018 * sx, y, [[ZB, 0.0365], [-0.17, 0.036], [-0.26, 0.0342], [-0.45, 0.033], [-0.606, 0.0325], [-0.61, 0.0342], [-0.618, 0.0342], [-0.62, 0.0325]], 0.0255, BLUE, MT, 18))
			frame.append(turned(Vector3(0.018 * sx, y, -0.099), Vector3.FORWARD, [[0.0, 0.004], [0.0012, 0.0036], [0.0012, 0.0]], BORE, 0, 8))   # firing pin
		# the side plate: a long shield with an inlaid gold line, its screws, and a cocking pin above
		var plate := [[0.0, -0.084, 0.034], [0.0, -0.076, 0.052], [0.001, -0.045, 0.058], [-0.001, -0.012, 0.052], [-0.005, 0.016, 0.034], [-0.009, 0.034, 0.012]]
		var xs := [0.0385, 0.0388, 0.0386, 0.035, 0.0286, 0.025]
		var line := []
		var face := []
		for k in plate.size():
			line.append([sx * (xs[k] - 0.0008), plate[k][0], plate[k][1] + (0.0015 if k == plate.size() - 1 else (-0.0015 if k == 0 else 0.0)), 0.005, plate[k][2] + 0.0036])
			face.append([sx * xs[k], plate[k][0], plate[k][1], 0.005, plate[k][2]])
		frame.append(Boxes.loft(line, GOLD, BRASSM, 5.0, 12))
		frame.append(Boxes.loft(face, STEEL, HARD, 5.0, 12))
		frame.append(_screw(sx, 0.0422, 0.017, -0.066, 0.0075, 0.9))
		frame.append(_screw(sx, 0.0422, -0.017, -0.066, 0.0075, 0.2))
		frame.append(_screw(sx, 0.036, -0.004, 0.002, 0.0075, 1.3))
		frame.append(_star(sx * 0.0416, 0.002, -0.04, 0.0135, 5, 1.0, GOLD))
	return {
		"lever": {"pivot": Vector3(0, 0.054, -0.085), "axis": Vector3.UP, "angle": 0.65, "boxes": [
			turned(Vector3(0, 0.054, -0.085), Vector3.UP, [[-0.001, 0.0095], [0.004, 0.0095], [0.0055, 0.0075], [0.0055, 0.0]], BLUE, MT, 14),
			Boxes.loft([[0, 0.0565, -0.083, 0.013, 0.006], [0.0005, 0.0562, -0.062, 0.009, 0.006], [0.001, 0.0545, -0.044, 0.0095, 0.006], [0.0015, 0.0535, -0.034, 0.016, 0.0065],
				[0.002, 0.053, -0.025, 0.0185, 0.007], [0.002, 0.0515, -0.017, 0.013, 0.0055]], BLUE, MT, 3.0, 12),
			[0.0018, 0.0572, -0.031, 0.013, 0.0012, 0.0016, DBLUED, MT], [0.0019, 0.0569, -0.027, 0.014, 0.0012, 0.0016, DBLUED, MT], [0.002, 0.0564, -0.023, 0.013, 0.0012, 0.0016, DBLUED, MT]]},
		"hinge": Vector3(0, -0.036, -0.168), "open": 0.62,
		"chambers": [Vector3(0.018, 0.03, ZB), Vector3(-0.018, 0.03, ZB), Vector3(0.018, -0.006, ZB), Vector3(-0.018, -0.006, ZB)],
		"trips": [[0, 1], [2, 3]], "bore": 0.026, "shell": 0.09, "hulls": [RED_HULL, RED_HULL, RED_HULL, RED_HULL],
		"eject": true, "hammers": [], "frame": frame, "barrels": barrels,
	}


## The Tremor Single: one 10-bore barrel like a small cannon, eight-sided at the breech and round from the turned ring
## on, with a heavy ringed muzzle; a round-shouldered action, one big hammer in the middle, a side lever, and a thick
## dark stock with a laced leather boot over the butt.
static func _tremor() -> Dictionary:
	var wood := Color(0.36, 0.2, 0.11)
	var cut := Color(0.31, 0.18, 0.1)
	var hide := Color(0.5, 0.32, 0.18)
	var frame := [
		Boxes.loft([[0, -0.003, -0.1, 0.067, 0.076], [0, -0.003, -0.093, 0.071, 0.08], [0, -0.003, -0.05, 0.071, 0.08], [0, -0.006, -0.015, 0.064, 0.073], [0, -0.011, 0.02, 0.052, 0.06],
			[0, -0.016, 0.052, 0.046, 0.051]], STEEL, HARD, 3.2, 24),
		Boxes.loft([[0, -0.02, -0.095, 0.061, 0.027], [0, -0.02, -0.162, 0.059, 0.027]], STEEL, HARD, 6.0, 16),
		Boxes.loft([[-0.0305, -0.02, -0.168, 0.029, 0.029], [0.0305, -0.02, -0.168, 0.029, 0.029]], STEEL, HARD, 2.0, 16),
		_screw(1, 0.031, -0.02, -0.168, 0.014), _screw(-1, 0.031, -0.02, -0.168, 0.014),
		# the standing breech: a heavy dome with the firing pin in its nose
		turned(Vector3(0, 0.015, 0), Vector3.FORWARD, [[0.034, 0.0], [0.034, 0.011], [0.042, 0.018], [0.055, 0.0255], [0.072, 0.0295], [0.097, 0.0295], [0.1, 0.0285]], STEEL, HARD, 22),
		turned(Vector3(0, 0.0335, -0.05), Vector3(0, 0.62, 0.78), [[-0.006, 0.009], [0.006, 0.0085], [0.0085, 0.0065], [0.0085, 0.0042], [0.0125, 0.0036], [0.0135, 0.0]], BLUE, MT, 14),
		turned(Vector3(0, 0.015, -0.099), Vector3.FORWARD, [[0.0, 0.005], [0.0012, 0.0045], [0.0012, 0.0]], BORE, 0, 8),
		# cheeks either side of the hammer, tang and its screw
		Boxes.loft([[0.0125, 0.0225, -0.02, 0.008, 0.026], [0.0125, 0.019, 0.012, 0.008, 0.026], [0.0115, 0.012, 0.034, 0.007, 0.018]], STEEL, HARD, 3.0, 12),
		Boxes.loft([[-0.0125, 0.0225, -0.02, 0.008, 0.026], [-0.0125, 0.019, 0.012, 0.008, 0.026], [-0.0115, 0.012, 0.034, 0.007, 0.018]], STEEL, HARD, 3.0, 12),
		Boxes.loft([[0, 0.0135, 0.03, 0.022, 0.007], [0, 0.0045, 0.062, 0.015, 0.006], [0, -0.0035, 0.1, 0.01, 0.005]], STEEL, HARD, 3.5, 12),
		turned(Vector3(0, 0.0055, 0.07), Vector3(0, 1, 0.2), [[-0.002, 0.004], [0.0005, 0.004], [0.001, 0.0]], BLUE, MT, 10),
		# a big round trigger guard
		Boxes.loft([[0, -0.037, -0.05, 0.015, 0.0055], [0, -0.05, -0.043, 0.013, 0.005], [0, -0.065, -0.028, 0.0125, 0.005], [0, -0.0705, -0.006, 0.0145, 0.005], [0, -0.067, 0.018, 0.014, 0.005],
			[0, -0.055, 0.035, 0.012, 0.005], [0, -0.044, 0.05, 0.011, 0.005], [0, -0.0445, 0.08, 0.01, 0.0045], [0, -0.049, 0.098, 0.007, 0.004]], BLUE, MT, 3.5, 10),
		_trigger(0, -0.036, 0.002, 0.027),
		# the stock: thick wrist, high comb, deep butt
		Boxes.loft([[0, -0.0165, 0.046, 0.0455, 0.051], [0, -0.0205, 0.07, 0.043, 0.047], [0, -0.0265, 0.097, 0.043, 0.049], [0, -0.0335, 0.12, 0.048, 0.062],
			[0, -0.041, 0.145, 0.054, 0.08], [0, -0.049, 0.185, 0.0585, 0.094], [0, -0.0585, 0.25, 0.0605, 0.11]], wood, W, 2.6, 22),
		Boxes.loft([[0, -0.0212, 0.0725, 0.0444, 0.0482], [0, -0.0265, 0.096, 0.0444, 0.0502], [0, -0.0312, 0.112, 0.0476, 0.0584]], cut, Boxes.CHECKER, 2.6, 22),
		# the laced leather boot
		Boxes.loft([[0, -0.0502, 0.194, 0.0625, 0.0995], [0, -0.0508, 0.198, 0.064, 0.101], [0, -0.0585, 0.25, 0.066, 0.115], [0, -0.0605, 0.264, 0.065, 0.115], [0, -0.062, 0.271, 0.055, 0.104]], hide, Boxes.LEATHER, 2.7, 22),
		Boxes.loft([[0, -0.0502, 0.1955, 0.0648, 0.1018], [0, -0.0508, 0.1995, 0.0652, 0.1024]], Color(0.32, 0.19, 0.1), Boxes.LEATHER, 2.7, 22),
	]
	for k in 5:   # its lacing, crossing on the left side
		var z := 0.206 + k * 0.0105
		var y := -0.05 - k * 0.0016
		frame.append(Boxes.rod(Vector3(-0.0318 - k * 0.0002, y - 0.012, z), Vector3(-0.0322 - k * 0.0002, y + 0.012, z + 0.0085), 0.0016, 0.0016, PAPER, 0, 5))
		frame.append(Boxes.rod(Vector3(-0.0322 - k * 0.0002, y + 0.012, z), Vector3(-0.0318 - k * 0.0002, y - 0.012, z + 0.0085), 0.0014, 0.0014, PAPER, 0, 5))
	for sx: float in [1.0, -1.0]:
		# round lock plates
		frame.append(Boxes.loft([[sx * 0.0335, -0.005, -0.078, 0.007, 0.018], [sx * 0.035, -0.005, -0.07, 0.007, 0.036], [sx * 0.035, -0.005, -0.045, 0.007, 0.046], [sx * 0.033, -0.006, -0.012, 0.007, 0.042],
			[sx * 0.0275, -0.01, 0.018, 0.006, 0.026], [sx * 0.0235, -0.013, 0.036, 0.005, 0.009]], STEEL, HARD, 3.0, 14))
		frame.append(_screw(sx, 0.0385, -0.018, -0.062, 0.0085, 0.7))
		frame.append(_screw(sx, 0.031, -0.01, 0.012, 0.0075, 0.1))
	var barrels := [
		turned(Vector3(0, 0.015, 0), Vector3.FORWARD, [[0.1, 0.017], [0.1, 0.0305], [0.102, 0.0315], [0.3, 0.0288], [0.304, 0.0268]], BLUE, MT, 8, true),
		# the turned ring where eight sides become round
		turned(Vector3(0, 0.015, 0), Vector3.FORWARD, [[0.3, 0.0255], [0.303, 0.0292], [0.307, 0.0292], [0.31, 0.0262], [0.314, 0.0262], [0.317, 0.028], [0.321, 0.028], [0.324, 0.0245]], STEEL, HARD, 22),
		_barrel(0, 0.015, [[ZB, 0.044], [-0.315, 0.0505], [-0.45, 0.0465], [-0.606, 0.0445], [-0.614, 0.0475], [-0.62, 0.053], [-0.628, 0.053], [-0.632, 0.0495], [-0.648, 0.0505], [-0.654, 0.056], [-0.6585, 0.056], [-0.66, 0.053]], 0.035, BLUE, MT, 24),
		# notched rear sight on the octagon, bead on a block at the muzzle
		[0, 0.0445, -0.272, 0.018, 0.005, 0.016, BLUE, MT], [0.0055, 0.0485, -0.268, 0.006, 0.006, 0.004, BLUE, MT], [-0.0055, 0.0485, -0.268, 0.006, 0.006, 0.004, BLUE, MT],
		_bead(0.0425, -0.64, 0.0085),
		[0, -0.019, -0.134, 0.024, 0.02, 0.062, BLUE, MT],
		Boxes.loft([[0, -0.0135, -0.182, 0.06, 0.042], [0, -0.0135, -0.2, 0.059, 0.041]], STEEL, HARD, 2.8, 20),
		Boxes.loft([[0, -0.0135, -0.199, 0.0595, 0.041], [0, -0.0165, -0.235, 0.0655, 0.047], [0, -0.0165, -0.3, 0.063, 0.045], [0, -0.0125, -0.36, 0.055, 0.037], [0, -0.009, -0.392, 0.05, 0.03],
			[0, -0.0085, -0.402, 0.052, 0.031], [0, -0.007, -0.411, 0.043, 0.023]], wood, W, 2.5, 22),
		Boxes.loft([[0, -0.0155, -0.216, 0.0638, 0.0452], [0, -0.0172, -0.245, 0.0668, 0.0482], [0, -0.0168, -0.3, 0.0644, 0.0462], [0, -0.0148, -0.334, 0.0604, 0.0422]], cut, Boxes.CHECKER, 2.5, 22),
		# a flat key through the fore-end, with its plates
		[0, -0.0135, -0.372, 0.06, 0.007, 0.012, BLUE, MT],
		# sling stud under the barrel
		turned(Vector3(0, 0.015, -0.5), Vector3.FORWARD, [[-0.006, 0.0232], [-0.004, 0.0252], [0.004, 0.0252], [0.006, 0.0232]], STEEL, HARD, 20),
		Boxes.loft([[0, -0.006, -0.5, 0.008, 0.008], [0, -0.0145, -0.5, 0.008, 0.008]], STEEL, HARD, 3.0, 10),
	]
	return {
		# side lever on the left of the action, pressed down with the thumb
		"lever": {"pivot": Vector3(-0.039, -0.004, -0.02), "axis": Vector3.RIGHT, "angle": -0.5, "boxes": [
			turned(Vector3(-0.036, -0.004, -0.02), Vector3.LEFT, [[-0.003, 0.0105], [0.005, 0.0105], [0.007, 0.0085], [0.007, 0.0045], [0.0085, 0.004], [0.0085, 0.0]], BLUE, MT, 16),
			Boxes.loft([[-0.0405, -0.004, -0.018, 0.006, 0.014], [-0.0412, 0.0005, -0.04, 0.006, 0.0095], [-0.0418, 0.0065, -0.062, 0.006, 0.008], [-0.043, 0.0105, -0.078, 0.008, 0.009],
				[-0.0445, 0.0125, -0.09, 0.011, 0.0125], [-0.0445, 0.013, -0.099, 0.009, 0.009]], BLUE, MT, 2.8, 12)]},
		"hinge": Vector3(0, -0.02, -0.168), "open": 0.8,
		"chambers": [Vector3(0, 0.015, ZB)],
		"trips": [[0]], "bore": 0.034, "shell": 0.1, "hulls": [GREEN_HULL],
		"eject": true,
		"hammers": [
			{"pivot": Vector3(0, 0.03, 0.015), "chamber": 0, "boxes": [
				Boxes.loft([[-0.0085, 0.0285, 0.012, 0.022, 0.022], [0.0085, 0.0285, 0.012, 0.022, 0.022]], BLUE, MT, 2.0, 16),
				Boxes.loft([[0, 0.028, 0.014, 0.0145, 0.02], [0, 0.044, 0.0215, 0.0145, 0.017], [0, 0.0575, 0.021, 0.015, 0.0165], [0, 0.0665, 0.0115, 0.0155, 0.0165], [0, 0.069, -0.001, 0.015, 0.016],
					[0, 0.0665, -0.011, 0.0135, 0.0135]], BLUE, MT, 3.2, 14),
				Boxes.loft([[0, 0.054, 0.02, 0.012, 0.014], [0, 0.0655, 0.0275, 0.011, 0.01], [0, 0.0735, 0.0375, 0.014, 0.007], [0, 0.0765, 0.049, 0.0185, 0.0058], [0, 0.0745, 0.0605, 0.0165, 0.005]], BLUE, MT, 2.8, 12),
				[0, 0.0798, 0.0455, 0.0125, 0.0012, 0.0018, DBLUED, MT], [0, 0.08, 0.05, 0.0135, 0.0012, 0.0018, DBLUED, MT], [0, 0.0792, 0.0545, 0.0125, 0.0012, 0.0018, DBLUED, MT]]}],
		"frame": frame, "barrels": barrels,
	}


## The Cinder Burst: a brass over-under with two blunderbuss bells, the brass scorched dark towards the mouths; engraved
## steel plates let into a round brass action, a snap lever curling in front of the guard, and a red stock set with
## brass tacks.
static func _cinder() -> Dictionary:
	var brass := Color(0.68, 0.53, 0.31)     # old brass, not gold
	var warm := Color(0.6, 0.42, 0.25)
	var burnt := Color(0.37, 0.27, 0.21)
	var wood := Color(0.47, 0.26, 0.14)
	var cut := Color(0.4, 0.22, 0.12)
	var frame := [
		Boxes.loft([[0, 0.013, -0.1, 0.067, 0.1], [0, 0.013, -0.094, 0.07, 0.104], [0, 0.012, -0.055, 0.07, 0.103], [0, 0.007, -0.02, 0.065, 0.094], [0, -0.002, 0.012, 0.056, 0.075],
			[0, -0.011, 0.04, 0.047, 0.056], [0, -0.014, 0.056, 0.044, 0.05]], brass, BRASSM, 3.0, 24),
		Boxes.loft([[0, -0.034, -0.095, 0.064, 0.025], [0, -0.034, -0.162, 0.062, 0.025]], brass, BRASSM, 5.0, 16),
		Boxes.loft([[-0.0325, -0.034, -0.168, 0.028, 0.028], [0.0325, -0.034, -0.168, 0.028, 0.028]], brass, BRASSM, 2.0, 16),
		_screw(1, 0.033, -0.034, -0.168, 0.013), _screw(-1, 0.033, -0.034, -0.168, 0.013),
		# a raised spine over the action, running down into the wrist
		Boxes.loft([[0, 0.0635, -0.099, 0.018, 0.009], [0, 0.063, -0.06, 0.017, 0.009], [0, 0.0535, -0.018, 0.0145, 0.009], [0, 0.0325, 0.015, 0.0125, 0.008], [0, 0.0145, 0.042, 0.011, 0.007],
			[0, 0.005, 0.066, 0.0095, 0.006], [0, -0.0015, 0.09, 0.007, 0.005]], brass, BRASSM, 3.0, 12),
		turned(Vector3(0, 0.0095, 0.06), Vector3(0, 1, 0.3), [[-0.002, 0.0036], [0.0006, 0.0036], [0.001, 0.0]], BLUE, MT, 10),
		# guard: a small round bow with a spur for the second finger
		Boxes.loft([[0, -0.044, -0.022, 0.012, 0.0045], [0, -0.056, -0.018, 0.011, 0.0042], [0, -0.0685, -0.006, 0.0115, 0.0042], [0, -0.0715, 0.012, 0.0125, 0.0042], [0, -0.066, 0.03, 0.0115, 0.0042],
			[0, -0.054, 0.042, 0.0105, 0.0042], [0, -0.0425, 0.052, 0.0105, 0.0042], [0, -0.0405, 0.075, 0.01, 0.004], [0, -0.0445, 0.1, 0.007, 0.004]], brass, BRASSM, 3.2, 10),
		Boxes.loft([[0, -0.063, 0.035, 0.0095, 0.006], [0, -0.07, 0.043, 0.008, 0.005], [0, -0.0785, 0.046, 0.0065, 0.004]], brass, BRASSM, 2.4, 8),
		_trigger(0, -0.04, 0.008, 0.026),
		# the stock
		Boxes.loft([[0, -0.0145, 0.05, 0.0435, 0.049], [0, -0.018, 0.075, 0.04, 0.0445], [0, -0.0245, 0.103, 0.039, 0.0445], [0, -0.0335, 0.13, 0.0425, 0.054],
			[0, -0.043, 0.158, 0.047, 0.071], [0, -0.054, 0.2, 0.052, 0.09], [0, -0.0655, 0.262, 0.054, 0.108]], wood, W, 2.4, 22),
		Boxes.loft([[0, -0.0145, 0.048, 0.0465, 0.052], [0, -0.0152, 0.0555, 0.0455, 0.051], [0, -0.0156, 0.0585, 0.043, 0.048]], brass, BRASSM, 2.5, 20),     # ferrule
		Boxes.loft([[0, -0.0654, 0.2612, 0.0565, 0.111], [0, -0.066, 0.268, 0.056, 0.111], [0, -0.067, 0.274, 0.047, 0.101]], brass, BRASSM, 2.5, 20),
		Boxes.loft([[0, -0.0142, 0.263, 0.013, 0.005], [0, -0.012, 0.24, 0.011, 0.005], [0, -0.0115, 0.222, 0.005, 0.004]], brass, BRASSM, 2.4, 10),   # its tongue along the comb
	]
	var barrels := [
		_bead(0.0625, -0.488, 0.0075),
		Boxes.loft([[0, 0.057, -0.102, 0.0105, 0.0075], [0, 0.0555, -0.3, 0.009, 0.007], [0, 0.0555, -0.44, 0.008, 0.007], [0, 0.0605, -0.492, 0.0085, 0.007]], brass, BRASSM, 4.0, 12),
		[0, -0.031, -0.134, 0.022, 0.018, 0.062, brass, BRASSM],
		Boxes.loft([[0, -0.0245, -0.182, 0.06, 0.046], [0, -0.0245, -0.199, 0.059, 0.045]], brass, BRASSM, 3.0, 20),
		Boxes.loft([[0, -0.0245, -0.198, 0.0565, 0.043], [0, -0.0265, -0.235, 0.0605, 0.047], [0, -0.0255, -0.3, 0.057, 0.044], [0, -0.0225, -0.345, 0.049, 0.036], [0, -0.021, -0.362, 0.045, 0.031]], wood, W, 2.6, 22),
		Boxes.loft([[0, -0.0255, -0.214, 0.0596, 0.0464], [0, -0.027, -0.238, 0.0618, 0.0484], [0, -0.0262, -0.3, 0.0584, 0.0454], [0, -0.0248, -0.322, 0.0546, 0.0414]], cut, Boxes.CHECKER, 2.6, 22),
		Boxes.loft([[0, -0.0215, -0.36, 0.047, 0.033], [0, -0.019, -0.374, 0.041, 0.027], [0, -0.0155, -0.383, 0.026, 0.016]], brass, BRASSM, 2.6, 18),
	]
	for sx: float in [1.0, -1.0]:   # side ribs closing the gap between the barrels
		barrels.append(Boxes.loft([[sx * 0.009, 0.016, -0.11, 0.006, 0.02], [sx * 0.008, 0.016, -0.455, 0.006, 0.02]], warm, BRASSM, 4.0, 10))
	for up in 2:
		var y := 0.036 if up == 0 else -0.004
		var r := 0.0195
		# a barrel that opens into a bell, darker and darker towards the mouth
		barrels.append(turned(Vector3(0, y, 0), Vector3.FORWARD, [[0.16, 0.0, BORE], [0.16, 0.0135, BORE], [0.1, 0.0135], [0.1, 0.0202], [0.16, 0.0198], [0.28, r - 0.0015], [0.41, r - 0.0022, warm],
			[0.45, r - 0.001, warm], [0.478, 0.0205, burnt], [0.5, 0.0238, burnt], [0.517, 0.0277, burnt], [0.522, 0.0296, warm], [0.528, 0.0296, warm], [0.53, 0.0285, burnt],
			[0.53, 0.0262, BORE], [0.517, 0.0232, BORE], [0.497, 0.0185, BORE], [0.47, 0.0148, BORE], [0.44, 0.0138, BORE], [0.44, 0.0]], brass, BRASSM, 24))
		frame.append(turned(Vector3(0, y, -0.099), Vector3.FORWARD, [[0.0, 0.0045], [0.0012, 0.004], [0.0012, 0.0]], BORE, 0, 8))
		for z: float in [-0.113, -0.119]:
			barrels.append(_band(0, y, z, 0.0425, 0.004, brass, BRASSM))
		barrels.append(_band(0, y, -0.452, 0.0415, 0.006, warm, BRASSM))
		barrels.append(_band(0, y, -0.462, 0.0405, 0.004, warm, BRASSM))
	for z: float in [-0.215, -0.4]:     # blued hoops round both barrels, pinched at the waist by a screw
		barrels.append(Boxes.loft([[0, 0.016, z + 0.0055, 0.0405, 0.0805], [0, 0.016, z + 0.004, 0.0425, 0.0825], [0, 0.016, z - 0.004, 0.0425, 0.0825], [0, 0.016, z - 0.0055, 0.0405, 0.0805]], BLUE, MT, 2.9, 24))
		barrels.append(_screw(1, 0.0215, 0.016, z, 0.0075))
		barrels.append(_screw(-1, 0.0215, 0.016, z, 0.0075))
	for sx: float in [1.0, -1.0]:
		frame.append(Boxes.loft([[sx * 0.0335, 0.014, -0.086, 0.005, 0.03], [sx * 0.0345, 0.014, -0.078, 0.005, 0.05], [sx * 0.0345, 0.013, -0.045, 0.005, 0.056], [sx * 0.032, 0.009, -0.014, 0.005, 0.046],
			[sx * 0.028, 0.002, 0.01, 0.005, 0.026], [sx * 0.0252, -0.003, 0.024, 0.0045, 0.008]], STEEL, HARD, 3.4, 14))
		frame.append(_star(sx * 0.037, 0.013, -0.047, 0.0165, 12, 0.6, warm))
		frame.append(_screw(sx, 0.0369, 0.031, -0.075, 0.0065, 0.8))
		frame.append(_screw(sx, 0.0305, 0.002, 0.003, 0.0065, 0.3))
		# brass tacks: a row along the wrist that ends in a diamond on the butt
		for k in 6:
			var u := k / 5.0
			frame.append(_tack(Vector3(sx * lerpf(0.0198, 0.0205, u), lerpf(-0.015, -0.0275, u), lerpf(0.068, 0.124, u)), Vector3(sx, 0.1, 0), 0.0052))
		for q: Vector2 in [Vector2(-0.05, 0.176), Vector2(-0.036, 0.19), Vector2(-0.05, 0.19), Vector2(-0.064, 0.19), Vector2(-0.05, 0.204)]:
			frame.append(_tack(Vector3(sx * (0.0245 + (q.y - 0.176) * 0.05 - absf(q.x + 0.05) * 0.03), q.x, q.y), Vector3(sx, 0, 0), 0.0068))
	return {
		# snap underlever in front of the trigger guard, pulled down
		"lever": {"pivot": Vector3(0, -0.05, -0.085), "axis": Vector3.RIGHT, "angle": 0.55, "boxes": [
			Boxes.loft([[-0.0095, -0.049, -0.085, 0.014, 0.014], [0.0095, -0.049, -0.085, 0.014, 0.014]], brass, BRASSM, 2.0, 14),
			Boxes.loft([[0, -0.0505, -0.088, 0.013, 0.008], [0, -0.0535, -0.068, 0.0115, 0.0065], [0, -0.0545, -0.05, 0.0115, 0.006], [0, -0.0585, -0.036, 0.013, 0.006], [0, -0.0675, -0.0265, 0.0155, 0.006],
				[0, -0.0775, -0.0255, 0.015, 0.0055], [0, -0.0835, -0.031, 0.011, 0.0045]], brass, BRASSM, 2.8, 12)]},
		"hinge": Vector3(0, -0.034, -0.168), "open": 0.7,
		"chambers": [Vector3(0, 0.036, ZB), Vector3(0, -0.004, ZB)],
		"trips": [[0], [1]], "bore": 0.028, "shell": 0.088, "hulls": [BRASS, BRASS],
		"eject": false, "hammers": [], "frame": frame, "barrels": barrels,
	}


## The Kindling Coach: a side-by-side a tinsmith has been at. The left barrel ends in a copper nozzle fed by a pipe from
## the coal-oil tank slung underneath; an open tin of matches is strapped on top, heads towards you. Back-action locks with
## small upright hammers, a top lever, and a wrist wound with greasy cord.
static func _kindling() -> Dictionary:
	var wood := Color(0.4, 0.27, 0.16)
	var copper := Color(0.61, 0.385, 0.27)
	var solder := Color(0.5, 0.48, 0.45)
	var tin := Color(0.45, 0.47, 0.49)
	var paint := Color(0.42, 0.17, 0.12)
	var frame := [
		Boxes.loft([[0, -0.004, -0.1, 0.076, 0.068], [0, -0.004, -0.094, 0.079, 0.071], [0, -0.004, -0.055, 0.078, 0.07], [0, -0.006, -0.02, 0.069, 0.064], [0, -0.009, 0.015, 0.055, 0.055],
			[0, -0.012, 0.042, 0.047, 0.049]], STEEL, HARD, 3.6, 22),
		Boxes.loft([[0, -0.022, -0.095, 0.074, 0.026], [0, -0.022, -0.162, 0.072, 0.026]], STEEL, HARD, 6.0, 16),
		Boxes.loft([[-0.037, -0.022, -0.168, 0.028, 0.028], [0.037, -0.022, -0.168, 0.028, 0.028]], STEEL, HARD, 2.0, 16),
		_screw(1, 0.0375, -0.022, -0.168, 0.012), _screw(-1, 0.0375, -0.022, -0.168, 0.012),
		Boxes.loft([[0, 0.0305, -0.099, 0.026, 0.008], [0, 0.0295, -0.05, 0.022, 0.008], [0, 0.024, -0.005, 0.017, 0.007], [0, 0.0155, 0.035, 0.013, 0.006], [0, 0.0085, 0.06, 0.01, 0.005]], STEEL, HARD, 3.5, 12),
		Boxes.loft([[0, -0.036, -0.046, 0.013, 0.005], [0, -0.05, -0.041, 0.011, 0.0042], [0, -0.0635, -0.028, 0.0105, 0.0042], [0, -0.0675, -0.008, 0.012, 0.0042], [0, -0.066, 0.014, 0.012, 0.0042],
			[0, -0.057, 0.031, 0.011, 0.0042], [0, -0.0445, 0.044, 0.01, 0.0042], [0, -0.038, 0.06, 0.0095, 0.004], [0, -0.0405, 0.082, 0.007, 0.004]], BLUE, MT, 3.5, 10),
		_trigger(0.004, -0.034, -0.014, 0.026), _trigger(-0.004, -0.034, 0.011, 0.026),
		Boxes.loft([[0, -0.0125, 0.038, 0.0445, 0.0475], [0, -0.0165, 0.07, 0.039, 0.0425], [0, -0.0235, 0.1, 0.0385, 0.043], [0, -0.0315, 0.128, 0.0415, 0.052],
			[0, -0.0395, 0.156, 0.046, 0.068], [0, -0.049, 0.198, 0.0505, 0.086], [0, -0.0605, 0.26, 0.0525, 0.104]], wood, W, 2.4, 20),
		Boxes.loft([[0, -0.0605, 0.2595, 0.054, 0.106], [0, -0.0612, 0.266, 0.0535, 0.106], [0, -0.062, 0.271, 0.045, 0.097]], BLUE, MT, 2.5, 18),
	]
	for k in 9:     # cord wound round the wrist
		var u := k / 8.0
		var z := lerpf(0.072, 0.111, u)
		var y := lerpf(-0.0168, -0.0267, u)
		var g := 0.62 + 0.1 * ((k * 5) % 3)
		frame.append(Boxes.loft([[0, y + 0.0005, z - 0.0026, 0.0405, 0.0442 + u * 0.002], [0, y, z - 0.001, 0.0435, 0.0474 + u * 0.002], [0, y, z + 0.001, 0.0435, 0.0474 + u * 0.002], [0, y - 0.0005, z + 0.0026, 0.0405, 0.0442 + u * 0.002]],
			Color(g * 0.62, g * 0.46, g * 0.28), Boxes.CLOTH, 2.4, 14))
	var barrels := [
		Boxes.loft([[0, 0.0305, -0.102, 0.012, 0.0085], [0, 0.0285, -0.25, 0.0105, 0.008], [0, 0.0265, -0.555, 0.0085, 0.007]], DBLUED, MT, 5.0, 12),
		Boxes.loft([[0, -0.006, -0.12, 0.012, 0.01], [0, -0.004, -0.555, 0.01, 0.008]], DBLUED, MT, 5.0, 10),
		_bead(0.0295, -0.55, 0.0065),
		[0, -0.018, -0.134, 0.026, 0.022, 0.062, BLUE, MT],
		# the right barrel, scorched at the mouth
		_barrel(0.019, 0.012, [[ZB, 0.0385], [-0.16, 0.0375], [-0.24, 0.0355], [-0.45, 0.034], [-0.584, 0.0335], [-0.588, 0.0355], [-0.598, 0.0355], [-0.6, 0.034]], 0.0265, BLUE, MT, 20),
		# the left one: chamber as usual, then a copper nozzle sweated onto the end
		_barrel(-0.019, 0.012, [[ZB, 0.0385], [-0.16, 0.0375], [-0.24, 0.0355], [-0.45, 0.034], [-0.545, 0.0335]], 0.0265, BLUE, MT, 20),
		turned(Vector3(-0.019, 0.012, 0), Vector3.FORWARD, [[0.523, 0.017], [0.526, 0.0195], [0.532, 0.0195], [0.535, 0.0182], [0.554, 0.0182], [0.557, 0.0195], [0.563, 0.0195], [0.566, 0.0175], [0.576, 0.0135], [0.59, 0.0112],
			[0.592, 0.0128], [0.599, 0.0128], [0.6, 0.0118], [0.6, 0.0075, BORE], [0.58, 0.0075, BORE], [0.58, 0.0]], copper, BRASSM, 20),
		# feed pipe with its nut
		Boxes.loft([[-0.014, -0.0255, -0.478, 0.0085, 0.0085], [-0.022, -0.017, -0.497, 0.0085, 0.0085], [-0.0315, -0.007, -0.513, 0.0085, 0.0085], [-0.037, 0.003, -0.529, 0.0085, 0.0085], [-0.0355, 0.0105, -0.543, 0.0085, 0.0085],
			[-0.0285, 0.0125, -0.551, 0.0085, 0.0085]], copper, BRASSM, 2.0, 10),
		Boxes.loft([[-0.0195, -0.0197, -0.4915, 0.0135, 0.0135], [-0.0245, -0.0144, -0.5015, 0.0135, 0.0135]], solder, MT, 2.0, 6),
		# the tank: round, with soldered seams, straps up to the barrels, a filler cap
		Boxes.loft([[0, -0.04, -0.248, 0.028, 0.026], [0, -0.04, -0.2505, 0.041, 0.038], [0, -0.04, -0.257, 0.049, 0.045], [0, -0.04, -0.268, 0.0515, 0.0475], [0, -0.04, -0.492, 0.0515, 0.0475], [0, -0.04, -0.503, 0.049, 0.045],
			[0, -0.04, -0.5095, 0.041, 0.038], [0, -0.04, -0.512, 0.028, 0.026]], copper, BRASSM, 2.2, 24),
		turned(Vector3(-0.02, -0.03, -0.32), Vector3(-0.9, 0.42, 0), [[0.0, 0.0105], [0.0065, 0.0105], [0.0075, 0.0125], [0.0125, 0.0125], [0.0135, 0.0105], [0.0135, 0.0]], solder, MT, 14),
		Boxes.loft([[-0.0325, -0.0245, -0.3125, 0.0025, 0.007], [-0.0345, -0.0235, -0.32, 0.0025, 0.009], [-0.0325, -0.0245, -0.3275, 0.0025, 0.007]], copper, BRASSM, 3.0, 8),
		# fore-end: a stub of walnut behind the tank
		Boxes.loft([[0, -0.0165, -0.181, 0.071, 0.041], [0, -0.0165, -0.199, 0.07, 0.04]], STEEL, HARD, 3.0, 20),
		Boxes.loft([[0, -0.0165, -0.198, 0.069, 0.04], [0, -0.0185, -0.222, 0.0715, 0.044], [0, -0.0175, -0.242, 0.066, 0.04], [0, -0.016, -0.25, 0.058, 0.033]], wood, W, 2.8, 20),
		# the match tin strapped on the rib: a tray with its lid slid half open, heads towards you
		[0, 0.0355, -0.2, 0.031, 0.013, 0.092, tin, MT],
		[0.0148, 0.0455, -0.2, 0.0018, 0.012, 0.092, tin, MT], [-0.0148, 0.0455, -0.2, 0.0018, 0.012, 0.092, tin, MT],
		Boxes.loft([[0, 0.0445, -0.2, 0.0335, 0.0195], [0, 0.0445, -0.2475, 0.0335, 0.0195], [0, 0.0445, -0.249, 0.0305, 0.0175]], paint, MT, 6.0, 16),
		[0, 0.0544, -0.225, 0.024, 0.0012, 0.03, PAPER, 0], [0, 0.0551, -0.225, 0.017, 0.0012, 0.004, paint, 0],
		[0.0165, 0.036, -0.1745, 0.0022, 0.026, 0.007, BLUE, MT],
		[-0.0165, 0.036, -0.1745, 0.0022, 0.026, 0.007, BLUE, MT],
	]
	for z: float in [-0.262, -0.38, -0.498]:    # seams
		barrels.append(Boxes.loft([[0, -0.04, z + 0.0035, 0.052, 0.048], [0, -0.04, z + 0.0015, 0.0535, 0.0495], [0, -0.04, z - 0.0015, 0.0535, 0.0495], [0, -0.04, z - 0.0035, 0.052, 0.048]], solder, MT, 2.2, 24))
	for z: float in [-0.29, -0.46]:     # steel straps round barrels and tank
		for sx: float in [1.0, -1.0]:
			barrels.append(Boxes.loft([[sx * 0.028, 0.0275, z, 0.0035, 0.009], [sx * 0.0372, 0.019, z, 0.0035, 0.009], [sx * 0.0385, 0.008, z, 0.0035, 0.009], [sx * 0.034, -0.012, z, 0.0035, 0.009], [sx * 0.0275, -0.03, z, 0.0035, 0.009],
				[sx * 0.0272, -0.044, z, 0.0035, 0.009]], BLUE, MT, 5.0, 8))
	for k in 7:     # matches, no two quite level
		var x := -0.0117 + k * 0.0039
		var z1 := -0.158 + 0.0035 * ((k * 3) % 4) * 0.6
		var y := 0.0465 + 0.0014 * ((k * 5) % 3)
		barrels.append(Boxes.rod(Vector3(x, y, -0.206), Vector3(x, y, z1), 0.0013, 0.0013, Color(0.85, 0.72, 0.5), 0, 4))
		barrels.append(turned(Vector3(x, y, z1), Vector3.BACK, [[-0.0035, 0.0014], [-0.001, 0.0023], [0.002, 0.0021], [0.0035, 0.0]], Color(0.55, 0.13, 0.08), 0, 6))
	var hammers := []
	for sx: float in [1.0, -1.0]:
		frame.append(turned(Vector3(sx * 0.019, 0.012, 0), Vector3.FORWARD, [[0.056, 0.0], [0.056, 0.007], [0.062, 0.0125], [0.074, 0.0175], [0.088, 0.0197], [0.0995, 0.0197]], STEEL, HARD, 18))
		frame.append(turned(Vector3(sx * 0.0245, 0.0265, -0.056), Vector3(sx * 0.15, 0.6, 0.78), [[-0.006, 0.0062], [0.004, 0.0058], [0.0055, 0.0045], [0.0055, 0.0026], [0.009, 0.0022], [0.0095, 0.0]], tin, MT, 10))
		frame.append(turned(Vector3(sx * 0.019, 0.012, -0.099), Vector3.FORWARD, [[0.0, 0.004], [0.0012, 0.0036], [0.0012, 0.0]], BORE, 0, 8))
		# back-action lock: the plate lies behind the hammer, in the wrist
		frame.append(Boxes.loft([[sx * 0.0345, 0.002, -0.028, 0.006, 0.018], [sx * 0.0335, 0.002, -0.018, 0.007, 0.034], [sx * 0.0305, -0.001, 0.004, 0.007, 0.037], [sx * 0.0255, -0.0055, 0.03, 0.007, 0.031],
			[sx * 0.0215, -0.0105, 0.055, 0.006, 0.02], [sx * 0.019, -0.014, 0.068, 0.0045, 0.007]], STEEL, HARD, 3.0, 14))
		frame.append(_screw(sx, 0.0262, -0.008, 0.038, 0.0065, 0.5))
		frame.append(_screw(sx, 0.0395, -0.012, -0.07, 0.0075, 1.0))
		# hammers: straight and slim, a small ball of a nose and a flat thumb piece
		hammers.append({"pivot": Vector3(sx * 0.026, 0.026, 0.02), "chamber": 1 if sx > 0.0 else 0, "boxes": [
			Boxes.loft([[sx * 0.0275, 0.012, 0.012, 0.017, 0.017], [sx * 0.0362, 0.012, 0.012, 0.0165, 0.0165], [sx * 0.0378, 0.012, 0.012, 0.012, 0.012]], BLUE, MT, 2.0, 14),
			_screw(sx, 0.0372, 0.012, 0.012, 0.0065, 0.3),
			Boxes.loft([[sx * 0.0325, 0.012, 0.013, 0.0085, 0.015], [sx * 0.032, 0.027, 0.0185, 0.0085, 0.012], [sx * 0.03, 0.041, 0.0215, 0.0085, 0.0115], [sx * 0.028, 0.0525, 0.018, 0.009, 0.0125],
				[sx * 0.0265, 0.0575, 0.007, 0.009, 0.0115], [sx * 0.0262, 0.0555, -0.004, 0.0085, 0.0095]], BLUE, MT, 2.8, 12),
			Boxes.loft([[sx * 0.0285, 0.0495, 0.019, 0.0075, 0.01], [sx * 0.0285, 0.0605, 0.0265, 0.0075, 0.0075], [sx * 0.0285, 0.0665, 0.036, 0.012, 0.005], [sx * 0.0285, 0.0675, 0.046, 0.0125, 0.0045]], BLUE, MT, 3.0, 12)]})
	hammers.reverse()       # left (oil) first
	return {
		"lever": {"pivot": Vector3(0, 0.036, -0.085), "axis": Vector3.UP, "angle": 0.6, "boxes": [
			turned(Vector3(0, 0.034, -0.085), Vector3.UP, [[-0.002, 0.01], [0.0045, 0.01], [0.006, 0.008], [0.006, 0.0]], BLUE, MT, 14),
			Boxes.loft([[0, 0.0375, -0.082, 0.0115, 0.006], [0.001, 0.037, -0.062, 0.0075, 0.0055], [0.002, 0.0355, -0.047, 0.0075, 0.0055], [0.0045, 0.0345, -0.037, 0.0125, 0.006], [0.0065, 0.034, -0.03, 0.0125, 0.006],
				[0.0075, 0.033, -0.0245, 0.008, 0.0045]], BLUE, MT, 2.8, 12)]},
		"hinge": Vector3(0, -0.022, -0.168), "open": 0.66,
		# chamber 0 is the left (oil) barrel: it fires first
		"chambers": [Vector3(-0.019, 0.012, ZB), Vector3(0.019, 0.012, ZB)],
		"trips": [[0, 1]], "bore": 0.027, "shell": 0.092, "hulls": [COPPER, PAPER],
		"eject": false, "hammers": hammers, "frame": frame, "barrels": barrels,
	}


## The Coach Gun: a short side-by-side hammer gun of the 1870s. Round tapering barrels with a sunk rib, domed fences behind
## the chambers, curled hammers on side locks, mottled case-hardened steel, checkered walnut, and a Jones-pattern rotary
## underlever that curls round the trigger guard and swings sideways.
static func _coach() -> Dictionary:
	var ch := Boxes.CASEHARD
	# (lighter than the other guns' colours: rounded parts catch less light than their flat tops)
	var steel := Color(0.66, 0.63, 0.6)
	var wood := Color(0.5, 0.33, 0.18)
	var cut := Color(0.47, 0.31, 0.17)
	var blue := Color(0.2, 0.22, 0.27)
	var brass := Color(0.86, 0.67, 0.33)
	var frame := [
		# the action body, thinning into the wrist, and the flat bar the barrels lie on
		Boxes.loft([[0, -0.003, -0.1, 0.074, 0.064], [0, -0.003, -0.07, 0.074, 0.066], [0, -0.004, -0.02, 0.066, 0.062], [0, -0.007, 0.03, 0.052, 0.054],
			[0, -0.01, 0.056, 0.045, 0.048]], steel, ch, 4.0, 20),
		Boxes.loft([[0, -0.0235, -0.099, 0.066, 0.025], [0, -0.0235, -0.16, 0.064, 0.025]], steel, ch, 6.0, 16),
		Boxes.loft([[-0.0325, -0.022, -0.168, 0.027, 0.027], [0.0325, -0.022, -0.168, 0.027, 0.027]], steel, ch),   # hinge knuckle
		Boxes.loft([[-0.034, -0.022, -0.168, 0.011, 0.011], [0.034, -0.022, -0.168, 0.011, 0.011]], DBLUED, MT),
		# top tang let into the wrist, with its screws
		Boxes.loft([[0, 0.026, -0.03, 0.02, 0.006], [0, 0.0225, 0.02, 0.016, 0.006], [0, 0.0145, 0.06, 0.012, 0.006], [0, 0.0065, 0.095, 0.009, 0.005]], steel, ch, 4.0, 12),
		Boxes.loft([[0, 0.0145, 0.055, 0.007, 0.007], [0, 0.0185, 0.056, 0.0065, 0.0065]], DBLUED, MT, 2.0, 10),
		# trigger guard and two triggers
		Boxes.loft([[0, -0.034, -0.038, 0.013, 0.005], [0, -0.05, -0.036, 0.011, 0.004], [0, -0.062, -0.026, 0.01, 0.004], [0, -0.0665, -0.008, 0.011, 0.004],
			[0, -0.0665, 0.014, 0.012, 0.004], [0, -0.06, 0.032, 0.011, 0.004], [0, -0.046, 0.046, 0.01, 0.004], [0, -0.038, 0.066, 0.01, 0.004], [0, -0.041, 0.1, 0.008, 0.004]], blue, MT, 4.0, 10),
		Boxes.loft([[0.004, -0.03, -0.012, 0.005, 0.008], [0.004, -0.044, -0.011, 0.005, 0.006], [0.004, -0.056, -0.017, 0.005, 0.004]], DBLUED, MT, 3.0, 8),
		Boxes.loft([[-0.004, -0.03, 0.012, 0.005, 0.008], [-0.004, -0.044, 0.013, 0.005, 0.006], [-0.004, -0.056, 0.007, 0.005, 0.004]], DBLUED, MT, 3.0, 8),
		# the stock: wrist, comb, belly, and a curved steel butt plate
		Boxes.loft([[0, -0.01, 0.05, 0.043, 0.046], [0, -0.0135, 0.075, 0.04, 0.043], [0, -0.0205, 0.105, 0.0385, 0.042], [0, -0.029, 0.13, 0.041, 0.05],
			[0, -0.0375, 0.16, 0.045, 0.066], [0, -0.047, 0.2, 0.049, 0.084], [0, -0.0565, 0.262, 0.051, 0.106]], wood, W, 2.5, 22),
		Boxes.loft([[0, -0.0565, 0.2615, 0.053, 0.109], [0, -0.057, 0.267, 0.0525, 0.109], [0, -0.058, 0.271, 0.045, 0.1]], DBLUED, MT, 2.6, 20),
		# checkered grip panels between two plain borders
		Boxes.loft([[0, -0.0147, 0.079, 0.0412, 0.0432], [0, -0.0217, 0.105, 0.0402, 0.0428], [0, -0.0287, 0.126, 0.0418, 0.0492]], cut, Boxes.CHECKER, 2.5, 22),
		# little brass oval on the wrist
		Boxes.loft([[0, 0.0, 0.113, 0.008, 0.006], [0, -0.0013, 0.119, 0.011, 0.0065], [0, -0.0028, 0.125, 0.008, 0.006]], brass, MT, 2.0, 12),
	]
	var barrels := [
		Boxes.loft([[0, 0.0315, -0.102, 0.013, 0.008], [0, 0.03, -0.17, 0.011, 0.008], [0, 0.0265, -0.3, 0.0095, 0.007], [0, 0.0255, -0.498, 0.008, 0.006]], DBLUED, MT, 5.0, 12),
		Boxes.loft([[0, -0.006, -0.12, 0.014, 0.012], [0, -0.003, -0.497, 0.01, 0.008]], DBLUED, MT, 5.0, 12),
		Boxes.loft([[0, 0.0275, -0.486, 0.005, 0.005], [0, 0.0315, -0.486, 0.0062, 0.0062], [0, 0.0345, -0.486, 0.004, 0.004]], brass, MT, 2.0, 12),   # bead
		[0, -0.018, -0.134, 0.026, 0.022, 0.062, blue, MT],   # the lump under the barrels
		# forend: iron, then a walnut handful with a checkered panel and a lip
		Boxes.loft([[0, -0.0145, -0.183, 0.069, 0.038], [0, -0.0145, -0.198, 0.0665, 0.0365]], steel, ch, 3.0, 20),
		Boxes.loft([[0, -0.0145, -0.197, 0.067, 0.037], [0, -0.0165, -0.24, 0.071, 0.041], [0, -0.0145, -0.3, 0.064, 0.036], [0, -0.012, -0.328, 0.057, 0.03],
			[0, -0.0115, -0.338, 0.06, 0.031], [0, -0.0105, -0.345, 0.052, 0.025]], wood, W, 2.7, 22),
		Boxes.loft([[0, -0.0156, -0.21, 0.07, 0.0393], [0, -0.0166, -0.24, 0.0725, 0.0424], [0, -0.0148, -0.296, 0.0662, 0.038]], cut, Boxes.CHECKER, 2.7, 22),
	]
	var hammers := []
	for sx: float in [1.0, -1.0]:
		var bx := 0.019 * sx
		# the barrel: thick at the chamber, a gentle taper, a slight swell at the muzzle
		barrels.append(_barrel(bx, 0.012, [[ZB, 0.0405], [-0.15, 0.0395], [-0.21, 0.0365], [-0.33, 0.0345], [-0.484, 0.033], [-0.491, 0.0345], [-0.5, 0.0342]], 0.027, blue, MT, 24))
		barrels.append(Boxes.loft([[bx, 0.012, -0.112, 0.0412, 0.0412], [bx, 0.012, -0.1155, 0.0412, 0.0412]], brass, MT, 2.0, 24))   # inlaid band
		# the fence: a dome behind each chamber, with the firing pin the hammer strikes
		frame.append(Boxes.loft([[bx, 0.012, -0.0995, 0.041, 0.041], [bx, 0.012, -0.086, 0.041, 0.041], [bx, 0.012, -0.072, 0.036, 0.036], [bx, 0.012, -0.061, 0.026, 0.026],
			[bx, 0.012, -0.055, 0.012, 0.012]], steel, ch, 2.0, 20))
		frame.append(Boxes.loft([[bx * 1.25, 0.021, -0.076, 0.012, 0.012], [bx * 1.32, 0.0285, -0.066, 0.0105, 0.0105]], steel, ch, 2.0, 12))
		frame.append(Boxes.loft([[bx * 1.32, 0.0285, -0.066, 0.0055, 0.0055], [bx * 1.36, 0.0325, -0.0605, 0.005, 0.005]], TIN, MT, 2.0, 10))
		frame.append(Boxes.loft([[bx, 0.012, -0.099, 0.005, 0.005], [bx, 0.012, -0.1003, 0.005, 0.005]], BORE, 0, 2.0, 10))
		# side lock plate, tapering back over the wrist, with its screws
		frame.append(Boxes.loft([[sx * 0.0355, -0.004, -0.074, 0.006, 0.018], [sx * 0.036, -0.004, -0.062, 0.007, 0.032], [sx * 0.035, -0.004, -0.03, 0.007, 0.038], [sx * 0.032, -0.005, 0.01, 0.007, 0.036],
			[sx * 0.0275, -0.008, 0.045, 0.006, 0.026], [sx * 0.022, -0.012, 0.072, 0.005, 0.01]], steel, ch, 3.5, 14))
		for sc: Vector2 in [Vector2(-0.012, -0.058), Vector2(-0.016, 0.018)]:
			var x0 := 0.0385 if sc.y < 0.0 else 0.0335
			frame.append(Boxes.loft([[sx * (x0 - 0.004), sc.x, sc.y, 0.007, 0.007], [sx * (x0 + 0.001), sc.x, sc.y, 0.0062, 0.0062]], DBLUED, MT, 2.0, 10))
		# the hammer, drawn cocked: a round boss, a curved neck, the nose over the pin, and a curled thumb spur
		var hx := 0.037 * sx
		hammers.append({"pivot": Vector3(hx, 0.008, -0.005), "chamber": 0 if sx > 0.0 else 1, "boxes": [
			Boxes.loft([[sx * 0.034, 0.008, -0.005, 0.019, 0.019], [sx * 0.042, 0.008, -0.005, 0.0185, 0.0185], [sx * 0.0435, 0.008, -0.005, 0.014, 0.014]], blue, MT, 2.0, 16),
			Boxes.loft([[sx * 0.043, 0.008, -0.005, 0.0075, 0.0075], [sx * 0.0448, 0.008, -0.005, 0.0065, 0.0065]], DBLUED, MT, 2.0, 10),
			Boxes.loft([[sx * 0.039, 0.008, -0.003, 0.008, 0.016], [sx * 0.0385, 0.022, 0.003, 0.0085, 0.014], [sx * 0.036, 0.036, 0.005, 0.009, 0.013], [sx * 0.032, 0.048, -0.001, 0.0095, 0.013],
				[sx * 0.0285, 0.0555, -0.013, 0.0095, 0.011], [sx * 0.0265, 0.0565, -0.029, 0.0085, 0.0095]], blue, MT, 2.8, 12),
			Boxes.loft([[sx * 0.034, 0.042, 0.002, 0.008, 0.012], [sx * 0.033, 0.055, 0.007, 0.0075, 0.009], [sx * 0.0325, 0.064, 0.015, 0.009, 0.0065], [sx * 0.0325, 0.0675, 0.026, 0.0125, 0.005],
				[sx * 0.0325, 0.066, 0.036, 0.0115, 0.0045]], blue, MT, 2.8, 12)]})
	return {
		"lever": {"pivot": Vector3(0, -0.052, -0.07), "axis": Vector3.UP, "angle": 1.15, "boxes": [
			Boxes.loft([[0, -0.034, -0.07, 0.018, 0.018], [0, -0.055, -0.07, 0.019, 0.019], [0, -0.0595, -0.07, 0.015, 0.015]], blue, MT, 2.0, 14),
			Boxes.loft([[0, -0.056, -0.072, 0.013, 0.007], [0, -0.0605, -0.05, 0.011, 0.007], [0, -0.071, -0.028, 0.01, 0.006], [0, -0.0735, -0.006, 0.0105, 0.006], [0, -0.0735, 0.014, 0.013, 0.006],
				[0, -0.069, 0.032, 0.0165, 0.006], [0, -0.0655, 0.041, 0.011, 0.005]], blue, MT, 2.8, 12)]},
		"hinge": Vector3(0, -0.022, -0.168), "open": 0.72,
		"chambers": [Vector3(0.019, 0.012, ZB), Vector3(-0.019, 0.012, ZB)],
		"trips": [[0, 1]], "bore": 0.027, "shell": 0.092, "hulls": [RED_HULL, RED_HULL],
		"eject": false, "hammers": hammers, "frame": frame, "barrels": barrels,
	}


## The Skinner: a wide side-by-side with two barrels as fat as drainpipes, all of it black (blackened steel, ebony stock),
## and picked out in heat-blued steel: muzzle rings, barrel bands, side locks, hammers, lever and guard.
static func _skinner() -> Dictionary:
	var black := Color(0.115, 0.115, 0.125)
	var ebony := Color(0.12, 0.11, 0.108)
	var cut := Color(0.085, 0.08, 0.08)
	var blue := Color(0.2, 0.29, 0.45)
	var by := 0.016
	var frame := [
		# the action body, thinning into the wrist, and the flat bar the barrels lie on
		Boxes.loft([[0, -0.004, -0.1, 0.104, 0.076], [0, -0.004, -0.07, 0.104, 0.078], [0, -0.005, -0.025, 0.09, 0.072], [0, -0.008, 0.025, 0.062, 0.058], [0, -0.01, 0.056, 0.047, 0.05]], black, MT, 4.0, 20),
		Boxes.loft([[0, -0.03, -0.099, 0.09, 0.028], [0, -0.03, -0.16, 0.086, 0.028]], black, MT, 6.0, 16),
		Boxes.loft([[-0.045, -0.03, -0.168, 0.03, 0.03], [0.045, -0.03, -0.168, 0.03, 0.03]], black, MT),
		Boxes.loft([[-0.0468, -0.03, -0.168, 0.015, 0.015], [0.0468, -0.03, -0.168, 0.015, 0.015]], blue, MT),
		# blued tang let into the wrist
		Boxes.loft([[0, 0.031, -0.035, 0.024, 0.007], [0, 0.0235, 0.02, 0.018, 0.007], [0, 0.0155, 0.06, 0.013, 0.006], [0, 0.0065, 0.095, 0.009, 0.005]], blue, MT, 4.0, 12),
		# guard and two triggers
		Boxes.loft([[0, -0.038, -0.042, 0.015, 0.005], [0, -0.054, -0.039, 0.013, 0.0045], [0, -0.067, -0.027, 0.012, 0.0045], [0, -0.0715, -0.008, 0.013, 0.0045], [0, -0.0715, 0.014, 0.014, 0.0045],
			[0, -0.063, 0.033, 0.013, 0.0045], [0, -0.048, 0.047, 0.011, 0.0045], [0, -0.039, 0.068, 0.011, 0.004], [0, -0.041, 0.1, 0.008, 0.004]], blue, MT, 4.0, 10),
		_trigger(0.005, -0.032, -0.012, 0.027),
		_trigger(-0.005, -0.032, 0.012, 0.027),
		# the stock: ebony, a cut grip between two blued rings, a blued butt plate
		Boxes.loft([[0, -0.01, 0.05, 0.045, 0.048], [0, -0.0135, 0.075, 0.042, 0.045], [0, -0.0205, 0.105, 0.0405, 0.044], [0, -0.029, 0.13, 0.043, 0.052],
			[0, -0.0375, 0.16, 0.047, 0.068], [0, -0.047, 0.2, 0.051, 0.086], [0, -0.0565, 0.262, 0.053, 0.108]], ebony, W, 2.5, 22),
		Boxes.loft([[0, -0.0147, 0.079, 0.0432, 0.0452], [0, -0.0217, 0.105, 0.0422, 0.0448], [0, -0.0287, 0.126, 0.0438, 0.0512]], cut, Boxes.CHECKER, 2.5, 22),
		Boxes.loft([[0, -0.0137, 0.0735, 0.0448, 0.0476], [0, -0.0147, 0.0785, 0.0446, 0.0474]], blue, MT, 2.5, 22),
		Boxes.loft([[0, -0.0287, 0.1265, 0.0455, 0.0535], [0, -0.0302, 0.1315, 0.0461, 0.0561]], blue, MT, 2.5, 22),
		Boxes.loft([[0, -0.0565, 0.2615, 0.055, 0.111], [0, -0.057, 0.267, 0.0545, 0.111], [0, -0.058, 0.271, 0.047, 0.102]], blue, MT, 2.6, 20),
	]
	var barrels := [
		# rib on top, rib below, bead
		Boxes.loft([[0, by + 0.0215, -0.102, 0.017, 0.01], [0, by + 0.0205, -0.17, 0.015, 0.01], [0, by + 0.0175, -0.32, 0.012, 0.009], [0, by + 0.0165, -0.536, 0.01, 0.008]], blue, MT, 5.0, 12),
		Boxes.loft([[0, by - 0.022, -0.12, 0.016, 0.014], [0, by - 0.0185, -0.536, 0.012, 0.01]], black, MT, 5.0, 12),
		_bead(by + 0.0195, -0.524, 0.0066),
		[0, -0.025, -0.134, 0.034, 0.026, 0.062, blue, MT],
		# forend: a blued iron, then ebony with a cut panel
		Boxes.loft([[0, -0.0195, -0.184, 0.096, 0.048], [0, -0.0195, -0.2, 0.0935, 0.0465]], blue, MT, 3.2, 20),
		Boxes.loft([[0, -0.0195, -0.199, 0.093, 0.046], [0, -0.022, -0.245, 0.097, 0.05], [0, -0.019, -0.31, 0.089, 0.044], [0, -0.0165, -0.34, 0.082, 0.038], [0, -0.016, -0.35, 0.085, 0.039], [0, -0.0145, -0.357, 0.075, 0.032]], ebony, W, 2.9, 22),
		Boxes.loft([[0, -0.0208, -0.213, 0.0962, 0.0487], [0, -0.0221, -0.245, 0.0986, 0.0515], [0, -0.0196, -0.305, 0.0916, 0.0461]], cut, Boxes.CHECKER, 2.9, 22),
	]
	var hammers := []
	for sx: float in [1.0, -1.0]:
		var bx := 0.0275 * sx
		# the barrel: a drainpipe, swelling at the mouth, with blued bands and a heavy blued muzzle ring
		barrels.append(_barrel(bx, by, [[ZB, 0.0535], [-0.15, 0.0525], [-0.22, 0.0495], [-0.36, 0.0475], [-0.512, 0.0475], [-0.522, 0.0515], [-0.54, 0.0525]], 0.04, black, MT, 24))
		barrels.append(_band(bx, by, -0.118, 0.0546, 0.009, blue, MT, 24))
		barrels.append(_band(bx, by, -0.385, 0.0502, 0.007, blue, MT, 24))
		barrels.append(_band(bx, by, -0.4, 0.0496, 0.003, blue, MT, 24))
		barrels.append(_band(bx, by, -0.529, 0.0545, 0.013, blue, MT, 24))
		# the fence behind the chamber, with its nipple
		frame.append(Boxes.loft([[bx, by, -0.0995, 0.054, 0.054], [bx, by, -0.086, 0.054, 0.054], [bx, by, -0.07, 0.047, 0.047], [bx, by, -0.057, 0.034, 0.034], [bx, by, -0.05, 0.015, 0.015]], black, MT, 2.0, 20))
		frame.append(Boxes.loft([[bx * 1.2, 0.028, -0.076, 0.015, 0.015], [bx * 1.27, 0.0365, -0.066, 0.0125, 0.0125]], black, MT, 2.0, 12))
		frame.append(Boxes.loft([[bx * 1.27, 0.0365, -0.066, 0.0062, 0.0062], [bx * 1.3, 0.041, -0.0605, 0.0055, 0.0055]], TIN, MT, 2.0, 10))
		frame.append(Boxes.loft([[bx, by, -0.099, 0.006, 0.006], [bx, by, -0.1003, 0.006, 0.006]], BORE, 0, 2.0, 10))
		# blued side lock, tapering back over the wrist
		frame.append(Boxes.loft([[sx * 0.0505, -0.004, -0.078, 0.006, 0.02], [sx * 0.051, -0.004, -0.064, 0.007, 0.036], [sx * 0.0485, -0.004, -0.03, 0.007, 0.042], [sx * 0.041, -0.006, 0.006, 0.007, 0.038],
			[sx * 0.031, -0.009, 0.042, 0.006, 0.027], [sx * 0.0235, -0.012, 0.072, 0.005, 0.01]], blue, MT, 3.5, 14))
		frame.append(_screw(sx, 0.0545, -0.012, -0.06))
		frame.append(_screw(sx, 0.0425, -0.017, 0.012))
		# the hammer, drawn cocked: boss, curved neck, nose over the nipple, curled spur
		hammers.append({"pivot": Vector3(0.05 * sx, 0.01, -0.005), "chamber": 0 if sx > 0.0 else 1, "boxes": [
			Boxes.loft([[sx * 0.044, 0.01, -0.005, 0.022, 0.022], [sx * 0.053, 0.01, -0.005, 0.0215, 0.0215], [sx * 0.0545, 0.01, -0.005, 0.016, 0.016]], blue, MT, 2.0, 16),
			Boxes.loft([[sx * 0.054, 0.01, -0.005, 0.0085, 0.0085], [sx * 0.056, 0.01, -0.005, 0.0075, 0.0075]], black, MT, 2.0, 10),
			Boxes.loft([[sx * 0.05, 0.01, -0.003, 0.009, 0.018], [sx * 0.049, 0.026, 0.003, 0.0095, 0.016], [sx * 0.0455, 0.042, 0.005, 0.01, 0.0145], [sx * 0.041, 0.055, -0.001, 0.0105, 0.0145],
				[sx * 0.0375, 0.0635, -0.013, 0.0105, 0.012], [sx * 0.0355, 0.065, -0.03, 0.0095, 0.0105]], blue, MT, 2.8, 12),
			Boxes.loft([[sx * 0.043, 0.049, 0.002, 0.009, 0.013], [sx * 0.042, 0.063, 0.007, 0.0085, 0.01], [sx * 0.0415, 0.0725, 0.015, 0.01, 0.0072], [sx * 0.0415, 0.0765, 0.027, 0.014, 0.0055],
				[sx * 0.0415, 0.075, 0.038, 0.013, 0.005]], blue, MT, 2.8, 12)]})
	return {
		"lever": {"pivot": Vector3(0, -0.056, -0.074), "axis": Vector3.UP, "angle": 1.15, "boxes": [
			Boxes.loft([[0, -0.038, -0.074, 0.021, 0.021], [0, -0.06, -0.074, 0.022, 0.022], [0, -0.065, -0.074, 0.017, 0.017]], blue, MT, 2.0, 14),
			Boxes.loft([[0, -0.061, -0.076, 0.015, 0.008], [0, -0.066, -0.052, 0.013, 0.008], [0, -0.0765, -0.028, 0.012, 0.0065], [0, -0.079, -0.006, 0.012, 0.0065], [0, -0.079, 0.014, 0.015, 0.0065],
				[0, -0.0745, 0.033, 0.019, 0.0065], [0, -0.071, 0.043, 0.012, 0.0055]], blue, MT, 2.8, 12)]},
		"hinge": Vector3(0, -0.03, -0.168), "open": 0.72,
		"chambers": [Vector3(0.0275, by, ZB), Vector3(-0.0275, by, ZB)],
		"trips": [[0, 1]], "bore": 0.04, "shell": 0.1, "hulls": [Color(0.1, 0.1, 0.11), Color(0.1, 0.1, 0.11)],
		"eject": false, "hammers": hammers, "frame": frame, "barrels": barrels,
	}


## A shotgun shell, origin at the centre of its rim, pointing -Z: paper (or brass/copper) hull, brass head. A fired one is
## open and black inside.
static func shell(len: float, d: float, hull: Color, fired := false) -> Array:
	var r := d * 0.5
	var metal := hull == BRASS or hull == COPPER
	var body := [[len * 0.24, r * 0.93], [len * 0.93, r * 0.93]]
	if fired:
		body.append_array([[len * 0.99, r * 0.97], [len * 0.99, r * 0.86, BORE], [len * 0.35, r * 0.86, BORE], [len * 0.35, 0.0]])
	else:       # rolled edge round a card
		body.append_array([[len * 0.98, r * 0.88], [len * 0.99, r * 0.76], [len * 0.97, r * 0.68, PAPER], [len * 0.97, 0.0]])
	var col := hull
	if metal:
		col = GOLD if hull == BRASS else Color(0.63, 0.39, 0.27)
	return [
		turned(Vector3.ZERO, Vector3.FORWARD, body, col, BRASSM if metal else 0, 14),
		turned(Vector3.ZERO, Vector3.FORWARD, [[-0.003, 0.0], [-0.003, r * 1.08], [-0.002, r * 1.16], [0.0012, r * 1.16], [0.002, r], [len * 0.25, r], [len * 0.262, r * 0.92]], GOLD, BRASSM, 14),
		turned(Vector3.ZERO, Vector3.FORWARD, [[-0.0032 if fired else -0.004, 0.0], [-0.004, r * 0.2], [-0.0035, r * 0.3], [-0.0028, r * 0.32]], Color(0.74, 0.42, 0.25), BRASSM, 8),
	]


# ---------------------------------------------------------------- hands, pan, boot

const GLOVE := Color(0.62, 0.42, 0.24)      # buckskin work gloves
const SEAM := Color(0.4, 0.26, 0.14)
const LEATHER := Color(0.32, 0.19, 0.1)
const DENIM := Color(0.24, 0.3, 0.45)

## The left hand that loads: origin = where the shells' rims sit between the fingers, shells point -Z.
## The forearm hangs down from the hand (local -Y), so it never comes up between you and the gun. (In this frame a pair of
## shells lies slanting, from low left to high right: the hand is turned by BreakAction.HAND_ROLL.)
static var HAND := _hand()


## A finger along these points [x, y, z, thickness]: round, with a rounded tip.
static func _finger(pts: Array, col := GLOVE) -> Array:
	var rings := []
	for q: Array in pts:
		rings.append([q[0], q[1], q[2], q[3], q[3] * 0.95])
	var a := Vector3(pts[-2][0], pts[-2][1], pts[-2][2])
	var b := Vector3(pts[-1][0], pts[-1][1], pts[-1][2])
	var d := (b - a).normalized()
	var w: float = pts[-1][3]
	for e in [[0.22, 0.86], [0.38, 0.5]]:
		var p: Vector3 = b + d * w * e[0]
		rings.append([p.x, p.y, p.z, w * e[1], w * e[1]])
	return Boxes.loft(rings, col, Boxes.LEATHER, 2.2, 10)


static func _hand() -> Array:
	var l := [
		# palm and back of the hand, the ball of the thumb
		Boxes.loft([[0.001, -0.07, 0.04, 0.043, 0.032], [0.001, -0.052, 0.035, 0.052, 0.035], [0.0, -0.025, 0.029, 0.066, 0.036], [-0.003, 0.0, 0.026, 0.07, 0.033], [-0.004, 0.014, 0.024, 0.066, 0.027], [-0.004, 0.02, 0.023, 0.055, 0.018]], GLOVE, Boxes.LEATHER, 2.8, 18),
		Boxes.loft([[0.016, -0.058, 0.032, 0.022, 0.022], [0.027, -0.04, 0.026, 0.027, 0.027], [0.031, -0.024, 0.018, 0.023, 0.023]], GLOVE, Boxes.LEATHER, 2.2, 12),
		# thumb: along the near side of the shells
		_finger([[0.028, -0.036, 0.026, 0.021], [0.034, -0.02, 0.012, 0.0195], [0.031, -0.0135, -0.006, 0.018], [0.0245, -0.0125, -0.02, 0.0165]]),
		# four fingers over the top
		_finger([[0.021, 0.006, 0.027, 0.0185], [0.0195, 0.026, 0.0225, 0.0185], [0.0165, 0.037, 0.008, 0.0172], [0.0125, 0.0375, -0.012, 0.016]]),
		_finger([[0.0035, 0.01, 0.028, 0.0188], [0.001, 0.031, 0.0225, 0.0188], [-0.003, 0.0385, 0.006, 0.0175], [-0.0065, 0.0315, -0.013, 0.0162]]),
		_finger([[-0.0145, 0.008, 0.0275, 0.018], [-0.0175, 0.0265, 0.0215, 0.018], [-0.02, 0.027, 0.004, 0.0168], [-0.0195, 0.0165, -0.011, 0.0155]]),
		_finger([[-0.031, 0.002, 0.026, 0.0162], [-0.0345, 0.0165, 0.02, 0.0162], [-0.0355, 0.0145, 0.004, 0.015], [-0.032, 0.004, -0.008, 0.014]]),
		# the glove's flared cuff with a dark binding, and a strap across the wrist
		Boxes.loft([[0.001, -0.062, 0.0385, 0.045, 0.036], [0.0, -0.085, 0.0365, 0.054, 0.046], [0.0, -0.108, 0.0305, 0.066, 0.058]], GLOVE, Boxes.LEATHER, 2.3, 18),
		Boxes.loft([[0.0, -0.104, 0.0317, 0.0665, 0.0585], [0.0, -0.107, 0.0308, 0.0695, 0.0615], [0.0, -0.1115, 0.0294, 0.0695, 0.0615], [0.0, -0.1135, 0.0288, 0.066, 0.058]], SEAM, Boxes.LEATHER, 2.3, 18),
		Boxes.loft([[0.001, -0.066, 0.0382, 0.0475, 0.0385], [0.001, -0.069, 0.0381, 0.0492, 0.0405], [0.0, -0.0745, 0.0376, 0.0512, 0.0425], [0.0, -0.0775, 0.0373, 0.051, 0.042]], SEAM, Boxes.LEATHER, 2.3, 18),
		_tack(Vector3(0.0, -0.0715, 0.0585), Vector3(0, 0.1, 1), 0.0085),
		# a denim sleeve with a few soft folds; the arm runs down and back to your left shoulder, clear of the gun
		Boxes.loft([[0.0, -0.106, 0.031, 0.046, 0.04], [0.0, -0.122, 0.0265, 0.0565, 0.049], [0.003, -0.139, 0.021, 0.0485, 0.043], [0.0, -0.16, 0.0145, 0.0595, 0.053], [-0.003, -0.181, 0.008, 0.0525, 0.047], [0.0, -0.21, -0.0005, 0.063, 0.057],
			[0.003, -0.24, -0.0095, 0.0585, 0.053], [0.0, -0.29, -0.024, 0.069, 0.063], [0.0, -0.47, -0.078, 0.078, 0.072]], DENIM, Boxes.CLOTH, 2.2, 18),
	]
	for q: Array in [[0.0185, 0.0445], [0.0015, 0.0455], [-0.016, 0.045]]:      # stitched ridges on the back of the glove
		l.append(Boxes.loft([[q[0] * 0.8, -0.035, q[1] + 0.0035, 0.002, 0.002], [q[0] * 0.92, -0.018, q[1] + 0.0005, 0.0032, 0.003], [q[0], 0.002, q[1] - 0.0025, 0.002, 0.002]], SEAM, Boxes.LEATHER, 2.0, 6))
	return l


## Cast-iron frying pan held in the left hand, used to parry. Origin = the grip, pan face points -Z
## (rim and cooking side towards the player when raised like a shield).
static var PAN := _pan()


static func _pan() -> Array:
	var iron := Color(0.2, 0.2, 0.22)
	var inner := Color(0.27, 0.255, 0.25)
	var worn := Color(0.36, 0.35, 0.35)
	var c := Vector3(0, 0.27, 0)
	var l := [
		# back, flared side, rolled lip, then the cooking side coming in again
		turned(c, Vector3.BACK, [[-0.0085, 0.0], [-0.0085, 0.066], [-0.0105, 0.07], [-0.0105, 0.078], [-0.0085, 0.082], [-0.0055, 0.0915], [0.004, 0.0985], [0.034, 0.1115], [0.0375, 0.116, worn], [0.041, 0.1175, worn], [0.0438, 0.1155, worn], [0.044, 0.1115, worn],
			[0.041, 0.1085, inner], [0.008, 0.094, inner], [0.0025, 0.087, inner], [0.0008, 0.079, inner], [0.0008, 0.0]], iron, MT, 32),
		# handle: an iron tongue riveted under the rim, a wooden grip with a ferrule, a ring to hang it by
		Boxes.loft([[0, 0.176, 0.0265, 0.044, 0.006], [0, 0.166, 0.0245, 0.04, 0.0095], [0, 0.152, 0.0175, 0.028, 0.0105], [0, 0.135, 0.007, 0.0215, 0.0115], [0, 0.118, 0.001, 0.022, 0.0125], [0, 0.1, 0.0, 0.022, 0.0135]], iron, MT, 3.2, 14),
		turned(Vector3(0, 0.0, 0), Vector3.DOWN, [[-0.124, 0.0125], [-0.122, 0.0165], [-0.112, 0.0172], [-0.108, 0.0162]], worn, MT, 16),
		Boxes.loft([[0, 0.112, 0, 0.031, 0.0265], [0, 0.095, 0, 0.037, 0.031], [0, 0.055, 0, 0.035, 0.029], [0, 0.01, 0, 0.034, 0.029], [0, -0.022, 0, 0.04, 0.034], [0, -0.036, 0, 0.038, 0.032], [0, -0.042, 0, 0.026, 0.022]], Color(0.42, 0.24, 0.13), W, 2.3, 18),
	]
	for sx: float in [1.0, -1.0]:
		l.append(_tack(Vector3(sx * 0.0125, 0.168, 0.03), Vector3(0, 0.12, 1), 0.0105, worn, MT, 10))
	# hanging ring
	var ring := []
	for k in 13:
		var a := TAU * k / 12.0
		ring.append([0, -0.053 + cos(a) * 0.0135, sin(a) * 0.0135, 0.0045, 0.0045])
	l.append(Boxes.loft(ring, worn, MT, 2.0, 6))
	# the fist, made with the handle lying along x, then stood up: palm to the left, fingers round the front, thumb behind
	var fist := [
		Boxes.loft([[-0.034, 0.024, 0.001, 0.038, 0.026], [-0.024, 0.0265, 0.001, 0.05, 0.03], [0.02, 0.0275, 0.0, 0.054, 0.031], [0.048, 0.0265, -0.001, 0.05, 0.029], [0.057, 0.025, -0.002, 0.036, 0.021]], GLOVE, Boxes.LEATHER, 2.8, 16),
		_finger([[0.0, 0.037, 0.015, 0.024], [0.02, 0.028, 0.0265, 0.0225], [0.039, 0.012, 0.0285, 0.021], [0.051, -0.008, 0.0245, 0.0185]]),
	]
	for k in 4:
		var x := 0.043 - k * 0.0212
		var w := [0.0205, 0.021, 0.0205, 0.018][k] as float
		fist.append(_finger([[x, 0.03, -0.021, w], [x, 0.012, -0.0305, w], [x, -0.012, -0.0285, w * 0.97], [x, -0.0275, -0.013, w * 0.94], [x, -0.0275, 0.005, w * 0.88], [x, -0.0205, 0.0145, w * 0.8]]))
	fist.append_array([
		Boxes.loft([[-0.03, 0.022, 0.003, 0.046, 0.042], [-0.052, 0.019, 0.007, 0.056, 0.052], [-0.08, 0.014, 0.012, 0.072, 0.068]], GLOVE, Boxes.LEATHER, 2.3, 18),
		Boxes.loft([[-0.036, 0.0215, 0.004, 0.051, 0.047], [-0.039, 0.021, 0.0045, 0.053, 0.049], [-0.045, 0.02, 0.0055, 0.056, 0.052], [-0.048, 0.0195, 0.006, 0.0555, 0.0515]], SEAM, Boxes.LEATHER, 2.3, 18),
		Boxes.loft([[-0.076, 0.0145, 0.0115, 0.0725, 0.0685], [-0.079, 0.014, 0.012, 0.0755, 0.0715], [-0.084, 0.013, 0.013, 0.0755, 0.0715], [-0.086, 0.0125, 0.0135, 0.072, 0.068]], SEAM, Boxes.LEATHER, 2.3, 18),
		Boxes.loft([[-0.078, 0.0135, 0.012, 0.056, 0.054], [-0.096, 0.011, 0.015, 0.07, 0.067], [-0.115, 0.008, 0.019, 0.064, 0.062], [-0.14, 0.004, 0.024, 0.077, 0.074], [-0.165, 0.001, 0.028, 0.072, 0.069], [-0.2, -0.002, 0.033, 0.084, 0.08],
			[-0.255, -0.004, 0.04, 0.09, 0.086]], DENIM, Boxes.CLOTH, 2.2, 18),
	])
	l.append(group(fist, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 0.02, 0))))
	return l


## The boot that kicks: toe towards -Z, sole at y -0.075.
static var BOOT := _boot()


static func _boot() -> Array:
	var hide := Color(0.4, 0.24, 0.13)
	var dark := Color(0.2, 0.12, 0.07)
	var stitch := Color(0.68, 0.5, 0.3)
	var steel := Color(0.6, 0.6, 0.62)
	var l := [
		# foot: heel, instep, a narrow toe
		Boxes.loft([[0, -0.01, 0.148, 0.07, 0.085], [0, -0.004, 0.13, 0.1, 0.112], [0, 0.004, 0.09, 0.112, 0.135], [0, 0.0, 0.035, 0.108, 0.13], [0, -0.013, -0.015, 0.113, 0.1], [0, -0.025, -0.065, 0.12, 0.076],
			[0, -0.031, -0.105, 0.108, 0.062], [0, -0.035, -0.137, 0.078, 0.05], [0, -0.038, -0.155, 0.046, 0.036]], hide, Boxes.LEATHER, 2.5, 20),
		# toe cap seam and vamp stitching
		Boxes.loft([[0, -0.0295, -0.093, 0.114, 0.068], [0, -0.03, -0.0975, 0.113, 0.0665]], stitch, 0, 2.5, 20),
		# shaft, wrinkled at the ankle, wider at the calf
		Boxes.loft([[0, 0.02, 0.085, 0.108, 0.115], [0, 0.055, 0.082, 0.113, 0.128], [0, 0.075, 0.083, 0.105, 0.118], [0, 0.098, 0.083, 0.115, 0.13], [0, 0.118, 0.084, 0.108, 0.122], [0, 0.17, 0.084, 0.124, 0.138], [0, 0.25, 0.083, 0.136, 0.15], [0, 0.312, 0.082, 0.142, 0.156]], hide, Boxes.LEATHER, 2.3, 20),
		Boxes.loft([[0, 0.303, 0.082, 0.1435, 0.1575], [0, 0.306, 0.082, 0.1475, 0.1615], [0, 0.318, 0.082, 0.1475, 0.1615], [0, 0.321, 0.082, 0.142, 0.156]], dark, Boxes.LEATHER, 2.3, 20),
		# welted sole and stacked, undercut heel
		Boxes.loft([[0, -0.063, 0.15, 0.082, 0.016], [0, -0.063, 0.115, 0.108, 0.016], [0, -0.063, 0.05, 0.1, 0.016], [0, -0.066, -0.01, 0.112, 0.016], [0, -0.067, -0.065, 0.13, 0.016], [0, -0.066, -0.11, 0.115, 0.016], [0, -0.064, -0.145, 0.08, 0.015], [0, -0.062, -0.163, 0.045, 0.013]], dark, Boxes.LEATHER, 5.0, 14),
		Boxes.loft([[0, -0.066, 0.108, 0.1, 0.088], [0, -0.085, 0.105, 0.092, 0.08], [0, -0.1, 0.102, 0.084, 0.072]], dark, Boxes.LEATHER, 3.2, 16),
		# spur: strap, band round the heel, shank and rowel
		_tack(Vector3(0.0575, 0.012, 0.052), Vector3(1, 0, 0), 0.022, steel, MT, 12),
		_tack(Vector3(-0.0575, 0.012, 0.052), Vector3(-1, 0, 0), 0.022, steel, MT, 12),
		Boxes.loft([[0, 0.014, 0.142, 0.016, 0.012], [0, 0.017, 0.165, 0.011, 0.01], [0, 0.012, 0.186, 0.009, 0.012]], steel, MT, 2.4, 10),
		# the trouser leg pulled over the top
		Boxes.loft([[0, 0.31, 0.083, 0.15, 0.164], [0, 0.288, 0.084, 0.165, 0.18], [0, 0.284, 0.084, 0.176, 0.19], [0, 0.31, 0.085, 0.17, 0.184], [0, 0.34, 0.086, 0.176, 0.19], [0, 0.4, 0.088, 0.17, 0.184], [0, 0.51, 0.09, 0.182, 0.196]], DENIM, Boxes.CLOTH, 2.3, 20),
	]
	for sx: float in [1.0, -1.0]:
		l.append(Boxes.loft([[sx * 0.057, 0.012, 0.05, 0.006, 0.016], [sx * 0.059, 0.013, 0.09, 0.006, 0.016], [sx * 0.055, 0.014, 0.125, 0.006, 0.016], [sx * 0.037, 0.014, 0.152, 0.006, 0.016], [sx * 0.014, 0.014, 0.166, 0.006, 0.016]], steel, MT, 4.0, 8))
		# a line of stitching up the shaft, curling over at the top
		l.append(Boxes.loft([[sx * 0.0585, 0.14, 0.084, 0.003, 0.004], [sx * 0.064, 0.19, 0.07, 0.003, 0.004], [sx * 0.0685, 0.24, 0.078, 0.003, 0.004], [sx * 0.071, 0.275, 0.098, 0.003, 0.004]], stitch, 0, 2.0, 6))
	for k in 8:     # rowel
		var a := TAU * k / 8.0
		var p := Vector3(0, 0.006, 0.196)
		l.append(Boxes.rod(p, p + Vector3(0, cos(a), sin(a)) * 0.019, 0.0032, 0.0016, steel, MT, 5))
	return l
