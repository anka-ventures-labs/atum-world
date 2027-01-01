extends Node3D
# Glue connecting Atum World's shared modules to the JSON story files in res://data/.
# Replace game/data/* for your own place, cast, words, dialogue and missions without touching mechanics.

const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Clock := preload("res://addons/anka_world/lighting/clock.gd")
const Ground := preload("res://addons/anka_world/walking/ground.gd")
const Walker := preload("res://addons/anka_world/walking/walker.gd")
const People := preload("res://addons/anka_world/people/people.gd")
const StandIn := preload("res://addons/anka_world/people/standin.gd")
const Person := preload("res://addons/anka_world/people/controller.gd")
const View := preload("res://addons/anka_world/camera/view.gd")
const Sight := preload("res://addons/anka_world/camera/sight.gd")
const Cinema := preload("res://addons/anka_world/staging/cinema.gd")
const Line := preload("res://addons/anka_world/journey/line.gd")
const StepHost := preload("res://addons/anka_world/journey/step_host.gd")
const Regard := preload("res://addons/anka_world/regard/regard.gd")
const Schedule := preload("res://addons/anka_world/regard/schedule.gd")
const Voices := preload("res://addons/anka_world/audio/voices.gd")
const Bank := preload("res://addons/anka_world/audio/bank.gd")
const Acoustics := preload("res://addons/anka_world/audio/acoustics.gd")
const Loc := preload("res://addons/anka_world/interface/loc.gd")
const Look := preload("res://addons/anka_world/interface/look.gd")
const Keys := preload("res://addons/anka_world/interface/keys.gd")
const Settings := preload("res://addons/anka_world/interface/settings.gd")
const SettingsScreen := preload("res://addons/anka_world/interface/settings_screen.gd")
const Menu := preload("res://addons/anka_world/interface/menu.gd")
const Choice := preload("res://addons/anka_world/interface/choice.gd")
const StoryCard := preload("res://addons/anka_world/interface/story_card.gd")
const Paper := preload("res://addons/anka_world/interface/paper.gd")
const Presenting := preload("res://addons/anka_world/interface/presenting.gd")
const Spots := preload("res://addons/anka_world/interface/spots.gd")
const Marks := preload("res://addons/anka_world/interface/marks.gd")
const LessonCard := preload("res://addons/anka_world/interface/lesson_card.gd")
const Legend := preload("res://addons/anka_world/interface/legend.gd")
const Keep := preload("res://addons/anka_world/interface/keep.gd")
const Screen := preload("res://addons/anka_world/interface/screen.gd")
const Panel_ := preload("res://addons/anka_world/display/panel.gd")

const WALK := 1.45
const RUN := 3.1

var place: Dictionary
var people_data: Dictionary
var dialogues: Dictionary
var choices: Dictionary
var missions: Dictionary
var regard_rules: Dictionary
var schedule_data: Dictionary
var rig := Rig.new()
var clock: Clock
var ground := Ground.new()
var walker := Walker.new()
var view := View.new()
var sight: Sight
var camera := Camera3D.new()
var cinema := Cinema.new()
var voices := Voices.new()
var acoustics: Acoustics
var book: People
var player: Person
var cast_nodes := {}
var line: Line
var host: StepHost
var regard_state := {}
var regard
var schedule: Schedule
var loc: Loc
var keys: Keys
var settings: Settings
var keep: Keep
var saves := "user://story"
var auto_start := false
var spots := Spots.new()
var marks := Marks.new()
var hint := Legend.new()
var lesson_card := LessonCard.new()
var clock_label := Label.new()
var notice_label := Label.new()
var subtitle_box := CenterContainer.new()
var menu := Menu.new()
var choice := Choice.new()
var card := StoryCard.new()
var paper := Paper.new()
var settings_page := SettingsScreen.new()
var presenting: Presenting
var hud_layer := CanvasLayer.new()
var sub_layer := CanvasLayer.new()
var screen_layer := CanvasLayer.new()
var started := false
var moved := false
var finished := false
var _sky := 0.0
var _notice_left := 0.0
var _active_choice := ""
var _sub_key := ""
var _scene_done: Callable
var _cinema_actors := {}
var _dusk_noted := false


