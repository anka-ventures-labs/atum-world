extends SceneTree
## Headless proof for Part 3 (pulling out, stopping by the way, nudged cruise, story stop_at / pulled_over)
## across two unlike invented settings:
## 1. Left-hand mountain pass road: progressive turnout, blocked bay mid-approach fallback,
##    continuous-traffic no-gap timeout (never stuck forever), and Parking.approach_before().
## 2. Right-hand ferry quay coastal road: player takes wheel mid-pull-off & mid-rejoin (continuous velocity),
##    nudged cruise with manual steering hold + brake cancel + resume, and StoryGame `stop_at` + `pulled_over`.

const Network := preload("res://addons/anka_world/streets/network.gd")
const Traffic := preload("res://addons/anka_world/streets/traffic.gd")
const Driver := preload("res://addons/anka_world/streets/driver.gd")
const Parking := preload("res://addons/anka_world/streets/parking.gd")
const StoryGame := preload("res://addons/anka_world/story/story_game.gd")
const Touch := preload("res://addons/anka_world/interface/touch.gd")
const Ground := preload("res://tests/anka_parking.gd").TestGround

const DT := 1.0 / 60.0

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	ok = false
	push_error("ANKA PULLOUT FAIL: " + what)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	_test_mountain_left_hand_blocked_and_no_gap()
	_test_ferry_right_hand_takeover_and_cruise()
	await _test_story_stop_at_and_pulled_over()
	if ok:
		print("ANKA PULLOUT OK, %d checks" % checks)
	quit(0 if ok else 1)


static func _straight_net(side: String, length_m := 420.0, speed := 18.0) -> Network:
	var pts_n := []
	var pts_s := []
	var lane_x := 1.83 if side == "right" else -1.83
	var steps := int(length_m / 10.0)
	for i in steps + 1:
		var z := -float(i) * 10.0
		pts_n.append_array([lane_x, 0.0, z])
		pts_s.append_array([-lane_x, 0.0, -length_m + float(i) * 10.0])
	var net := Network.new()
	net.setup({
		"side": side,
		"lanes": [
			{"road": 0, "width": 3.66, "clear": 12.0, "speed": speed, "enter": true, "leave": true, "next": [], "points": pts_n},
			{"road": 0, "width": 3.66, "clear": 12.0, "speed": speed, "enter": true, "leave": true, "next": [], "points": pts_s},
		],
	})
	return net


