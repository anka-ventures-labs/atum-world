extends SceneTree
# The screens of a story game in two invented games, by synthetic keys, mouse, fingers and gamepad.
#   godot --headless --path . --script tests/anka_screens.gd -- FOLDER            checks, with saves in FOLDER
#   godot --path . --script tests/anka_screens.gd -- --pictures FOLDER            every screen in both looks at the sizes of PICTURES, to be looked at. --only choice,card-passes, --at 1280x720

const Games := preload("res://tests/anka_screens_games.gd")
const Look := preload("res://addons/anka_world/interface/look.gd")
const Words := preload("res://addons/anka_world/interface/words.gd")
const Screen := preload("res://addons/anka_world/interface/screen.gd")
const Choice := preload("res://addons/anka_world/interface/choice.gd")
const StoryCard := preload("res://addons/anka_world/interface/story_card.gd")
const Paper := preload("res://addons/anka_world/interface/paper.gd")
const Menu := preload("res://addons/anka_world/interface/menu.gd")
const SettingsScreen := preload("res://addons/anka_world/interface/settings_screen.gd")
const Settings := preload("res://addons/anka_world/interface/settings.gd")
const Leaf := preload("res://addons/anka_world/interface/leaf.gd")
const Presenting := preload("res://addons/anka_world/interface/presenting.gd")
const Line := preload("res://addons/anka_world/journey/line.gd")
const Keep := preload("res://addons/anka_world/interface/keep.gd")

# A phone that lies on its side, with a notch at the left and the bar of the system below.
const NOTCH := Vector4(47, 0, 47, 21)
# What the pictures are drawn at: pixels, a notch in pixels and pixels of a point. A laptop, a wide screen, a television, a phone either way and the smallest window.
const PICTURES := [[Vector2i(1280, 720), Vector4.ZERO, 1.0], [Vector2i(2560, 1080), Vector4.ZERO, 1.0], [Vector2i(1920, 1080), Vector4.ZERO, 1.0], [Vector2i(844, 390), NOTCH, 1.0], [Vector2i(780, 1688), Vector4(0, 94, 0, 68), 2.0],
	[Vector2i(390, 844), Vector4.ZERO, 2.0]]
# Points across and down, and what a notch and the bar of the system take, in points: a laptop, a wide screen, a phone either way, a tablet that stands, and a window as small as a desktop allows.
const SHAPES := [[Vector2(1280, 720), Vector4.ZERO], [Vector2(2560, 1080), Vector4.ZERO], [Vector2(844, 390), NOTCH], [Vector2(390, 844), Vector4(0, 47, 0, 34)],
	[Vector2(768, 1024), Vector4(0, 24, 0, 20)], [Vector2(195, 422), Vector4.ZERO]]


# The place behind the screens, painted out of a few shapes.
class Place extends Control:
	var night := false
	func _init(at_night: bool) -> void:
		night = at_night
		mouse_filter = MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var s := size
		var band := func(from: float, to: float, a: Color, b: Color) -> void:
			draw_polygon(PackedVector2Array([Vector2(0, from * s.y), Vector2(s.x, from * s.y), Vector2(s.x, to * s.y), Vector2(0, to * s.y)]), PackedColorArray([a, a, b, b]))
		if night:
			band.call(0.0, 1.0, Color("0b1626"), Color("2b4150"))
			for i in 90: draw_circle(Vector2(fposmod(i * 0.6180339, 1.0) * s.x, fposmod(i * 0.381, 0.5) * s.y), s.y * 0.0012 * (1 + i % 3), Color(1, 1, 1, 0.7))
			for ridge in 3:
				var points := PackedVector2Array([Vector2(0, s.y)])
				for i in 41: points.append(Vector2(i / 40.0 * s.x, s.y * (0.52 + ridge * 0.14 + 0.07 * sin(i * 0.7 + ridge * 2.0) + 0.04 * sin(i * 1.9 + ridge))))
				points.append(s)
				draw_colored_polygon(points, Color("1b2c38").darkened(ridge * 0.28))
			draw_circle(s * Vector2(0.7, 0.47), s.y * 0.035, Color(1, 0.75, 0.3, 0.25))
			draw_circle(s * Vector2(0.7, 0.47), s.y * 0.008, Color("ffdf9a"))
			return
		band.call(0.0, 0.5, Color("6fc3ee"), Color("d9f1f7"))
		band.call(0.5, 0.72, Color("2f9fb8"), Color("8fdccf"))
		band.call(0.72, 1.0, Color("f7e2b4"), Color("e9c98c"))
		draw_circle(s * Vector2(0.8, 0.17), s.y * 0.07, Color("fff6d0"))
		draw_rect(Rect2(s.x * 0.62, s.y * 0.56, s.y * 0.16, s.y * 0.22), Color("2c6fa8"))
		draw_colored_polygon(PackedVector2Array([Vector2(s.x * 0.62 - s.y * 0.02, s.y * 0.56), Vector2(s.x * 0.62 + s.y * 0.08, s.y * 0.48), Vector2(s.x * 0.62 + s.y * 0.18, s.y * 0.56)]), Color("f4f0e6"))


# Somebody to dress: what a game would show as a person in a viewport of its own.
class Figure extends Control:
	var coat := Color("27457c")
	var turned := 0.0
	func _draw() -> void:
		var s := Vector2(minf(size.x, size.y * 0.62), size.y)
		var at := Vector2((size.x - s.x) * 0.5, 0)
		var side := cos(turned * TAU / 360.0) * 0.35 + 0.65
		var skin := Color("c98f67")
		for leg in [-1, 1]: draw_rect(Rect2(at + s * Vector2(0.5 + leg * 0.09 * side - 0.05, 0.6), s * Vector2(0.1, 0.36)), Color("2a3340"))
		draw_colored_polygon(PackedVector2Array([at + s * Vector2(0.5 - 0.2 * side, 0.3), at + s * Vector2(0.5 + 0.2 * side, 0.3), at + s * Vector2(0.5 + 0.17 * side, 0.64), at + s * Vector2(0.5 - 0.17 * side, 0.64)]), coat)
		for arm in [-1, 1]: draw_line(at + s * Vector2(0.5 + arm * 0.2 * side, 0.33), at + s * Vector2(0.5 + arm * 0.27 * side, 0.6), coat.darkened(0.15), s.x * 0.09, true)
		draw_circle(at + s * Vector2(0.5, 0.18), s.x * 0.13, skin, true, -1.0, true)
		draw_circle(at + s * Vector2(0.5, 0.15), s.x * 0.135, Color("3a2418"), true, -1.0, true)
		if side > 0.4: draw_circle(at + s * Vector2(0.5, 0.2), s.x * 0.11, skin, true, -1.0, true)


var failed := 0
var did := 0
var mice := 0


func check(good: bool, what: String) -> void:
	did += 1
	if good: return
	failed += 1
	printerr("FAIL: ", what)


func _initialize() -> void: run.call_deferred(OS.get_cmdline_user_args())


func frames(many := 2) -> void: for i in many: await process_frame


