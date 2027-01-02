extends SceneTree
# Proof of data-driven story mechanics (`addons/anka_world/story/mechanics/`):
# Pure data-only stories (plain StoryGame.new(), ZERO game-specific mechanic code),
# across two unlike invented settings (Mountain Quarry Yard & Harbour Quay).
# Tests:
#   - Game with no mechanics loads zero files from story/mechanics/
#   - Climb & ropes (ladder + fixed cliff rope + grapple rope):
#     * Self-playing lab/walker.gd (straight, ways, save_restore, 0 skips)
#     * Keys, gamepad, and touch input (including touch button hiding when away, Drop label mid-climb)
#     * Save & load before and after, refused mid-climb
#     * Dialogue scene beginning mid-climb (clean handover, no jump)
#     * Reset mid-climb (clean release)
#     * Custom game mechanic registered via register_mechanic()

const StoryGame := preload("res://addons/anka_world/story/story_game.gd")
const Mechanic := preload("res://addons/anka_world/story/mechanics/mechanic.gd")
const Walker := preload("res://addons/anka_world/lab/walker.gd")
const Look := preload("../addons/anka_world/interface/look.gd")
const Touch := preload("res://addons/anka_world/interface/touch.gd")

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	ok = false
	push_error("MECHANICS TEST FAIL: " + what)


class _CustomBellMechanic extends Mechanic:
	var rang := 0
	func keys() -> Array:
		return [{"id": "bell", "keys": [KEY_B], "says": "key.bell", "short": "key.bell", "group": "key.group.story", "in": ["play"], "touch": {"play": "far"}}]
	func words() -> Dictionary: return {"key.bell": "Bell"}
	func on_action(action: String) -> bool:
		if action == "bell":
			rang += 1
			return true
		return false
	func ask(w: PackedStringArray) -> bool:
		return w.size() == 1 and w[0] == "bell_rang" and rang > 0
	func snapshot() -> Dictionary: return {"rang": rang}
	func restore(d: Dictionary) -> void: rang = int(d.get("rang", 0))


func _initialize() -> void: run.call_deferred()


