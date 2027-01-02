extends SceneTree
## World-measured tests for vehicles/manoeuvre.gd and streets/driver.gd manoeuvres across two
## contrasting settings:
## 1. Compact 1.5 m city car (3.5 m long, 2.3 m wheelbase, 0.62 rad lock) in a 5 m narrow lane,
##    10 m road, perpendicular & parallel bays, right & left traffic, and a 12% sloped lot.
## 2. Large 8.0 m van (2.3 m wide, asymmetric axles [-2.2, +2.4] and ends [3.6, 4.4], 0.52 rad lock)
##    in a 7 m walled road (impossible -> clean give-up), a 7 m road with a bay/driveway mouth
##    (turnaround + bay entry/exit), and a 9.5 m narrow sloped left-hand road (multi-point turn).
## Also verifies traffic yielding (driver.gd + traffic.gd), dynamic wait/resume/replan, player
## takeover, rear-axle zero-scrub kinematics, Ackermann wheel angles, 30/60/120 Hz consistency,
## and planning/stepping cost.

const Manoeuvre := preload("res://addons/anka_world/vehicles/manoeuvre.gd")
const Contact := preload("res://addons/anka_world/vehicles/contact.gd")
const Network := preload("res://addons/anka_world/streets/network.gd")
const Traffic := preload("res://addons/anka_world/streets/traffic.gd")
const Driver := preload("res://addons/anka_world/streets/driver.gd")

const CITY_CAR := {
	"length": 3.5,
	"width": 1.5,
	"front_axle": -1.15,
	"rear_axle": 1.15,
	"max_steer": 0.62,
}
const BIG_VAN := {
	"width": 2.3,
	"ends": [3.6, 4.4],
	"front_axle": -2.2,
	"rear_axle": 2.4,
	"max_steer": 0.52,
}

var ok := true
var checks := 0
var skipped := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	ok = false
	push_error("ANKA MANOEUVRE FAIL: " + what)


## Checks all 4 corners (and mid-sides) of the physical vehicle body (including asymmetric overhangs)
## against a caller-defined free predicate `point_ok(x, z) -> bool` and list of obstacle OBBs.
static func body_inside(pose: Transform3D, s: Dictionary, point_ok: Callable, obstacles: Array = []) -> bool:
	var box_pose := Manoeuvre.footprint_pose(pose, s)
	var half: Vector2 = s.half
	for cx in [-1.0, 0.0, 1.0]:
		for cz in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var p := box_pose * Vector3(cx * half.x, 0.0, cz * half.y)
			if not point_ok.call(p.x, p.z):
				return false
	for obs in obstacles:
		if Contact.overlap(box_pose, obs.pose, half, obs.half).depth > 0.0:
			return false
	return true


## Steps a manoeuvre to completion while measuring actual world wheel kinematics, zero rear scrub,
## body clearance, and slope contact on every single frame.
func run_manoeuvre(m: Manoeuvre, point_ok: Callable, obstacles: Array, dt := 1.0 / 60.0,
		slope_fn := Callable(), step_hook := Callable(), max_steps := 3600) -> Dictionary:
	var s := m.vehicle
	var max_scrub := 0.0
	var max_wheel_err := 0.0
	var wall_hits := 0
	var ackermann_bad := 0
	var prev_rear: Vector3 = Manoeuvre.wheels(m.flat_pose, s, 0.0).rear_center
	var prev_yaw := atan2(m.flat_pose.basis.z.x, m.flat_pose.basis.z.z)
	var steps := 0
	var saw_reverse := false
	var saw_forward := false
	var max_steer_seen := 0.0

	for i in max_steps:
		if not m.active(): break
		if step_hook.is_valid(): step_hook.call(i, m)
		var out := m.step(dt)
		steps += 1
		if not body_inside(out.flat_pose, s, point_ok, obstacles):
			wall_hits += 1
		if out.speed > 0.05: saw_forward = true
		elif out.speed < -0.05: saw_reverse = true
		max_steer_seen = maxf(max_steer_seen, absf(out.wheel_angle))

		var w_flat := Manoeuvre.wheels(out.flat_pose, s, out.wheel_angle)
		var cur_yaw := atan2(out.flat_pose.basis.z.x, out.flat_pose.basis.z.z)
		var d_rear: Vector3 = w_flat.rear_center - prev_rear
		var mid_yaw := prev_yaw + angle_difference(prev_yaw, cur_yaw) * 0.5
		var mid_right := Vector3(cos(mid_yaw), 0.0, -sin(mid_yaw))
		max_scrub = maxf(max_scrub, absf(d_rear.dot(mid_right)))
		prev_rear = w_flat.rear_center
		prev_yaw = cur_yaw

		# Check Ackermann geometry: inner wheel turns tighter than outer wheel.
		if absf(out.wheel_angle) > 0.05:
			if out.wheel_angle > 0.0 and not (w_flat.left_angle > w_flat.right_angle and w_flat.right_angle > 0.0):
				ackermann_bad += 1
			elif out.wheel_angle < 0.0 and not (w_flat.right_angle < w_flat.left_angle and w_flat.left_angle < 0.0):
				ackermann_bad += 1

		# Check 4-wheel slope grounding on the 3D pose.
		if slope_fn.is_valid():
			var w3 := Manoeuvre.wheels(out.pose, s, out.wheel_angle)
			for key in ["fl", "fr", "rl", "rr"]:
				var wp: Vector3 = w3[key]
				var gy := float(slope_fn.call(wp.x, wp.z))
				max_wheel_err = maxf(max_wheel_err, absf(wp.y - gy))

	return {
		"state": m.state,
		"reason": m.reason,
		"moves": m.moves,
		"steps": steps,
		"wall_hits": wall_hits,
		"max_scrub": max_scrub,
		"max_wheel_err": max_wheel_err,
		"ackermann_bad": ackermann_bad,
		"saw_forward": saw_forward,
		"saw_reverse": saw_reverse,
		"max_steer_seen": max_steer_seen,
		"pose": m.pose,
		"flat_pose": m.flat_pose,
	}


