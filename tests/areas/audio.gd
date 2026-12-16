extends RefCounted
## Audio area tests: the desert ambience (scripts/ambience.gd, Sfx.ambience).


func tests(t, m, p) -> void:
	# glass shards hitting something sound only 80% of the time (the window crash itself always does)
	var k0: int = Sfx.tinkles
	for i in 2000:
		Sfx.play("tinkle", 0.001)
	var share := (Sfx.tinkles - k0) / 2000.0
	t.check("shard_sound_80pct", share > 0.75 and share < 0.85, "%.3f" % share)
	var info2 := ""
	# recorded takes: every folder loaded, and the sounds that use them play a recording
	var want := {"shotgun": 8, "outlaw_gun": 8, "glass": 7, "glass_shard": 4, "wood_break": 4, "player_hurt": 6,
		"voice_grunt": 16, "voice_death": 11, "voice_burn": 9}
	var got := {}
	for f: String in want:
		got[f] = (Sfx.takes.get(f, []) as Array).size()
	t.check("samples_loaded", got == want, str(got))
	var rec_ok := true
	for nm in ["quad", "double", "eshot", "glass", "crack", "hurt"]:
		Sfx.play(nm, 0.001)
		var pl: AudioStreamPlayer = Sfx.players[(Sfx.next + Sfx.players.size() - (2 if nm == "double" else 1)) % Sfx.players.size()]
		if not (Sfx.takes[Sfx.SAMPLED[nm][0]] as Array).has(pl.stream):
			rec_ok = false
			info2 += nm + " "
	var vl: float = Sfx.voice("death", 0.001)
	t.check("samples_play", rec_ok and vl > 0.5, "voice len %.2f %s" % [vl, info2])
	# the waterfall: a seamless 6-12 s loop, ready at startup, cheap to make
	var wf: AudioStreamWAV = Sfx.streams.get("waterfall")
	var t1 := Time.get_ticks_usec()
	Sfx.waterfall()
	var ms := (Time.get_ticks_usec() - t1) / 1000.0
	var wok := wf != null
	var winfo := ""
	if wok:
		var wl := wf.data.size() / 2
		var wh := _rms(wf, 0, 3000)
		var wt := _rms(wf, wl - 3000, wl)
		var wa := _rms(wf, 0, wl, 7)
		winfo = "%.1f s, head %d tail %d all %d, %.0f ms" % [wf.get_length(), wh, wt, wa, ms]
		wok = wf.loop_mode == AudioStreamWAV.LOOP_FORWARD and wf.loop_end == wl and wf.get_length() >= 6.0 \
			and wf.get_length() <= 12.0 and wa > 2000.0 and absf(wh - wt) < 0.25 * wa and ms < 1500.0
	t.check("waterfall_loop", wok, winfo)
	var a = Sfx.ambience
	t.check("amb_exists", a != null)
	if a == null:
		return
	var t0 := Time.get_ticks_msec()
	while not a.ready_all() and Time.get_ticks_msec() - t0 < 60000:   # rendered on worker threads
		await t.frames(5)
	t.check("amb_rendered", a.ready_all(), "%.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	if not a.ready_all():
		return
	# only wind, sand and bugs; long loops of different lengths, so the mix never lines up the same
	t.check("amb_only_wind_sand_bugs", a.STEMS.keys() == ["rumble", "whoosh", "air", "sand", "cicadas", "chorus"])
	var ok := true
	var info := ""
	var lens := {}
	for n: String in a.STEMS:
		var w: AudioStreamWAV = a.stems[n]
		var len := w.data.size() / 2
		lens[roundi(w.get_length())] = true
		var head := _rms(w, 0, 4000)
		var tail := _rms(w, len - 4000, len)
		var all := _rms(w, 0, len, 13)
		if w.loop_mode != AudioStreamWAV.LOOP_FORWARD or w.loop_end != len or w.get_length() < 70.0 or all < 300.0 \
				or absf(head - tail) > 0.5 * maxf(head, tail) + 0.1 * all:
			ok = false
			info += "%s %.0fs head %d tail %d all %d; " % [n, w.get_length(), head, tail, all]
	t.check("amb_stems_long_seamless", ok and lens.size() == a.STEMS.size(), info)
	await t.frames(10)
	t.check("amb_playing", (a.players["rumble"] as AudioStreamPlayer).playing and (a.players["cicadas"] as AudioStreamPlayer).playing and a.fade > 0.0)
	# every start is a different day: new seed, mood and start points
	a.restart()
	var s1: int = a.seed_used
	var st1: Dictionary = a.starts.duplicate()
	var m1: Dictionary = a.mood.duplicate()
	a.restart()
	t.check("amb_restart_differs", s1 != a.seed_used and st1.rumble != a.starts.rumble and m1.wind != a.mood.wind)
	# Balatro-style versions: outlaws about -> "fight": the bugs hush; all gone -> "play" again
	var c = m.spawn_cowboy("gunslinger", Vector3(11.5, 0, 40.0), 1, false)
	await t.frames(3)
	var fight: bool = a.ctx == "fight"
	for i in 40:
		a.step(0.25)   # 10 s of crossfade
	var hushed: bool = a.cur.cicadas < 0.3 and a.cur.whoosh > 0.9
	t._clear(m)
	await t.frames(3)
	var back: bool = a.ctx == "play"
	for i in 40:
		a.step(0.25)
	t.check("amb_versions_crossfade", fight and hushed and back and a.cur.cicadas > 0.85, "fight %s hushed %s back %s" % [fight, hushed, back])
	# dying muffles it; retrying from the checkpoint starts a new day
	var r0: int = a.restarts
	var sd: int = a.seed_used
	m.on_death()
	await t.frames(3)
	var dead: bool = a.ctx == "over"
	m.overlay_click()
	await t.frames(3)
	t.check("amb_checkpoint_restarts", dead and a.restarts == r0 + 1 and a.seed_used != sd)
	# a reloaded scene (a new Main) starts a new day too
	a.main_id = -1
	await t.frames(2)
	t.check("amb_new_game_restarts", a.restarts == r0 + 2)
	for arg in OS.get_cmdline_user_args():   # --amb-preview=DIR: write WAVs to listen to
		if arg.begins_with("--amb-preview="):
			a.preview(arg.substr(14))
			(Sfx.streams["waterfall"] as AudioStreamWAV).save_to_wav(arg.substr(14) + "/waterfall_loop.wav")
			a.restart()


func _rms(w: AudioStreamWAV, from: int, to: int, every := 1) -> float:
	var d := w.data   # (read once: each read of .data is a copy)
	var s := 0.0
	for i in range(from, to, every):
		var v := float(d.decode_s16(i * 2))
		s += v * v
	return sqrt(s / maxf((to - from) / every, 1))
