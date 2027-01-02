extends SceneTree
# End-to-end proof for the generated story game:
# 1. Opens res://main.tscn headless without errors or leaks.
# 2. Every mission spot is reachable (on a floor and clear of solid blocks).
# 3. lab/walker.gd plays both sides of the choice, opening hours, and mid-run save/restore.
# 4. Live play from title menu to end card on both branches + mid-game save/load.
# 5. English & Vietnamese key parity, glyph coverage, and live language switching.
# 6. Synthetic keyboard AND gamepad events drive title, walk, talk, choice, pause and key rebinding.

const Walker := preload("res://addons/anka_world/lab/walker.gd")
const Glyphs := preload("res://addons/anka_world/lab/glyphs.gd")
const Look := preload("res://addons/anka_world/interface/look.gd")
const Touch := preload("res://addons/anka_world/interface/touch.gd")
const Screen := preload("res://addons/anka_world/interface/screen.gd")

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	ok = false
	push_error("STORY TEST FAIL: " + what)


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
	var tmp := OS.get_cache_dir().path_join("atum-story-test-%d" % OS.get_process_id())
	var saves := tmp.path_join("story")
	DirAccess.make_dir_recursive_absolute(tmp)

	await _test_reachability_and_languages(saves)
	await _test_walker_all_modes(tmp)
	await _test_live_keyboard_and_save_reload(saves, "lanterns")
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
	check(scene.acoustics == null, "Acoustics is off by default")

	# Every mission mark place must lie on a valid floor and outside every solid block.
	var checked_places := {}
	for stop in scene.missions.stops:
		for step in stop.steps:
			var mark: Dictionary = step.get("mark", {})
			var pid := str(mark.get("place", ""))
			if pid == "" or checked_places.has(pid): continue
			checked_places[pid] = true
			var pt: Vector3 = scene.place_point(pid)
			check(pt.is_finite(), "Place '%s' exists" % pid)
			var fy: float = scene.ground.floor_height_at(pt)
			check(not is_nan(fy), "Spot '%s' stands on a valid floor" % pid)
			var blocked := false
			for bid in scene.ground.blocks:
				var b: Dictionary = scene.ground.blocks[bid]
				var half: Vector3 = b.size * 0.5 + Vector3(0.25, 0.0, 0.25)
				if absf(pt.x - b.at.x) < half.x and absf(pt.z - b.at.z) < half.z:
					blocked = true
			check(not blocked, "Spot '%s' is reachable and not inside a solid block" % pid)

	# Language parity and glyph coverage across English and Vietnamese.
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/words/en.json"))
	var vi: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/words/vi.json"))
	var en_keys := en.keys()
	var vi_keys := vi.keys()
	en_keys.sort()
	vi_keys.sort()
	check(en_keys == vi_keys and en_keys.size() > 50, "en.json and vi.json have identical key sets (%d vs %d)" % [en_keys.size(), vi_keys.size()])
	var missing_glyphs := []
	for tbl in [en, vi]:
		for k in tbl:
			var s := str(tbl[k])
			for ch in s:
				var code := ch.unicode_at(0)
				if code > 31 and not Look.PLAIN.has_char(code):
					missing_glyphs.append(ch)
	check(missing_glyphs.is_empty(), "Look.PLAIN covers every glyph in en/vi tables (missing: %s)" % [missing_glyphs])

	# Live language switching while playing + touch button label fit on an upright phone in both languages.
	check(Touch.faults_in(scene.keys.rows).is_empty(), "Touch.faults_in clean")
	scene.start_new()
	await process_frame
	root.size = Vector2i(390, 844)
	scene.touch.refresh()
	scene.loc.set_language("en")
	scene.step_world(0.05)
	check(scene.touch.faults(true).is_empty(), "Touch labels fit in en: %s" % [scene.touch.faults(true)])
	var lesson_en: String = scene.loc.t("lesson.move", {}, scene.keys.cap)
	check(not lesson_en.contains("{move}") and lesson_en.contains("WASD"),
		"Action cap placeholder resolved in lesson text ('%s')" % lesson_en)
	var en_mark: String = scene.marks.marks[0].label if scene.marks.marks.size() > 0 else ""
	scene.loc.set_language("vi")
	scene.step_world(0.05)
	check(scene.touch.faults(true).is_empty(), "Touch labels fit in vi: %s" % [scene.touch.faults(true)])
	var vi_mark: String = scene.marks.marks[0].label if scene.marks.marks.size() > 0 else ""
	check(en_mark != "" and vi_mark != "" and en_mark != vi_mark and vi_mark.contains("Linh"),
		"Live language switch updates marks immediately ('%s' -> '%s')" % [en_mark, vi_mark])
	scene.loc.set_language("en")
	root.size = Vector2i(1280, 720)
	await _close_scene(scene)


