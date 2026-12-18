extends RefCounted
## Audio area tests: sounds and enemy voice recordings, the waterfall, and the desert ambience (scripts/ambience.gd).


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
		"gun_quake": 4, "gun_coach": 4, "gun_scrap": 4, "gun_quad": 5, "gun_oil": 4, "gun_match": 4,
		"hit": 14, "hit_big": 4, "head": 12, "parry_ricochet": 12, "parry_hit": 10, "barrel_boom": 10}
	var got := {}
	for f: String in want:
		got[f] = (Sfx.takes.get(f, []) as Array).size()
	t.check("samples_loaded", got == want, str(got))
	var rec_ok := true
	for nm in ["quad", "double", "quake", "fireball", "spray", "match", "eshot", "gore", "boom", "glass", "crack", "hurt"]:
		Sfx.play(nm, 0.001)
		var pl: AudioStreamPlayer = Sfx.players[(Sfx.next + Sfx.players.size() - 1) % Sfx.players.size()]
		if not (Sfx.takes[Sfx.SAMPLED[nm][0]] as Array).has(pl.stream):
			rec_ok = false
			info2 += nm + " "
	t.check("samples_play", rec_ok, info2)
	_voices(t)
	_guns(t)
	_different(t, "hit", 10, 0.35)
	_different(t, "gun_oil", 4, 0.35, 1.0)   # (the same shot is under every take; plain re-rolls of one gun measure 0.4-0.6)
	_different(t, "head", 10, 0.8)
	_heads(t)
	_different(t, "parry_hit", 10, 0.4, 1.5)
	_different(t, "parry_ricochet", 12, 0.4, 1.5)
	await _pellets(t)
	await _parries(t)
	_different(t, "barrel_boom", 10, 1.5)
	await _barrels(t)
	await _loud_moment(t)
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
		# a click at the seam would be a jump from the last sample to the first, bigger than any inside the loop
		var wd := wf.data
		var biggest := 0
		var loud := 0   # clipped samples
		for i in range(1, wl):
			loud += int(absi(wd.decode_s16(i * 2)) >= 32000)
			biggest = maxi(biggest, absi(wd.decode_s16(i * 2) - wd.decode_s16(i * 2 - 2)))
		var seam := absi(wd.decode_s16(0) - wd.decode_s16(wl * 2 - 2))
		winfo = "%.1f s, head %d tail %d all %d, seam step %d of max %d, clipped %d, %.0f ms" % [wf.get_length(), wh, wt, wa, seam, biggest, loud, ms]
		wok = wf.loop_mode == AudioStreamWAV.LOOP_FORWARD and wf.loop_end == wl and wf.get_length() >= 6.0 \
			and wf.get_length() <= 12.0 and wa > 2000.0 and absf(wh - wt) < 0.25 * wa and loud < 20 and seam <= biggest and ms < 1500.0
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
	await _drawn(t, 10)
	t.check("amb_playing", (a.players["rumble"] as AudioStreamPlayer).playing and (a.players["cicadas"] as AudioStreamPlayer).playing and a.fade > 0.0)
	await _ducking(t, a)
	# every start is a different day: new seed, mood and start points
	a.restart()
	var s1: int = a.seed_used
	var st1: Dictionary = a.starts.duplicate()
	var m1: Dictionary = a.mood.duplicate()
	a.restart()
	t.check("amb_restart_differs", s1 != a.seed_used and st1.rumble != a.starts.rumble and m1.wind != a.mood.wind)
	# Balatro-style versions: outlaws about -> "fight": the bugs hush; all gone -> "play" again
	var c = m.spawn_cowboy("gunslinger", Vector3(11.5, 0, 40.0), 1, false)
	await _drawn(t, 3)
	var fight: bool = a.ctx == "fight"
	for i in 40:
		a.step(0.25)   # 10 s of crossfade
	var hushed: bool = a.cur.cicadas < 0.3 and a.cur.whoosh > 0.9
	t._clear(m)
	await _drawn(t, 3)
	var back: bool = a.ctx == "play"
	for i in 40:
		a.step(0.25)
	t.check("amb_versions_crossfade", fight and hushed and back and a.cur.cicadas > 0.85, "fight %s hushed %s back %s" % [fight, hushed, back])
	# dying muffles it; retrying from the checkpoint starts a new day
	var r0: int = a.restarts
	var sd: int = a.seed_used
	p.hp = 1.0
	p.hurt(50.0, p.global_position)   # the killing blow: "hurt" first, then the death
	var dying := _playing("player_death")
	var v: AudioStreamPlayer = dying[0] if dying.size() == 1 else null
	var from := "" if v == null else v.stream.resource_path
	t.check("player_death_wins_over_hurt", v != null and from.begins_with("res://audio/vo/regular_enemy/hurt/")
			and _playing("player_hurt").is_empty(), "%d playing, %s" % [dying.size(), from.get_file()])
	await _drawn(t, 3)
	var dead: bool = a.ctx == "over"
	if v:   # the game is paused from the moment you die: the sound must still run to its end
		var paused: bool = m.get_tree().paused
		var len := v.stream.get_length() / v.pitch_scale
		var t2 := Time.get_ticks_msec()
		while v.playing and Time.get_ticks_msec() - t2 < 5000:
			await _drawn(t, 1)
		var took := (Time.get_ticks_msec() - t2) / 1000.0
		t.check("player_death_plays_while_paused", paused and m.get_tree().paused and took > len - 0.5 and took < len + 0.5,
				"%.2f s of %.2f" % [took, len])
	m.overlay_click()
	await _drawn(t, 3)
	t.check("amb_checkpoint_restarts", dead and a.restarts == r0 + 1 and a.seed_used != sd)
	# a reloaded scene (a new Main) starts a new day too
	a.main_id = -1
	await _drawn(t, 2)
	t.check("amb_new_game_restarts", a.restarts == r0 + 2)
	for arg in OS.get_cmdline_user_args():   # --amb-preview=DIR: write WAVs to listen to
		if arg.begins_with("--amb-preview="):
			a.preview(arg.substr(14))
			(Sfx.streams["waterfall"] as AudioStreamWAV).save_to_wav(arg.substr(14) + "/waterfall_loop.wav")
			a.restart()


