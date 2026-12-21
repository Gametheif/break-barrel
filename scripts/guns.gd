class_name Guns
## The five player shotguns: stats + first-person models. All five are break-actions, as built in the
## 1860s-90s (blued steel, case-hardened actions, oiled walnut, a little brass; nothing glows), each with
## a different way of opening:
##   0 Quad Barrel     4 barrels in a block, top lever, hammerless, ejectors throw the fired hulls out
##   1 Coach Gun       short side-by-side, rotary underlever round the trigger guard, two hammers
##   2 Tremor Single   one heavy 10-bore barrel, side lever, one hammer, ejector
##   3 Cinder Burst    brass over-under with bell mouths, snap underlever, brass shells
##   4 Kindling Coach  side-by-side with a copper oil tank, top lever, two hammers
## All have ejectors: the fired hulls pop out as the gun breaks open.
## Models are box lists for Boxes.mesh(): [cx,cy,cz, sx,sy,sz, color, mat, rx,ry,rz] in gun space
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

static var LIST := [
	{
		"name": "Quad Barrel", "desc": "Four barrels · tight spread", "pellets": 9, "spread": 0.06, "dmg": 13.0,
		"cooldown": 0.42, "mag": 4, "kick": 0.045, "recoil": 1.0, "shake": 0.28, "knock": 3.0,
		"sound": "quad", "muzzle": Vector3(0, 0.012, -0.62),
		"action": {
			"lever": {"pivot": Vector3(0, 0.054, -0.085), "axis": Vector3.UP, "angle": 0.65, "boxes": [
				[0, 0.054, -0.058, 0.016, 0.008, 0.056, BLUED, MT], [0.004, 0.055, -0.03, 0.022, 0.009, 0.012, BLUED, MT]]},
			"hinge": Vector3(0, -0.036, -0.168), "open": 0.62,
			"chambers": [Vector3(0.018, 0.03, ZB), Vector3(-0.018, 0.03, ZB), Vector3(0.018, -0.006, ZB), Vector3(-0.018, -0.006, ZB)],
			"trips": [[0, 1], [2, 3]], "bore": 0.026, "shell": 0.09, "hulls": [RED_HULL, RED_HULL, RED_HULL, RED_HULL],
			"eject": true, "hammers": [],
			"frame": [
				[0, 0.002, -0.04, 0.078, 0.094, 0.12, CASE, MT], [0, 0.051, -0.02, 0.03, 0.006, 0.07, CASE, MT],
				[0, 0.059, -0.085, 0.011, 0.005, 0.011, DBLUED, MT],
				[0, -0.036, -0.1375, 0.072, 0.024, 0.075, CASE, MT], [0, -0.04, -0.171, 0.076, 0.018, 0.012, DBLUED, MT],
				[0.039, -0.008, -0.05, 0.003, 0.05, 0.08, DBLUED, MT], [-0.039, -0.008, -0.05, 0.003, 0.05, 0.08, DBLUED, MT],
				[0, -0.068, 0.0, 0.012, 0.012, 0.08, BLUED, MT], [0, -0.058, -0.006, 0.006, 0.028, 0.006, DBLUED, 0],
				[0, -0.058, 0.016, 0.006, 0.028, 0.006, DBLUED, 0],
				[0, -0.022, 0.08, 0.046, 0.058, 0.08, WALNUT, W], [0, -0.04, 0.19, 0.054, 0.086, 0.17, WALNUT, W, 0.08, 0, 0],
				[0, -0.048, 0.276, 0.056, 0.096, 0.012, DBLUED, MT, 0.08, 0, 0]],
			"barrels": [
				[0.018, 0.03, -0.36, 0.034, 0.034, 0.52, BLUED, MT], [-0.018, 0.03, -0.36, 0.034, 0.034, 0.52, BLUED, MT],
				[0.018, -0.006, -0.36, 0.034, 0.034, 0.52, BLUED, MT], [-0.018, -0.006, -0.36, 0.034, 0.034, 0.52, BLUED, MT],
				[0.018, 0.03, -0.621, 0.025, 0.025, 0.003, BORE], [-0.018, 0.03, -0.621, 0.025, 0.025, 0.003, BORE],
				[0.018, -0.006, -0.621, 0.025, 0.025, 0.003, BORE], [-0.018, -0.006, -0.621, 0.025, 0.025, 0.003, BORE],
				[0.018, 0.03, -0.099, 0.025, 0.025, 0.002, BORE], [-0.018, 0.03, -0.099, 0.025, 0.025, 0.002, BORE],
				[0.018, -0.006, -0.099, 0.025, 0.025, 0.002, BORE], [-0.018, -0.006, -0.099, 0.025, 0.025, 0.002, BORE],
				[0, 0.0505, -0.36, 0.012, 0.007, 0.5, DBLUED, MT], [0, 0.057, -0.6, 0.007, 0.007, 0.007, BRASS, MT],
				[0, 0.012, -0.58, 0.074, 0.074, 0.016, DBLUED, MT], [0, 0.012, -0.3, 0.073, 0.073, 0.012, DBLUED, MT],
				[0, -0.034, -0.135, 0.03, 0.022, 0.062, BLUED, MT],
				[0, -0.038, -0.19, 0.07, 0.032, 0.02, CASE, MT], [0, -0.04, -0.29, 0.068, 0.036, 0.18, WALNUT, W],
				[0, -0.056, -0.3, 0.012, 0.004, 0.05, DBLUED, MT]],
		},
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
		"action": {
			# side lever on the left of the action, pressed down with the thumb
			"lever": {"pivot": Vector3(-0.039, -0.004, -0.02), "axis": Vector3.RIGHT, "angle": -0.5, "boxes": [
				[-0.039, -0.004, -0.02, 0.01, 0.016, 0.016, DBLUED, MT], [-0.039, 0.004, -0.058, 0.008, 0.012, 0.07, BLUED, MT, 0.2, 0, 0],
				[-0.04, 0.013, -0.094, 0.011, 0.016, 0.014, BLUED, MT]]},
			"hinge": Vector3(0, -0.02, -0.168), "open": 0.8,
			"chambers": [Vector3(0, 0.015, ZB)],
			"trips": [[0]], "bore": 0.034, "shell": 0.1, "hulls": [GREEN_HULL],
			"eject": true,
			"hammers": [
				{"pivot": Vector3(0, 0.03, 0.015), "chamber": 0, "boxes": [
					[0, 0.05, 0.02, 0.014, 0.045, 0.02, BLUED, MT, -0.45, 0, 0], [0, 0.072, 0.036, 0.016, 0.01, 0.024, BLUED, MT]]}],
			"frame": [
				[0, -0.003, -0.04, 0.07, 0.08, 0.12, CASE, MT], [0, 0.039, -0.03, 0.03, 0.006, 0.05, CASE, MT],
				[0, -0.02, -0.1375, 0.06, 0.024, 0.075, CASE, MT],
				[0, -0.06, 0.0, 0.012, 0.012, 0.07, BLUED, MT], [0, -0.05, 0.01, 0.006, 0.03, 0.006, DBLUED, 0],
				[0, -0.03, 0.08, 0.05, 0.065, 0.08, WALNUT, W], [0, -0.055, 0.18, 0.062, 0.1, 0.16, WALNUT, W, 0.14, 0, 0],
				[0.02, -0.03, 0.17, 0.02, 0.05, 0.1, DWALNUT, W, 0.14, 0, 0],
				[0, -0.068, 0.262, 0.064, 0.112, 0.012, DBLUED, MT, 0.14, 0, 0]],
			"barrels": [
				[0, 0.015, -0.38, 0.046, 0.046, 0.56, BLUED, MT], [0, 0.015, -0.661, 0.034, 0.034, 0.003, BORE],
				[0, 0.015, -0.099, 0.034, 0.034, 0.002, BORE],
				[0, 0.04, -0.38, 0.012, 0.006, 0.5, DBLUED, MT], [0, 0.045, -0.64, 0.008, 0.008, 0.008, BRASS, MT],
				[0, 0.015, -0.12, 0.052, 0.052, 0.04, BLUED, MT],
				[0, -0.019, -0.134, 0.024, 0.02, 0.062, BLUED, MT],
				[0, -0.02, -0.19, 0.058, 0.03, 0.02, CASE, MT], [0, -0.02, -0.3, 0.054, 0.034, 0.2, WALNUT, W],
				[0, -0.038, -0.36, 0.05, 0.004, 0.012, DBLUED, MT]],
		},
	},
	{
		"name": "Cinder Burst", "desc": "Brass over-under · red-hot slug bursts into shrapnel", "projectile": true, "pellets": 14, "spread": 0.03,
		"dmg": 9.0, "cooldown": 0.55, "mag": 2, "kick": 0.085, "recoil": 1.6, "shake": 0.4, "knock": 0.0,
		"sound": "fireball", "muzzle": Vector3(0, 0.016, -0.53),
		"action": {
			# snap underlever in front of the trigger guard, pulled down
			"lever": {"pivot": Vector3(0, -0.05, -0.085), "axis": Vector3.RIGHT, "angle": 0.55, "boxes": [
				[0, -0.051, -0.085, 0.016, 0.012, 0.012, BRASS, MT], [0, -0.054, -0.05, 0.013, 0.008, 0.066, BRASS, MT],
				[0, -0.058, -0.017, 0.018, 0.012, 0.012, BRASS, MT]]},
			"hinge": Vector3(0, -0.034, -0.168), "open": 0.7,
			"chambers": [Vector3(0, 0.036, ZB), Vector3(0, -0.004, ZB)],
			"trips": [[0], [1]], "bore": 0.028, "shell": 0.088, "hulls": [BRASS, BRASS],
			"eject": false, "hammers": [],
			"frame": [
				[0, 0.012, -0.04, 0.07, 0.1, 0.12, BRASS, MT], [0, 0.066, -0.03, 0.026, 0.008, 0.05, BRASS, MT],
				[0.0355, 0.012, -0.05, 0.002, 0.06, 0.07, CASE, MT], [-0.0355, 0.012, -0.05, 0.002, 0.06, 0.07, CASE, MT],
				[0, -0.034, -0.1375, 0.064, 0.022, 0.075, BRASS, MT],
				[0, -0.066, 0.006, 0.012, 0.012, 0.08, BRASS, MT], [0, -0.054, 0.016, 0.006, 0.03, 0.006, BLUED, 0],
				[0, -0.025, 0.08, 0.05, 0.065, 0.09, WALNUT, W], [0, -0.052, 0.19, 0.06, 0.1, 0.17, WALNUT, W, 0.16, 0, 0],
				[0, -0.066, 0.274, 0.062, 0.112, 0.012, BRASS, MT, 0.16, 0, 0]],
			"barrels": [
				[0, 0.036, -0.3, 0.038, 0.038, 0.4, BRASS, MT], [0, -0.004, -0.3, 0.038, 0.038, 0.4, BRASS, MT],
				[0, 0.036, -0.48, 0.044, 0.044, 0.03, BRASS, MT], [0, 0.036, -0.5, 0.052, 0.052, 0.018, BRASS, MT],
				[0, 0.036, -0.518, 0.06, 0.06, 0.02, BRASS, MT], [0, 0.036, -0.529, 0.046, 0.046, 0.003, BORE],
				[0, -0.004, -0.482, 0.042, 0.042, 0.03, BRASS, MT], [0, -0.004, -0.502, 0.049, 0.049, 0.018, BRASS, MT],
				[0, -0.004, -0.52, 0.057, 0.057, 0.02, BRASS, MT], [0, -0.004, -0.531, 0.043, 0.043, 0.003, BORE],
				[0, 0.036, -0.099, 0.028, 0.028, 0.002, BORE], [0, -0.004, -0.099, 0.028, 0.028, 0.002, BORE],
				[0, 0.016, -0.2, 0.05, 0.08, 0.012, DBLUED, MT], [0, 0.016, -0.38, 0.05, 0.08, 0.012, DBLUED, MT],
				[0, 0.058, -0.3, 0.008, 0.006, 0.36, BRASS, MT],
				[0, -0.031, -0.134, 0.022, 0.018, 0.062, BRASS, MT],
				[0, -0.034, -0.19, 0.06, 0.028, 0.02, BRASS, MT], [0, -0.034, -0.28, 0.05, 0.03, 0.16, WALNUT, W]],
		},
	},
	{
		# side-by-side converted for fire: the left barrel fed from a copper coal-oil reservoir slung
		# under it (a hand pump forces the oil out in a spray), the right one loaded with paper
		# cartridges of strike-anywhere matches lit by the cap. A tin match safe rides on top.
		"name": "Kindling Coach", "desc": "Left barrel sprays lamp oil · right barrel throws lit matches", "oil": true,
		"pellets": 0, "spread": 0.0, "dmg": 0.0,
		"cooldown": 0.175, "mag": 2, "kick": 0.06, "recoil": 1.2, "shake": 0.25, "knock": 0.0,
		"sound": "spray", "muzzle": Vector3(0, 0.012, -0.6),
		"action": {
			"lever": {"pivot": Vector3(0, 0.036, -0.085), "axis": Vector3.UP, "angle": 0.6, "boxes": [
				[0, 0.036, -0.06, 0.014, 0.008, 0.05, BLUED, MT], [0.005, 0.037, -0.035, 0.024, 0.009, 0.012, BLUED, MT]]},
			"hinge": Vector3(0, -0.022, -0.168), "open": 0.66,
			# chamber 0 is the left (oil) barrel: it fires first
			"chambers": [Vector3(-0.019, 0.012, ZB), Vector3(0.019, 0.012, ZB)],
			"trips": [[0, 1]], "bore": 0.027, "shell": 0.092, "hulls": [COPPER, PAPER],
			"eject": false,
			"hammers": [
				{"pivot": Vector3(-0.026, 0.026, 0.02), "chamber": 0, "boxes": [
					[-0.026, 0.045, 0.025, 0.011, 0.045, 0.018, BLUED, MT, -0.45, 0, 0], [-0.026, 0.066, 0.042, 0.013, 0.01, 0.022, BLUED, MT]]},
				{"pivot": Vector3(0.026, 0.026, 0.02), "chamber": 1, "boxes": [
					[0.026, 0.045, 0.025, 0.011, 0.045, 0.018, BLUED, MT, -0.45, 0, 0], [0.026, 0.066, 0.042, 0.013, 0.01, 0.022, BLUED, MT]]}],
			"frame": [
				[0, -0.005, -0.04, 0.08, 0.072, 0.12, CASE, MT], [0, 0.033, -0.03, 0.03, 0.004, 0.06, CASE, MT],
				[0, -0.022, -0.1375, 0.074, 0.026, 0.075, CASE, MT],
				[0, -0.06, 0.0, 0.012, 0.012, 0.07, BLUED, MT], [0, -0.05, -0.006, 0.006, 0.028, 0.006, DBLUED, 0],
				[0, -0.05, 0.016, 0.006, 0.028, 0.006, DBLUED, 0],
				[0, -0.03, 0.08, 0.048, 0.06, 0.08, WALNUT, W], [0, -0.052, 0.18, 0.058, 0.095, 0.16, WALNUT, W, 0.1, 0, 0],
				[0, -0.062, 0.262, 0.06, 0.106, 0.012, DBLUED, MT, 0.1, 0, 0]],
			"barrels": [
				[-0.019, 0.012, -0.35, 0.036, 0.036, 0.5, BLUED, MT], [0.019, 0.012, -0.35, 0.036, 0.036, 0.5, BLUED, MT],
				[-0.019, 0.012, -0.601, 0.026, 0.026, 0.003, BORE], [0.019, 0.012, -0.601, 0.026, 0.026, 0.003, BORE],
				[-0.019, 0.012, -0.099, 0.026, 0.026, 0.002, BORE], [0.019, 0.012, -0.099, 0.026, 0.026, 0.002, BORE],
				[-0.019, 0.012, -0.585, 0.04, 0.04, 0.02, COPPER, MT],
				[0, 0.0335, -0.35, 0.01, 0.008, 0.48, DBLUED, MT],
				[0, 0.049, -0.2, 0.03, 0.022, 0.09, TIN, MT], [0, 0.049, -0.248, 0.032, 0.024, 0.008, DBLUED, MT],
				[0, -0.018, -0.134, 0.026, 0.022, 0.062, BLUED, MT],
				[0, -0.024, -0.19, 0.07, 0.03, 0.02, CASE, MT],
				[0, -0.04, -0.38, 0.05, 0.046, 0.26, COPPER, MT], [0, -0.04, -0.25, 0.054, 0.05, 0.01, DBLUED, MT],
				[0, -0.04, -0.51, 0.054, 0.05, 0.01, DBLUED, MT], [0, -0.02, -0.52, 0.012, 0.03, 0.012, COPPER, MT],
				[0, -0.022, -0.225, 0.066, 0.028, 0.05, WALNUT, W]],
		},
	},
]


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
		barrels.append(Boxes.loft([[bx, 0.012, ZB, 0.0405, 0.0405], [bx, 0.012, -0.15, 0.0395, 0.0395], [bx, 0.012, -0.21, 0.0365, 0.0365], [bx, 0.012, -0.33, 0.0345, 0.0345],
			[bx, 0.012, -0.484, 0.033, 0.033], [bx, 0.012, -0.491, 0.0345, 0.0345], [bx, 0.012, -0.5, 0.0342, 0.0342]], blue, MT, 2.0, 24))
		barrels.append(Boxes.loft([[bx, 0.012, -0.498, 0.027, 0.027], [bx, 0.012, -0.5008, 0.027, 0.027]], BORE, 0, 2.0, 18))
		barrels.append(Boxes.loft([[bx, 0.012, -0.102, 0.027, 0.027], [bx, 0.012, -0.0992, 0.027, 0.027]], BORE, 0, 2.0, 18))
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


