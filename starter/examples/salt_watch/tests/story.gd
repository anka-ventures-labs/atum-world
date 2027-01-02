extends SceneTree
# End-to-end proof for Salt Watch (second story game built from GAME_PLAYBOOK.md):
# 1. Reachability of all mission spots (including stacked 3.2 m tower deck).
# 2. EN/FR key parity, French glyph coverage, live language switch, and touch-button fit.
# 3. lab/walker.gd across straight, ways, hours, save_restore and branches (both tower & sluice).
# 4. Live play: keyboard walk, Claire talk (mood/act), choice, tide table paper, journal,
#    opening hours (08:00-13:00), real ladder climb up & down via walking/climb.gd,
#    mid-climb save refusal, save/reload on top of the 3.2 m tower, and finish.
# 5. Synthetic gamepad play & key rebinding.

const Walker := preload("res://addons/anka_world/lab/walker.gd")
const Look := preload("res://addons/anka_world/interface/look.gd")
const Touch := preload("res://addons/anka_world/interface/touch.gd")

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	ok = false
	push_error("SALT WATCH FAIL: " + what)


func _initialize() -> void: run.call_deferred()


func _open_scene(saves_path: String, auto := false) -> Node3D:
	var scene: Node3D = load("res://main.tscn").instantiate()
	scene.saves = saves_path
	scene.auto_start = auto
	root.add_child(scene)
	return scene


func _close_scene(scene: Node) -> void:
	for i in 3: await process_frame
	if is_instance_valid(scene): scene.free()
	await process_frame


func _cleanup_dir(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path): return
	for f in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(f))
	DirAccess.remove_absolute(dir_path)


func _key_event(code: Key, pressed := true) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	return e


func _pad_button(btn: JoyButton, pressed := true) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = btn
	e.pressed = pressed
	return e


func _pad_axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = axis
	e.axis_value = value
	return e


func run() -> void:
	var tmp := OS.get_cache_dir().path_join("salt-watch-test-%d" % OS.get_process_id())
	var saves := tmp.path_join("story")
	DirAccess.make_dir_recursive_absolute(tmp)

	await _test_reachability_and_languages(saves)
	await _test_walker_all_modes(tmp)
	await _test_live_climb_and_save_reload(saves)
	await _test_live_gamepad_and_rebind(tmp.path_join("pad_story"))

	_cleanup_dir(tmp)
	await create_timer(0.1).timeout
	if ok and checks > 0:
		print("STORY OK, %d checks" % checks)
	quit(0 if (ok and checks > 0) else 1)