func _initialize() -> void:
	test_city_car_wide_and_narrow_turnaround()
	test_city_car_perpendicular_and_parallel_bays_on_slope()
	test_big_van_7m_road_give_up_and_bay_mouth()
	test_big_van_narrow_sloped_left_hand_turnaround()
	test_dynamic_wait_replan_and_boxed_in()
	test_driver_and_traffic_yielding_and_takeover()
	test_driver_on_the_move_and_dead()
	test_frame_rates()
	benchmark_cost()
	check(skipped == 0, "Zero skipped test cases (skipped=%d)" % skipped)
	if ok:
		print("ANKA MANOEUVRE OK, %d checks, skipped=%d" % [checks, skipped])
	quit(0 if ok else 1)


func test_city_car_wide_and_narrow_turnaround() -> void:
	var s := Manoeuvre.spec(CITY_CAR)
	check(absf(s.wheelbase - 2.3) < 1e-5 and absf(s.width - 1.5) < 1e-5, "City car spec normalized")
	var single_w := Manoeuvre.single_turn_width(s)
	check(single_w > 7.5 and single_w < 10.0, "City car 1-move U-turn width %.2f m" % single_w)

	# 1A. Wide 10 m right-hand road -> 1-move U-turn!
	var wide_ok := func(x: float, _z: float) -> bool: return x >= -5.0 and x <= 5.0
	var m_wide := Manoeuvre.new(CITY_CAR)
	var start_r := Transform3D(Basis(Vector3.UP, 0.0), Vector3(3.2, 0.0, 0.0))
	m_wide.turn_round(start_r, {
		"side": "right",
		"lane_shift": 6.4,
		"reach": 0.6,
		"free": func(p: Transform3D) -> bool: return body_inside(p, s, wide_ok),
	})
	var r_wide := run_manoeuvre(m_wide, wide_ok, [])
	check(r_wide.state == Manoeuvre.State.DONE and r_wide.moves == 1, "City car 10m road: 1-move U-turn (state=%d moves=%d reason=%s)" % [r_wide.state, r_wide.moves, r_wide.reason])
	check(r_wide.wall_hits == 0 and r_wide.max_scrub < 0.0005 and r_wide.ackermann_bad == 0, "City car 10m U-turn: clean wheels (hits=%d scrub=%.6f ack=%d)" % [r_wide.wall_hits, r_wide.max_scrub, r_wide.ackermann_bad])
	check(absf(angle_difference(PI, atan2(r_wide.flat_pose.basis.z.x, r_wide.flat_pose.basis.z.z))) < 0.2, "City car 10m U-turn: faces opposite direction")

	# 1B. Narrow 5 m lane (too narrow for 1-move U-turn!) on BOTH right-hand and left-hand sides!
	var narrow_ok := func(x: float, _z: float) -> bool: return x >= -2.5 and x <= 2.5
	for side in ["right", "left"]:
		var kerb := 1.0 if side == "right" else -1.0
		var start_p := Transform3D(Basis(Vector3.UP, 0.0), Vector3(kerb * 1.25, 0.0, 0.0))
		var m := Manoeuvre.new(CITY_CAR)
		m.turn_round(start_p, {
			"side": side,
			"lane_shift": 2.5,
			"reach": 0.55,
			"free": func(p: Transform3D) -> bool: return body_inside(p, s, narrow_ok),
		})
		var r := run_manoeuvre(m, narrow_ok, [])
		check(r.state == Manoeuvre.State.DONE, "City car 5m lane (%s): turned round (state=%d reason=%s)" % [side, r.state, r.reason])
		check(r.moves >= 3 and r.saw_forward and r.saw_reverse, "City car 5m lane (%s): multi-point turn used %d moves" % [side, r.moves])
		check(r.wall_hits == 0, "City car 5m lane (%s): zero kerb/wall hits (hits=%d)" % [side, r.wall_hits])
		check(r.max_scrub < 0.0005, "City car 5m lane (%s): zero rear wheel lateral scrub (%.6f m)" % [side, r.max_scrub])
		check(r.ackermann_bad == 0 and r.max_steer_seen <= s.max_steer + 0.001, "City car 5m lane (%s): valid Ackermann & steering lock" % side)
		var end_yaw := atan2(r.flat_pose.basis.z.x, r.flat_pose.basis.z.z)
		check(absf(angle_difference(PI, end_yaw)) < 0.2, "City car 5m lane (%s): facing opposite way (yaw=%.2f)" % [side, end_yaw])
		check(absf(r.flat_pose.origin.x - (-kerb * 1.25)) <= 0.6, "City car 5m lane (%s): landed in return lane (x=%.2f)" % [side, r.flat_pose.origin.x])