func run(args: PackedStringArray) -> void:
	for bus in ["Sea", "Talk"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	if "--pictures" in args:
		await pictures(args[args.find("--pictures") + 1], args[args.find("--only") + 1] if "--only" in args else "", args[args.find("--at") + 1] if "--at" in args else "")
		print("%d pictures drawn, %d of them bad" % [did, failed])
		quit(mini(failed, 1))
		return
	await run_checks(args[0] if args else OS.get_user_data_dir().path_join("anka_screens"), args.slice(1))
	if mice: print("The mouse was held and given back %d times" % mice)
	else: print("Without a display nobody can hold the mouse: that it is given back was not checked")
	if failed == 0: print("ANKA SCREENS OK: %d checks" % did)
	quit(mini(failed, 1))


# --- pictures

func view(size: Vector2i, night: bool) -> SubViewport:
	var out := SubViewport.new()
	out.size = size
	out.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(out)
	var place := Place.new(night)
	out.add_child(place)
	place.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return out


func photo_of(night: bool) -> Texture2D:
	var from := view(Vector2i(960, 640), night)
	await frames(3)
	var image := shown(from)
	image.generate_mipmaps()
	from.queue_free()
	return ImageTexture.create_from_image(image)


# A window that is covered, or on a display that sleeps, is not drawn, while the game runs on. Without the
# forced draw the picture is black or an earlier one, without an error.
static func shown(from: SubViewport) -> Image:
	RenderingServer.force_draw(false)
	return from.get_texture().get_image()


static func small(from: Image) -> PackedByteArray:
	var out: Image = from.duplicate()
	out.convert(Image.FORMAT_RGB8)
	out.resize(64, 36, Image.INTERPOLATE_BILINEAR)
	return out.get_data()


static func apart(a: PackedByteArray, b: PackedByteArray) -> float:
	var far := 0
	for i in a.size(): if absi(a[i] - b[i]) > 6: far += 1
	return far / float(a.size())


func pictures(folder: String, only: String, at := "") -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	print("Drawn by ", RenderingServer.get_video_adapter_name(), " with ", RenderingServer.get_current_rendering_method())
	for which in ["beach", "mountain"]:
		var night: bool = which == "mountain"
		var photo := await photo_of(night)
		for shape in PICTURES:
			var size: Vector2i = shape[0]
			if at and at != "%dx%d" % [size.x, size.y]: continue
			var game := Games.new(which)
			game.settings.put("text_scale", Games.SCALE[which])
			var keep := Keep.new(folder.path_join("saves/%s/game" % which))
			for slot in ["auto", "1"]: keep.write(slot, {"at": slot})
			var on := view(size, night)
			await frames(3)
			var bare := small(shown(on))
			Screen.insets = shape[1]
			Screen.density = shape[2]
			var shots := {
				"choice": func(one) -> void: one.ask(game.question(12.0)),
				"card": func(one) -> void: one.show_card(game.card()),
				"card-short": func(one) -> void: one.show_card(game.card("new")),
				"card-act": func(one) -> void: one.show_card(game.card("act")),
				"paper-photo": func(one) -> void: one.hold(game.paper(photo)),
				"paper-letter": func(one) -> void:
					one.hold(game.paper(photo))
					one.turn(1),
				"paper-ticket": func(one) -> void:
					one.hold(game.paper(photo))
					one.turn(2),
				"paper-text": func(one) -> void:
					one.hold(game.paper(photo))
					one.turn(1)
					one.plain(true),
				"menu-title": func(one) -> void: one.open("title"),
				"menu-pause": func(one) -> void: one.open("pause"),
				"menu-confirm": func(one) -> void:
					one.open("pause")
					one.sure(func() -> void: pass),
				"menu-chapters": func(one) -> void:
					one.open("title")
					one.go("chapters"),
				"menu-load": func(one) -> void:
					one.open("pause")
					one.go("load"),
				"menu-save": func(one) -> void:
					one.open("pause")
					one.go("save"),
				"menu-credits": func(one) -> void:
					one.open("title")
					one.go("credits"),
				"choice-many": func(one) -> void: one.ask(game.order()),
				"choice-late": func(one) -> void:
					one.ask(game.order(12.0))
					one._left = 4.4,
				"card-passes": func(one) -> void: one.show_card(game.prize(photo)),
				"card-strip": func(one) -> void: one.show_card({"kicker": "done", "title": "done.title", "passes": 9.0, "accent": Look.danger, "least": 3.0}),
				"paper-chat": func(one) -> void:
					one.hold(game.sheets(photo))
					for i in 2: one._arrive(),
				"paper-form": func(one) -> void:
					one.hold(game.sheets(photo))
					one.turn(1),
				"paper-table": func(one) -> void:
					one.hold(game.sheets(photo))
					one.turn(2),
				"paper-badge": func(one) -> void:
					one.hold(game.sheets(photo))
					one.turn(3),
				"paper-ruled": func(one) -> void:
					one.hold(game.sheets(photo))
					one.turn(4),
				"menu-composed": func(one) -> void:
					one.pages.merge(game.own_pages(Figure.new(), photo), true)
					one.open("title"),
				"menu-figure": func(one) -> void:
					one.pages.merge(game.own_pages(Figure.new(), photo), true)
					one.open("title")
					one.go("new"),
				"menu-name": func(one) -> void:
					one.pages.merge(game.own_pages(Figure.new(), photo), true)
					one.open("title")
					one.go("new")
					one._written.name.line.text = "Inès" if not night else "Sáu"
					one.put("name", one._written.name.line.text)
					one._written.name.line.edit()
					one._written.name.line.caret_column = 4,
				"menu-train": func(one) -> void:
					one.pages.merge(game.own_pages(Figure.new(), photo), true)
					one.open("title")
					one.go("train"),
				"settings-picture": func(one) -> void: one.open("picture"),
				"settings-sound": func(one) -> void: one.open("sound"),
				"settings-words": func(one) -> void: one.open("words"),
				"settings-motion": func(one) -> void: one.open("motion"),
				"settings-keys": func(one) -> void: one.open("keys"),
				"settings-listen": func(one) -> void:
					one.open("keys")
					one._hear("use", "key:0"),
			}
			for shot in shots:
				if only and not Array(only.split(",")).any(func(one): return shot.begins_with(one) or (which + "-" + shot).begins_with(one)): continue
				var one: Control = {"choice": Choice, "card": StoryCard, "paper": Paper, "menu": Menu, "settings": SettingsScreen}[shot.get_slice("-", 0)].new()
				on.add_child(one)
				one.loc = game.loc
				if one is Menu:
					var other := SettingsScreen.new()
					other.settings = game.settings
					one.pages = game.pages(keep, photo, other)
					one.title = "game"
					one.line = "line"
					one.tree_exited.connect(other.queue_free)
				if one is SettingsScreen: one.settings = game.settings
				# As the settings of a game do it, with the gamepad of the player in the night.
				if night: one.keys.notice(pad_event(JOY_BUTTON_RIGHT_STICK, true))
				shots[shot].call(one)
				if shot == "settings-words": one.part("subtitle_size").grab_focus()
				if shot == "settings-sound": one.part("volume.Sea").grab_focus()
				# By the clock: a fast machine runs many frames before a screen has faded in.
				await wait(0.6)
				var image := shown(on)
				var got := small(image)
				var of := "%s-%s-%dx%d" % [which, shot, size.x, size.y]
				var blank := got.duplicate()
				blank.fill(got[0])
				check(apart(got, blank) > 0.02 and apart(got, bare) > 0.02, of + " shows no screen. Is the display asleep?")
				image.save_png(folder.path_join(of + ".png"))
				one.queue_free()
				for more in on.get_children(): if more is Screen: more.queue_free()
				await frames(2)
			on.queue_free()
			await frames(2)
	Screen.insets = null
	Screen.density = 0.0


# --- hands

func pad_event(button: int, down: bool) -> InputEventJoypadButton:
	var out := InputEventJoypadButton.new()
	out.button_index = button
	out.pressed = down
	return out


func move(to: Vector2, by := Vector2(3, 0)) -> void:
	var out := InputEventMouseMotion.new()
	out.position = to
	out.global_position = to
	out.relative = by
	send(out)


func mouse(at: Vector2, down: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var out := InputEventMouseButton.new()
	out.position = at
	out.global_position = at
	out.button_index = button
	out.pressed = down
	out.button_mask = MOUSE_BUTTON_MASK_LEFT if down and button == MOUSE_BUTTON_LEFT else 0
	send(out)


func click(on: Control) -> void:
	var at := on.get_global_rect().get_center()
	move(at)
	mouse(at, true)
	await process_frame
	mouse(at, false)
	await process_frame


func finger(at: Vector2, down: bool, index := 0) -> void:
	var out := InputEventScreenTouch.new()
	out.position = at
	out.pressed = down
	out.index = index
	send(out)


func tap(on: Control) -> void:
	finger(on.get_global_rect().get_center(), true)
	await process_frame
	finger(on.get_global_rect().get_center(), false)
	await process_frame


func key_event(code: int, down: bool) -> InputEventKey:
	var out := InputEventKey.new()
	out.keycode = code as Key
	out.physical_keycode = code as Key
	out.pressed = down
	return out


func key(code: int) -> void:
	send(key_event(code, true))
	await process_frame
	send(key_event(code, false))
	await process_frame


func pad(button: int) -> void:
	send(pad_event(button, true))
	await process_frame
	send(pad_event(button, false))
	await process_frame


func stick(axis: int, value: float) -> void:
	var out := InputEventJoypadMotion.new()
	out.axis = axis as JoyAxis
	out.axis_value = value
	send(out)


func send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


# --- checks

var stage: Control
var hud: Button


# `only` names some of the parts, such as ["mountain", "papers"], for whoever works on one of them.
func run_checks(work: String, only: PackedStringArray) -> void:
	root.size = Vector2i(1280, 720)
	table()
	var loose := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var looks := {}
	for which in ["beach", "mountain"]:
		if which not in only and ("beach" in only or "mountain" in only): continue
		var game := Games.new(which)
		stage = Control.new()
		root.add_child(stage)
		stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# A button of the game's own behind everything, which has the focus and must get it back.
		hud = Button.new()
		hud.position = Vector2(600, 20)
		hud.size = Vector2(200, 50)
		stage.add_child(hud)
		await frames()
		hud.grab_focus()
		var keep := Keep.new(work.path_join("screens-%s/game" % which), 2)
		looks[which] = Look.theme(1.0).get_color("font_color", "Title")
		var parts := {"orders": orders.bind(game), "passing": passing.bind(game), "own_queue": own_queue.bind(game), "sheets": sheets.bind(game), "making": making.bind(game, keep), "choices": choices.bind(game), "cards": cards.bind(game), "queue": queue.bind(game), "papers": papers.bind(game), "menus": menus.bind(game, keep), "settings_rows": settings_rows.bind(game),
			"settings_page": settings_page.bind(game), "bindings": bindings.bind(game), "everywhere": everywhere.bind(game, keep, only)}
		for part in parts:
			if part not in only and parts.keys().any(func(p): return p in only): continue
			var began := Time.get_ticks_msec()
			await parts[part].call()
			if only: print("  %s %s: %d ms" % [which, part, Time.get_ticks_msec() - began])
		stage.queue_free()
		await frames()
		check(not paused and not Screen.any_open(), which + ": something is still open or held at the end")
	var left := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - loose
	check(left <= 0, "%d nodes are left over that nobody frees" % left)
	check(looks.size() < 2 or looks.beach != looks.mountain, "two games have the same look")


# The table is the only one, whole, and every word in it is said somewhere.
func table() -> void:
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/anka_screens_words.json"))
	var code := ""
	for file in ["screen", "choice", "story_card", "paper", "leaf", "menu", "settings", "settings_screen", "touch", "touch_arrange", "journal"]: code += FileAccess.get_file_as_string("res://addons/anka_world/interface/%s.gd" % file)
	for key_ in Words.WORDS:
		for lang in words: check(words[lang].has(key_), "words: %s has nothing for %s" % [lang, key_])
		var made: bool = key_.begins_with("ui.menu.") or key_.begins_with("ui.journal.") or key_.begins_with("ui.set.")
		check(made or code.contains('"%s"' % key_), "words: nobody says " + key_)
	check(Words.say(null, "ui.slot.name", {"n": 2}) == "Slot 2", "words: a default with a number")
	check(Words.say(null, {"en": "Yes", "fr": "Oui"}) == "Yes" and Words.say(null, "Plain") == "Plain" and Words.say(null, null) == "", "words: pairs, plain words and nothing")
	check(Words.say(null, func(): return "ui.back") == "Back", "words: asked at the moment")


func put(one: Control, game) -> Control:
	stage.add_child(one)
	one.loc = game.loc
	return one


func wait(seconds: float) -> void: await create_timer(seconds, true, false, true).timeout


# The focus is on something of this screen, and it can be seen.
func lit(one: Control, what: String) -> void:
	var on := root.gui_get_focus_owner()
	check(on != null and one.is_ancestor_of(on) and on.has_focus(true) and on.is_visible_in_tree(), what + ": the focus is lost or not to be seen")


func given_back(what: String) -> void:
	check(root.gui_get_focus_owner() == hud, what + ": the focus did not go back")
	check(not paused, what + ": the world stands still")


func choices(game) -> void:
	var of: String = game.name + " choice"
	var one: Choice = put(Choice.new(), game)
	var heard := []
	var refused := []
	one.chosen.connect(func(id: String, by: String) -> void: heard.append([id, by]))
	one.refused.connect(func(id: String) -> void: refused.append(id))
	for bad in [{}, {"options": [{"id": "a", "text": "a"}]}, {"options": [{"id": "a", "text": "a"}, {"id": "a", "text": "b"}]}, {"options": [{"id": "a", "text": "a", "shut": "x"}, {"id": "b", "text": "b", "shut": true}]},
			{"seconds": 3.0, "options": [{"id": "a", "text": "a"}, {"id": "b", "text": "b"}]}, {"seconds": 3.0, "otherwise": "b", "options": [{"id": "a", "text": "a"}, {"id": "b", "text": "b", "shut": true}]},
			{"way_out": "x", "options": []}, {"way_out": "x", "leave": "a", "options": [{"id": "a", "text": "a"}]}, {"options": [{"id": "", "text": "a"}, {"id": "b", "text": "b"}]}]:
		check(Choice.fault(bad) != "", of + ": a question that cannot be asked passes")
	check(Choice.fault(game.question(5.0)) == "", of + ": a good question does not pass")
	# A key that was meant for the talk before it.
	one.ask(game.question())
	check(paused, of + ": the world goes on behind it")
	lit(one, of)
	await key(KEY_ENTER)
	await key(KEY_1)
	check(heard.is_empty() and one.is_open(), of + ": answered by the key before it")
	# A thumb that still strikes needs longer, in real time: here at the end of a fight in slow motion.
	Engine.time_scale = 0.1
	check(one.settles > one.guard, of + ": a finger has no more time than a key")
	one.settles = 30.0
	one._age = one.guard + 0.01
	await tap(one.part("a"))
	check(heard.is_empty() and one.is_open(), of + ": answered by the finger of the fight before it")
	var strikes := one.part("a").get_global_rect().get_center()
	finger(strikes, true)
	one._age = one.settles + 0.01
	finger(strikes, false)
	check(heard.is_empty() and one.is_open(), of + ": a tap that began too early answered on release")
	one.settles = one._age + 0.3
	await wait(0.35)
	check(not one.early(), of + ": slow motion holds it up")
	Engine.time_scale = 1.0
	await mouse(Vector2(2, 2), true)
	await mouse(Vector2(2, 2), false)
	one.guard = 0.0
	one.settles = 0.0
	for id in ["ask", "a", "b", "b.shut", "c", "d"]: check(one.text.contains(game.loc.t(id)), "%s: %s is not to be read" % [of, id])
	# Keys alone. The second is shut, can be read, and cannot be chosen.
	check(one.focused() == "a", of + ": begins at " + one.focused())
	await key(KEY_UP)
	check(one.focused() == "a", of + ": up from the first left the screen")
	lit(one, of + " up")
	# Not even for a moment, in which Enter would press it.
	hud.grab_focus()
	check(one.focused() == "a", of + ": the focus was let out")
	await key(KEY_DOWN)
	check(one.focused() == "b", of + ": down")
	await key(KEY_ENTER)
	await key(KEY_2)
	check(refused == ["b", "b"] and heard.is_empty(), of + ": a shut answer")
	await key(KEY_ESCAPE)
	check(one.is_open(), of + ": Escape left a question that has no way out")
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(heard == [["c", "player"]], of + ": by keys %s" % [heard])
	given_back(of)
	# The world that stood still before stays so.
	paused = true
	one.ask(game.question())
	await key(KEY_4)
	check(heard.back() == ["d", "player"] and paused, of + ": by number, or it let go what somebody else held")
	paused = false
	# A gamepad alone, and what it is told.
	one.ask(game.question().merged({"leave": "c"}))
	await frames()
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(one.focused() == "c" and one.keys.using_pad(), of + ": cross of a gamepad, at " + one.focused())
	lit(one, of + " gamepad")
	await pad(JOY_BUTTON_A)
	check(heard.size() == 3 and heard.back() == ["c", "player"], of + ": by gamepad")
	one.ask(game.question().merged({"leave": "d"}))
	await pad(JOY_BUTTON_B)
	check(heard.back() == ["d", "left"], of + ": left by gamepad")
	# Mouse and finger.
	one.ask(game.question())
	await frames()
	move(one.part("d").get_global_rect().get_center())
	await frames()
	check(one.focused() == "d", of + ": the focus does not follow the mouse")
	lit(one, of + " mouse")
	mouse(Vector2(4, 4), true)
	mouse(Vector2(4, 4), false)
	await frames()
	check(one.is_open(), of + ": a click beside it")
	lit(one, of + " after a click beside it")
	await click(one.part("a"))
	check(heard.back() == ["a", "player"], of + ": by mouse")
	one.ask(game.question())
	await frames()
	# A finger puts the focus there without a light. Twice, for the first one builds the caps anew.
	for i in 2: await tap(one.part("b"))
	await frames()
	lit(one, of + " finger")
	await tap(one.part("c"))
	check(heard.back() == ["c", "player"], of + ": by finger")
	# Time. It waits under a menu, a setting lengthens it, and one without a limit has none.
	one.ask(game.question(5.0))
	var over := put(Menu.new(), game)
	over.pages = {"pause": {"rows": ["resume", "quit"]}}
	over.open("pause")
	await frames()
	var before := one.left()
	await frames(5)
	check(one.left() == before, of + ": its clock runs under a menu")
	await key(KEY_ESCAPE)
	check(not over.is_open() and one.is_open() and one.focused() == "a" and paused, of + ": after the menu over it")
	lit(one, of + " after the menu")
	over.queue_free()
	await frames(3)
	check(one.left() < before, of + ": its clock stands")
	one._tick(one.left() + 0.1)
	check(heard.back() == ["c", "time"], of + ": when time is over %s" % [heard.back()])
	Choice.patience = 2.0
	one.ask(game.question(5.0))
	check(is_equal_approx(one.left(), 10.0), of + ": twice the time")
	Choice.patience = 0.0
	one.ask(game.question(5.0))
	check(one.left() == INF, of + ": no limit")
	one.ask(game.question(5.0).merged({"strict": true}))
	check(one.left() == 5.0, of + ": a strict limit is a limit")
	Choice.patience = 1.0
	# Another language while it is open, at the same place.
	one.part("d").grab_focus()
	game.loc.set_language("en")
	await frames()
	check(one.focused() == "d" and not one.text.contains("ui."), of + ": the language changed")
	var said: String = one.text
	game.loc.set_language(Games.LANGUAGE[game.name])
	await frames()
	check(one.text != said and one.text.contains(game.loc.t("a")), of + ": the language did not change what is open")
	# Torn out with everything.
	one.queue_free()
	await frames()
	given_back(of + " freed")
	await held_mouse(game, of)
	# A game that goes on behind it, and does not hear the keys all the same.
	var ears := Ears.new()
	stage.add_child(ears)
	one = put(Choice.new(), game)
	one.holds = false
	one.ask(game.question())
	await key(KEY_W)
	check(not paused and ears.heard == 0, of + ": held, or the world heard %d keys" % ears.heard)
	one.shut()
	await key(KEY_W)
	check(ears.heard == 1, of + ": the world is deaf afterwards")
	ears.queue_free()
	one.queue_free()


# A mouse that looks around is let go for the screens, and held again after the last of them, in whatever order they close.
func held_mouse(game, of: String) -> void:
	for mode in [Input.MOUSE_MODE_CAPTURED, Input.MOUSE_MODE_HIDDEN]:
		Input.mouse_mode = mode
		if Input.mouse_mode != mode: continue
		mice += 1
		var two: Array = [put(Choice.new(), game), put(Choice.new(), game)]
		for each in two: each.ask(game.question())
		await frames()
		check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, of + ": nobody can see the mouse")
		two[0].shut()
		check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, of + ": the mouse goes while a screen is open")
		two[1].shut()
		check(Input.mouse_mode == mode, of + ": the mouse is not given back as it was, %d" % Input.mouse_mode)
		for each in two: each.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await frames()