## The player's guns, measured as the game plays them (file x gain; see GunBake.stats): the order of weight the user
## asked for (one shot, coach, scrap, quad: by low end and length; the quad may be louder in the middle, the user heard the
## first one as "too weak and low"), metal in the scrap gun, a splash and a match strike over a real blast.
func _guns(t) -> void:
	var tool: Script = load("res://tools/gun_bake.gd")
	var g := {}        # sound -> mean of its takes
	var worst := 0.0   # loudest sample of any take
	var few := ""
	for nm: String in ["quake", "double", "fireball", "quad", "spray", "match"]:
		var files: Array = tool.sorted_wavs("res://sounds/" + str(Sfx.SAMPLED[nm][0]))
		if files.size() < 3:
			few += nm + " "
		var m := {"low": 0.0, "mid": 0.0, "high": 0.0, "late": 0.0, "length": 0.0}
		for f: String in files:
			var s: Dictionary = tool.stats(tool.load_wav(f))
			worst = maxf(worst, s.peak)
			for k: String in m:
				m[k] += (float(s[k]) + (0.0 if k == "length" else linear_to_db(float(Sfx.SAMPLED[nm][1])))) / files.size()
		g[nm] = m
	var order := ["quake", "double", "fireball", "quad"]
	var ok := true
	var info := ""
	for i in order.size():
		var a: Dictionary = g[order[i]]
		info += "%s %.1f dB %.2f s; " % [order[i], a.low, a.length]
		if i > 0:
			var b: Dictionary = g[order[i - 1]]
			ok = ok and float(b.low) > float(a.low) + 1.5 and float(b.length) > float(a.length) + 0.1 and (float(b.mid) > float(a.mid) or order[i] == "quad")
	t.check("guns_heaviest_first", ok, info)
	t.check("gun_quad_has_punch", g.quad.mid > -23.5 and g.quad.high > -31.5, "mid %.1f, high %.1f dB (the weak one: -27.4, -35.4)" % [g.quad.mid, g.quad.high])
	t.check("guns_takes_no_clipping", few == "" and worst < 0.95, "peak %.3f %s" % [worst, few])
	t.check("gun_scrap_is_metallic", g.fireball.high > g.double.high + 4.0 and g.fireball.late > g.double.late + 5.0,
			"high %.1f vs %.1f, after the bang %.1f vs %.1f dB" % [g.fireball.high, g.double.high, g.fireball.late, g.double.late])
	# the match strike comes after the bang, far above what a plain shot has left there; and it is still a shot
	t.check("gun_strike_over_a_blast", g.match.late > g.quad.late + 10.0 and g.match.low > g.quad.low - 1.0 and g.match.low > g.match.high,
			"after the bang %.1f vs %.1f dB, low %.1f" % [g.match.late, g.quad.late, g.match.low])
	# the oil: a quick harsh slap right on the blast, clearly over it, then silence. The first one was "bubbly, like a kids'
	# gun": it gurgled on (-26 dB after 0.3 s) for more than a second, and its spray was about as strong as its bubbles.
	var worst_spray := 99.0
	var gurgle := -99.0
	var lasts := 0.0
	for f: String in tool.sorted_wavs("res://sounds/gun_oil"):
		var sp: Dictionary = tool.splash_stats(tool.load_wav(f))
		worst_spray = minf(worst_spray, sp.spray)
		gurgle = maxf(gurgle, sp.gurgle)
		lasts = maxf(lasts, sp.lasts)
	var plain: float = tool.splash_stats(tool.load_wav("res://sounds/gun_quad/gun_quad_1.wav")).spray
	t.check("gun_oil_fast_splash_no_bubbles", worst_spray > plain + 9.0 and gurgle < -42.0 and lasts < 0.5
			and g.spray.low > g.quad.low and g.spray.low > g.spray.high - 1.0,
			"spray %.1f dB (a plain shot %.1f), gurgle %.1f dB, over in %.2f s, low %.1f dB" % [worst_spray, plain, gurgle, lasts, g.spray.low])