func test_city_car_perpendicular_and_parallel_bays_on_slope() -> void:
	var s := Manoeuvre.spec(CITY_CAR)
	# 12% hill climbing along -Z and 4% cross-slope along +X.
	var slope_fn := func(x: float, z: float) -> float: return -z * 0.12 + x * 0.04

	# 2A. Perpendicular parking lot on a 12% slope: aisle x in [-3, 3], bay extends x in [3, 8], z in [-1.5, 1.5],
	# with neighbouring parked cars in adjacent stalls at z = -3.4 and z = +3.4!
	var lot_ok := func(x: float, z: float) -> bool:
		if x >= -3.0 and x <= 3.0 and z >= -18.0 and z <= 18.0: return true
		if x >= 3.0 and x <= 8.2 and z >= -1.55 and z <= 1.55: return true
		return false
	var neighbours := [
		{"pose": Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(5.6, 0.0, -3.2)), "half": Vector2(0.85, 1.9)},
		{"pose": Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(5.6, 0.0, 3.2)), "half": Vector2(0.85, 1.9)},
	]
	var bay_pose := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(5.6, 0.0, 0.0)) # nose pointing +X into bay
	var aisle_start := Transform3D(Basis(Vector3.UP, 0.0), Vector3(0.2, 0.0, 6.0))

	# Park INTO perpendicular bay (downhill/uphill slope)
	var m_in := Manoeuvre.new(CITY_CAR)
	m_in.park_in(aisle_start, bay_pose, {
		"free": func(p: Transform3D) -> bool: return body_inside(p, s, lot_ok, neighbours),
		"height_at": slope_fn,
	})
	var r_in := run_manoeuvre(m_in, lot_ok, neighbours, 1.0 / 60.0, slope_fn)
	check(r_in.state == Manoeuvre.State.DONE and r_in.wall_hits == 0, "City car perpendicular park-in on 12%% slope (state=%d hits=%d reason=%s)" % [r_in.state, r_in.wall_hits, r_in.reason])
	check(r_in.flat_pose.origin.distance_to(bay_pose.origin) < 0.40, "City car inside bay center (err=%.2f m)" % r_in.flat_pose.origin.distance_to(bay_pose.origin))
	check(r_in.max_wheel_err < 0.015, "City car 4 wheels planted on 12%% sloped lot (max_err=%.4f m)" % r_in.max_wheel_err)
	check(r_in.max_scrub < 0.0005, "City car park-in rear wheel scrub %.6f m" % r_in.max_scrub)
	check(absf(m_in.speed) < 0.01, "City car came to full stop in bay")

	# Leave perpendicular bay (backing out onto aisle facing -Z!)
	var aisle_exit := Transform3D(Basis(Vector3.UP, 0.0), Vector3(0.0, 0.0, -5.0))
	var m_out := Manoeuvre.new(CITY_CAR)
	m_out.leave_bay(r_in.flat_pose, aisle_exit, {
		"free": func(p: Transform3D) -> bool: return body_inside(p, s, lot_ok, neighbours),
		"height_at": slope_fn,
		"run_out": 3.0,
	})
	var r_out := run_manoeuvre(m_out, lot_ok, neighbours, 1.0 / 60.0, slope_fn)
	check(r_out.state == Manoeuvre.State.DONE and r_out.wall_hits == 0 and r_out.saw_reverse, "City car backed out of sloped bay cleanly (state=%d hits=%d moves=%d)" % [r_out.state, r_out.wall_hits, r_out.moves])
	check(r_out.max_wheel_err < 0.015, "City car leave-bay 4 wheels planted on slope (max_err=%.4f m)" % r_out.max_wheel_err)

	# 2B. Parallel roadside bay boxed by parked cars front and back!
	# Driving lane x in [-3.5, 2.5], parallel pocket x in [2.5, 4.7] for z in [-3.1, 3.1] (6.2 m pocket for 3.5 m car).
	var road_ok := func(x: float, z: float) -> bool:
		return x >= -3.5 and x <= 4.7 and z >= -22.0 and z <= 22.0
	var boxed := [
		{"pose": Transform3D(Basis(Vector3.UP, 0.0), Vector3(3.6, 0.0, -5.3)), "half": Vector2(0.85, 1.9)},
		{"pose": Transform3D(Basis(Vector3.UP, 0.0), Vector3(3.6, 0.0, 5.3)), "half": Vector2(0.85, 1.9)},
	]
	var para_bay := Transform3D(Basis(Vector3.UP, 0.0), Vector3(3.6, 0.0, 0.0))
	var para_start := Transform3D(Basis(Vector3.UP, 0.0), Vector3(0.8, 0.0, 2.0))
	var m_para := Manoeuvre.new(CITY_CAR)
	m_para.park_in(para_start, para_bay, {
		"free": func(p: Transform3D) -> bool: return body_inside(p, s, road_ok, boxed),
		"height_at": slope_fn,
	})
	var r_para := run_manoeuvre(m_para, road_ok, boxed, 1.0 / 60.0, slope_fn)
	check(r_para.state == Manoeuvre.State.DONE and r_para.wall_hits == 0, "City car parallel park-in between parked cars (state=%d hits=%d moves=%d reason=%s)" % [r_para.state, r_para.wall_hits, r_para.moves, r_para.reason])
	check(r_para.flat_pose.origin.distance_to(para_bay.origin) < 0.40, "City car landed inside parallel bay (err=%.2f m)" % r_para.flat_pose.origin.distance_to(para_bay.origin))


