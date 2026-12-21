extends Node
## Fast generator test, no game, no rendering, no frame waits:
##   GODOT --headless --path . -- --gentest [--seeds=300] [--map=file.txt] [--print=seed]
## Checks LevelGen.validate on many seeds and prints timing. --map= checks one saved map and
## draws which 2x2 windows the route search reached ('+').

func _ready() -> void:
	var n := 300
	var first := 1   # --from=101 --seeds=100: seeds 101-200, to split a long check over several runs
	var map := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			n = a.substr(8).to_int()
		if a.begins_with("--from="):
			first = a.substr(7).to_int()
		if a.begins_with("--map="):
			map = a.substr(6)
		if a.begins_with("--print="):   # print the map of one seed (to look at its shape)
			var ps := a.substr(8).to_int()
			print("MAP seed %d:\n%s" % [ps, "\n".join(PackedStringArray(LevelGen.generate(ps).rows))])
	var fails := 0
	if map != "":
		var rows := Array(FileAccess.get_file_as_string(map).strip_edges().split("\n"))
		print("MAP validate: '%s'" % LevelGen.validate(rows))
		_draw_reach(rows)
	var bad := 0
	var retries := 0
	var t0 := Time.get_ticks_msec()
	for s in range(first, first + n):
		var out := LevelGen.generate(s)
		var why := LevelGen.validate(out.rows)
		var secs: Array = out.sections
		var ordered := secs.size() == 5
		for k in range(1, secs.size()):
			ordered = ordered and float(secs[k][1]) < float(secs[k - 1][1])
		if why != "" or int(out.tries) < 0 or not ordered:
			bad += 1
			print("  seed %d: %s" % [s, why if why != "" else "fallback/order"])
		retries += maxi(0, int(out.tries) - 1)
	var ms := Time.get_ticks_msec() - t0
	var tv := Time.get_ticks_msec()
	var sample: Array = LevelGen.generate(1).rows
	for i in 50:
		LevelGen.validate(sample)
	print("  validate alone: %.1f ms/map" % ((Time.get_ticks_msec() - tv) / 50.0))
	print("TEST gentest_%d_seeds: %s bad=%d retries=%d %dms (%.1f ms/map)" % [n, "PASS" if bad == 0 else "FAIL", bad, retries, ms, float(ms) / n])
	fails += 1 if bad > 0 else 0
	print("GENTEST DONE %d" % fails)
	get_tree().quit(1 if fails > 0 else 0)

## Prints the map with '+' on every cell covered by a 2x2 window the route search reached from S.
func _draw_reach(rows: Array) -> void:
	var h := rows.size()
	var w := String(rows[0]).length()
	var walk := func(i: int, j: int) -> bool:
		return i >= 0 and j >= 0 and i < w and j < h and String(rows[j])[i] in LevelGen.WALK
	var ok := func(i: int, j: int) -> bool:
		return walk.call(i, j) and walk.call(i + 1, j) and walk.call(i, j + 1) and walk.call(i + 1, j + 1)
	var st := Vector2i(-1, -1)
	for j in h:
		var x := String(rows[j]).find("S")
		if x >= 0:
			st = Vector2i(x, j)
	var seen := {}
	var q := []
	for di in 2:
		for dj in 2:
			if ok.call(st.x - di, st.y - dj):
				seen[Vector2i(st.x - di, st.y - dj)] = true
				q.append(Vector2i(st.x - di, st.y - dj))
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var n: Vector2i = c + d
			if not seen.has(n) and ok.call(n.x, n.y):
				seen[n] = true
				q.append(n)
	var out := []
	for j in h:
		var r := String(rows[j])
		for i in w:
			for k in [Vector2i(i, j), Vector2i(i - 1, j), Vector2i(i, j - 1), Vector2i(i - 1, j - 1)]:
				if seen.has(k):
					r[i] = "+"
					break
		out.append(r)
	print("\n".join(PackedStringArray(out)))