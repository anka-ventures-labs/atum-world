extends RefCounted
## UI screens, localization, keys, settings, journal, touch buttons, HUD and subtitles
## for a data-driven story game. Holds no game-specific names, places, languages or tasks.

const Loc := preload("../interface/loc.gd")
const Look := preload("../interface/look.gd")
const Keys := preload("../interface/keys.gd")
const Settings := preload("../interface/settings.gd")
const SettingsScreen := preload("../interface/settings_screen.gd")
const Menu := preload("../interface/menu.gd")
const Choice := preload("../interface/choice.gd")
const StoryCard := preload("../interface/story_card.gd")
const Paper := preload("../interface/paper.gd")
const Journal := preload("../interface/journal.gd")
const Touch := preload("../interface/touch.gd")
const Presenting := preload("../interface/presenting.gd")
const Spots := preload("../interface/spots.gd")
const Marks := preload("../interface/marks.gd")
const LessonCard := preload("../interface/lesson_card.gd")
const Legend := preload("../interface/legend.gd")
const Screen := preload("../interface/screen.gd")
const Words := preload("../interface/words.gd")

const DEFAULT_WORDS := {
	"hud.closed": "Opens at {hour}",
	"hud.saved": "Saved",
	"hud.loaded": "Loaded",
	"hud.save_failed": "Could not save",
	"hud.cant_save": "Cannot save during a conversation",
	"hud.hurry": "Next line",
	"hud.skip": "Skip",
	"hud.skip_again": "Press again to skip",
	"hud.hide_tips": "Hide",
	"key.group.move": "Movement",
	"key.group.story": "Story",
	"key.move": "Walk",
	"key.run": "Run",
	"key.use": "Use / Talk",
	"key.use.short": "Use",
	"key.wait": "Wait to opening hour",
	"key.wait.short": "Wait",
	"key.journal": "Journal",
	"key.journal.short": "Book",
	"key.tips": "Hide tips",
	"key.pause": "Pause",
	"key.hurry": "Next line",
	"key.hurry.short": "Next",
	"key.skip": "Skip scene",
	"key.skip.short": "Skip",
	"set.master": "Overall volume",
}

const STANDARD_VARS := ["n", "of", "what", "cap", "other", "hour"]

var loc: Loc
var keys: Keys
var settings: Settings
var spots := Spots.new()
var marks := Marks.new()
var hint := Legend.new()
var lesson_card := LessonCard.new()
var clock_label := Label.new()
var notice_label := Label.new()
var subtitle_box := VBoxContainer.new()
var touch := Touch.new()
var menu := Menu.new()
var choice := Choice.new()
var card := StoryCard.new()
var paper := Paper.new()
var journal := Journal.new()
var settings_page := SettingsScreen.new()
var presenting: Presenting
var hud_layer := CanvasLayer.new()
var touch_layer := CanvasLayer.new()
var sub_layer := CanvasLayer.new()
var screen_layer := CanvasLayer.new()

var _owner: Node3D
var _notice_left := 0.0
var _sub_key := ""
var _sync_fn: Callable


