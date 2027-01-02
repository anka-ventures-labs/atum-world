extends SceneTree
# The fingers on two invented games: a surveyor on a bright beach in plain English, and a rider at night in Vietnamese with large letters, left-handed. Nothing but synthetic touches, sent the way a
# phone sends them, so that Godot makes its mouse out of the first one as well.
#   godot --headless --path . --script tests/anka_touch.gd                       every check
#   godot --headless --path . --script tests/anka_touch.gd -- lost places        only these parts
#   godot --path . --rendering-method gl_compatibility --script tests/anka_touch.gd -- --pictures FOLDER
# No real phone and no real thumb is in any of this.

const Touch := preload("res://addons/anka_world/interface/touch.gd")
const Keys := preload("res://addons/anka_world/interface/keys.gd")
const Look := preload("res://addons/anka_world/interface/look.gd")
const Loc := preload("res://addons/anka_world/interface/loc.gd")
const Legend := preload("res://addons/anka_world/interface/legend.gd")
const Screen := preload("res://addons/anka_world/interface/screen.gd")
const Settings := preload("res://addons/anka_world/interface/settings.gd")
const View := preload("res://addons/anka_world/camera/view.gd")
const Screens := preload("res://tests/anka_screens.gd")

const WASD := [KEY_W, KEY_A, KEY_S, KEY_D]
const SHORE := [
	{"id": "walk", "keys": WASD, "stick": "left", "says": "Walk", "in": ["foot"], "hint": true, "touch": "move"},
	{"id": "run", "keys": [KEY_SHIFT], "says": "Run", "in": ["foot"], "hint": true, "touch": "edge"},
	{"id": "row", "keys": WASD, "stick": "left", "says": "Row", "in": ["boat"], "hint": true, "touch": "move"},
	{"id": "look", "keys": [], "stick": "right", "says": "Look", "in": ["foot", "boat"], "touch": "look"},
	{"id": "use", "keys": [KEY_E], "says": "Open, take, talk", "short": "Use", "icon": "hand", "in": ["foot", "boat"], "hint": true, "touch": {"foot": "main", "boat": "near"}},
	{"id": "gather", "keys": [KEY_G], "says": "Gather shells", "in": ["foot"], "hint": true, "touch": "hold:use"},
	{"id": "jump", "keys": [KEY_SPACE], "says": "Jump", "icon": "jump", "in": ["foot"], "hint": true, "touch": "near"},
	{"id": "dive", "keys": [KEY_C], "says": "Dive", "in": ["foot"], "hint": true, "touch": "twice:jump"},
	{"id": "net", "keys": [], "mouse": [MOUSE_BUTTON_LEFT], "says": "Cast the net", "short": "Net", "in": ["foot", "boat"], "touch": {"foot": "near", "boat": "main"}},
	{"id": "measure", "keys": [KEY_T], "says": "Measure what is there", "in": ["foot"], "hint": true, "touch": "tap"},
	{"id": "mark", "keys": [KEY_X], "says": "Plant a flag", "in": ["foot"], "touch": "hold"},
	{"id": "anchor", "keys": [KEY_Q], "says": "Drop the anchor", "short": "Anchor", "in": ["boat"], "touch": "near"},
	{"id": "next", "keys": [KEY_ENTER], "says": "Go on", "in": ["talk"], "touch": ["main", "tap"]},
	{"id": "leave", "keys": [KEY_BACKSPACE], "says": "Leave", "in": ["talk"], "touch": "near"},
	{"id": "pause", "keys": [KEY_ESCAPE], "says": "Pause", "short": "", "icon": "pause", "touch": "top"},
	{"id": "map", "keys": [KEY_M], "says": "Map", "icon": "map", "in": ["foot", "boat"], "touch": "top"}]
const NIGHT := [
	{"id": "walk", "keys": WASD, "stick": "left", "says": "k.walk", "in": ["foot", "fight", "aim"], "hint": true, "touch": "move"},
	{"id": "steer", "keys": WASD, "stick": "left", "says": "k.steer", "in": ["ride"], "hint": true, "touch": "move"},
	{"id": "run", "keys": [KEY_SHIFT], "says": "k.run", "in": ["foot", "fight"], "hint": true, "touch": {"foot": ["edge", "side"], "fight": "edge"}},
	{"id": "gallop", "keys": [KEY_SHIFT], "says": "k.gallop", "in": ["ride"], "touch": "edge"},
	{"id": "look", "keys": [], "stick": "right", "says": "k.look", "in": ["foot", "fight", "aim", "ride"], "touch": "look"},
	{"id": "use", "keys": [KEY_E], "says": "k.use", "short": "k.use.s", "icon": "hand", "in": ["foot", "fight", "ride"], "hint": true, "touch": {"foot": "main", "fight": "far", "ride": "far"}},
	{"id": "mount", "keys": [KEY_H], "says": "k.mount", "short": "k.mount.s", "in": ["foot"], "touch": "near"},
	{"id": "crouch", "keys": [KEY_C], "says": "k.crouch", "icon": "down", "in": ["foot", "fight"], "touch": "side"},
	{"id": "strike", "keys": [], "mouse": [MOUSE_BUTTON_LEFT], "says": "k.strike", "in": ["fight"], "touch": ["main", "side"]},
	{"id": "guard", "keys": [KEY_Q], "says": "k.guard", "icon": "shield", "in": ["fight"], "touch": "near"},
	{"id": "dodge", "keys": [KEY_SPACE], "says": "k.dodge", "in": ["fight"], "touch": "near"},
	{"id": "heavy", "keys": [KEY_R], "says": "k.heavy", "in": ["fight"], "touch": "near"},
	{"id": "throw", "keys": [KEY_T], "says": "k.throw", "in": ["fight"], "touch": "far"},
	{"id": "grab", "keys": [KEY_F], "says": "k.grab", "in": ["fight"], "touch": "far"},
	{"id": "heal", "keys": [KEY_V], "says": "k.heal", "icon": "more", "in": ["fight", "ride"], "touch": "far"},
	{"id": "swap", "keys": [KEY_X], "says": "k.swap", "in": ["fight", "aim"], "touch": "far"},
	{"id": "loose", "keys": [], "mouse": [MOUSE_BUTTON_LEFT], "triggers": [JOY_AXIS_TRIGGER_RIGHT], "says": "k.loose", "in": ["aim", "ride"], "touch": "main"},
	{"id": "breath", "keys": [KEY_SHIFT], "says": "k.breath", "short": "k.breath.s", "in": ["aim"], "touch": "near"},
	{"id": "lower", "keys": [KEY_Q], "says": "k.lower", "in": ["aim"], "touch": "near"},
	{"id": "closer", "keys": [KEY_1], "says": "k.closer", "icon": "more", "short": "", "in": ["aim"], "touch": "side"},
	{"id": "further", "keys": [KEY_2], "says": "k.further", "icon": "less", "short": "", "in": ["aim"], "touch": "side"},
	{"id": "lamp", "keys": [KEY_L], "says": "k.lamp", "in": ["ride"], "touch": "near"},
	{"id": "jump", "keys": [KEY_SPACE], "says": "k.jump", "icon": "jump", "in": ["ride"], "touch": "near"},
	{"id": "pause", "keys": [KEY_ESCAPE], "says": "k.pause", "short": "", "icon": "pause", "touch": "top"},
	{"id": "map", "keys": [KEY_M], "says": "k.map", "icon": "map", "in": ["foot", "ride"], "touch": "top"},
	{"id": "bag", "keys": [KEY_B], "says": "k.bag", "in": ["foot", "ride", "fight"], "touch": "top"}]