# Setting 1: Left-hand mountain pass road.
func _test_mountain_left_hand_blocked_and_no_gap() -> void:
	var net := _straight_net("left", 460.0, 16.0)
	var ground := Ground.new()
	var traffic := Traffic.new()
	traffic.setup(net, 19)
	traffic.ground = ground

	# 1a. Parking.approach_before picks the outgoing lane inside own_rect even when the opposite lane is nearer to marker.
	var own := Rect2(-25.0, -400.0, 50.0, 400.0)
	var marker := Vector3(0.4, 0.0, -395.0) # slightly closer to southbound lane (x=+1.83), whose incoming lies OUTSIDE own_rect (z < -400)!
	var app := Parking.approach_before(net, own, marker, 120.0)
	check(not app.is_empty(), "LH mountain: approach_before finds interior approach")
	check(app.get("route", PackedInt32Array()).size() >= 1 and int(app.route[0]) == 0,
		"LH mountain: approach_before chose outgoing lane 0 inside own_rect (got %s)" % [app.get("route")])
	check(own.has_point(Vector2(app.at.x, app.at.z)) and app.way.z < -0.9,
		"LH mountain: approach start lies inside own_rect facing -Z")

	# 1b. Progressive turnout search + blocked bay mid-approach switches to an alternate clear bay ahead.
	var driver := Driver.new()
	driver.setup(ground, traffic)
	driver.place(net.point(0, 30.0), 0.0)
	var onward := net.point(0, 430.0)
	check(driver.go(onward), "LH mountain: autopilot started")

	var stop_pt := Vector3(-6.0, 0.0, -170.0)
	var res := driver.pull_in(stop_pt, {"continue_to": onward, "progressive": true, "max_bay_distance": 24.0})
	check(res.get("ok", false), "LH mountain: progressive pull_in found initial bay")
	var initial_bay_s := float(res.stop.bay_s)
	check(float(res.stop.offset) < -2.8, "LH mountain: bay is on left shoulder")

	# Advance halfway to leave_s, then drop a blocking car right into the chosen bay!
	for _i in 240:
		driver.step(DT)
		traffic.step(DT, driver.seen())
		if driver.me and float(driver.me.s) > 95.0:
			break
	traffic.stand([{"pose": res.stop.bay, "half": Vector2(1.0, 2.5)}])

	var pulled := {"ok": false, "bay_s": 0.0}
	var aborts: Array[String] = []
	driver.pulled_in.connect(func(s: Dictionary): pulled.ok = true; pulled.bay_s = float(s.bay_s))
	driver.pull_in_aborted.connect(func(why: String): aborts.append(why))
	for _i in 1800:
		driver.step(DT)
		traffic.step(DT, driver.seen())
		if pulled.ok:
			break
	check(pulled.ok and pulled.bay_s > initial_bay_s + 5.0,
		"LH mountain: blocked bay mid-approach smoothly shifted to alternate clear bay ahead (%.1f -> %.1f)" % [initial_bay_s, pulled.bay_s])
	check(driver.is_pulled_over(), "LH mountain: driver reports pulled_over in alternate bay")

	# 1c. No gap in traffic: keep spawning cars right behind the bay so gap_clear() stays false.
	# Car must NOT collide, must emit pull_in_aborted("no_gap") after gap_wait_max, and settle safely in "parked".
	driver.gap_courtesy_after = 0.0 # disable courtesy yield for the hard continuous-stream wall test
	driver.gap_wait_max = 3.0
	aborts.clear()
	check(driver.rejoin(onward), "LH mountain: requested rejoin into continuous traffic")
	check(driver.parking_state() == "wait_gap" and driver.blink() == 1, "LH mountain: blinking right (+1) to rejoin left-hand lane")
	var stream_cars := []
	for step_i in 300:
		if step_i % 35 == 0:
			var blocker := traffic.add({}, 0, maxf(5.0, pulled.bay_s - 22.0))
			if not blocker.is_empty():
				blocker.v = 12.0
				stream_cars.append(blocker)
		driver.step(DT)
		traffic.step(DT, driver.seen())
		if aborts.has("no_gap"):
			break
	check(aborts.has("no_gap"), "LH mountain: continuous traffic with zero gap emits pull_in_aborted('no_gap')")
	check(driver.parking_state() == "parked" and absf(driver.speed()) < 0.05,
		"LH mountain: after no_gap timeout car rests safely in parked bay (state=%s)" % driver.parking_state())

	# Clear traffic and verify a fresh rejoin succeeds cleanly!
	for c in traffic.vehicles.duplicate():
		traffic.remove(c)
	var rejoined_flag := [false]
	driver.rejoined.connect(func(): rejoined_flag[0] = true)
	driver.gap_wait_max = 15.0
	check(driver.rejoin(onward), "LH mountain: retry rejoin after traffic clears")
	for _i in 600:
		driver.step(DT)
		traffic.step(DT, driver.seen())
		if rejoined_flag[0]:
			break
	check(rejoined_flag[0] and driver.driving_itself(), "LH mountain: rejoins cleanly once traffic clears")