## A folder has enough takes, none clips, and no two are nearly the same sound (see fingerprint() in hit_bake.gd:
## two bakes of one recording measured 1.3 dB apart, different ones are mostly 4 to 7).
func _different(t, folder: String, least: int, secs: float, apart := 2.4) -> void:
	var tool: Script = load("res://tools/hit_bake.gd")
	var prints: Array = []
	var worst := 0.0
	for f: String in tool.sorted_wavs("res://sounds/" + folder):
		var w: AudioStreamWAV = tool.load_wav(f)
		worst = maxf(worst, tool.stats(w).peak)
		prints.append(tool.fingerprint(w, secs))
	var near := 99.0
	for i in prints.size():
		for j in i:
			near = minf(near, tool.unlike(prints[i], prints[j]))
	t.check("%s_takes_all_different" % folder, prints.size() >= least and near > apart and worst < 0.95,
			"%d takes, the closest two %.1f dB apart, peak %.3f" % [prints.size(), near, worst])


## Every burst has one of the user's nine chosen recordings in front (all nine are used), at full level, and it lands
## on the instant, with real weight: more below 120 Hz than a shot from the Quad Barrel.
func _heads(t) -> void:
	var tool: Script = load("res://tools/hit_bake.gd")
	var picks := ["headshot_1", "headshot_2", "headshot_pablobd", "platzender_kopf", "platzender_kopf_nachschlag",
		"massive_hammer_hit", "skull_split_1", "skull_split_2", "very_loud_splat"]
	var used := {}
	var ok := true
	for h: Array in tool.HEADS:
		ok = ok and picks.has(h[0][0]) and float(h[0][1]) >= 0.9
		for l: Array in h:
			if picks.has(l[0]):
				used[l[0]] = true
			else:
				ok = ok and float(l[1]) < float(h[0][1])
	t.check("head_users_picks_in_front", ok and used.size() == 9, "%d of 9 used" % used.size())
	var late := 0.0
	var light := 0.0
	for f: String in tool.sorted_wavs("res://sounds/head"):
		var w: AudioStreamWAV = tool.load_wav(f)
		var d := w.data
		var i := 0
		while absi(d.decode_s16(i * 4)) < 6000:
			i += 1
		late = maxf(late, i / float(w.mix_rate))
		light = minf(light, float(tool.stats(w).low))
	t.check("head_hits_at_once_with_weight", late < 0.02 and light > -24.0, "starts within %.0f ms, lightest %.1f dB below 120 Hz" % [late * 1000.0, light])