const VI := {"k.walk": "Đi", "k.steer": "Điều khiển ngựa", "k.run": "Chạy", "k.gallop": "Phi nước đại", "k.look": "Nhìn", "k.use": "Nhặt, mở, nói chuyện", "k.use.s": "Dùng", "k.mount": "Lên ngựa", "k.mount.s": "Lên ngựa", "k.crouch": "Cúi",
	"k.strike": "Đánh", "k.guard": "Đỡ", "k.dodge": "Né", "k.heavy": "Đòn mạnh", "k.throw": "Ném", "k.grab": "Tóm", "k.heal": "Băng", "k.swap": "Đổi vũ khí", "k.loose": "Bắn", "k.breath": "Nín thở", "k.breath.s": "Nín thở", "k.lower": "Hạ cung",
	"k.closer": "Phóng to", "k.further": "Thu nhỏ", "k.lamp": "Đèn", "k.jump": "Nhảy", "k.pause": "Tạm dừng", "k.map": "Bản đồ", "k.bag": "Túi đồ", "tip": "Nhấn {use} để mở cổng."}
const COLOURS := {
	"shore": {"ink": Color("1d2b3a"), "plate": Color("fffaf0f5"), "accent": Color("ff7a59")},
	"night": {"ink": Color("eef1ea"), "plate": Color("101a1ee6"), "accent": Color("f2b65a")}}
# A game draws its own pictures, as paths of an SVG.
const ICONS := {
	"hand": "M8 12V5.5a1.5 1.5 0 0 1 3 0V11 M11 10V4.5a1.5 1.5 0 0 1 3 0V11 M14 10.500V6a1.500 1.500 0 0 1 3 0v8q0 7-6 7-4 0-6-4l-2-4q1.500-2 3 0l2 2",
	"jump": "M5 13l7-7 7 7 M5 19l7-7 7 7", "down": "M5 5l7 7 7-7 M5 11l7 7 7-7", "shield": "M12 2.500l8 3v6q0 7-8 10-8-3-8-10v-6z"}
# width, height, what is cut off, pixels of a point
const PLACES := {
	"phone": [Vector2i(844, 390), Vector4(47, 0, 47, 21), 1.0], "small phone": [Vector2i(667, 375), Vector4.ZERO, 1.0], "upright phone": [Vector2i(390, 844), Vector4(0, 47, 0, 34), 1.0],
	"old phone": [Vector2i(568, 320), Vector4.ZERO, 1.0], "dense phone": [Vector2i(2622, 1206), Vector4(186, 0, 186, 63), 3.0], "notch on one side": [Vector2i(915, 412), Vector4(48, 0, 0, 0), 1.0],
	"small tablet": [Vector2i(1133, 744), Vector4(0, 0, 0, 20), 1.0], "tablet": [Vector2i(1366, 1024), Vector4(0, 0, 0, 20), 1.0]}

var failed := 0
var did := 0


# A game that listens as games do: by events, and by asking once a picture and once a step. It knows nothing of fingers.
class Game extends Node:
	var keys
	var state := "foot"
	var heard := []
	var latched := {}
	var gone := []
	var seen := {}
	var stepped := {}
	var mice := 0
	var opens := Callable()
	var ends := Callable()
	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventMouse: mice += 1
		var on: String = keys.pressed(event, state)
		if on:
			heard.append("+" + on)
			latched[on] = true
			if opens.is_valid(): opens.call(on)
			get_viewport().set_input_as_handled()
		var off: String = keys.released(event, state)
		if off:
			heard.append("-" + off)
			latched.erase(off)
			if Keys.lost(event): gone.append(off)
			if ends.is_valid(): ends.call()
			get_viewport().set_input_as_handled()
	func _process(_dt: float) -> void: for row in keys.rows: if keys.held(row.id, state): seen[row.id] = seen.get(row.id, 0) + 1
	func _physics_process(_dt: float) -> void: for row in keys.rows: if keys.held(row.id, state): stepped[row.id] = stepped.get(row.id, 0) + 1
	func clean() -> void: for one in [heard, latched, gone, seen, stepped]: one.clear()


class Page extends Screen:
	var did := 0
	func _build() -> void:
		var made := press("go", "Go", func(): did += 1)
		add_child(made)
		made.position = Vector2(40, 40)
		made.size = Vector2(200, 80)


var game: Game
var keys
var loc
var touch: Touch
var layer: CanvasLayer
var page: Page
var looks := []
var of := ""


func check(good: bool, what: String, got = null) -> void:
	did += 1
	if good: return
	failed += 1
	printerr("FAIL: ", of, ": ", what, "" if got == null else "   got %s" % [got])


func _initialize() -> void: run.call_deferred(OS.get_cmdline_user_args())


# So many pictures, and until a quick tap has ended: without a display a picture is over sooner than a step of physics.
func frames(many := 3) -> void:
	for i in many: await process_frame
	for i in 2000:
		if not is_instance_valid(touch) or touch._ending.is_empty(): return
		await process_frame


func run(args: PackedStringArray) -> void:
	for name in ICONS: Look.icons[name] = ICONS[name]
	if "--pictures" in args:
		await pictures(args[args.find("--pictures") + 1])
		print("%d checks of pictures, %d of them bad" % [did, failed])
		quit(mini(failed, 1))
		return
	for which in ["shore", "night"]:
		for part in ["table", "first", "every", "stick", "gestures", "lost", "places", "arranged", "others", "pulled", "settles", "crowded", "points_", "cost"]:
			if args and part not in args: continue
			begin(which)
			of = which + ", " + part
			await call(part)
			await end()
	if did == 0:
		failed += 1
		push_error("No part of this test has one of these names: %s" % ", ".join(args))
	if failed == 0: print("ANKA TOUCH OK: %d checks" % did)
	quit(mini(failed, 1))


func begin(which: String) -> void:
	var night := which == "night"
	for name in COLOURS[which]:
		match name:
			"ink": Look.ink = COLOURS[which].ink
			"plate": Look.plate = COLOURS[which].plate
			"accent": Look.accent = COLOURS[which].accent
	Look.text_scale = 1.5 if night else 1.0
	Screen.touch = false
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/anka_screens_words.json"))
	loc = Loc.new({"languages": ["vi"], "tables": {"vi": VI.merged(words.vi)}}) if night else null
	keys = Keys.new(NIGHT if night else SHORE)
	game = Game.new()
	game.keys = keys
	root.add_child(game)
	layer = CanvasLayer.new()
	root.add_child(layer)
	touch = Touch.new()
	layer.add_child(touch)
	touch.loc = loc
	touch.keys = keys
	touch.left_handed = night
	looks.clear()
	touch.looked.connect(func(by): looks.append(by))
	page = Page.new()
	layer.add_child(page)
	place("phone")


func end() -> void:
	for i in 12: finger(i, Vector2.ZERO, false)
	layer.queue_free()
	game.queue_free()
	await frames(2)
	Screen.insets = null
	Screen.density = 0.0


func place(name: String) -> void:
	Screen.insets = PLACES[name][1]
	Screen.density = PLACES[name][2]
	root.size = PLACES[name][0]
	touch.refresh()


# What a game does once a picture.
func now(state: String, more := {}) -> void:
	game.state = state
	touch.show_state(state, more)


func states() -> Array: return ["foot", "boat", "talk"] if loc == null else ["foot", "ride", "aim", "fight"]


# --- hands

func finger(index: int, at: Vector2, down := true, canceled := false) -> void:
	var out := InputEventScreenTouch.new()
	out.index = index
	out.position = at
	out.pressed = down
	out.canceled = canceled
	send(out)


func drag(index: int, at: Vector2, by := Vector2.ZERO) -> void:
	var out := InputEventScreenDrag.new()
	out.index = index
	out.position = at
	out.relative = by
	send(out)


func key(code: int, down := true) -> void:
	var out := InputEventKey.new()
	out.keycode = code as Key
	out.physical_keycode = code as Key
	out.pressed = down
	send(out)


func send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


# The first finger of a phone wakes it. After that it is there.
func wake() -> void:
	finger(9, touch.size * Vector2(0.5, 0.45))
	finger(9, touch.size * Vector2(0.5, 0.45), false, true)
	await frames()
	game.clean()
	looks.clear()


func middle(id: String, seat := "") -> Vector2:
	for b in touch.buttons: if b.id == id and (not seat or b.seat == seat): return b.rect.get_center()
	check(false, "there is no button for %s when %s" % [id, touch.state])
	return Vector2(-999, -999)


func thumb() -> Vector2: return touch._home


# A bit of the picture that nothing lies on.
func air() -> Vector2: return Vector2(touch.size.x * 0.5, touch.size.y * 0.3)