class Ears extends Node:
	var heard := 0
	func _unhandled_input(event: InputEvent) -> void: if event is InputEventKey and event.pressed: heard += 1


func cards(game) -> void:
	var of: String = game.name + " card"
	var one: StoryCard = put(StoryCard.new(), game)
	var gone := []
	one.dismissed.connect(func(card: Dictionary) -> void: gone.append(card.title))
	one.show_card(game.card())
	one.show_card(game.card("act"))
	one.show_card(game.card("new"))
	check(one.text.contains(game.loc.t("done.title")) and one.text.contains(game.loc.t("done.note")) and one.text.contains("4:10") and paused, of + ": what it says")
	await key(KEY_ENTER)
	check(gone.is_empty(), of + ": gone by the key before it")
	one.guard = 0.0
	one.settles = 0.0
	lit(one, of)
	await key(KEY_ENTER)
	check(gone == ["done.title"] and one.text.contains(game.loc.t("act.title")), of + ": the second comes after the first %s" % [gone])
	lit(one, of + " second")
	await pad(JOY_BUTTON_A)
	# A short one takes neither the keys nor the time.
	check(gone.size() == 2 and one.visible and not paused and not one.is_open() and root.gui_get_focus_owner() == hud, of + ": a short one is no more than a strip")
	one._left = 0.01
	await frames(4)
	check(gone.size() == 3 and not one.visible, of + ": a short one goes by itself")
	one.show_card(game.card("new"))
	await frames()
	await click(one.get_child(0).get_child(0))
	check(gone.size() == 4, of + ": a short one goes by a click")
	given_back(of)
	# Another one that comes does not lengthen the one that is there.
	one.show_card(game.card("new"))
	one._left = 0.5
	one.show_card(game.card("new"))
	check(one._left <= 0.5, of + ": the next one starts the time of this one again")
	one.drop()
	one.show_card(game.card())
	one.show_card(game.card())
	one.drop()
	check(gone.size() == 4 and one.showing().is_empty() and not one.visible, of + ": dropped")
	given_back(of + " dropped")
	one.queue_free()


# Six answers and ten, a row that is none of them, and what whoever asked is told.
func orders(game) -> void:
	var of: String = game.name + " order"
	var one: Choice = put(Choice.new(), game)
	one.guard = 0.0
	one.settles = 0.0
	var told := []
	var heard := []
	var seconds := []
	one.chosen.connect(func(id: String, by: String) -> void: heard.append([id, by]))
	one.second_left.connect(func(n: int) -> void: seconds.append(n))
	var ask := func(question: Dictionary) -> void: told.append(await one.ask_for(question))
	ask.call(game.order())
	await frames()
	check(one.focused() == "o1" and one.part("way_out") != null and one.text.contains(game.loc.t("o.leave")) and told.is_empty(), of + ": six answers beside a way out")
	lit(one, of)
	await key(KEY_6)
	check(told.size() == 1 and told[0].id == "o6" and told[0].i == 5 and told[0].by == "player" and told[0].left == INF, of + ": the sixth by its number, %s" % [told])
	# Down through all of them to the way out, which is always in sight.
	ask.call(game.order())
	await frames()
	for i in one._now.options.size(): await key(KEY_DOWN)
	check(one.focused() == "way_out", of + ": down from the last is the way out, at " + one.focused())
	lit(one, of + " way out")
	await key(KEY_ENTER)
	check(told.size() == 2 and told[1] == {"id": "", "i": -1, "by": "left", "left": INF} and heard.back() == ["", "left"], of + ": the way out is an answer, %s" % [told.back()])
	ask.call(game.order(8.0))
	await pad(JOY_BUTTON_B)
	check(told.size() == 3 and told[2].by == "left" and told[2].left > 7.0, of + ": left by gamepad with a limit, %s" % [told.back()])
	# By mouse and by finger.
	ask.call(game.order())
	await frames()
	await click(one.part("way_out"))
	ask.call(game.order())
	await frames(3)
	for i in 2: if one.is_open(): await tap(one.part("way_out"))
	check(told.size() == 5 and told[3].by == "left" and told[4].by == "left", of + ": the way out by mouse and by finger, %s" % [told.size()])
	# Too slow is neither an answer nor a cancel. The limit is seen and read out.
	ask.call(game.order(12.0))
	await frames()
	var name_at_first: String = one._clock.accessibility_name
	check(name_at_first == game.loc.t("ui.choice.left").format({"n": 12}) and one._clock.accessibility_live == AccessibilityServer.LIVE_ASSERTIVE and one._clock.text == game.loc.t("ui.choice.time").format({"n": 12}), of + ": the limit is not read out, “%s”" % name_at_first)
	var calm: Color = one._clock.get_theme_color("font_color")
	one._tick(4.0)
	check(one._clock.accessibility_name == name_at_first, of + ": it reads out every second")
	one._tick(3.5)
	check(one._clock.accessibility_name.contains("5") and one._clock.get_theme_color("font_color") != calm, of + ": nobody is told that time is nearly over, “%s”" % one._clock.accessibility_name)
	one._tick(9.0)
	check(told.size() == 6 and told[5].id == "" and told[5].by == "time" and told[5].left == 0.0 and heard.back() == ["", "time"] and seconds.size() >= 2, of + ": too slow, %s" % [told.back()])
	# Whoever waits is told as well when the game closes it, or asks over it, and nobody gets the answer of another question.
	ask.call(game.order())
	var chosen_before := heard.size()
	one.shut()
	check(told.size() == 7 and told[6].by == "shut" and heard.size() == chosen_before, of + ": closed by the game, %s" % [told.back()])
	ask.call(game.order())
	ask.call(game.question())
	check(told.size() == 8 and told[7].by == "shut" and one.is_open(), of + ": another question over it, %s" % [told.back()])
	await key(KEY_4)
	check(told.size() == 9 and told[8].id == "d", of + ": the second one is answered, %s" % [told.back()])
	# The next question asked by whoever hears of the last.
	var chain := func() -> void:
		told.append(await one.ask_for(game.question()))
		told.append(await one.ask_for(game.order()))
	chain.call()
	await key(KEY_1)
	check(told.size() == 10 and one.is_open() and one.part("way_out") != null, of + ": one question after another")
	await key(KEY_ESCAPE)
	check(told.size() == 11 and told[10].by == "left", of + ": the second of two, %s" % [told.back()])
	ask.call({"options": []})
	check(told.size() == 12 and told[11].by == "fault", of + ": what cannot be asked")
	# All of them shut, and only the way out left.
	var none: Dictionary = game.order()
	for option in none.options: option.shut = true
	check(Choice.fault(none) == "" and one.ask(none), of + ": nothing to choose beside a way out")
	await frames()
	check(one.focused() == "way_out", of + ": begins at " + one.focused())
	one.shut()
	given_back(of)
	one.queue_free()