## A parry: one ricochet first, PARRY_GAP later one pan hit, the same in slow motion, never the same one twice in a row,
## both sharp from their first instant, and loud and clear right after an outlaw's shot.
func _parries(t) -> void:
	var rics: Array = Sfx.takes["parry_ricochet"]
	var pans: Array = Sfx.takes["parry_hit"]
	var n := Sfx.players.size()
	# what plays: exactly one of each, started together, no repeats
	var ok := true
	var before := [null, null]
	var seen := {}
	for k in 60:
		var first := Sfx.next
		Sfx.play("parry", 0.001)
		var two := [Sfx.players[first].stream, Sfx.players[(first + 1) % n].stream]
		ok = ok and (Sfx.next - first + n) % n == 2 and rics.has(two[0]) and pans.has(two[1]) and two[0] != before[0] and two[1] != before[1]
		before = two
		seen[two[0]] = true
		seen[two[1]] = true
	t.check("parry_ricochet_then_pan", ok and seen.size() >= 18, "%d of 22 heard in 60 parries" % seen.size())
	# when they are heard, recorded separately, at normal speed and in the parry's slow motion
	var caps: Array[AudioEffectCapture] = []
	for k in 2:
		AudioServer.add_bus()
		var bus := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "ParryTest%d" % k)
		caps.append(AudioEffectCapture.new())
		caps[k].buffer_length = 2.0
		AudioServer.add_bus_effect(bus, caps[k])
	var scale := Engine.time_scale
	var slowmo: float = G.slowmo
	ok = true
	var info := ""
	for speed: float in [1.0, 0.25]:
		for pl: AudioStreamPlayer in Sfx.players:
			pl.stop()
		await _drawn(t, 8)
		G.slowmo = 0.0 if speed == 1.0 else 5.0   # (G sets time_scale from it every frame)
		Engine.time_scale = speed
		await _drawn(t, 3)
		var two: Array = [Sfx.players[Sfx.next], Sfx.players[(Sfx.next + 1) % n]]
		for k in 2:
			two[k].bus = "ParryTest%d" % k
			caps[k].clear_buffer()
		Sfx.play("parry")
		var slow := Engine.time_scale
		await t.get_tree().create_timer(0.5, true, false, true).timeout
		var at: Array[float] = []
		for k in 2:
			var b := caps[k].get_buffer(caps[k].get_frames_available())
			var i := 0
			while i < b.size() and absf(b[i].x) < 0.05:
				i += 1
			at.append(i / AudioServer.get_mix_rate())
			two[k].bus = "Master"
		var gap := at[1] - at[0]
		ok = ok and is_equal_approx(slow, speed) and absf(gap - Sfx.PARRY_GAP) < 0.02
		info += "%.0f ms at speed %.2f; " % [gap * 1000.0, slow]
	Engine.time_scale = scale
	G.slowmo = slowmo
	for k in 2:
		AudioServer.remove_bus(AudioServer.get_bus_index("ParryTest%d" % k))
	t.check("parry_gap_also_in_slow_motion", ok, info)
	# the files: no slow lead-in, and louder than the outlaw's shot it answers where the ear is keenest
	var tool: Script = load("res://tools/hit_bake.gd")
	var late := 0.0
	var quiet := {}
	for nm: String in ["parry_ricochet", "parry_hit"]:
		quiet[nm] = 99.0
		for f: String in tool.sorted_wavs("res://sounds/" + nm):
			var w: AudioStreamWAV = tool.load_wav(f)
			var i := 0
			while absi(w.data.decode_s16(i * 4)) < 6000 and i < w.data.size() / 4 - 1:
				i += 1
			late = maxf(late, i / float(w.mix_rate))
			quiet[nm] = minf(quiet[nm], _ring(tool, w) + linear_to_db(float(Sfx.SAMPLED[nm][1])))
	var shot := -99.0
	for f: String in tool.sorted_wavs("res://sounds/outlaw_gun"):
		shot = maxf(shot, _ring(tool, tool.load_wav(f)) + linear_to_db(float(Sfx.SAMPLED["eshot"][1])))
	t.check("parry_loud_and_sharp", late < 0.02 and quiet.parry_hit > shot + 3.0 and quiet.parry_ricochet > shot - 6.0,
			"starts within %.0f ms; from 1 to 8 kHz the quietest hit %.1f dB, ricochet %.1f, loudest outlaw shot %.1f" % [late * 1000.0, quiet.parry_hit, quiet.parry_ricochet, shot])


