extends SceneTree
# Gamepad, mouse, active-device caps and rebinding in interface/keys.gd, plus live integration with
# Legend, LessonCard, Spots, Marks and Loc.
# Two unlike invented settings: (A) Harbour Courier (foot/ferry, multi-pad, triggers, sticks, UI caps)
# and (B) Alpine Observatory (rebinding, clashes, swap/refuse/take, reserved, persistence across schema
# evolution, and listen/capture).
#   godot --headless --path . --script tests/anka_keys.gd

const Keys := preload("res://addons/anka_world/interface/keys.gd")
const Legend := preload("res://addons/anka_world/interface/legend.gd")
const LessonCard := preload("res://addons/anka_world/interface/lesson_card.gd")
const Spots := preload("res://addons/anka_world/interface/spots.gd")
const Marks := preload("res://addons/anka_world/interface/marks.gd")
const Loc := preload("res://addons/anka_world/interface/loc.gd")

var failed := 0


func check(ok: bool, label: String) -> void:
	if ok: return
	failed += 1
	push_error("FAIL: " + label)


func near(a: float, b: float, eps: float, label: String) -> void:
	check(absf(a - b) <= eps, "%s (got %.4f, expected %.4f)" % [label, a, b])


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	await harbour_courier()
	alpine_observatory()
	four_stay_four()
	if failed == 0: print("ANKA KEYS OK")
	quit(mini(failed, 1))


# --- synthetic event builders

func key_ev(phys: int, down := true, shift := false, echo := false, keycode := 0, unicode := 0) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = phys as Key
	e.keycode = (keycode if keycode != 0 else phys) as Key
	e.unicode = unicode
	e.pressed = down
	e.shift_pressed = shift
	e.echo = echo
	return e


func mouse_btn(btn: int, down := true, shift := false) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = btn as MouseButton
	e.pressed = down
	e.shift_pressed = shift
	return e


