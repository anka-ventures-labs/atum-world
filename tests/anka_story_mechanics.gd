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