## A shotgun shell, origin at the centre of its rim, pointing -Z: paper (or brass/copper) hull, brass head.
static func shell(len: float, d: float, hull: Color) -> Array:
	var l := []
	l.append(Boxes.loft([[0, 0, -len * 0.21, d * 0.94, d * 0.94], [0, 0, -len * 0.96, d * 0.94, d * 0.94], [0, 0, -len * 0.99, d * 0.8, d * 0.8]], hull, MT if hull == BRASS or hull == COPPER else 0, 2.0, 16))
	l.append(Boxes.loft([[0, 0, 0.0, d, d], [0, 0, -len * 0.255, d, d], [0, 0, -len * 0.265, d * 0.96, d * 0.96]], BRASS, MT, 2.0, 16))
	l.append(Boxes.loft([[0, 0, 0.003, d * 1.12, d * 1.12], [0, 0, 0.0, d * 1.16, d * 1.16]], BRASS, MT, 2.0, 16))
	l.append(Boxes.loft([[0, 0, 0.002, d * 0.3, d * 0.3], [0, 0, 0.0038, d * 0.3, d * 0.3]], COPPER, MT, 2.0, 10))   # primer
	return l


const LEATHER := Color(0.32, 0.19, 0.1)
const DENIM := Color(0.24, 0.3, 0.45)