func build(owner_node: Node3D, cfg: Dictionary) -> void:
	_owner = owner_node
	_sync_fn = cfg.get("sync_layers", Callable())
	var manifest: Dictionary = cfg.get("manifest", {})
	var data_root := str(cfg.get("data_root", "res://data"))
	var key_rows := default_keys()
	var extra_k: Array = cfg.get("extra_keys", [])
	for row in extra_k: key_rows.append(row)
	keys = Keys.new(key_rows)
	var key_ids := {}
	for row in key_rows: key_ids[str(row.id)] = true
	loc = _make_loc(manifest, data_root, key_ids)

	var keep = cfg.get("keep")
	var lang_names := _language_names(manifest, loc.languages)
	var std_opts := {
		"window": _owner.get_window(),
		"loc": loc,
		"names": lang_names,
		"buses": cfg.get("buses", {"Master": "set.master"}),
		"touch": touch,
	}
	var set_rows := Settings.standard(std_opts)
	var extra_s: Array = cfg.get("extra_settings", [])
	for row in extra_s: set_rows.append(row)
	settings = Settings.new(set_rows, keys)
	if keep: settings.restore(keep.read("settings"))

	hud_layer.layer = 1
	touch_layer.layer = 2
	sub_layer.layer = 3
	screen_layer.layer = 4
	for layer in [hud_layer, touch_layer, sub_layer, screen_layer]: _owner.add_child(layer)

	marks.edges = true
	marks.font = Look.PLAIN
	hint.font = Look.PLAIN
	for lbl in [clock_label, notice_label]:
		lbl.add_theme_font_override("font", Look.PLAIN)
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_color", Look.ink)
		lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
		lbl.add_theme_constant_override("outline_size", 4)
	for node in [marks, hint, lesson_card, clock_label, notice_label]: hud_layer.add_child(node)

	touch.loc = loc
	touch.keys = keys
	touch_layer.add_child(touch)

	subtitle_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle_box.alignment = BoxContainer.ALIGNMENT_END
	subtitle_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	subtitle_box.offset_top = -360
	subtitle_box.offset_bottom = -84
	sub_layer.add_child(subtitle_box)

	settings_page.settings = settings
	journal.closes = "journal"
	for scr in [choice, card, paper, journal, menu, settings_page]:
		screen_layer.add_child(scr)
		scr.loc = loc
		scr.keys = keys
		scr.visibility_changed.connect(_on_visibility_changed)

	var line = cfg.get("line")
	journal.line = line
	journal.people = cfg.get("journal_people", [])
	journal.papers = cfg.get("journal_papers", func() -> Array: return Journal.found(line))
	journal.lessons = cfg.get("journal_lessons", func() -> Array: return Journal.learnt(line))
	journal.card_prepare = cfg.get("card_prepare", Callable())
	var map_cfg: Dictionary = cfg.get("map", {})
	if not map_cfg.is_empty(): journal.map = map_cfg

	presenting = Presenting.new(line, cfg.get("present_ways", {}))
	_build_menu(manifest, keep, cfg)


static func default_keys() -> Array:
	return [
		{"id": "move", "keys": [KEY_W, KEY_A, KEY_S, KEY_D], "stick": "left",
			"pad": [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT],
			"says": "key.move", "group": "key.group.move", "in": ["play"], "touch": "move"},
		{"id": "look", "stick": "right", "says": "key.move", "group": "key.group.move", "in": ["play"], "touch": "look"},
		{"id": "run", "keys": [KEY_SHIFT], "pad": [JOY_BUTTON_LEFT_SHOULDER],
			"says": "key.run", "group": "key.group.move", "in": ["play"], "touch": "edge"},
		{"id": "use", "keys": [KEY_E], "pad": [JOY_BUTTON_A],
			"says": "key.use", "short": "key.use.short", "icon": "check", "group": "key.group.story",
			"in": ["play"], "hint": true, "touch": {"play": "main"}},
		{"id": "wait", "keys": [KEY_T], "pad": [JOY_BUTTON_Y],
			"says": "key.wait", "short": "key.wait.short", "icon": "rest", "group": "key.group.story",
			"in": ["play"], "touch": {"play": "near"}},
		{"id": "journal", "keys": [KEY_J], "pad": [JOY_BUTTON_X],
			"says": "key.journal", "short": "key.journal.short", "icon": "book", "group": "key.group.story",
			"in": ["play"], "touch": {"play": "top"}},
		{"id": "tips", "keys": [KEY_H], "pad": [JOY_BUTTON_BACK],
			"says": "key.tips", "group": "key.group.story", "in": ["play"]},
		{"id": "hurry", "keys": [KEY_SPACE], "pad": [JOY_BUTTON_A],
			"says": "key.hurry", "short": "key.hurry.short", "icon": "next", "group": "key.group.story",
			"in": ["scene"], "hint": true, "touch": {"scene": "main"}},
		{"id": "skip", "keys": [KEY_BACKSPACE], "pad": [JOY_BUTTON_B],
			"says": "key.skip", "short": "key.skip.short", "icon": "close", "group": "key.group.story",
			"in": ["scene"], "hint": true, "touch": {"scene": "top"}},
		{"id": "pause", "keys": [KEY_ESCAPE], "pad": [JOY_BUTTON_START], "locked": true,
			"says": "key.pause", "short": "", "icon": "pause", "group": "key.group.story",
			"hint": true, "touch": "top"},
	]