func points(many: float) -> float: return many * touch._unit


func nothing_held(why: String) -> void:
	var still := []
	for row in keys.rows: for state in states(): if keys.held(row.id, state) or keys.strength(row.id, state) > 0.0 or keys.way(row.id, state) != Vector2.ZERO: still.append(row.id)
	check(still.is_empty(), why + " leaves something held", still)


# --- the parts

func table() -> void:
	check(touch.faults().is_empty(), "the table has faults", touch.faults())
	check(touch.faults(true).is_empty(), "words do not fit", touch.faults(true))
	var bad := func(rows: Array) -> String:
		# Past the setter, which reports what is wrong as an error.
		var wrong := Keys.new([])
		for row in rows: wrong.rows.append({"in": ["a"], "says": "x"}.merged(row, true))
		return "|".join(Touch.faults_in(wrong.rows))
	check("no place" in bad.call([{"id": "p", "touch": "nowhere"}]), "a place that does not exist is not noticed")
	check("More than 1 on main" in bad.call([{"id": "p", "touch": "main"}, {"id": "q", "touch": "main"}]), "two large buttons are not noticed")
	check("has no button" in bad.call([{"id": "p", "touch": "hold:q"}, {"id": "q"}]), "holding a button that is not there is not noticed")
	check("nobody drew" in bad.call([{"id": "p", "touch": "main", "icon": "unicorn"}]), "an icon that is not there is not noticed")
	check("does not work then" in bad.call([{"id": "p", "touch": {"b": "main"}}]), "a place in a state in which it does not work is not noticed")
	# The player's settings, in the table of all the others.
	Screen.touch = true
	var set_ := Settings.new(Settings.standard({"loc": loc, "touch": touch}) if loc else Settings.standard({"touch": touch}), keys)
	set_.restore({"values": {"touch_size": 1.3, "touch_left": not touch.left_handed, "touch_fixed": true, "touch_clear": 1.0}})
	check(touch.large == 1.3 and touch.fixed and touch.clear == 1.0 and set_.of("touch_left") == touch.left_handed, "the settings do not reach the fingers")
	check(set_.rows.filter(func(r): return r.id.begins_with("touch_") and Settings.shown(r)).size() == 5, "the settings are not shown after a finger")
	check(set_.snapshot().values.get("touch_size") == 1.3, "the size is not saved")


func first() -> void:
	now("foot")
	await frames()
	check(not touch._face.visible and touch.places().is_empty(), "it shows before a finger came")
	check(keys.device == "keyboard", "another device than the keyboard at the start", keys.device)
	# One that acts at once, not one that waits whether it is held.
	var at := middle("map")
	finger(3, at)
	check(keys.using_touch() and touch._face.visible and touch.places().size() == touch.buttons.size() + 1, "a finger does not bring it")
	finger(3, at, false)
	await frames(5)
	check(game.heard.is_empty(), "a button was pressed that nobody saw", game.heard)
	game.clean()
	# Godot holds its left mouse button for the first finger. That must not cast a net.
	finger(0, thumb())
	check(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "Godot made no mouse out of the finger, so this checks nothing")
	await frames()
	for row in keys.rows: if row["mouse"]: for state in states(): check(not keys.held(row.id, state), "the thumb on the stick holds " + row.id)
	check(game.mice == 0, "the game saw a mouse", game.mice)
	# And not either while somebody types with the other hand.
	key(KEY_J)
	await frames()
	check(not touch._face.visible and keys.device == "keyboard", "it stays when somebody types")
	for row in keys.rows: if row["mouse"]: for state in states(): check(not keys.held(row.id, state), "the thumb holds %s once the keyboard is used" % row.id)
	key(KEY_J, false)
	finger(0, thumb(), false)
	await wake()
	check(touch._face.visible, "it does not come back")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	send(pad)
	await frames()
	check(not touch._face.visible and keys.using_pad(), "it stays when a gamepad is used")
	# A mouse that is bumped is no change, one that is moved is.
	await wake()
	for far in [5, 100]:
		var mouse := InputEventMouseMotion.new()
		mouse.relative = Vector2(far, 0)
		mouse.position = Vector2(300, 300)
		send(mouse)
		check(keys.using_touch() == (far < 48), "a mouse moved by %d" % far, keys.device)
	# The words of a hint.
	await wake()
	var legend := Legend.new()
	legend.show_rows(keys.hint("foot"))
	if loc == null:
		check(keys.cap("use") == "Use" and keys.cap("walk") == "Stick" and keys.cap("gather") == "Hold Use" and keys.cap("dive") == "Jump twice" and keys.cap("measure") == "Tap" and keys.cap("pause") == "Pause", "caps for fingers", keys.finger_caps)
		check("Use Open, take, talk" in legend.text and "Stick Walk" in legend.text and "Jump" not in legend.text.replace("Jump twice", ""), "the legend", legend.text)
	else:
		check(loc.t("tip", {}, keys.cap) == "Nhấn Dùng để mở cổng." and keys.cap("run") == "Chạy", "caps in words", [loc.t("tip", {}, keys.cap), keys.finger_caps])
		check("Cần" in legend.text and "Dùng" in legend.text, "the legend", legend.text)
	legend.free()
	key(KEY_J)
	check(keys.cap("walk") == "WASD" and keys.cap("use") == "E", "the caps of the keyboard do not come back", keys.cap("walk"))
	key(KEY_J, false)


# Every button in every state: once down, once up, held between, and nothing else.
func every() -> void:
	await wake()
	for where in ["phone", "small phone", "tablet"]:
		place(where)
		for state in states():
			now(state)
			await frames(2)
			check(touch.buttons.size() >= 3, "%s has hardly a button" % state)
			for b in touch.buttons.duplicate():
				var what := "%s on %s when %s, %s" % [b.id, b.seat, state, where]
				game.clean()
				finger(1, b.rect.get_center())
				var waits: bool = touch._held_for.has(b.id)
				if not waits: check(keys.held(b.id, state) and keys.strength(b.id, state) == 1.0 and game.heard == ["+" + b.id], what + ": not pressed", game.heard)
				finger(1, b.rect.get_center(), false)
				await frames(1)
				check(game.heard == ["+" + b.id, "-" + b.id] and game.gone.is_empty(), what, game.heard)
				# Both came in one picture, as on a slow phone. Who asks once a picture, or once a step, must have seen it all the same.
				check(game.seen.has(b.id) and game.stepped.has(b.id), what + ": too short for a game that asks", [game.seen, game.stepped])
				check(not keys.held(b.id, state), what + ": stays held")
				# So that two taps are not one double tap.
				touch._last.at = -9999