## The left hand that loads: origin = where the shells' rims sit between the fingers, shells point -Z.
## The forearm hangs down from the hand (local -Y), so it never comes up between you and the gun.
static var HAND := [
	[0, -0.022, 0.026, 0.066, 0.046, 0.05, LEATHER], [0, 0.003, 0.016, 0.06, 0.016, 0.026, LEATHER],
	[-0.03, -0.006, 0.0, 0.016, 0.015, 0.036, LEATHER, 0, 0, 0.5, 0],
	[0, -0.068, 0.036, 0.046, 0.07, 0.04, LEATHER, 0, -0.25, 0, 0],
	[0, -0.15, 0.058, 0.05, 0.11, 0.046, DENIM, 0, -0.25, 0, 0]]

## Cast-iron frying pan held in the left hand, used to parry. Origin = the grip, pan face points -Z
## (rim and cooking side towards the player when raised like a shield).
static var PAN := _pan()


static func _pan() -> Array:
	var iron := Color(0.17, 0.17, 0.19)
	var inner := Color(0.27, 0.25, 0.24)
	var l := []
	var R := 0.11
	var n := 11
	for k in n:   # the round base, built from horizontal strips
		var y := -R + (k + 0.5) * 2.0 * R / n
		var w := 2.0 * sqrt(R * R - y * y)
		l.append([0, 0.27 + y, 0, w, 2.0 * R / n + 0.002, 0.02, iron, MT])
		l.append([0, 0.27 + y, 0.011, maxf(0.0, w - 0.03), 2.0 * R / n + 0.002, 0.003, inner, MT])
	for k in 20:  # raised rim
		var a := k * TAU / 20.0
		l.append([sin(a) * R, 0.27 + cos(a) * R, 0.022, 0.037, 0.014, 0.042, iron, MT, 0, 0, -a])
	l.append([0, 0.14, 0.0, 0.03, 0.06, 0.018, iron, MT])                       # neck
	l.append([0, 0.05, 0.0, 0.04, 0.17, 0.034, Color(0.36, 0.2, 0.1), Boxes.GUNWOOD])   # wooden grip
	l.append([0, -0.03, 0.0, 0.012, 0.012, 0.04, Color(0.55, 0.55, 0.6), MT])  # hang loop rivet
	l.append([0, 0.02, 0.01, 0.075, 0.09, 0.075, LEATHER])                       # gloved fist
	l.append([0, -0.14, 0.03, 0.095, 0.22, 0.095, DENIM])                        # sleeve
	return l


static var BOOT := [
	[0, 0, 0, 0.14, 0.15, 0.3, LEATHER], [0, -0.07, 0.1, 0.12, 0.05, 0.09, Color(0.15, 0.09, 0.05)],
	[0, 0.16, 0.08, 0.14, 0.32, 0.15, LEATHER], [0, 0.04, 0.17, 0.02, 0.04, 0.07, Color(0.6, 0.6, 0.65)],
	[0, 0.4, 0.09, 0.16, 0.22, 0.17, DENIM]]