func say(what: Variant, vars := {}, caps := Callable()) -> String:
	if what is Callable: what = what.call()
	if what == null: return ""
	if what is Dictionary: return loc.pick(what, vars, caps) if loc else str(what.values()[0] if what else "")
	var key := str(what)
	var out := loc.t(key, vars, caps) if loc else key
	if out == key:
		if Words.WORDS.has(key): return Words.say(loc, key, vars, caps)
		if DEFAULT_WORDS.has(key): return DEFAULT_WORDS[key].format(vars)
	return out


func notice(msg: String, seconds := 3.0) -> void:
	notice_label.text = msg
	_notice_left = seconds


func clear_subtitle(reset_key := true) -> void:
	if reset_key: _sub_key = ""
	for ch in subtitle_box.get_children(): ch.queue_free()


func clear_screens() -> void:
	if presenting: presenting.cancel()
	card.drop()
	if journal.paper: journal.paper.shut()
	if journal._card: journal._card.drop()
	journal.shut()
	paper.shut()
	choice.shut()
	settings_page.shut()
	if is_instance_valid(menu.asking): menu.asking.shut()
	menu.shut()
	var open_pile: Array = Screen._pile.duplicate()
	open_pile.reverse()
	for scr in open_pile:
		if is_instance_valid(scr) and scr.is_open() and _owner != null and _owner.is_ancestor_of(scr): scr.shut()
	clear_subtitle()


func sync_layers(started: bool, in_scene: bool) -> void:
	var blocked := Screen.any_open()
	hud_layer.visible = started and not blocked
	touch_layer.visible = started and not blocked
	sub_layer.visible = in_scene and not blocked
	if not started or blocked: touch.show_state("")


func sync_hud(dt: float, ctx: Dictionary) -> void:
	_notice_left = maxf(0.0, _notice_left - dt)
	var started: bool = bool(ctx.get("started", false))
	var in_scene: bool = bool(ctx.get("in_scene", false))
	sync_layers(started, in_scene)
	var room: Vector2 = _owner.get_viewport().get_visible_rect().size
	var cut := Screen.cut_off(touch, room)
	notice_label.visible = _notice_left > 0.0 and not in_scene
	clock_label.visible = not in_scene
	clock_label.text = str(ctx.get("clock_text", ""))
	clock_label.position = Vector2(maxf(20.0, cut.x + 12.0), maxf(16.0, cut.y + 12.0))
	notice_label.position = Vector2((room.x - notice_label.size.x) * 0.5, room.y * 0.22)
	if in_scene:
		marks.show_marks(ctx.camera, [])
		lesson_card.visible = false
		_sync_subtitle(str(ctx.get("speaker", "")), str(ctx.get("words", "")), room)
		var skip_word := say("hud.skip_again" if bool(ctx.get("asks_skip", false)) else "hud.skip")
		if keys.device == "touch":
			hint.show_rows([])
		else:
			hint.show_rows([[[keys.cap("hurry"), say("hud.hurry")], [keys.cap("skip"), skip_word]]])
			hint.position = Vector2((room.x - hint.size.x) * 0.5, room.y - hint.size.y - maxf(12.0, cut.w + 8.0))
		touch.taken = []
		touch.prompts = []
		touch.show_state("scene")
		return
	clear_subtitle()
	var at: Vector3 = ctx.player_pos
	var seated: bool = bool(ctx.get("seated", false))
	var spot_row := spots.hint(at, seated, keys.cap, "use")
	var rows := []
	if not spot_row.is_empty():
		rows.append([[spot_row.cap, say(spot_row.label, spot_row.get("vars", {}), keys.cap), 1.0]])
	if keys.device != "touch":
		rows.append([[keys.cap("journal"), say("ui.journal"), 0.65], [keys.cap("pause"), say("key.pause"), 0.65]])
	hint.show_rows(rows)
	hint.position = Vector2((room.x - hint.size.x) * 0.5, room.y - hint.size.y - maxf(18.0, cut.w + 12.0))
	var lrow: Dictionary = ctx.get("lesson", {})
	var ltext := say(lrow.get("text", ""), {}, keys.cap) if not lrow.is_empty() else ""
	lesson_card.present(lrow, ltext, keys.cap, keys.cap("use"), say("hud.hide_tips"))
	var away: Array = []
	if not bool(ctx.get("can_wait", false)): away.append("wait")
	touch.show_state("play", {"calls": ["use"] if not spot_row.is_empty() else [], "away": away})
	var top_clear := maxf(18.0, cut.y + 12.0)
	for b in touch.buttons:
		if b.seat == "top": top_clear = maxf(top_clear, b.rect.end.y + 10.0)
	var narrow := room.x < 600.0
	if narrow:
		lesson_card.position = Vector2(maxf(12.0, (room.x - lesson_card.size.x) * 0.5), maxf(top_clear, 52.0))
	else:
		lesson_card.position = Vector2(room.x - lesson_card.size.x - maxf(18.0, cut.z + 12.0), top_clear)
	touch.taken = [lesson_card.get_rect()] if lesson_card.visible else []
	touch.prompts = []
	var goal_marks: Array = ctx.get("goal_marks", [])
	var taken: Array = [hint.get_rect()] + ([lesson_card.get_rect()] if lesson_card.visible else [])
	for r in touch.places(): taken.append(r)
	marks.taken = taken
	marks.show_marks(ctx.camera, goal_marks)


