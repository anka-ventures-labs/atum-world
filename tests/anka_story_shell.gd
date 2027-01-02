extends SceneTree
# Story shell: spots, edge/dodging marks, data-driven loc, lesson card and Look fonts.
# Two unlike settings on invented data: (A) a bilingual Vietnamese/English town errand,
# and (B) an English/French coast walk.
#   godot --headless --path . --script tests/anka_story_shell.gd -- WORK_DIR

const Spots := preload("res://addons/anka_world/interface/spots.gd")
const Marks := preload("res://addons/anka_world/interface/marks.gd")
const Loc := preload("res://addons/anka_world/interface/loc.gd")
const LessonCard := preload("res://addons/anka_world/interface/lesson_card.gd")
const Look := preload("res://addons/anka_world/interface/look.gd")
const Keep := preload("res://addons/anka_world/interface/keep.gd")

const VN_LETTER := ("(?:[b-dđghklmnpqrstvx]|[àáảãạằắẳẵặầấẩẫậèéẻẽẹềếểễệìíỉĩịòóỏõọồốổỗộờớởỡợùúủũụừứửữựỳýỷỹỵ]"
	+ "|(?:a[\u0306\u0302]?|e\u0302?|o[\u0302\u031B]?|u\u031B?|[iyăâêôơư])"
	+ "[\u0300\u0301\u0309\u0303\u0323]?|[aeo]\u0323\u0302|a\u0323\u0306)")
const VN_COMPOSED := "ÀÁÂÃÈÉÊÌÍÒÓÔÕÙÚÝàáâãèéêìíòóôõùúýĂăĐđĨĩŨũƠơƯưẠạẢảẤấẦầẨẩẪẫẬậẮắẰằẲẳẴẵẶặẸẹẺẻẼẽẾếỀềỂểỄễỆệỈỉỊịỌọỎỏỐốỒồỔổỖỗỘộỚớỜờỞởỠỡỢợỤụỦủỨứỪừỬửỮữỰựỲỳỴỵỶỷỸỹ"

var failed := 0


func check(ok: bool, label: String) -> void:
	if ok: return
	failed += 1
	push_error("FAIL: " + label)


func _initialize() -> void:
	run.call_deferred(OS.get_cmdline_user_args())


func run(args: PackedStringArray) -> void:
	var work := args[0] if not args.is_empty() else OS.get_user_data_dir().path_join("anka_story_shell_tmp")
	DirAccess.make_dir_recursive_absolute(work)
	town_errand_spots()
	await town_errand_marks()
	town_errand_loc(work)
	coast_walk_spots_and_loc(work)
	lesson_cards()
	look_vietnamese_and_fallback()
	if failed == 0: print("ANKA STORY_SHELL OK")
	quit(mini(failed, 1))