func stick() -> void:
	await wake()
	now("foot")
	await frames(1)
	for fixed in [false, true]:
		touch.fixed = fixed
		of = of.get_slice(" stick", 0) + " stick" + (" fixed" if fixed else "")
		var r: float = Touch.RING * touch._px
		for start: Vector2 in [thumb(), thumb() + Vector2(0, -r * 0.5)] if fixed else [thumb(), thumb() + Vector2(-r if touch.left_handed else r, -r * 0.6), touch._room.end if touch.left_handed else Vector2(touch._room.position.x, touch._room.end.y)]:
			var from: Vector2 = thumb() if fixed else start
			finger(0, start)
			if not fixed: check(keys.way("walk", "foot") == Vector2.ZERO, "landing already walks", keys.way("walk", "foot"))
			drag(0, from + Vector2(0, -r * 0.6))
			var v: Vector2 = keys.way("walk", "foot")
			check(absf(v.x) < 0.01 and v.y > 0.4 and v.y < 0.7 and is_equal_approx(keys.strength("walk", "foot"), v.length()), "half way forward", v)
			check(not keys.held("run", "foot"), "walking runs")
			drag(0, from + Vector2(r, r) * 5.0)
			v = keys.way("walk", "foot")
			check(is_equal_approx(v.length(), 1.0) and v.x > 0.7 and v.y < -0.7, "far to the lower right", v)
			check(keys.held("run", "foot") and game.heard.back() == "+run", "over the rim nobody runs", game.heard)
			await frames(4)
			drag(0, from + Vector2(r * 1.08, 0))
			await frames(4)
			check(keys.held("run", "foot"), "a thumb on the rim stumbles")
			drag(0, from + Vector2(r * 0.9, 0))
			await frames(2)
			drag(0, from + Vector2(r * 0.9, 0))
			await frames(2)
			check(not keys.held("run", "foot") and keys.way("walk", "foot").x > 0.8, "back inside the run goes on")
			drag(0, from + Vector2(r * 0.05, 0))
			check(keys.way("walk", "foot") == Vector2.ZERO, "a thumb that rests walks", keys.way("walk", "foot"))
			finger(0, from, false)
			nothing_held("lifting the thumb")
			check(touch._ring.position == touch._home, "the ring does not go home")
			await frames(2)
	touch.fixed = false
	of = of.replace(" fixed", "")
	# Four fingers at once, and each has its own.
	game.clean()
	looks.clear()
	finger(0, thumb())
	drag(0, thumb() + Vector2(0, -points(40)))
	finger(1, air())
	drag(1, air() + Vector2(points(30), 0))
	finger(2, middle("use"))
	finger(3, middle("net" if loc == null else "mount"))
	var second := "net" if loc == null else "mount"
	check(keys.way("walk", "foot").y > 0.4 and keys.held(second, "foot") and looks.size() == 1 and is_equal_approx(looks[0].x, 30.0), "four fingers", [keys.way("walk", "foot"), looks, game.heard])
	# A second finger on the stick's side takes nothing away, and one that slides over a button presses nothing.
	finger(4, thumb() + Vector2(points(10), 0))
	check(keys.way("walk", "foot").y > 0.4, "a second thumb took the stick")
	var before := game.heard.size()
	drag(1, middle("use"))
	check(game.heard.size() == before, "sliding over a button pressed it", game.heard)
	finger(1, air(), false)
	finger(4, air(), false)
	check(keys.way("walk", "foot").y > 0.4 and keys.held(second, "foot"), "one finger that leaves takes another with it")
	for i in [0, 2, 3]: finger(i, air(), false)
	await frames(5)
	nothing_held("lifting all of them")
	check(game.latched.is_empty(), "the game still thinks something is pressed", game.latched)
	# The thumb that holds a button turns the view, once it really moves.
	looks.clear()
	finger(2, middle(second))
	drag(2, middle(second) + Vector2(points(5), 0))
	check(looks.is_empty(), "a thumb that settles turns the view", looks)
	drag(2, middle(second) + Vector2(points(25), 0))
	check(looks.size() == 1 and keys.held(second, "foot"), "a thumb on a button does not turn the view", looks)
	finger(2, air(), false)
	# The same way turns a camera the same on a dense screen.
	var turned := []
	for where in ["phone", "dense phone"]:
		place(where)
		var view := View.new()
		touch.looked.connect(view.turn_touch)
		var was: float = view.yaw
		finger(1, air())
		drag(1, air() + Vector2(points(60), 0))
		finger(1, air(), false)
		turned.append(view.yaw - was)
		touch.looked.disconnect(view.turn_touch)
	check(absf(turned[0]) > 0.05 and is_equal_approx(turned[0], turned[1]), "the camera turns by another angle on a dense screen", turned)


func gestures() -> void:
	await wake()
	if loc == null:
		now("foot")
		await frames(1)
		# Hold: the button waits until it knows.
		finger(1, middle("use"))
		check(game.heard.is_empty(), "a button that can be held acts at once", game.heard)
		await create_timer(0.55).timeout
		check(game.heard == ["+gather"] and keys.held("gather", "foot") and not keys.held("use", "foot"), "holding", game.heard)
		finger(1, middle("use"), false)
		await frames()
		check(game.heard == ["+gather", "-gather"], "the end of holding", game.heard)
		# Twice: the first tap acts at once, the second is the other thing.
		game.clean()
		for i in 2:
			finger(1, middle("jump"))
			finger(1, middle("jump"), false)
			await frames()
		check(game.heard == ["+jump", "-jump", "+dive", "-dive"], "twice", game.heard)
		game.clean()
		for i in 2:
			finger(1, middle("jump"))
			finger(1, middle("jump"), false)
			await create_timer(0.36).timeout
		check(game.heard == ["+jump", "-jump", "+jump", "-jump"], "two slow taps are no double tap", game.heard)
		# The free picture: a tap, a hold, and a look that is neither.
		game.clean()
		finger(1, air())
		finger(1, air(), false)
		await frames(6)
		check(game.heard == ["+measure", "-measure"] and touch.tapped == air(), "a tap on the picture", [game.heard, touch.tapped])
		game.clean()
		finger(1, air())
		await create_timer(0.55).timeout
		check(game.heard == ["+mark"], "a hold on the picture", game.heard)
		finger(1, air(), false)
		await frames()
		game.clean()
		finger(1, air())
		drag(1, air() + Vector2(points(60), 0))
		await create_timer(0.5).timeout
		finger(1, air(), false)
		await frames()
		check(game.heard.is_empty(), "looking about does something", game.heard)
		now("talk")
		await frames(1)
		finger(1, air())
		finger(1, air(), false)
		await frames(6)
		check(game.heard == ["+next", "-next"], "a tap anywhere goes on in a talk", game.heard)
		return
	# One action on two buttons: two fingers, one press.
	now("fight")
	await frames(1)
	finger(1, middle("strike", "main"))
	finger(2, middle("strike", "side"))
	await frames()
	finger(1, air(), false)
	await frames()
	check(game.heard == ["+strike"] and keys.held("strike", "fight"), "the second finger goes on holding", game.heard)
	finger(2, air(), false)
	await frames()
	check(game.heard == ["+strike", "-strike"], "two fingers on one action", game.heard)
	# The stick runs, and so does a button. One press for both.
	now("foot")
	await frames(1)
	game.clean()
	finger(0, thumb())
	drag(0, thumb() + Vector2(0, -points(150)))
	finger(1, middle("run"))
	await frames()
	finger(0, thumb(), false)
	check(keys.held("run", "foot") and game.heard == ["+run"], "the button runs on", game.heard)
	finger(1, air(), false)
	await frames()
	check(not keys.held("run", "foot") and game.heard == ["+run", "-run"], "both ended", game.heard)