# A full card that goes by itself, and never under the eyes of somebody who still reads.
func passing(game) -> void:
	var of: String = game.name + " passing"
	var one: StoryCard = put(StoryCard.new(), game)
	var gone := []
	var came := []
	one.entered.connect(func(card: Dictionary) -> void: came.append(card.title))
	one.dismissed.connect(func(card: Dictionary) -> void: gone.append(card.title))
	var photo := ImageTexture.create_from_image(Image.create(30, 20, false, Image.FORMAT_RGB8))
	# One that says nothing of it waits, as ever, also with `seconds`.
	one.show_card(game.card().merged({"seconds": 0.1}))
	one._tick(60.0)
	check(one.is_open() and one.left() == INF, of + ": a card that should wait goes")
	one.drop()
	came.clear()
	one.show_card(game.prize(photo))
	await frames()
	check(one.text.contains(game.loc.t("got.paper")) and one.text.contains("12") and one.part("hold") != null and one.focused() == "go_on", of + ": what one got")
	check(one.left() > 2.0 + 60 / 18.0 and one.left() < 20.0, of + ": %.1f s to read it" % one.left())
	# It stands while a menu is over it.
	var over := put(Menu.new(), game)
	over.pages = {"pause": {"rows": ["resume", "quit"]}}
	over.open("pause")
	await frames()
	var before := one.left()
	await frames(5)
	check(one.left() == before, of + ": its time runs under a menu")
	over.shut()
	over.queue_free()
	one._tick(one.left() + 0.1)
	await frames()
	# The act comes at once after it, before anybody else's card, and whoever waits is told after the last.
	check(gone == ["done.title"] and one.showing().title == "act.title" and came == ["done.title", "act.title"] and one.busy(), of + ": the act after the mission %s %s" % [gone, came])
	one.drop()
	# Held by an arrow, by the button, by a tap on the words. A key of the game behind it holds nothing.
	for how in ["key", "button", "tap", "wheel"]:
		one.guard = 0.0
		one.settles = 0.0
		one.show_card(game.prize(photo))
		await frames(3)
		await key(KEY_W)
		check(is_finite(one.left()), of + ": a key of the game held it")
		match how:
			"key": await key(KEY_DOWN)
			"button": await click(one.part("hold"))
			"tap":
				finger(one._reader.get_global_rect().get_center(), true)
				await process_frame
				finger(one._reader.get_global_rect().get_center(), false)
			"wheel": mouse(one._reader.get_global_rect().get_center(), true, MOUSE_BUTTON_WHEEL_DOWN)
		await frames(3)
		one._tick(100.0)
		check(one.showing().get("title") == "done.title" and one.left() == INF and one.part("hold") == null and one.focused() == "go_on", "%s: not held by %s, %.1f at %s" % [of, how, one.left(), one.focused()])
		lit(one, of + " held by " + how)
		one.drop()
	await key(KEY_W)
	# The same setting as for a question: twice as long, or as long as it takes.
	one.show_card(game.prize(photo))
	var usual := one.left()
	one.drop()
	Choice.patience = 2.0
	one.show_card(game.prize(photo))
	check(is_equal_approx(one.left(), usual * 2.0), of + ": twice as long, %.1f" % one.left())
	one.drop()
	Choice.patience = 0.0
	one.show_card(game.prize(photo))
	await frames()
	check(one.left() == INF and one.part("hold") == null, of + ": no limit")
	one.drop()
	Choice.patience = 1.0
	# A game may ask for more time than it takes to read, and for less it gets no less.
	one.show_card(game.card().merged({"passes": 0.1}))
	check(one.left() > 5.0, of + ": %.1f s is too short to read it" % one.left())
	one.drop()
	one.show_card(game.card().merged({"passes": 30}))
	check(is_equal_approx(one.left(), 30.0), of + ": longer, %.1f" % one.left())
	one.drop()
	# A penalty cannot be pressed away, and it ends.
	gone.clear()
	one.show_card(game.card().merged({"least": 3.0, "then": func() -> Array: return [game.card("act"), {}]}))
	await key(KEY_ENTER)
	await key(KEY_ESCAPE)
	check(gone.is_empty() and one._go.modulate.a < 1.0, of + ": a penalty was pressed away")
	one._age = 3.1
	await frames()
	await key(KEY_ENTER)
	check(gone.size() == 1 and one.showing().title == "act.title", of + ": nobody gets out of a penalty")
	one.drop()
	given_back(of)
	one.queue_free()


# A story that keeps its own queue and has no signal, a film and an orbit that say only whether they still go on, and a second card behind the first.
func own_queue(game) -> void:
	var of: String = game.name + " own queue"
	var story := Story.new()
	var card: StoryCard = put(StoryCard.new(), game)
	card.guard = 0.0
	card.settles = 0.0
	var film := [false]
	var orbit := [0.0]
	var busy := [true]
	var log_ := []
	var presenting := Presenting.new(story, {
		"scene": {"show": func(entry: Dictionary) -> bool:
			film[0] = entry.id != "missing"
			return film[0], "while": func() -> bool: return film[0], "after": func() -> void: log_.append("camera back")},
		"stinger": {"show": func(_entry: Dictionary) -> void: orbit[0] = 1.0, "while": func() -> bool: return orbit[0] > 0.0},
		"card": {"show": func(_entry: Dictionary) -> void:
			card.show_card(game.card())
			card.show_card(game.card("act")), "while": card.busy}}, {"waits": func() -> bool: return busy[0]})
	presenting.began.connect(func(entry: Dictionary) -> void: log_.append("> " + entry.id))
	presenting.ended.connect(func(entry: Dictionary) -> void: log_.append("< " + entry.id))
	for one in [["scene", "film"], ["scene", "missing"], ["stinger", "round"], ["card", "won"], ["reward", "pay"]]: story.pending.append({"kind": one[0], "id": one[1], "token": one[0] + ":" + one[1]})
	var unknown := []
	presenting.unknown.connect(func(entry: Dictionary) -> void:
		unknown.append(entry.id)
		story.finish(entry.token))
	await frames(4)
	check(log_.is_empty() and presenting.showing().is_empty(), of + ": it begins in the middle of a fight")
	busy[0] = false
	await frames(4)
	check(log_ == ["> film"] and presenting.showing().id == "film", of + ": nobody looked at the queue %s" % [log_])
	# A save is read in the middle of the film. What ends then is the old film, and it pays nothing.
	presenting.cancel()
	busy[0] = true
	film[0] = false
	await frames(3)
	check(story.seen.is_empty(), of + ": the old film ended the new queue")
	busy[0] = false
	presenting.go_on(true)
	check(film[0] and log_ == ["> film", "> film"], of + ": shown again after a save %s" % [log_])
	film[0] = false
	await frames(4)
	check(story.seen == ["scene:film", "scene:missing"] and log_.slice(2, 7) == ["camera back", "< film", "> missing", "camera back", "< missing"] and orbit[0] == 1.0 and not card.busy(), of + ": after the film %s" % [log_])
	orbit[0] = 0.0
	await frames(4)
	check(card.showing().get("title") == "done.title", of + ": after the orbit")
	await key(KEY_ENTER)
	await frames(3)
	check(story.seen.size() == 3 and card.showing().get("title") == "act.title", of + ": the second card was not waited for")
	await key(KEY_ENTER)
	await frames(4)
	check(story.seen.size() == 5 and unknown == ["pay"] and story.pending.is_empty() and presenting.showing().is_empty(), of + ": all of them once %s" % [story.seen])
	# The same out of a few functions, and a signal with arguments of its own.
	var rows := [{"kind": "card", "id": "x", "token": "x", "data": game.card()}]
	var second := Presenting.new({"next": func() -> Dictionary: return rows[0] if rows else {}, "finish": func(_token: String) -> void: rows.pop_front()}, {"card": card.present}, {"told": [story.came]})
	await frames()
	await key(KEY_ENTER)
	check(rows.is_empty() and not card.busy(), of + ": a queue made of functions")
	rows.append({"kind": "card", "id": "y", "token": "y", "data": game.card()})
	await frames(3)
	check(not card.busy(), of + ": it asks although there is a signal")
	story.came.emit("something", 3)
	await frames(3)
	check(card.busy(), of + ": its own signal is not heard")
	await key(KEY_ENTER)
	# An entry that brings nothing to show does not hold the game.
	rows.append({"kind": "card", "id": "z", "token": "z"})
	story.came.emit("something", 4)
	await frames(4)
	check(rows.is_empty() and not card.busy() and not paused, of + ": trapped behind an empty card")
	# The same token waits again after a save was read. What the screen of before tells then is about the old one.
	var held_done := []
	var third_rows := [{"kind": "card", "id": "again", "token": "again"}]
	var paid := []
	var third := Presenting.new({"next": func() -> Dictionary: return third_rows[0] if third_rows else {}, "finish": func(token: String) -> void:
		paid.append(token)
		third_rows.pop_front()}, {"card": func(_entry: Dictionary, done: Callable) -> void: held_done.append(done)}, {"told": [story.came]})
	await frames()
	third.go_on(true)
	check(held_done.size() == 2, of + ": not shown again after a save, %d" % held_done.size())
	held_done[0].call()
	check(paid.is_empty() and third.showing().id == "again", of + ": the screen of before ended the new one")
	for i in 2: held_done[1].call()
	check(paid == ["again"], of + ": paid %s" % [paid])
	held_done.clear()
	third.dispose()
	presenting.dispose()
	second.dispose()
	var held: WeakRef = weakref(presenting)
	presenting = null
	check(held.get_ref() == null, of + ": it is never given back")
	given_back(of)
	card.queue_free()
	await frames()


class Story extends RefCounted:
	signal came(what: String, many: int)
	var pending := []
	var seen := []
	func presentation() -> Dictionary: return {} if pending.is_empty() else pending[0].duplicate()
	func finish(token: String) -> bool:
		if pending.is_empty() or pending[0].token != token: return false
		seen.append(token)
		pending.pop_front()
		return true