## Level from 1 to 8 kHz over the first 0.2 s, dB.
func _ring(tool: Script, w: AudioStreamWAV) -> float:
	var d := w.data
	var ch := 2 if w.stereo else 1
	var r := float(w.mix_rate)
	var x := PackedFloat32Array()
	x.resize(mini(int(r * 0.2), d.size() / (2 * ch)))
	for i in x.size():
		x[i] = d.decode_s16(i * 2 * ch) / 32768.0
	var y: PackedFloat32Array = tool.biquad(tool.biquad(x, 1000.0, true, r), 8000.0, false, r)
	return tool._db(tool._power(y, 0, y.size()) / (r * 0.2))


## Exploding barrels: five of each blast, wood heard bursting and landing after it, heavier than any gun, glass still
## audible over it, and a chain of them stays clean: the older ones step back, nothing clips.
func _barrels(t) -> void:
	var tool: Script = load("res://tools/barrel_bake.gd")
	var gain := linear_to_db(float(Sfx.SAMPLED["boom"][1]))
	var files: Array = tool.sorted_wavs("res://sounds/barrel_boom")
	var wood := 99
	var low := 99.0
	var highs := -99.0
	for f: String in files:
		var w: AudioStreamWAV = tool.load_wav(f)
		wood = mini(wood, tool.knocks(w))
		low = minf(low, float(tool.stats(w).low) + gain)
		highs = maxf(highs, _crash(tool, w) + gain)
	var of := [0, 0]
	for f: String in files:
		of[int(f.contains("_16"))] += 1
	t.check("barrel_wood_after_the_blast", of == [5, 5] and wood >= 4, "%s takes, at least %d pieces of wood heard in each" % [of, wood])
	var gun := -99.0
	for f: String in tool.sorted_wavs("res://sounds/gun_quake"):
		gun = maxf(gun, float(tool.stats(tool.load_wav(f)).low) + linear_to_db(float(Sfx.SAMPLED["quake"][1])))
	t.check("barrel_heavier_than_guns", low > gun, "lightest barrel %.1f dB below 120 Hz, heaviest gun %.1f" % [low, gun])
	var glass := 0.0
	var panes: Array = Sfx.takes["glass"]   # (some are OGG: decoded by _after)
	for st: AudioStream in panes:
		glass += (_crash(tool, Sfx._after(st, 0.0)) + linear_to_db(float(Sfx.SAMPLED["glass"][1]))) / panes.size()
	t.check("barrel_leaves_room_for_glass", glass > highs, "6-14 kHz after the blast: a pane %.1f dB, the brightest barrel %.1f" % [glass, highs])
	# four in half a second, no take twice in a row
	for pl: AudioStreamPlayer in Sfx.players:
		pl.stop()
	await _drawn(t, 8)
	var cap := AudioEffectCapture.new()
	cap.buffer_length = 4.0
	AudioServer.add_bus_effect(0, cap)
	var before := AudioEffectCapture.new()   # ahead of the limiter, to see how much it has to hold back
	before.buffer_length = 4.0
	AudioServer.add_bus_effect(0, before, 0)
	var repeats := 0
	var shots: Array = []
	for k in 4:
		Sfx.play("boom")
		shots.append(Sfx.players[(Sfx.next + Sfx.players.size() - 1) % Sfx.players.size()])
		repeats += int(k > 0 and shots[k].stream == shots[k - 1].stream)
		await t.get_tree().create_timer(0.15, true, false, true).timeout
	var steps: Array = shots.map(func(x: AudioStreamPlayer) -> float: return snappedf(x.volume_db - shots[3].volume_db, 0.1))
	await t.get_tree().create_timer(0.5, true, false, true).timeout
	var top := 0.0
	for v: Vector2 in cap.get_buffer(cap.get_frames_available()):
		top = maxf(top, maxf(absf(v.x), absf(v.y)))
	var want := 0.0
	for v: Vector2 in before.get_buffer(before.get_frames_available()):
		want = maxf(want, maxf(absf(v.x), absf(v.y)))
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	AudioServer.remove_bus_effect(0, 0)
	t.check("barrel_chain_clean", repeats == 0 and top > 0.3 and top < 0.96 and want < 1.6 and steps[0] < -20.0 and steps[1] < -13.0 and steps[2] < -7.0,
			"peak %.1f dB (%.1f before the limiter), the four at %s dB" % [linear_to_db(maxf(top, 0.0001)), linear_to_db(maxf(want, 0.0001)), steps])