func _write_json(path: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


# Setting A: bilingual Vietnamese/English town errand — spots with walking/seated player,
# overlapping spots, priority, moving node and freed node cleanup.
func town_errand_spots() -> void:
	var spots := Spots.new()
	var fired := []
	var courier := Node3D.new()
	root.add_child(courier)
	courier.position = Vector3(10.0, 0.0, 5.0)
	spots.offer("errand.stall", Vector3(10.5, 0.0, 5.0), 2.5, "prompt.buy", func(): fired.append("stall"))
	spots.offer("errand.courier", courier, 2.0, "prompt.hand_over", func(): fired.append("courier"), {"who": "An"}, {"first": true})
	spots.offer("errand.gate", Vector3(10.2, 0.0, 5.0), 3.0, "prompt.pass", func(): fired.append("gate"), {}, {"car": "only"})
	spots.offer("errand.parcel", Vector3(10.8, 0.0, 5.0), 3.0, "prompt.drop", func(): fired.append("parcel"), {}, {"car": "also"})
	# On foot at (10.4, 0, 5.0): stall is closer (0.1 m) than courier (0.4 m), but courier has first=true.
	var pick := spots.near(Vector3(10.4, 0.0, 5.0), false)
	check(pick.get("id") == "errand.courier", "town spots: first wins over closer overlapping spot")
	check(spots.use(Vector3(10.4, 0.0, 5.0), false) and fired == ["courier"], "town spots: use triggers nearest")
	# Moving the Node3D moves the spot out of reach so stall wins.
	courier.position = Vector3(30.0, 0.0, 5.0)
	check(spots.near(Vector3(10.4, 0.0, 5.0), false).get("id") == "errand.stall", "town spots: follows moving node")
	# Seated at the same place: foot-only stall is skipped, car-only gate beats farther car-also parcel.
	check(spots.near(Vector3(10.4, 0.0, 5.0), true).get("id") == "errand.gate", "town spots: seated picks car-only over foot-only")
	spots.drop("errand.gate")
	check(spots.near(Vector3(10.4, 0.0, 5.0), true).get("id") == "errand.parcel", "town spots: drop falls back to car-also")
	# Freeing the node prunes its row cleanly.
	courier.free()
	spots.near(Vector3(30.0, 0.0, 5.0), false)
	check(not spots.rows.has("errand.courier"), "town spots: freed node pruned")
	spots.offer("shop.tea", Vector3.ZERO, 2.0, "prompt.tea", func(): fired.append("tea"))
	spots.clear("errand.")
	check(not spots.rows.has("errand.stall") and spots.rows.has("shop.tea"), "town spots: prefix clear leaves other spots")
	check(not spots.use(Vector3(50.0, 0.0, 50.0), false), "town spots: use returns false out of reach")


# Setting A: marks with four occupied panels, goal behind camera, two-degree dead band,
# goal ahead while looking down, preserved order, and opt-in default.
func town_errand_marks() -> void:
	var stage := SubViewport.new()
	stage.size = Vector2i(800, 450)
	root.add_child(stage)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.6, 0.0)
	stage.add_child(camera)
	var marks := Marks.new()
	stage.add_child(marks)
	await process_frame

	# Default behaviour (edges == false): behind-camera and off-screen marks are dropped.
	var behind := {"at": Vector3(0.0, 1.6, 20.0), "label": "Chợ · 20 m", "key": "•", "near": 1.0}
	var ahead := {"at": Vector3(0.0, 1.6, -15.0), "label": "Quán · 15 m", "key": "•", "near": 1.0}
	marks.show_marks(camera, [behind, ahead])
	check(marks.marks.size() == 1 and marks.marks[0].label == ahead.label, "marks default: drops behind-camera goal")

	# Opt-in edge arrows + four occupied panels, including right/left edges where arrows land.
	marks.edges = true
	var panels := [
		Rect2(16, 16, 220, 64),
		Rect2(560, 16, 224, 64),
		Rect2(16, 360, 220, 74),
		Rect2(600, 195, 190, 60),
	]
	marks.taken = panels
	var right_behind := {"at": Vector3(4.0, 1.6, 20.0), "label": "Bến tàu · 20 m", "key": "•", "near": 1.0}
	marks.show_marks(camera, [right_behind, ahead])
	check(marks.marks.size() == 2, "marks edges: keeps off-screen and on-screen marks")
	check(marks.marks[0].label == right_behind.label and marks.marks[1].label == ahead.label, "marks edges: preserves order when only second is in front")
	check(marks.marks[0].key == "→" and marks.marks[1].key == "•", "marks edges: behind-right gets right arrow, ahead keeps dot")
	var room := Rect2(Vector2.ZERO, Vector2(800, 450)).grow(-8.0)
	for i in marks.marks.size():
		var plate := marks.plate_of(marks.marks[i])
		check(room.encloses(plate), "marks edges: mark %d stays inside room" % i)
		for j in panels.size():
			check(not plate.intersects(panels[j]), "marks edges: mark %d stays clear of panel %d" % [i, j])
	check(not marks.plate_of(marks.marks[0]).intersects(marks.plate_of(marks.marks[1])), "marks edges: two marks stay clear of each other")

	# A name that is wider than the room: smaller letters first, then without its end, and always inside.
	marks.taken = []
	for wide: float in [200.0, 110.0]:
		marks.inside = Rect2(10, 10, wide, 300)
		marks.show_marks(camera, [{"at": Vector3(0.0, 1.6, -15.0), "label": "Nói chuyện với Linh ở bến tàu", "key": "E", "near": 1.0}])
		check(marks.inside.encloses(marks.plate_of(marks.marks[0])), "marks: a long name stays inside %d pixels" % int(wide))
		check(marks.letters(marks.marks[0].fit) >= 11, "marks: a long name keeps letters of 11 points")
	check(marks.marks[0].label.ends_with("…"), "marks: a name loses its end where smaller letters are not enough")
	marks.inside = Rect2()
	marks.taken = panels

	# Two-degree behind-camera dead band: start 5 deg to the right of straight behind,
	# then wiggle +-0.5 deg across straight behind. Side must not flicker until past 2 deg.
	marks.taken = []
	var dead_behind := {"at": Vector3(0.0, 1.6, 30.0), "label": "Cầu · 30 m", "key": "•", "near": 1.0}
	camera.rotation = Vector3(0.0, deg_to_rad(-5.0), 0.0)
	marks.show_marks(camera, [dead_behind])
	var first_side: String = marks.marks[0].key
	check(first_side == "→", "marks dead band: starts on right side")
	for deg in [0.5, -0.5, 0.5, -0.5, 1.2, -1.2]:
		camera.rotation = Vector3(0.0, deg_to_rad(deg), 0.0)
		marks.show_marks(camera, [dead_behind])
		check(marks.marks[0].key == first_side, "marks dead band: keeps side at %.1f deg behind" % deg)
	camera.rotation = Vector3(0.0, deg_to_rad(5.0), 0.0)
	marks.show_marks(camera, [dead_behind])
	check(marks.marks[0].key == "←", "marks dead band: flips once past two degrees")

	# Goal straight ahead while looking steeply down stays ahead (keeps its key, clamped vertically).
	camera.rotation = Vector3(-0.9, 0.0, 0.0)
	marks.show_marks(camera, [ahead])
	check(marks.marks.size() == 1 and marks.marks[0].key == "•" and absf(marks.marks[0].p.x - 400.0) < 20.0,
		"marks edges: straight ahead while looking down keeps original key")

	# Direct static beside() check: moves off obstacle by shortest path inside room.
	var obstacle := Rect2(100, 100, 80, 40)
	var moved := Marks.beside(Rect2(110, 105, 60, 24), [obstacle], Rect2(0, 0, 400, 300))
	check(not Rect2(moved, Vector2(60, 24)).intersects(obstacle) and Rect2(0, 0, 400, 300).encloses(Rect2(moved, Vector2(60, 24))),
		"marks beside: avoids obstacle inside room")

	stage.free()


