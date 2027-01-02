extends "res://addons/anka_world/story/story_game.gd"
# Salt Watch: second story game built by following GAME_PLAYBOOK.md.
# Adds its own maritime slate/brass palette, a stacked lighthouse deck, and iron-ladder climbing via walking/climb.gd.

const Look := preload("res://addons/anka_world/interface/look.gd")
const Climb := preload("res://addons/anka_world/walking/climb.gd")

var climb: Climb
var _ladder_spec := {}
var _climbed_once := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	defer_start = args.has("--capture")
	if args.has("--scale"): Screen.density = float(args[args.find("--scale") + 1])
	if args.has("--notch"):
		var cut := args[args.find("--notch") + 1].split_floats(",")
		if cut.size() == 4: Screen.insets = Vector4(cut[0], cut[1], cut[2], cut[3])
	super._ready()
	if defer_start:
		set_process(false)
		capture.call_deferred(args[args.find("--capture") + 1],
			"touch" if args.has("--touch") else "pad" if args.has("--pad") else "keys",
			args[args.find("--lang") + 1] if args.has("--lang") else "en",
			args[args.find("--only") + 1].split(",") if args.has("--only") else PackedStringArray())


func before_ui() -> void:
	Look.plate = Color(0.08, 0.13, 0.18, 0.92)
	Look.ink = Color("#eef4f8")
	Look.quiet = Color("#a8bccb")
	Look.edge = Color(0.45, 0.62, 0.74, 0.38)
	Look.accent = Color("#e09a36")
	Look.fresh = Color("#e09a36")
	Look.danger = Color("#d9534f")
	Look.paper = Color("#f2eee3")
	Look.paper_ink = Color("#1b2630")


func build_place() -> void:
	super.build_place()
	var lad: Variant = place.get("ladder")
	if lad is Dictionary and lad.has("at"):
		var base := vec3(lad.at)
		var h := float(lad.get("height", 3.2))
		var w := float(lad.get("width", 0.46))
		var spacing := float(lad.get("rung_spacing", 0.29))
		var lean := float(lad.get("lean", 0.0))
		var iron := Color("#232a30")
		for side in [-0.5, 0.5]:
			make_box(base + Vector3(side * w, h * 0.5, -lean * h * 0.5), Vector3(0.05, h + 0.12, 0.05), iron)
		var y := spacing
		while y < h:
			make_box(base + Vector3(0.0, y, -lean * y), Vector3(w, 0.035, 0.035), iron)
			y += spacing
		# Brass lantern glow cap on top of fog lamp housing.
		make_box(Vector3(0.0, 5.15, -8.6), Vector3(0.55, 0.45, 0.55), Color("#f4c259"))


func build_player() -> void:
	super.build_player()
	climb = Climb.new(player, ground)
	climb.use_physics = false
	var lad: Variant = place.get("ladder")
	if lad is Dictionary and lad.has("at"):
		_ladder_spec = climb.add_climb({
			"kind": "ladder",
			"id": str(lad.get("id", "tower_ladder")),
			"at": vec3(lad.at),
			"height": float(lad.get("height", 3.2)),
			"normal": vec3(lad.get("normal", [0.0, 0.0, 1.0])),
			"width": float(lad.get("width", 0.46)),
			"rung_spacing": float(lad.get("rung_spacing", 0.29)),
			"lean": float(lad.get("lean", 0.04)),
			"land": vec3(lad.get("land", [0.0, 3.2, -4.35])),
		})


func reset_player(at: Vector3, yaw: float) -> void:
	if climb != null and climb.active(): climb.cancel()
	super.reset_player(at, yaw)


func step_player(dt: float) -> void:
	if climb != null and climb.active():
		view.turn_from_keys(keys, "look", "play", dt)
		var wish := keys.way("move", "play")
		climb.step(dt, wish.y, wish.x, 1.0 if keys.held("run", "play") else 0.0)
		walker.body = climb.position
		if not climb.active():
			walker.place(climb.position)
			if player != null:
				player.position = walker.body
				player.rotation.y = climb.yaw
			if walker.body.y >= 2.5: _climbed_once = true
		return
	super.step_player(dt)


func player_position() -> Vector3:
	return climb.position if (climb != null and climb.active()) else super.player_position()


func player_yaw() -> float:
	return climb.yaw if (climb != null and climb.active()) else super.player_yaw()


func can_save() -> bool:
	return super.can_save() and (climb == null or not climb.active())


func extra_keys() -> Array:
	return [{
		"id": "climb", "keys": [KEY_C], "pad": [JOY_BUTTON_RIGHT_SHOULDER],
		"says": "key.climb", "short": "key.climb.short", "icon": "straight",
		"group": "key.group.move", "in": ["play"], "touch": {"play": "near"},
	}]


func on_action(action: String) -> bool:
	if action == "climb":
		return toggle_climb()
	return false


