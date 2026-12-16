extends RefCounted
## Audio area tests: the desert ambience (scripts/ambience.gd, Sfx.ambience).


func tests(t, m, p) -> void:
	var a = Sfx.ambience
	t.check("amb_exists", a != null)
	if a == null:
		return
	var t0 := Time.get_ticks_msec()
	while not a.ready_events and Time.get_ticks_msec() - t0 < 30000:   # rendered on a worker thread
		await t.frames(5)
	t.check("amb_rendered", a.ready_loops and a.ready_events, "%.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	if not a.ready_events:
		return
	# loops loop, and the loop point has no jump in level
	var ok := true
	var info := ""
	for n: String in a.LOOPS:
		var w: AudioStreamWAV = a.loops[n]
		var len := w.data.size() / 2
		var head := _rms(w, 0, 4000)
		var tail := _rms(w, len - 4000, len)
		var all := _rms(w, 0, len)   # (the whistle comes and goes, so its ends may be near silent)
		if w.loop_mode != AudioStreamWAV.LOOP_FORWARD or w.loop_end != len or all < 300.0 or absf(head - tail) > 0.5 * maxf(head, tail) + 0.1 * all:
			ok = false
			info += "%s head %d tail %d all %d; " % [n, head, tail, all]
	t.check("amb_loops_seamless", ok, info)
	ok = true
	for k: String in a.EVENTS:
		var list: Array = a.takes.get(k, [])
		if list.size() != int(a.EVENTS[k].takes) or _rms(list[0], 0, list[0].data.size() / 2) < 100.0:
			ok = false
			info += k + " "
	t.check("amb_event_takes", ok, info)
	# it is playing, and loud enough to hear
	await t.frames(10)
	t.check("amb_playing", (a.loop_players["rumble"] as AudioStreamPlayer).playing and a.fade > 0.0)
	# every start is a different day: new seed, mood and loop start points
	a.restart()
	var s1: int = a.seed_used
	var st1: Dictionary = a.starts.duplicate()
	var m1: Dictionary = a.mood.duplicate()
	a.restart()
	t.check("amb_restart_differs", s1 != a.seed_used and st1.rumble != a.starts.rumble and m1.wind != a.mood.wind)
	# ten simulated minutes: plenty of different things happen, at different times per seed
	var seq := []
	for s in [11, 12]:
		a.restart(s)
		var heard := []
		for i in 6000:
			for k in a.tick(0.1):
				heard.append([i, k])
		seq.append(heard)
	var kinds := {}
	for e: Array in seq[0]:
		kinds[e[1]] = true
	t.check("amb_events_varied", kinds.size() >= 6 and seq[0].size() >= 20 and seq[0] != seq[1], "%d kinds, %d events" % [kinds.size(), seq[0].size()])
	a.fire("hawk")
	t.check("amb_event_plays", a.ev_players.any(func(q): return q.playing))
	# dying and retrying from the checkpoint starts a new day
	var r0: int = a.restarts
	var sd: int = a.seed_used
	m.on_death()
	await t.frames(3)
	m.overlay_click()
	await t.frames(3)
	t.check("amb_checkpoint_restarts", a.restarts == r0 + 1 and a.seed_used != sd)
	# a reloaded scene (a new Main) starts a new day too
	a.main_id = -1
	await t.frames(2)
	t.check("amb_new_game_restarts", a.restarts == r0 + 2)
	for arg in OS.get_cmdline_user_args():   # --amb-preview=DIR: write WAVs to listen to
		if arg.begins_with("--amb-preview="):
			a.preview(arg.substr(14))
			a.restart()


func _rms(w: AudioStreamWAV, from: int, to: int) -> float:
	var s := 0.0
	for i in range(from, to):
		var v := float(w.data.decode_s16(i * 2))
		s += v * v
	return sqrt(s / maxf(to - from, 1))