func _ready() -> void:
	place = _json("res://data/place.json")
	people_data = _json("res://data/people.json")
	dialogues = _json("res://data/dialogues.json")
	choices = _json("res://data/choices.json")
	missions = _json("res://data/missions.json")
	regard_rules = _json("res://data/regard.json")
	schedule_data = _json("res://data/schedules.json")
	_build_world()
	_build_story()
	_build_ui()
	var args := OS.get_cmdline_user_args()
	if args.has("--capture"):
		set_process(false)
		capture.call_deferred(args[args.find("--capture") + 1])
		return
	Panel_.fit(get_window(), Vector2i(1280, 720))
	if auto_start: start_new()
	else: menu.open("title")


func _exit_tree() -> void:
	if host: host.dispose()
	if cinema and cinema.playing(): cinema.abort()
	if line: line.pending.clear()
	if presenting:
		presenting._ways.clear()
		presenting._token = ""
	presenting = null
	line = null
	regard = null
	schedule = null
	settings = null


static func _json(path: String) -> Dictionary:
	var got = JSON.parse_string(FileAccess.get_file_as_string(path))
	return got if got is Dictionary else {}


static func _vec(v: Array) -> Vector3: return Vector3(float(v[0]), float(v[1]), float(v[2]))


func _build_world() -> void:
	clock = Clock.new(float(place.latitude.value), float(place.declination.value), float(place.hour))
	add_child(rig)
	rig.setup({"distance": 1.0, "even_sky": true, "atmosphere": {"aerosol_depth": float(place.aerosol_depth.value)}})
	rig.sun.shadow_enabled = true
	var world := WorldEnvironment.new()
	world.environment = rig.environment
	add_child(world)
	ground.floors = place.floors
	for f in place.floors:
		_box(Vector3((f.min_x + f.max_x) * 0.5, f.y - 0.1, (f.min_z + f.max_z) * 0.5),
			Vector3(f.max_x - f.min_x, 0.2, f.max_z - f.min_z), Color(f.get("color", "#8b8579")))
	for id in place.blocks:
		var b: Dictionary = place.blocks[id]
		ground.blocks[id] = {"at": _vec(b.at), "size": _vec(b.size)}
		_box(_vec(b.at), _vec(b.size), Color(b.get("color", "#b8a890")))
	walker.setup(ground)
	walker.place(_vec(place.start.at))
	var lib := str(people_data.get("library", ""))
	if lib != "" and DirAccess.dir_exists_absolute(lib): book = People.new(lib, "game")
	else:
		var specs := {"player": people_data.player}
		for cid in people_data.cast: specs[cid] = people_data.cast[cid]
		book = StandIn.new(specs)
	var ground_y := func(at: Vector3) -> float: return ground.floor_height_at(at)
	player = _make_person("player", ground_y)
	player.position = walker.body
	player.rotation.y = float(place.start.yaw)
	for cid in people_data.cast: cast_nodes[cid] = _make_person(cid, ground_y)
	camera.fov = 60.0
	camera.near = 0.05
	camera.far = 2000.0
	add_child(camera)
	camera.make_current()
	add_child(cinema)
	cinema.finished.connect(_on_cinema_finished)
	add_child(voices)
	if FileAccess.file_exists("res://assets/sounds/story.json") and FileAccess.file_exists("res://assets/sounds/story.bin"):
		voices.bank = Bank.open("res://assets/sounds/story.json", "res://assets/sounds/story.bin")
	if bool(place.get("acoustics", false)):
		acoustics = Acoustics.new()
		acoustics.ray = func(a: Vector3, b: Vector3) -> bool: return sight != null and sight.reach(a, (b - a).normalized(), a.distance_to(b)) < a.distance_to(b) - 0.05
		acoustics.setup()
		voices.acoustics = acoustics
	view.set_mode("walk")
	_sync_light(true)