func _test_reachability_and_languages(saves: String) -> void:
	var scene := _open_scene(saves)
	await process_frame
	check(scene.menu.is_open() and scene.menu.showing() == "title", "Opens on title menu")
	check(scene.mechanic("climb") != null and scene.mechanic("climb").climb != null, "Climb mechanic initialized from data")

	# Every mission mark spot must stand on a valid floor and outside solid blocks on its storey.
	var checked := {}
	for stop in scene.missions.stops:
		for step in stop.steps:
			var pid := str(step.get("mark", {}).get("place", ""))
			if pid == "" or checked.has(pid): continue
			checked[pid] = true
			var pt: Vector3 = scene.place_point(pid)
			check(pt.is_finite(), "Place '%s' exists" % pid)
			var fy: float = scene.ground.floor_height_at(pt)
			check(not is_nan(fy) and absf(fy - pt.y) < 0.1, "Spot '%s' stands on floor y=%.2f (got %s)" % [pid, pt.y, str(fy)])
			var blocked := false
			for bid in scene.ground.blocks:
				var b: Dictionary = scene.ground.blocks[bid]
				if b.has("low") and (pt.y < float(b.low) or pt.y > float(b.high)): continue
				var half: Vector3 = b.size * 0.5 + Vector3(0.25, 0.0, 0.25)
				if absf(pt.x - b.at.x) < half.x and absf(pt.z - b.at.z) < half.z:
					blocked = true
			check(not blocked, "Spot '%s' is reachable and not inside a solid block" % pid)

	# EN/FR parity & glyph coverage.
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/words/en.json"))
	var fr: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/words/fr.json"))
	var en_keys := en.keys()
	var fr_keys := fr.keys()
	en_keys.sort()
	fr_keys.sort()
	check(en_keys == fr_keys and en_keys.size() > 50, "en.json and fr.json have identical key sets (%d vs %d)" % [en_keys.size(), fr_keys.size()])
	var missing_glyphs := []
	for tbl in [en, fr]:
		for k in tbl:
			for ch in str(tbl[k]):
				var code := ch.unicode_at(0)
				if code > 31 and not Look.PLAIN.has_char(code):
					missing_glyphs.append(ch)
	check(missing_glyphs.is_empty(), "Look.PLAIN covers every glyph in en/fr tables (missing: %s)" % [missing_glyphs])

	# Touch button fit on upright phone in both English and French.
	check(Touch.faults_in(scene.keys.rows).is_empty(), "Touch.faults_in clean: %s" % [Touch.faults_in(scene.keys.rows)])
	scene.start_new()
	await process_frame
	root.size = Vector2i(390, 844)
	scene.touch.refresh()
	scene.loc.set_language("en")
	scene.step_world(0.05)
	check(scene.touch.faults(true).is_empty(), "Touch labels fit in en: %s" % [scene.touch.faults(true)])
	var en_mark: String = scene.marks.marks[0].label if scene.marks.marks.size() > 0 else ""
	scene.loc.set_language("fr")
	scene.step_world(0.05)
	check(scene.touch.faults(true).is_empty(), "Touch labels fit in fr: %s" % [scene.touch.faults(true)])
	var fr_mark: String = scene.marks.marks[0].label if scene.marks.marks.size() > 0 else ""
	check(en_mark != "" and fr_mark != "" and en_mark != fr_mark and fr_mark.contains("Claire"),
		"Live EN->FR switch updates marks ('%s' -> '%s')" % [en_mark, fr_mark])
	scene.loc.set_language("en")
	root.size = Vector2i(1280, 720)
	await _close_scene(scene)