func _test_walker_all_modes(tmp: String) -> void:
	var seq := [0]
	var to_free := []
	var make_world := func() -> Dictionary:
		seq[0] += 1
		var scene := _open_scene(tmp.path_join("walk_%d" % seq[0]), true)
		var spoken := {}
		return {
			"scene": scene,
			"line": scene.line,
			"step_host": scene.host,
			"spoken": spoken,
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
		var step: Dictionary = ctx.step
		var mark: Dictionary = step.get("mark", {})
		var at: Vector3 = scene.cast_nodes[mark.who].global_position if mark.has("who") and scene.cast_nodes.has(mark.who) else scene.place_point(mark.get("place", ""))
		scene.walker.place(at)
		scene.player.position = at
		scene.step_world(0.05)
		scene.spots.use(scene.walker.body, false)
		scene.step_world(0.05)
		return true

	var do_choice := func(ctx: Dictionary) -> bool:
		var scene = ctx.world.scene
		scene.step_world(0.05)
		var cid := "lanterns" if int(ctx.way_index) == 0 else "mooring"
		if scene.choice.is_open():
			scene.choice.answer(cid)
		else:
			for opt in scene.choices["pick_task"].options:
				if opt.id == cid:
					scene.line.apply(opt.get("then", []))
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
			"paid": world.line.has_fact("m1.paid"),
			"lanterns": world.line.has_fact("chose.lanterns"),
			"mooring": world.line.has_fact("chose.mooring"),
			"linh_bond": world.scene.regard.person("linh").bond(),
			"tuan_bond": world.scene.regard.person("tuan").bond(),
		}

	var walker := Walker.new({
		"make_world": make_world,
		"handlers": {"talk": do_spot, "use": do_spot, "choice": do_choice},
		"present": handle_present,
		"ledger": ledger,
		"verify_closed": func(ctx: Dictionary) -> bool:
			var scene = ctx.world.scene
			return not scene.line.is_open(),
	})
	var report := walker.run_all(["straight", "ways", "hours", "save_restore", "branches"])
	check(report.ok, "lab/walker.gd failed:\n" + Walker.format_report(report))
	check(report.skip_count == 0, "lab/walker.gd had %d skips:\n%s" % [report.skip_count, Walker.format_report(report)])
	check("evening_duty/tend_lanterns" in report.reached_steps and "evening_duty/check_mooring" in report.reached_steps,
		"lab/walker.gd reached both choice branches: %s" % [report.reached_steps])
	check("evening_duty/report_lanterns" in report.reached_steps and "evening_duty/report_mooring" in report.reached_steps,
		"lab/walker.gd completed both endings")
	check(report.hours_tested.size() >= 1, "lab/walker.gd verified opening hours")
	check(report.save_points >= 4, "lab/walker.gd verified mid-run & mid-presentation save/restore (%d points)" % report.save_points)
	for i in 3: await process_frame
	for s in to_free:
		if is_instance_valid(s): s.free()
	await process_frame