func _make_person(id: String, ground_y: Callable) -> Person:
	var body := book.figure({"like": id})
	var p := Person.new()
	add_child(p)
	p.setup(body, body.player.get_animation_library(""), ground_y)
	return p


func _box(at: Vector3, extent: Vector3, colour: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = extent
	node.mesh = mesh
	node.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.88
	node.material_override = mat
	add_child(node)


func _build_story() -> void:
	line = Line.new(missions)
	line.clock = clock.total_hours
	regard = Regard.circle(regard_rules, regard_state)
	regard.bind_line(line)
	schedule = Schedule.new(schedule_data)
	schedule.bind_line(line)
	line.ask = func(w: PackedStringArray) -> bool:
		if w.size() == 1 and w[0] == "moved": return moved
		if w.size() == 1 and w[0] == "closed": return not line.is_open()
		return regard.ask(w) or schedule.ask(w)
	line.perform = func(w: PackedStringArray) -> void:
		if not regard.perform(w): schedule.perform(w)
	host = StepHost.new(line, {
		"spots": spots, "position": func() -> Vector3: return walker.body, "resolve_point": place_point,
	})
	host.register("kind:talk", _run_spot)
	host.register("kind:use", _run_spot)
	host.register("kind:choice", _run_choice)
	_sync_cast(0.0)


func _build_ui() -> void:
	loc = Loc.new({"languages": ["en", "vi"], "tables": "res://data/words/%s.json",
		"variables": ["hour", "standing", "chosen_task", "n", "of", "what", "cap", "other"],
		"saving": {"Could not save": "hud.save_failed"}})
	keys = Keys.new([
		{"id": "move", "keys": [KEY_W, KEY_A, KEY_S, KEY_D], "stick": "left", "pad": [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT], "says": "key.move", "group": "key.group.move", "in": ["play"]},
		{"id": "look", "stick": "right", "says": "key.move", "group": "key.group.move", "in": ["play"]},
		{"id": "run", "keys": [KEY_SHIFT], "pad": [JOY_BUTTON_LEFT_SHOULDER], "says": "key.run", "group": "key.group.move", "in": ["play"]},
		{"id": "use", "keys": [KEY_E], "pad": [JOY_BUTTON_A], "says": "key.use", "group": "key.group.story", "in": ["play"], "hint": true},
		{"id": "wait", "keys": [KEY_T], "pad": [JOY_BUTTON_Y], "says": "key.wait", "group": "key.group.story", "in": ["play"]},
		{"id": "tips", "keys": [KEY_H], "pad": [JOY_BUTTON_BACK], "says": "key.tips", "group": "key.group.story", "in": ["play"]},
		{"id": "hurry", "keys": [KEY_SPACE], "pad": [JOY_BUTTON_A], "says": "key.hurry", "group": "key.group.story", "in": ["scene"], "hint": true},
		{"id": "skip", "keys": [KEY_BACKSPACE], "pad": [JOY_BUTTON_B], "says": "key.skip", "group": "key.group.story", "in": ["scene"], "hint": true},
		{"id": "pause", "keys": [KEY_ESCAPE], "pad": [JOY_BUTTON_START], "locked": true, "says": "key.pause", "group": "key.group.story", "hint": true},
	])
	keep = Keep.new(saves)
	settings = Settings.new(Settings.standard({"window": get_window(), "loc": loc, "names": {"en": "English", "vi": "Tiếng Việt"}, "buses": {"Master": "set.master"}}), keys)
	settings.restore(keep.read("settings"))
	settings.changed.connect(_on_setting_changed)
	loc.changed.connect(_on_language_changed)

	hud_layer.layer = 1
	sub_layer.layer = 2
	screen_layer.layer = 3
	for layer in [hud_layer, sub_layer, screen_layer]: add_child(layer)
	marks.edges = true
	marks.font = Look.PLAIN
	hint.font = Look.PLAIN
	lesson_card.dismissed.connect(func() -> void: line.set_lessons_enabled(false))
	for lbl in [clock_label, notice_label]:
		lbl.add_theme_font_override("font", Look.PLAIN)
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_color", Look.ink)
		lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
		lbl.add_theme_constant_override("outline_size", 4)
	for node in [marks, hint, lesson_card, clock_label, notice_label]: hud_layer.add_child(node)
	subtitle_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	subtitle_box.offset_top = -172
	subtitle_box.offset_bottom = -84
	sub_layer.add_child(subtitle_box)

	settings_page.settings = settings
	for scr in [choice, card, paper, menu, settings_page]:
		screen_layer.add_child(scr)
		scr.loc = loc
		scr.keys = keys
		scr.visibility_changed.connect(_sync_layers)
	choice.chosen.connect(_on_choice_picked)
	card.dismissed.connect(func(shown: Dictionary) -> void: if str(shown.get("id", "")) == "story_end": finished = true)
	presenting = Presenting.new(line, {"scene": _present_scene, "paper": paper.present, "card": _present_card, "reward": func(_e: Dictionary, d: Callable) -> void: d.call()})

	menu.title = "game.title"
	menu.line = "game.subtitle"
	var slot_info := func(d: Dictionary) -> Dictionary:
		return {"says": str(d.get("stop_name", "game.title")), "note": str(d.get("clock_text", ""))}
	menu.pages = {
		"title": {"rows": [{"id": "continue", "on": func() -> bool: return keep.has("auto")}, "new",
			{"id": "load", "on": func() -> bool: return not keep.all(["auto", "1", "2", "3"]).is_empty()}, "settings", "credits", "quit"]},
		"pause": {"rows": ["resume", "save", "load", "settings", {"id": "to_title", "loses": func() -> bool: return started}, "quit"]},
		"save": {"slots": ["auto", "1", "2", "3"], "keep": keep, "writes": true, "own": ["auto"], "tells": slot_info},
		"load": {"slots": ["auto", "1", "2", "3"], "keep": keep, "tells": slot_info},
		"settings": {"screen": settings_page},
		"credits": {"parts": [{"head": "hud.credits_head", "text": "hud.credits_body"}]},
	}
	menu.picked.connect(_on_menu_picked)
	_apply_camera_settings()


func place_point(id) -> Vector3:
	if id is Vector3: return id
	var row: Dictionary = place.places.get(str(id), {})
	return _vec(row.at) if row.has("at") else Vector3.INF


func start_new() -> void:
	_clear_overlays()
	clock.day = 0
	clock.hour = float(place.hour)
	walker.place(_vec(place.start.at))
	player.position = walker.body
	player.rotation.y = float(place.start.yaw)
	player.reset()
	moved = false
	finished = false
	_dusk_noted = false
	regard_state.clear()
	regard = Regard.circle(regard_rules, regard_state)
	regard.bind_line(line)
	schedule.restore({})
	line.reset()
	started = true
	menu.shut()
	_sync_light(true)
	_sync_cast(0.0)
	step_world(0.016)
	presenting.go_on()


func _clear_overlays() -> void:
	presenting.cancel()
	if host: host.clear()
	spots.clear()
	_active_choice = ""
	_scene_done = Callable()
	if cinema.playing():
		cinema.abort()
		_on_cinema_finished(true)
	card.drop()
	paper.shut()
	choice.shut()


func _state() -> String: return "scene" if cinema.playing() else "play"


func _open_hour_text() -> String:
	var w := line.open_window()
	return "%02d:00" % int(round(w.from)) if w.has_window else ""


func _standing_text(who: String) -> String: return loc.t("standing." + str(regard.person(who).step_id()))


func _chosen_task_text() -> String:
	if line.has_fact("chose.lanterns"): return loc.t("task.lanterns")
	if line.has_fact("chose.mooring"): return loc.t("task.mooring")
	return loc.t("task.none")


func wait_to_open() -> bool:
	if not started or line.blocked() or line.is_open(): return false
	var wait_h := line.opens_in()
	if wait_h <= 0.0: return false
	clock.advance_hours(wait_h + 0.02)
	_sync_light(true)
	_sync_cast(0.0)
	regard.advance()
	line.tick(0.0)
	return true


func _run_spot(run: int) -> void:
	var step := host.current_step()
	var mark: Dictionary = step.get("mark", {})
	var target: Variant = cast_nodes[mark.who] if mark.has("who") and cast_nodes.has(mark.who) else place_point(mark.get("place", ""))
	while host.is_live(run):
		if not await host.press(run, str(step.id), target, 2.5, str(step.get("label", "key.use"))): return
		if not line.is_open():
			_notice(loc.t("hud.closed", {"hour": _open_hour_text()}))
			continue
		line.set_fact(str(step.get("fact", "")))
		line.tick(0.0)
		save_slot("auto")
		return


func _run_choice(run: int) -> void:
	var step := host.current_step()
	var cid := str(step.get("choice", ""))
	if cid == "" or not choices.has(cid): return
	_active_choice = cid
	choice.ask(choices[cid])
	while host.is_live(run) and _active_choice == cid:
		if not await host.later(run): return


func _on_choice_picked(id: String, _by: String) -> void:
	var cid := _active_choice
	_active_choice = ""
	if cid == "" or not choices.has(cid): return
	for opt in choices[cid].options:
		if str(opt.id) == id:
			line.apply(opt.get("then", []))
			line.tick(0.0)
			save_slot("auto")
			return


func _present_scene(entry: Dictionary, done: Callable) -> void:
	var rows: Array = dialogues.get(str(entry.get("id", "")), [])
	if rows.is_empty():
		done.call()
		return
	var cast_spec := {}
	var lines := []
	var order: Array = []
	for r in rows:
		var who := str(r.who)
		if not who in order: order.append(who)
		lines.append([who, str(r.text)])
	for i in order.size():
		var who: String = order[i]
		var info: Dictionary = people_data.player if who == "player" else people_data.cast.get(who, {})
		cast_spec[who] = {"at": [-0.65 if i == 0 else 0.65, 0.0, 0.0], "eye": float(info.get("eye", 1.6)), "name": str(info.get("name", who))}
	_scene_done = done
	for who in cast_spec:
		var node: Node3D = player if who == "player" else cast_nodes.get(who)
		if node: node.visible = false
	_cinema_actors.clear()
	var scene := Cinema.talk(cast_spec, lines, {"place": str(rows[0].get("place", "keeper_post")), "fit_reading": true, "drift": 0.008})
	cinema.clear = sight
	if not cinema.play(scene, _cinema_actor, func(pid: String) -> Transform3D: return Transform3D(Basis.IDENTITY, place_point(pid)), func(tok: String) -> String: return loc.t(tok)):
		_on_cinema_finished(true)


func _cinema_actor(tag: String, _desc: Dictionary) -> Node3D:
	var p := book.spawn({"like": tag})
	if p: _cinema_actors[tag] = p
	return p


func _sync_layers() -> void:
	hud_layer.visible = started and not Screen.any_open()
	sub_layer.visible = cinema.playing() and not Screen.any_open()


func _on_cinema_finished(_skipped: bool) -> void:
	for who in _cinema_actors:
		var node: Node3D = player if who == "player" else cast_nodes.get(who)
		if node: node.visible = true
	_cinema_actors.clear()
	_clear_subtitle()
	camera.make_current()
	var done := _scene_done
	_scene_done = Callable()
	if done.is_valid(): done.call()


func _present_card(entry: Dictionary, done: Callable) -> void:
	var data: Dictionary = entry.get("data", {}).duplicate(true)
	if data.has("rows"):
		var rows := []
		for row in data.rows:
			var val = row[1]
			if val == "{standing}": val = _standing_text.bind("linh")
			elif val == "{chosen_task}": val = _chosen_task_text
			rows.append([row[0], val])
		data.rows = rows
	data.id = str(entry.get("id", ""))
	if bool(data.get("short", false)):
		card.show_card(data)
		done.call()
	else:
		if bool(card.showing().get("short", false)): card.dismiss()
		card.present({"id": data.id, "data": data}, done)


func _on_menu_picked(page: String, id: String) -> void:
	match page:
		"title":
			if id == "new": start_new()
			elif id == "continue": load_slot("auto")
			elif id == "quit": get_tree().quit()
		"pause":
			if id == "to_title":
				_clear_overlays()
				started = false
				menu.open("title")
			elif id == "quit":
				if started: save_slot("auto")
				get_tree().quit()
		"save":
			save_slot(id)
			menu.back()
		"load": load_slot(id)


func _on_setting_changed(_id: String, _value) -> void:
	keep.write("settings", settings.snapshot())
	_apply_camera_settings()
	_sub_key = ""


func _on_language_changed(_lang: String) -> void:
	if cinema.playing(): cinema.refresh()
	_sub_key = ""


func _apply_camera_settings() -> void:
	view.apply_settings({"sensitivity": float(settings.of("sensitivity")), "invert_y": bool(settings.of("invert")), "shake": float(settings.of("shake"))})


func _notice(msg: String) -> void:
	notice_label.text = msg
	_notice_left = 3.0


func _unhandled_input(event: InputEvent) -> void:
	keys.notice(event)
	if Screen.any_open(): return
	if not cinema.playing():
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: view.handle_input(event)
		elif event is InputEventMouseButton and event.pressed and DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	match keys.pressed(event, _state()):
		"pause": menu.open("pause")
		"use": spots.use(walker.body, false)
		"wait": wait_to_open()
		"tips": line.set_lessons_enabled(not line.lessons_enabled)
		"hurry": cinema.hurry()
		"skip":
			if cinema.asks(): cinema.skip()
			else: cinema.request_skip()


func _process(dt: float) -> void:
	if not Screen.any_open(): step_world(dt)


func step_world(dt: float) -> void:
	if not started:
		_sync_light(false)
		sight = Sight.about(ground, player.position + Vector3.UP * 1.4, 5.0, sight, dt)
		view.step(dt, {"subject": player, "velocity": Vector3.ZERO, "clear": sight, "ground_y": 0.0})
		view.apply(camera)
		return
	clock.step(dt)
	_sky += dt
	rig.time += dt
	rig.toward = -camera.global_basis.z
	_sync_light(_sky > 0.25)
	if _sky > 0.25: _sky = 0.0
	if cinema.playing():
		cinema.tick(dt)
		for tag in _cinema_actors:
			var actor: Person = _cinema_actors[tag]
			if is_instance_valid(actor) and is_instance_valid(actor.figure):
				var face: Node = actor.figure.get_node_or_null("Face")
				var name_key := str(people_data.player.name if tag == "player" else people_data.cast.get(tag, {}).get("name", tag))
				if face: face.set("talking", name_key == cinema.speaker)
	else:
		view.turn_from_keys(keys, "look", "play", dt)
		var wish := keys.way("move", "play")
		if wish.length_squared() > 0.01: moved = true
		var before := walker.body
		walker.step(dt, wish, view.yaw, RUN if keys.held("run", "play") else WALK)
		var delta_xz := walker.body - before
		if delta_xz.length_squared() > 1e-6:
			player.rotation.y = lerp_angle(player.rotation.y, atan2(-delta_xz.x, -delta_xz.z), minf(1.0, dt * 12.0))
		player.position = walker.body
		player.step(dt)
	_sync_cast(dt)
	sight = Sight.about(ground, player.position + Vector3.UP * 1.4, 5.0, sight, dt)
	view.step(dt, {"subject": player, "velocity": walker.stride.velocity, "clear": sight,
		"ground_y": ground.floor_height_at(player.position), "cinema": cinema if cinema.playing() else null})
	if not cinema.playing(): view.apply(camera)
	voices.listener = camera.global_position
	if acoustics: acoustics.sync(dt, camera.global_position)
	regard.advance()
	line.tick(dt)
	host.tick(dt)
	if not _dusk_noted and line.has_fact("dusk.reminder"):
		_dusk_noted = true
		_notice(loc.t("hud.dusk_reminder"))
	var need_wait := started and not line.blocked() and not line.current_stop().is_empty() and not line.is_open()
	if need_wait: spots.offer("bench.wait", place_point("clock_bench"), 2.5, "spot.wait_bench", wait_to_open, {"hour": _open_hour_text()}, {"action": "use"})
	else: spots.drop("bench.wait")
	_sync_hud(dt)


func _sync_light(sky: bool) -> void:
	rig.sun_direction = clock.sun()
	rig.update_light()
	if sky: rig.update_sky()


func _sync_cast(dt: float) -> void:
	schedule.tick()
	for cid in cast_nodes:
		var node: Person = cast_nodes[cid]
		var pid := str(schedule.where(cid).get("place", ""))
		if pid != "":
			var row: Dictionary = place.places.get(pid, {})
			if row.has("at"):
				node.position = _vec(row.at)
				node.rotation.y = float(row.get("yaw", 0.0))
		node.look(player.eyes() if node.position.distance_to(player.position) < 4.5 else null)
		node.step(dt)


func _sync_hud(dt: float) -> void:
	_notice_left = maxf(0.0, _notice_left - dt)
	var in_scene := cinema.playing()
	_sync_layers()
	notice_label.visible = _notice_left > 0.0 and not in_scene
	clock_label.visible = not in_scene
	clock_label.text = clock.words()
	var room := get_viewport().get_visible_rect().size
	clock_label.position = Vector2(20, 16)
	notice_label.position = Vector2((room.x - notice_label.size.x) * 0.5, room.y * 0.22)
	if in_scene:
		marks.show_marks(camera, [])
		lesson_card.visible = false
		_sync_subtitle()
		var skip_word := loc.t("hud.skip_again") if cinema.asks() else loc.t("hud.skip")
		hint.show_rows([[[keys.cap("hurry"), loc.t("hud.hurry")], [keys.cap("skip"), skip_word]]])
		hint.position = Vector2((room.x - hint.size.x) * 0.5, room.y - hint.size.y - 12)
		return
	_clear_subtitle()
	var spot_row := spots.hint(walker.body, false, keys.cap, "use")
	var rows := []
	if not spot_row.is_empty(): rows.append([[spot_row.cap, loc.t(str(spot_row.label), spot_row.get("vars", {}), keys.cap), 1.0]])
	rows.append([[keys.cap("pause"), loc.t("key.pause"), 0.65]])
	hint.show_rows(rows)
	hint.position = Vector2((room.x - hint.size.x) * 0.5, room.y - hint.size.y - 18)
	var lrow := line.current_lesson()
	var ltext := loc.t(str(lrow.get("text", "")), {}, keys.cap) if not lrow.is_empty() else ""
	lesson_card.present(lrow, ltext, keys.cap, keys.cap("use"), loc.t("hud.hide_tips"))
	lesson_card.position = Vector2(room.x - lesson_card.size.x - 18, 18)
	var goal_marks := []
	var step := line.current_step()
	if not line.blocked() and not step.is_empty():
		if not line.is_open():
			goal_marks.append({"at": place_point("clock_bench") + Vector3.UP * 1.4, "key": keys.cap("use"), "label": loc.t("spot.wait_bench", {"hour": _open_hour_text()}), "near": 1.0})
		elif step.has("mark"):
			var mk: Dictionary = step.mark
			var at: Vector3 = cast_nodes[mk.who].global_position + Vector3.UP * 1.85 if mk.has("who") and cast_nodes.has(mk.who) else place_point(mk.get("place", "")) + Vector3.UP * 1.5
			goal_marks.append({"at": at, "key": keys.cap("use"), "label": loc.t(str(step.get("label", step.get("text", "")))), "near": 1.0 if walker.body.distance_to(at) < 12.0 else 0.5})
	marks.taken = [hint.get_rect()] + ([lesson_card.get_rect()] if lesson_card.visible else [])
	marks.show_marks(camera, goal_marks)


func _sync_subtitle() -> void:
	if not bool(settings.of("subtitles")) or cinema.words == "":
		_clear_subtitle()
		return
	var who_name := loc.t(cinema.speaker) if cinema.speaker != "" else ""
	var text := "%s: %s" % [who_name, cinema.words] if who_name != "" else cinema.words
	var key := "%s|%s|%s" % [text, settings.of("subtitle_size"), settings.of("subtitle_ground")]
	if key == _sub_key: return
	_sub_key = key
	_clear_subtitle(false)
	var room := get_viewport().get_visible_rect().size
	var unit := maxf(1.0, minf(room.x / 1280.0, room.y / 720.0))
	var panel := Look.subtitle(text, unit, float(settings.of("subtitle_size")), float(settings.of("subtitle_ground")))
	panel.custom_minimum_size.x = minf(840.0 * unit, room.x - 160.0)
	subtitle_box.add_child(panel)


func _clear_subtitle(reset_key := true) -> void:
	if reset_key: _sub_key = ""
	for ch in subtitle_box.get_children(): ch.queue_free()


func snapshot() -> Dictionary:
	var cur := line.current_stop()
	return {"line": line.snapshot(), "regard": regard_state.duplicate(true), "schedule": schedule.snapshot(),
		"clock": {"day": clock.day, "hour": clock.hour}, "clock_text": clock.words(),
		"stop_name": str(cur.get("name", "card.end_title")),
		"player": {"at": [walker.body.x, walker.body.y, walker.body.z], "yaw": player.rotation.y},
		"moved": moved, "finished": finished}


func restore(data: Dictionary) -> void:
	if data.is_empty(): return
	_clear_overlays()
	clock.day = int(data.get("clock", {}).get("day", 0))
	clock.hour = float(data.get("clock", {}).get("hour", place.hour))
	var p: Dictionary = data.get("player", {})
	walker.place(_vec(p.at) if p.has("at") else _vec(place.start.at))
	player.position = walker.body
	player.rotation.y = float(p.get("yaw", place.start.yaw))
	player.reset()
	moved = bool(data.get("moved", false))
	finished = bool(data.get("finished", false))
	regard_state.clear()
	regard_state.merge(data.get("regard", {}).duplicate(true), true)
	regard = Regard.circle(regard_rules, regard_state)
	regard.bind_line(line)
	schedule.restore(data.get("schedule", {}))
	line.restore(data.get("line", {}))
	started = true
	menu.shut()
	_sync_light(true)
	_sync_cast(0.0)
	presenting.go_on(true)
	step_world(0.016)


func save_slot(slot: String) -> bool:
	var ok := keep.write(slot, snapshot())
	_notice(loc.t("hud.saved") if ok else loc.saving(keep.trouble))
	return ok


func load_slot(slot: String) -> bool:
	var data := keep.read(slot, {"line": {}, "regard": {}, "schedule": {},
		"clock": {"day": 0, "hour": float(place.hour)}, "player": {"at": place.start.at, "yaw": float(place.start.yaw)}})
	if data.is_empty(): return false
	var at: Array = data.player.at
	if data.line.is_empty() or at.size() != 3 or not at.all(func(v): return (v is float or v is int) and is_finite(v)):
		keep.refuse(slot, Keep.SHUT)
		_notice(loc.saving(keep.trouble))
		return false
	restore(data)
	_notice(loc.t("hud.loaded"))
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and started and keep: save_slot("auto")


func capture(folder: String) -> void:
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
	wait_to_open()
	clock.advance_hours(0.5)
	_sync_light(true)
	walker.place(Vector3(1.2, 0.0, -1.2))
	player.position = walker.body
	player.rotation.y = 0.45
	view.yaw = 0.45
	step_world(0.05)
	await shot.call("08_evening_sunset")
	print("8 story views in %s" % folder)
	get_tree().quit()