func test_big_van_7m_road_give_up_and_bay_mouth() -> void:
	var s := Manoeuvre.spec(BIG_VAN)
	check(absf(s.length - 8.0) < 1e-5 and absf(s.wheelbase - 4.6) < 1e-5 and absf(s.body_center_z - 0.4) < 1e-5,
		"Big van asymmetric spec: len=%.1f wb=%.1f center_z=%.2f" % [s.length, s.wheelbase, s.body_center_z])

	# 3A. 8 m van in a strict 7 m walled road (7.0 m < 8.0 m van length!): physically impossible -> MUST give up cleanly!
	var wall_7m := func(x: float, _z: float) -> bool: return x >= -3.5 and x <= 3.5
	var m_imp := Manoeuvre.new(BIG_VAN)
	var start_7m := Transform3D(Basis(Vector3.UP, 0.0), Vector3(1.8, 0.0, 0.0))
	m_imp.turn_round(start_7m, {
		"side": "right",
		"lane_shift": 3.6,
		"free": func(p: Transform3D) -> bool: return body_inside(p, s, wall_7m),
		"max_nodes": 800,
	})
	var r_imp := run_manoeuvre(m_imp, wall_7m, [], 1.0 / 60.0, Callable(), Callable(), 200)
	check(r_imp.state == Manoeuvre.State.FAILED and r_imp.reason == "no_room",
		"8m van in 7m walled road gives up cleanly (state=%d reason=%s)" % [r_imp.state, r_imp.reason])
	check(r_imp.wall_hits == 0 and absf(m_imp.speed) < 1e-4, "8m van in 7m road stayed clear and stopped")

	# 3B. 8 m van in a 7 m road WITH a 6.5 m deep side yard/bay mouth (x in [-3.5, 10.0] for z in [-6, 6]):
	# Can BOTH turn round using the mouth AND drive into & out of a loading bay off the 7 m road!
	var road_with_mouth := func(x: float, z: float) -> bool:
		if x >= -3.5 and x <= 3.5 and z >= -30.0 and z <= 30.0: return true
		if x >= 3.5 and x <= 10.5 and z >= -5.5 and z <= 5.5: return true
		return false
	var m_mouth := Manoeuvre.new(BIG_VAN)
	m_mouth.turn_round(Transform3D(Basis(Vector3.UP, 0.0), Vector3(1.7, 0.0, 2.0)), {
		"side": "right",
		"lane_shift": 3.4,
		"reach": 0.65,
		"free": func(p: Transform3D) -> bool: return body_inside(p, s, road_with_mouth),
		"max_nodes": 3600,
	})
	var r_mouth := run_manoeuvre(m_mouth, road_with_mouth, [])
	check(r_mouth.state == Manoeuvre.State.DONE and r_mouth.wall_hits == 0,
		"8m van turns round in 7m road using bay mouth (state=%d moves=%d hits=%d reason=%s)" % [r_mouth.state, r_mouth.moves, r_mouth.wall_hits, r_mouth.reason])
	check(r_mouth.moves >= 2 and r_mouth.saw_reverse, "8m van bay-mouth turnaround used %d moves" % r_mouth.moves)
	check(r_mouth.max_scrub < 0.0005, "8m van asymmetric rear-axle scrub %.6f m" % r_mouth.max_scrub)

	# 3C. 8 m van parking INTO and LEAVING a loading bay off a 7 m aisle (angled 45 deg loading bay).
	var bay_45 := Transform3D(Basis(Vector3.UP, -PI * 0.25), Vector3(6.0, 0.0, -3.5))
	var depot_ok := func(x: float, z: float) -> bool:
		if x >= -3.5 and x <= 3.5 and z >= -30.0 and z <= 30.0: return true
		# Angled bay pocket around bay_45
		var loc := bay_45.affine_inverse() * Vector3(x, 0.0, z)
		if absf(loc.x) <= 2.3 and loc.z >= -5.2 and loc.z <= 8.5: return true
		return false
	var m_van_in := Manoeuvre.new(BIG_VAN)
	m_van_in.park_in(Transform3D(Basis(Vector3.UP, 0.0), Vector3(0.5, 0.0, 10.0)), bay_45, {
		"reach": 0.35,
		"along_reach": 0.45,
		"yaw_reach": 0.12,
		"free": func(p: Transform3D) -> bool: return body_inside(p, s, depot_ok),
	})
	var r_van_in := run_manoeuvre(m_van_in, depot_ok, [])
	check(r_van_in.state == Manoeuvre.State.DONE and r_van_in.wall_hits == 0,
		"8m van parks into angled bay off 7m aisle (state=%d hits=%d moves=%d reason=%s)" % [r_van_in.state, r_van_in.wall_hits, r_van_in.moves, r_van_in.reason])
	var m_van_out := Manoeuvre.new(BIG_VAN)
	m_van_out.leave_bay(r_van_in.flat_pose, Transform3D(Basis(Vector3.UP, 0.0), Vector3(0.0, 0.0, -14.0)), {
		"reach": 0.75,
		"free": func(p: Transform3D) -> bool: return body_inside(p, s, depot_ok),
		"run_out": 4.0,
	})
	var r_van_out := run_manoeuvre(m_van_out, depot_ok, [])
	check(r_van_out.state == Manoeuvre.State.DONE and r_van_out.wall_hits == 0,
		"8m van leaves angled bay onto 7m aisle (state=%d hits=%d moves=%d reason=%s)" % [r_van_out.state, r_van_out.wall_hits, r_van_out.moves, r_van_out.reason])