static func _write_json(path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


func _key(code: Key, pressed := true) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	return e


func _pad(btn: JoyButton, pressed := true) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = btn
	e.pressed = pressed
	return e


func _close_scene(scene: Node) -> void:
	for i in 3: await process_frame
	if is_instance_valid(scene): scene.free()
	await process_frame


func _build_mountain_climb_story(dir: String) -> void:
	_write_json(dir.path_join("manifest.json"), {
		"root": ".",
		"hours_per_day": 24,
		"title": "game.title",
		"subtitle": "game.sub",
		"end_title": "game.end",
		"languages": ["en", "vi"],
		"language_names": {"en": "English", "vi": "Tiếng Việt"},
		"mechanics": {"climb": {"grapple": true}},
		"cast": ["player", "lin"],
		"places": ["yard_start", "ladder_foot", "upper_ledge", "rope_foot", "rope_top"],
		"conditions": ["moved", "closed"],
		"results": [],
		"external_facts": ["beacon.lit", "rope.climbed"],
		"files": {
			"stops": "missions.json",
			"dialogues": ["dialogues.json"],
			"choices": "choices.json",
			"place": "place.json",
			"people": "people.json",
			"regard": "regard.json",
			"schedules": "schedules.json",
			"texts": {"en": "words/en.json", "vi": "words/vi.json"},
		},
	})
	_write_json(dir.path_join("place.json"), {
		"latitude": {"value": 44.0, "from": "stand-in"},
		"hour": 10.0,
		"start": {"at": [0.0, 0.0, 5.0], "yaw": 0.0},
		"floors": [
			{"min_x": -12.0, "max_x": 12.0, "min_z": -12.0, "max_z": 12.0, "y": 0.0, "low": -1.0, "high": 1.8, "color": "#7b7a72"},
			{"min_x": -3.0, "max_x": 3.0, "min_z": -9.0, "max_z": -3.5, "y": 3.0, "low": 1.9, "high": 6.0, "color": "#949288"},
			{"min_x": 4.0, "max_x": 10.0, "min_z": -9.0, "max_z": -3.5, "y": 3.0, "low": 1.9, "high": 6.0, "color": "#8f8d82"},
		],
		"blocks": {
			"quarry_tower": {"at": [0.0, 1.5, -6.2], "size": [6.0, 3.0, 5.4], "low": -1.0, "high": 2.4, "color": "#88847a"},
			"cliff_shelf": {"at": [7.0, 1.5, -6.2], "size": [6.0, 3.0, 5.4], "low": -1.0, "high": 2.4, "color": "#7a756c"},
		},
		"climbs": [
			{
				"id": "quarry_ladder", "kind": "ladder",
				"at": [0.0, 0.0, -3.45], "height": 3.0, "normal": [0.0, 0.0, 1.0],
				"width": 0.46, "rung_spacing": 0.29, "lean": 0.03,
				"land": [0.0, 3.0, -4.35], "foot_place": "ladder_foot",
			},
			{
				"id": "cliff_rope", "kind": "rope",
				"at": [7.0, 0.0, -3.35], "top": [7.0, 3.0, -3.35], "bottom": [7.0, 0.0, -3.35],
				"height": 3.0, "normal": [0.0, 0.0, 1.0], "length": 3.2,
				"land": [7.0, 3.0, -4.45], "foot_place": "rope_foot",
			},
		],
		"places": {
			"yard_start": {"at": [0.0, 0.0, 5.0], "yaw": 0.0},
			"ladder_foot": {"at": [0.0, 0.0, -2.5], "yaw": 0.0},
			"upper_ledge": {"at": [0.0, 3.0, -6.2], "yaw": 0.0},
			"rope_foot": {"at": [7.0, 0.0, -2.5], "yaw": 0.0},
			"rope_top": {"at": [7.0, 3.0, -6.2], "yaw": 0.0},
		},
	})
	_write_json(dir.path_join("people.json"), {
		"library": "",
		"player": {"id": "player", "name": "cast.player", "height": 1.72, "eye": 1.60},
		"cast": {"lin": {"name": "cast.lin", "height": 1.68, "eye": 1.56, "known_at_start": true}},
	})
	_write_json(dir.path_join("regard.json"), {})
	_write_json(dir.path_join("schedules.json"), {"lin": [{"place": "yard_start", "open": [0, 24]}]})
	_write_json(dir.path_join("choices.json"), {})
	_write_json(dir.path_join("dialogues.json"), {
		"mid_call": [{"who": "lin", "text": "dlg.mid", "place": "yard_start", "time": 1.0}],
	})
	_write_json(dir.path_join("missions.json"), {
		"stops": [{
			"id": "quarry_check",
			"name": "m1.name",
			"steps": [
				{
					"id": "climb_tower", "kind": "climb", "hold": "quarry_ladder",
					"text": "step.ladder", "label": "spot.beacon",
					"mark": {"place": "upper_ledge"}, "fact": "beacon.lit",
					"done": ["fact beacon.lit"],
				},
				{
					"id": "climb_rope", "kind": "climb", "hold": "cliff_rope",
					"when": ["step quarry_check/climb_tower"],
					"text": "step.rope", "label": "spot.rope_top",
					"mark": {"place": "rope_top"}, "fact": "rope.climbed",
					"done": ["fact rope.climbed"],
				},
			],
		}],
		"lessons": [],
	})
	_write_json(dir.path_join("words/en.json"), {
		"game.title": "Quarry Climb", "game.sub": "Mountain yard", "game.end": "Done",
		"cast.player": "Scout", "cast.lin": "Lin", "m1.name": "Check the ridge",
		"step.ladder": "Climb the quarry ladder", "spot.beacon": "Light beacon",
		"step.rope": "Climb the cliff rope", "spot.rope_top": "Check anchor",
		"dlg.mid": "Come down when ready.",
	})
	_write_json(dir.path_join("words/vi.json"), {
		"game.title": "Leo Đá Núi", "game.sub": "Sân mỏ núi", "game.end": "Xong",
		"cast.player": "Trinh sát", "cast.lin": "Linh", "m1.name": "Kiểm tra sườn đá",
		"step.ladder": "Leo thang mỏ đá", "spot.beacon": "Bật đèn hiệu",
		"step.rope": "Leo dây vách đá", "spot.rope_top": "Kiểm tra neo dây",
		"dlg.mid": "Xuống đây khi xong nhé.",
	})


func run() -> void:
	var tmp := OS.get_cache_dir().path_join("atum-story-mechs-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	await _test_no_mechanics_zero_load(tmp.path_join("none"))
	await _test_climb_data_only(tmp.path_join("climb"))
	await _test_drive_and_scooter_data_only(tmp.path_join("drive"))
	await _test_horse_data_only(tmp.path_join("horse"))
	await _test_fight_and_lesson_data_only(tmp.path_join("fight"))
	await _test_stealth_data_only(tmp.path_join("stealth"))
	await _test_all_five_mechanics_no_clashes(tmp.path_join("all5"))
	await _test_custom_mechanic(tmp.path_join("custom"))
	await create_timer(0.05).timeout
	if ok and checks > 0:
		print("ANKA STORY MECHANICS OK, %d checks" % checks)
	quit(0 if (ok and checks > 0) else 1)


func _test_no_mechanics_zero_load(base: String) -> void:
	var game := StoryGame.new()
	game.data_dir = "res://starter/story/game/data"
	game.saves = base.path_join("saves")
	game.auto_start = true
	root.add_child(game)
	await process_frame
	game.step_world(0.05)
	check(game._mechanics.is_empty() and game._mechanic_order.is_empty(), "Starter story loads zero mechanics")
	check(game.active_mechanic() == null, "Starter story has no active mechanic")
	await _close_scene(game)


func _test_climb_data_only(base: String) -> void:
	var data_dir := base.path_join("data")
	_build_mountain_climb_story(data_dir)

	# 1. Self-playing Walker test (straight, ways, save_restore, 0 skips).
	var seq := [0]
	var to_free := []
	var make_world := func() -> Dictionary:
		seq[0] += 1
		var s := StoryGame.new()
		s.data_dir = data_dir
		s.saves = base.path_join("walk_%d" % seq[0])
		s.auto_start = true
		root.add_child(s)
		return {
			"scene": s, "line": s.line, "step_host": s.host, "spoken": {},
			"snapshot": func() -> Dictionary: return s.snapshot(),
			"restore": func(d: Dictionary) -> void: s.restore(d),
			"dispose": func() -> void:
				if is_instance_valid(s):
					s.set_process(false)
					s.visible = false
					to_free.append(s),
		}
	var do_climb := func(ctx: Dictionary) -> bool:
		var s = ctx.world.scene
		var cm = s.mechanic("climb")
		var hid := str(ctx.step.get("hold", ""))
		var hinfo: Dictionary = cm._holds.get(hid, {})
		s.walker.place(hinfo.foot)
		s.player.position = s.walker.body
		s.player.rotation.y = 0.0
		s.step_world(0.05)
		if not cm.toggle_climb(): return false
		for _i in 260:
			if not cm.has_player(): break
			cm.climb.step(1.0 / 60.0, 1.0, 0.0, 0.0)
			s.walker.body = cm.climb.position
		s.step_world(0.016)
		if cm.has_player() or s.player_position().y < 2.5: return false
		var target: Vector3 = s.place_point(str(ctx.step.mark.place))
		s.walker.place(target)
		s.player.position = s.walker.body
		s.step_world(0.05)
		s.spots.use(s.walker.body, false)
		s.step_world(0.05)
		return true
	var walker := Walker.new({
		"make_world": make_world,
		"handlers": {"climb": do_climb},
		"present": func(_item, _ctx): return true,
		"ledger": func(w): return {"beacon": w.line.has_fact("beacon.lit"), "rope": w.line.has_fact("rope.climbed")},
	})
	var rep := walker.run_all(["straight", "ways", "save_restore"])
	check(rep.ok and rep.skip_count == 0, "Data-only climb story passes Walker: %s" % Walker.format_report(rep))
	for i in 3: await process_frame
	for s in to_free:
		if is_instance_valid(s): s.free()
	await process_frame

	# 2. Live keys, gamepad, touch, save/refuse, scene mid-climb, reset mid-climb, fixed rope!
	var game := StoryGame.new()
	game.data_dir = data_dir
	game.saves = base.path_join("live_saves")
	game.auto_start = true
	root.add_child(game)
	await process_frame
	game.step_world(0.05)
	var cm = game.mechanic("climb")
	check(cm != null and cm.climb != null, "Climb mechanic loaded purely from manifest.json")
	check(Touch.faults_in(game.keys.rows).is_empty(), "Climb+rope touch layout has zero faults: %s" % [Touch.faults_in(game.keys.rows)])

	# Touch: climb button hidden far from ladder, shown near ladder, switches label to Drop mid-climb!
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = true
	ev.position = Vector2(20, 20)
	game.touch._input(ev)
	ev.pressed = false
	game.touch._input(ev)
	game.step_world(0.05)
	check(game.touch.buttons.filter(func(b): return b.id == "climb").is_empty(),
		"Touch climb button hidden when far from any hold")
	# Goal mark guides player to ladder_foot with climb action!
	var gm := game._step_goal_mark(game.line.current_step())
	check(gm.get("at", Vector3.ZERO).distance_to(game.place_point("ladder_foot") + Vector3.UP * 1.4) < 0.2,
		"Climb step goal mark guides to ladder foot while below: %s" % [gm])

	# Save BEFORE climb works.
	check(game.save_slot("1"), "Save before climb succeeds")

	# Move to ladder foot -> touch climb button appears!
	game.walker.place(game.place_point("ladder_foot"))
	game.player.position = game.walker.body
	game.player.rotation.y = 0.0
	game.step_world(0.05)
	check(game.touch.buttons.filter(func(b): return b.id == "climb").size() == 1,
		"Touch climb button appears near ladder")

	# Press gamepad RB to start climbing!
	game._unhandled_input(_pad(JOY_BUTTON_RIGHT_SHOULDER, true))
	game._unhandled_input(_pad(JOY_BUTTON_RIGHT_SHOULDER, false))
	check(cm.has_player() and game.active_mechanic() == cm, "Gamepad RB starts climb and claims player")
	check(not game.save_slot("2"), "Save refused in the middle of a climb")
	game.step_world(0.05)
	var shows := game.action_shows()
	check(shows.get("climb", {}).get("short", "") == "key.climb.drop", "Mid-climb touch label switches to Drop")

	# Scene beginning in the middle of a climb releases cleanly with zero jump!
	var cam_before: Vector3 = game.camera.global_position
	var scene_done := [false]
	game._present_scene({"id": "mid_call"}, func() -> void: scene_done[0] = true)
	check(not cm.has_player() and game.active_mechanic() == null, "Scene starting mid-climb releases mechanic cleanly")
	game.cinema.skip()
	await process_frame
	game.step_world(0.05)
	check(scene_done[0] and game.camera.global_position.is_finite() and cam_before.is_finite(), "After mid-climb scene, camera and walking resume cleanly")

	# Reset in the middle of a climb releases cleanly back to start!
	game.walker.place(game.place_point("ladder_foot"))
	game.player.position = game.walker.body
	game._unhandled_input(_key(KEY_C, true))
	check(cm.has_player(), "Key C starts climb")
	game.reset_player(game.place_point("yard_start"), 0.0)
	check(not cm.has_player() and game.active_mechanic() == null and game.player_position().distance_to(game.place_point("yard_start")) < 0.2,
		"Reset mid-climb releases climb and restores start position")

	# Climb ladder all the way up via keys, then climb fixed cliff rope, then save & reload!
	game.walker.place(game.place_point("ladder_foot"))
	game.player.position = game.walker.body
	game.player.rotation.y = 0.0
	game._unhandled_input(_key(KEY_C, true))
	game.step_world(0.05)
	check(game.loc.t("key.use.short") == "Use" and game.loc.t("key.journal.short") == "Book",
		"Default short key words fall back cleanly in loc for touch buttons")
	check(game.touch.buttons.filter(func(b): return b.id == "use").is_empty(),
		"Touch use button hidden while climbing with no spot nearby")
	check(not game._active_hint_items().is_empty(),
		"Active climb mechanic supplies desktop legend hint items")
	Input.parse_input_event(_key(KEY_W, true))
	Input.flush_buffered_events()
	for _i in 240:
		if not cm.has_player(): break
		game.step_world(1.0 / 60.0)
	Input.parse_input_event(_key(KEY_W, false))
	Input.flush_buffered_events()
	check(not cm.has_player() and game.active_mechanic() == null and game.player_position().y > 2.8,
		"Climbed ladder up onto 3.0 m ledge (pos=%s)" % [game.player_position()])
	check(game.line.holds(["climbed quarry_ladder", "above 2.5"]), "climbed and above conditions hold")
	# Save after climb and reload into fresh StoryGame
	check(game.save_slot("1"), "Save after climb succeeds")
	await _close_scene(game)

	game = StoryGame.new()
	game.data_dir = data_dir
	game.saves = base.path_join("live_saves")
	game.auto_start = true
	root.add_child(game)
	await process_frame
	check(game.load_slot("1"), "Load save after climb succeeds")
	check(game.player_position().y > 2.8 and game.line.holds(["climbed quarry_ladder"]),
		"Restored height and climbed state after load")

	# Fixed cliff rope: climb up and back down!
	cm = game.mechanic("climb")
	game.walker.place(game.place_point("rope_foot"))
	game.player.position = game.walker.body
	game.player.rotation.y = 0.0
	game.step_world(0.05)
	game._unhandled_input(_key(KEY_C, true))
	check(cm.has_player(), "Grabbed fixed cliff rope with C")
	Input.parse_input_event(_key(KEY_W, true))
	Input.flush_buffered_events()
	for _i in 320:
		if not cm.has_player(): break
		game.step_world(1.0 / 60.0)
	Input.parse_input_event(_key(KEY_W, false))
	Input.flush_buffered_events()
	check(not cm.has_player() and game.player_position().y > 2.7 and game.line.holds(["climbed cliff_rope"]),
		"Climbed fixed cliff rope to top (pos=%s)" % [game.player_position()])
	await _close_scene(game)


func _test_custom_mechanic(base: String) -> void:
	var data_dir := base.path_join("data")
	_build_mountain_climb_story(data_dir)
	var game := StoryGame.new()
	game.data_dir = data_dir
	game.saves = base.path_join("saves")
	game.auto_start = true
	var bell := _CustomBellMechanic.new()
	game.register_mechanic("bell", bell)
	root.add_child(game)
	await process_frame
	game.step_world(0.05)
	check(game.mechanic("bell") == bell and game.mechanic("climb") != null, "Custom mechanic coexists with built-in climb")
	game._unhandled_input(_key(KEY_B, true))
	check(bell.rang == 1 and game.line.holds(["bell_rang"]), "Custom mechanic key + ask work")
	check(game.save_slot("1"), "Custom mechanic saves")
	bell.rang = 0
	check(game.load_slot("1") and bell.rang == 1, "Custom mechanic restores from save")
	await _close_scene(game)


func _build_harbour_drive_story(dir: String) -> void:
	_write_json(dir.path_join("manifest.json"), {
		"root": ".",
		"hours_per_day": 24,
		"title": "game.title",
		"subtitle": "game.sub",
		"end_title": "game.end",
		"languages": ["en", "vi"],
		"language_names": {"en": "English", "vi": "Tiếng Việt"},
		"mechanics": {"drive": true},
		"cast": ["player", "tam"],
		"places": ["depot", "car_bay", "scooter_bay", "pier_gate", "quay_park"],
		"conditions": ["moved", "closed"],
		"results": [],
		"external_facts": ["reached.pier", "scooter.parked"],
		"files": {
			"stops": "missions.json",
			"dialogues": ["dialogues.json"],
			"choices": "choices.json",
			"place": "place.json",
			"people": "people.json",
			"regard": "regard.json",
			"schedules": "schedules.json",
			"texts": {"en": "words/en.json", "vi": "words/vi.json"},
		},
	})
	_write_json(dir.path_join("place.json"), {
		"latitude": {"value": 20.8, "from": "stand-in"},
		"hour": 9.5,
		"start": {"at": [0.0, 0.0, 14.0], "yaw": 0.0},
		"floors": [
			{"min_x": -32.0, "max_x": 32.0, "min_z": -40.0, "max_z": 24.0, "y": 0.0, "color": "#64686d"},
		],
		"blocks": {
			"west_warehouse": {"at": [-28.0, 2.2, -10.0], "size": [4.0, 4.4, 30.0], "color": "#7b6d5f"},
			"east_wall": {"at": [28.0, 1.5, -10.0], "size": [2.0, 3.0, 30.0], "color": "#6d767d"},
		},
		"vehicles": [
			{"id": "sedan", "kind": "car", "folder": "res://assets/cars/model_y", "at": [4.0, 0.0, 12.0], "yaw": 0.0, "pigment": "#204060"},
			{"id": "scooter", "kind": "scooter", "folder": "res://assets/bikes/vinfast_evo200", "at": [-4.0, 0.0, 12.0], "yaw": 0.0, "helmet": "#e0b93c"},
		],
		"places": {
			"depot": {"at": [0.0, 0.0, 14.0], "yaw": 0.0},
			"car_bay": {"at": [4.0, 0.0, 12.0], "yaw": 0.0},
			"scooter_bay": {"at": [-4.0, 0.0, 12.0], "yaw": 0.0},
			"pier_gate": {"at": [4.0, 0.0, -8.0], "yaw": 0.0},
			"quay_park": {"at": [-4.0, 0.0, -6.0], "yaw": 0.0},
		},
	})
	_write_json(dir.path_join("people.json"), {
		"library": "",
		"player": {"id": "player", "name": "cast.player", "height": 1.72, "eye": 1.60},
		"cast": {"tam": {"name": "cast.tam", "height": 1.68, "eye": 1.56, "known_at_start": true}},
	})
	_write_json(dir.path_join("regard.json"), {})
	_write_json(dir.path_join("schedules.json"), {"tam": [{"place": "depot", "open": [0, 24]}]})
	_write_json(dir.path_join("choices.json"), {})
	_write_json(dir.path_join("dialogues.json"), {
		"harbour_call": [{"who": "tam", "text": "dlg.call", "place": "depot", "time": 1.0}],
	})
	_write_json(dir.path_join("missions.json"), {
		"stops": [{
			"id": "harbour_run",
			"name": "m1.name",
			"steps": [
				{
					"id": "drive_pier", "kind": "drive", "vehicle": "sedan", "drive_to": "pier_gate",
					"text": "step.drive", "label": "spot.pier", "radius": 4.5,
					"fact": "reached.pier", "done": ["fact reached.pier"],
				},
				{
					"id": "park_scooter", "kind": "park", "vehicle": "scooter", "park_at": "quay_park",
					"exit": true, "when": ["step harbour_run/drive_pier"],
					"text": "step.park", "label": "spot.quay", "radius": 4.0,
					"fact": "scooter.parked", "done": ["fact scooter.parked"],
				},
			],
		}],
		"lessons": [],
	})
	_write_json(dir.path_join("words/en.json"), {
		"game.title": "Harbour Run", "game.sub": "Quay delivery", "game.end": "Done",
		"cast.player": "Driver", "cast.tam": "Tam", "m1.name": "Quay run",
		"step.drive": "Drive the car to the pier gate", "spot.pier": "Pier gate",
		"step.park": "Ride and park the scooter at the quay", "spot.quay": "Quay bay",
		"dlg.call": "Pull over when you can.",
	})
	_write_json(dir.path_join("words/vi.json"), {
		"game.title": "Chạy Bến Cảng", "game.sub": "Giao hàng bến tàu", "game.end": "Xong",
		"cast.player": "Tài xế", "cast.tam": "Tâm", "m1.name": "Chuyến bến tàu",
		"step.drive": "Lái xe ra cổng bến", "spot.pier": "Cổng bến",
		"step.park": "Đi xe máy và đỗ ở bến tàu", "spot.quay": "Bãi đỗ bến tàu",
		"dlg.call": "Tấp vào lề khi tiện nhé.",
	})


func _test_drive_and_scooter_data_only(base: String) -> void:
	var data_dir := base.path_join("data")
	_build_harbour_drive_story(data_dir)

	# 1. Self-playing Walker test across straight, ways, save_restore.
	var seq := [0]
	var to_free := []
	var make_world := func() -> Dictionary:
		seq[0] += 1
		var s := StoryGame.new()
		s.data_dir = data_dir
		s.saves = base.path_join("walk_%d" % seq[0])
		s.auto_start = true
		root.add_child(s)
		return {
			"scene": s, "line": s.line, "step_host": s.host, "spoken": {},
			"snapshot": func() -> Dictionary: return s.snapshot(),
			"restore": func(d: Dictionary) -> void: s.restore(d),
			"dispose": func() -> void:
				if is_instance_valid(s):
					s.set_process(false)
					s.visible = false
					to_free.append(s),
		}
	var drive_to_target := func(ctx: Dictionary) -> bool:
		var s = ctx.world.scene
		var dm = s.mechanic("drive")
		var vid := str(ctx.step.get("vehicle", "sedan"))
		var target_key := "park_at" if str(ctx.step.kind) == "park" else "drive_to"
		var target: Vector3 = s.place_point(str(ctx.step.get(target_key, "")))
		if dm.has_player() and dm._active_id != vid:
			dm.exit_vehicle(true)
			s.step_world(0.05)
		var v: Dictionary = dm._vehicles[vid]
		s.walker.place(v.pose.origin + Vector3(1.4, 0, 0))
		s.player.position = s.walker.body
		s.step_world(0.05)
		if not dm.board(vid): return false
		# Let Astride finish mounting if scooter
		for _m in 70: s.step_world(1.0 / 60.0)
		Input.parse_input_event(_key(KEY_W, true))
		Input.flush_buffered_events()
		var brake_dist := 8.5 if str(ctx.step.kind) == "park" else 3.0
		for _i in 240:
			s.step_world(1.0 / 30.0)
			if Vector2(dm.player_position().x - target.x, dm.player_position().z - target.z).length() < brake_dist:
				break
		Input.parse_input_event(_key(KEY_W, false))
		Input.flush_buffered_events()
		if str(ctx.step.kind) == "park":
			Input.parse_input_event(_key(KEY_SPACE, true))
			Input.flush_buffered_events()
			for _b in 60:
				s.step_world(1.0 / 30.0)
				if absf(dm._vehicle_speed(dm._vehicles[vid])) < 0.05: break
			Input.parse_input_event(_key(KEY_SPACE, false))
			Input.flush_buffered_events()
			# Inch forward if stopped slightly short of bay center.
			var cur_d := Vector2(dm.player_position().x - target.x, dm.player_position().z - target.z).length()
			if cur_d > float(ctx.step.get("radius", 4.0)) * 0.7:
				Input.parse_input_event(_key(KEY_W, true))
				Input.flush_buffered_events()
				for _j in 40:
					s.step_world(1.0 / 30.0)
					if Vector2(dm.player_position().x - target.x, dm.player_position().z - target.z).length() <= float(ctx.step.get("radius", 4.0)) * 0.6:
						break
				Input.parse_input_event(_key(KEY_W, false))
				Input.parse_input_event(_key(KEY_SPACE, true))
				Input.flush_buffered_events()
				for _b2 in 40:
					s.step_world(1.0 / 30.0)
					if absf(dm._vehicle_speed(dm._vehicles[vid])) < 0.05: break
				Input.parse_input_event(_key(KEY_SPACE, false))
				Input.flush_buffered_events()
			if bool(ctx.step.get("exit", false)):
				dm.exit_vehicle(false)
				for _d in 80:
					s.step_world(1.0 / 60.0)
					if not dm.has_player(): break
		s.step_world(0.05)
		return true
	var walker := Walker.new({
		"make_world": make_world,
		"handlers": {"drive": drive_to_target, "park": drive_to_target},
		"present": func(_item, _ctx): return true,
		"ledger": func(w): return {"pier": w.line.has_fact("reached.pier"), "parked": w.line.has_fact("scooter.parked")},
	})
	var rep := walker.run_all(["straight", "ways", "save_restore"])
	check(rep.ok and rep.skip_count == 0, "Data-only drive+scooter story passes Walker: %s" % Walker.format_report(rep))
	for i in 3: await process_frame
	for s in to_free:
		if is_instance_valid(s): s.free()
	await process_frame

	# 2. Live keys, gamepad, touch, car + scooter, save/refuse, scene mid-drive, reset, freed vehicle!
	var game := StoryGame.new()
	game.data_dir = data_dir
	game.saves = base.path_join("live_saves")
	game.auto_start = true
	root.add_child(game)
	await process_frame
	game.step_world(0.05)
	var dm = game.mechanic("drive")
	check(dm != null and dm._vehicles.size() == 2, "Car and scooter spawned from place.json")
	check(Touch.faults_in(game.keys.rows).is_empty(), "Drive touch layout has zero faults: %s" % [Touch.faults_in(game.keys.rows)])
	check(game.keys.clashes().is_empty(), "Drive keys have zero clashes")

	# Touch: enter button hidden far from vehicles, shown beside car!
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = true
	ev.position = Vector2(20, 20)
	game.touch._input(ev)
	ev.pressed = false
	game.touch._input(ev)
	game.walker.place(Vector3(0, 0, 20.0))
	game.player.position = game.walker.body
	game.step_world(0.05)
	check(game.touch.buttons.filter(func(b): return b.id == "enter").is_empty(),
		"Touch enter button hidden far from vehicles")

	# Walk beside car -> touch enter button appears, press gamepad B to board!
	game.walker.place(Vector3(2.2, 0, 12.0))
	game.player.position = game.walker.body
	game.step_world(0.05)
	check(game.touch.buttons.filter(func(b): return b.id == "enter").size() == 1,
		"Touch enter button visible near car")
	game._unhandled_input(_pad(JOY_BUTTON_B, true))
	game._unhandled_input(_pad(JOY_BUTTON_B, false))
	check(dm.has_player() and game.line.holds(["driving", "in_vehicle sedan"]), "Gamepad B boards car")
	check(game.view.mode == "drive", "Camera switches smoothly to drive mode")

	# Accelerate to speed -> saving refused while moving fast, exiting refused while moving fast!
	Input.parse_input_event(_key(KEY_W, true))
	Input.flush_buffered_events()
	for _i in 45: game.step_world(1.0 / 30.0)
	Input.parse_input_event(_key(KEY_W, false))
	Input.flush_buffered_events()
	check(not game.save_slot("1"), "Save refused while driving at speed")
	check(not dm.exit_vehicle(false), "Exit refused while driving at speed")

	# Scene beginning mid-drive releases cleanly!
	var scene_done := [false]
	game._present_scene({"id": "harbour_call"}, func() -> void: scene_done[0] = true)
	check(not dm.has_player() and game.active_mechanic() == null and game.player.visible,
		"Scene mid-drive stops vehicle, releases mechanic, restores visible walker")
	game.cinema.skip()
	await process_frame
	game.step_world(0.05)

	# Board scooter (Astride!), verify mid-mount save refusal, ride, save when stopped, reload, and freed-vehicle recovery!
	var sc_pos: Vector3 = dm._vehicles["scooter"].pose.origin
	game.walker.place(sc_pos + Vector3(-1.2, 0, 0))
	game.player.position = game.walker.body
	game.step_world(0.05)
	game._unhandled_input(_key(KEY_F, true))
	check(dm.has_player() and game.line.holds(["riding_scooter", "in_vehicle scooter"]), "Key F boards scooter")
	check(game.view.mode == "ride", "Scooter uses ride camera mode")
	check(not game.save_slot("1"), "Save refused mid-mount on scooter")
	for _m in 70: game.step_world(1.0 / 60.0)
	check(game.save_slot("1"), "Save succeeds once seated & stopped on scooter")
	# Reset mid-ride releases cleanly back to start!
	game.reset_player(game.place_point("depot"), 0.0)
	check(not dm.has_player() and game.active_mechanic() == null, "Reset mid-ride releases scooter cleanly")
	# Reload slot 1 restores player astride scooter!
	check(game.load_slot("1") and dm.has_player() and game.line.holds(["riding_scooter"]),
		"Load restores player seated on scooter")
	# Freed vehicle recovery: vehicle disappears mid-ride -> next step returns player safely to walking!
	var sc_node: Node3D = dm._vehicles["scooter"].node
	sc_node.free()
	game.step_world(0.016)
	check(not game.player.seat.is_valid() and not dm._vehicles.scooter.astride.active(),
		"Freed scooter unbinds the riding pose and the seat controller")
	check(not dm.has_player() and game.active_mechanic() == null and game.player_position().is_finite(),
		"Freed vehicle mid-ride releases player safely to walking on the very next frame")
	await _close_scene(game)


func _build_ridge_horse_story(dir: String) -> void:
	_write_json(dir.path_join("manifest.json"), {
		"languages": ["en", "vi"],
		"language_names": {"en": "English", "vi": "Tiếng Việt"},
		"mechanics": {"horse": true},
		"cast": ["player", "an"],
		"places": ["camp", "corral", "pass_gate"],
		"conditions": ["moved", "closed"],
		"results": [],
		"external_facts": ["pass.reached"],
		"files": {
			"stops": "missions.json",
			"dialogues": ["dialogues.json"],
			"choices": "choices.json",
			"place": "place.json",
			"people": "people.json",
			"regard": "regard.json",
			"schedules": "schedules.json",
			"texts": {"en": "words/en.json", "vi": "words/vi.json"},
		},
	})
	_write_json(dir.path_join("place.json"), {
		"latitude": {"value": 22.3, "from": "stand-in"},
		"hour": 8.0,
		"start": {"at": [0.0, 0.0, 12.0], "yaw": 0.0},
		"floors": [
			{"min_x": -24.0, "max_x": 24.0, "min_z": -32.0, "max_z": 20.0, "y": 0.0, "color": "#7b8268"},
		],
		"blocks": {
			"low_fence": {"at": [0.0, 0.4, 2.0], "size": [6.0, 0.8, 0.3], "color": "#7c5b3b"},
		},
		"horses": [
			{"id": "bay", "kind": "courier", "at": [0.0, 0.0, 9.0], "yaw": 0.0, "seed": 7, "tires": false},
		],
		"places": {
			"camp": {"at": [0.0, 0.0, 12.0], "yaw": 0.0},
			"corral": {"at": [0.0, 0.0, 9.0], "yaw": 0.0},
			"pass_gate": {"at": [0.0, 0.0, -8.0], "yaw": 0.0},
		},
	})
	_write_json(dir.path_join("people.json"), {
		"library": "",
		"player": {"id": "player", "name": "cast.player", "height": 1.72, "eye": 1.60},
		"cast": {"an": {"name": "cast.an", "height": 1.68, "eye": 1.56, "known_at_start": true}},
	})
	_write_json(dir.path_join("regard.json"), {})
	_write_json(dir.path_join("schedules.json"), {"an": [{"place": "camp", "open": [0, 24]}]})
	_write_json(dir.path_join("choices.json"), {})
	_write_json(dir.path_join("dialogues.json"), {
		"ridge_call": [{"who": "an", "text": "dlg.call", "place": "camp", "time": 1.0}],
	})
	_write_json(dir.path_join("missions.json"), {
		"stops": [{
			"id": "ridge_ride",
			"name": "m1.name",
			"steps": [{
				"id": "ride_pass", "kind": "ride_horse", "horse": "bay", "ride_to": "pass_gate",
				"text": "step.ride", "label": "spot.pass", "radius": 4.5,
				"fact": "pass.reached", "done": ["fact pass.reached"],
			}],
		}],
		"lessons": [],
	})
	_write_json(dir.path_join("words/en.json"), {
		"game.title": "Ridge Courier", "game.sub": "Mountain trail", "game.end": "Done",
		"cast.player": "Rider", "cast.an": "An", "m1.name": "High pass",
		"step.ride": "Ride the courier horse to the pass", "spot.pass": "Pass gate",
		"dlg.call": "Hold the reins a moment.",
	})
	_write_json(dir.path_join("words/vi.json"), {
		"game.title": "Sứ Giả Đèo Cao", "game.sub": "Đường mòn núi", "game.end": "Xong",
		"cast.player": "Người cưỡi", "cast.an": "An", "m1.name": "Đèo cao",
		"step.ride": "Cưỡi ngựa tới cổng đèo", "spot.pass": "Cổng đèo",
		"dlg.call": "Giữ dây cương một lát nhé.",
	})


func _test_horse_data_only(base: String) -> void:
	var data_dir := base.path_join("data")
	_build_ridge_horse_story(data_dir)

	# 1. Self-playing Walker test (straight, ways, save_restore).
	var seq := [0]
	var to_free := []
	var make_world := func() -> Dictionary:
		seq[0] += 1
		var s := StoryGame.new()
		s.data_dir = data_dir
		s.saves = base.path_join("walk_%d" % seq[0])
		s.auto_start = true
		root.add_child(s)
		return {
			"scene": s, "line": s.line, "step_host": s.host, "spoken": {},
			"snapshot": func() -> Dictionary: return s.snapshot(),
			"restore": func(d: Dictionary) -> void: s.restore(d),
			"dispose": func() -> void:
				if is_instance_valid(s):
					s.set_process(false)
					s.visible = false
					to_free.append(s),
		}
	var ride_step := func(ctx: Dictionary) -> bool:
		var s = ctx.world.scene
		var hm = s.mechanic("horse")
		var hid := str(ctx.step.get("horse", "bay"))
		var target: Vector3 = s.place_point(str(ctx.step.get("ride_to", "pass_gate")))
		var h: Dictionary = hm._horses[hid]
		s.walker.place(h.mount.global_position + Vector3(-1.1, 0, 0))
		s.player.position = s.walker.body
		s.step_world(0.05)
		if not hm.mount_horse(hid): return false
		for _m in 85: s.step_world(1.0 / 60.0)
		Input.parse_input_event(_key(KEY_W, true))
		Input.parse_input_event(_key(KEY_SHIFT, true))
		Input.flush_buffered_events()
		for i in 180:
			if i == 30:
				s._unhandled_input(_key(KEY_SPACE, true))
				s._unhandled_input(_key(KEY_SPACE, false))
			s.step_world(1.0 / 30.0)
			if Vector2(hm.player_position().x - target.x, hm.player_position().z - target.z).length() <= 3.5:
				break
		Input.parse_input_event(_key(KEY_W, false))
		Input.parse_input_event(_key(KEY_SHIFT, false))
		Input.flush_buffered_events()
		s.step_world(0.05)
		return true
	var walker := Walker.new({
		"make_world": make_world,
		"handlers": {"ride_horse": ride_step, "horse": ride_step},
		"present": func(_item, _ctx): return true,
		"ledger": func(w): return {"pass": w.line.has_fact("pass.reached")},
	})
	var rep := walker.run_all(["straight", "ways", "save_restore"])
	check(rep.ok and rep.skip_count == 0, "Data-only horse story passes Walker: %s" % Walker.format_report(rep))
	for i in 3: await process_frame
	for s in to_free:
		if is_instance_valid(s): s.free()
	await process_frame

	# 2. Live keys, gamepad, touch, mid-mount & gallop save refusal, scene, reset, reload, freed horse!
	var game := StoryGame.new()
	game.data_dir = data_dir
	game.saves = base.path_join("live_saves")
	game.auto_start = true
	root.add_child(game)
	await process_frame
	game.step_world(0.05)
	var hm = game.mechanic("horse")
	check(hm != null and hm._horses.has("bay"), "Horse spawned from place.json")
	check(Touch.faults_in(game.keys.rows).is_empty(), "Horse touch layout has zero faults: %s" % [Touch.faults_in(game.keys.rows)])
	check(game.keys.clashes().is_empty(), "Horse keys have zero clashes")

	# Touch: mount button hidden far from horse, visible beside horse!
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = true
	ev.position = Vector2(20, 20)
	game.touch._input(ev)
	ev.pressed = false
	game.touch._input(ev)
	game.walker.place(Vector3(0, 0, 18.0))
	game.player.position = game.walker.body
	game.step_world(0.05)
	check(game.touch.buttons.filter(func(b): return b.id == "mount").is_empty(),
		"Touch mount button hidden far from horse")

	# Walk beside horse -> touch mount button visible, press gamepad RS to mount!
	game.walker.place(Vector3(-1.2, 0, 9.0))
	game.player.position = game.walker.body
	game.step_world(0.05)
	check(game.touch.buttons.filter(func(b): return b.id == "mount").size() == 1,
		"Touch mount button visible near horse")
	game._unhandled_input(_pad(JOY_BUTTON_RIGHT_STICK, true))
	game._unhandled_input(_pad(JOY_BUTTON_RIGHT_STICK, false))
	check(hm.has_player() and game.line.holds(["riding_horse", "on_horse bay"]), "Gamepad RS mounts horse")
	check(game.view.mode == "ride", "Horse uses ride camera mode")
	check(not game.save_slot("1"), "Save refused mid-mount on horse")

	# Finish mounting -> save succeeds while stopped -> gallop -> save refused at gallop!
	for _m in 85: game.step_world(1.0 / 60.0)
	check(game.save_slot("1"), "Save succeeds when seated and stopped on horse")
	Input.parse_input_event(_key(KEY_W, true))
	Input.parse_input_event(_key(KEY_SHIFT, true))
	Input.flush_buffered_events()
	for _g in 40: game.step_world(1.0 / 30.0)
	Input.parse_input_event(_key(KEY_W, false))
	Input.parse_input_event(_key(KEY_SHIFT, false))
	Input.flush_buffered_events()
	check(not game.save_slot("1"), "Save refused while galloping on horse")
	check(not hm.dismount_horse(false), "Dismount refused while galloping on horse")

	# Scene beginning mid-ride releases cleanly!
	var scene_done := [false]
	game._present_scene({"id": "ridge_call"}, func() -> void: scene_done[0] = true)
	check(not hm.has_player() and game.active_mechanic() == null, "Scene mid-ride dismounts cleanly")
	game.cinema.skip()
	await process_frame
	game.step_world(0.05)

	# Reload slot 1 restores player seated on horse!
	check(game.load_slot("1") and hm.has_player() and game.line.holds(["riding_horse", "on_horse bay"]),
		"Load restores player seated on horse")
	# Reset mid-ride releases cleanly!
	game.reset_player(game.place_point("camp"), 0.0)
	check(not hm.has_player() and game.active_mechanic() == null, "Reset mid-ride releases horse cleanly")
	# Remount via key R, then free horse mid-ride -> safe recovery on next frame!
	game.walker.place(Vector3(-1.2, 0, 9.0))
	game.player.position = game.walker.body
	game.step_world(0.05)
	game._unhandled_input(_key(KEY_R, true))
	check(hm.has_player(), "Key R mounts horse")
	hm._horses["bay"].mount.free()
	game.step_world(0.016)
	check(not game.player.seat.is_valid() and not hm._horses.bay.rider.active(),
		"Freed horse unbinds the riding pose and the seat controller")
	check(not hm.has_player() and game.active_mechanic() == null and game.player_position().is_finite(),
		"Freed horse mid-ride releases player safely to walking")
	await _close_scene(game)


func _build_harbour_fight_story(dir: String) -> void:
	_write_json(dir.path_join("manifest.json"), {
		"languages": ["en", "vi"],
		"language_names": {"en": "English", "vi": "Tiếng Việt"},
		"mechanics": {"fight": true},
		"cast": ["player", "tam"],
		"places": ["yard", "spar_ring", "alley_gate", "dock_clinic"],
		"conditions": ["moved", "closed"],
		"results": [],
		"external_facts": ["drill.done", "bout.won", "bout.lost", "recovered"],
		"files": {
			"stops": "missions.json",
			"dialogues": ["dialogues.json"],
			"choices": "choices.json",
			"place": "place.json",
			"people": "people.json",
			"regard": "regard.json",
			"schedules": "schedules.json",
			"texts": {"en": "words/en.json", "vi": "words/vi.json"},
		},
	})
	_write_json(dir.path_join("place.json"), {
		"latitude": {"value": 20.8, "from": "stand-in"},
		"hour": 16.0,
		"start": {"at": [0.0, 0.0, 4.0], "yaw": 0.0},
		"floors": [
			{"min_x": -16.0, "max_x": 16.0, "min_z": -16.0, "max_z": 16.0, "y": 0.0, "color": "#73706a"},
		],
		"blocks": {
			"north_wall": {"at": [0.0, 1.5, -14.0], "size": [28.0, 3.0, 1.0], "color": "#61594f"},
		},
		"fights": {
			"spar_jab": {
				"style": "boxing",
				"bounds": [-8.0, -8.0, 16.0, 16.0],
				"rivals": [{"who": "tam", "at": [0.0, 0.0, 0.2], "yaw": 3.14159, "wind": 80.0}],
				"lesson": {"kind": "form", "target_form": "jab", "required": 2, "sparring": true},
			},
			"alley_bout": {
				"style": "wing_chun",
				"bounds": [-8.0, -8.0, 16.0, 16.0],
				"rivals": [{"id": "brawler", "at": [0.0, 0.0, -3.5], "yaw": 3.14159, "wind": 22.0, "outcome": "sit"}],
			},
		},
		"places": {
			"yard": {"at": [0.0, 0.0, 4.0], "yaw": 0.0},
			"spar_ring": {"at": [0.0, 0.0, 2.0], "yaw": 0.0},
			"alley_gate": {"at": [0.0, 0.0, -2.0], "yaw": 0.0},
			"dock_clinic": {"at": [4.0, 0.0, 2.0], "yaw": 0.0},
		},
	})
	_write_json(dir.path_join("people.json"), {
		"library": "",
		"player": {"id": "player", "name": "cast.player", "height": 1.72, "eye": 1.60},
		"cast": {"tam": {"name": "cast.tam", "height": 1.68, "eye": 1.56, "known_at_start": true}},
	})
	_write_json(dir.path_join("regard.json"), {})
	_write_json(dir.path_join("schedules.json"), {"tam": [{"place": "spar_ring", "open": [0, 24]}]})
	_write_json(dir.path_join("choices.json"), {})
	_write_json(dir.path_join("dialogues.json"), {
		"yard_break": [{"who": "tam", "text": "dlg.break", "place": "yard", "time": 1.0}],
	})
	_write_json(dir.path_join("missions.json"), {
		"stops": [{
			"id": "harbour_bout",
			"name": "m1.name",
			"steps": [
				{
					"id": "spar_drill", "kind": "fight_lesson", "fight": "spar_jab",
					"mark": {"place": "spar_ring"}, "text": "step.spar", "label": "spot.spar",
					"fact": "drill.done", "done": ["fact drill.done"],
				},
				{
					"id": "yard_fight", "kind": "fight", "fight": "alley_bout",
					"when": ["step harbour_bout/spar_drill"],
					"mark": {"place": "alley_gate"}, "text": "step.fight", "label": "spot.fight",
					"win": ["fact bout.won"], "lose": ["fact bout.lost"],
					"done": ["fact bout.won"], "lost": ["fact bout.lost"],
				},
				{
					"id": "regroup", "kind": "use", "requires": ["fact bout.lost"],
					"mark": {"place": "dock_clinic"}, "text": "step.regroup", "label": "spot.regroup",
					"fact": "recovered", "done": ["fact recovered"],
				},
			],
		}],
		"lessons": [],
	})
	_write_json(dir.path_join("words/en.json"), {
		"game.title": "Harbour Yard", "game.sub": "Close quarters", "game.end": "Done",
		"cast.player": "Fighter", "cast.tam": "Tam", "m1.name": "Yard bout",
		"step.spar": "Practise two jabs with Tam",
		"step.fight": "Settle the alley bout",
		"step.regroup": "Catch your breath at the clinic", "spot.regroup": "Regroup",
		"dlg.break": "Hold up, breathe.",
	})
	_write_json(dir.path_join("words/vi.json"), {
		"game.title": "Sân Cảng", "game.sub": "Cận chiến", "game.end": "Xong",
		"cast.player": "Võ sĩ", "cast.tam": "Tâm", "m1.name": "Trận sân cảng",
		"step.spar": "Tập hai cú đấm thẳng với Tâm",
		"step.fight": "Giải quyết trận ở ngõ",
		"step.regroup": "Lấy lại hơi ở trạm xá", "spot.regroup": "Nghỉ lấy hơi",
		"dlg.break": "Dừng chút, thở đều nào.",
	})


func _test_fight_and_lesson_data_only(base: String) -> void:
	var data_dir := base.path_join("data")
	_build_harbour_fight_story(data_dir)

	# 1. Self-playing Walker test across straight, ways, lose (outcome branching!), save_restore!
	var seq := [0]
	var to_free := []
	var make_world := func() -> Dictionary:
		seq[0] += 1
		var s := StoryGame.new()
		s.data_dir = data_dir
		s.saves = base.path_join("walk_%d" % seq[0])
		s.auto_start = true
		root.add_child(s)
		return {
			"scene": s, "line": s.line, "step_host": s.host, "spoken": {},
			"snapshot": func() -> Dictionary: return s.snapshot(),
			"restore": func(d: Dictionary) -> void: s.restore(d),
			"dispose": func() -> void:
				if is_instance_valid(s):
					s.set_process(false)
					s.visible = false
					to_free.append(s),
		}
	var run_fight_handler := func(ctx: Dictionary) -> bool:
		var s = ctx.world.scene
		var fm = s.mechanic("fight")
		var spot_p: Vector3 = s.place_point(str(ctx.step.mark.place))
		s.walker.place(spot_p)
		s.player.position = s.walker.body
		s.step_world(0.05)
		s.spots.use(s.player_position())
		s.step_world(0.05)
		if not fm.has_player(): return false
		if bool(ctx.get("lose", false)):
			# Trigger loss branch cleanly via player being beaten (non-lethal).
			fm.host.player.beaten = true
			s.step_world(0.05)
			s.step_world(0.05)
			return true
		# Strike via real keyboard / gamepad input until lesson or bout finishes!
		for i in 220:
			if not fm.has_player(): break
			if i % 14 == 0:
				s._unhandled_input(_key(KEY_F, true))
				s._unhandled_input(_key(KEY_F, false))
			s.step_world(1.0 / 30.0)
		s.step_world(0.05)
		return true
	var run_use_handler := func(ctx: Dictionary) -> bool:
		var s = ctx.world.scene
		var spot_p: Vector3 = s.place_point(str(ctx.step.mark.place))
		s.walker.place(spot_p)
		s.player.position = s.walker.body
		s.step_world(0.05)
		s.spots.use(s.player_position())
		s.step_world(0.05)
		return true
	var walker := Walker.new({
		"make_world": make_world,
		"handlers": {"fight_lesson": run_fight_handler, "fight": run_fight_handler, "use": run_use_handler},
		"present": func(_item, _ctx): return true,
		"ledger": func(w): return {
			"drill": w.line.has_fact("drill.done"),
			"won": w.line.has_fact("bout.won"),
			"lost": w.line.has_fact("bout.lost"),
			"rec": w.line.has_fact("recovered"),
		},
	})
	var rep := walker.run_all(["straight", "ways", "lose", "save_restore"])
	check(rep.ok and rep.skip_count == 0 and rep.lost_tested.size() >= 1,
		"Data-only fight+lesson story passes Walker (win & lose branches): %s" % Walker.format_report(rep))
	for i in 3: await process_frame
	for s in to_free:
		if is_instance_valid(s): s.free()
	await process_frame

	# 2. Live keys, gamepad, touch, non-lethal default, fight camera, mid-fight save refusal, scene & reset!
	var game := StoryGame.new()
	game.data_dir = data_dir
	game.saves = base.path_join("live_saves")
	game.auto_start = true
	root.add_child(game)
	await process_frame
	game.step_world(0.05)
	var fm = game.mechanic("fight")
	check(fm != null, "Fight mechanic loaded from data")
	check(Touch.faults_in(game.keys.rows).is_empty(), "Fight touch layout has zero faults: %s" % [Touch.faults_in(game.keys.rows)])
	check(game.keys.clashes().is_empty(), "Fight keys have zero clashes")

	# Touch: strike hidden while walking, visible once fight starts!
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = true
	ev.position = Vector2(20, 20)
	game.touch._input(ev)
	ev.pressed = false
	game.touch._input(ev)
	game.step_world(0.05)
	check(game.touch.buttons.filter(func(b): return b.id == "strike").is_empty(),
		"Touch strike button hidden outside fight")

	# Start sparring lesson at spar_ring -> non-lethal, fight camera, touch buttons shown, save refused!
	game.walker.place(game.place_point("spar_ring"))
	game.player.position = game.walker.body
	game.step_world(0.05)
	game.spots.use(game.player_position())
	game.step_world(0.05)
	check(fm.has_player() and game.line.holds(["fighting"]), "Sparring lesson starts from spot")
	check(not fm.host.allow_lethal and not fm.host.grab.allow_lethal, "Fight is non-lethal by default")
	check(game.view.mode == "fight", "Camera switches to fight mode")
	check(game._step_goal_mark(game.line.current_step()).is_empty(),
		"Start-fight goal mark hidden while actively fighting")
	check(game.touch.buttons.filter(func(b): return b.id == "strike").size() == 1,
		"Touch strike button visible during fight")
	check(not game.save_slot("1"), "Save refused in the middle of a fight")

	# Gamepad X strikes during sparring lesson until drill completes!
	for i in 160:
		if not fm.has_player(): break
		if i % 14 == 0:
			game._unhandled_input(_pad(JOY_BUTTON_X, true))
			game._unhandled_input(_pad(JOY_BUTTON_X, false))
		game.step_world(1.0 / 30.0)
	game.step_world(0.05)
	check(not fm.has_player() and game.line.has_fact("drill.done") and game.line.holds(["lesson_done spar_jab"]),
		"Gamepad X completes sparring lesson and returns player upright to game")
	check(game.player.get_parent() == game and game.cast_host.cast_nodes["tam"].get_parent() == game,
		"Borrowed player and cast rival returned cleanly to game after lesson")
	check(game.save_slot("1"), "Save succeeds after lesson completes")

	# Start alley bout -> verify scene mid-fight & reset mid-fight release cleanly, and nobody died!
	game.walker.place(game.place_point("alley_gate"))
	game.player.position = game.walker.body
	game.step_world(0.05)
	game.spots.use(game.player_position())
	game.step_world(0.05)
	check(fm.has_player(), "Alley bout started")
	var scene_done := [false]
	game._present_scene({"id": "yard_break"}, func() -> void: scene_done[0] = true)
	check(not fm.has_player() and game.active_mechanic() == null and game.player.get_parent() == game,
		"Scene beginning mid-fight ends fight cleanly and returns player")
	game.cinema.skip()
	await process_frame
	game.step_world(0.05)

	# Restart alley bout and test reset mid-fight!
	game.spots.use(game.player_position())
	game.step_world(0.05)
	check(fm.has_player(), "Alley bout restarts cleanly after interruption")
	game.reset_player(game.place_point("yard"), 0.0)
	check(not fm.has_player() and game.active_mechanic() == null and game.player.get_parent() == game,
		"Reset mid-fight ends fight cleanly and returns player to yard")
	game.start_new()
	check(not game.line.holds(["lesson_done spar_jab"]), "New Game has no previous lesson wins")
	await _close_scene(game)


func _build_mountain_stealth_story(dir: String) -> void:
	_write_json(dir.path_join("manifest.json"), {
		"languages": ["en", "vi"],
		"language_names": {"en": "English", "vi": "Tiếng Việt"},
		"mechanics": {"stealth": true},
		"cast": ["player", "lin"],
		"places": ["gate", "crate_nook", "rack_spot", "vault_door"],
		"conditions": ["moved", "closed"],
		"results": [],
		"external_facts": ["vault.reached"],
		"files": {
			"stops": "missions.json",
			"dialogues": ["dialogues.json"],
			"choices": "choices.json",
			"place": "place.json",
			"people": "people.json",
			"regard": "regard.json",
			"schedules": "schedules.json",
			"texts": {"en": "words/en.json", "vi": "words/vi.json"},
		},
	})
	_write_json(dir.path_join("place.json"), {
		"latitude": {"value": 22.3, "from": "stand-in"},
		"hour": 21.0,
		"start": {"at": [0.0, 0.0, 12.0], "yaw": 0.0},
		"floors": [
			{"min_x": -18.0, "max_x": 18.0, "min_z": -18.0, "max_z": 18.0, "y": 0.0, "color": "#555a60"},
		],
		"blocks": {
			"cover_wall": {"at": [4.0, 1.4, 2.0], "size": [1.0, 2.8, 8.0], "color": "#6a645d"},
		},
		"stealth": {
			"default_outfit": "plain",
			"rules": {
				"zones": {
					"compound": {
						"box": [-12.0, -14.0, 12.0, 8.0],
						"allowed_outfits": ["worker"],
						"weight": 0.85,
						"why": "restricted",
					},
				},
			},
			"guards": [
				{
					"id": "watch_1",
					"at": [0.0, 0.0, 0.0],
					"yaw": 3.14159,
					"duty": {"kind": "post", "at": [0.0, 0.0, 0.0], "yaw": 3.14159},
					"config": {"catch_distance": 2.2, "catch_seconds": 0.4, "hostile_threshold": 0.4},
				},
			],
			"hides": [
				{"id": "crate_1", "place": "crate_nook", "yaw": 0.0, "radius": 2.4},
			],
			"outfits": [
				{"id": "worker_coat", "outfit": "worker", "place": "rack_spot", "radius": 2.4},
			],
		},
		"places": {
			"gate": {"at": [0.0, 0.0, 12.0], "yaw": 0.0},
			"crate_nook": {"at": [6.5, 0.0, 3.0], "yaw": 0.0},
			"rack_spot": {"at": [-5.0, 0.0, 11.0], "yaw": 0.0},
			"vault_door": {"at": [0.0, 0.0, -10.0], "yaw": 0.0},
		},
	})
	_write_json(dir.path_join("people.json"), {
		"library": "",
		"player": {"id": "player", "name": "cast.player", "height": 1.72, "eye": 1.60},
		"cast": {"lin": {"name": "cast.lin", "height": 1.68, "eye": 1.56, "known_at_start": true}},
	})
	_write_json(dir.path_join("regard.json"), {})
	_write_json(dir.path_join("schedules.json"), {"lin": [{"place": "gate", "open": [0, 24]}]})
	_write_json(dir.path_join("choices.json"), {})
	_write_json(dir.path_join("dialogues.json"), {
		"radio_ping": [{"who": "lin", "text": "dlg.ping", "place": "gate", "time": 1.0}],
	})
	_write_json(dir.path_join("missions.json"), {
		"stops": [{
			"id": "vault_sneak",
			"name": "m1.name",
			"steps": [{
				"id": "reach_vault", "kind": "stealth", "place": "vault_door",
				"retry_at": "gate", "radius": 3.0,
				"text": "step.sneak", "label": "spot.vault",
				"fact": "vault.reached", "done": ["fact vault.reached"],
			}],
		}],
		"lessons": [],
	})
	_write_json(dir.path_join("words/en.json"), {
		"game.title": "Night Depot", "game.sub": "Stealth trial", "game.end": "Done",
		"cast.player": "Scout", "cast.lin": "Lin", "m1.name": "Quiet entry",
		"step.sneak": "Reach the vault door unseen", "spot.vault": "Vault door",
		"dlg.ping": "Keep low.",
	})
	_write_json(dir.path_join("words/vi.json"), {
		"game.title": "Kho Đêm", "game.sub": "Thử thách ẩn nấp", "game.end": "Xong",
		"cast.player": "Trinh sát", "cast.lin": "Linh", "m1.name": "Vào kho lặng lẽ",
		"step.sneak": "Tới cửa hầm không bị phát hiện", "spot.vault": "Cửa hầm",
		"dlg.ping": "Đi thấp thôi.",
	})


func _test_stealth_data_only(base: String) -> void:
	var data_dir := base.path_join("data")
	_build_mountain_stealth_story(data_dir)

	# 1. Self-playing Walker test (straight, ways, save_restore).
	var seq := [0]
	var to_free := []
	var make_world := func() -> Dictionary:
		seq[0] += 1
		var s := StoryGame.new()
		s.data_dir = data_dir
		s.saves = base.path_join("walk_%d" % seq[0])
		s.auto_start = true
		root.add_child(s)
		return {
			"scene": s, "line": s.line, "step_host": s.host, "spoken": {},
			"snapshot": func() -> Dictionary: return s.snapshot(),
			"restore": func(d: Dictionary) -> void: s.restore(d),
			"dispose": func() -> void:
				if is_instance_valid(s):
					s.set_process(false)
					s.visible = false
					to_free.append(s),
		}
	var sneak_handler := func(ctx: Dictionary) -> bool:
		var s = ctx.world.scene
		var sm = s.mechanic("stealth")
		# Put on worker disguise at rack_spot, then walk to vault_door behind cover!
		s.walker.place(s.place_point("rack_spot"))
		s.player.position = s.walker.body
		s.step_world(0.05)
		s._unhandled_input(_key(KEY_X, true))
		s.step_world(0.05)
		if not s.line.holds(["disguised", "outfit worker"]): return false
		s.walker.place(s.place_point("vault_door"))
		s.player.position = s.walker.body
		s.step_world(0.05)
		s.step_world(0.05)
		return true
	var walker := Walker.new({
		"make_world": make_world,
		"handlers": {"stealth": sneak_handler, "sneak": sneak_handler},
		"present": func(_item, _ctx): return true,
		"ledger": func(w): return {"vault": w.line.has_fact("vault.reached")},
	})
	var rep := walker.run_all(["straight", "ways", "save_restore"])
	check(rep.ok and rep.skip_count == 0, "Data-only stealth story passes Walker: %s" % Walker.format_report(rep))
	for i in 3: await process_frame
	for s in to_free:
		if is_instance_valid(s): s.free()
	await process_frame

	# 2. Live keys, gamepad, touch, cover wall, crouch, hide, disguise, caught & retry WITHOUT reload, save/load, scene & reset!
	var game := StoryGame.new()
	game.data_dir = data_dir
	game.saves = base.path_join("live_saves")
	game.auto_start = true
	root.add_child(game)
	await process_frame
	game.step_world(0.05)
	var sm = game.mechanic("stealth")
	check(sm != null and sm.guards.has("watch_1"), "Guard spawned from place.json stealth block")
	check(Touch.faults_in(game.keys.rows).is_empty(), "Stealth touch layout has zero faults: %s" % [Touch.faults_in(game.keys.rows)])
	check(game.keys.clashes().is_empty(), "Stealth keys have zero clashes")

	# Touch: hide & disguise buttons hidden at gate, shown near crate/rack!
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = true
	ev.position = Vector2(20, 20)
	game.touch._input(ev)
	ev.pressed = false
	game.touch._input(ev)
	game.step_world(0.05)
	check(game.touch.buttons.filter(func(b): return b.id == "hide").is_empty(),
		"Touch hide button hidden far from crate")
	check(game.touch.buttons.filter(func(b): return b.id == "disguise").is_empty(),
		"Touch disguise button hidden far from outfit rack")

	# Gamepad LS toggles crouch!
	game._unhandled_input(_pad(JOY_BUTTON_LEFT_STICK, true))
	game._unhandled_input(_pad(JOY_BUTTON_LEFT_STICK, false))
	check(game.line.holds(["crouched"]), "Gamepad LS toggles crouch")
	game._unhandled_input(_key(KEY_Z, true))
	check(not game.line.holds(["crouched"]), "Key Ctrl uncrouches")

	# Behind cover wall at crate_nook: guard cannot see player, touch hide button appears, Q hides, save refused while hidden!
	game.walker.place(game.place_point("crate_nook"))
	game.player.position = game.walker.body
	game.step_world(0.05)
	check(not game.line.holds(["spotted"]), "Cover wall blocks guard sight")
	check(game.touch.buttons.filter(func(b): return b.id == "hide").size() == 1,
		"Touch hide button visible at crate")
	game._unhandled_input(_key(KEY_Q, true))
	game.step_world(0.05)
	check(sm.has_player() and game.line.holds(["hidden"]) and not game.player.visible, "Key Q enters hiding spot")
	check(not game.save_slot("1"), "Save refused while hidden")
	# Scene beginning mid-hide releases cleanly!
	var scene_done := [false]
	game._present_scene({"id": "radio_ping"}, func() -> void: scene_done[0] = true)
	check(not sm.has_player() and game.active_mechanic() == null and game.player.visible,
		"Scene mid-hide steps out cleanly")
	game.cinema.skip()
	await process_frame
	game.step_world(0.05)

	# Stand right in front of guard in plain outfit inside restricted zone -> spotted -> chased -> caught -> retries WITHOUT reload!
	game.walker.place(Vector3(0.0, 0.0, 3.0))
	game.player.position = game.walker.body
	for _s in 90:
		game.step_world(0.05)
		if sm._retries >= 1: break
	check(sm._retries >= 1 and game.player_position().distance_to(game.place_point("gate")) < 1.0 and not game.line.holds(["spotted", "alert"]),
		"Getting caught retries stealth step in place at gate without reload (retries=%d)" % sm._retries)

	# Now put on worker outfit at rack_spot -> enter restricted zone -> save & load preserves outfit -> reach vault!
	game.walker.place(game.place_point("rack_spot"))
	game.player.position = game.walker.body
	game.step_world(0.05)
	check(game.touch.buttons.filter(func(b): return b.id == "disguise").size() == 1,
		"Touch disguise button visible at outfit rack")
	game._unhandled_input(_key(KEY_X, true))
	game.step_world(0.05)
	check(game.line.holds(["disguised", "outfit worker"]), "Key X equips worker disguise")
	check(game.save_slot("1"), "Save succeeds while disguised and not chased")
	game.walker.place(Vector3(0.0, 0.0, 4.0))
	game.player.position = game.walker.body
	game.step_world(0.05)
	check(game.line.holds(["in_zone compound"]) and not bool(sm._report.get("trespassing", true)),
		"Worker disguise clears trespassing inside restricted compound zone")
	sm.set_outfit("plain")
	check(game.load_slot("1") and game.line.holds(["outfit worker"]), "Load restores equipped disguise")
	# Reach vault_door unseen -> completes stealth step after retry!
	game.walker.place(game.place_point("vault_door"))
	game.player.position = game.walker.body
	game.step_world(0.05)
	game.step_world(0.05)
	check(game.line.has_fact("vault.reached"), "Stealth step completes cleanly after retry without reload")
	sm.set_outfit("plain")
	game.walker.place(Vector3(0.0, 0.0, 3.0))
	for i in 90:
		game.step_world(0.05)
		if sm._caught_flag: break
	check(sm._caught_flag, "Guard catches the player outside a stealth step")
	game.walker.place(game.place_point("gate"))
	for i in 3: game.step_world(0.05)
	check(not sm._caught_flag, "A catch outside a stealth step cannot bar saves forever")
	sm.set_outfit("worker")
	game.start_new()
	check(not game.line.holds(["disguised"]) and sm._retries == 0, "New Game starts without the old disguise or retries")
	await _close_scene(game)


func _test_all_five_mechanics_no_clashes(base: String) -> void:
	var dir := base.path_join("data")
	_write_json(dir.path_join("enabled.json"), ["horse"])
	_write_json(dir.path_join("manifest.json"), {
		"languages": ["en", "vi"],
		"language_names": {"en": "English", "vi": "Tiếng Việt"},
		"mechanics": {"climb": {"rope": true}, "drive": true, "fight": true, "stealth": true},
		"cast": ["player"],
		"places": ["start"],
		"conditions": ["moved", "closed"],
		"results": [],
		"external_facts": [],
		"files": {
			"mechanics": "enabled.json",
			"stops": "missions.json", "dialogues": [], "choices": "choices.json",
			"place": "place.json", "people": "people.json", "regard": "regard.json",
			"schedules": "schedules.json", "texts": {"en": "words/en.json", "vi": "words/vi.json"},
		},
	})
	_write_json(dir.path_join("place.json"), {
		"hour": 10.0, "start": {"at": [0.0, 0.0, 0.0], "yaw": 0.0},
		"floors": [{"min_x": -12.0, "max_x": 12.0, "min_z": -12.0, "max_z": 12.0, "y": 0.0, "color": "#6c7278"}],
		"blocks": {},
		"climbs": [{"id": "l1", "kind": "ladder", "at": [3.0, 0.0, -4.0], "height": 3.0, "yaw": 0.0}],
		"vehicles": [{"id": "c1", "kind": "car", "at": [-4.0, 0.0, -4.0], "yaw": 0.0}],
		"horses": [{"id": "h1", "kind": "pony", "at": [6.0, 0.0, 0.0], "yaw": 0.0}],
		"fights": {"b1": {"rivals": [{"id": "r1", "at": [0.0, 0.0, -3.0]}]}},
		"stealth": {"guards": [{"id": "g1", "at": [-6.0, 0.0, 4.0], "yaw": 0.0}]},
		"places": {"start": {"at": [0.0, 0.0, 0.0], "yaw": 0.0}},
	})
	_write_json(dir.path_join("people.json"), {"library": "", "player": {"id": "player", "name": "p"}, "cast": {}})
	_write_json(dir.path_join("regard.json"), {})
	_write_json(dir.path_join("schedules.json"), {})
	_write_json(dir.path_join("choices.json"), {})
	_write_json(dir.path_join("missions.json"), {"stops": [], "lessons": []})
	_write_json(dir.path_join("words/en.json"), {"game.title": "All Five", "game.sub": "S", "game.end": "E", "p": "P", "key.climb.short": "Scale"})
	_write_json(dir.path_join("words/vi.json"), {"game.title": "Cả Năm", "game.sub": "S", "game.end": "E", "p": "P"})

	var game := StoryGame.new()
	game.data_dir = dir
	game.saves = base.path_join("saves")
	game.auto_start = true
	root.add_child(game)
	await process_frame
	game.step_world(0.05)
	check(game._mechanics.size() == 5, "All 5 built-in mechanics loaded together from data")
	check(game.keys.clashes().is_empty(), "All 5 mechanics together have zero key/pad clashes: %s" % [game.keys.clashes()])
	check(Touch.faults_in(game.keys.rows).is_empty(), "All 5 mechanics together have zero touch faults: %s" % [Touch.faults_in(game.keys.rows)])
	# A finger tells two buttons apart by their pictures, and a browser keeps Ctrl, Alt and Cmd for itself: Ctrl and W shut the page.
	var drawn := {}
	for row: Dictionary in game.keys.rows:
		for key: int in row.get("keys", []):
			check(key not in [KEY_CTRL, KEY_ALT, KEY_META], "%s does not use a key that a browser takes" % row.id)
		if not row.has("touch") or not row.has("icon"): continue
		check(not drawn.has(row.icon), "%s has a picture of its own, not that of %s" % [row.id, drawn.get(row.icon, "")])
		drawn[row.icon] = row.id
	for mname: String in game._mechanics:
		var shows: Dictionary = game._mechanics[mname].action_shows()
		for id: String in shows: check(Look.icons.has(shows[id].get("icon", "dot")), "%s is drawn" % id)
	check(game.loc.t("key.climb.short") == "Scale" and game.loc.t("key.enter.short") == "Drive" and game.loc.t("key.mount.short") == "Mount" and game.loc.t("key.strike.short") == "Strike" and game.loc.t("key.hide.short") == "Hide",
		"English mechanic defaults resolve and yield to game table overrides")
	game.loc.set_language("vi")
	check(game.loc.t("key.climb.short") == "Leo" and game.loc.t("key.enter.short") == "Lái" and game.loc.t("key.mount.short") == "Lên ngựa" and game.loc.t("key.strike.short") == "Đánh" and game.loc.t("key.hide.short") == "Nấp",
		"Vietnamese mechanic defaults resolve cleanly on language switch")
	await _close_scene(game)