func eval_card_rows(raw_rows: Array, line, regard) -> Array:
	var out := []
	for row in raw_rows:
		if not row is Array or row.size() < 2: continue
		var val: Variant = row[1]
		if val is Dictionary:
			if val.has("standing"):
				var who := str(val.standing)
				var prefix := str(val.get("prefix", "standing."))
				val = func() -> String:
					return say(prefix + str(regard.person(who).step_id())) if regard else ""
			elif val.has("first"):
				var branches: Array = val.first.duplicate(true)
				var fallback: Variant = val.get("else", "")
				val = func() -> String:
					for item in branches:
						if item is Array and item.size() >= 2 and line != null:
							var conds: Array = item[0] if item[0] is Array else [item[0]]
							if line.holds(conds): return say(item[1])
					return say(fallback)
		out.append([row[0], val])
	return out


func dispose() -> void:
	clear_screens()
	if presenting:
		presenting._ways.clear()
		presenting.cancel()
	presenting = null
	settings = null


func _sync_subtitle(speaker: String, words: String, room: Vector2) -> void:
	if not bool(settings.of("subtitles")) or words == "":
		clear_subtitle()
		return
	var who_name := say(speaker) if speaker != "" else ""
	var text := "%s: %s" % [who_name, words] if who_name != "" else words
	var bottom_pad := -118.0 if keys.device == "touch" else -76.0
	var key := "%s|%s|%s|%d|%d" % [text, settings.of("subtitle_size"), settings.of("subtitle_ground"), int(room.x), int(bottom_pad)]
	if key == _sub_key: return
	_sub_key = key
	clear_subtitle(false)
	subtitle_box.offset_bottom = bottom_pad
	subtitle_box.offset_top = bottom_pad - 320.0
	var unit := maxf(1.0, minf(room.x / 1280.0, room.y / 720.0))
	var panel := Look.subtitle(text, unit, float(settings.of("subtitle_size")), float(settings.of("subtitle_ground")))
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var pad := 36.0 if room.x < 600.0 else 160.0
	panel.custom_minimum_size.x = minf(840.0 * unit, maxf(200.0, room.x - pad))
	subtitle_box.add_child(panel)


func _on_visibility_changed() -> void:
	if _sync_fn.is_valid(): _sync_fn.call()