func test_big_van_narrow_sloped_left_hand_turnaround() -> void:
	var s := Manoeuvre.spec(BIG_VAN)
	# 9.5 m road is wider than the van's 8.0 m length, yet far tighter than its ~18 m 1-move U-turn width!
	var road_95 := func(x: float, _z: float) -> bool: return x >= -4.75 and x <= 4.75
	var slope_10 := func(_x: float, z: float) -> float: return z * 0.10 # 10% downhill along -Z
	var m := Manoeuvre.new(BIG_VAN)
	# Left-hand traffic: starts on left side (x = -2.4), turns into right side (x = +2.4) facing +Z!
	var start_lh := Transform3D(Basis(Vector3.UP, 0.0), Vector3(-2.4, 0.0, 0.0))
	m.turn_round(start_lh, {
		"side": "left",
		"lane_shift": 4.8,
		"reach": 0.65,
		"free": func(p: Transform3D) -> bool: return body_inside(p, s, road_95),
		"height_at": slope_10,
		"max_nodes": 4000,
	})
	var r := run_manoeuvre(m, road_95, [], 1.0 / 60.0, slope_10)
	check(r.state == Manoeuvre.State.DONE and r.wall_hits == 0,
		"8m van 9.5m sloped left-hand turnaround (state=%d moves=%d hits=%d reason=%s)" % [r.state, r.moves, r.wall_hits, r.reason])
	check(r.moves >= 5, "8m van in 9.5m road needed >= 5 moves (got %d)" % r.moves)
	check(r.max_scrub < 0.0005 and r.max_wheel_err < 0.02,
		"8m van sloped turnaround: scrub=%.6f m, wheel_y_err=%.4f m" % [r.max_scrub, r.max_wheel_err])
	var end_yaw := atan2(r.flat_pose.basis.z.x, r.flat_pose.basis.z.z)
	check(absf(angle_difference(PI, end_yaw)) < 0.2, "8m van ended facing opposite way (yaw=%.2f)" % end_yaw)


