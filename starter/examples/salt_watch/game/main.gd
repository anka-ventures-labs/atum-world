extends "res://addons/anka_world/story/story_game.gd"
# Salt Watch: second story game built by following GAME_PLAYBOOK.md.
# Keeps only its own maritime slate/brass palette, brass lantern cap, and fixed-view capture;
# iron-ladder climbing is switched on purely by data (`mechanics: {"climb": true}` and `place.json` `"climbs"`).

const Look := preload("res://addons/anka_world/interface/look.gd")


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
	# Brass lantern glow cap on top of fog lamp housing.
	make_box(Vector3(0.0, 5.15, -8.6), Vector3(0.55, 0.45, 0.55), Color("#f4c259"))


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
	# Climb halfway up the iron tower ladder for an in-action climb view.
	var climb_mech = mechanic("climb")
	walker.place(place_point("ladder_foot"))
	player.position = walker.body
	player.rotation.y = 0.0
	view.yaw = -0.55
	climb_mech.toggle_climb()
	for i in 70:
		climb_mech.climb.step(1.0 / 60.0, 1.0, 0.0, 0.0)
		walker.body = climb_mech.climb.position
	step_camera(0.05)
	_sync_hud(0.05)
	await shot.call("09_climb_ladder")
	# Finish climbing onto the 3.2 m stone balcony beside the brass fog lamp.
	for i in 180:
		if not climb_mech.climb.active(): break
		climb_mech.climb.step(1.0 / 60.0, 1.0, 0.0, 0.0)
		walker.body = climb_mech.climb.position
	release_player("leave")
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
