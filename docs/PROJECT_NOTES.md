# Project notes: what was built, by whom, and what the owner wants

For any person or agent picking the project up on another computer or in the cloud. `CLAUDE.md` explains how the code
works and how to test it; this file holds what the code can't tell you. **Keep it up to date:** when something is
merged, or the owner decides or approves something, add it here in the same push. (Last update: 2026-12-22.)

## Getting and opening the game
- Repo: `https://github.com/Gametheif/break-barrel`, private, branch `main`. You need to be signed in to that account.
- A new PC: follow `README.md` (install Godot 4.8 standard, not .NET; clone with GitHub Desktop). On Windows double-click
  `play.bat`: it pulls, imports the first time, and starts the game. On Mac/Linux open `project.godot` in Godot, press F5.
- By hand: `git clone https://github.com/Gametheif/break-barrel.git`, then `godot --path break-barrel --import` once, then
  `godot --path break-barrel`.
- A cloud agent works on Linux without a screen or speakers: it can change the game, run the headless tests
  (`tests/run.sh`) and push, but it can't open the game on the owner's computer. To play, the owner pulls.
- The first version of the game is `web/index.html` (open it in a browser). It stays as it is.

## Who built what
Everything is merged into `main`; the agents' own branches exist only on the first PC and hold nothing extra.

| Agent (branch) | Work |
|---|---|
| Coordinator (`main`) | Godot port, five break-action guns with reload and ejected shells, pan facing the parried bullet, houses, glass, fire, liquids, F1 mod menu, set-piece framework, less lag on barrel blasts, merging, GitHub |
| Weapons (`weapons-shrapnel`) | Cinder Burst fragments 40% faster |
| World (`world-shapes`) | Winding canyons, every building enterable (others removed), real glass in all windows, tiled mesh and culling, flicker (z-fighting) fixes |
| Enemies (`enemies-fear`) | Outlaw AI in the style of F.E.A.R. (planner, cover, squads, panic), the owner's voices on all enemies, shots only with a clear line, walking round things instead of jumping |
| Audio (`audio-ambience`) | Ambience of wind, sand and bugs; waterfall; voice bus and limiter; guns, bullet hits, head bursts, pan parry, barrel explosion |
| `feat-waterfall` | Waterfall set piece |
| `feat-sniper-tower` | Sniper tower; unparryable sniper with double health; platform opened up so it can see |
| `feat-graveyard` | Graveyard with zombie cowboys that walk at you |
| `feat-bank` | Enterable bank; guards with armour pieces you shoot off one by one |
| `world-variety` | Hilly ground, beige grass, four canyon styles (classic, gorge, valley, winding), rock columns with rubble at their feet |
| `feat-set-a` | Abandoned gold mine you can walk into; gallows with an open trapdoor |
| `feat-set-b` | Stopped steam train with an open boxcar; outlaw camp round a fire |

## What the owner wants (standing rules)
- **Levels:** it must always be possible to reach the end. Exactly 2 of the 8 set pieces per canyon, equal chances.
  The ground must not be flat: hills, dips and banks, always walkable. Beige grass in patches, never everywhere and never in
  houses. Canyons should differ from each other.
- **Look:** grounded, 1870s. No glowing guns, no light beams (shots leave faint air and dust trails), mild bloom, no flicker.
  Drinks are green bottles with black liquid. The health bar is a western plank with blood in it, never called hydration.
  No vignette. The screen edges flash red only at 10% health or under (and briefly on each hit).
- **Guns:** every gun is a break-barrel shotgun, each with a different design and lever.
- **Enemies:** they shoot only when they can see the player, and the parry ring shows only then. No hopping.
- **Enemy voices:** only the owner's own recordings (`audio/vo`). Some of the death sounds are also the player's death sound.
- **Ambience:** only wind, sand and bugs. No animals, bells, creaks or odd noises. Long, layered, never the same twice.
- **Glass in explosions:** the first pane at 100%, then 70, 40 and 10%.
- **Every sound:** first look up what the real thing sounds like and how games make it, then make it. Use layered real
  recordings. Agents can't hear: say that a sound was only measured, and give a preview WAV with start times so the owner
  can name takes to change. Let the owner choose recordings on Freesound, and ask before downloading.
