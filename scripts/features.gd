class_name Features
## Random set pieces in procedural canyons (the classic map gets none). Every canyon gets exactly PER_MAP of
## ALL, each equally likely (`pick`, its own rng so the rest of the map doesn't change with it).
##
## A feature is one script, `scripts/feat_<name>.gd`, owned by that feature's task, with two static functions:
##   static func place(gen: LevelGen) -> Dictionary
##       Generator side, called after the sections are laid out and before cover, outcrops and outlaws.
##       Claim cells with `gen._try(cells)` ([Vector2i, char] pairs; it keeps the 2-wide route to the tower)
##       or write `gen.g[j][i]` directly for cells the route never needs. Return the data `build` needs
##       (Vector2i / Rect2i / numbers; "name" is added for you), or {} if it didn't fit (then the map just
##       has one feature fewer).
##   static func build(lv: Level, data: Dictionary, bx: ChunkBoxes, glow: ChunkBoxes) -> void
##       Level side, after the map is built: meshes (bx / glow box lists, or own nodes), collision, sounds,
##       and outlaws via lv.markers.append({"pos", "type", "sec", "roof"}) (+ any extra keys you need).
## Map chars: a feature uses its own chars (pick ones not used yet). Chars not in LevelGen.WALK are solid to
## the route check; Level draws nothing and adds no collision for a char it doesn't know.
##
## New enemy types: `scripts/enemy_<type>.gd` (extends Cowboy) puts its stats in Cowboy.EXTRA_TYPES[type]
## (same keys as Cowboy.TYPES) before Cowboy._ready runs; main.spawn_cowboy(type, ...) uses that script.
##
## Tests and screenshots: `-- --seed=N --features=bank,graveyard` forces which features a canyon gets.

const ALL := ["waterfall", "sniper_tower", "graveyard", "bank"]
const PER_MAP := 2


static func pick(map_seed: int) -> Array:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--features="):
			return Array(a.substr(11).split(",", false))
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed * 92821 + 17
	var pool: Array = ALL.duplicate()
	var out := []
	for k in PER_MAP:
		out.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return out


static func script_of(fname: String) -> Script:
	var p := "res://scripts/feat_%s.gd" % fname
	return load(p) if ResourceLoader.exists(p) else null


## Generator side: places this canyon's features, returns their data.
static func place_all(gen: LevelGen, map_seed: int) -> Array:
	var out := []
	for fname: String in pick(map_seed):
		var sc := script_of(fname)
		if sc == null:
			continue   # not made yet
		var d: Dictionary = sc.place(gen)
		if not d.is_empty():
			d["name"] = fname
			out.append(d)
	return out


## Level side.
static func build_all(lv: Level, feats: Array, bx: ChunkBoxes, glow: ChunkBoxes) -> void:
	for d: Dictionary in feats:
		var sc := script_of(d.name)
		if sc:
			sc.build(lv, d, bx, glow)