# Whatever takes a finger away lets go of everything it had.
func lost() -> void:
	await wake()
	var other := "foot"
	var ways := {
		"a call that comes in": func(): for i in 3: finger(i, Vector2.ZERO, false, true),
		"the focus of the window": func(): touch.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT),
		"the focus of the app": func(): touch.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT),
		"an app put aside": func(): touch.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED),
		"a turned screen": func(): root.size = Vector2i(390, 844),
		"a screen of the story": func(): page.raise(),
		"a question while the world goes on": func():
			page.holds = false
			page.raise(),
		"a scene": func(): now(""),
		"a layer that is hidden": func(): layer.hide(),
		"a key": func(): key(KEY_J),
		"a gamepad": func():
			var pad := InputEventJoypadButton.new()
			pad.button_index = JOY_BUTTON_LEFT_STICK
			pad.pressed = true
			send(pad),
		"fingers whose end got lost": func(): for i in 3:
			finger(i, Vector2(points(300), -50))
			finger(i, Vector2(points(300), -50), false, true),
		"other keys": func(): touch.keys = Keys.new([]),
		"the layer taken away": func(): layer.remove_child(touch),
	}
	for why in ways:
		now(other)
		await wake()
		var second := "net" if loc == null else "mount"
		finger(0, thumb())
		drag(0, thumb() + Vector2(points(20), -points(200)))
		finger(1, middle(second))
		finger(2, middle("use"))
		if loc == null: await create_timer(0.5).timeout
		var third := "gather" if loc == null else "use"
		check(keys.held("walk", "foot") and keys.held("run", "foot") and keys.held(second, "foot") and keys.held(third, "foot"), "%s: not all was held before" % why, game.heard)
		await frames(2)
		ways[why].call()
		await frames(2)
		nothing_held(why)
		check(touch._fingers.is_empty() and touch._began.is_empty(), why + ": fingers are still remembered", touch._fingers)
		# What they do afterwards moves nobody.
		for i in 3: drag(i, air() + Vector2(0, points(90) * i))
		nothing_held(why + ", and then a finger that is still there,")
		key(KEY_J, false)
		page.shut()
		page.holds = true
		if touch.keys != keys: touch.keys = keys
		if not touch.is_inside_tree():
			layer.add_child(touch)
			layer.move_child(touch, 0)
			game.latched.clear()
		layer.show()
		for i in 3: finger(i, Vector2.ZERO, false)
		place("phone")
		now(other)
		await frames(3)
		check(game.latched.is_empty(), why + ": a game that heard the press never heard the end", game.latched)
		if why not in ["the layer taken away", "other keys"]: check(game.gone.size() == game.heard.filter(func(h): return h[0] == "-").size() and game.gone.size() >= 3, why + ": is not told apart from a finger that was lifted", [game.gone, game.heard])
		for button in [JOY_BUTTON_LEFT_STICK]:
			var up := InputEventJoypadButton.new()
			up.button_index = button
			send(up)
		await frames(1)
	# A button that opens a screen, and its finger ends there.
	now(other)
	await wake()
	game.opens = func(on): if on == "pause": page.raise()
	finger(0, thumb())
	drag(0, thumb() + Vector2(0, -points(40)))
	finger(1, middle("pause"))
	check(Screen.any_open() and not keys.held("pause", "foot") and keys.way("walk", "foot") == Vector2.ZERO, "the button that opens the menu stays down, or the stick does")
	finger(1, air(), false)
	finger(0, air(), false)
	# On the screen a finger is Godot's mouse again.
	await frames(3)
	for down in [true, false]:
		finger(0, page.part("go").get_global_rect().get_center(), down)
		await frames(2)
	check(page.did == 1, "a finger cannot press a button of a screen", page.did)
	page.shut()
	game.opens = Callable()
	await frames(3)
	check(touch._face.visible and game.latched.is_empty(), "play does not go on after the screen", game.latched)
	# Another state under the fingers: the stick goes on, what is gone lets go, what is still there stays.
	await wake()
	now("foot")
	var then := "boat" if loc == null else "fight"
	var stays := "net" if loc == null else "use"
	var goes := "jump" if loc == null else "mount"
	finger(0, thumb())
	drag(0, thumb() + Vector2(0, -points(200)))
	finger(1, middle(stays))
	finger(2, middle(goes))
	now(then)
	var goes_on := "row" if loc == null else "walk"
	check(keys.way(goes_on, then).y == 1.0 and keys.held(stays, then) and not keys.held(goes, "foot"), "a change of state under the fingers", game.heard)
	if loc == null: check(keys.way("walk", "foot") == Vector2.ZERO and not keys.held("run", "foot"), "the legs go on in the boat")
	for i in 3: finger(i, air(), false)
	await frames(4)
	nothing_held("a change of state")
	# What can do nothing now leaves its place empty, and the others stay where they are.
	now("foot")
	await frames(1)
	var was := middle(stays)
	finger(2, middle(goes))
	now("foot", {"away": [goes]})
	check(not keys.held(goes, "foot") and middle(stays) == was and not touch.buttons.any(func(b): return b.id == goes), "a button that goes away")
	finger(2, air(), false)
	await frames(3)
	nothing_held("a button that goes away")


# Every size, both hands, three sizes of button, small and large letters.
func places() -> void:
	await wake()
	var least := 999.0
	var tried := 0
	for where in PLACES:
		place(where)
		for left in [false, true]:
			touch.left_handed = left
			for large in [0.85, 1.0, 1.3]:
				touch.large = large
				for letters in [1.0, 1.5]:
					Look.text_scale = letters
					touch.refresh()
					for state in states():
						now(state)
						tried += 1
						var what := "%s, %s, size %s, letters %s, %s" % [where, "left" if left else "right", large, letters, state]
						least = minf(least, stands_well(what))
	check(least >= 44.0 - 0.01, "the smallest thing to hit, in points", least)
	print("  %s: %d layouts, the smallest target %.1f points" % [of, tried, least])
	# Letters on any ground, for every share that the player can choose, with these colours and with worse ones.
	for clear in [0.0, 0.5, 1.0]:
		touch.clear = clear
		var ground := Color(Look.plate, 1.0)
		var solid := lerpf(0.94, Touch.least_solid(touch._ink, ground), clear)
		for behind in [Color.WHITE, Color.BLACK, Color("e9c98c"), Color("0b1626"), Color("2f9fb8"), Color.GRAY]:
			var seen: Color = behind.lerp(ground, solid)
			check(Look.contrast(touch._ink, seen) >= 4.5, "words on %s, %.0f %% clear" % [behind.to_html(false), clear * 100.0], Look.contrast(touch._ink, seen))
		check(Look.contrast(touch._upon, Look.accent) >= 4.5, "words on a button that is held", Look.contrast(touch._upon, Look.accent))


# The player puts buttons and the stick elsewhere and makes them larger and smaller, with either hand, by finger, mouse, keys and gamepad. The settings keep it through JSON, a reset gives the first
# arrangement back, and whatever is asked for, nothing leaves the safe area or lies over another button or the stick.
func arranged() -> void:
	await wake()
	var settings := Settings.new(Settings.standard({"touch": touch}))
	# A reset goes back to what the settings begin with, so that is where the first places are read.
	var letters := Look.text_scale
	touch.large = 1.0
	touch.left_handed = false
	touch.fixed = false
	settings.reset("controls")
	var first := {}
	now(states()[0])
	for b in touch.buttons: first[b.slot] = b.rect
	# Everything onto one spot, as large as it gets, and one into the corner under the notch.
	var crowd := {"move": {"x": 0.5, "y": 0.5}, "main": {"x": 0.5, "y": 0.5, "size": 1.4}, "near.0": {"x": 0.0, "y": 0.0, "size": 1.4}, "near.1": {"x": 0.52, "y": 0.5, "size": 0.75},
		"top.0": {"x": 0.5, "y": 0.52}, "far.0": {"x": 1.0, "y": 1.0, "size": 1.4}, "side.0": {"x": 0.49, "y": 0.49}}
	var tried := 0
	for where in ["phone", "upright phone", "dense phone", "old phone", "tablet"]:
		place(where)
		for left in [false, true]:
			touch.left_handed = left
			check(settings.put("touch_layout", crowd), "a layout is taken by the settings")
			for state in states():
				now(state)
				tried += 1
				var what := "%s, %s, arranged, %s" % [where, "left" if left else "right", state]
				stands_well(what)
				var ring := Rect2(touch._home, Vector2.ZERO).grow(Touch.RING * touch._px)
				for b in touch.buttons: if touch._does.has("move") and apart(ring, b.rect) < 0.0: check(false, "%s: %s lies on the stick" % [what, b.id])
			# Mirrored for the other hand: a share of the width from the side of the stick.
			touch.layout = {"main": {"x": 0.2, "y": 0.5}}
			now(states()[0])
			var at: float = touch.buttons.filter(func(b): return b.slot == "main")[0].rect.get_center().x
			var want: float = touch._room.end.x - 0.2 * touch._room.size.x if left else touch._room.position.x + 0.2 * touch._room.size.x
			check(absf(at - want) < 1.0, "%s: the large button stands where it was put for this hand" % where, [at, want])
	print("  %s: %d arranged layouts" % [of, tried])
	place("phone")
	touch.left_handed = false
	settings.put("touch_layout", crowd)
	var kept = JSON.parse_string(JSON.stringify(settings.snapshot()))
	check(kept.values.has("touch_layout"), "the layout is saved")
	var other := Settings.new(Settings.standard({"touch": touch}))
	touch.layout = {}
	other.restore(kept)
	check(touch.layout == Touch.fits_layout(crowd), "the layout comes back from a save", touch.layout)
	check(other.restore({"values": {"touch_layout": {"main": {"x": "left", "y": NAN}, "nowhere": {"x": 0.1, "y": 0.1}, "near.9": {"x": 0.1, "y": 0.1}}}}).is_empty() and touch.layout.is_empty(), "a broken layout is left out", touch.layout)
	other.put("touch_layout", crowd)
	other.reset("controls")
	check(touch.layout.is_empty(), "a reset forgets the layout")
	# The settings that were restored had another size of letters than this game.
	Look.text_scale = letters
	touch.refresh()
	now(states()[0])
	for b in touch.buttons: check(b.rect.is_equal_approx(first[b.slot]), "%s stands where it stood at first after a reset" % b.id, [b.rect, first[b.slot]])
	await arranging(settings)


