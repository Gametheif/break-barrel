# Break Barrel (Godot 4.8)

(Formerly called "High Noon".)

Western first-person shooter, ported from the single-file WebGL version in `../index.html`.
Godot is installed via winget:
`%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64_console.exe`
(called `GODOT` below). This is Godot 4, never Godot 3 syntax (no `KinematicBody`, `yield`, `export var`).

Read `docs/PROJECT_NOTES.md` too: what each agent built, what the owner wants and has approved, and how to get and
open the game on another computer. Add to it when something is merged or decided.

## Run and check
Test with the fastest check that covers the change. The user wants debugging and testing fast; only run
the frame-based autotest (~1 min) or windowed screenshots when the change touches gameplay, physics,
effects or anything bound to time/fps.
- **`tests/check.ps1` is the normal way to test** (`powershell -ExecutionPolicy Bypass -File tests/check.ps1`): it runs only the
  test groups whose files changed since they last passed in this checkout, three at a time, on a simulated clock (`--fixed-fps 60`;
  sound keeps the real one). `-List` only says what would run, `-Only guns,ui` picks groups (names in the script), `-All` runs everything
  (~3 min on the owner's laptop): do that before merging into `main`. New test area: add it to a group there (else it runs by itself).
  It prints `CHECK DONE <fails>`; UNSTEADY means a test failed beside others and passed alone. Pictures and speed tests are still by hand.
  For one area by hand: `--headless --fixed-fps 60 --path . -- --autotest --area=NAME`; a set piece's area needs a canyon that has it
  (`--seed=2 --features=bank,mine`), or its building checks are left out.
- `tests/run.ps1 -GodotArgs ... -Timeout 30` runs GODOT with a hard timeout. Use it: a GDScript error
  makes Godot hang instead of exiting.
  It also makes every run silent (`--audio-driver Dummy`). The window opens in the middle of the screen, as the user
  wants: never pass `--position`. Always go through run.ps1.
- On Linux or Mac (a cloud agent): `tests/run.sh [-t SECONDS] ARGS...` does the same; its first lines say how to install Godot.
- Compile check (~1 s; the autoloads load every game script): `-- --gentest --seeds=1`. Run it before any
  slower test, so a typo costs a second, not a hung minute.
- Generator only (~5 s, no game, no rendering): `-- --gentest [--seeds=300] [--from=1] [--map=file.txt]`
  (`tests/gentest.gd`; `--map=` checks one saved map and draws where the 2-wide route search reached).
- Play: open the folder in the Godot editor and press F5, or `GODOT --path .`
- Smoke test (run after every change, read the output, not just the exit code):
  `GODOT --headless --path . -- --autotest` → prints `TEST name: PASS/FAIL` and `AUTOTEST DONE <fails>`.
  Godot can exit 0 after script errors, so also look for `SCRIPT ERROR` / `ERROR` lines.
- Screenshot: `GODOT --path . -- --autotest --shot=C:/path/shot.png` (needs a window, so no `--headless`).
  Add `--shots-only` to skip the tests and only take the pictures (~10 s instead of ~1 min).
  To find an invisible effect, tint it a loud colour (e.g. magenta) for one shots-only run.
- Levels are procedural: every run is a new canyon (seed shown on the title screen). `-- --seed=N` plays
  canyon N; `--seed=0` is the hand-made `Level.CLASSIC` map, which the smoke test uses by default.
  `-- --autotest --seed=N` instead walks canyon N section by section (add `--shot=` for one picture each).
  The smoke test checks 20 seeds; `--gentest` checks 300.
- After adding a new `class_name` script, run `GODOT --headless --path . --import` once.

## How it is built
Everything is created in code; `main.tscn` is just a Node3D with `scripts/main.gd`.
- `scripts/g.gd` autoload `G`: global state, physics layers, `G.ray()`, `G.explode()`, scene refs.
- `scripts/sfx.gd` autoload `Sfx`: sounds synthesised from recipes at startup, `Sfx.play(name, vol, gap)`.
- `scripts/level_gen.gd` (`LevelGen`): makes the map text from a seed. A 3-wide path ("spine") from
  start to tower is reserved first; side buildings and props never go on it. Then mid-road cover and small
  buildings are added, each kept only if a 2-cell-wide route (2x2 windows, diagonal steps allowed) still
  reaches the tower. Outlaws go only on cells reachable on foot; `validate()` checks it all again.
  Keep that guarantee when changing the generator.
- `scripts/level.gd`: builds the map text (procedural or `CLASSIC`): sections, building meshes and collision, crate stacks.
- `scripts/boxes.gd`: builds meshes from box lists `[cx,cy,cz, sx,sy,sz, color, mat, rx,ry,rz]`.
  Material ids (wood siding, adobe, crate, rock…) are packed into UV.x and drawn by `shaders/world.gdshader`.
- `scripts/player.gd` movement, guns (data in `guns.gd`), parry, kick. `cowboy.gd` outlaw AI.
- `break_action.gd` (`BreakAction`): every gun is a break-action shotgun; one BreakAction node per gun is its
  viewmodel (frame, barrels on the hinge, lever, hammers, extractor, chamber shells, loading hand). Each gun has
  its own lever type in `Guns.LIST[i].action`. Reload = plan() (only empty chambers, so part-fired guns
  reload faster) then events() on a timeline: lever, barrels drop, hulls ejected as real RigidBodies, the hand
  pushes shells in (ammo counts up per trip), snap shut, hammers cocked. Per-gun state: `ch` (0 empty,
  1 loaded, 2 fired), `cock`, `plan`, `rtot`. Tests: `break_reload`, `partial_reload_faster`; shots-only
  takes `reload<gun>_open/_load` pictures (`Player.hold_reload` freezes a reload).
- `mod_menu.gd` (`ModMenu`, ui area): F1 menu that pauses the game: god mode (`ModMenu.god`, checked in
  `Player.hurt`), flying (`ModMenu.fly`, in `Player._physics_process`: no gravity, Space up, Ctrl/C down) and
  Regenerate map (`ModMenu.next_seed` read by `main._pick_seed`, then straight into play). Toggles are static, so
  they survive the reload. Tests: `tests/areas/ui.gd`.
- Menus and on-screen display (ui area): printed paper and saddle leather, not app windows. `sheet.gd` (`Sheet`): a torn sheet
  (`shaders/paper.gdshader`) with an ink layer (`shaders/ink.gdshader`) that a `print_on` function draws with `type()`,
  `words()`, `para()`, `leader()`, `rule()`; `Sheet.Choice` is a tick box or a pen-ringed option. `wood_type.gd` (`WoodType`):
  our own poster letters and the woodcut, as SVG outlines made into pictures on first use (capitals, figures, `$.,'!-`).
  `posters.gd` (`Posters`): title, pause, death and end. `shell_belt.gd` (`ShellBelt`): ammo and gun numbers, read from `Guns.LIST`.
  The owner finds clean, centred, glowing or rounded UI "AI slop": no see-through boxes, no `·` separators, short plain words.
  Pictures of every screen: `--area=ui --screens --shot=...`
- `health_bar.gd` (`HealthBar`, ui area): the plank, straps and star are drawn in `_draw()`; the blood and its running edge are
  `shaders/blood_bar.gdshader`. `jug.gd` is the drink bottle (lathed meshes; back and front glass are separate materials).
- `skel.gd` (`Skel`): the outlaws' 13 bones, shared by the living body (`Cowboy.bones`) and the ragdoll. Outfits are still
  written as box lists of a torso and four straight limbs; `Skel.cut()` saws them through at the joints.
- `body_anim.gd` (`BodyAnim`, one per outlaw: `Cowboy.body`): the living body, worked out each frame: planted feet (IK), lean, aiming
  with both hands, flinching by where it was hit, a hand on the wound. Looks only: aim, damage and movement never read it. Far or
  off-screen outlaws update less often. The zombie has its own (`Shamble`). `Cowboy.pose_from_rag()` gets one up from where its
  ragdoll lay; while `up_t > 0` it can't walk, aim or shoot. Tests: `--area=body_anim` (`--sheet=walk,hits,... --shot=` for pictures).
- `ragdoll.gd` + `rag_part.gd`: 11 rigid bodies with muscles (our own take on what Euphoria does, no played-back animation).
  STAND (balances with real steps, holds the wound, kneels), FALL (hands to the ground, or whirling when thrown high), DOWN
  (writhes), LIMP. At most `Gfx.muscled` use their muscles at once, the rest just drop. Knees and elbows are limited hinges,
  the other joints pins with limits in `_limits()`. Tests and pictures: `--area=ragdoll` (add `--pics` with `--shot=` to skip the tests).
  Living ones use it too: a solid hit makes them stumble and hold the wound (`Cowboy.stagger()`), and losing the ground makes
  them flail and land softly (`Cowboy.tumble()`). `--pain` runs only those tests (or, with `--pics`, only their pictures).
  `barrel.gd`, `breakable.gd` (crates/barricades).
- `projectile.gd` (Cinder Burst), `shockwave.gd`, `dust.gd` (MultiMesh dust), `fx.gd` (particles/tracers).
- `fire.gd` (`Fire`): lamp oil wet patches + fuel in 0.5 m cells, spreading fire, burn damage.
  `match.gd` (`Match`): the lit matches. Kindling Coach = gun 5 (`"oil": true`; left barrel oil, right matches).
  Burning outlaws: `Cowboy.ignite()` (panic, flailing, wail, die when the burn ends).
- `houses.gd` (`Houses`): real geometry on every building (windows, doors, trim, awnings, false fronts,
  chimneys); walls use material 11/12 (siding/adobe without the shader's painted doors/windows).
  `Houses.plan()` picks 3-6 rectangular buildings to be enterable (`Level.hollow`, `Level.houses`): they stay
  solid to the generator (route guarantees unchanged) but are built as walls with a door gap, glass
  windows, furniture and a lamp. Up to 3 get stairs (a ramp collision under the steps, `h.ramp`) to a roof
  hatch, with roof cover and crates (Breakables at y=3). There must be floor before the first step (`STAND`) and a flat
  landing at the top: a capsule cannot step up more than about 9 cm. 2-3 other houses get an open flight up an outside wall
  (`Houses.outside`, `h.outer`): its 5 cells are "s" on the map, solid to the route search, kept only if the map still
  passes. Tests: `--area=stairs` walks every flight up and down (`--count`, `--pics --look=SEED --shot=`).
- `glass.gd` (`Glass`): a window pane. Shots go through it via `G.shot_ray()` (breaks each pane on the way);
  it cracks into radial/ring shards: physics `Glass.Shard` bodies, some stay stuck until shot. Explosions
  blow out nearby panes (`blast`).
  Smudges, scratches and dust: `shaders/glass.gdshader` with `textures/glass_dirt.webp`, one 2.4 m tile drawn by
  `tools/glass_bake.gd`; each pane shows its own part (`dirt_at`, in the mesh UVs, so shards keep their marks).
- `liquid.gd` (`Liquid`): blood as a droplet sim (one MultiMesh). Drops fly with drag, merge when they
  touch, splash, stain, run down walls and gather into pools. `Fx.blood()` sprays into it;
  `Liquid.stream()` is a pulsing jet. Packed arrays are copied when put in an Array: clear each by name.
  Limits: 2500 drops in flight, 1000 stains (`Fx.MAX_SPLATS`), 200 pools; the oldest go first.
- Canyon shape (`level_gen.gd`): the map is 36 wide and `^` cells are canyon rock (`Level.is_rock()`, 6 m
  collision, terraced columns + turned boulders drawn only near open ground). The walls wander with the path per
  section (`SHAPE`), the plaza bulges, side pockets and rock outcrops vary it. Every house is enterable (`Houses.plan`
  splits touching buildings into rectangles). A building that can't be entered (1 cell wide, or no door onto
  ground you can reach) is taken off the map at build time (`Level._drop_unenterable`; a rooftop `R` on it
  becomes a ground `r`); only town walls (`Houses.is_wall`) stay solid, with no windows. Every window has
  real `Glass` panes; furniture in a house with
  stairs never cuts the way from the door to the stairs' foot (`Houses.way_to_stairs`).
- Culling (`world_chunks.gd`, `ChunkBoxes`): the level mesh is cut into 8 m tiles (cull margin 10% of a tile), so
  only tiles in view are drawn; rock, buildings, house walls and roofs add `OccluderInstance3D`s
  (`Level.occluder()`) and occlusion culling is on (`--no-occlusion` turns it off to compare).
  The world area shots print `RENDER view: objects draws tris` for each picture.
- Hills (`terrain.gd`, `Terrain`; `Level.terrain`, null on the flat classic map): one height per cell corner, 0 at the
  canyon's lowest. No neighbouring corners differ by more than `STEP`, so all of it can be walked. Never assume the ground
  is y = 0: ask `Level.ground_at(x, z)`, `cell_y(cell)` or `on_ground(pos)` (`height_at` adds what stands there).
  Buildings, props and set pieces stand on flat pads: they are built as if the ground were y = 0 and lifted
  (`Level.lifted`), so a feature must give the cells it covers as `"rect"`. A ray looking for obstacles leaves the
  ground out with `Level.ground_rids()`. Tests: `--area=terrain --seed=N`.
- Dry grass (`grass.gd`, `shaders/grass.gdshader`): looks only, in patches on open ground; never in buildings, set
  pieces or the gaps in town walls.
- `LevelGen.STYLES`: each canyon is classic, a narrow gorge, a wide valley or winding; section lengths vary too.
- Set pieces (`features.gd`, `Features`): every procedural canyon gets exactly 2 of waterfall, sniper_tower,
  graveyard, bank, mine, gallows, train, camp (equal chances). Each is `scripts/feat_<name>.gd` with `place(gen)` (generator: claim cells via
  `gen._try`, return data) and `build(lv, data, bx, glow)` (level: meshes, collision, `lv.markers`). New enemy
  types are `scripts/enemy_<type>.gd` (extends Cowboy, stats in `Cowboy.EXTRA_TYPES`); `main.spawn_cowboy` picks
  the script by type. `Cowboy.parryable = false` makes its shots unparryable. Force features in a run with
  `-- --seed=N --features=a,b`.
  Mine, gallows, train and camp outlaws hold their posts (marker `roof`) until you come near, then fight as usual.
- Enemies only aim and fire with a clear line to the player (`Cowboy._can_shoot()`, checked every physics frame while
  aiming; crates and barrels block, glass doesn't). Losing it cancels the aim, and with it the parry ring. No blind fire.
- Enemies walk round things (`Cowboy._around()`) and jump only when stuck for 2 s behind something low (`_headway()`).
  The user doesn't want them hopping: never jump just because `is_on_wall()`.
- Enemy voices (the user's own recordings, the ONLY enemy voices: no synthesised or library ones):
  `audio/vo/<character>/*.tres` (AudioStreamRandomizer pools), played through `character_voice.gd`
  (`CharacterVoice`: one voice per enemy, priorities, cooldowns) and the autoload `ScreamLimiter` (max 3 at once).
  The AudioStreamPlayer3D sits directly under the enemy's body, bus `Voice`, max polyphony 1.
  `audio/vo/annoying_guy/` is for an enemy not in the game yet: keep it, don't delete it as unused.
- `ambience.gd` (`Sfx.ambience`, audio area): synthesised desert ambience, only wind, sand and bugs (the user
  wants no animals, bells, knocks or other "weird" sounds). Balatro-style: six long stems (73-101 s, different
  lengths, rendered fresh each launch) always play, and each game state is a mix of them (`MIXES`: menu, play,
  fight, over, won), crossfaded; live gusts drive the wind stems and a low-pass on bus `AmbWind`. It rolls a new
  random "day" by itself on every new Main and on each checkpoint retry (state over -> play). Listen outside the
  game: `--autotest --area=audio --amb-preview=C:/dir` (no spaces in the path) writes `ambience_mix.wav` and the stems.
- Recorded sounds (audio area): `sounds/<folder>/` holds CC0 takes (licences in `sounds/CREDITS.txt`). `Sfx.SAMPLED`
  maps a sound name to a folder (random take, never the same twice; some keep their synth on top); anything not listed stays synthesised. `tools/sample_prep.gd` (run with
  `--script`) analyses raw WAVs and cuts/normalises takes. `Sfx.streams["waterfall"]` is a synthesised 9 s loop.
  The player's guns and the hits/head bursts are layered offline by `tools/gun_bake.gd` and `tools/hit_bake.gd`. Some
  sources are CC-BY: their credit lines in `sounds/CREDITS.txt` must stay (and go on a credits screen if there is one).

- The look (`docs/LOOK.md`: aim, tools, budgets): softened boxes and round, tapered shapes, all in box lists. `Boxes.loft/rod/lathe/blob`,
  `add_sweep`, `add_turned`, `add_slab`, `add_bar`, `put_in`. Canyon rock, cactus and bushes: `rocks.gd` (`Rocks`); sky: `shaders/sky.gdshader`.
  A corner needs a real direction: one of zero length, or a triangle whose corners face opposite ways, gives white or black
  specks (`town_no_dead_normals`). Where a shape gathers to a point, borrow the direction of the row beside it.
- Graphics modes (`gfx.gd`, `Gfx`): High (Forward+), Low and Ultra low (both the Compatibility/OpenGL renderer), picked on the
  title/pause screen or in the F1 menu (`Gfx.Picker`). Saved in `user://graphics.cfg`; going to or from High restarts the
  game (`override.cfg` next to project.godot, not in git) on the same canyon. Tests always run in High unless given
  `--gfx=1|2`. New effects with many nodes, particles or lights: scale them by `Gfx.fx` or a limit in `Gfx._limits()`,
  and check they show in Compatibility too. FSR (`Gfx.fsr`: Off, Quality, Performance): High uses Godot's own; the light
  renderer has none, so `fsr.gd` (`Fsr`) draws the world in a smaller viewport with the player's camera and
  `shaders/fsr_upscale.gdshader` + `fsr_sharpen.gdshader` enlarge it. The window's own 3D is then off: take the size of the 3D picture from
  `Gfx.upscaler.view`. Tests run with it off (`--fsr=1|2`; pictures: `--area=graphics --fsr-pics --shot=`). Speed test: `--area=graphics --bench`, alone on the machine (see `tests/areas/graphics.gd`).

- Round and curved gun parts: a box list may also hold `Boxes.loft()` entries (a cross-section swept along a path: barrels,
  stocks, hammers). Gun materials 13 (`CASEHARD`, mottled steel) and 14 (`CHECKER`, cut wood) are in `world.gdshader`.
  The Coach Gun is built this way (`Guns._coach()`); its pictures: `--area=coach_gun --shot=...`

- The Skinner (gun 6, `"vacuum"`): `flay.gd` (`Flay`) tears clothes and skin off an outlaw (`strip`), keeps them per barrel
  (`guns[5].hides`) and throws them out at the reload (`spit`); `Cowboy.flay()` swaps in the muscle body (`Flay.muscle()`) and
  reuses the burning panic (`burn_t` with `flames` null: no fire, no charring). The cloth is baked: `tools/hide_bake.gd` simulates
  the sheets of `hide_cloth.gd` into `textures/hide_peel.res` (~35 s, rerun after changing either), `shaders/hide.gdshader` plays it
  back. Pictures: `--area=skinner --pics --shot=...`.

## Working in parallel (several agents)
The project is a git repo (`main` branch). Several agents can work at once, each in its **own git worktree
and branch** (the desktop app gives every new session one; on the CLI `claude --worktree`). One session is
the **coordinator**: it hands out tasks, merges finished branches into `main`, and is the only one that
opens the game for the user. Two or three agents at a time is the sensible ceiling.

**Areas.** Every task gets one area; no two running tasks share an area. Only edit your area's files:
| area | files |
|---|---|
| weapons | `player.gd`, `guns.gd`, `break_action.gd`, `projectile.gd`, `shockwave.gd`, `match.gd`, `shaders/shockwave.gdshader` |
| enemies | `cowboy.gd`, `body_anim.gd`, `skel.gd`, `ragdoll.gd`, `rag_part.gd` |
| world | `level.gd`, `level_gen.gd`, `houses.gd`, `glass.gd`, `barrel.gd`, `breakable.gd`, `jug.gd`, `tumbleweed.gd`, `shaders/world.gdshader`, `tests/gentest.gd` |
| effects | `fx.gd`, `liquid.gd`, `fire.gd`, `dust.gd` |
| audio | `sfx.gd` (voices and recipes) |
| ui | `hud.gd`, `main.gd`, `mod_menu.gd`, `sheet.gd`, `posters.gd`, `wood_type.gd`, `shell_belt.gd`, `health_bar.gd` |
| feature `<name>` | `scripts/feat_<name>.gd`, its enemies' `scripts/enemy_<type>.gd`, `tests/areas/feat_<name>.gd` (see `features.gd`) |
| new files | a new script is owned by whoever creates it (name it after the area or the feature) |

**Shared files** (`g.gd`, `boxes.gd`, `project.godot`, `main.tscn`, `tests/autotest.gd`, `tests/run.ps1`,
`CLAUDE.md`): avoid them. If a task really needs one, only *add* lines (a new constant, a new function, a new
sound recipe in `sfx.gd` from another area, a new line here in CLAUDE.md) at the end of the relevant block;
never change or move existing lines, and say so in your report so the coordinator expects it.

**Interfaces between areas stay as they are**: don't change the signature or meaning of functions other
areas call (`hit(dmg, dir, pos, force)`, `G.shot_ray`, `G.ray`, `G.explode`, `Fx.*`, `Sfx.play`,
`Cowboy.ignite`, `Liquid.spray`, `Fire.sim()`, `Boxes.mesh`, physics layers). Add a new function instead.

**Tests for your area** go in `tests/areas/<area>.gd` (copy `tests/areas/_example.gd`), never in
`tests/autotest.gd`. Run just yours with `-- --autotest --area=<area>` (add `--shot=...` for its pictures);
the full autotest runs every area file too. Put screenshots in your own scratchpad, not the repo.

**Agent checklist**
1. You are in a fresh worktree: `tests/run.ps1` imports the `.godot` cache on its first run (~10 s).
2. Edit only your area (plus additive lines in shared files, reported).
3. Before reporting done: compile check, your area tests, then the full autotest (`AUTOTEST DONE 0`, no
   `SCRIPT ERROR`). Commit to your branch with a clear message. Don't merge into `main` yourself.
4. Don't open the game for the user, and only stop processes you started (by PID). Never touch another
   worktree.

**Coordinator checklist (merging)**
1. Merge one branch at a time into `main` (`git merge --no-ff <branch>`), then run the compile check, the full
   autotest and `--gentest`; a branch that only passed alone can still break together.
2. On a conflict or a failure: fix it if it is trivial (two appended lines), otherwise hand it back to that
   agent with the error.
3. Agents still working then bring the new `main` into their branch (`git merge main`) before they finish.
4. Remove finished worktrees (`git worktree remove`, `git worktree prune`).
5. Push `main` to GitHub (`git push`): the user pulls the private repo `origin` on other devices. Only the
   coordinator pushes, only `main`, and only after the checks pass; never force-push. Fetch first: the user may
   have pushed from another computer.

## Gotchas found the hard way
- A new particle material draws nothing until Godot has compiled it, so the first use of an effect
  is invisible. `Fx.prewarm()` (called from main.gd) draws each effect material once at startup;
  add new effect materials there.
- In shaders, never `pow(x, 2.0)` when x can be negative (undefined in GLSL): write `x * x`.
- Never compute a non-linear value (like `length()`) per vertex and pass it as a varying: on a 4-vertex
  plane it is the same at every corner, so it is constant across the plane. Pass the position, take
  the length in fragment(). (This hid every shockwave ring for a long time.)
- Particle scale (`scale_amount_*`, its curve) only works when the billboard material has `billboard_keep_scale` on
  (`Fx._particle_mat` does); without it every puff keeps its mesh's size and never swells.
- Never use Godot's `Decal`: Low and Ultra low show at most 8 on one mesh, and an 8 m tile of the level is one mesh. Stains,
  trickles, pools, oil, scorch and bullet holes are `Marks` (`marks.gd`, `shaders/marks.gdshader`): one draw call per kind.
  In Compatibility a Texture2DArray's `source_color` is not converted, and PROJECTION_MATRIX[1][1] is negative.
- A bullet or pellet that hits something not alive: `Fx.bullet_hit(hit, dir, size)` (hole, chips and dust by surface).
- `capture_aabb()` on particles is always empty headless; check effects with `--shot=` screenshots.
- Outlaw, ragdoll and gib meshes are on render layer 2. Marks paint whatever stands inside their thin box, whatever its layer.

- Flicker (z-fighting): two visible box faces that face the same way within a few mm of one plane
  flicker, whatever the depth buffer (Godot already uses reverse-Z). Never place a detail box flush with
  another box's face, and never let trims, sills, beams or frames meeting at a corner share a top/bottom
  face: offset one by >= 1 cm (houses.gd raises x-facing trim/windows ~1.2-1.5 cm). The autotest checks it
  (`no_zfighting` on the classic map, `procgen_no_zfighting` per seed) and prints the clashing box sizes.
  Camera near is 0.07 for depth precision; don't lower it.

## Conventions
- Anything shootable has `hit(dmg, dir, pos, force)`. Groups: `cowboys`, `barrels`, `tumbles`, `ragparts`.
- Physics layers are constants in `G` (`L_WORLD`, `L_ENEMY`, `L_PROP`, `L_RAG`, ...).
- Use typed GDScript; avoid `:=` on values from Dictionaries (they are Variants).
- Colours in box lists are sRGB; the shader converts them.
- Calling `tests/run.ps1` from PowerShell: `powershell -File tests/run.ps1 -GodotArgs 'a','b'` passes the list as ONE
  string, so Godot starts the real game and the run just times out. Use
  `powershell -ExecutionPolicy Bypass -Command "& .\tests\run.ps1 -GodotArgs '--headless','--path','.','--','--gentest' -Timeout 30"`.