## Level from 6 to 14 kHz, where breaking glass is heard, right after a blast (0.1-0.6 s), dB.
func _crash(tool: Script, w: AudioStreamWAV) -> float:
	var d := w.data
	var ch := 2 if w.stereo else 1
	var r := float(w.mix_rate)
	var x := PackedFloat32Array()
	x.resize(mini(int(r * 0.6), d.size() / (2 * ch)))
	for i in x.size():
		x[i] = d.decode_s16(i * 2 * ch) / 32768.0
	var y: PackedFloat32Array = tool.biquad(tool.biquad(x, 6000.0, true, r), 14000.0, false, r)
	return tool._db(tool._power(y, int(r * 0.1), y.size()) / (r * 0.5))


## Many pellets in one frame make one impact, not a rattle, and a full blast is bigger than a stray pellet.
func _pellets(t) -> void:
	var heard: Array = []
	for n: int in [1, 12]:
		for pl: AudioStreamPlayer in Sfx.players:
			pl.stop()
		await _drawn(t, 8)
		for i in n:
			Sfx.play("hit", 0.6, 0.05)
		await _drawn(t, 1)
		var small: Array = _playing("hit")
		heard.append([small.size(), _playing("hit_big").size(), small[0].volume_db if small.size() > 0 else -99.0])
		await t.get_tree().create_timer(0.1).timeout
	t.check("hit_one_impact_per_blast", heard[0][0] == 1 and heard[0][1] == 0 and heard[1][0] == 1 and heard[1][1] == 1
			and heard[1][2] > heard[0][2] + 3.0, "1 pellet %s, 12 pellets %s (hit, big, dB)" % [heard[0], heard[1]])
	# it has to be heard through the player's own shot, fired in the same instant: from 0.5 to 6 kHz, right after
	# the bang's crack (0.03-0.2 s), even the quietest take is level with the loudest take of the guns
	var tool: Script = load("res://tools/hit_bake.gd")
	var full := 0.6 * float(Sfx.SAMPLED.hit[1])
	var hit_db := 99.0
	for f: String in tool.sorted_wavs("res://sounds/hit"):
		hit_db = minf(hit_db, _bite(tool, f) + linear_to_db(full))
	var info := "quietest hit %.1f dB; " % hit_db
	var ok := true
	for g: String in ["quad", "double", "quake"]:
		var gun_db := -99.0
		for f: String in tool.sorted_wavs("res://sounds/" + str(Sfx.SAMPLED[g][0])):
			gun_db = maxf(gun_db, _bite(tool, f) + linear_to_db(float(Sfx.SAMPLED[g][1])))
		info += "%s %.1f; " % [g, gun_db]
		ok = ok and hit_db > gun_db - 1.0
	t.check("hit_cuts_through_the_guns", ok, info)


