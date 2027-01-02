extends "res://addons/anka_world/story/story_game.gd"
# Sample story game on Atum World's shared story host.
# Everything shared lives in addons/anka_world/story/; this file keeps only fixed-view capture.
#
#   godot --path . -- --capture FOLDER [--touch | --pad] [--scale 2] [--lang vi] [--notch 47,0,47,21] [--only 07,12]
#
# --scale is how many pixels a point has, as on a Mac with a Retina screen (2) or many phones (3), on any machine. --notch is what a notch and the
# bar of the system take from the left, top, right and bottom, in pixels. --touch plays with fingers, --pad with a gamepad.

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
		capture.call_deferred(args[args.find("--capture") + 1], "touch" if args.has("--touch") else "pad" if args.has("--pad") else "keys", args[args.find("--lang") + 1] if args.has("--lang") else "en",
			args[args.find("--only") + 1].split(",") if args.has("--only") else PackedStringArray())


# Only the pictures whose names begin with one of `only`, if there are any. What leads to them is played all the same.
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
	menu.go("settings")
	await get_tree().process_frame
	settings_page.show_page("words")
	await shot.call("02_settings_words")
	settings_page.show_page("controls")
	await shot.call("03_settings_controls")
	if hands == "touch":
		touch.arrange()
		await shot.call("04_touch_arrange")
		Screen.top().shut()
	settings_page.shut()
	menu.go("credits")
	await shot.call("05_credits")
	menu.shut()
	start_new()
	hand.call()
	step_world(0.05)
	await shot.call("06_new_mission")
	card.dismiss()
	walker.place(Vector3(-0.6, 0.0, 3.8))
	player.position = walker.body
	view.yaw = 0.25
	step_world(0.05)
	await shot.call("07_walk")
	loc.set_language("vi" if lang == "en" else "en")
	step_world(0.05)
	await shot.call("08_walk_other_language")
	loc.set_language(lang)
	line.set_fact("met.linh")
	line.tick(0.0)
	await get_tree().process_frame
	for i in 12: step_world(0.05)
	await shot.call("09_talk_first_line")
	cinema._hurry_wait = 0.0
	cinema.hurry()
	for i in 4: step_world(0.05)
	await shot.call("10_talk_second_line")
	cinema.skip()
	await get_tree().process_frame
	host.tick(0.05)
	await shot.call("11_choice")
	choice.answer("lanterns")
	line.set_fact("board.checked")
	line.tick(0.0)
	await get_tree().process_frame
	await shot.call("12_paper")
	paper.plain(true)
	await shot.call("13_paper_as_text")
	paper.shut()
	await get_tree().process_frame
	await shot.call("14_card")
	card.dismiss()
	await get_tree().process_frame
	journal.open("missions")
	await shot.call("15_journal_missions")
	journal.open("people")
	await shot.call("16_journal_people")
	journal.open("papers")
	await shot.call("17_journal_papers")
	journal.open("map")
	await shot.call("18_journal_map")
	journal.shut()
	await get_tree().process_frame
	menu.open("pause")
	await shot.call("19_pause")
	menu.go("save")
	await shot.call("20_save")
	menu.back()
	menu.go("load")
	await shot.call("21_load")
	menu.shut()
	await get_tree().process_frame
	wait_to_open()
	clock.advance_hours(0.5)
	sync_light(true)
	walker.place(Vector3(1.2, 0.0, -1.2))
	player.position = walker.body
	player.rotation.y = 0.45
	view.yaw = 0.45
	# The strip has its place after the first picture, and the notice keeps clear of it in the next.
	for i in 3:
		step_world(0.05)
		await get_tree().process_frame
	await shot.call("22_evening")
	print("story views in %s" % folder)
	get_tree().quit()