# Setting A: bilingual Vietnamese/English loc tables, live signal, names, grouping, caps,
# safe token rendering and all Keep trouble messages.
func town_errand_loc(work: String) -> void:
	var dir := work.path_join("town_loc")
	_write_json(dir.path_join("ui_en.json"), {
		"money": "{amount} coin",
		"prompt.take": "[E] Pick up {item} from {who}",
		"prompt.board": "[F] Board {vehicle}",
		"prompt.skip": "Press [Esc] to skip",
		"prompt.task": "[E] Start: {task}",
		"fine": "Fee {fine} coin",
		"save.failed": "Save could not be written",
		"save.damaged": "Last save was corrupted",
		"save.partial": "Part of the last save was missing",
		"save.locked": "Last save is unreadable and kept safe",
		"save.newer": "Save belongs to a newer release",
		"save.blocked": "Browser storage blocked saving",
	})
	_write_json(dir.path_join("ui_vi.json"), {
		"money": "{amount} xu",
		"prompt.take": "[E] Nhận {item} từ {who}",
		"prompt.board": "[F] Lên {vehicle}",
		"prompt.skip": "Nhấn [Esc] để bỏ qua",
		"prompt.task": "[E] Bắt đầu: {task}",
		"fine": "Phí {fine} xu",
		"save.failed": "Không thể lưu",
		"save.damaged": "Bản lưu trước bị hỏng",
		"save.partial": "Một phần bản lưu không đọc được",
		"save.locked": "Bản lưu bị khoá và được giữ nguyên",
		"save.newer": "Bản lưu thuộc phiên bản mới hơn",
		"save.blocked": "Trình duyệt chặn việc lưu trò chơi",
	})
	var saving_keys := {
		"Could not save": "save.failed",
		"The last save was damaged": "save.damaged",
		"Part of the last save could not be read": "save.partial",
		Keep.SHUT: "save.locked",
		Keep.NEWER: "save.newer",
		Keep.STORAGE_BLOCKED: "save.blocked",
	}
	var loc := Loc.new({
		"languages": ["en", "vi"],
		"tables": dir.path_join("ui_%s.json"),
		"variables": ["amount", "fine", "item", "who", "vehicle", "task"],
		"money": ["amount", "fine"],
		"grouping": {"en": ",", "vi": "."},
		"caps": {"[E]": "use", "[F]": "ride", "[Esc]": "skip"},
		"default_name": "Bình",
		"name_pattern": "\\A(?=\\S)(?:" + VN_LETTER + "| ){1,12}(?<! )\\z",
		"saving": saving_keys,
	})
	var heard := []
	loc.changed.connect(func(lang): heard.append(lang))
	var cap := func(id): return {"use": "Q", "ride": "R", "skip": "Tab", "heavy": "RMB", "task": "WRONG"}.get(id, "")
	var pair := {"en": "{player} brings {item}", "vi": "{player} mang {item}"}

	check(loc.language == "en" and loc.player_name == "Bình", "town loc: defaults")
	check(loc.set_player_name("Đặng Ánh Thư"), "town loc: 12-letter Vietnamese name")
	check(loc.set_player_name("Nguye\u0302\u0303n"), "town loc: decomposed Vietnamese name")
	check(loc.set_player_name("Đỗ Mỹ"), "town loc: accented Vietnamese name")
	for bad in ["", " ", "123", "A_B", "Đạt!", "A\nB", "A🙂", "Ю", "\u0301", "Đặng Ánh Thư\u0301a", "aaaaaaaaaaaaa"]:
		check(not loc.set_player_name(bad) and loc.player_name == "Đỗ Mỹ", "town loc: rejects invalid name " + bad)

	check(loc.pick(pair, {"item": "tea"}) == "Đỗ Mỹ brings tea", "town loc: pair in EN")
	check(loc.t("money", {"amount": 500000}) == "500,000 coin", "town loc: EN grouping")
	check(loc.t("prompt.board", {"vehicle": "Ferry"}, cap) == "[R] Board Ferry", "town loc: [F] cap")
	check(loc.t("prompt.skip", {}, cap) == "Press [Tab] to skip", "town loc: [Esc] cap")

	loc.set_language("vi")
	check(loc.pick(pair, {"item": "trà"}) == "Đỗ Mỹ mang trà", "town loc: live switch pair in VI")
	check(loc.t("prompt.take", {"item": "gói hàng", "who": "Tám"}, cap) == "[Q] Nhận gói hàng từ Tám", "town loc: [E] cap in VI")
	check(loc.format_number(500000) == "500.000" and loc.format_number(-1000) == "-1.000" and loc.format_number(0) == "0", "town loc: VI number grouping")
	check(loc.t("fine", {"fine": 500000.0}, cap) == "Phí 500.000 xu", "town loc: float money grouped")

	loc.set_language("vi")
	loc.set_language("xx")
	loc.set_language("en")
	check(heard == ["vi", "en"] and loc.language == "en", "town loc: changed signal fires only on real switch")

	# Inserted text must never become a binding, and missing variables must not resolve as caps.
	var tricky := {"en": "{task} {heavy} {item} {player}"}
	check(loc.pick(tricky, {"task": "shift", "item": "[E]"}, cap) == "shift RMB [E] Đỗ Mỹ", "town loc: inserted [E] stays literal")
	check(loc.pick(tricky, {"task": "shift", "item": "{heavy}"}, cap) == "shift RMB {heavy} Đỗ Mỹ", "town loc: inserted {heavy} stays literal")
	check(loc.t("prompt.task", {}, cap) == "[Q] Start: {task}", "town loc: missing variable is not a cap")

	# Every message keep.gd can emit maps through saving() in both languages.
	var keep_src := FileAccess.get_file_as_string("res://addons/anka_world/interface/keep.gd")
	var found := RegEx.create_from_string('(?:trouble = |why := |const (?:SHUT|NEWER|STORAGE_BLOCKED) := )"([^"]{2,})"').search_all(keep_src)
	check(found.size() == saving_keys.size(), "town loc: matches every Keep trouble string")
	for lang in ["en", "vi"]:
		loc.set_language(lang)
		for hit in found:
			var raw := hit.get_string(1)
			var out := loc.saving(raw)
			check(out != raw and not out.begins_with("save."), "town loc: saving(%s) in %s" % [raw, lang])