func test_dynamic_wait_replan_and_boxed_in() -> void:
	var s := Manoeuvre.spec(CITY_CAR)
	var road_ok := func(x: float, _z: float) -> bool: return x >= -5.0 and x <= 5.0
	# 4A. Temporary dynamic blocker steps in front of turning car for 1.0 s, then leaves -> car waits & finishes!
	var blocker_active := [false]
	var saw_waiting := [false]
	var m := Manoeuvre.new(CITY_CAR)
	m.turn_round(Transform3D(Basis(Vector3.UP, 0.0), Vector3(3.0, 0.0, 0.0)), {
		"side": "right",
		"lane_shift": 6.0,
		"free": func(p: Transform3D) -> bool: return body_inside(p, s, road_ok),
		"blocked": func(_p: Transform3D) -> bool: return blocker_active[0],
		"wait_limit": 2.0,
	})
	var r := run_manoeuvre(m, road_ok, [], 1.0 / 60.0, Callable(), func(i: int, mm: Manoeuvre) -> void:
		blocker_active[0] = (i >= 45 and i < 105) # 1 second pause
		if mm.state == Manoeuvre.State.WAITING:
			saw_waiting[0] = true)
	check(saw_waiting[0] and r.state == Manoeuvre.State.DONE and r.wall_hits == 0,
		"Temporary blocker: waited and resumed cleanly (waited=%s state=%d)" % [saw_waiting[0], r.state])

	# 4B. Permanent blocker completely surrounds the car -> waits, replans, then gives up cleanly without looping forever!
	var m_box := Manoeuvre.new(CITY_CAR)
	m_box.turn_round(Transform3D(Basis(Vector3.UP, 0.0), Vector3(0.0, 0.0, 0.0)), {
		"side": "right",
		"free": func(p: Transform3D) -> bool: return body_inside(p, s, road_ok),
		"blocked": func(p: Transform3D) -> bool: return p.origin.distance_to(Vector3.ZERO) > 0.05,
		"wait_limit": 0.4,
		"max_replans": 1,
		"max_nodes": 400,
	})
	var r_box := run_manoeuvre(m_box, road_ok, [], 1.0 / 60.0, Callable(), Callable(), 300)
	check(r_box.state == Manoeuvre.State.FAILED and r_box.reason in ["blocked", "no_room"],
		"Boxed-in car gives up cleanly (state=%d reason=%s)" % [r_box.state, r_box.reason])


class SimpleRoadGround extends RefCounted:
	var half_width := 5.5
	func base(_x: float, _z: float) -> float: return 0.0
	func body_clear(pose: Transform3D, half: Vector2) -> bool:
		for cx in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				var p := pose * Vector3(cx * half.x, 0.0, cz * half.y)
				if absf(p.x) > half_width: return false
		return true