func toggle_climb() -> bool:
	if climb == null or cinema.playing(): return false
	if climb.active():
		climb.drop()
		return true
	var at := player_position()
	var fwd := Vector3(-sin(player_yaw()), 0.0, -cos(player_yaw()))
	var found := climb.find_hold(at, fwd)
	if not found.ok:
		# Also try facing directly toward the ladder when standing near its foot or top.
		var lad_at := vec3(place.get("ladder", {}).get("at", [0, 0, -3.35]))
		var aim := Vector3(lad_at.x - at.x, 0.0, lad_at.z - at.z)
		if aim.length_squared() > 1e-4:
			found = climb.find_hold(at, aim.normalized())
	if found.ok and climb.start(found.hold, at, player_yaw(), player_velocity()):
		moved = true
		return true
	notice(ui.say("hud.no_ladder"))
	return false


func register_steps() -> void:
	register_step("kind:climb", _run_spot)


func ask_extra(w: PackedStringArray) -> bool:
	if w.size() == 1 and w[0] == "on_tower": return player_position().y >= 2.5
	return false


func save_extra() -> Dictionary:
	return {"climbed_once": _climbed_once}


func restore_extra(data: Dictionary) -> void:
	_climbed_once = bool(data.get("climbed_once", false))


func step_extra(_dt: float) -> void:
	if climb == null or cinema.playing() or line.blocked():
		spots.drop("ladder.up")
		spots.drop("ladder.down")
		return
	if climb.active():
		spots.drop("ladder.up")
		spots.drop("ladder.down")
		return
	var at := player_position()
	if at.y < 1.5:
		spots.offer("ladder.up", place_point("ladder_foot"), 1.9, "spot.climb_up", toggle_climb, {}, {"action": "use"})
		spots.drop("ladder.down")
	else:
		var top_pt := vec3(place.get("ladder", {}).get("land", [0.0, 3.2, -4.35]))
		spots.offer("ladder.down", top_pt, 1.9, "spot.climb_down", toggle_climb, {}, {"action": "use"})
		spots.drop("ladder.up")


func capture(folder: String, hands := "keys", lang := "en", only := PackedStringArray()) -> void:
	if DisplayServer.get_name() == "headless" or not DirAccess.dir_exists_absolute(folder):
		push_error("Capture needs a display and an existing folder")
		get_tree().quit(1)
		return
	var shot := func(id: String) -> void:
		if not only.is_empty() and not Array(only).any(func(start): return id.begins_with(start)):
			await get_tree().process_frame
			return
		for i in 4:
			RenderingServer.force_draw(false)
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.save_png(folder.path_join(id + ".png"))
	var hand := func() -> void:
		if hands == "touch":
			var ev := InputEventScreenTouch.new()
			ev.index = 0
			ev.pressed = true
			ev.position = Vector2(20, 20)
			touch._input(ev)
			ev.pressed = false
			touch._input(ev)
		elif hands == "pad":
			var ev := InputEventJoypadButton.new()
			ev.button_index = JOY_BUTTON_A
			ev.pressed = true
			keys.notice(ev)
			ev.pressed = false
			keys.notice(ev)
	Look.calm = true
	loc.set_language(lang)
	hand.call()
	menu.open("title")
	step_world(0.016)
	await shot.call("01_title")
	menu.shut()
	start_new()
	hand.call()
	card.dismiss()
	walker.place(Vector3(-0.4, 0.0, 2.2))
	player.position = walker.body
	view.yaw = 0.25
	step_world(0.05)
	await shot.call("02_pier_walk")
	loc.set_language("fr" if lang == "en" else "en")
	step_world(0.05)
	await shot.call("03_pier_other_lang")
	loc.set_language(lang)
	line.set_fact("met.claire")
	line.tick(0.0)
	await get_tree().process_frame
	for i in 12: step_world(0.05)
	await shot.call("04_talk_claire")
	cinema.skip()
	await get_tree().process_frame
	host.tick(0.05)
	await shot.call("05_choice")
	choice.answer("tower")
	line.set_fact("tides.read")
	line.tick(0.0)
	await get_tree().process_frame
	await shot.call("06_paper_tides")
	paper.shut()
	await get_tree().process_frame
	await shot.call("07_mission_card")
	card.dismiss()
	await get_tree().process_frame
	journal.open("map")
	await shot.call("08_journal_map")
	journal.shut()
	await get_tree().process_frame
	wait_to_open()
	step_world(0.05)
	# Climb halfway up the iron tower ladder for an in-action climb view!
	walker.place(place_point("ladder_foot"))
	player.position = walker.body
	player.rotation.y = 0.0
	view.yaw = -0.55
	toggle_climb()
	for i in 70:
		climb.step(1.0 / 60.0, 1.0, 0.0, 0.0)
		walker.body = climb.position
	step_camera(0.05)
	_sync_hud(0.05)
	await shot.call("09_climb_ladder")
	# Finish climbing onto the 3.2 m stone balcony beside the brass fog lamp.
	for i in 180:
		if not climb.active(): break
		climb.step(1.0 / 60.0, 1.0, 0.0, 0.0)
		walker.body = climb.position
	walker.place(Vector3(0.4, 3.2, -5.8))
	player.position = walker.body
	player.rotation.y = 0.2
	view.yaw = 0.2
	for i in 35:
		step_world(0.05)
	await get_tree().process_frame
	await shot.call("10_tower_deck")
	print("salt_watch views in %s" % folder)
	get_tree().quit()