# Setting B: English / French coast walk — space & custom money grouping, remapped key,
# multi-byte names, real damaged Keep save translated, and coast spots.
func coast_walk_spots_and_loc(work: String) -> void:
	var dir := work.path_join("coast_loc")
	_write_json(dir.path_join("en.json"), {
		"toll": "Bridge toll {toll} cr",
		"act": "[E] Ring bell at {place}",
		"save.damaged": "Coast journal was damaged; restored backup",
		"save.partial": "Part of the coast journal was reset",
		"save.newer": "Coast journal needs a newer build",
	})
	_write_json(dir.path_join("fr.json"), {
		"toll": "Péage {toll} cr",
		"act": "[E] Sonner à {place}",
		"save.damaged": "Carnet côtier endommagé ; réserve chargée",
		"save.partial": "Une partie du carnet côtier a été réinitialisée",
		"save.newer": "Ce carnet demande une version plus récente",
	})
	_write_json(dir.path_join("in.json"), {"toll": "Toll {toll}"})
	var loc := Loc.new({
		"languages": ["en", "fr", "in"],
		"tables": dir,
		"variables": ["place"],
		"money": ["toll"],
		"grouping": {"en": ",", "fr": " ", "in": {"separator": ",", "first": 3, "rest": 2}},
		"caps": {"[E]": "use"},
		"default_name": "Claire",
		"name_pattern": "\\A(?=\\S)[\\p{L} '-]{1,20}(?<! )\\z",
		"saving": {
			"The last save was damaged": "save.damaged",
			"Part of the last save could not be read": "save.partial",
			Keep.NEWER: "save.newer",
		},
	})
	# Multi-byte European names
	for good in ["Åsa-Linnéa", "Łukasz", "O'Brien", "Þór"]:
		check(loc.set_player_name(good) and loc.player_name == good, "coast loc: accepts " + good)
	for bad in ["", "   ", "123", "Åsa!", "A_B"]:
		check(not loc.set_player_name(bad) and loc.player_name == "Þór", "coast loc: rejects " + bad)

	# Remapped key
	var remap := {"use": "G"}
	var cap := func(id): return remap.get(id, "")
	check(loc.t("act", {"place": "Cove"}, cap) == "[G] Ring bell at Cove", "coast loc: remapped key EN")
	loc.set_language("fr")
	check(loc.t("act", {"place": "Crique"}, cap) == "[G] Sonner à Crique", "coast loc: remapped key FR")
	check(loc.t("toll", {"toll": 1234567}) == "Péage 1 234 567 cr", "coast loc: FR space grouping")
	loc.set_language("in")
	check(loc.t("toll", {"toll": 1234567}) == "Toll 12,34,567", "coast loc: custom 3+2 grouping")

	# Real damaged save through Keep
	var keep := Keep.new(work.path_join("coast_save/trip"), 1)
	check(keep.write("auto", {"miles": 12, "camp": "North Head"}), "coast save: write first save")
	check(keep.write("auto", {"miles": 19, "camp": "Lighthouse"}), "coast save: write second save so .old exists")
	var broken := FileAccess.open(keep.file("auto"), FileAccess.WRITE)
	broken.store_string("CORRUPTED_BYTES_NOT_A_SAVE")
	broken.close()
	var loaded := keep.read("auto", {"miles": 0, "camp": ""})
	check(loaded.get("camp") == "North Head" and keep.trouble == "The last save was damaged", "coast save: Keep detects damaged save and falls back to .old")
	loc.set_language("en")
	check(loc.saving(keep.trouble) == "Coast journal was damaged; restored backup", "coast save: EN damaged message")
	loc.set_language("fr")
	check(loc.saving(keep.trouble) == "Carnet côtier endommagé ; réserve chargée", "coast save: FR damaged message")

	# Coast spots: viewpoint (foot only) vs layby (car only) vs ferry barrier (both)
	var spots := Spots.new()
	var did := []
	spots.offer("coast.cairn", Vector3(0, 0, 0), 2.0, "prompt.cairn", func(): did.append("cairn"))
	spots.offer("coast.layby", Vector3(0.5, 0, 0), 2.0, "prompt.park", func(): did.append("layby"), {}, {"car": "only"})
	spots.offer("coast.barrier", Vector3(1.5, 0, 0), 2.5, "prompt.toll", func(): did.append("barrier"), {}, {"car": "also"})
	check(spots.use(Vector3(0.2, 0, 0), false) and did == ["cairn"], "coast spots: walking triggers cairn")
	check(spots.use(Vector3(0.2, 0, 0), true) and did == ["cairn", "layby"], "coast spots: seated triggers layby")