func mouse_move(rel: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.relative = rel
	return e


func pad_btn(dev: int, btn: int, down := true) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = dev
	e.button_index = btn as JoyButton
	e.pressed = down
	return e


func pad_axis(dev: int, axis: int, val: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.device = dev
	e.axis = axis as JoyAxis
	e.axis_value = val
	return e


# ============================================================================
# Setting A: Harbour Courier (foot + ferry, keyboard + mouse + multi-pad,
# triggers with hysteresis, analogue stick radial dead zone + diagonal clamp,
# hot-plug/unplug, family caps, anti-jitter, browser keys, UI integration)
# ============================================================================

func harbour_courier() -> void:
	var k := Keys.new([
		{"id": "walk", "keys": [KEY_W, KEY_A, KEY_S, KEY_D], "stick": "left",
			"pad": [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT],
			"says": "Walk", "in": ["foot"], "hint": true},
		{"id": "steer", "keys": [KEY_W, KEY_A, KEY_S, KEY_D], "stick": "left", "says": "Steer", "in": ["ferry"], "hint": true},
		{"id": "board", "keys": [KEY_F], "pad": [JOY_BUTTON_X], "says": "Board", "in": ["foot"], "hint": true},
		{"id": "disembark", "keys": [KEY_F], "pad": [JOY_BUTTON_X], "says": "Disembark", "in": ["ferry"], "hint": true},
		{"id": "use", "keys": [KEY_E], "pad": [JOY_BUTTON_A], "says": "Use", "in": ["foot"], "hint": true},
		{"id": "aim", "keys": [], "mouse": [MOUSE_BUTTON_RIGHT], "triggers": [JOY_AXIS_TRIGGER_LEFT], "says": "Aim", "in": ["foot"]},
		{"id": "throw", "keys": [], "mouse": [MOUSE_BUTTON_LEFT], "triggers": [JOY_AXIS_TRIGGER_RIGHT], "says": "Throw", "in": ["foot"], "hint": true},
		{"id": "horn", "keys": [KEY_SLASH], "shift": false, "pad": [JOY_BUTTON_LEFT_SHOULDER], "says": "Horn", "in": ["ferry"]},
		{"id": "guide", "keys": [KEY_SLASH], "shift": true, "pad": [JOY_BUTTON_BACK], "says": "All keys", "shows": "?", "hint": true},
		{"id": "tips", "keys": [KEY_T], "pad": [JOY_BUTTON_RIGHT_SHOULDER], "says": "Tips", "group": "Help"},
		{"id": "pause", "keys": [KEY_ESCAPE], "pad": [JOY_BUTTON_START], "says": "Pause", "locked": true, "group": "System"},
		{"id": "photo", "keys": [KEY_P], "says": "Photo", "group": "Picture"},
	])
	check(k.clashes().is_empty(), "harbour: no initial clashes: %s" % [k.clashes()])

	var changes_seen := [0]
	k.changed.connect(func(): changes_seen[0] += 1)

	# --- Mouse press, hold, release ---
	check(k.pressed(mouse_btn(MOUSE_BUTTON_LEFT, true), "foot") == "throw", "harbour: LMB presses throw on foot")
	check(k.pressed(mouse_btn(MOUSE_BUTTON_LEFT, true), "ferry") == "", "harbour: LMB ignored on ferry")
	Input.parse_input_event(mouse_btn(MOUSE_BUTTON_RIGHT, true))
	Input.flush_buffered_events()
	check(k.held("aim", "foot") and not k.held("aim", "ferry"), "harbour: RMB held only on foot")
	near(k.strength("aim", "foot"), 1.0, 1e-4, "harbour: RMB strength is 1")
	Input.parse_input_event(mouse_btn(MOUSE_BUTTON_RIGHT, false))
	Input.flush_buffered_events()
	check(not k.held("aim", "foot") and k.released(mouse_btn(MOUSE_BUTTON_RIGHT, false), "foot") == "aim", "harbour: RMB released")

	# --- Browser character-key edge cases (Shift+/ -> ?, Shift+4 -> $, AZERTY physical W/Z) ---
	var web_q := InputEventKey.new()
	web_q.physical_keycode = KEY_NONE
	web_q.keycode = KEY_QUESTION
	web_q.unicode = 63
	web_q.pressed = true
	web_q.shift_pressed = true
	check(k.pressed(web_q, "foot") == "guide", "harbour: browser '?' without physical_keycode triggers guide")
	var de_q := key_ev(KEY_MINUS, true, true, false, KEY_QUESTION, 63)
	check(k.pressed(de_q, "foot") == "guide", "harbour: German keyboard '?' at physical minus triggers guide")
	var fr_z := key_ev(KEY_W, true, false, false, KEY_Z, 122)
	check(Keys.token_of(fr_z) == "key:%d" % KEY_W, "harbour: French AZERTY Z maps to physical KEY_W")

	# --- Pad family detection (desktop SDL GUID + Chrome/Firefox/Safari Web Gamepad IDs) ---
	check(Keys.detect_family("Xbox Wireless Controller", "030000005e040000130b000001050000") == "xbox", "family: Xbox desktop")
	check(Keys.detect_family("Xbox 360 Controller (XInput STANDARD GAMEPAD)", "Default Web Gamepad") == "xbox", "family: Xbox web")
	check(Keys.detect_family("Wireless Controller", "030000004c050000cc09000011010000") == "playstation", "family: PS4 by SDL GUID VID 054c")
	check(Keys.detect_family("DualSense Wireless Controller (STANDARD GAMEPAD Vendor: 054c Product: 0ce6)", "") == "playstation", "family: PS5 Chrome web")
	check(Keys.detect_family("054c-09cc-Wireless Controller", "Default Web Gamepad") == "playstation", "family: PS4 Firefox web")
	check(Keys.detect_family("Pro Controller", "030000007e0500000920000011810000") == "nintendo", "family: Switch Pro desktop")
	check(Keys.detect_family("057e-2009-Pro Controller", "") == "nintendo", "family: Switch Pro Firefox web")
	check(Keys.detect_family("8BitDo SN30 (Switch)", "") == "nintendo", "family: Nintendo by name")
	check(Keys.detect_family("USB Twin Gamepad", "03000000790000000600000010010000") == "generic", "family: generic USB pad")

	# --- Hot-plug pad 0 (Xbox) + anti-drift device switching ---
	k.joy_changed(0, true, "Xbox Wireless Controller", "030000005e040000130b000001050000")
	check(k.device == "keyboard" and not k.using_pad() and changes_seen[0] == 0, "harbour: plugging pad does not flip device until used")
	# Stick drift must NOT flip to pad.
	for drift in [0.12, -0.22, 0.35, 0.49]:
		k.notice(pad_axis(0, JOY_AXIS_LEFT_X, drift))
	check(k.device == "keyboard" and changes_seen[0] == 0, "harbour: stick drift does not flip to pad")
	k.notice(pad_axis(0, JOY_AXIS_LEFT_X, 0.0))

	# Real pad button press flips to pad and fires `changed` once.
	check(k.pressed(pad_btn(0, JOY_BUTTON_X, true), "foot") == "board", "harbour: Xbox X presses board")
	check(k.using_pad() and k.pad_family == "xbox" and changes_seen[0] == 1, "harbour: flipped to Xbox pad with changed signal")
	check(k.held("board", "foot") and k.held("disembark", "ferry"), "harbour: pad button held respects state")
	check(k.released(pad_btn(0, JOY_BUTTON_X, false), "foot") == "board", "harbour: Xbox X release detected")
	check(not k.held("board", "foot"), "harbour: Xbox X no longer held")

	# Tiny mouse movement and oscillating desk jitter must NOT flip back to keyboard.
	var before_jitter: int = changes_seen[0]
	k.notice(mouse_move(Vector2(6, -4)))
	for i in 15:
		k.notice(mouse_move(Vector2(10, 0)))
		k.notice(mouse_move(Vector2(-10, 0)))
	check(k.using_pad() and changes_seen[0] == before_jitter, "harbour: tiny mouse jitter does not flip from pad")

	# Deliberate multi-frame mouse movement DOES flip back to keyboard.
	for i in 6:
		k.notice(mouse_move(Vector2(10, 0)))
	check(k.device == "keyboard" and changes_seen[0] == before_jitter + 1, "harbour: deliberate mouse move flips to keyboard")

	# Stick motion >= pad_switch_threshold flips back to pad.
	k.notice(pad_axis(0, JOY_AXIS_LEFT_X, 0.6))
	check(k.using_pad() and changes_seen[0] == before_jitter + 2, "harbour: real stick push flips back to pad")
	k.notice(pad_axis(0, JOY_AXIS_LEFT_X, 0.0))

	# --- Trigger press threshold with hysteresis + idempotent pressed()/released() on same event ---
	check(k.pressed(pad_axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.45), "foot") == "" and not k.held("throw", "foot"), "harbour: trigger below trigger_on does not press")
	var rt_pull := pad_axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.55)
	check(k.pressed(rt_pull, "foot") == "throw" and k.released(rt_pull, "foot") == "" and k.held("throw", "foot"), "harbour: trigger crossing trigger_on presses")
	near(k.strength("throw", "foot"), 0.55, 1e-4, "harbour: trigger analogue strength")
	# Drop into hysteresis band (between 0.3 and 0.5): must stay held, neither press nor release!
	var rt_mid := pad_axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.40)
	check(k.pressed(rt_mid, "foot") == "" and k.released(rt_mid, "foot") == "" and k.held("throw", "foot"), "harbour: trigger stays held inside hysteresis band")
	# Drop below trigger_off (0.3): must release ONCE even if pressed() is checked before released()!
	var rt_rel := pad_axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.25)
	check(k.pressed(rt_rel, "foot") == "" and k.released(rt_rel, "foot") == "throw" and not k.held("throw", "foot"), "harbour: trigger releases below trigger_off")
	# Rise back into hysteresis band (0.42 < 0.5): must stay NOT held!
	var rt_rise := pad_axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.42)
	check(k.pressed(rt_rise, "foot") == "" and not k.held("throw", "foot"), "harbour: trigger stays off rising inside hysteresis band")
	k.notice(pad_axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.0))

	# --- Analogue stick way(): radial dead zone, Y-up inversion, no speed gain on diagonals ---
	# Inside radial dead zone (0.14, 0.14) -> len 0.198 <= 0.2
	k.notice(pad_axis(0, JOY_AXIS_LEFT_X, 0.14))
	k.notice(pad_axis(0, JOY_AXIS_LEFT_Y, -0.14))
	check(k.way("walk", "foot") == Vector2.ZERO and not k.held("walk", "foot"), "harbour: inside radial dead zone is zero")
	# Just outside radial dead zone (0.15, -0.15) -> len 0.212 > 0.2 (radial, NOT axial!)
	k.notice(pad_axis(0, JOY_AXIS_LEFT_X, 0.15))
	k.notice(pad_axis(0, JOY_AXIS_LEFT_Y, -0.15))
	var w_edge := k.way("walk", "foot")
	check(w_edge.length() > 0.0 and w_edge.x > 0.0 and w_edge.y > 0.0 and k.held("walk", "foot"), "harbour: radial dead zone passes (0.15, 0.15) smoothly")
	# Cardinal analogue: (0.6, 0.0) with dz=0.2 -> (0.5, 0.0); Y=-0.6 -> way.y = +0.5
	k.notice(pad_axis(0, JOY_AXIS_LEFT_X, 0.6))
	k.notice(pad_axis(0, JOY_AXIS_LEFT_Y, 0.0))
	near(k.way("walk", "foot").x, 0.5, 1e-4, "harbour: cardinal analogue X rescaled")
	near(k.way("walk", "foot").y, 0.0, 1e-4, "harbour: cardinal analogue Y is 0")
	k.notice(pad_axis(0, JOY_AXIS_LEFT_X, 0.0))
	k.notice(pad_axis(0, JOY_AXIS_LEFT_Y, -0.6))
	near(k.way("walk", "foot").y, 0.5, 1e-4, "harbour: stick up (-Y axis) maps to +Y forward")
	# Square-gated full diagonal (1.0, -1.0): length MUST be 1.0 (no speed gain on diagonals!)
	k.notice(pad_axis(0, JOY_AXIS_LEFT_X, 1.0))
	k.notice(pad_axis(0, JOY_AXIS_LEFT_Y, -1.0))
	var w_diag := k.way("walk", "foot")
	near(w_diag.length(), 1.0, 1e-4, "harbour: full stick diagonal length clamped to 1.0")
	near(w_diag.x, sqrt(0.5), 1e-4, "harbour: full stick diagonal X is cos(45)")
	near(w_diag.y, sqrt(0.5), 1e-4, "harbour: full stick diagonal Y is sin(45)")
	# Clear stick, test D-pad diagonal also clamped to length 1.0.
	k.notice(pad_axis(0, JOY_AXIS_LEFT_X, 0.0))
	k.notice(pad_axis(0, JOY_AXIS_LEFT_Y, 0.0))
	k.notice(pad_btn(0, JOY_BUTTON_DPAD_UP, true))
	k.notice(pad_btn(0, JOY_BUTTON_DPAD_RIGHT, true))
	near(k.way("walk", "foot").length(), 1.0, 1e-4, "harbour: D-pad diagonal length clamped to 1.0")
	k.notice(pad_btn(0, JOY_BUTTON_DPAD_UP, false))
	k.notice(pad_btn(0, JOY_BUTTON_DPAD_RIGHT, false))
	# Keyboard WASD diagonal keeps existing Vector2(1, 1) contract!
	Input.parse_input_event(key_ev(KEY_W, true))
	Input.parse_input_event(key_ev(KEY_D, true))
	Input.flush_buffered_events()
	check(k.way("walk", "foot") == Vector2(1, 1), "harbour: keyboard WASD keeps Vector2(1, 1) for existing callers")
	Input.parse_input_event(key_ev(KEY_W, false))
	Input.parse_input_event(key_ev(KEY_D, false))
	Input.flush_buffered_events()

	# --- Multiple pads, hot-plug and unplug (nothing stays held!) ---
	k.joy_changed(1, true, "Wireless Controller", "030000004c050000cc09000011010000")
	check(k.connected_pads() == [0, 1], "harbour: two pads connected")
	# Both pad 0 and pad 1 hold `use` (A / Cross).
	check(k.pressed(pad_btn(0, JOY_BUTTON_A, true), "foot") == "use", "harbour: pad 0 presses use")
	check(k.pad_family == "xbox", "harbour: active pad is Xbox")
	check(k.pressed(pad_btn(1, JOY_BUTTON_A, true), "foot") == "use", "harbour: pad 1 presses use")
	check(k.pad_family == "playstation", "harbour: switching to pad 1 updates family to playstation")
	# Pad 0 releases while pad 1 still holds -> stays held, released() returns "".
	check(k.released(pad_btn(0, JOY_BUTTON_A, false), "foot") == "" and k.held("use", "foot"), "harbour: stays held while second pad holds button")
	# Pad 1 also holds trigger and stick, then gets UNPLUGGED!
	k.pressed(pad_axis(1, JOY_AXIS_TRIGGER_RIGHT, 0.9), "foot")
	k.notice(pad_axis(1, JOY_AXIS_LEFT_X, 0.85))
	check(k.held("use", "foot") and k.held("throw", "foot") and k.way("walk", "foot").x > 0.5, "harbour: pad 1 holding button, trigger and stick")
	k.joy_changed(1, false)
	check(not k.held("use", "foot") and not k.held("throw", "foot") and k.way("walk", "foot") == Vector2.ZERO and k.strength("throw", "foot") == 0.0,
		"harbour: unplugging pad 1 clears every held button, trigger and stick")
	check(k.using_pad() and k.pad_device == 0 and k.pad_family == "xbox", "harbour: active pad falls back to remaining pad 0 (xbox)")
	# Unplug last pad via Godot's Input.joy_connection_changed signal -> flips back to keyboard!
	k.notice(pad_btn(0, JOY_BUTTON_A, true))
	check(k.held("use", "foot"), "harbour: pad 0 holding use before signal unplug")
	Input.joy_connection_changed.emit(0, false)
	check(not k.held("use", "foot") and k.device == "keyboard" and k.connected_pads().is_empty(),
		"harbour: Input.joy_connection_changed unplug clears held state and reverts to keyboard")

	# --- Pad caps across all 4 families + live Legend, LessonCard, Spots, Marks, Loc ---
	var legend := Legend.new()
	var card := LessonCard.new()
	var spots := Spots.new()
	var loc := Loc.new({
		"languages": ["en"],
		"tables": {"en": {"spot.bell": "[E] Ring harbour bell"}},
		"caps": {"[E]": "use"},
	})
	var stage := SubViewport.new()
	stage.size = Vector2i(800, 450)
	root.add_child(stage)
	var cam := Camera3D.new()
	stage.add_child(cam)
	var marks := Marks.new()
	stage.add_child(marks)
	root.add_child(legend)
	root.add_child(card)
	await process_frame

	spots.offer("harbour.bell", Vector3(0, 0, -5), 3.0, "spot.bell", func(): pass, {}, {"action": "board"})

	# Keyboard caps
	legend.show_rows(k.hint("foot"))
	check(legend.text == "WASD Walk   F Board   E Use   LMB Throw   ? All keys", "harbour legend keyboard: " + legend.text)
	card.present({"action": "use"}, "Press the interact key near the bell.", k.cap)
	check(card._key == "E" and card._dismiss == "T   Hide tips" and card.fits(), "harbour lesson card keyboard")
	check(spots.hint(Vector3(0, 0, -4), false, k.cap).cap == "F", "harbour spots keyboard cap uses row action")
	check(loc.t("spot.bell", {}, k.cap) == "[E] Ring harbour bell", "harbour loc keyboard cap")
	marks.show_marks(cam, [{"at": Vector3(0, 0, -5), "key": k.cap("use"), "label": "Bell", "near": 1.0}])
	var narrow_plate := marks.plate_of(marks.marks[0]).size.x

	# Hot-plug Xbox, PlayStation, Nintendo, generic in turn and verify all 5 UI surfaces!
	var family_cases := [
		[10, "Xbox Wireless Controller", "", "xbox", "A", "X", "RT", "View", "RB"],
		[11, "DualSense Wireless Controller", "", "playstation", "Cross", "Square", "R2", "Share", "R1"],
		[12, "Nintendo Switch Pro Controller", "", "nintendo", "B", "Y", "ZR", "-", "R"],
		[13, "Generic USB Pad", "", "generic", "B1", "B3", "R2", "Select", "R1"],
	]
	for fc in family_cases:
		k.joy_changed(fc[0], true, fc[1], fc[2])
		k.notice(pad_btn(fc[0], JOY_BUTTON_A, true))
		k.notice(pad_btn(fc[0], JOY_BUTTON_A, false))
		check(k.pad_family == fc[3], "harbour family detected: " + fc[3])
		legend.show_rows(k.hint("foot"))
		var want_legend := "L Stick Walk   %s Board   %s Use   %s Throw   %s All keys" % [fc[5], fc[4], fc[6], fc[7]]
		check(legend.text == want_legend, "harbour legend %s: got '%s'" % [fc[3], legend.text])
		card.present({"action": "use"}, "Press the interact key near the bell.", k.cap)
		check(card._key == fc[4] and card._dismiss == "%s   Hide tips" % fc[8] and card.fits(), "harbour lesson card %s" % fc[3])
		check(spots.hint(Vector3(0, 0, -4), false, k.cap).cap == fc[5], "harbour spots %s" % fc[3])
		check(loc.t("spot.bell", {}, k.cap) == "[%s] Ring harbour bell" % fc[4], "harbour loc %s" % fc[3])
		# Keyboard-only action falls back to keyboard cap in auto mode, empty in explicit "pad" mode.
		check(k.cap("photo") == "P" and k.cap("photo", "pad") == "", "harbour keyboard-only fallback on %s" % fc[3])
		if fc[3] == "playstation":
			marks.show_marks(cam, [{"at": Vector3(0, 0, -5), "key": k.cap("use"), "label": "Bell", "near": 1.0}])
			check(marks.plate_of(marks.marks[0]).size.x > narrow_plate, "harbour marks widens plate for multi-char PlayStation cap 'Cross'")
		k.joy_changed(fc[0], false)

	# LessonCard with a Keys table that has NO "tips" row must NOT push_error!
	var no_tips := Keys.new([{"id": "use", "keys": [KEY_E], "says": "Use"}])
	card.present({"action": "use"}, "Only one binding defined.", no_tips.cap)
	check(card._key == "E" and card._dismiss == "Hide tips", "harbour: cap() returns '' quietly for unknown id")

	# Clash checks for mouse, pad, trigger and stick overlap (and Shift ignored on pad) without triggering _init push_error.
	var clashing := Keys.new([
		{"id": "a", "keys": [KEY_A], "shift": false, "mouse": [MOUSE_BUTTON_LEFT], "pad": [JOY_BUTTON_A], "triggers": [JOY_AXIS_TRIGGER_LEFT], "stick": "left", "says": "A", "in": ["foot"]},
	])
	clashing.rows.append({"id": "b", "keys": [KEY_A], "shift": true, "mouse": [MOUSE_BUTTON_LEFT], "pad": [JOY_BUTTON_A], "triggers": [JOY_AXIS_TRIGGER_LEFT], "axes": [[JOY_AXIS_LEFT_Y, -1]], "stick": "", "says": "B", "in": ["foot"], "hint": false, "locked": false, "group": "Foot"})
	# Note: shift false vs shift true means KEY_A and LMB do NOT clash, while pad A, trigger LT, and stick/axis DO clash (3 clashes)!
	check(clashing.clashes().size() == 3, "harbour: pad/trigger/stick clashes detected regardless of keyboard shift: %s" % [clashing.clashes()])

	stage.free()
	legend.free()
	card.free()


