extends "res://addons/anka_world/story/story_game.gd"
# Sample story game on Atum World's shared story host.
# Everything shared lives in addons/anka_world/story/; this file keeps only fixed-view capture.

const Look := preload("res://addons/anka_world/interface/look.gd")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	defer_start = args.has("--capture")
	super._ready()
	if defer_start:
		set_process(false)
		capture.call_deferred(args[args.find("--capture") + 1], args.has("--touch"))


func capture(folder: String, with_touch := false) -> void:
	if DisplayServer.get_name() == "headless" or not DirAccess.dir_exists_absolute(folder):
		push_error("Capture needs a display and an existing folder")
		get_tree().quit(1)
		return
	var shot := func(id: String) -> void:
		for i in 4:
			RenderingServer.force_draw(false)
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.save_png(folder.path_join(id + ".png"))
	Look.calm = true
	menu.open("title")
	step_world(0.016)
	await shot.call("01_title")
	start_new()
	card.dismiss()
	if with_touch:
		var ev := InputEventScreenTouch.new()
		ev.index = 0
		ev.pressed = true
		ev.position = Vector2(20, 20)
		touch._input(ev)
		ev.pressed = false
		touch._input(ev)
	walker.place(Vector3(-0.6, 0.0, 3.8))
	player.position = walker.body
	view.yaw = 0.25
	step_world(0.05)
	await shot.call("02_walk_en")
	loc.set_language("vi")
	step_world(0.05)
	await shot.call("03_walk_vi")
	loc.set_language("en")
	line.set_fact("met.linh")
	line.tick(0.0)
	await get_tree().process_frame
	for i in 12: step_world(0.05)
	await shot.call("04_talk_cinema")
	cinema.skip()
	await get_tree().process_frame
	host.tick(0.05)
	await shot.call("05_choice")
	choice.answer("lanterns")
	line.set_fact("board.checked")
	line.tick(0.0)
	await get_tree().process_frame
	await shot.call("06_paper")
	paper.shut()
	await get_tree().process_frame
	await shot.call("07_card")
	card.dismiss()
	await get_tree().process_frame
	journal.open("missions")
	await shot.call("08_journal_missions")
	journal.open("people")
	await shot.call("09_journal_people")
	journal.open("map")
	await shot.call("10_journal_map")
	journal.shut()
	await get_tree().process_frame
	wait_to_open()
	clock.advance_hours(0.5)
	sync_light(true)
	walker.place(Vector3(1.2, 0.0, -1.2))
	player.position = walker.body
	player.rotation.y = 0.45
	view.yaw = 0.45
	step_world(0.05)
	await shot.call("11_evening_sunset")
	print("11 story views in %s" % folder)
	get_tree().quit()