# Both settings on LessonCard: default English words, Vietnamese custom parameters,
# remapped keys updating card, word wrap + fits(), click dismiss and hide/reshow.
func lesson_cards() -> void:
	var card := LessonCard.new()
	root.add_child(card)
	var dismissed_count := [0]
	card.dismissed.connect(func(): dismissed_count[0] += 1)
	var keys := {"use": "G", "tips": "K"}
	var cap := func(id): return keys.get(id, "")

	# Setting B: default English parameters ("Look" and "Hide tips") + remapped key
	card.present({"id": "c1"}, "Walk down to the breakwater before the tide turns.", cap)
	check(card.visible and card._key == "Look" and card._dismiss == "K   Hide tips", "lesson card: default Look and Hide tips")
	check(card._lines.size() >= 2 and card.fits(), "lesson card: wraps and fits")

	# Remap tips key while full text stays identical: card must refresh _dismiss.
	keys["tips"] = "J"
	card.present({"id": "c1"}, "Walk down to the breakwater before the tide turns.", cap)
	check(card._dismiss == "J   Hide tips", "lesson card: updates on remapped key even when text unchanged")

	# Setting A: Vietnamese parameters + action key
	card.present({"action": "use"}, "Nhấn để trao gói hàng cho chủ tiệm trước giờ đóng cửa.", cap, "Nhìn", "Ẩn gợi ý")
	check(card._key == "G" and card._dismiss == "J   Ẩn gợi ý" and card.fits(), "lesson card: Vietnamese params fit")

	# Click emits dismissed
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(20, 20)
	card._gui_input(click)
	check(dismissed_count[0] == 1, "lesson card: left click emits dismissed")

	# Empty row hides and clears text, re-presenting the same text shows it again.
	card.present({}, "still here", cap)
	check(not card.visible and card.text == "", "lesson card: empty row hides and clears")
	card.present({"action": "use"}, "Nhấn để trao gói hàng cho chủ tiệm trước giờ đóng cửa.", cap, "Nhìn", "Ẩn gợi ý")
	check(card.visible and not card._lines.is_empty(), "lesson card: re-showing same text works")

	# Overlong token fails fits()
	card.present({"key_label": "SUPERLONGKEYLABEL"}, "A".repeat(40), cap, "Look", "Very long hide tips text")
	check(not card.fits(), "lesson card: detects overflow")
	# Badge ink comes from Look.legible() on any Look.fresh colour (including dark teal or amber).
	var saved_fresh := Look.fresh
	for swatch in [Color("98f0ce"), Color("e09a36"), Color("183548"), Color("0d3934")]:
		Look.fresh = swatch
		var ink := LessonCard.badge_ink()
		check(Look.contrast(ink, Look.fresh) >= 4.5, "lesson card: badge ink legible on %s (contrast %.2f)" % [swatch.to_html(), Look.contrast(ink, Look.fresh)])
	Look.fresh = saved_fresh
	card.free()


