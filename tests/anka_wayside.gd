extends SceneTree
## Headless proof for Part 4 (streets/wayside.gd: register of stops from data, apron & bay
## where there is none, and way in and out) across two unlike invented settings:
## 1. Mountain pass (left-hand road): fuel/charge/view/cafe register, ahead() with safe_range_m
##    and caller budget filter (no prices in module), explicit apron mesh + solid posts, and blocked-bay fallback.
## 2. Ferry quay highway (right-hand road): multi-stretch ahead() lookup, stop with NO authored apron
##    synthesizes a shoulder bay + apron pad cleanly, end-to-end Driver pull_in/rejoin, and carry_over(by).

const Network := preload("res://addons/anka_world/streets/network.gd")
const Traffic := preload("res://addons/anka_world/streets/traffic.gd")
const Driver := preload("res://addons/anka_world/streets/driver.gd")
const Wayside := preload("res://addons/anka_world/streets/wayside.gd")
const Ground := preload("res://tests/anka_parking.gd").TestGround

const DT := 1.0 / 60.0

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	ok = false
	push_error("ANKA WAYSIDE FAIL: " + what)


class BlockGround extends Ground:
	var blocks := {}
	func add_boxes(list: Array) -> void:
		for b in list:
			blocks[str(b.get("id", "box_%d" % blocks.size()))] = b
	func body_clear(pose: Transform3D, half: Vector2) -> bool:
		if not super.body_clear(pose, half):
			return false
		for b in blocks.values():
			var at: Vector3 = b.at
			var sz: Vector3 = b.size
			var dx := absf(pose.origin.x - at.x)
			var dz := absf(pose.origin.z - at.z)
			if dx < half.x + sz.x * 0.5 and dz < half.y + sz.z * 0.5:
				return false
		return true


static func _straight_net(side: String, length_m := 420.0) -> Network:
	var pts_n := []
	var pts_s := []
	var lx := 1.83 if side == "right" else -1.83
	for i in int(length_m / 10.0) + 1:
		var z := -float(i) * 10.0
		pts_n.append_array([lx, 0.0, z])
		pts_s.append_array([-lx, 0.0, -length_m + float(i) * 10.0])
	var net := Network.new()
	net.setup({
		"side": side,
		"lanes": [
			{"road": 0, "width": 3.66, "clear": 12.0, "speed": 18.0, "enter": true, "leave": true, "next": [], "points": pts_n},
			{"road": 0, "width": 3.66, "clear": 12.0, "speed": 18.0, "enter": true, "leave": true, "next": [], "points": pts_s},
		],
	})
	return net


func _initialize() -> void:
	_test_mountain_pass_left_hand()
	_test_ferry_quay_right_hand()
	if ok:
		print("ANKA WAYSIDE OK, %d checks" % checks)
	quit(0 if ok else 1)