func _test_walker_all_modes(tmp: String) -> void:
	var seq := [0]
	var to_free := []
	var make_world := func() -> Dictionary:
		seq[0] += 1
		var scene := _open_scene(tmp.path_join("walk_%d" % seq[0]), true)
		return {
			"scene": scene,
			"line": scene.line,
			"step_host": scene.host,
			"spoken": {},
			"advance_hours": func(h: float) -> void:
				scene.clock.advance_hours(h)
				scene.regard.advance()
				scene.schedule.tick(),
			"snapshot": func() -> Dictionary: return scene.snapshot(),
			"restore": func(d: Dictionary) -> void: scene.restore(d),
			"dispose": func() -> void:
				if is_instance_valid(scene):
					scene.set_process(false)
					scene.visible = false
					to_free.append(scene),
		}

	var do_spot := func(ctx: Dictionary) -> bool:
		var scene = ctx.world.scene
		var mark: Dictionary = ctx.step.get("mark", {})
		var at: Vector3 = scene.cast_nodes[mark.who].global_position if mark.has("who") and scene.cast_nodes.has(mark.who) else scene.place_point(mark.get("place", ""))
		scene.walker.place(at)
		scene.player.position = at
		scene.step_world(0.05)
		scene.spots.use(scene.walker.body, false)
		scene.step_world(0.05)
		return true

	var do_climb := func(ctx: Dictionary) -> bool:
		var scene = ctx.world.scene
		var cm = scene.mechanic("climb")
		# Actually climb the ladder to reach tower_lamp!
		scene.walker.place(scene.place_point("ladder_foot"))
		scene.player.position = scene.walker.body
		scene.player.rotation.y = 0.0
		scene.step_world(0.05)
		if not cm.toggle_climb(): return false
		for _i in 240:
			if not cm.climb.active(): break
			cm.climb.step(1.0 / 60.0, 1.0, 0.0, 0.0)
			scene.walker.body = cm.climb.position
		scene.step_world(0.016)
		if cm.climb.active() or scene.player_position().y < 2.8: return false
		scene.walker.place(scene.place_point("tower_lamp"))
		scene.player.position = scene.walker.body
		scene.step_world(0.05)
		scene.spots.use(scene.walker.body, false)
		scene.step_world(0.05)
		return true

	var do_choice := func(ctx: Dictionary) -> bool:
		var scene = ctx.world.scene
		scene.step_world(0.05)
		var cid := "tower" if int(ctx.way_index) == 0 else "sluice"
		if scene.choice.is_open():
			scene.choice.answer(cid)
		else:
			for opt in scene.choices["duty_pick"].options:
				if opt.id == cid: scene.line.apply(opt.get("then", []))
		scene.step_world(0.05)
		return true

	var handle_present := func(item: Dictionary, ctx: Dictionary) -> bool:
		var scene = ctx.world.scene
		if item.kind == "scene":
			for row in scene.dialogues.get(str(item.id), []):
				ctx.say.call(str(row.text))
			if scene.cinema.playing(): scene.cinema.skip()
		elif item.kind == "paper" and scene.paper.is_open():
			scene.paper.shut()
		elif item.kind == "card" and not scene.card.showing().is_empty():
			scene.card.dismiss()
		if scene.line.blocked() and scene.line.presentation().get("token", "") == item.token:
			scene.line.finish(item.token)
		return true

	var ledger := func(world: Dictionary) -> Dictionary:
		return {
			"logged": world.line.has_fact("m1.logged"),
			"tower": world.line.has_fact("chose.tower"),
			"sluice": world.line.has_fact("chose.sluice"),
			"claire_bond": world.scene.regard.person("claire").bond(),
			"henri_bond": world.scene.regard.person("henri").bond(),
		}

	var walker := Walker.new({
		"make_world": make_world,
		"handlers": {"talk": do_spot, "use": do_spot, "climb": do_climb, "choice": do_choice},
		"present": handle_present,
		"ledger": ledger,
		"verify_closed": func(ctx: Dictionary) -> bool: return not ctx.world.scene.line.is_open(),
	})
	var report := walker.run_all(["straight", "ways", "hours", "save_restore", "branches"])
	check(report.ok, "lab/walker.gd failed:\n" + Walker.format_report(report))
	check(report.skip_count == 0, "lab/walker.gd had %d skips" % report.skip_count)
	check("morning_signal/trim_lamp" in report.reached_steps and "morning_signal/turn_sluice" in report.reached_steps,
		"Walker reached both tower climb and sluice branches: %s" % [report.reached_steps])
	check(report.hours_tested.size() >= 1, "Walker verified opening hours")
	check(report.save_points >= 4, "Walker verified save/restore points (%d)" % report.save_points)
	for i in 3: await process_frame
	for s in to_free:
		if is_instance_valid(s): s.free()
	await process_frame