# Setting 2: Right-hand ferry quay coastal road.
func _test_ferry_right_hand_takeover_and_cruise() -> void:
	var net := _straight_net("right", 440.0, 20.0)
	var ground := Ground.new()
	var traffic := Traffic.new()
	traffic.setup(net, 23)
	traffic.ground = ground

	var driver := Driver.new()
	driver.setup(ground, traffic)
	driver.cruise_step = 2.5
	driver.cruise_min = 5.0
	driver.cruise_max = 30.0
	driver.place(net.point(0, 30.0), 0.0)
	var onward := net.point(0, 410.0)
	check(driver.go(onward), "RH quay: autopilot started")

	# 2a. Mid-pull-off player takeover preserves velocity without a jump and emits pull_in_aborted("player").
	var aborts: Array[String] = []
	driver.pull_in_aborted.connect(func(why: String): aborts.append(why))
	var res := driver.pull_in(Vector3(6.0, 0.0, -170.0), {"continue_to": onward})
	check(res.get("ok", false), "RH quay: pull-in accepted")
	var took_over := false
	for _i in 1800:
		driver.step(DT)
		traffic.step(DT, driver.seen())
		if driver.parking_state() == "pull_off" and driver.velocity().length() > 3.0:
			var v_before := driver.velocity()
			driver.step(DT, 0.0, 0.4, false, 0.0) # player steers left back onto road mid-pull-off
			var v_after := driver.velocity()
			check(not driver.driving_itself() and driver.parking_state() == "", "RH quay: mid-pull-off steer gives player immediate control")
			check(aborts.has("player"), "RH quay: mid-pull-off takeover emits pull_in_aborted('player')")
			check(absf(v_after.length() - v_before.length()) < 1.5,
				"RH quay: mid-pull-off takeover preserves speed smoothly (%.2f -> %.2f)" % [v_before.length(), v_after.length()])
			took_over = true
			break
	check(took_over, "RH quay: reached pull_off and tested player takeover")

	# 2b. Nudged cruise with manual steering hold, brake cancel, and resume on nudge-up.
	driver.place(net.point(0, 40.0), 0.0)
	driver.drive.speed = 12.0
	var cruise_events := []
	driver.cruise_changed.connect(func(spd: float, hold: bool): cruise_events.append([spd, hold]))
	var c1 := driver.nudge_cruise(1) # 12.0 snaps to 12.5, +2.5 -> 15.0 m/s
	check(absf(c1 - 15.0) < 0.05 and driver.cruise_hold, "RH quay: nudge_cruise(+1) sets 15.0 m/s and holds (got %.2f)" % c1)
	var c2 := driver.nudge_cruise(1) # -> 17.5 m/s
	check(absf(c2 - 17.5) < 0.05, "RH quay: second nudge_cruise(+1) steps to 17.5 m/s (got %.2f)" % c2)
	for _i in 360:
		driver.step(DT, 0.0, 0.0, false, 0.0) # zero pedal: cruise holds speed while player steers manually
		traffic.step(DT, driver.seen())
	check(absf(driver.speed() - 17.5) < 1.2, "RH quay: manual cruise holds near 17.5 m/s (got %.2f)" % driver.speed())

	# Pressing brake cancels cruise_hold immediately (player always has upper hand).
	driver.step(DT, -0.6, 0.0, false, 0.0)
	check(not driver.cruise_hold, "RH quay: braking cancels cruise_hold immediately")
	# Let speed drop slightly, then nudge +1 resumes previous setpoint (17.5 m/s).
	driver.drive.speed = 10.0
	var c_resume := driver.nudge_cruise(1)
	check(absf(c_resume - 17.5) < 0.05 and driver.cruise_hold,
		"RH quay: nudge_cruise(+1) after brake resumes prior 17.5 m/s setpoint (got %.2f)" % c_resume)
	# Sent somewhere with a speed held, it stays where it has arrived.
	driver.place(net.point(0, 40.0), 0.0)
	var came := [false]
	driver.arrived.connect(func(): came[0] = true, CONNECT_ONE_SHOT)
	check(driver.go(net.point(0, 110.0)) and driver.cruise_hold, "RH quay: it drives itself with a held speed")
	for _i in 3600:
		driver.step(DT, 0.0, 0.0, false, 0.0)
		traffic.step(DT, driver.seen())
		if came[0]: break
	var stood := driver.pose.origin
	for _i in 180:
		driver.step(DT, 0.0, 0.0, false, 0.0)
		traffic.step(DT, driver.seen())
	check(came[0] and driver.pose.origin.distance_to(stood) < 0.5, "RH quay: it arrived (%s) and then went on %.1f m by itself" % [came[0], driver.pose.origin.distance_to(stood)])
	driver.set_cruise(17.5)
	# Nudging below cruise_min turns cruise off cleanly.
	driver.set_cruise(5.0)
	var c_off := driver.nudge_cruise(-1)
	check(c_off == 0.0 and not driver.cruise_hold, "RH quay: nudging below cruise_min turns cruise off")