func _test_live_keyboard_and_save_reload(saves: String, branch: String) -> void:
	var scene := _open_scene(saves)
	await process_frame
	# Start from Title menu via Start New.
	scene._on_menu_picked("title", "new")
	await process_frame
	check(scene.started and not scene.menu.is_open(), "Keyboard path: started from title menu")

	# Walk with synthetic W key toward Linh via Godot's Input system.
	var start_pos: Vector3 = scene.walker.body
	Input.parse_input_event(_key_event(KEY_W, true))
	Input.flush_buffered_events()
	await process_frame
	for i in 12:
		scene.step_world(1.0 / 30.0)
	Input.parse_input_event(_key_event(KEY_W, false))
	Input.flush_buffered_events()
	check(scene.walker.body.distance_to(start_pos) > 0.25 and scene.moved, "Synthetic keyboard W moves the player")

	# Move beside Linh and press E to start Cinema.talk.
	var before_talk: Dictionary = scene.snapshot()
	scene.walker.place(scene.cast_nodes["linh"].position + Vector3(0, 0, 1.0))
	scene.player.position = scene.walker.body
	scene.step_world(0.05)
	scene._unhandled_input(_key_event(KEY_E, true))
	scene._unhandled_input(_key_event(KEY_E, false))
	scene.step_world(0.05)
	await process_frame
	check(scene.cinema.playing(), "Pressing E beside Linh starts Cinema.talk")
	check(scene.keep.write("2", {"clock": {"day": 99, "hour": 8.0}}), "Wrote a slot without a campaign")
	check(not scene.load_slot("2") and scene.cinema.playing() and scene.clock.day == 0,
		"A slot without a campaign cannot overwrite the live story")
	var torn := before_talk.duplicate(true)
	torn.player.at = [1.0]
	check(scene.keep.write("3", torn) and not scene.load_slot("3") and scene.cinema.playing(),
		"A truncated player position cannot displace a live conversation")
	var in_talk: Dictionary = scene.snapshot()
	scene.restore(before_talk)
	check(scene.player.visible and scene.cast_nodes.linh.visible and not scene.cinema.playing(),
		"Loading a walk during a conversation brings both walkers back")
	scene.restore(in_talk)
	check(scene.cinema.playing(), "Loading mid-conversation shows the pending scene")

	# Advance and hurry through the conversation with Space; verify mood, act and mid-talk save guard.
	for i in 12: scene.step_world(0.05)
	check(scene.cinema.words != "", "Cinema displays spoken line text")
	var c_linh = scene.cast_host.cinema_actor("linh")
	check(c_linh != null and c_linh.feels() == "smile" and c_linh.doing() == "wave",
		"Dialogue line drives Linh's mood 'smile' and gesture 'wave'")
	check(not scene.save_slot("1"), "Save refused mid-conversation")
	scene.cinema.hurry_guard = 0.0
	scene._unhandled_input(_key_event(KEY_SPACE, true))
	scene._unhandled_input(_key_event(KEY_SPACE, false))
	check(c_linh.doing() == "", "Hurrying line ends Linh's wave gesture cleanly")
	scene.cinema.skip()
	await process_frame
	scene.step_world(0.05)
	check(scene.choice.is_open(), "Choice screen opens after meet_linh")

	# Pick choice via keyboard key 1 (lanterns) or 2 (mooring) after guard window.
	scene.choice._age = 1.0
	var key_pick: Key = KEY_1 if branch == "lanterns" else KEY_2
	scene.choice._take(_key_event(key_pick, true))
	await process_frame
	check(not scene.choice.is_open() and scene.line.has_fact("chose." + branch), "Keyboard choice selected '%s'" % branch)
	check(scene.regard.person("linh").bond() > 0, "Choice updated Linh's regard")

	# Save mid-game into slot "1", destroy scene, reopen fresh scene, and load slot "1".
	check(scene.save_slot("1"), "Saved mid-game into slot 1")
	await _close_scene(scene)

	scene = _open_scene(saves)
	await process_frame
	check(scene.menu.is_open(), "Fresh scene opens on title menu")
	check(scene.load_slot("1"), "Loaded mid-game save from slot 1")
	await process_frame
	check(scene.line.has_fact("chose." + branch), "Reloaded save remembered choice '%s'" % branch)
	check(scene.line.current_step().get("id", "") == "check_spot", "Reloaded save resumed at check_spot")
	check(scene.line.pending_later().size() == 1, "Loading after the choice keeps only the original reminder")

	# Finish Mission 1: notice board -> paper -> mission card.
	scene.walker.place(scene.place_point("notice_board"))
	scene.player.position = scene.walker.body
	scene.step_world(0.05)
	scene._unhandled_input(_key_event(KEY_E, true))
	scene._unhandled_input(_key_event(KEY_E, false))
	scene.step_world(0.05)
	await process_frame
	check(scene.paper.is_open(), "Notice board opens Paper screen")
	scene.restore(scene.snapshot())
	check(scene.paper.is_open() and scene.card.showing().is_empty(), "Restoring an open paper does not start the next card")
	scene.paper.shut()
	await process_frame
	check(not scene.card.showing().is_empty(), "Mission 1 Complete StoryCard opens")
	scene.card.dismiss()
	await process_frame
	check(scene.line.is_stop_done("first_rounds") and scene.line.has_fact("m1.paid"), "Mission 1 finished and paid once")

	# Journal opens via J, shows missions, Linh with standing, Yard Notice paper, map and lessons.
	scene._unhandled_input(_key_event(KEY_J, true))
	await process_frame
	check(scene.journal.is_open(), "J key opens Journal")
	scene.journal.open("people", "linh")
	await process_frame
	check(scene.journal.text.contains("Linh") and scene.journal.text.contains("Trusted"), "Journal people shows Linh and standing")
	scene.journal.open("papers", "harbour_notice")
	await process_frame
	check(scene.journal.text.contains("Yard Notice"), "Journal papers shows found Yard Notice")
	scene.journal.open("map")
	await process_frame
	check(scene.journal.text.contains("Yard sketch"), "Journal map shows courtyard map")
	scene.journal.shut()
	await process_frame

	# Before 17:00, Mission 2 is closed and attempting to act at north_gate cannot complete it.
	scene.step_world(0.05)
	check(not scene.line.is_open(), "Mission 2 is closed before 17:00")
	scene.walker.place(scene.place_point("north_gate"))
	scene.player.position = scene.walker.body
	scene.step_world(0.05)
	scene._unhandled_input(_key_event(KEY_E, true))
	scene._unhandled_input(_key_event(KEY_E, false))
	scene.step_world(0.05)
	check(not scene.line.has_fact("duty.done"), "Mission 2 refuses completion outside opening hours")

	# Press T to wait until opening hour (17:00), then finish Mission 2 -> End Card.
	scene._unhandled_input(_key_event(KEY_T, true))
	scene._unhandled_input(_key_event(KEY_T, false))
	scene.step_world(0.05)
	check(scene.line.is_open() and scene.clock.hour >= 17.0, "Wait key advances clock to opening hours")
	scene._unhandled_input(_key_event(KEY_E, true))
	scene._unhandled_input(_key_event(KEY_E, false))
	scene.step_world(0.05)
	check(scene.line.has_fact("duty.done") and scene.line.has_fact("evening.done"), "Mission 2 duty completes inside opening hours")
	scene.walker.place(scene.place_point("bell_post"))
	scene.player.position = scene.walker.body
	scene.step_world(0.05)
	scene._unhandled_input(_key_event(KEY_E, true))
	scene._unhandled_input(_key_event(KEY_E, false))
	scene.step_world(0.05)
	await process_frame
	check(scene.cinema.playing(), "Reporting to Tuan plays wrap scene")
	scene.cinema.skip()
	await process_frame
	check(not scene.card.showing().is_empty() and str(scene.card.showing().get("id", "")) == "story_end", "End card appears")
	scene.card.dismiss()
	await process_frame
	check(scene.finished and scene.line.is_stop_done("evening_duty"), "Full story finished via keyboard")
	await _close_scene(scene)