func _build_menu(manifest: Dictionary, keep, cfg: Dictionary) -> void:
	menu.title = manifest.get("title", "game.title")
	menu.line = manifest.get("subtitle", "game.subtitle")
	var slots: Array = cfg.get("slots", ["auto", "1", "2", "3"])
	var fallback_stop := str(manifest.get("title", "game.title"))
	var slot_info := func(d: Dictionary) -> Dictionary:
		return {"says": str(d.get("stop_name", fallback_stop)), "note": str(d.get("clock_text", ""))}
	var can_save_fn: Callable = cfg.get("can_save", func() -> bool: return true)
	var started_fn: Callable = cfg.get("is_started", func() -> bool: return false)
	var credits_parts: Array = manifest.get("credits", [{"head": "hud.credits_head", "text": "hud.credits_body"}])
	var pages := {
		"title": {"rows": [
			{"id": "continue", "on": func() -> bool: return keep != null and keep.has("auto")},
			"new",
			{"id": "load", "on": func() -> bool: return keep != null and not keep.all(slots).is_empty()},
			"settings",
			"credits",
			"quit",
		]},
		"pause": {"rows": [
			"resume",
			{"id": "journal", "says": "ui.journal"},
			{"id": "save", "shut": func() -> Variant: return "" if can_save_fn.call() else "hud.cant_save"},
			"load",
			"settings",
			{"id": "to_title", "loses": started_fn},
			"quit",
		]},
		"journal": {"screen": journal},
		"save": {"slots": slots, "keep": keep, "writes": true, "own": ["auto"], "tells": slot_info},
		"load": {"slots": slots, "keep": keep, "tells": slot_info},
		"settings": {"screen": settings_page},
		"credits": {"parts": credits_parts},
	}
	var extra_pages: Dictionary = cfg.get("extra_menu_pages", {})
	for pid in extra_pages: pages[pid] = extra_pages[pid]
	var customize_fn: Callable = cfg.get("customize_menu", Callable())
	if customize_fn.is_valid(): customize_fn.call(pages)
	menu.pages = pages


static func _make_loc(manifest: Dictionary, data_root: String, key_ids := {}) -> Loc:
	var langs: Array = []
	for l in manifest.get("languages", []):
		if l is String and l != "": langs.append(l)
	if langs.is_empty(): langs = ["en"]
	var vars_set := {}
	for v in STANDARD_VARS: vars_set[v] = true
	for v in manifest.get("placeholders", []):
		var pname := str(v)
		if not key_ids.has(pname): vars_set[pname] = true
	var tables_cfg: Variant = {}
	var files: Variant = manifest.get("files", {})
	var texts_spec: Variant = files.get("texts") if files is Dictionary else null
	if texts_spec is Dictionary:
		var loaded := {}
		for lang in langs:
			var rel := str(texts_spec.get(lang, ""))
			if rel == "": continue
			var path := rel if rel.begins_with("res://") or rel.begins_with("/") else data_root.path_join(rel)
			if FileAccess.file_exists(path):
				var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
				if got is Dictionary: loaded[lang] = got
		tables_cfg = loaded
	elif texts_spec is String and texts_spec != "":
		tables_cfg = texts_spec if texts_spec.begins_with("res://") or texts_spec.begins_with("/") else data_root.path_join(texts_spec)
	var loc_cfg := {
		"languages": langs,
		"tables": tables_cfg,
		"variables": vars_set.keys(),
		"saving": manifest.get("saving_messages", {"Could not save": "hud.save_failed"}),
	}
	for opt in ["money", "grouping", "caps", "default_name", "name_pattern"]:
		if manifest.has(opt): loc_cfg[opt] = manifest[opt]
	return Loc.new(loc_cfg)


static func _language_names(manifest: Dictionary, langs: Array) -> Dictionary:
	var out := {}
	var given: Variant = manifest.get("language_names", {})
	for l in langs:
		var code := str(l)
		out[code] = str(given.get(code, code)) if given is Dictionary else code
	return out