func test_driver_and_traffic_yielding_and_takeover() -> void:
	for side in ["right", "left"]:
		var kerb := 1.0 if side == "right" else -1.0
		var pts_n := []
		var pts_s := []
		for i in 21:
			var z := -float(i) * 10.0
			pts_n.append_array([kerb * 1.8, 0.0, z])
			pts_s.append_array([-kerb * 1.8, 0.0, -200.0 + float(i) * 10.0])
		var net := Network.new()
		net.setup({
			"side": side,
			"lanes": [
				{"road": 0, "width": 3.6, "clear": 11.0, "speed": 14.0, "enter": true, "leave": true, "next": [], "points": pts_n},
				{"road": 0, "width": 3.6, "clear": 11.0, "speed": 14.0, "enter": true, "leave": true, "next": [], "points": pts_s},
			],
		})
		var ground := SimpleRoadGround.new()
		ground.half_width = 5.2
		var traffic := Traffic.new()
		traffic.setup(net, 9)
		traffic.ground = ground
		var driver := Driver.new()
		driver.setup(ground, traffic, {}, {"length": 4.2, "width": 1.8, "axles": 2.6})
		driver.place(Vector3(kerb * 1.8, 0.0, -100.0), 0.0)
		# Place an oncoming traffic car on the opposite lane approaching z = -100!
		var oncoming := traffic.add({}, 1, 70.0) # at z = -130, heading +Z toward -100!
		check(not oncoming.is_empty(), "%s: spawned oncoming traffic car" % side)

		var done_res := [false, ""]
		driver.manoeuvre_finished.connect(func(ok_f: bool, why: String) -> void:
			done_res[0] = ok_f
			done_res[1] = why)
		check(driver.turn_round({"lane_shift": 3.6, "reach": 0.65}), "%s: driver started turn_round" % side)

		var contacts := 0
		var oncoming_yielded := false
		for _i in 2400:
			driver.step(1.0 / 60.0)
			traffic.step(1.0 / 60.0, driver.seen())
			if driver.manoeuvring() and not oncoming.away and oncoming.v < 2.0:
				oncoming_yielded = true
			if not oncoming.away:
				var vp := Traffic.flat(traffic.pose(oncoming))
				if Contact.overlap(driver.pose, vp, driver._half, Traffic._half(oncoming)).depth > 0.05:
					contacts += 1
			if not driver.manoeuvring():
				break
		check(done_res[0] and done_res[1] == "arrived", "%s: driver completed turnaround with traffic (res=%s)" % [side, done_res])
		check(contacts == 0, "%s: zero collisions while turning with oncoming traffic (contacts=%d)" % [side, contacts])
		check(oncoming_yielded, "%s: oncoming traffic yielded to turning player car" % side)

		# Player manual takeover immediately cancels an active manoeuvre!
		check(driver.turn_round({"lane_shift": 3.6}), "%s: started second turnaround for takeover test" % side)
		driver.step(1.0 / 60.0)
		driver.step(1.0 / 60.0, 0.5, 0.0, false) # manual throttle input
		check(not driver.manoeuvring() and not driver.driving_itself(), "%s: manual input immediately took control" % side)


# Asked for at speed, a car brakes as a car does and then turns. One that is dead does nothing.
func test_driver_on_the_move_and_dead() -> void:
	var ground := SimpleRoadGround.new()
	ground.half_width = 5.2
	var net := Network.new()
	net.setup({"side": "right", "lanes": [{"road": 0, "width": 3.6, "clear": 11.0, "speed": 14.0, "enter": true, "leave": true, "next": [], "points": [1.8, 0.0, 200.0, 1.8, 0.0, -200.0]}]})
	var traffic := Traffic.new()
	traffic.setup(net, 9)
	traffic.ground = ground
	var valet := Driver.new()
	valet.setup(ground, traffic, {}, {"length": 4.2, "width": 1.8, "axles": 2.6})
	valet.place(Vector3(1.8, 0, 0), 0.0)
	var next := Vector3(1.8, 0, -50)
	var park_again := func(ok_f: bool, _why: String) -> void:
		if ok_f: valet.place(next, 0.0)
	valet.manoeuvre_finished.connect(park_again)
	valet.turn_round({"lane_shift": 3.6, "reach": 0.65})
	for _i in 2400:
		valet.step(1.0 / 60.0)
		if not valet.manoeuvring(): break
	check(valet.pose.origin == next, "A finished turn cannot overwrite a placement made by its listener")
	check(valet.park_in_bay(valet.pose), "A bay already reached can hand control back inside the signal")
	valet.manoeuvre_finished.disconnect(park_again)
	for hz: float in [20.0, 60.0]:
		for way: float in [15.0, -3.0]:
			var driver := Driver.new()
			driver.setup(ground, traffic, {}, {"length": 4.2, "width": 1.8, "axles": 2.6})
			driver.place(Vector3(1.8, 0.0, 0.0), 0.0)
			driver.drive.speed = way
			var done := [0, false, ""]
			driver.manoeuvre_finished.connect(func(ok_f: bool, why: String) -> void:
				done[0] += 1
				done[1] = ok_f
				done[2] = why)
			check(driver.turn_round({"lane_shift": 3.6, "reach": 0.65}), "%.0f m/s: turn was refused" % way)
			check(driver.manoeuvring() and driver.driving_itself(), "%.0f m/s: says it does nothing" % way)
			var hardest := 0.0
			for _i in int(40 * hz):
				var was: float = driver.drive.speed
				driver.step(1.0 / hz)
				hardest = maxf(hardest, absf(driver.drive.speed - was) * hz)
				if done[0] > 0: break
			check(done[0] == 1 and done[1], "%.0f m/s at %.0f Hz: turned round after braking (%s)" % [way, hz, done])
			check(hardest < 13.0, "%.0f m/s at %.0f Hz: speed changed by %.0f m/s2" % [way, hz, hardest])
			check(driver.pose.basis.z.z < -0.9, "%.0f m/s at %.0f Hz: faces the other way" % [way, hz])
			# A hand on the wheel while it still brakes: nothing is left of it.
			driver.place(Vector3(1.8, 0.0, 0.0), 0.0)
			driver.drive.speed = 15.0
			done[0] = 0
			driver.turn_round({"lane_shift": 3.6, "reach": 0.65})
			driver.step(1.0 / hz)
			driver.step(1.0 / hz, 1.0)
			check(not driver.manoeuvring() and done[0] == 1 and done[2] == "cancelled", "%.0f Hz: taken over while braking (%s)" % [hz, done])
			for _i in int(4 * hz): driver.step(1.0 / hz)
			check(not driver.manoeuvring() and done[0] == 1, "%.0f Hz: began to turn after all" % hz)
	var broken := Driver.new()
	broken.setup(ground, traffic, {}, {"length": 4.2, "width": 1.8, "axles": 2.6})
	broken.place(Vector3(1.8, 0.0, 0.0), 0.0)
	broken.turn_round({"lane_shift": 3.6, "reach": 0.65})
	for _i in 60: broken.step(1.0 / 60.0)
	broken.worn = {"dead": true, "power": 0.0, "pull": 0.0, "drag": 2.0}
	for _i in 120: broken.step(1.0 / 60.0)
	check(not broken.manoeuvring() and absf(broken.drive.speed) < 0.1, "a dead car goes on turning round at %.1f m/s" % broken.drive.speed)