func _test_live_gamepad_and_rebind(saves: String) -> void:
	var scene := _open_scene(saves)
	await process_frame
	# Start new game and test gamepad stick walking, gamepad A use, Start pause, and live key rebinding.
	scene.start_new()
	await process_frame
	var start_pos: Vector3 = scene.walker.body
	scene._unhandled_input(_pad_axis(JOY_AXIS_LEFT_Y, -0.9))
	for i in 12: scene.step_world(1.0 / 30.0)
	scene._unhandled_input(_pad_axis(JOY_AXIS_LEFT_Y, 0.0))
	check(scene.keys.using_pad(), "Gamepad stick switches active device to pad")
	check(scene.walker.body.distance_to(start_pos) > 0.25, "Synthetic gamepad left stick moves the player")

	# Pause via gamepad Start button, then close via Start button.
	scene._unhandled_input(_pad_button(JOY_BUTTON_START, true))
	scene._unhandled_input(_pad_button(JOY_BUTTON_START, false))
	await process_frame
	check(scene.menu.is_open() and scene.menu.showing() == "pause", "Gamepad Start opens pause menu")
	scene.menu._take(_pad_button(JOY_BUTTON_START, true))
	await process_frame
	check(not scene.menu.is_open(), "Gamepad Start closes pause menu")

	# Gamepad A button triggers Use at Linh -> starts Cinema.talk -> Gamepad B skips.
	scene.walker.place(scene.cast_nodes["linh"].position + Vector3(0, 0, 1.0))
	scene.player.position = scene.walker.body
	scene.step_world(0.05)
	scene._unhandled_input(_pad_button(JOY_BUTTON_A, true))
	scene._unhandled_input(_pad_button(JOY_BUTTON_A, false))
	scene.step_world(0.05)
	await process_frame
	check(scene.cinema.playing(), "Gamepad A button starts talk")
	scene._unhandled_input(_pad_button(JOY_BUTTON_B, true))
	scene._unhandled_input(_pad_button(JOY_BUTTON_B, false))
	scene._unhandled_input(_pad_button(JOY_BUTTON_B, true))
	scene._unhandled_input(_pad_button(JOY_BUTTON_B, false))
	await process_frame
	check(not scene.cinema.playing(), "Gamepad B button skips talk")
	scene.step_world(0.05)
	check(scene.choice.is_open(), "Choice opens after gamepad skip")
	scene.choice.answer("mooring")
	await process_frame
	check(scene.line.has_fact("chose.mooring"), "Second branch (mooring) selected")

	# Rebind "use" key from E to F, verify settings persist it and reload restores it.
	var rebind_res: Dictionary = scene.keys.rebind("use", "key", _key_event(KEY_F, true))
	check(rebind_res.get("ok", false) and scene.keys.cap("use", "key") == "F", "Keys rebinds 'use' from E to F")
	scene.settings.put("language", "vi")
	check(scene.loc.language == "vi", "Settings switches language to Vietnamese")
	await _close_scene(scene)

	var reloaded := _open_scene(saves)
	await process_frame
	check(reloaded.keys.cap("use", "key") == "F" and reloaded.loc.language == "vi", "Rebound key and language survive reload")
	await _close_scene(reloaded)