func _bite(tool: Script, f: String) -> float:
	var w: AudioStreamWAV = tool.load_wav(f)
	var d := w.data
	var r := float(w.mix_rate)
	var x := PackedFloat32Array()
	x.resize(int(r * 0.2))
	for i in x.size():
		x[i] = (d.decode_s16(i * 4) + d.decode_s16(i * 4 + 2)) / 65536.0
	var y: PackedFloat32Array = tool.biquad(tool.biquad(x, 500.0, true, r), 6000.0, false, r)
	return tool._db(tool._power(y, int(r * 0.03), y.size()) / (r * 0.17))


## Guns, an explosion and voices all at once: the Master bus stays under full scale, and a single shot isn't touched.
func _loud_moment(t) -> void:
	for p: AudioStreamPlayer in Sfx.players:
		p.stop()
	await _drawn(t, 8)
	var one: float = await _master_peak(t, ["quake"])
	await _drawn(t, 60)
	var all: float = await _master_peak(t, ["quake", "double", "fireball", "quad", "quad", "boom", "boom", "eshot", "gore", "parry"])
	for p: AudioStreamPlayer in Sfx.players:
		p.stop()
	t.check("master_never_clips", one > -20.0 and one < -1.0 and all <= 0.0 and all > one, "one shot %.1f dB, everything %.1f dB" % [one, all])


## The largest sample leaving the Master bus in the next 0.4 s, dB. Every sample is captured (after the limiter):
## the bus's own level meter, read once a frame, can miss the peak.
func _master_peak(t, names: Array) -> float:
	var cap := AudioEffectCapture.new()
	cap.buffer_length = 2.0
	AudioServer.add_bus_effect(0, cap)
	for nm: String in names:
		Sfx.play(nm)
	await t.get_tree().create_timer(0.4).timeout
	var top := 0.0
	for v: Vector2 in cap.get_buffer(cap.get_frames_available()):
		top = maxf(top, maxf(absf(v.x), absf(v.y)))
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	return linear_to_db(maxf(top, 0.0001))


## Waits for whole game frames. t.frames() waits for physics frames, and a busy machine runs several of those in a
## row without a single _process in between, so the ambience would not have seen the change yet.
func _drawn(t, n: int) -> void:
	for i in n:
		await t.get_tree().process_frame


## The Sfx players now playing a take from one of its groups.
func _playing(group: String) -> Array:
	return Sfx.players.filter(func(x: AudioStreamPlayer) -> bool: return x.playing and (Sfx.takes[group] as Array).has(x.stream))


