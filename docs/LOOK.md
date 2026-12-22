# The new look (2026-12-22)

Asked for by the owner: "completely redo all the games visuals because they all look too blocky and bad. keep the same general style of a
bit of blockiness but not that much. make all the models look better."

**Aim:** chunky, hand-carved western toys, not Lego. Strong simple silhouettes, rounded and tapered forms, a few facets left on purpose.
Grounded 1870s, warm and dusty. No glow, no light beams, no flicker.

**Rules**
- A round thing is round: barrels, logs, posts, wheels, arms, legs, hats, bottles, cactus, pipes. A flat thing (plank, crate, wall)
  stays a box with softened edges.
- Shapes taper and vary: nothing is a plain stretched cube bigger than your hand unless it is really a board or a block.
- Detail goes where you look: faces, hands, hats, belts, guns, doors, signs. Not on backs and undersides.
- Two or three tones per object, a little variation (`Boxes.jit`), and a material id that fits.
- Same size, same place, same collision, same gameplay. Hit zones, cover heights, door and window openings, routes, muzzle and hand
  positions do not move. Only what you see changes.

**Tools** (`scripts/boxes.gd`; all of them go in ordinary box lists, or straight in with `add_list(list, xf)`)
- A box: `[x,y,z, sx,sy,sz, colour, mat, rx,ry,rz]`. Edges round off by themselves (not walls, ground, shingles or rock; set
  `bx.sharp = true` for parts that must meet without a groove, then back to false).
- `Boxes.rod(a, b, r0, r1, colour, mat, sides, square)`: a round bar between two points, may taper.
- `Boxes.lathe(centre, [[height, radius], ...], colour, mat, sides, square)`: a turned shape.
- `Boxes.loft([[x,y,z, width, height], ...], colour, mat, square, sides)`: any swept shape. square 2 = round, 3-4 = a rounded block
  (good for chests, boots, heads), 8 = nearly a box.
- `Boxes.blob(centre, size, colour, mat, seed, rough, flat)`: a stone (80 triangles); flat false = smooth.
- Materials: 15 CLOTH, 16 LEATHER, 17 SKIN, 18 BRASS, 19 OLDWOOD, 20 PLASTER, 21 STONE, 22 PLANT, and the old ones.
  Tune only the looks your area uses.

**Budget** (the owner plays on a GeForce 930MX with 8 GB; Low and Ultra low must stay as fast as they are)
- A softened box is 44 triangles; a rod with 8 sides 64; with 10 sides 80. Use 6-8 sides for small or far things, 10-14 for big near ones.
- An outlaw: at most 4,000 triangles in all, in the same number of meshes as before. A prop: 300-800. A house: at most twice what it was.
  The gun in your hands: up to 12,000.
- No new lights, particles, transparent layers or separate nodes for looks. The level stays one mesh per tile.
- Building the level must not get more than 30% slower.
- In Ultra low the shader draws plain colours: the shape and the colours must carry it.