func test_frame_rates() -> void:
	var s := Manoeuvre.spec(CITY_CAR)
	var narrow_ok := func(x: float, _z: float) -> bool: return x >= -2.5 and x <= 2.5
	var end_xs := []
	for hz in [30.0, 60.0, 120.0]:
		var m := Manoeuvre.new(CITY_CAR)
		m.turn_round(Transform3D(Basis(Vector3.UP, 0.0), Vector3(1.25, 0.0, 0.0)), {
			"side": "right",
			"lane_shift": 2.5,
			"reach": 0.55,
			"free": func(p: Transform3D) -> bool: return body_inside(p, s, narrow_ok),
		})
		var r := run_manoeuvre(m, narrow_ok, [], 1.0 / hz, Callable(), Callable(), int(hz * 60.0))
		check(r.state == Manoeuvre.State.DONE and r.wall_hits == 0, "%.0f Hz turnaround succeeded cleanly" % hz)
		end_xs.append(r.flat_pose.origin.x)
	check(absf(end_xs[0] - end_xs[1]) < 0.08 and absf(end_xs[1] - end_xs[2]) < 0.08,
		"30/60/120 Hz end positions agree (xs=%s)" % [end_xs])


func benchmark_cost() -> void:
	var s_city := Manoeuvre.spec(CITY_CAR)
	var narrow_ok := func(x: float, _z: float) -> bool: return x >= -2.5 and x <= 2.5
	var plan_times := PackedFloat64Array()
	var step_times := PackedFloat64Array()
	for _r in 15:
		var m := Manoeuvre.new(CITY_CAR)
		var t0 := Time.get_ticks_usec()
		m.turn_round(Transform3D(Basis(Vector3.UP, 0.0), Vector3(1.25, 0.0, 0.0)), {
			"side": "right",
			"lane_shift": 2.5,
			"reach": 0.55,
			"free": func(p: Transform3D) -> bool: return body_inside(p, s_city, narrow_ok),
		})
		while m.state == Manoeuvre.State.PLANNING:
			m.think(200)
		plan_times.append((Time.get_ticks_usec() - t0) / 1000.0)
		var ts := Time.get_ticks_usec()
		var n := 0
		while m.active() and n < 1200:
			m.step(1.0 / 60.0)
			n += 1
		step_times.append(float(Time.get_ticks_usec() - ts) / maxf(1.0, float(n)))
	plan_times.sort()
	step_times.sort()
	print("MANOEUVRE COST (5m city car turnaround): plan median=%.2f ms (%.2f-%.2f ms), step median=%.1f us (%.1f-%.1f us)" % [
		plan_times[plan_times.size() / 2], plan_times[0], plan_times[-1],
		step_times[step_times.size() / 2], step_times[0], step_times[-1]])