# The screen of arranging, by mouse, keys and gamepad.
func arranging(settings) -> void:
	place("phone")
	now(states()[0])
	await wake()
	var row: Dictionary = settings.row("touch_arrange")
	check(row.get("kind") == "do" and row.does.get_argument_count() == 1, "the settings have a button that opens it")
	row.does.call(settings)
	await frames(4)
	var screen = Screen.top()
	check(screen != null and screen.get_script().resource_path.ends_with("touch_arrange.gd"), "it opens")
	if screen == null: return
	var main: Control = screen.part("slot main")
	check(main != null and main.size.x >= points(44) - 0.5 and main.size.y >= points(44) - 0.5, "the large button can be taken hold of", main.size if main else null)
	# The mouse, which a finger also is on a screen, drags it.
	var from: Vector2 = main.get_global_rect().get_center()
	var to := from + Vector2(-points(160), -points(60))
	for ev in [[from, true], [from + Vector2(-points(20), 0), null], [to, null], [to, false]]:
		if ev[1] == null:
			var move := InputEventMouseMotion.new()
			move.position = ev[0]
			move.global_position = ev[0]
			move.button_mask = MOUSE_BUTTON_MASK_LEFT
			send(move)
		else:
			var press := InputEventMouseButton.new()
			press.position = ev[0]
			press.global_position = ev[0]
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = ev[1]
			press.button_mask = MOUSE_BUTTON_MASK_LEFT if ev[1] else 0
			send(press)
		await frames(1)
	await frames(3)
	check(screen.layout.has("main") and Vector2(screen.controls._at_share(screen.layout.main)).distance_to(to) < points(4), "dragging puts it down where it was let go", screen.layout.get("main"))
	# Keys: choose, pick up, three steps to the right, put down, and smaller.
	var near: Control = screen.part("slot near.0")
	near.grab_focus()
	await frames(2)
	var before: Vector2 = near.get_global_rect().get_center()
	for code in [KEY_ENTER, KEY_RIGHT, KEY_RIGHT, KEY_RIGHT, KEY_ENTER, KEY_MINUS]:
		key(code)
		await frames(1)
		key(code, false)
		await frames(2)
	await frames(2)
	var moved: Vector2 = screen.controls._at_share(screen.layout.get("near.0", {"x": 0, "y": 0, "size": 1.0}))
	check(absf(moved.x - before.x - points(36)) < points(2) and absf(moved.y - before.y) < points(2), "the arrows move what was picked up", [before, moved])
	check(is_equal_approx(screen.layout.get("near.0", {}).get("size", 0.0), 0.9), "minus makes it smaller", screen.layout.get("near.0"))
	# A gamepad: A picks up, the cross moves, B puts down, the shoulder makes it larger.
	screen.part("slot main").grab_focus()
	await frames(2)
	var was: Dictionary = screen.layout.main.duplicate()
	for button in [JOY_BUTTON_A, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_B, JOY_BUTTON_RIGHT_SHOULDER]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = true
		send(ev)
		await frames(1)
		ev = ev.duplicate()
		ev.pressed = false
		send(ev)
		await frames(2)
	check(screen.layout.main.y > was.y and screen.layout.main.size > was.size and screen.is_open(), "a gamepad moves and enlarges it, and B only puts it down", [was, screen.layout.main])
	# Done keeps it, in the game and in the settings.
	var chosen: Dictionary = screen.layout.duplicate(true)
	screen.part("done").pressed.emit()
	await frames(3)
	check(not Screen.any_open() and touch.layout == chosen and settings.of("touch_layout") == touch.layout, "done keeps the layout in the settings", touch.layout)
	check(not is_instance_valid(screen), "closing the arrangement releases its temporary screen")
	now(states()[0])
	stands_well("after arranging")
	settings.reset("controls")


# The smallest side of anything to hit, in points, or a fault.
func stands_well(what: String) -> float:
	var least := 999.0
	var room: Rect2 = touch._room.grow(0.6)
	var inset: Vector4 = Screen.insets
	var clear := Rect2(Vector2(inset.x, inset.y), touch.size - Vector2(inset.x + inset.z, inset.y + inset.w))
	check(clear.grow(0.6).encloses(room.grow(-1.2)), what + ": the room reaches under the notch")
	var all: Array = touch.buttons
	for i in all.size():
		var b: Dictionary = all[i]
		least = minf(least, minf(b.rect.size.x, b.rect.size.y) / touch._unit)
		if not room.encloses(b.rect): check(false, "%s: %s leaves the safe area" % [what, b.id], [b.rect, room])
		if not b.fits or b.points < roundi(Touch.SMALLEST * touch._unit): check(false, "%s: “%s” does not fit" % [what, b.word], b.points)
		for line in b.lines:
			if Look.wide(line, Look.inter(650), b.points) > b.rect.size.x: check(false, "%s: “%s” is wider than its button" % [what, line])
		for k in i: if apart(b.rect, all[k].rect) < 2.0 * touch._unit: check(false, "%s: %s and %s are %.1f apart" % [what, b.id, all[k].id, apart(b.rect, all[k].rect)])
		if not touch._does.has("move"): continue
		# Wherever the ring can come to stand.
		for corner in [touch._reach.position, touch._reach.end, Vector2(touch._reach.position.x, touch._reach.end.y), Vector2(touch._reach.end.x, touch._reach.position.y)]:
			var ring := Rect2(corner, Vector2.ZERO).grow(Touch.RING * touch._px)
			if apart(ring, b.rect) < 0.0: check(false, "%s: the stick can come over %s" % [what, b.id], apart(ring, b.rect))
			if not room.encloses(ring): check(false, what + ": the stick can leave the safe area", ring)
	did += 1
	return least


# Between two things that are round at both ends.
static func apart(a: Rect2, b: Rect2) -> float:
	var ra := a.size.y * 0.5
	var rb := b.size.y * 0.5
	var dx := maxf(0.0, maxf(a.position.x + ra, b.position.x + rb) - minf(a.end.x - ra, b.end.x - rb))
	return Vector2(dx, a.get_center().y - b.get_center().y).length() - ra - rb