static func _write_json(path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


func _key(code: Key, pressed := true) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	return e


# Story mechanic integration: kind:"stop_at" step + pulled_over & cruising conditions + EN/VI keys.
func _test_story_stop_at_and_pulled_over() -> void:
	var base := OS.get_temp_dir().path_join("atum_pullout_%d" % Time.get_ticks_usec())
	var dir := base.path_join("data")
	_write_json(dir.path_join("manifest.json"), {
		"root": ".",
		"hours_per_day": 24,
		"title": "game.title", "subtitle": "game.sub", "end_title": "game.end",
		"languages": ["en", "vi"],
		"language_names": {"en": "English", "vi": "Tiếng Việt"},
		"mechanics": {"drive": true},
		"cast": ["player"],
		"places": ["quay_start", "car_bay", "view_layby"],
		"conditions": ["moved", "closed"],
		"results": [],
		"external_facts": ["stop.done"],
		"files": {
			"stops": "missions.json", "dialogues": [], "choices": "choices.json",
			"place": "place.json", "people": "people.json", "regard": "regard.json",
			"schedules": "schedules.json", "texts": {"en": "words/en.json", "vi": "words/vi.json"},
		},
	})
	_write_json(dir.path_join("place.json"), {
		"latitude": {"value": 48.0, "from": "stand-in"},
		"hour": 11.0,
		"start": {"at": [0.0, 0.0, 4.0], "yaw": 0.0},
		"floors": [{"min_x": -30.0, "max_x": 30.0, "min_z": -60.0, "max_z": 20.0, "y": 0.0, "color": "#6e7378"}],
		"blocks": {},
		"vehicles": [{"id": "ferry_car", "kind": "car", "at": [0.0, 0.0, 3.0], "yaw": 0.0, "cruise_step": 2.5, "cruise_min": 5.0}],
		"places": {
			"quay_start": {"at": [0.0, 0.0, 4.0], "yaw": 0.0},
			"car_bay": {"at": [0.0, 0.0, 3.0], "yaw": 0.0},
			"view_layby": {"at": [4.0, 0.0, -25.0], "yaw": 0.0},
		},
	})
	_write_json(dir.path_join("people.json"), {"library": "", "player": {"id": "player", "name": "p"}, "cast": {}})
	_write_json(dir.path_join("regard.json"), {})
	_write_json(dir.path_join("schedules.json"), {})
	_write_json(dir.path_join("choices.json"), {})
	_write_json(dir.path_join("missions.json"), {
		"stops": [{
			"id": "roadside_stop", "name": "m.name",
			"steps": [{
				"id": "layby", "kind": "stop_at", "text": "s.layby", "label": "s.layby",
				"vehicle": "ferry_car", "stop_at": "view_layby", "radius": 8.0,
				"fact": "stop.done", "done": ["fact stop.done", "pulled_over view_layby 8"],
			}],
		}],
		"lessons": [],
	})
	_write_json(dir.path_join("words/en.json"), {"game.title": "Quay", "game.sub": "S", "game.end": "E", "p": "P", "m.name": "Lay-by", "s.layby": "Pull over at the lay-by"})
	_write_json(dir.path_join("words/vi.json"), {"game.title": "Bến phà", "game.sub": "S", "game.end": "E", "p": "P", "m.name": "Điểm dừng", "s.layby": "Tấp lề tại điểm dừng"})

	var game := StoryGame.new()
	game.data_dir = dir
	game.saves = base.path_join("saves")
	game.auto_start = true
	root.add_child(game)
	await process_frame
	game.step_world(0.05)

	check(game.keys.clashes().is_empty(), "Story drive: zero key clashes with pull_over and cruise keys")
	check(Touch.faults_in(game.keys.rows).is_empty(), "Story drive: zero touch faults: %s" % [Touch.faults_in(game.keys.rows)])
	check(game.loc.t("key.pull_over.short") == "Pull in", "Story drive: EN pull_over word")
	game.loc.set_language("vi")
	check(game.loc.t("key.pull_over.short") == "Tấp lề" and game.loc.t("key.cruise_up.short") == "Nhanh",
		"Story drive: VI pull_over and cruise_up words")
	game.loc.set_language("en")

	var dm = game.mechanic("drive")
	check(dm != null and dm.board("ferry_car"), "Story drive: boarded ferry_car")
	# Cruise up key enables cruising condition.
	game._unhandled_input(_key(KEY_EQUAL, true))
	game._unhandled_input(_key(KEY_EQUAL, true))
	game.step_world(0.05)
	check(game.line.holds(["cruising"]), "Story drive: cruising condition true after cruise_up")

	# Move car near view_layby and press pull_over (KEY_G) -> completes stop_at step and satisfies pulled_over!
	dm._vehicles["ferry_car"].pose.origin = Vector3(4.0, 0.0, -24.0)
	dm._vehicles["ferry_car"].node.transform = dm._vehicles["ferry_car"].pose
	game._unhandled_input(_key(KEY_G, true))
	for _i in 6:
		game.step_world(0.05)
		await process_frame
	check(game.line.holds(["pulled_over", "pulled_over view_layby 8"]), "Story drive: pulled_over condition true at view_layby")
	check(game.line.has_fact("stop.done"), "Story drive: kind:stop_at mission step completed")

	# Save & load preserves pulled_over state.
	check(game.save_slot("1"), "Story drive: save succeeds while pulled over")
	game.start_new()
	check(not game.line.holds(["pulled_over"]), "New Game starts without a stop from the last trip")
	check(game.load_slot("1") and game.line.holds(["pulled_over"]), "Loading the stop restores it")
	dm.nudge_cruise(1)
	game.start_new()
	check(dm.board("ferry_car") and not game.line.holds(["cruising"]), "New Game never accelerates on boarding")
	game.free()
	await process_frame