# Setting 1: Left-hand mountain pass with fuel, charger, view and cafe stops, authored apron & blocked bay fallback.
func _test_mountain_pass_left_hand() -> void:
	var net := _straight_net("left", 460.0)
	var ground := BlockGround.new()
	var traffic := Traffic.new()
	traffic.setup(net, 31)
	traffic.ground = ground
	var driver := Driver.new()
	driver.setup(ground, traffic)
	driver.place(net.point(0, 20.0), 0.0)

	# Write JSON to temp file and load via wayside.open() (proving data-file loading).
	var tmp := OS.get_temp_dir().path_join("atum_wayside_%d.json" % Time.get_ticks_usec())
	var doc := {
		"services": [
			{"id": "pass_fuel", "name": "Pass Fuel", "stretch": "pass_1", "at": [-6.5, -110.0], "services": ["fuel", "restroom"], "radius": 24.0},
			{"id": "ridge_charge", "name": "Ridge Charge", "stretch": "pass_1", "at": [-6.5, -200.0], "services": ["charge", "cafe", "view"], "radius": 26.0, "bay": {"at": [-5.4, -200.0], "yaw": 0.0}},
			{"id": "summit_charge", "name": "Summit Charge", "stretch": "pass_1", "at": [-6.5, -360.0], "services": ["charge", "view"], "radius": 24.0},
		],
		"aprons": {
			"ridge_charge": {
				"paving": [[-4.0, -190.0, -9.5, -190.0, -9.5, -210.0, -4.0, -210.0]],
				"paint": [[-4.4, -197.0, -7.2, -197.0, -7.2, -197.12, -4.4, -197.12]],
				"posts": [[-8.2, -198.0], [-8.2, -202.0]],
				"out": [1.0, 0.0],
			},
		},
	}
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	f.store_string(JSON.stringify(doc))
	f.close()

	var wayside := Wayside.new()
	check(wayside.open(tmp), "LH pass: loaded wayside register from JSON file")
	DirAccess.remove_absolute(tmp)
	check(wayside.stops_in("pass_1").size() == 3, "LH pass: 3 stops registered in pass_1")
	check(wayside.has_apron("ridge_charge") and not wayside.has_apron("pass_fuel"), "LH pass: apron registry knows authored vs missing")

	# Ahead query with safe_range_m=240 prefers last reachable charger (ridge_charge at ~180m, not summit_charge at 340m).
	var pick := wayside.ahead("pass_1", Vector3(-1.83, 0.0, -20.0), Vector3(0.0, 0.0, -1.0), {
		"service": ["charge", "fuel"], "prefer_service": "charge", "safe_range_m": 240.0,
	})
	check(pick.get("ok", false) and str(pick.stop.id) == "ridge_charge",
		"LH pass: ahead() picks last reachable charger within safe_range_m (got %s)" % [pick.get("stop", {}).get("id", "")])

	# Game supplies its own price/budget filter (zero prices in wayside.gd).
	var expensive := {"ridge_charge": true}
	var affordable := wayside.ahead("pass_1", Vector3(-1.83, 0.0, -20.0), Vector3(0.0, 0.0, -1.0), {
		"service": ["charge", "fuel"], "filter": func(sv: Dictionary) -> bool: return not expensive.has(str(sv.id)),
	})
	check(affordable.get("ok", false) and str(affordable.stop.id) == "pass_fuel",
		"LH pass: caller filter skips unaffordable stop")

	# Build authored apron: creates paving, paint, 2 solid posts registered into ground.
	var holder := Node3D.new()
	root.add_child(holder)
	var ap_res := wayside.build_apron(holder, "ridge_charge", ground, {"standin_posts": true})
	check(ap_res.get("ok", false) and int(ap_res.paving_quads) == 1 and int(ap_res.paint_quads) == 1 and int(ap_res.posts_count) == 2,
		"LH pass: build_apron built paving, paint and 2 posts: %s" % [ap_res])
	check(not ground.body_clear(Transform3D(Basis.IDENTITY, Vector3(-8.2, 0.0, -198.0)), Vector2(0.4, 0.4)),
		"LH pass: apron fixture post blocks car/walker footprint")

	# Plan stop: uses explicit bay when clear, and falls back to derived shoulder bay when explicit bay is blocked!
	var p_clear := wayside.plan_stop(wayside.stop_by_id("ridge_charge"), net, ground, traffic, driver.kind, driver._half, {"from_lane": 0, "from_s": 20.0})
	check(p_clear.get("ok", false) and bool(p_clear.used_explicit_bay) and bool(p_clear.has_apron),
		"LH pass: plan_stop uses clear authored bay")
	check(p_clear.entry.origin.z > p_clear.bay.origin.z and p_clear.bay.origin.z > p_clear.exit.origin.z,
		"LH pass: entry -> bay -> exit ordered along travel direction (-Z)")
	check(p_clear.walk_target.is_finite() and p_clear.walk_target.x < p_clear.bay.origin.x,
		"LH pass: walk_target lies away from lane on left shoulder side")

	# Now park a car right inside the authored bay -> plan_stop MUST fall back to a clear derived shoulder bay!
	traffic.stand([{"pose": p_clear.bay, "half": Vector2(1.0, 2.5)}])
	var p_blocked := wayside.plan_stop(wayside.stop_by_id("ridge_charge"), net, ground, traffic, driver.kind, driver._half, {"from_lane": 0, "from_s": 20.0})
	check(p_blocked.get("ok", false) and not bool(p_blocked.used_explicit_bay),
		"LH pass: blocked authored bay falls back cleanly to clear derived bay")
	check(p_blocked.bay.origin.distance_to(p_clear.bay.origin) > 3.5,
		"LH pass: fallback bay sits clear of blocking car")

	wayside.remove_apron("ridge_charge", ground)
	check(ground.blocks.is_empty(), "LH pass: remove_apron clears registered post solids")
	holder.free()