# A list of sliders on a phone that is pulled by a finger which lands on one of them. Without `interface/pulled.gd` the slider jumps and the list stays.
func pulled() -> void:
	now("")
	var rows := VBoxContainer.new()
	var sliders := []
	for i in 12:
		var one := HSlider.new()
		one.custom_minimum_size = Vector2(300, 48)
		one.mouse_filter = Control.MOUSE_FILTER_PASS
		one.value = 20.0
		rows.add_child(one)
		sliders.append(one)
	var list: ScrollContainer = page.roll(rows)
	list.position = Vector2(300, 20)
	list.size = Vector2(320, 200)
	page.add_child(list)
	page.visible = true
	await frames(3)
	var at: Vector2 = list.global_position + Vector2(200, 130)
	finger(0, at)
	for i in 10:
		drag(0, at - Vector2(0, 10 * (i + 1)), Vector2(0, -10))
		await frames(1)
	finger(0, at - Vector2(0, 100), false)
	await frames(2)
	check(sliders.all(func(one): return one.value == 20.0), "pulling a list moved a slider under the finger", sliders.map(func(one): return one.value))
	check(list.scroll_vertical >= 80, "a finger does not pull a list", list.scroll_vertical)
	list.scroll_vertical = 0
	await frames(30)
	list.scroll_vertical = 0
	await frames(1)
	at = sliders[1].get_global_rect().get_center()
	finger(0, at)
	for i in 5: drag(0, at + Vector2(15 * (i + 1), 0), Vector2(15, 0))
	finger(0, at + Vector2(75, 0), false)
	await frames(2)
	check(sliders[1].value > 35.0 and sliders[0].value == 20.0 and list.scroll_vertical == 0, "a finger across a slider does not move it", sliders[1].value)
	# A question over the settings has a button exactly over a slider.
	var over := Page.new()
	layer.add_child(over)
	over.raise()
	await frames()
	at = over.part("go").get_global_rect().get_center()
	list.position += at - sliders[0].get_global_rect().get_center()
	finger(0, at)
	finger(0, at, false)
	check(over.did == 1 and sliders[0].value == 20.0, "a tap went through the question to the slider", [over.did, sliders[0].value])
	over.shut()
	# A browser may lose the end of a touch and give its number to the next one.
	finger(0, at)
	drag(0, at + Vector2(40, 0), Vector2(40, 0))
	finger(0, at)
	drag(0, at - Vector2(0, 50), Vector2(0, -50))
	finger(0, at - Vector2(0, 50), false)
	check(list.scroll_vertical >= 45, "after a lost touch the list cannot be pulled", list.scroll_vertical)
	list.scroll_vertical = 0
	var button := page.press("by", "By", func(): page.did += 1)
	rows.add_child(button)
	rows.move_child(button, 1)
	await frames(3)
	at = button.get_global_rect().get_center()
	finger(0, at)
	drag(0, at - Vector2(0, 52), Vector2(0, -52))
	finger(0, at - Vector2(0, 52), false)
	check(not button.has_meta("held") and page.did == 0, "letting go over a slider left a button held", [page.did, button.has_meta("held")])
	list.scroll_vertical = 0
	await frames(2)
	at = button.get_global_rect().get_center()
	finger(0, at)
	finger(0, at, false)
	check(page.did == 1, "a button did not work after scrolling", [page.did, button.has_meta("held")])


# A card or a scene comes up under a thumb that still strikes.
func settles() -> void:
	await wake()
	var from: String = "foot" if loc == null else "fight"
	var to: String = "talk" if loc == null else "foot"
	now(from)
	await frames(2)
	var were := touch.buttons.map(func(b): return [b.id, b.slot])
	# A tap that was meant for what went before ends in the new state, and a second one begins there.
	finger(1, air())
	# The main button can be away in the first frame of the new state.
	now(to, {"settles": 0.3, "away": ["next" if loc == null else "use"]})
	now(to, {"settles": 0.3})
	game.clean()
	finger(1, air(), false)
	for b in touch.buttons.duplicate():
		if [b.id, b.slot] in were: continue
		finger(2, b.rect.get_center())
		finger(2, b.rect.get_center(), false)
	finger(2, air())
	finger(2, air(), false)
	# A mark may say the same thing as a button that was there before.
	touch.prompts = [[Rect2(air(), Vector2.ZERO).grow(20), "pause"]]
	finger(2, air())
	finger(2, air(), false)
	touch.prompts = []
	await frames(2)
	check(game.heard.is_empty(), "a tap that was meant for the fight", game.heard)
	# What stood there before answers, and the stick runs.
	finger(2, middle("pause"))
	finger(2, middle("pause"), false)
	await frames(1)
	check(game.heard == ["+pause", "-pause"], "a button that was there before waits too", game.heard)
	if touch._does.has("move"):
		finger(3, thumb())
		drag(3, thumb() + Vector2(points(50), 0))
		check(keys.way(touch._does.move, to).x > 0.5, "the stick waits too")
		finger(3, thumb(), false)
	# Real time, however slow the fight ends.
	Engine.time_scale = 0.05
	await create_timer(0.35, true, false, true).timeout
	Engine.time_scale = 1.0
	game.clean()
	var main: Dictionary = touch.buttons.filter(func(b): return b.slot == "main")[0]
	finger(2, main.rect.get_center())
	finger(2, main.rect.get_center(), false)
	await frames(1)
	check(game.heard.has("+" + main.id), "nothing answers after it has settled", game.heard)
	now(from)
	game.clean()
	main = touch.buttons.filter(func(b): return b.slot == "main")[0]
	finger(2, main.rect.get_center())
	finger(2, main.rect.get_center(), false)
	check(game.heard.has("+" + main.id), "a state without `settles` waits", game.heard)


# On a small screen with more than it has room for, the large button stays where the thumb is, also if it comes last in the table.
func crowded() -> void:
	var table := [{"id": "look", "keys": [], "stick": "right", "says": "Look", "touch": "look"}]
	for i in 5: table.append({"id": "top%d" % i, "keys": [KEY_F1 + i], "says": "T%d" % i, "touch": "top"})
	for i in 5: table.append({"id": "far%d" % i, "keys": [KEY_1 + i], "says": "F%d" % i, "touch": "far"})
	for i in 3: table.append({"id": "near%d" % i, "keys": [KEY_7 + i], "says": "N%d" % i, "touch": "near"})
	table.append({"id": "gas", "keys": [KEY_W], "says": "Gas", "touch": "main"})
	table.append({"id": "steer", "keys": [], "stick": "left", "says": "Steer", "touch": "move"})
	touch.keys = Keys.new(table)
	touch.large = 1.3
	for where in ["old phone", "small phone"]:
		place(where)
		touch.show_state("car")
		touch.refresh()
		var main: Dictionary = touch.buttons.filter(func(b): return b.slot == "main")[0]
		var stands: Vector2 = touch._corner(false, Vector2.ONE * (Touch.MAIN + 2.0) * touch._px)
		check(main.rect.get_center().distance_to(stands) < 1.0, where + ": the gas went from under the thumb", main.rect.get_center() - stands)


# A game that is drawn for 1280 by 720 and stretched, in the hands of somebody with a phone.
func points_() -> void:
	for row in [[Vector2(844, 390), Vector3(844, 390, 1)], [Vector2(568, 320), Vector3(639, 360, 1.125)], [Vector2(1133, 744), Vector3(1280, 840.53, 1.12975)], [Vector2(390, 844), Vector3(390, 844, 1)], [Vector2(1920, 1080), Vector3(1920, 1080, 1)], [Vector2(0, 0), Vector3.ZERO]]:
		check(Screen.units(row[0]).is_equal_approx(row[1]) or Screen.units(row[0]).distance_to(row[1]) < 0.01, "units of a glass of %s points" % row[0], Screen.units(row[0]))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size = Vector2i(1280, 720)
	Screen.density = 0.0
	Screen.insets = null
	root.size = Vector2i(2532, 1170)
	Screen.fit_points(root, 1280.0, 360.0, 3.0)
	await frames(2)
	check(touch.size.is_equal_approx(Vector2(844, 390)) and Screen.point(touch, touch.size) == 1.0, "one unit is one point of a phone with three pixels for each", [touch.size, Screen.point(touch, touch.size)])
	var small := Window.new()
	small.size = Vector2i(480, 240)
	small.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.add_child(small)
	Screen.fit_points(small, 1280.0, 360.0, 1.0)
	small.free()
	check(Screen.point(touch, touch.size) == 1.0, "a closed window changed the size of the phone's controls", Screen.point(touch, touch.size))
	# It is turned, and then it is somebody else's small one. Asking twice is asking once.
	Screen.fit_points(root, 1280.0, 360.0, 3.0)
	root.size = Vector2i(1170, 2532)
	await frames(2)
	check(touch.size.is_equal_approx(Vector2(390, 844)), "it does not follow the window", touch.size)
	root.size = Vector2i(1704, 960)
	await frames(2)
	check(absf(touch.size.y - 360.0) < 1.0 and Screen.point(touch, touch.size) > 1.1, "a small one gets everything a little smaller", [touch.size, Screen.point(touch, touch.size)])
	Screen.unfit(root)
	Screen.unfit(root)
	check(root.content_scale_size == Vector2i(1280, 720) and root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP and Screen.density == 0.0, "the window is not as it was", root.content_scale_size)
	root.size = Vector2i(1280, 720)
	await frames(2)
	check(root.content_scale_size == Vector2i(1280, 720), "it goes on after it was put back")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size = Vector2i.ZERO