## Enemy voices: only the user's recordings (audio/vo), on their own bus; nothing left of the old ones.
func _voices(t) -> void:
	var vb := AudioServer.get_bus_index("Voice")
	t.check("voice_bus", vb > AudioServer.get_bus_index("Ambience") and AudioServer.get_bus_send(vb) == &"Master"
			and not AudioServer.is_bus_mute(vb), "bus %d, %.1f dB" % [vb, AudioServer.get_bus_volume_db(maxi(vb, 0))])
	var want := {"regular_enemy/vo_enemy_scared": 4, "regular_enemy/vo_enemy_fire": 4, "regular_enemy/vo_enemy_fire_long": 1,
		"regular_enemy/vo_enemy_fall": 2, "regular_enemy/vo_enemy_hurt": 22, "zombie/vo_zombie_fire": 4,
		"zombie/vo_zombie_grunt": 12, "annoying_guy/vo_annoying_fire": 5, "annoying_guy/vo_annoying_grunt": 10}
	var got := {}
	for who in ResourceLoader.list_directory("res://audio/vo"):
		for f in ResourceLoader.list_directory("res://audio/vo/" + who):
			if f.get_extension() != "tres":
				continue
			var pool := load("res://audio/vo/" + who.path_join(f)) as AudioStreamRandomizer
			var n := 0
			for i in (pool.streams_count if pool else 0):
				if pool.get_stream(i) != null and pool.get_stream(i).get_length() > 0.1:
					n += 1
			got[who.path_join(f.get_basename())] = n
	var bad := ""
	for k: String in want:
		if got.get(k, -1) != want[k]:
			bad += "%s %s; " % [k, got.get(k, "missing")]
	t.check("voice_pools_load", bad == "" and got.size() == want.size(), "%d pools %s" % [got.size(), bad])
	var old := ""
	for k: String in Sfx.takes.keys() + Sfx.streams.keys() + Array(ResourceLoader.list_directory("res://sounds")):
		if k.begins_with("voice") or k.trim_suffix("/") in ["grunt", "death", "burn", "moan", "gasp"] or k.begins_with("bark"):
			old += k + " "
	t.check("old_voices_gone", old == "" and not "voices" in Sfx and not Sfx.has_method("voice"), old)


## A steady tone on the ambience bus gets quieter while an enemy voice plays, but only a little.
func _ducking(t, a) -> void:
	var ab := AudioServer.get_bus_index("Ambience")
	for n: String in a.STEMS:
		(a.players[n] as AudioStreamPlayer).stream_paused = true
	var w := AudioStreamWAV.new()
	var d := PackedByteArray()
	d.resize(22050 * 2)
	for i in 22050:
		d.encode_s16(i * 2, int(12000.0 * sin(TAU * 200.0 * i / 22050.0)))
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = d
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = 22050
	var tone := AudioStreamPlayer.new()
	tone.stream = w
	tone.bus = "Ambience"
	Sfx.add_child(tone)
	tone.play()
	var v := AudioStreamPlayer.new()
	v.stream = load("res://audio/vo/regular_enemy/fire_long/vo_enemy_fire_long_01.wav")
	v.bus = "Voice"
	Sfx.add_child(v)
	var before: float = await _bus_level(t, ab, 0.5)
	v.play()
	var during: float = await _bus_level(t, ab, 1.5)
	tone.queue_free()
	v.queue_free()
	for n: String in a.STEMS:
		(a.players[n] as AudioStreamPlayer).stream_paused = false
	t.check("voice_ducks_ambience", before - during > 1.0 and before - during < 7.0, "%.1f dB" % (before - during))


## Mean peak level of a bus over the second half of `secs`, without its own volume setting (the gusts move it).
func _bus_level(t, bus: int, secs: float) -> float:
	var t0 := Time.get_ticks_msec()
	var sum := 0.0
	var n := 0
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		await t.frames(1)
		if Time.get_ticks_msec() - t0 > secs * 500.0:
			sum += AudioServer.get_bus_peak_volume_left_db(bus, 0) - AudioServer.get_bus_volume_db(bus)
			n += 1
	return sum / maxi(n, 1)


func _rms(w: AudioStreamWAV, from: int, to: int, every := 1) -> float:
	var d := w.data   # (read once: each read of .data is a copy)
	var s := 0.0
	for i in range(from, to, every):
		var v := float(d.decode_s16(i * 2))
		s += v * v
	return sqrt(s / maxf((to - from) / every, 1))