- **Testing:** fast. Frame-based runs only for things bound to time, physics or looks. Silent, the window in the middle of the screen (not in a corner).
- **Talking to the owner:** plain words, short. Not everyone reading is a programmer.

## Graphics modes
The owner plays on an old laptop (8 GB RAM, GeForce 930MX) and asked for an ultra low mode and a way to switch.
Measured there on 2026-12-21, 1280x720, canyon 6, once the ambience had finished rendering or after 60 s:

| Mode | Walking about | Big fight (8 outlaws, a blast a second) | Memory at most | Video memory |
|---|---|---|---|---|
| High | 25 fps | 23 fps | 723 MB | 422 MB |
| Low | 99 fps | 45 fps | 440 MB | 60 MB |
| Ultra low | 127 fps | 90 fps | 360 MB | 57 MB |

Low loses soft corner shading and bloom. Ultra low also loses shadows, lamp light, wood grain and the bent-air rings, draws
480 lines, and has about a third of the particles. In Low and Ultra low the ambience is rendered on one core instead of all.

## Living bodies (2026-12-22)
The owner asked for enemies with more joints and "a euphoria ragdoll and animation engine like the one used in the newer gta
games and red dead redemption 2". Euphoria is closed and commercial; this is our own version of the idea, with no
played-back animation: `skel.gd` (the bones), `body_anim.gd` (alive), `ragdoll.gd` (knocked down or dying).
- What it does by wound: chest staggers and spins, belly folds over, a leg gives way, a head shot drops at once.
- Tuning, all in `ragdoll.gd`: how long they stagger (`max_steps`, and `state_t` / `stable_t` at the end of `_stand`), how long they
  writhe (`fade`), how hard a shot shoves (`push`). How many use muscles at once: `Gfx.muscled`.
- Known looks: coats are stiff boxes, so shirt shows at the waist when a back bends hard; feet are part of the shin in a ragdoll.
- Speed with it, same test as the table above (walking / big fight): High 25 / 23 fps, Low 113 / 48, Ultra low 142 / 96: no slower.
- Asked for next (2026-12-22): more physics, double health, holding the place they were shot "as if they feel pain", "just like in red
  dead redemption 2". A hit of `STAGGER_DMG` or more that doesn't kill makes a living one stumble as a ragdoll and hold the wound,
  then carry on hunched over it (`Cowboy.stagger`, `Ragdoll.hold`, `BodyAnim.take` / `nurse`). At most once in about 3 s each. The
  sniper only flinches; zombies stumble but hold nothing. A parried bullet still kills everyone but the sniper (`PARRY_DMG`).
- Falling, also asked for: with half a metre of air under it an outlaw flails at once and lands as a soft ragdoll
  (`Cowboy._tumbles`, `Ragdoll.tumble`); not after its own jump, and not running down a slope.
- "Make enemies react to shots more like red dead" (2026-12-22): the guns' summed pellet force used to throw every body, so the stumbling was never
  seen in play. Bullets now shove little (`Cowboy.shoved`); only close shots throw a dying one. A leg shot drops it on that knee, or headlong at a run, and it
  limps for good (`Cowboy.lame`, slower); a shot gun arm is flung back and aims worse for 5 s (`arm_hurt`). 40+ damage in one blast floors it
  for 2-3 s (`_floored`, `Ragdoll.knock_down`). The dying stagger longer, sink to their knees, hold the throat or belly, or crawl. Not yet judged by the owner.