# Panels of the game's own, and what else can be pressed.
func others() -> void:
	now("foot")
	await wake()
	var hit := [0]
	var panel := Button.new()
	panel.size = Vector2(120, 48)
	panel.position = air() - panel.size * 0.5
	panel.pressed.connect(func(): hit[0] += 1)
	root.add_child(panel)
	for mine in [false, true]:
		touch.taken = [panel.get_global_rect()] if mine else []
		finger(0, air())
		await frames(1)
		finger(0, air(), false)
		await frames(2)
		check(hit[0] == int(mine), "a panel of the game " + ("in `taken` is not pressed" if mine else "is pressed though nobody gave it away"), hit)
	panel.queue_free()
	touch.taken = []
	await frames(6)
	game.clean()
	var plate := Rect2(air(), Vector2(60, 20))
	touch.prompts = [[plate, "use"]]
	finger(1, plate.get_center() + Vector2(0, 20))
	finger(1, plate.get_center(), false)
	await frames(5)
	check(game.heard == ["+use", "-use"], "the plate of a mark, as large as a fingertip", game.heard)
	touch.prompts = []
	# A browser counts its touches as it likes.
	game.clean()
	finger(1948372611, middle("pause"))
	finger(1948372611, middle("pause"), false)
	await frames(5)
	check(game.heard == ["+pause", "-pause"], "a finger with a strange number", game.heard)
	# Another word and picture for the moment.
	now("foot", {"shows": {"use": {"short": "Ask", "icon": "book"}}, "calls": ["use"]})
	check(touch.buttons.filter(func(b): return b.id == "use")[0].word == "Ask" and keys.cap("use") == "Ask" and touch._cells.has("icon book"), "another word for the moment")
	# A game that answers the end of one with the end of all.
	now("foot")
	finger(0, thumb())
	drag(0, thumb() + Vector2(0, -points(200)))
	finger(1, middle("map"))
	finger(2, middle("pause"))
	game.ends = func(): touch.show_state("")
	finger(1, Vector2.ZERO, false, true)
	game.ends = Callable()
	nothing_held("a game that ends all of it")
	for i in 3: finger(i, Vector2.ZERO, false)
	await frames()
	# A world that stands still without a screen: the end is heard once it goes on.
	now("foot")
	await frames(2)
	game.clean()
	finger(1, middle("map"))
	await frames(2)
	paused = true
	finger(1, air(), false)
	await frames(2)
	check(not keys.held("map", "foot") and game.latched.has("map"), "nobody can hear it yet")
	paused = false
	await frames(3)
	check(game.latched.is_empty(), "the end is never heard")


func cost() -> void:
	now("foot" if loc == null else "fight")
	await wake()
	await frames(4)
	check(touch.find_children("*", "", true, false).size() == 3, "more nodes than three under it")
	var draws: int = touch.draws
	var measured: int = touch.layouts
	for i in 60:
		now(touch.state)
		await frames(1)
	check(touch.draws == draws and touch.layouts == measured, "it draws or measures while nothing changes", [touch.draws - draws, touch.layouts - measured])
	finger(0, thumb())
	for i in 60:
		drag(0, thumb() + Vector2.from_angle(i * 0.1) * points(40))
		await frames(1)
	finger(1, air())
	for i in 60:
		drag(1, air() + Vector2(points(i), 0))
		await frames(1)
	check(touch.draws == draws, "walking and looking draw something again", touch.draws - draws)
	finger(1, air(), false)
	finger(0, air(), false)
	await frames(2)
	check(touch.draws - draws <= 1, "lifting a thumb", touch.draws - draws)
	draws = touch.draws
	var id := "use" if loc == null else "guard"
	finger(1, middle("map" if loc == null else id))
	await frames(2)
	finger(1, air(), false)
	await frames(2)
	check(touch.draws - draws == 2, "a press and its end are two drawings", touch.draws - draws)
	var spent := func(many: int, does: Callable) -> String:
		var all := []
		for round_ in 7:
			var from := Time.get_ticks_usec()
			for i in many: does.call(i)
			all.append((Time.get_ticks_usec() - from) / float(many))
		all.sort()
		return "%.1f to %.1f, middle %.1f" % [all[0], all[-1], all[3]]
	print("  %s, microseconds: a picture in which nothing happens %s" % [of, spent.call(400, func(_i): touch.show_state(touch.state, {}); touch._process(0.016))])
	finger(0, thumb())
	# The event goes straight to the layer, for what Godot and the game do with one is not its cost.
	var moved := InputEventScreenDrag.new()
	print("  a picture with a thumb that moves the stick %s" % spent.call(200, func(i):
		moved.position = thumb() + Vector2.from_angle(i * 0.1) * 40.0
		touch._input(moved)
		touch._process(0.016)))
	finger(0, thumb(), false)
	var flip := [states()[0], states()[1]]
	print("  another state %s" % spent.call(20, func(i): touch.show_state(flip[i % 2])))
	print("  painted anew for another size %s, %s pixels" % [spent.call(2, func(i): touch.clear = 0.1 + 0.1 * (i % 2); touch._made = []; touch.refresh()), touch._atlas.get_size()])


# --- pictures

func pictures(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	print("Drawn by ", RenderingServer.get_video_adapter_name(), " with ", RenderingServer.get_current_rendering_method())
	for which in ["shore", "night"]:
		for where in ["phone", "small phone", "upright phone", "small tablet", "dense phone"]:
			begin(which)
			of = "%s, %s" % [which, where]
			layer.remove_child(touch)
			var view := SubViewport.new()
			view.size = PLACES[where][0]
			view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			root.add_child(view)
			var behind := Screens.Place.new(which == "night")
			view.add_child(behind)
			behind.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			view.add_child(touch)
			touch.clear = 0.5
			Screen.insets = PLACES[where][1]
			Screen.density = PLACES[where][2]
			await frames(3)
			var bare := Screens.small(Screens.shown(view))
			var calls := RenderingServer.viewport_get_render_info(view.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			for state in states():
				for busy in [false, true]:
					now(state, {"calls": ["use"]} if busy else {})
					touch_in(view, 8, touch.size * 0.5, true)
					touch_in(view, 8, touch.size * 0.5, false)
					touch.let_go()
					if busy:
						if touch._does.has("move"):
							touch_in(view, 0, touch._home + Vector2(points(20) * (-1 if touch.left_handed else 1), -points(20)), true)
							var on := InputEventScreenDrag.new()
							on.index = 0
							on.position = touch._home + Vector2(points(70) * (-1 if touch.left_handed else 1), -points(100))
							view.push_input(on)
						touch_in(view, 1, touch.buttons[1].rect.get_center(), true)
					await frames(3)
					var image := Screens.shown(view)
					var name := "%s-%s-%s%s" % [which, where.replace(" ", "-"), state, "-busy" if busy else ""]
					var got := Screens.small(image)
					var blank := got.duplicate()
					blank.fill(got[0])
					check(Screens.apart(got, blank) > 0.02 and Screens.apart(got, bare) > 0.005, name + " shows no buttons")
					for b in touch.buttons: readable(image, b, name)
					image.save_png(folder.path_join(name + ".png"))
					if where == "phone":
						print("  %s: %d buttons, %d draw calls, %d without the fingers" % [name, touch.buttons.size(), RenderingServer.viewport_get_render_info(view.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), calls])
					touch.let_go()
			view.queue_free()
			await end()


func touch_in(view: SubViewport, index: int, at: Vector2, down: bool) -> void:
	var out := InputEventScreenTouch.new()
	out.index = index
	out.position = at
	out.pressed = down
	view.push_input(out)


# What was really drawn: the plate against the letters. The middle of many places near the rim, for some of them lie under a letter.
func readable(image: Image, b: Dictionary, name: String) -> void:
	var r: float = b.rect.size.y * 0.5
	var all := []
	for i in 16:
		var out := Vector2.from_angle(TAU * i / 16.0) * r * 0.84
		out.x += signf(out.x) * (b.rect.size.x * 0.5 - r)
		all.append(Look.contrast(touch._letters(b), image.get_pixelv(b.rect.get_center() + out)))
	all.sort()
	check(all[8] >= 4.5, "%s: %s on its plate" % [name, b.id], all)