# ============================================================================
# Setting B: Alpine Observatory (rebinding, clash rules, swap/refuse/take,
# reserved keys, locked rows, reset one/all, JSON persistence across schema
# changes with rows added & removed, and listen/capture/cancel)
# ============================================================================

func _observatory_rows(v2 := false) -> Array:
	var out := [
		{"id": "pan", "keys": [KEY_I, KEY_J, KEY_K, KEY_L], "stick": "right", "says": "Pan", "group": "Telescope"},
		{"id": "zoom_in", "keys": [], "mouse": [MOUSE_BUTTON_WHEEL_UP], "pad": [JOY_BUTTON_RIGHT_SHOULDER], "says": "Zoom in", "in": ["scope"], "group": "Telescope"},
		{"id": "zoom_out", "keys": [], "mouse": [MOUSE_BUTTON_WHEEL_DOWN], "pad": [JOY_BUTTON_LEFT_SHOULDER], "says": "Zoom out", "in": ["scope"], "group": "Telescope"},
		{"id": "shutter", "keys": [KEY_SPACE], "pad": [JOY_BUTTON_A] if v2 else [], "says": "Shutter", "in": ["scope"], "group": "Telescope"},
		{"id": "hatch", "keys": [KEY_SPACE], "pad": [JOY_BUTTON_B], "says": "Hatch", "in": ["dome"], "group": "Dome"},
		{"id": "mark", "keys": [KEY_M], "pad": [JOY_BUTTON_X], "says": "Mark star", "in": ["scope"], "group": "Telescope"},
		{"id": "note", "keys": [KEY_N], "pad": [JOY_BUTTON_Y], "says": "Log note", "in": ["scope"], "group": "Telescope"},
		{"id": "calibrate", "keys": [KEY_C], "shift": false, "says": "Calibrate", "in": ["scope"], "group": "Telescope"},
		{"id": "reset_dome", "keys": [KEY_C], "shift": true, "says": "Zero dome", "in": ["scope"], "shows": "Shift C*", "group": "Dome"},
		{"id": "lock_menu", "keys": [KEY_TAB], "pad": [JOY_BUTTON_START], "says": "Menu", "locked": true, "group": "System"},
	]
	if not v2:
		out.append({"id": "legacy_lamp", "keys": [KEY_O], "says": "Desk lamp", "in": ["dome"], "group": "Dome"})
	else:
		out.append({"id": "new_filter", "keys": [KEY_G], "says": "Solar filter", "in": ["scope"], "group": "Telescope"})
	return out