# The queue of a campaign, with a scene that only the game can show, and a reward that is paid once.
func queue(game) -> void:
	var of: String = game.name + " queue"
	var line := Line.new()
	line.configure({"stops": [{"id": "day", "steps": [{"id": "walk"}]}]})
	var card: StoryCard = put(StoryCard.new(), game)
	var paper: Paper = put(Paper.new(), game)
	card.guard = 0.0
	card.settles = 0.0
	paper.guard = 0.0
	paper.settles = 0.0
	var scenes := []
	var presenting := Presenting.new(line, {"card": card.present, "paper": paper.present, "scene": func(entry: Dictionary, done: Callable) -> void: scenes.append([entry.id, done])})
	var finished := []
	line.presentation_finished.connect(func(entry: Dictionary) -> void: finished.append(entry.id))
	line.enqueue("scene", "goodbye")
	line.enqueue("card", "one", {"data": game.card()})
	line.enqueue("paper", "post", {"data": game.paper(null)})
	line.enqueue("card", "two", {"data": game.card("act")})
	await frames()
	check(scenes.size() == 1 and not card.visible, of + ": the card did not wait for the scene")
	line.restore(line.snapshot())
	presenting.go_on(true)
	scenes[0][1].call()
	check(scenes.size() == 2 and finished.is_empty() and not card.visible, of + ": a late skip finished the restored scene")
	scenes[1][1].call()
	scenes[1][1].call()
	check(finished == ["goodbye"] and card.is_open() and not paper.is_open(), of + ": after the scene %s" % [finished])
	await key(KEY_ENTER)
	check(finished == ["goodbye", "one"] and paper.is_open() and not card.visible and line.blocked(), of + ": after the card %s" % [finished])
	# A save that is read in the middle of it.
	paper._done = Callable()
	paper.shut()
	presenting.go_on(true)
	check(paper.is_open() and finished.size() == 2, of + ": what waited is shown again")
	await key(KEY_ESCAPE)
	check(finished.size() == 3 and card.text.contains(game.loc.t("act.title")), of + ": after the paper")
	await key(KEY_ENTER)
	check(finished == ["goodbye", "one", "post", "two"] and not line.blocked(), of + ": all of them, once each %s" % [finished])
	given_back(of)
	card.queue_free()
	paper.queue_free()
	var held: WeakRef = weakref(presenting)
	presenting = null
	check(held.get_ref() == null, of + ": it is never given back")