# Every Vietnamese letter (composed NFC and decomposed NFD) has a glyph in every Look font,
# Inter weights apply to Vietnamese, Latin text metrics stay identical, and add_fallback works.
func look_vietnamese_and_fallback() -> void:
	var ts := TextServerManager.get_primary_interface()
	var decomposed: Array[String] = []
	var tones := ["\u0300", "\u0301", "\u0309", "\u0303", "\u0323"]
	for base in ["a", "e", "i", "o", "u", "y", "A", "E", "I", "O", "U", "Y"]:
		for t in tones: decomposed.append(base + t)
	for base in ["a\u0306", "a\u0302", "e\u0302", "o\u0302", "o\u031B", "u\u031B", "A\u0306", "A\u0302", "E\u0302", "O\u0302", "O\u031B", "U\u031B"]:
		decomposed.append(base)
		for t in tones: decomposed.append(base + t)

	var faces := {
		"TITLE": Look.TITLE,
		"STORY": Look.STORY,
		"LOGO": Look.LOGO,
		"NUMBER": Look.NUMBER,
		"PLAIN": Look.PLAIN,
		"inter(540)": Look.inter(540),
		"inter(720)": Look.inter(720),
	}
	for name in faces:
		var font: Font = faces[name]
		var missing_nfc := 0
		for ch in VN_COMPOSED:
			if not font.has_char(ch.unicode_at(0)): missing_nfc += 1
		check(missing_nfc == 0, "fonts %s: %d composed Vietnamese letters missing" % [name, missing_nfc])
		var missing_nfd := 0
		var rids := font.get_rids()
		for seq in decomposed:
			var rid := ts.create_shaped_text()
			ts.shaped_text_add_string(rid, seq, rids, 20)
			ts.shaped_text_shape(rid)
			for g in ts.shaped_text_get_glyphs(rid):
				if g.index == 0 or not g.font_rid.is_valid():
					missing_nfd += 1
					break
			ts.free_rid(rid)
		check(missing_nfd == 0, "fonts %s: %d decomposed Vietnamese letters missing" % [name, missing_nfd])

	# Inter weight variation applies to Vietnamese fallback letters, not only base Latin.
	var vn_line := "ĐĂƠƯỆỰỞỮẶẮđăơưệựởữặắ"
	check(Look.wide(vn_line, Look.inter(800), 40) > Look.wide(vn_line, Look.inter(400), 40) + 4.0,
		"fonts: Look.inter(800) renders Vietnamese heavier than Look.inter(400)")

	# Latin text renders with identical metrics to base Latin-only font.
	var plain: FontFile = Look.PLAIN
	var saved := plain.fallbacks.duplicate()
	var with_fb := plain.get_string_size("Harbour Street 12:59 PM $50.00", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	plain.fallbacks = []
	var latin_only := plain.get_string_size("Harbour Street 12:59 PM $50.00", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	plain.fallbacks = saved
	check(with_fb == latin_only, "fonts: Latin text metrics unchanged by fallbacks")

	# Custom script fallback attaches to base faces, cached inter() faces and future inter() faces.
	var extra := FontFile.new()
	Look.add_fallback(extra)
	check(Look.TITLE.fallbacks.has(extra) and Look.PLAIN.fallbacks.has(extra), "fonts: add_fallback reaches base faces")
	check(Look.inter(540).fallbacks.has(extra), "fonts: add_fallback reaches cached inter face")
	check(Look.inter(610).fallbacks.has(extra), "fonts: add_fallback reaches future inter face")

	# Marks accepts a custom font (such as Look.PLAIN) so Vietnamese/Latin-extended marks measure and draw with it.
	var vn_marks := Marks.new()
	vn_marks.font = Look.PLAIN
	var plate := vn_marks.plate_of({"p": Vector2(120, 80), "key": "E", "label": "Nói chuyện với Linh", "near": 1.0})
	check(plate.size.x > 100.0 and vn_marks._face() == Look.PLAIN, "marks: custom font is used for measurement and drawing")
	vn_marks.free()