func alpine_observatory() -> void:
	var k := Keys.new(_observatory_rows(false), {"reserved": [KEY_ESCAPE, KEY_F12, "pad:%d" % JOY_BUTTON_GUIDE]})
	check(k.clashes().is_empty(), "obs: no initial clashes")
	check(k.groups() == ["Telescope", "Dome", "System"], "obs: groups in order")
	check(not k.is_changed(), "obs: starts unchanged")

	var changed_count := [0]
	k.changed.connect(func(): changed_count[0] += 1)

	# --- Reserved keys & locked rows ---
	check(k.is_reserved(KEY_ESCAPE) and k.is_reserved(KEY_F12) and k.is_reserved("pad:%d" % JOY_BUTTON_GUIDE), "obs: reserved queries")
	var r_esc := k.rebind("mark", "key", key_ev(KEY_ESCAPE))
	check(not r_esc.ok and r_esc.why == "reserved" and k.cap("mark", "key") == "M", "obs: Escape cannot be taken")
	var r_f12 := k.rebind("mark", "key", key_ev(KEY_F12))
	check(not r_f12.ok and r_f12.why == "reserved", "obs: custom reserved F12 cannot be taken")
	var r_guide := k.rebind("mark", "pad", pad_btn(0, JOY_BUTTON_GUIDE))
	check(not r_guide.ok and r_guide.why == "reserved", "obs: reserved pad Guide cannot be taken")
	var r_locked := k.rebind("lock_menu", "key", key_ev(KEY_Q))
	check(not r_locked.ok and r_locked.why == "locked", "obs: locked row cannot be rebound")
	var r_steal_lock := k.rebind("mark", "key", key_ev(KEY_TAB), "swap")
	check(not r_steal_lock.ok and r_steal_lock.why == "locked", "obs: swap cannot steal from locked row")

	# --- Wrong slot rejection ---
	var r_wrong1 := k.rebind("mark", "pad", key_ev(KEY_Q))
	var r_wrong2 := k.rebind("mark", "key", pad_btn(0, JOY_BUTTON_B))
	check(not r_wrong1.ok and r_wrong1.why == "wrong_slot" and not r_wrong2.ok and r_wrong2.why == "wrong_slot", "obs: device/slot mismatch refused")

	# --- Conflicts & state/shift rules + refuse vs swap vs take ---
	# Binding `mark` (scope) to KEY_N (note, scope) clashes.
	var cf := k.conflicts("mark", "key", key_ev(KEY_N))
	check(cf.size() == 1 and cf[0].id == "note", "obs: conflicts reports note")
	# Binding `mark` (scope) to KEY_O (legacy_lamp, dome) does NOT clash (disjoint states!).
	check(k.conflicts("mark", "key", key_ev(KEY_O)).is_empty(), "obs: disjoint states do not clash")
	# Binding `mark` (no shift) to KEY_C clashes with BOTH calibrate (shift:false) and reset_dome (shift:true)!
	check(k.conflicts("mark", "key", key_ev(KEY_C)).size() == 2, "obs: unshifted row clashes with both shift:false and shift:true")

	# Refuse mode leaves binding unchanged.
	var r_ref := k.rebind("mark", "key", key_ev(KEY_N), "refuse")
	check(not r_ref.ok and r_ref.why == "clash" and r_ref.clashes.size() == 1 and k.cap("mark", "key") == "M", "obs: refuse keeps old binding")

	# Swap mode swaps mark (M) <-> note (N) atomically!
	var r_swap := k.rebind("mark", "key", key_ev(KEY_N), "swap")
	check(r_swap.ok and r_swap.swapped == ["note"] and k.cap("mark", "key") == "N" and k.cap("note", "key") == "M" and k.clashes().is_empty(), "obs: swap exchanges keys cleanly")
	check(k.pressed(key_ev(KEY_N), "scope") == "mark" and k.pressed(key_ev(KEY_M), "scope") == "note", "obs: swapped keys respond immediately")

	# Unsafe swap check: bind `hatch` (dome) to KEY_U; bind `shutter` (scope) to KEY_U (disjoint states OK).
	# Now try to swap `mark` (scope, currently N) with `pan` (Always, I/J/K/L) at index 0?
	# Even simpler: give `hatch` (dome) KEY_N (free in dome!). Now try to swap `mark` (scope, N) with `pan` (Always, key:0 = I):
	# Giving `pan` (Always) KEY_N would clash with `hatch` (dome, N) -> swap MUST refuse!
	check(k.rebind("hatch", "key", key_ev(KEY_N)).ok, "obs: hatch (dome) takes N without clashing scope")
	var r_unsafe := k.rebind("mark", "key", key_ev(KEY_I), "swap")
	check(not r_unsafe.ok and r_unsafe.why == "clash" and k.cap("mark", "key") == "N", "obs: unsafe secondary clash refuses swap")

	# Take mode clears clashing binding on the other row.
	var r_take := k.rebind("mark", "key", key_ev(KEY_M), "take")
	check(r_take.ok and k.cap("mark", "key") == "M" and k.cap("note", "key") == "" and k.clashes().is_empty(), "obs: take steals binding and clears old holder")

	# Cross-type rebind: key -> mouse, pad button -> trigger!
	check(k.rebind("note", "key", mouse_btn(MOUSE_BUTTON_MIDDLE)).ok and k.cap("note", "key") == "MMB", "obs: rebind key slot to mouse button")
	check(k.pressed(mouse_btn(MOUSE_BUTTON_MIDDLE), "scope") == "note", "obs: rebound mouse button fires note")
	check(k.rebind("mark", "pad", pad_axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.9)).ok, "obs: rebind pad slot to trigger")
	k.joy_changed(0, true, "Xbox Wireless Controller", "")
	k.notice(pad_axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.0))
	check(k.cap("mark", "pad") == "RT" and k.cap("mark", "playstation") == "R2" and k.cap("mark", "nintendo") == "ZR", "obs: rebound trigger cap follows pad family")
	check(k.pressed(pad_axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.8), "scope") == "mark", "obs: rebound trigger fires mark")
	k.joy_changed(0, false)

	# Rebinding a row with `shows` replaces its custom cap until reset!
	check(k.cap("reset_dome", "key") == "Shift C*", "obs: default shows cap active before rebind")
	check(k.rebind("reset_dome", "key", key_ev(KEY_Z)).ok and k.cap("reset_dome", "key") == "Shift Z", "obs: rebind clears stale shows cap")
	check(k.reset("reset_dome").ok and k.cap("reset_dome", "key") == "Shift C*", "obs: reset restores shows cap")

	# 4-way slot rebind and internal swap (pan: I, J, K, L), plus refusal of whole-slot overwrite.
	var r_4way_whole := k.rebind("pan", "key", key_ev(KEY_U))
	check(not r_4way_whole.ok and r_4way_whole.why == "wrong_slot", "obs: 4-way row refuses whole-slot key overwrite")
	check(k.rebind("pan", 0, key_ev(KEY_K), "swap").ok, "obs: internal 4-way swap I <-> K")
	check(k.cap("pan", "key:0") == "K" and k.cap("pan", "key:2") == "I" and k.cap("pan", "key") == "KJIL", "obs: 4-way slot caps updated")
	check(k.reset("pan").ok and k.cap("pan", "key") == "IJKL", "obs: reset restores 4-way row")

	# Unbind with null and rebind to directional stick axis.
	check(k.rebind("note", "pad", null).ok and k.cap("note", "pad") == "", "obs: null event unbinds pad slot")
	check(k.rebind("note", "pad", pad_axis(0, JOY_AXIS_LEFT_Y, -0.8)).ok and k.cap("note", "xbox") == "LS Up", "obs: rebind pad slot to directional stick axis")
	k.joy_changed(0, true, "Xbox Wireless Controller", "")
	check(k.pressed(pad_axis(0, JOY_AXIS_LEFT_Y, -0.7), "scope") == "note" and k.held("note", "scope"), "obs: directional stick axis presses and holds")
	check(k.released(pad_axis(0, JOY_AXIS_LEFT_Y, -0.1), "scope") == "note" and not k.held("note", "scope"), "obs: directional stick axis releases")
	k.joy_changed(0, false)

	# Reset one (with clash resolution) and reset_all.
	k.reset_all()
	check(not k.is_changed() and k.changes().is_empty(), "obs: reset_all clears all changes")
	check(k.rebind("mark", "key", key_ev(KEY_N), "swap").ok, "obs: swap mark <-> note before single reset")
	var r_one := k.reset("mark")
	check(r_one.ok and k.cap("mark", "key") == "M" and k.cap("note", "key") == "N" and k.clashes().is_empty(), "obs: reset one resolves clash cleanly")

	# --- Persistence: changes() / restore() as plain JSON data across schema evolution ---
	k.reset_all()
	check(k.rebind("shutter", "key", key_ev(KEY_B)).ok, "obs v1: shutter -> B")
	# Simulate French AZERTY user pressing 'A' (physical KEY_Q) to bind `note`!
	var fr_a := key_ev(KEY_Q, true, false, false, KEY_A, 97)
	check(k.rebind("note", "key", fr_a).ok, "obs v1: note -> physical KEY_Q (AZERTY A)")
	check(k.rebind("mark", "key", key_ev(KEY_G)).ok, "obs v1: mark -> G (will collide with v2 new_filter!)")
	check(k.rebind("mark", "pad", pad_axis(0, JOY_AXIS_TRIGGER_LEFT, 0.9)).ok, "obs v1: mark pad -> LT")
	check(k.rebind("legacy_lamp", "key", key_ev(KEY_U)).ok, "obs v1: legacy_lamp -> U (will be removed in v2!)")

	var raw_diff := k.changes()
	check(raw_diff.has("shutter") and not raw_diff.shutter.has("pad"), "obs v1: sparse diff omits unmodified pad side")
	check(raw_diff.note.key == ["key:%d" % KEY_Q], "obs v1: saved by physical keycode")
	var json_text := JSON.stringify(raw_diff)
	var parsed: Dictionary = JSON.parse_string(json_text)
	check(parsed == raw_diff, "obs v1: changes() round-trips losslessly through JSON")

	# Load into v2 (legacy_lamp removed, new_filter added on KEY_G, shutter gained default pad JOY_BUTTON_A).
	var k2 := Keys.new(_observatory_rows(true), {"reserved": [KEY_ESCAPE, KEY_F12]})
	var rest := k2.restore(parsed)
	check(rest.unknown == ["legacy_lamp"], "obs v2: removed row ignored cleanly in unknown")
	check(k2.cap("shutter", "key") == "B" and k2.cap("shutter", "xbox") == "A", "obs v2: shutter keeps saved key AND gets new default pad")
	check(k2.cap("note", "key") == "Q", "obs v2: note restored by physical keycode")
	check(k2.cap("mark", "xbox") == "LT", "obs v2: mark keeps non-clashing saved pad trigger")
	check(k2.cap("mark", "key") == "M" and k2.cap("new_filter", "key") == "G", "obs v2: clashing saved key reverted so new row keeps default")
	check(k2.clashes().is_empty(), "obs v2: zero clashes guaranteed after restore")

	# Malformed / corrupted save data must never crash or push_error.
	var bad_save := {
		"shutter": "not_a_dict",
		"note": {"key": ["key:%d" % KEY_ESCAPE]},
		"mark": {"key": ["pad:0"]},
		"pan": {"key": ["key:%d" % KEY_U]},
		"lock_menu": {"key": ["key:%d" % KEY_Q]},
		"ghost": {"key": ["key:%d" % KEY_R]},
	}
	var bad_res := k2.restore(bad_save)
	check(bad_res.applied.is_empty() and bad_res.unknown == ["ghost"] and k2.clashes().is_empty(), "obs v2: malformed/reserved/wrong-arity save entries safely dropped")

	# --- Listen helper: capture, ignore noise, wrong_slot, reserved, cancel, clash, bound ---
	k2.reset_all()
	check(not k2.listen("lock_menu", "key"), "obs listen: refuses locked row")
	check(not k2.listen("missing_row", "key"), "obs listen: refuses unknown row")
	check(k2.listen("mark", "key"), "obs listen: starts listening for mark key")
	check(k2.listening().id == "mark", "obs listen: listening() reports active row")
	# Noise ignored: mouse motion, key release, echo, stick drift.
	check(k2.capture(mouse_move(Vector2(200, 0))).state == "waiting", "obs listen: ignores mouse motion")
	check(k2.capture(key_ev(KEY_Q, false)).state == "waiting", "obs listen: ignores key release")
	check(k2.capture(key_ev(KEY_Q, true, false, true)).state == "waiting", "obs listen: ignores key echo")
	check(k2.capture(pad_axis(0, JOY_AXIS_LEFT_X, 0.25)).state == "waiting", "obs listen: ignores stick drift")
	# Wrong device stays listening!
	var w_res := k2.capture(pad_btn(0, JOY_BUTTON_B, true))
	check(w_res.state == "wrong_slot" and w_res.listening and not k2.listening().is_empty(), "obs listen: wrong device keeps listening")
	# Reserved key stays listening!
	var r_res := k2.capture(key_ev(KEY_F12, true))
	check(r_res.state == "reserved" and r_res.listening and not k2.listening().is_empty(), "obs listen: reserved key keeps listening")
	# Cancel key (Escape) cancels cleanly!
	var c_res := k2.capture(key_ev(KEY_ESCAPE, true))
	check(c_res.state == "cancelled" and k2.listening().is_empty() and k2.cap("mark", "key") == "M", "obs listen: Escape cancels")

	# Listen + clash -> returns event for UI confirm -> UI calls rebind(..., "swap")!
	check(k2.listen("mark", "key"), "obs listen: restart for clash test")
	var cl_res := k2.capture(key_ev(KEY_N, true))
	check(cl_res.state == "clash" and cl_res.clashes.size() == 1 and cl_res.clashes[0].id == "note" and k2.listening().is_empty(), "obs listen: clash returned with event")
	check(k2.rebind(cl_res.id, cl_res.slot, cl_res.event, "swap").ok and k2.cap("mark", "key") == "N" and k2.cap("note", "key") == "M", "obs listen: UI confirms swap with captured event")

	# Listen for pad slot with on_clash="swap" binds trigger directly!
	check(k2.listen("mark", "pad", {"on_clash": "swap"}), "obs listen: start pad listen")
	var b_res := k2.capture(pad_axis(0, JOY_AXIS_TRIGGER_RIGHT, 0.85))
	check(b_res.state == "bound" and k2.cap("mark", "xbox") == "RT" and k2.listening().is_empty(), "obs listen: captures pad trigger")

	# Manual cancel_listen().
	check(k2.listen("note", "key") and not k2.listening().is_empty(), "obs listen: manual cancel setup")
	k2.cancel_listen()
	check(k2.listening().is_empty() and k2.capture(key_ev(KEY_Q)).state == "idle", "obs listen: cancel_listen returns to idle")