func _test_live_climb_and_save_reload(saves: String) -> void:
	var scene := _open_scene(saves)
	await process_frame
	scene._on_menu_picked("title", "new")
	await process_frame
	check(scene.started and not scene.menu.is_open(), "Started from title menu")

	# Talk to Claire -> verify mood & act -> pick tower.
	scene.walker.place(scene.cast_nodes["claire"].position + Vector3(0, 0, 1.0))
	scene.player.position = scene.walker.body
	scene.step_world(0.05)
	scene._unhandled_input(_key_event(KEY_E, true))
	scene._unhandled_input(_key_event(KEY_E, false))
	scene.step_world(0.05)
	await process_frame
	check(scene.cinema.playing(), "Pressing E beside Claire starts Cinema.talk")
	for i in 12: scene.step_world(0.05)
	var c_claire = scene.cast_host.cinema_actor("claire")
	check(c_claire != null and c_claire.feels() == "worried" and c_claire.doing() == "point",
		"Dialogue drives Claire's mood 'worried' and gesture 'point'")
	scene.cinema.skip()
	await process_frame
	scene.step_world(0.05)
	check(scene.choice.is_open(), "Choice screen opens after dawn_brief")
	scene.choice.answer("tower")
	await process_frame
	check(scene.line.has_fact("chose.tower") and scene.regard.person("claire").bond() == 2, "Chose tower duty")

	# Read tide table paper at boathouse desk.
	scene.walker.place(scene.place_point("boathouse_desk"))
	scene.player.position = scene.walker.body
	scene.step_world(0.05)
	scene._unhandled_input(_key_event(KEY_E, true))
	scene._unhandled_input(_key_event(KEY_E, false))
	scene.step_world(0.05)
	await process_frame
	check(scene.paper.is_open(), "Boathouse desk opens tide ledger paper")
	scene.paper.shut()
	await process_frame
	check(not scene.card.showing().is_empty(), "Mission 1 complete card opens")
	scene.card.dismiss()
	await process_frame
	check(scene.line.is_stop_done("dawn_watch") and scene.line.has_fact("m1.logged"), "Mission 1 finished")

	# Verify Mission 2 is closed before 08:00, then press T to wait until 08:00 (Henri shifts to jetty_end).
	scene.step_world(0.05)
	check(not scene.line.is_open(), "Mission 2 is closed at 06:45")
	scene._unhandled_input(_key_event(KEY_T, true))
	scene._unhandled_input(_key_event(KEY_T, false))
	scene.step_world(0.05)
	check(scene.line.is_open() and scene.clock.hour >= 8.0, "Wait key advances to 08:00")
	check(scene.cast_nodes["henri"].position.distance_to(scene.place_point("jetty_end")) < 0.2,
		"Henri moved to jetty_end at 08:00 per schedule")

	# Walk to ladder foot, press C to grab ladder, refuse saving mid-climb, climb to 3.2 m deck!
	var cm = scene.mechanic("climb")
	scene.walker.place(scene.place_point("ladder_foot"))
	scene.player.position = scene.walker.body
	scene.player.rotation.y = 0.0
	scene.step_world(0.05)
	scene._unhandled_input(_key_event(KEY_C, true))
	scene._unhandled_input(_key_event(KEY_C, false))
	check(cm.climb.active() and scene.active_mechanic() == cm, "Pressing C at ladder foot starts climbing")
	check(not scene.save_slot("1"), "Saving is refused mid-climb")

	# Hold W to climb all the way onto the 3.2 m stone balcony.
	Input.parse_input_event(_key_event(KEY_W, true))
	Input.flush_buffered_events()
	for _i in 240:
		if not cm.climb.active(): break
		scene.step_world(1.0 / 60.0)
	Input.parse_input_event(_key_event(KEY_W, false))
	Input.flush_buffered_events()
	check(not cm.climb.active() and scene.active_mechanic() == null and absf(scene.player_position().y - 3.2) < 0.15,
		"Player climbed onto 3.2 m tower deck (active=%s pos=%s)" % [cm.climb.active(), scene.player_position()])

	# Walk across the upper balcony toward the fog lamp (proves tower_base does not block y=3.2!).
	var deck_start: Vector3 = scene.player_position()
	scene.view.yaw = 0.0
	Input.parse_input_event(_key_event(KEY_W, true))
	Input.flush_buffered_events()
	for _i in 60:
		scene.step_world(1.0 / 30.0)
	Input.parse_input_event(_key_event(KEY_W, false))
	Input.flush_buffered_events()
	check(scene.player_position().z < deck_start.z - 1.5 and absf(scene.player_position().y - 3.2) < 0.1,
		"Player walked freely across upper balcony to fog lamp (from %s to %s)" % [deck_start, scene.player_position()])

	# Save on top of the tower, reopen fresh scene, reload slot 1, and confirm y=3.2 & climbed tower_ladder!
	check(scene.save_slot("1"), "Saved on top of the tower deck")
	await _close_scene(scene)
	scene = _open_scene(saves)
	await process_frame
	check(scene.load_slot("1"), "Loaded save from slot 1")
	await process_frame
	cm = scene.mechanic("climb")
	check(absf(scene.player_position().y - 3.2) < 0.15 and scene.line.holds(["climbed tower_ladder"]),
		"Reloaded save restored 3.2 m tower position and climbed tower_ladder")

	# Light the brass fog lamp, climb back down, report to Henri, and finish.
	scene.walker.place(scene.place_point("tower_lamp"))
	scene.player.position = scene.walker.body
	scene.step_world(0.05)
	scene._unhandled_input(_key_event(KEY_E, true))
	scene._unhandled_input(_key_event(KEY_E, false))
	scene.step_world(0.05)
	check(scene.line.has_fact("signal.done") and scene.line.has_fact("signal.sent"), "Fog lamp lit on upper deck")

	# Climb down from top of ladder!
	var top_pt: Vector3 = scene.vec3(scene.place.climbs[0].land)
	scene.walker.place(top_pt)
	scene.player.position = scene.walker.body
	scene.player.rotation.y = PI
	scene.step_world(0.05)
	scene._unhandled_input(_key_event(KEY_C, true))
	scene._unhandled_input(_key_event(KEY_C, false))
	check(cm.climb.active(), "Pressing C at top of ladder begins descending")
	Input.parse_input_event(_key_event(KEY_S, true))
	Input.flush_buffered_events()
	for _i in 240:
		if not cm.climb.active(): break
		scene.step_world(1.0 / 60.0)
	Input.parse_input_event(_key_event(KEY_S, false))
	Input.flush_buffered_events()
	check(not cm.climb.active() and absf(scene.player_position().y) < 0.15,
		"Player climbed back down to pier level (active=%s pos=%s)" % [cm.climb.active(), scene.player_position()])

	# Report to Henri -> wrap_tower scene -> watch_end card!
	scene.walker.place(scene.place_point("jetty_end"))
	scene.player.position = scene.walker.body
	scene.step_world(0.05)
	scene._unhandled_input(_key_event(KEY_E, true))
	scene._unhandled_input(_key_event(KEY_E, false))
	scene.step_world(0.05)
	await process_frame
	check(scene.cinema.playing(), "Reporting to Henri plays wrap_tower scene")
	scene.cinema.skip()
	await process_frame
	check(not scene.card.showing().is_empty() and str(scene.card.showing().get("id", "")) == "watch_end", "End card appears")
	scene.card.dismiss()
	await process_frame
	check(scene.finished and scene.line.is_stop_done("morning_signal"), "Full Salt Watch story completed")
	await _close_scene(scene)


func _test_live_gamepad_and_rebind(saves: String) -> void:
	var scene := _open_scene(saves)
	await process_frame
	scene.start_new()
	await process_frame
	var rebind_res: Dictionary = scene.keys.rebind("climb", "key", _key_event(KEY_R, true))
	check(rebind_res.get("ok", false) and scene.keys.cap("climb", "key") == "R", "Rebound climb key from C to R")
	scene._unhandled_input(_pad_axis(JOY_AXIS_LEFT_Y, -0.9))
	for i in 10: scene.step_world(1.0 / 30.0)
	scene._unhandled_input(_pad_axis(JOY_AXIS_LEFT_Y, 0.0))
	check(scene.keys.using_pad(), "Gamepad stick activates pad device")
	await _close_scene(scene)