func papers(game) -> void:
	var of: String = game.name + " paper"
	# So wide that there is always something at its sides once it is near.
	var image := Image.create(600, 200, false, Image.FORMAT_RGB8)
	var one: Paper = put(Paper.new(), game)
	one.guard = 0.0
	one.settles = 0.0
	var away := []
	var seen := []
	one.put_away.connect(func(id: String) -> void: away.append(id))
	one.turned.connect(func(page: int) -> void: seen.append(page))
	one.hold(game.paper(ImageTexture.create_from_image(image)))
	await frames()
	lit(one, of)
	check(one.focused() == "close", of + ": begins at " + one.focused())
	# A picture never without its words.
	check(one.text.contains(game.loc.t("paper.1")) or one.part("text") != null, of + ": nobody can read the picture")
	var whole: Vector2 = one._sheet.size
	await key(KEY_EQUAL)
	await frames()
	check(one.zoomed() == 1.5 and one._sheet.size.x > whole.x * 1.4, of + ": nearer by key, %.2f" % one.zoomed())
	var was: int = one._reader.scroll_horizontal
	await key(KEY_RIGHT)
	check(one._reader.scroll_horizontal > was and one.focused() == "close", of + ": an arrow moves what is near")
	# Another language, and it stays as near.
	game.loc.set_language("en")
	await frames(3)
	check(one.zoomed() == 1.5 and one._sheet.size.x > whole.x * 1.4, of + ": far again in another language")
	game.loc.set_language(Games.LANGUAGE[game.name])
	await key(KEY_ESCAPE)
	check(one.zoomed() == 1.0 and one.is_open(), of + ": Escape first goes back to the whole page")
	stick(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	stick(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	check(one.zoomed() == 1.5, of + ": one pull is one step, %.2f" % one.zoomed())
	stick(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	stick(JOY_AXIS_TRIGGER_LEFT, 1.0)
	stick(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await frames()
	check(one.zoomed() == 1.0, of + ": further by gamepad")
	# Two fingers.
	finger(Vector2(600, 360), true, 0)
	finger(Vector2(700, 360), true, 1)
	var apart := InputEventScreenDrag.new()
	apart.index = 1
	apart.position = Vector2(800, 360)
	send(apart)
	check(is_equal_approx(one.zoomed(), 2.0), of + ": two fingers, %.2f" % one.zoomed())
	for i in 2: finger(Vector2(600, 360), false, i)
	one.zoom(1.0)
	# Pages, by key, gamepad and button, and no further than the last.
	await key(KEY_PAGEDOWN)
	check(one.page == 1 and one.text.contains(game.loc.t("sign")), of + ": the second page")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(one.page == 2 and seen == [0, 1, 2] and one.text.contains(game.loc.t("ticket.from.v")), of + ": the last page, seen %s" % [seen])
	lit(one, of + " last page")
	await click(one.part("before"))
	check(one.page == 1 and seen.size() == 3, of + ": back by button")
	# Plain type beside or instead of the paper.
	await frames()
	await click(one.part("text"))
	await frames()
	check(one.text.contains(game.loc.t("paper.2")) and one._plain and one._sheet == null, of + ": as plain text")
	await key(KEY_PAGEDOWN)
	check(one.text.contains(game.loc.t("ticket.price.v")), of + ": a ticket as plain text")
	check(away.is_empty(), of + ": put away by itself")
	await pad(JOY_BUTTON_B)
	check(away == ["post"], of + ": put away")
	given_back(of)
	one.queue_free()


# Papers that are written from data, and a chat that goes on while one looks.
func sheets(game) -> void:
	var of: String = game.name + " sheets"
	var image := ImageTexture.create_from_image(Image.create(60, 72, false, Image.FORMAT_RGB8))
	var one: Paper = put(Paper.new(), game)
	one.guard = 0.0
	one.settles = 0.0
	var opened := []
	var arrived := []
	one.opened.connect(func(id: String) -> void: opened.append(id))
	one.arrived.connect(func(n: int) -> void: arrived.append(n))
	var given: Dictionary = game.sheets(image)
	one.hold(given)
	await frames()
	check(opened == ["sheets"] and one.text.contains(game.loc.t("c1")) and not one.text.contains(game.loc.t("c2")) and one.focused() == "all", of + ": one line of the chat is there, at " + one.focused())
	lit(one, of)
	one._tick(5.0)
	check(one.text.contains(game.loc.t("c2")) and not one.text.contains(game.loc.t("c3")) and arrived == [1], of + ": the next line %s" % [arrived])
	# Another size in the middle of it loses nothing and begins nothing anew.
	one.refresh()
	await frames(3)
	check(one.text.contains(game.loc.t("c2")) and not one.text.contains(game.loc.t("c3")), of + ": built anew in the middle of a chat")
	# In plain type all of it can be read at once.
	one.plain(true)
	for id in ["chat.about", "c1", "c2", "c3", "c4", "c5", "chat.thought", "me", "other"]: check(one.text.contains(game.loc.t(id)), "%s: %s is not in the plain words" % [of, id])
	one.plain(false)
	# A tap on the sheet brings the next, and Show all the rest. Then nothing is left to press by mistake.
	await frames(3)
	await click(one._written)
	check(one.text.contains(game.loc.t("c3")), of + ": a tap brings no line")
	one.part("all").grab_focus()
	await key(KEY_ENTER)
	await frames(3)
	check(one.text.contains(game.loc.t("c4")) and one.text.contains(game.loc.t("c5")) and one.part("all") == null and one.focused() == "close" and not one.coming(), of + ": not all lines are there, at " + one.focused())
	# One that is written now. The game's own list stays as it was.
	one.add({"who": "me", "text": "o1", "own": true})
	await frames()
	check(one.coming() and not one.text.contains(game.loc.t("o1")) and given.pages[0].chat.size() == 5, of + ": a new line is there at once, or went into the game's list")
	one._tick(5.0)
	await frames()
	check(one.text.contains(game.loc.t("o1")) and not one.coming(), of + ": a new line does not come")
	# What stands on the others, drawn and in plain type.
	var has := [[], ["form", "form.stamp", "f1", "f1.v", "f3.v", "form.sign"], ["bill", "b.a", "b.c", "b2", "b2.v", "b3.w"], ["pass", "first", "pass.role", "pass.no"], ["paper", "paper.2", "sign"]]
	for page in range(1, 5):
		one.turn(1)
		await frames()
		for plain in [false, true]:
			one.plain(plain)
			for id in has[page]: check(one.text.contains(game.loc.t(id)), "%s: %s is not on page %d, plain %s" % [of, id, page, plain])
			if plain and page == 2: check(one.text.contains(game.loc.t("b.c") + ": " + game.loc.t("b2.w")), of + ": a table in plain type says no columns")
			if plain and page == 4: check(one.text.contains(game.loc.t("paper.1")), of + ": nobody is told what is on the picture")
		one.plain(false)
	# Turning back to a chat does not begin it again.
	one.turn(-4)
	check(not one.coming() and one.text.contains(game.loc.t("c4")), of + ": the chat begins again")
	one.shut()
	# Without movement, or read a second time, all of it is there.
	Look.calm = true
	one.hold(game.sheets(image))
	check(not one.coming(), of + ": a chat plays although nothing shall move")
	one.shut()
	Look.calm = false
	one.hold(game.sheets(image).merged({"at_once": true}))
	check(not one.coming(), of + ": read again it plays again")
	one.shut()
	given_back(of)
	# The same sheet on a desk in the world, without the screen around it.
	var leaf := Leaf.new()
	leaf.loc = game.loc
	stage.add_child(leaf)
	leaf.write(game.sheets(image).pages[1])
	await frames()
	var written := leaf.find_children("*", "Label", true, false).map(func(label): return label.text)
	check(game.loc.t("f1.v") in written and game.loc.t("form.stamp") in written and absf(leaf.size.x - 600.0) < 1.0, of + ": the sheet alone, %s" % leaf.size)
	# A stain or a margin of the game's own lies under the writing, as large as the sheet has room for it.
	var stain := ColorRect.new()
	leaf.write({"text": "form", "sign": "form.sign", "sign_face": Look.STORY, "under": func() -> Control: return stain})
	await frames()
	var signed := leaf.find_children("*", "Label", true, false).filter(func(label): return label.text == game.loc.t("form.sign"))
	check(stain.get_parent() == leaf and stain.get_index() == 0 and stain.size.x > 400.0 and stain.mouse_filter == Control.MOUSE_FILTER_IGNORE and signed.size() == 1 and signed[0].get_theme_font("font") == Look.STORY, of + ": what lies under the writing, %s" % stain.size)
	# However narrow the sheet is, an amount stays in one line, and everything is on it.
	var right_ones: Array = given.pages[2].table.rows.map(func(row): return game.loc.t((row.cells if row is Dictionary else row)[1]))
	for across in range(160, 760, 30):
		leaf.across = across
		leaf.write(given.pages[2])
		await frames()
		var found := 0
		for label in leaf.find_children("*", "Label", true, false):
			if label.text.replace("\u00a0", " ") not in right_ones.map(func(words): return words.replace("\u00a0", " ")): continue
			found += 1
			check(label.get_line_count() == 1, "%s: “%s” is broken in a sheet of %d" % [of, label.text, across])
		check(found == right_ones.size(), "%s: %d amounts in a sheet of %d" % [of, found, across])
	# On an upright phone a multi-word heading beside a stamp does not break into a skinny column of one-word lines.
	leaf.across = 350.0
	leaf.write({"heading": "NORTH PIER — TIDES AND SIGNALS", "stamp": "POSTED 06:00"})
	await frames()
	var narrow_head: Array = leaf.find_children("*", "Label", true, false).filter(func(label): return label.text.begins_with("NORTH PIER"))
	check(narrow_head.size() == 1 and narrow_head[0].get_line_count() <= 2, "%s: narrow heading beside stamp broke into %d lines" % [of, narrow_head[0].get_line_count() if narrow_head.size() == 1 else -1])
	leaf.across = 600.0
	leaf.write({"heading": "NORTH PIER — TIDES AND SIGNALS", "stamp": "POSTED 06:00"})
	await frames()
	var wide_head: Array = leaf.find_children("*", "Label", true, false).filter(func(label): return label.text.begins_with("NORTH PIER"))
	check(wide_head.size() == 1 and wide_head[0].get_parent() is BoxContainer and not wide_head[0].get_parent().vertical, "%s: wide sheet keeps heading beside stamp" % of)
	leaf.queue_free()
	# The smallest window still shows some of the chat above its tools.
	root.size = Vector2i(195, 422)
	one.hold(game.sheets(image))
	await frames(4)
	check(one._reader.size.y > 190.0, "%s: %.0f points of 422 are left for the chat" % [of, one._reader.size.y])
	one.shut()
	root.size = Vector2i(1280, 720)
	one.queue_free()
	await frames()


# A page to make somebody: a name that is checked, clothes, a figure that stays the same node, and a title that the game composes.
func making(game, keep) -> void:
	var of: String = game.name + " making"
	var one: Menu = put(Menu.new(), game)
	var other := SettingsScreen.new()
	other.settings = game.settings
	one.pages = game.pages(keep, null, other)
	# A living thing in a viewport of its own, as a game has it.
	var figure := SubViewportContainer.new()
	var view_ := SubViewport.new()
	view_.add_child(Node3D.new())
	figure.add_child(view_)
	one.pages.merge(game.own_pages(figure, ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGB8))), true)
	one.title = "game"
	var picked := []
	var changed := []
	var lit_ := []
	var turned := []
	one.picked.connect(func(page: String, id: String) -> void: picked.append([page, id]))
	one.changed.connect(func(id: String, value: Variant) -> void: changed.append([id, value]))
	one.lit.connect(func(_page: String, id: String) -> void: lit_.append(id))
	one.turned.connect(func(by: float) -> void: turned.append(by))
	one.open("title")
	check(one.text.contains(game.loc.t("under")) and (game.name != "beach" or one.text.contains(game.loc.t("over").to_upper())), of + ": the title as it is composed")
	await frames(2)
	var column: Rect2 = one.part("new").get_global_rect()
	check(column.get_center().x > 800.0 if game.name == "beach" else absf(column.get_center().x - 640.0) < 30.0, of + ": the rows stand at %s" % column)
	one.go("new")
	await frames(3)
	check(one.focused() == "name" and figure.is_inside_tree() and figure.size.y > 200.0 and one.figure_room().has_area(), of + ": the page of the figure, at " + one.focused())
	lit(one, of)
	var line_: LineEdit = one.part("name")
	# A phone would put its keyboard over a page that nobody has written on yet. Built anew while one writes, it is still being written.
	check(not line_.is_editing(), of + ": the page opens with a keyboard")
	line_.edit()
	line_.caret_column = 2
	one.refresh()
	await frames(3)
	line_ = one.part("name")
	check(line_.is_editing() and line_.caret_column == 2, of + ": another size took the line away in the middle of a name")
	# A letter begins to write at once, and a letter with its marks is one.
	line_.unedit()
	var letter := key_event(KEY_B, true)
	letter.unicode = "b".unicode_at(0)
	send(letter)
	send(key_event(KEY_B, false))
	await frames()
	check(line_.text.ends_with("b") and one.values.name == line_.text and changed.back() == ["name", line_.text], of + ": typing, “%s”" % line_.text)
	check(Menu.letters("Hạnh") == 4 and Menu.letters("Hạnh") == 4, of + ": a letter with two marks counts as more than one")
	# What is wrong is said in words, and Start leads back to it.
	for bad in [["", "ui.menu.name.empty"], ["   ", "ui.menu.name.empty"], ["Abcdefghijklmn", "ui.menu.name.long"], ["Ada 7!", "ui.menu.name.not"] if false else ["Inès" if game.name == "beach" else "Sáu", "hero.taken"]]:
		var before := changed.size()
		one.put("name", bad[0])
		check(one.wrong("name") == game.loc.t(bad[1]).format({"n": 12}) and one.text.contains(one.wrong("name")) and changed.size() == before, "%s: “%s” gives “%s”" % [of, bad[0], one.wrong("name")])
		one.part("start").grab_focus()
		await key(KEY_ENTER)
		check(picked.is_empty() and one.focused() == "name", of + ": begun with a wrong name, at " + one.focused())
	# An arrow, Enter and Escape leave the line and not the page. A name can be had without letters, by gamepad.
	line_ = one.part("name")
	line_.edit()
	await key(KEY_ESCAPE)
	check(one.showing() == "new" and not line_.is_editing(), of + ": Escape left the page in the middle of a name")
	line_.edit()
	await key(KEY_DOWN)
	check(one.focused() != "name", of + ": nobody gets out of the line by an arrow")
	one.part("name.other").grab_focus()
	await pad(JOY_BUTTON_A)
	check(one.wrong("name") == "" and one.values.name == one.pages.new.rows[0].offers[0], of + ": a name without letters, %s" % [one.values])
	# Clothes: chosen ones are told by more than a colour, and what is shut stays.
	one.part("coat.two").grab_focus()
	check(lit_.back() == "coat", of + ": the light is not told, %s" % [lit_.slice(-2)])
	await key(KEY_ENTER)
	check(one.values.coat == "two" and changed.back() == ["coat", "two"] and one.part("coat.two").button_pressed and not one.part("coat.one").button_pressed and one.focused() == "coat.two", of + ": another coat %s" % [one.values])
	check(figure.is_inside_tree() and is_instance_valid(view_), of + ": the figure did not live through it")
	one.part("coat.three").grab_focus()
	await key(KEY_ENTER)
	check(one.values.coat == "two" and one.text.contains(game.loc.t("coat.3.shut")), of + ": a shut coat was put on")
	# Turned by a button and by dragging.
	one.part("turn").grab_focus()
	await key(KEY_ENTER)
	var at: Vector2 = one.figure_room().get_center()
	mouse(at, true)
	var drag := InputEventMouseMotion.new()
	drag.position = at + Vector2(20, 0)
	drag.global_position = drag.position
	drag.relative = Vector2(20, 0)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	send(drag)
	mouse(at, false)
	check(turned == [Menu.QUARTER, 20.0], of + ": turned %s" % [turned])
	await frames()
	one.part("start").grab_focus()
	await key(KEY_ENTER)
	check(picked == [["new", "start"]] and one.values.coat == "two" and one.values.hat == "a", of + ": begun %s %s" % [picked, one.values])
	one.back()
	one.go("train")
	await frames()
	await key(KEY_DOWN)
	check(lit_.back() == "t2", of + ": practice does not tell what it is at")
	await key(KEY_ENTER)
	check(picked.back() == ["train", "t2"], of + ": practice %s" % [picked.back()])
	# A figure of the game's world leaves its place free, and the world undarkened.
	one.pages.new.figure = true
	one.go("new")
	await frames(3)
	check(one.get_child(0) is ColorRect and one.get_child(0).color.a == 0.0 and one.figure_room().size.x > 200.0 and not one.part("name").get_global_rect().intersects(one.figure_room()), of + ": the place of a figure in the world, %s" % one.figure_room())
	one.shut()
	figure.free()
	given_back(of)
	one.queue_free()
	other.queue_free()
	await frames()


func menus(game, keep) -> void:
	var of: String = game.name + " menu"
	var one: Menu = put(Menu.new(), game)
	var other := SettingsScreen.new()
	other.settings = game.settings
	one.pages = game.pages(keep, null, other)
	one.title = "game"
	var picked := []
	one.picked.connect(func(page: String, id: String) -> void: picked.append([page, id]))
	keep.write("auto", {"at": 1})
	keep.write("1", {"at": 2})
	# One of a newer game, and one that somebody has broken.
	Keep.new(keep._path, 9).write("2", {"at": 3})
	one.open("title")
	check(one.text.contains(game.loc.t("game")) and one.focused() == "continue", of + ": the title begins at " + one.focused())
	lit(one, of)
	await key(KEY_ESCAPE)
	await pad(JOY_BUTTON_START)
	check(one.is_open(), of + ": nobody leaves the title by Escape")
	await pad(JOY_BUTTON_A)
	check(picked == [["title", "continue"]], of + ": continue %s" % [picked])
	# A page and back, at the row one came from.
	for i in 2: await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(one.showing() == "chapters" and one.focused() == "ch1", of + ": chapters, at " + one.focused())
	for i in 2: await key(KEY_DOWN)
	check(one.focused() == "ch3", of + ": a shut chapter can be read")
	await key(KEY_ENTER)
	check(picked.size() == 1 and one.text.contains(game.loc.t("ch3.shut")), of + ": a shut chapter opened")
	await key(KEY_ESCAPE)
	check(one.showing() == "title" and one.focused() == "chapters", of + ": back at " + one.focused())
	# The settings lie over it, and it is where it was afterwards.
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(other.is_open() and other.is_on_top() and not one.text.contains(game.loc.t("game")), of + ": the settings over it")
	lit(other, of + " settings")
	await key(KEY_ESCAPE)
	await frames()
	check(not other.is_open() and one.focused() == "settings", of + ": back from the settings at " + one.focused())
	lit(one, of + " after the settings")
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(one.showing() == "credits" and one.text.contains("CC BY 4.0"), of + ": credits")
	lit(one, of + " credits")
	one.shut()
	given_back(of)
	# Paused. Nothing is lost without a question, and the question begins at the answer that loses nothing.
	picked.clear()
	one.open("pause")
	check(paused and one.focused() == "resume", of + ": paused")
	for i in 4: await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(one.asking.is_open() and picked.is_empty() and one.asking.focused() == "no", of + ": lost without a question")
	one.asking.guard = 0.0
	one.asking.settles = 0.0
	await key(KEY_ENTER)
	await frames()
	check(picked.is_empty() and one.focused() == "to_title", of + ": lost after a no")
	await pad(JOY_BUTTON_A)
	one.asking.guard = 0.0
	one.asking.settles = 0.0
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_A)
	check(picked == [["pause", "to_title"]], of + ": after a yes %s" % [picked])
	# Saving: the game's own slot cannot be taken, an empty one is free, a full one is asked about, a newer game's is left alone.
	one.go("save")
	await frames()
	check(one.focused() == "auto" and one.text.contains(game.loc.t("slot.note")) and one.text.contains(game.loc.t("ui.slot.own")), of + ": the slots")
	picked.clear()
	await key(KEY_ENTER)
	check(picked.is_empty(), of + ": saved over the game's own slot")
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(picked.is_empty() and one.asking.is_open(), of + ": saved over without a question")
	one.asking.guard = 0.0
	one.asking.settles = 0.0
	await key(KEY_2)
	check(picked == [["save", "1"]], of + ": save over %s" % [picked])
	await frames()
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(picked.size() == 1 and one.text.contains(game.loc.t("ui.slot.unread")), of + ": a newer save was offered")
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(picked.back() == ["save", "3"], of + ": an empty slot")
	check(keep.read("1").at == 2, of + ": it wrote by itself")
	await pad(JOY_BUTTON_START)
	check(not one.is_open(), of + ": start closes a paused game's menu")
	given_back(of + " paused")
	one.open("pause")
	await key(KEY_ENTER)
	check(not one.is_open(), of + ": resume")
	# Tooth and nail: torn out while a question lies over it.
	one.open("pause")
	one.sure(func() -> void: pass)
	one.queue_free()
	one.asking.queue_free()
	await frames()
	given_back(of + " freed")
	other.queue_free()


func settings_rows(game) -> void:
	var of: String = game.name + " settings"
	var set_: Settings = game.settings
	var told := []
	set_.changed.connect(func(id: String, _value) -> void: told.append(id))
	set_.restore({})
	check(set_.of("volume.Sea") == 1.0 and set_.snapshot() == {"values": {"language": game.loc.language}, "keys": {}} or set_.snapshot().values.keys().all(func(k): return k == "language"), of + ": untouched, and there is something to save %s" % [set_.snapshot()])
	check(told.is_empty(), of + ": reading them asks for a save")
	var sea := AudioServer.get_bus_index("Sea")
	check(set_.put("volume.Sea", 0.5) and absf(AudioServer.get_bus_volume_linear(sea) - 0.5) < 0.01 and not AudioServer.is_bus_mute(sea), of + ": a bus")
	set_.put("volume.Sea", 0.0)
	check(AudioServer.is_bus_mute(sea), of + ": nothing is silence")
	check(told == ["volume.Sea", "volume.Sea"], of + ": told %s" % [told])
	for bad in [["volume.Sea", "loud"], ["volume.Sea", NAN], ["crowd", 7], ["invert", "yes"], ["language", "xx"], ["nothing", 1]]: check(not set_.put(bad[0], bad[1]), "%s: took %s" % [of, bad])
	check(set_.put("volume.Sea", 9.0) and set_.of("volume.Sea") == 1.0, of + ": held within its ends")
	set_.put("volume.Sea", 0.3)
	set_.put("crowd", 2)
	set_.put("calm", true)
	check(Look.calm, of + ": applied at once")
	game.keys.rebind("bell", "key", key_event(KEY_H, true))
	check(told.back() == "keys", of + ": a key asks for a save")
	var count := told.size()
	game.keys.notice(pad_event(JOY_BUTTON_A, true))
	game.keys.notice(key_event(KEY_A, true))
	check(told.size() == count, of + ": another device asks for a save")
	# Through text, as somebody may keep it, into a later version that has lost a row, has a new one, and another that no longer knows the value.
	var kept: Dictionary = JSON.parse_string(JSON.stringify(set_.snapshot()))
	kept.values.gone = 5
	kept.values.shake = "much"
	var rows: Array = set_.rows.filter(func(r): return r.id != "calm").map(func(r): return r if r.id != "crowd" else r.merged({"of": [0, 1], "names": ["few", "some"]}, true)) + [{"id": "fresh", "page": "motion", "kind": "slide", "from": 0.0, "to": 2.0, "value": 0.7}]
	var later := Settings.new(rows, game.keys)
	game.keys.reset_all()
	AudioServer.set_bus_volume_linear(sea, 1.0)
	var bad: Array = later.restore(kept)
	bad.sort()
	check(bad == ["crowd", "shake"], "%s: could not use %s" % [of, bad])
	check(is_equal_approx(later.of("volume.Sea"), 0.3) and later.of("crowd") == 1 and later.of("fresh") == 0.7 and later.of("shake") == 1.0, of + ": in a later version")
	check(absf(AudioServer.get_bus_volume_linear(sea) - 0.3) < 0.01, of + ": read and not applied")
	check(game.keys.cap("bell", "key") == "H", of + ": the keys came back")
	var again := later.snapshot()
	check(again.values.get("gone") == 5 and again.values.get("calm") == true and not again.values.has("crowd"), of + ": what others know is handed on %s" % [again.values])
	for junk in [{"values": 3, "keys": []}, {"values": {"volume.Sea": [], "invert": null}}, {7: 7}]: later.restore(junk)
	check(later.of("volume.Sea") == 1.0 and not game.keys.is_changed(), of + ": junk")
	# Risky ones are not saved before the player has seen them.
	set_.restore({})
	set_.try_out("odd_screen", true)
	check(set_.of("odd_screen") and not set_.snapshot().values.has("odd_screen"), of + ": a risky one is saved before it is kept")
	set_.settle(false)
	check(not set_.of("odd_screen"), of + ": not undone")
	set_.try_out("odd_screen", true)
	set_.settle(true)
	check(set_.snapshot().values.get("odd_screen") == true, of + ": kept and not saved")
	# The language is the one of loc.gd, whoever changes it.
	game.loc.set_language("en")
	check(set_.of("language") == "en", of + ": the language was changed elsewhere")
	game.loc.set_language(Games.LANGUAGE[game.name])
	set_.reset()
	Look.calm = false
	Look.text_scale = Games.SCALE[game.name]
	game.loc.set_language(Games.LANGUAGE[game.name])


func settings_page(game) -> void:
	var of: String = game.name + " settings page"
	var set_: Settings = game.settings
	var one: SettingsScreen = put(SettingsScreen.new(), game)
	one.settings = set_
	one.open("sound")
	await frames()
	lit(one, of)
	# By keys: into the rows and along a slide.
	await key(KEY_RIGHT)
	if one.focused().begins_with("volume"): await frames(1)
	else: await key(KEY_TAB)
	one.part("volume.Sea").grab_focus()
	await key(KEY_LEFT)
	await key(KEY_LEFT)
	check(is_equal_approx(set_.of("volume.Sea"), 0.9) and one.focused() == "volume.Sea", of + ": a slide by keys %s" % set_.of("volume.Sea"))
	check(one.part("volume.Sea").get_parent().get_node("Number").text.begins_with("90"), of + ": its number")
	check(one.part("volume.Sea").get_parent().get_parent().get_parent().theme_type_variation == "LineOn", of + ": the row is not lit")
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(is_equal_approx(set_.of("volume.Sea"), 0.95), of + ": a slide by gamepad %s" % set_.of("volume.Sea"))
	# Pages by the shoulders, all round.
	for i in set_.pages().size(): await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(one.page == "sound", of + ": once round the pages, at " + one.page)
	await key(KEY_PAGEDOWN)
	check(one.page == "words" and one.focused() == "page.words", of + ": the next page by key, at " + one.page)
	# One of a few, both ways, and letters that grow under it without losing one's place.
	one.part("text_scale").grab_focus()
	await key(KEY_LEFT)
	await frames()
	var least: float = set_.of("text_scale")
	var letters := func() -> int: return one.find_children("*", "Label", true, false)[0].get_theme_font_size("font_size")
	var small: int = letters.call()
	await key(KEY_ENTER)
	await frames()
	check(letters.call() > small, of + ": larger letters are as small as before, %d" % small)
	check(least < set_.of("text_scale") and Look.text_scale == set_.of("text_scale") and one.focused() == "text_scale", of + ": the size of letters, at " + one.focused())
	lit(one, of + " letters")
	# The language from within.
	one.part("language").grab_focus()
	await key(KEY_RIGHT)
	await frames()
	check(game.loc.language == "en" and one.focused() == "language" and one.text.contains("Text & language"), of + ": the language, at " + one.focused())
	await pad(JOY_BUTTON_DPAD_LEFT)
	check(game.loc.language == Games.LANGUAGE[game.name], of + ": and back")
	# A press on the left half goes back.
	set_.put("crowd", 1)
	one.show_page("picture")
	await frames()
	var at := one.part("crowd").get_global_rect()
	for side in [0.1, 0.9, 0.9]:
		at = one.part("crowd").get_global_rect()
		var where := at.position + at.size * Vector2(side, 0.5)
		move(where)
		mouse(where, true)
		await process_frame
		mouse(where, false)
		await frames()
		if side == 0.1: check(set_.of("crowd") == 0, of + ": a press on the left half")
	check(set_.of("crowd") == 2, of + ": presses on the right half")
	# What may leave one before a black screen comes back by itself, also if somebody took the limits away.
	Choice.patience = 0.0
	one.part("odd_screen").grab_focus()
	await key(KEY_ENTER)
	check(set_.of("odd_screen") == true and one.asking.is_open() and one.asking.focused() == "no" and is_finite(one.asking.left()), of + ": a risky change is not asked about")
	one.asking._tick(99.0)
	await frames()
	check(set_.of("odd_screen") == false and one.focused() == "odd_screen", of + ": a risky change stays")
	await key(KEY_ENTER)
	one.asking.guard = 0.0
	one.asking.settles = 0.0
	await key(KEY_2)
	await frames()
	check(set_.of("odd_screen") == true, of + ": a good change is undone")
	Choice.patience = 1.0
	# A page back to its first values, after a question.
	one._ask_reset()
	one.asking.guard = 0.0
	one.asking.settles = 0.0
	await key(KEY_2)
	await frames()
	check(set_.of("crowd") == 1 and set_.of("odd_screen") == false, of + ": the page is not reset")
	# A slide that is pulled is not taken away under the hand.
	one.show_page("words")
	await frames()
	var slide: HSlider = one.part("subtitle_ground")
	slide.grab_focus()
	await frames()
	var from := slide.get_global_rect()
	move(from.position + from.size * Vector2(0.5, 0.5))
	mouse(from.position + from.size * Vector2(0.5, 0.5), true)
	await frames(3)
	check(is_instance_valid(slide) and slide.is_inside_tree(), of + ": the slide went while it was held")
	mouse(from.position + from.size * Vector2(0.5, 0.5), false)
	await frames()
	check(set_.of("subtitle_ground") != 0.7, of + ": a slide by mouse %s" % set_.of("subtitle_ground"))
	lit(one, of + " after the mouse")
	# Closed in the middle of a trial.
	one.show_page("picture")
	one.part("odd_screen").grab_focus()
	await key(KEY_ENTER)
	one.asking.queue_free()
	one.queue_free()
	await frames()
	check(set_.of("odd_screen") == false, of + ": torn out, and the risky change stays")
	set_.reset()
	Look.text_scale = Games.SCALE[game.name]
	game.loc.set_language(Games.LANGUAGE[game.name])
	given_back(of)


func bindings(game) -> void:
	var of: String = game.name + " keys"
	var its = game.keys
	its.reset_all()
	var one: SettingsScreen = put(SettingsScreen.new(), game)
	one.settings = game.settings
	one.open("keys")
	await frames()
	for row in its.rows: check(one.text.contains(game.loc.t(row.says)), of + ": nothing about " + row.id)
	# Free.
	one.part("bell.key").grab_focus()
	await key(KEY_ENTER)
	check(not its.listening().is_empty() and one.text.contains(game.loc.t("k.bell")), of + ": does not listen")
	await key(KEY_H)
	check(its.cap("bell", "key") == "H" and one.focused() == "bell.key", of + ": by key, %s at %s" % [its.cap("bell", "key"), one.focused()])
	lit(one, of)
	# Thought better of it: Escape, the button, and time.
	await key(KEY_ENTER)
	await key(KEY_ESCAPE)
	check(one.is_open() and its.listening().is_empty() and its.cap("bell", "key") == "H", of + ": Escape")
	await key(KEY_ENTER)
	await frames()
	await click(one.part("stop"))
	check(its.listening().is_empty() and its.cap("bell", "key") == "H", of + ": the button to cancel was bound or did nothing")
	await key(KEY_ENTER)
	one._tick(99.0)
	check(its.listening().is_empty(), of + ": listens for ever")
	# The wrong device, a key that is kept back, and then one that is in use.
	await key(KEY_ENTER)
	await pad(JOY_BUTTON_Y)
	check(one.text.contains(game.loc.t("ui.keys.wrong_key")), of + ": a gamepad for a key")
	await key(KEY_M)
	check(one.asking.is_open() and one.asking.focused() == "leave" and its.cap("map", "key") == "M", of + ": taken without a question")
	one.asking.guard = 0.0
	one.asking.settles = 0.0
	await key(KEY_2)
	await frames()
	check(its.cap("bell", "key") == "M" and its.cap("map", "key") == "H", of + ": swapped %s %s" % [its.cap("bell", "key"), its.cap("map", "key")])
	lit(one, of + " swapped")
	# One of four to walk with may be swapped and not taken.
	await key(KEY_ENTER)
	await key(KEY_W)
	one.asking.guard = 0.0
	one.asking.settles = 0.0
	await key(KEY_3)
	await frames()
	check(its.cap("walk", "key") == "WASD" and one.text.contains(game.loc.t("k.walk")) and one._notice != null, of + ": somebody cannot walk any more")
	# One end of the cross of keys.
	one.part("walk.key:0").grab_focus()
	await key(KEY_ENTER)
	await key(KEY_I)
	check(its.cap("walk", "key") == "IASD", of + ": one of four, " + its.cap("walk", "key"))
	# A gamepad alone. Its own button to choose can be bound as well, and nothing follows from that press.
	one.part("bell.pad").grab_focus()
	await pad(JOY_BUTTON_A)
	check(its.listening().get("slot") == "pad", of + ": does not listen to a gamepad")
	await pad(JOY_BUTTON_A)
	check(its.listening().is_empty() and its.label_of("pad:0") == its.cap("bell", "pad"), of + ": by gamepad, " + its.cap("bell", "pad"))
	# What is locked and a stick stay.
	one.part("look.pad").grab_focus()
	await key(KEY_ENTER)
	one.part("walk.pad").grab_focus()
	await key(KEY_ENTER)
	check(its.listening().is_empty(), of + ": a stick or a locked one listens")
	# One back, then all.
	one.part("reset.walk").grab_focus()
	await key(KEY_ENTER)
	await frames()
	check(its.cap("walk", "key") == "WASD", of + ": one is not reset")
	lit(one, of + " reset")
	one._ask_reset()
	one.asking.guard = 0.0
	one.asking.settles = 0.0
	await key(KEY_2)
	check(not its.is_changed(), of + ": not all are reset")
	await key(KEY_ESCAPE)
	given_back(of)
	one.queue_free()
	await frames()


# Every screen at six shapes of window, with one, two and three pixels a point, and with the smallest and the largest letters: inside what a notch leaves, large enough for a finger, readable,
# nothing over another, no letters under 11 points, and every button can be brought into view.
# One shape, such as 390x844, or one density, such as x2, can be named after the part: -- FOLDER beach everywhere 390x844 x2
func everywhere(game, keep, only := PackedStringArray()) -> void:
	var image := ImageTexture.create_from_image(Image.create(300, 200, false, Image.FORMAT_RGB8))
	var lowest := 99.0
	var shapes := SHAPES.filter(func(row) -> bool: return "%dx%d" % [row[0].x, row[0].y] in only)
	var densities := [1.0, 2.0, 3.0].filter(func(many) -> bool: return "x%d" % int(many) in only)
	for shape in shapes if shapes else SHAPES:
		for density in densities if densities else [1.0, 2.0, 3.0]:
			Screen.density = density
			root.size = Vector2i((Vector2(shape[0]) * density).round())
			Screen.insets = shape[1] * density
			# Both sizes of letters once. At the other densities the order of things is the same, so what they add is what rounds differently, with the letters that the player has.
			for scale in ([0.8, 1.5] if density == 1.0 else [Games.SCALE[game.name]]):
				Look.text_scale = scale
				var other := SettingsScreen.new()
				other.settings = game.settings
				var opens := [[Choice, func(one) -> void: one.ask(game.question(9.0))], [Choice, func(one) -> void: one.ask(game.question().merged({"middle": true}))], [StoryCard, func(one) -> void: one.show_card(game.card())],
					[StoryCard, func(one) -> void: one.show_card(game.card("act"))], [StoryCard, func(one) -> void: one.show_card(game.card("new"))]]
				for page in 3: for plain in [false, true]: opens.append([Paper, func(one) -> void:
					one.hold(game.paper(image))
					one.turn(page)
					one.plain(plain)])
				for page in ["title", "pause", "chapters", "load", "save", "credits"]: opens.append([Menu, func(one) -> void:
					one.pages = game.pages(keep, image, other)
					one.title = "game"
					one.line = "line"
					one.open("title" if page == "title" else "pause")
					if page not in ["title", "pause"]: one.go(page)])
				for page in game.settings.pages(): opens.append([SettingsScreen, func(one) -> void:
					one.settings = game.settings
					one.open(page)])
				opens.append([Choice, func(one) -> void: one.ask(game.order())])
				opens.append([Choice, func(one) -> void: one.ask(game.order(9.0))])
				opens.append([StoryCard, func(one) -> void: one.show_card(game.prize(image))])
				for page in 5: opens.append([Paper, func(one) -> void:
					one.hold(game.sheets(image))
					if page: one.show_all()
					else: one._arrive()
					one.turn(page)])
				opens.append([Paper, func(one) -> void:
					one.hold(game.sheets(image))
					one.turn(2)
					one.plain(true)])
				for page in ["title", "new", "train"]: opens.append([Menu, func(one) -> void:
					one.pages = game.pages(keep, image, other)
					one.pages.merge(game.own_pages(Figure.new(), image), true)
					one.title = "game"
					one.line = "line"
					one.open("title")
					if page != "title": one.go(page)])
				for row in opens:
					var one: Control = put(row[0].new(), game)
					row[1].call(one)
					await frames(4)
					var what := "%s %s, %dx%d, letters %.1f" % [game.name, one.get_script().resource_path.get_file() + ("" if not "page" in one else " " + str(one.page)) + (" " + one.showing() if one is Menu else ""), root.size.x, root.size.y, scale] + (" ×%d" % int(density))
					lowest = minf(lowest, await whole(one, what, density > 1.0))
					one.queue_free()
					await process_frame
				other.queue_free()
	check(lowest >= 4.5, "%s: words with a contrast of %.2f" % [game.name, lowest])
	print("%s: least contrast of words %.2f" % [game.name, lowest])
	Screen.insets = null
	Screen.density = 0.0
	root.size = Vector2i(1280, 720)
	Look.text_scale = Games.SCALE[game.name]
	await frames()


func whole(one: Control, what: String, quick := false) -> float:
	# Reckoned here, and not asked of what is being tested.
	var cut: Vector4 = Screen.insets if Screen.insets is Vector4 else Vector4.ZERO
	var room := Rect2(cut.x, cut.y, root.size.x - cut.x - cut.z, root.size.y - cut.y - cut.w).grow(1.0)
	var point := maxf(maxf(1.0, Screen.density), minf(root.size.x / 1280.0, root.size.y / 720.0))
	var pressed := []
	var lowest := 99.0
	# Where the focus is as it opens, before anybody moves it.
	var began := root.gui_get_focus_owner()
	var first_roll := _roll_of(began, one) if began and one.is_ancestor_of(began) else null
	var before: Rect2 = began.get_global_rect().intersection(first_roll.get_global_rect()) if first_roll else Rect2()
	# Nothing that can be pressed lies over another, as it stands when it opens.
	for node in one.find_children("*", "Control", true, false):
		if not node.is_visible_in_tree() or not (node is BaseButton or node is HSlider or node is LineEdit) or node.focus_mode == Control.FOCUS_NONE: continue
		var its_roll := _roll_of(node, one)
		var shown: Rect2 = node.get_global_rect().intersection(its_roll.get_global_rect()) if its_roll else node.get_global_rect()
		# What a list leaves of a button at its edge can be thinner than a pixel.
		if not shown.grow(-1.0).has_area(): continue
		for other in pressed: check(not other[1].grow(-1.0).intersects(shown.grow(-1.0)), "%s: %s lies over %s" % [what, node.get_meta("id", "?"), other[0]])
		pressed.append([node.get_meta("id", "?"), shown])
	for node in one.find_children("*", "Control", true, false):
		if not node.is_visible_in_tree(): continue
		var in_roll := _roll_of(node, one)
		if node is BaseButton or node is HSlider or node is LineEdit:
			if node.focus_mode == Control.FOCUS_NONE: continue
			check(node.size.x >= 44.0 * point - 0.5 and node.size.y >= 44.0 * point - 0.5, "%s: %s is %s points large" % [what, node.get_meta("id", "?"), node.size / point])
			if in_roll and not quick:
				node.grab_focus()
				await process_frame
				await process_frame
				if not is_instance_valid(node): continue
				var seen: Rect2 = node.get_global_rect().intersection(in_roll.get_global_rect())
				if node == began: check(before.size.y >= minf(node.size.y, in_roll.size.y) - 1.5, "%s: it opens with the focus on %s, out of sight" % [what, node.get_meta("id", "?")])
				check(seen.size.y >= minf(node.size.y, in_roll.size.y) - 1.5 and seen.size.x >= node.size.x - 1.5, "%s: %s cannot be seen whole, %s of %s" % [what, node.get_meta("id", "?"), seen.size, node.size])
			var part_seen: Rect2 = node.get_global_rect().intersection(in_roll.get_global_rect()) if in_roll else node.get_global_rect()
			# What is scrolled out of its window is not there to lie anywhere.
			if part_seen.has_area() or not in_roll: check(room.encloses(part_seen), "%s: %s lies outside, %s" % [what, node.get_meta("id", "?"), node.get_global_rect()])
		if node is Label and node.text:
			var at: Rect2 = node.get_global_rect()
			check(at.position.x >= room.position.x and at.end.x <= room.end.x, "%s: “%s” is cut off at a side, %s" % [what, node.text.left(20), at])
			if not in_roll: check(at.position.y >= room.position.y and at.end.y <= room.end.y, "%s: “%s” is cut off above or below, %s" % [what, node.text.left(20), at])
			check(node.size.y >= node.get_minimum_size().y - 0.5 and node.get_visible_line_count() == node.get_line_count(), "%s: “%s” has lines that are not drawn" % [what, node.text.left(20)])
			var words: int = node.text.replace("\n", " ").split(" ", false).size() + node.text.count("\n") + node.text.count("-")
			check(node.get_line_count() <= words, "%s: “%s” is broken inside its words, %d lines" % [what, node.text.left(20), node.get_line_count()])
			check(node.get_theme_font_size("font_size") >= roundi(Screen.SMALLEST * point), "%s: “%s” has letters of %.1f points" % [what, node.text.left(20), node.get_theme_font_size("font_size") / point])
			check(not node.text.to_lower().begins_with("ui."), "%s: nobody has words for “%s”" % [what, node.text])
			var ink: Color = node.get_theme_color("font_color")
			var value := Look.contrast(ink, _ground(node, one))
			if value < 4.5: print("  %s: “%s” %.2f" % [what, node.text.left(20), value])
			lowest = minf(lowest, value)
		if node is ScrollContainer and node.size.y > 1.0: check(node.size.y >= minf(44.0 * point, node.get_child(0).size.y), "%s: a window only %.0f points high" % [what, node.size.y / point])
	return lowest


func _roll_of(node: Node, top: Node) -> ScrollContainer:
	while node != top:
		node = node.get_parent()
		if node is ScrollContainer: return node
	return null


# What a word stands on. The focus lies over the rest of its button.
func _ground(node: Control, top: Control) -> Color:
	var at: Node = node.get_parent()
	while at and at != top:
		var box: StyleBox = null
		if at is Button: box = at.get_theme_stylebox("focus" if at.has_focus() else "normal")
		elif at is PanelContainer: box = at.get_theme_stylebox("panel")
		if box is StyleBoxFlat and box.draw_center and box.bg_color.a > 0.5: return Color(box.bg_color, 1.0)
		if box is StyleBoxFlat and box.draw_center and box.bg_color.a > 0.0: return Color("3a4750")
		at = at.get_parent()
	return Color(0.17, 0.18, 0.2) if top is Paper else Color(Look.plate, 1.0)