# Nobody may end up unable to walk because another thing took one of the four keys.
func four_stay_four() -> void:
	var k := Keys.new([
		{"id": "row", "keys": [KEY_W, KEY_A, KEY_S, KEY_D], "says": "Row", "in": ["boat"]},
		{"id": "net", "keys": [KEY_N], "says": "Cast the net", "in": ["boat"]}])
	check(not k.rebind("net", "key", key_ev(KEY_W), "take").ok, "boat: take refuses one of four walking keys")
	check(not k.rebind("row", "key:0", null).ok, "boat: one of four walking keys cannot be emptied")
	check(k.rows[0]["keys"].size() == 4, "boat: four keys stay four")
	check(k.rebind("net", "key", key_ev(KEY_W), "swap").ok and k.rows[0]["keys"] == [KEY_N, KEY_A, KEY_S, KEY_D], "boat: swap gives the other key instead")
	k.rebind("net", "key", key_ev(KEY_M))
	k.rebind("row", "key:0", key_ev(KEY_W))
	k.rebind("row", "key:0", key_ev(KEY_N))
	k.rebind("net", "mouse", null)
	k.reset("net")
	check(k.rows[0]["keys"].size() == 4, "boat: reset of another row leaves four keys")
	k.reset_all()
	check(not k.rebind("row", "key:0", mouse_btn(MOUSE_BUTTON_LEFT)).ok, "boat: mouse cannot replace a direction")
	k.reset_all()
	check(not k.rebind("row", "key:4", key_ev(KEY_U)).ok, "boat: a fifth direction would disable movement")
	k.reset_all()
	k.rebind("net", "key", mouse_btn(MOUSE_BUTTON_LEFT))
	check(not k.rebind("net", "key", key_ev(KEY_W), "swap").ok, "boat: a mouse swap cannot disable movement")
	k.restore({"row": {"key": ["mouse:1", "key:65", "key:83", "key:68"]}})
	check(k.rows[0]["keys"].size() == 4, "boat: a saved mouse direction falls back to four keys")
	k.reset_all()
	k.rebind("net", "key", key_ev(KEY_W), "swap")
	k.rebind("net", "key", mouse_btn(MOUSE_BUTTON_LEFT))
	k.reset("net")
	check(k.rows[0]["keys"].size() == 4 and k.clashes().is_empty(), "boat: reset cannot swap in a mouse direction")
	var pad := Keys.new([{"id": "walk", "says": "Walk", "pad": [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT]},
		{"id": "jump", "says": "Jump", "pad": [JOY_BUTTON_A]}])
	check(not pad.rebind("jump", "pad", pad_btn(0, JOY_BUTTON_DPAD_UP), "take").ok, "boat: taking one D-pad button would disable all four")
	var updated := Keys.new([
		{"id": "net", "keys": [KEY_N], "says": "Cast"},
		{"id": "row", "keys": [KEY_W, KEY_A, KEY_S, KEY_D], "says": "Row"},
		{"id": "new", "keys": [KEY_U], "says": "New action"}])
	updated.restore({"row": {"key": ["key:85", "key:65", "key:83", "key:68"]}, "net": {"key": ["key:87"]}})
	check(updated.rows[1]["keys"].size() == 4 and updated.clashes().is_empty(), "boat: new default conflicting with saved controls preserves movement")