# Setting 2: Right-hand ferry quay highway — multi-stretch ahead, synthesized apron where none exists, live Driver pull-in & carry_over.
func _test_ferry_quay_right_hand() -> void:
	var net := _straight_net("right", 440.0)
	var ground := BlockGround.new()
	var traffic := Traffic.new()
	traffic.setup(net, 37)
	traffic.ground = ground
	var driver := Driver.new()
	driver.setup(ground, traffic)
	driver.place(net.point(0, 30.0), 0.0)
	var onward := net.point(0, 410.0)
	check(driver.go(onward), "RH quay: autopilot started")

	var wayside := Wayside.new()
	wayside.open_data({
		"services": [
			{"id": "quay_view", "name": "Quay Overlook", "stretch": "quay_1", "at": [6.5, -185.0], "services": ["view", "cafe"], "radius": 26.0},
			{"id": "ferry_charge", "name": "Ferry Terminal Charge", "stretch": "quay_2", "at": [6.5, -90.0], "services": ["charge"], "radius": 24.0},
		],
	})

	# Multi-stretch ahead lookup sees charger in upcoming stretch quay_2 (offset 440 m ahead along -Z).
	var next_ch := wayside.ahead("quay_1", Vector3(1.83, 0.0, -30.0), Vector3(0.0, 0.0, -1.0), {
		"service": "charge",
		"extra_stretches": [{"id": "quay_2", "offset": Vector2(0.0, -440.0)}],
	})
	check(next_ch.get("ok", false) and str(next_ch.stop.id) == "ferry_charge" and str(next_ch.stretch) == "quay_2",
		"RH quay: multi-stretch ahead() finds charger in upcoming stretch")

	# Quay Overlook has NO authored apron -> plan_stop derives clear right-shoulder bay & synthesize_apron builds pad!
	var plan := wayside.plan_stop(wayside.stop_by_id("quay_view"), net, ground, traffic, driver.kind, driver._half, {
		"from_lane": 0, "from_s": 30.0, "continue_to": onward,
	})
	check(plan.get("ok", false) and not bool(plan.has_apron) and float(plan.pull_in.offset) > 2.8,
		"RH quay: derived clear right-shoulder bay where no apron exists")

	var synth := Wayside.synthesize_apron(plan, driver._half, {"posts": 1})
	var holder := Node3D.new()
	root.add_child(holder)
	var built := wayside.build_apron(holder, "quay_view", ground, {"spec": synth, "standin_posts": true})
	check(built.get("ok", false) and int(built.paving_quads) == 1 and int(built.paint_quads) == 2 and int(built.posts_count) == 1,
		"RH quay: synthesized apron built paving, stall lines and post")

	# Drive the car right into plan.pull_in, stop clear, then rejoin cleanly!
	var pull_res := driver.pull_in(plan.pull_in, {"continue_to": onward})
	check(pull_res.get("ok", false), "RH quay: Driver accepted wayside plan.pull_in")
	var arrived_bay := [false]
	var merged := [false]
	driver.pulled_in.connect(func(_s): arrived_bay[0] = true)
	driver.rejoined.connect(func(): merged[0] = true)
	for _i in 1800:
		driver.step(DT)
		traffic.step(DT, driver.seen())
		if arrived_bay[0]:
			break
	check(arrived_bay[0] and driver.is_pulled_over(), "RH quay: car pulled smoothly into wayside bay")
	check(driver.rejoin(onward), "RH quay: requested rejoin from wayside bay")
	for _i in 900:
		driver.step(DT)
		traffic.step(DT, driver.seen())
		if merged[0]:
			break
	check(merged[0] and driver.driving_itself(), "RH quay: car merged back onto highway cleanly")

	# Floating-origin carry_over shifts stops and built aprons together.
	var before_at: Array = wayside.stop_by_id("quay_view").at.duplicate()
	var before_node: Vector3 = built.node.position
	wayside.carry_over(Vector3(192.0, 0.0, -384.0))
	var after_at: Array = wayside.stop_by_id("quay_view").at
	check(absf(float(after_at[0]) - (float(before_at[0]) + 192.0)) < 0.01 and absf(float(after_at[1]) - (float(before_at[1]) - 384.0)) < 0.01,
		"RH quay: carry_over shifted stop coordinates")
	check(built.node.position.distance_to(before_node + Vector3(192.0, 0.0, -384.0)) < 0.01,
		"RH quay: carry_over shifted built apron node")
	holder.free()