- Keys: E shoots, Q parries, X last gun (the mouse still works).
- Not yet judged by the owner. The owner also said not to push to GitHub before they say so.
## The new look (2026-12-22)
The owner asked to "completely redo all the games visuals because they all look too blocky and bad. keep the same general style of a bit
of blockiness but not that much". Everything was remodelled: enemies, town, landscape, five guns with hand, pan and boot, and the
eight set pieces. Looks only: collision, map generation and gameplay stayed the same. Rules and tools: `docs/LOOK.md`.
- The kick used to show the leg upside down; that is turned round. Not yet judged by the owner, like the rest of the new look.
- Speed, walking / big fight, on the owner's laptop (before -> after): High 26 / 21 -> 21 / 19 fps, Low 115 / 52 -> 83 / 44, Ultra low 140 / 88 -> 138 / 88.
- Tests the same day: the owner wants them fast, and only what a change needs: `tests/check.ps1`.
## Stairs (2026-12-22)
The owner: every flight must be walkable from the floor without a jump, and some buildings should have stairs outside to the
roof. Inside, the flight no longer fills the room from wall to wall (so only rooms 5 m long or more have one, about 41 degrees at
the steepest); outside flights stand at 2-3 houses in most canyons, where there is room. Not yet judged by the owner.
## Where the sounds stand
| Sound | State on 2026-12-18 |
|---|---|
| Enemy voices | approved ("the voices sound good") |
| Guns, bullet hits, head bursts | approved ("its good overall") |
| Quad Barrel shot | remade after "too weak and low": about 5 dB more middle and 6 dB more crack, a little longer, bass about as before. Only measured; not yet judged by the owner |
| Oil gun splash | remade: a quick, harsh slap instead of bubbles. Not yet judged by the owner |
| Pan parry | new: one of 12 ricochets, then 80 ms later (`Sfx.PARRY_GAP`) one of 10 pan hits. Not yet judged |
| Barrel explosion | new: 5 takes each of two recordings the owner chose, plus bursting and falling wood. Not yet judged; check that breaking glass is still audible over it |
| Waterfall | not yet judged |

Rejected, don't use again: raw fruit recordings (watermelon, peppers) for heads, bubbly splashes.

Gun order by weight, heaviest first: Tremor Single, Coach Gun, Splinter (scrappy, like metal scrap), Quad; the Kindling
Coach splashes on the oil barrel and strikes a match on the other, and still sounds like a shotgun.

**Raw recordings** for `tools/*_bake.gd` are on the separate branch `sound-sources` (about 90 MB, not needed to play or to
change code). Get them with `git fetch origin sound-sources` and
`git worktree add ../break-barrel-sounds origin/sound-sources`; that folder is the `SRC_DIR` of every bake tool.
Keep the credits in `sounds/CREDITS.txt`: five recordings need a visible credit if the game is ever released.

## Effects (December 2026)
The owner asked for swelling smoke, stains that show in Low, better bullet hits, holes from everyone's shots, and better blood
running down walls. Built as `Marks` and `Fx.bullet_hit` (see CLAUDE.md). Not yet judged by the owner.
Suggested next, not asked for yet: better explosions, thick powder smoke from the guns, flames with real tongues.

## The Skinner (gun 6, on branch `misc`)
The owner asked for a black double barrel with two larger barrels and blued steel accents whose two vacuum shots rip clothes and skin off an outlaw,
who then screams and runs like a burning one; the skin flies into the barrel that fired and out of the breech with the shell at the
reload. The owner then asked for the sucking to go twice as fast (`Flay.secs`, about 0.35 s, 2026-12-22). The peel had to look like cloth physics but be made beforehand, so that it costs little. How it works: `CLAUDE.md`.

## Working from several computers
Pull before you start, push when the tests pass. Never force-push. If `main` moved meanwhile, merge it and test again.
The first PC has a coordinator session with the agents above; a cloud agent should put its work on a branch and open a pull
request, unless the owner asks for it straight on `main`.

## Ideas not started
- `audio/vo/annoying_guy/` holds voices for an enemy that isn't in the game yet.
- A credits screen (needed for the five credited recordings if the game is released).

## Menus and display redone (2026-12-22)
The owner found the old UI too clean and AI-like (the health bar was fine and is unchanged). It is now nailed-up printed posters,
scraps of paper and a leather shell belt; see the ui lines in CLAUDE.md. The parry ring turns from ochre to pale when it is time.


## FSR (2026-12-22)
The owner asked for FSR to make the game run better. Walking / big fight on their GeForce 930MX at 1280x720, FSR Off -> Quality -> Performance:
High 21/19 -> 30/28 -> 39/29 fps, Low 76/46 -> 87/57 -> 101/63, Ultra low 122/82 -> 111/89 -> 115/87 (there the processor is the limit:
FSR only makes it sharper). Quality is the default. The upscaler is written after AMD's FSR 1 (MIT): keep `docs/THIRD_PARTY.md`.

Ultra low has half the particles, glass pieces, blood drops and dust it had (owner's request, 2026-12-22). `Gfx.fx` thins bursts;
`Gfx.steady` halves flames, smoke, jets and lamp oil. Oil drops then carry double fuel (`Liquid._oil`), so the Kindling Coach is as strong.
