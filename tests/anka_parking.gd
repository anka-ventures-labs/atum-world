extends SceneTree
## Headless tests for streets/parking.gd + driver.gd pull-in/rejoin in two materially different networks:
## 1. Straight right-hand traffic road with a parked car occupying the first bay and live traffic behind:
##    respects parked car, smooth pull-off within curve lateral accel/jerk limits, traffic passes without contact,
##    signals & waits for gap before smooth rejoin, and accepts explicit stop data.
## 2. Winding left-hand traffic road on a 6% slope with water/cliff hazards:
##    derives left-side shoulder turnout avoiding water/steep ground, smooth pull-off on a bend,
##    immediate player takeover on manual input, and never stops in the lane when no shoulder exists with traffic behind.

const Network := preload("res://addons/anka_world/streets/network.gd")
const Traffic := preload("res://addons/anka_world/streets/traffic.gd")
const Driver := preload("res://addons/anka_world/streets/driver.gd")
const Parking := preload("res://addons/anka_world/streets/parking.gd")
const Contact := preload("res://addons/anka_world/vehicles/contact.gd")

const DT := 1.0 / 60.0

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good:
		return
	ok = false
	push_error("ANKA PARKING FAIL: " + what)


# Synthetic ground answering Underfoot.WHEELS + base() + floor_at() + kind() with optional slope, walls, water/steep zones.
class TestGround extends RefCounted:
	var slope_fn := Callable()
	var hazard_fn := Callable() # returns true when water/steep/blocked
	var wall_x := INF # hard wall for |x| > wall_x
	var water_level := -10.0

	func base(x: float, z: float) -> float:
		return float(slope_fn.call(x, z)) if slope_fn.is_valid() else 0.0

	func height_at(x: float, z: float) -> float:
		return base(x, z)

	func floor_at(x: float, z: float) -> float:
		if hazard_fn.is_valid() and bool(hazard_fn.call(x, z)):
			return NAN
		return base(x, z)

	func kind(x: float, z: float) -> int:
		if hazard_fn.is_valid() and bool(hazard_fn.call(x, z)):
			return 4 # WET
		return 1 # FLUSH

	func body_clear(pose: Transform3D, half: Vector2) -> bool:
		for cx in [-1.0, 0.0, 1.0]:
			for cz in [-1.0, 0.0, 1.0]:
				var p := pose * Vector3(cx * half.x, 0.0, cz * half.y)
				if absf(p.x) > wall_x:
					return false
				if hazard_fn.is_valid() and bool(hazard_fn.call(p.x, p.z)):
					return false
		return true


func _initialize() -> void:
	test_straight_right_hand_with_traffic_and_parked()
	test_on_route()
	test_winding_left_hand_slope_water_and_takeover()
	test_rescue_during_parking()
	test_shunt_during_pull_off()
	test_setting_off()
	test_quickest()
	if ok:
		print("ANKA PARKING OK, %d checks" % checks)
	quit(0 if ok else 1)


func _build_straight_network(side := "right") -> Network:
	var pts_n := []
	var pts_s := []
	var lane_x := 1.83 if side == "right" else -1.83
	for i in 41:
		var z := -float(i) * 10.0 # 0 to -400 m (northbound along -Z)
		pts_n.append_array([lane_x, 0.0, z])
		pts_s.append_array([-lane_x, 0.0, -400.0 + float(i) * 10.0])
	var net := Network.new()
	net.setup({
		"side": side,
		"lanes": [
			{"road": 0, "width": 3.66, "clear": 12.0, "speed": 18.0, "enter": true, "leave": true, "next": [], "points": pts_n},
			{"road": 0, "width": 3.66, "clear": 12.0, "speed": 18.0, "enter": true, "leave": true, "next": [], "points": pts_s},
		],
	})
	return net


func _build_winding_sloped_network(side := "left") -> Network:
	# Winding road along -Z with gentle S-curve in X and 6% climb in Y (grade = 0.06).
	var pts_n := []
	var pts_s := []
	var kerb := 1.0 if side == "right" else -1.0
	for i in 46:
		var s := float(i) * 10.0 # 0..450 m
		var cx := sin(s / 85.0) * 18.0
		var dx := (18.0 / 85.0) * cos(s / 85.0)
		var tang := Vector3(dx, 0.0, -1.0).normalized()
		var right := tang.cross(Vector3.UP).normalized()
		var y := s * 0.06
		var pn := Vector3(cx, y, -s) + right * (1.83 * kerb)
		pts_n.append_array([pn.x, pn.y, pn.z])
	for i in 46:
		var s := float(45 - i) * 10.0
		var cx := sin(s / 85.0) * 18.0
		var dx := (18.0 / 85.0) * cos(s / 85.0)
		var tang := Vector3(dx, 0.0, -1.0).normalized()
		var right := tang.cross(Vector3.UP).normalized()
		var y := s * 0.06
		var ps := Vector3(cx, y, -s) - right * (1.83 * kerb)
		pts_s.append_array([ps.x, ps.y, ps.z])
	var net := Network.new()
	net.setup({
		"side": side,
		"lanes": [
			{"road": 0, "width": 3.66, "clear": 12.0, "speed": 16.0, "enter": true, "leave": true, "next": [], "points": pts_n},
			{"road": 0, "width": 3.66, "clear": 12.0, "speed": 16.0, "enter": true, "leave": true, "next": [], "points": pts_s},
		],
	})
	return net


# A service is closest to a spur with no exit. A through driver can stop
# beside the same service without ever leaving the route.
func test_on_route() -> void:
	for side in ["right", "left"]:
		var x := 18.0 if side == "right" else -18.0
		var net := Network.new()
		var lane := {"width": 3.66, "clear": 12.0, "speed": 18.0, "enter": true, "leave": true}
		net.setup({"side": side, "lanes": [
			lane.merged({"road":0, "next":[1,2], "points":[0,0,0, 0,0,-100]}),
			lane.merged({"road":0, "next":[], "points":[0,0,-100, 0,0,-400]}),
			lane.merged({"road":1, "next":[], "points":[0,0,-100, x,0,-140, x,0,-300]}),
		]})
		var ground := TestGround.new()
		var traffic := Traffic.new()
		traffic.setup(net,7)
		traffic.ground = ground
		var driver := Driver.new()
		driver.setup(ground,traffic)
		driver.place(net.point(0,30.0),0.0)
		var at := Vector3(x,0,-210)
		var goal := net.point(1,260.0)
		var plan := driver.route_to(goal)
		check(driver.go(goal), side + ": reachable main road")
		var opts := {"from_lane":0, "from_s":30.0}
		var any := Parking.turnout(net,ground,traffic,driver.kind,driver._half,at,opts)
		check(any.get("lane",-1) == 2,side + ": unfiltered service on the spur")
		var none := driver.pull_in(at, {"on_route":{}})
		check(not none.ok and driver.parking_state() == "",side + ": no route cannot start a pull-in")
		if none.ok: driver.cancel_pull_in(goal)
		var near := driver.pull_in(at, {"on_route":driver.route_to(net.point(1,40.0)), "search_radius":25.0})
		check(not near.ok and driver.parking_state() == "", side + ": cannot rejoin beyond the goal")
		if near.ok: driver.cancel_pull_in(goal)
		var res := driver.pull_in(at, {"on_route":plan,"continue_to":goal})
		check(res.ok and res.stop.lane == 1 and res.stop.join_lane == 1,side + ": through car pulls in along its route")


func test_straight_right_hand_with_traffic_and_parked() -> void:
	var net := _build_straight_network("right")
	var ground := TestGround.new()
	var traffic := Traffic.new()
	traffic.setup(net, 7)
	traffic.ground = ground

	# Place a parked car right in the default shoulder spot at s = 180 m (x = 1.83 + 3.39 = 5.22, z = -180).
	var parked_pose := Parking.pose_at_offset(net, 0, 180.0, 3.39)
	var parked_half := Vector2(0.96, 2.38)
	traffic.stand([{"pose": parked_pose, "half": parked_half}])

	var driver := Driver.new()
	driver.setup(ground, traffic)
	driver.place(net.point(0, 40.0), 0.0)
	var onward_goal := net.point(0, 370.0)
	check(driver.go(onward_goal), "RH: starts autopilot on northbound lane")

	# Spawn a following traffic car 28 m behind the player on lane 0.
	var follower := traffic.add({}, 0, 12.0)
	check(not follower.is_empty(), "RH: spawned following traffic car behind player")

	# Request pull-in beside service point at z = -180 (where parked_pose already occupies the first spot).
	var service_pt := Vector3(9.0, 0.0, -180.0)
	var res := driver.pull_in(service_pt, {"continue_to": onward_goal})
	check(res.get("ok", false), "RH: pull_in found clear turnout despite parked car: %s" % [res])
	var stop: Dictionary = res.stop
	check(stop.clear_of_lane and stop.offset > 2.8, "RH: bay sits clear on right shoulder (offset=%.2f m)" % stop.offset)
	check(Contact.overlap(stop.bay, parked_pose, driver._half + Vector2(0.2, 0.5), parked_half).depth <= 0.0, "RH: turnout respects parked car in bay")

	var got_pulled_in := [false]
	var got_rejoined := [false]
	driver.pulled_in.connect(func(_s): got_pulled_in[0] = true)
	driver.rejoined.connect(func(): got_rejoined[0] = true)

	var saw_pull_blink := false
	var contacts := 0
	var follower_passed := false
	for _step in 1800:
		driver.step(DT, 0.0, 0.0, false, 0.0)
		traffic.step(DT, driver.seen())
		if driver.parking_state() == "pull_off" and driver.blink() == 1:
			saw_pull_blink = true
		for v in traffic.vehicles:
			if v.away or (driver.me and is_same(v, driver.me)):
				continue
			var vp := Traffic.flat(traffic.pose(v))
			if Contact.overlap(driver.pose, vp, driver._half, Traffic._half(v)).depth > 0.05:
				contacts += 1
		if got_pulled_in[0]:
			if not follower.away and follower.s > stop.bay_s + 15.0:
				follower_passed = true
				break

	check(got_pulled_in[0], "RH: car pulled off into bay and emitted pulled_in")
	check(saw_pull_blink, "RH: signalled right (+1) during pull-off")
	check(follower_passed, "RH: following traffic passed the parked car cleanly without blocking")
	check(contacts == 0, "RH: zero traffic collisions during pull-off and wait (contacts=%d)" % contacts)

	var stats := driver.last_lateral_stats()
	check(stats.max_lat_accel <= Network.LATERAL, "RH: pull-off lateral accel %.2f <= %.2f m/s^2" % [stats.max_lat_accel, Network.LATERAL])
	check(stats.max_lat_jerk <= 2.5, "RH: pull-off lateral jerk %.2f <= 2.5 m/s^3" % stats.max_lat_jerk)
	check(stats.pull_time >= 3.0 and stats.pull_time <= 12.0, "RH: pull-off duration %.2f s" % stats.pull_time)
	print("RH METRICS: a_lat=%.2f m/s^2, j_lat=%.2f m/s^3, pull=%.2f s" % [stats.max_lat_accel, stats.max_lat_jerk, stats.pull_time])

	# Place an approaching car 25 m behind the bay to verify wait_gap holds until it passes!
	var blocker := traffic.add({}, 0, stop.bay_s - 28.0)
	check(not blocker.is_empty(), "RH: spawned approaching car to test rejoin gap check")
	check(driver.rejoin(onward_goal), "RH: rejoin requested from parked bay")
	check(driver.parking_state() == "wait_gap" and driver.blink() == -1, "RH: signals left (-1) and waits for gap")

	var waited_for_blocker := false
	for _step in 1200:
		driver.step(DT, 0.0, 0.0, false, 0.0)
		traffic.step(DT, driver.seen())
		if driver.parking_state() == "wait_gap" and not blocker.away and blocker.s < stop.bay_s:
			waited_for_blocker = true
		for v in traffic.vehicles:
			if v.away or (driver.me and is_same(v, driver.me)):
				continue
			var vp := Traffic.flat(traffic.pose(v))
			if Contact.overlap(driver.pose, vp, driver._half, Traffic._half(v)).depth > 0.05:
				contacts += 1
		if got_rejoined[0]:
			break

	check(waited_for_blocker, "RH: held in wait_gap while approaching traffic occupied gap")
	check(got_rejoined[0] and driver.driving_itself() and driver.parking_state() == "", "RH: smoothly rejoined lane and resumed autopilot")
	check(contacts == 0, "RH: zero collisions during rejoin (contacts=%d)" % contacts)
	var jstats := driver.last_lateral_stats()
	check(jstats.max_lat_accel <= Network.LATERAL, "RH: rejoin lateral accel %.2f <= %.2f m/s^2" % [jstats.max_lat_accel, Network.LATERAL])
	check(jstats.max_lat_jerk <= 2.5, "RH: rejoin lateral jerk %.2f <= 2.5 m/s^3" % jstats.max_lat_jerk)

	# Explicit stop Dictionary passed directly to pull_in().
	var explicit_bay := Parking.pose_at_offset(net, 0, 310.0, 3.39)
	var exp_res := driver.pull_in({"lane": 0, "bay_s": 310.0, "bay": explicit_bay, "continue_to": onward_goal})
	check(exp_res.get("ok", false) and absf(exp_res.stop.bay_s - 310.0) < 0.1, "RH: explicit stop dictionary validated and accepted")


func test_winding_left_hand_slope_water_and_takeover() -> void:
	var net := _build_winding_sloped_network("left")
	var ground := TestGround.new()
	ground.slope_fn = func(_x: float, z: float) -> float: return -z * 0.06
	# Put water/cliff on the left shoulder between z = -140 and z = -185 (forcing turnout to shift to dry ground!).
	ground.hazard_fn = func(x: float, z: float) -> bool:
		var s := -z
		var cx := sin(s / 85.0) * 18.0
		return z <= -140.0 and z >= -185.0 and x < cx - 4.0

	var traffic := Traffic.new()
	traffic.setup(net, 11)
	traffic.ground = ground

	var driver := Driver.new()
	driver.setup(ground, traffic)
	var p0 := net.point(0, 35.0)
	var w0 := net.way(0, 35.0)
	driver.place(p0, atan2(-w0.x, -w0.z))
	var onward := net.point(0, 420.0)
	check(driver.go(onward), "LH: starts autopilot on winding sloped road")

	# Ask for a stop right at z = -165 (where the immediate left shoulder is water).
	var wet_pt := net.point(0, 165.0) + Vector3(-8.0, 0.0, 0.0)
	var res := driver.pull_in(wet_pt, {"continue_to": onward})
	check(res.get("ok", false), "LH: found dry shoulder turnout near wet zone")
	var stop: Dictionary = res.stop
	check(stop.kerb < 0.0 and stop.offset < -2.8, "LH: turnout is on LEFT shoulder (kerb=%.0f, offset=%.2f)" % [stop.kerb, stop.offset])
	check(not ground.hazard_fn.call(stop.bay.origin.x, stop.bay.origin.z), "LH: bay avoided water hazard zone")

	var got_pulled := [false]
	var saw_left_blink := false
	driver.pulled_in.connect(func(_s): got_pulled[0] = true)
	for _step in 2000:
		driver.step(DT, 0.0, 0.0, false, 0.0)
		traffic.step(DT, driver.seen())
		if driver.parking_state() == "pull_off" and driver.blink() == -1:
			saw_left_blink = true
		if got_pulled[0]:
			break
	check(got_pulled[0] and saw_left_blink, "LH: pulled smoothly into left-hand sloped bay with left blinker (-1)")
	var stats := driver.last_lateral_stats()
	check(stats.max_lat_accel <= Network.LATERAL, "LH: curved sloped pull-off lateral accel %.2f <= %.2f m/s^2" % [stats.max_lat_accel, Network.LATERAL])
	check(stats.max_lat_jerk <= 2.5, "LH: curved sloped pull-off lateral jerk %.2f <= 2.5 m/s^3" % stats.max_lat_jerk)
	print("LH METRICS: a_lat=%.2f m/s^2, j_lat=%.2f m/s^3, pull=%.2f s" % [stats.max_lat_accel, stats.max_lat_jerk, stats.pull_time])

	# Player manual takeover at any moment (during rejoin!) immediately hands back the wheel.
	check(driver.rejoin(onward), "LH: starts rejoin")
	for _step in 60:
		driver.step(DT, 0.0, 0.0, false, 0.0)
		traffic.step(DT, driver.seen())
	driver.step(DT, 0.0, 0.5, false, 0.0) # manual steering input
	check(not driver.driving_itself() and driver.parking_state() == "", "LH: manual steering immediately releases pull-in/rejoin")

	# No-shoulder + traffic behind: must refuse instead of stopping in the middle of the lane!
	var narrow_ground := TestGround.new()
	narrow_ground.slope_fn = ground.slope_fn
	narrow_ground.hazard_fn = func(x: float, z: float) -> bool:
		var s := -z
		var cx := sin(s / 85.0) * 18.0
		return x < cx - 3.9 # entire left shoulder off-lane is cliff/water!
	var traffic2 := Traffic.new()
	traffic2.setup(net, 13)
	traffic2.ground = narrow_ground
	var driver2 := Driver.new()
	driver2.setup(narrow_ground, traffic2)
	var p1 := net.point(0, 60.0)
	var w1 := net.way(0, 60.0)
	driver2.place(p1, atan2(-w1.x, -w1.z))
	driver2.go(onward)
	traffic2.add({}, 0, 140.0) # traffic behind the z=-200 stop
	var fail_res := driver2.pull_in(net.point(0, 200.0) + Vector3(-6.0, 0.0, 0.0), {"continue_to": onward})
	check(not fail_res.get("ok", false) and str(fail_res.get("reason", "")) == "no_shoulder", "LH: no clear shoulder with traffic behind passes by (reason=%s)" % str(fail_res.get("reason", "")))
	check(driver2.driving_itself() and driver2.parking_state() == "", "LH: driver stays moving on lane after passing by")


func test_shunt_during_pull_off() -> void:
	var net := _build_straight_network("right")
	var ground := TestGround.new()
	var traffic := Traffic.new()
	traffic.setup(net, 17)
	traffic.ground = ground
	var driver := Driver.new()
	driver.setup(ground, traffic)
	driver.hard = true
	driver.place(Vector3(1.83, 0.0, -40.0), 0.0)
	var onward := net.point(0, 380.0)
	check(driver.go(onward), "SHUNT: autopilot started")
	var stop := driver.pull_in(Vector3(6.0, 0.0, -180.0), {"continue_to": onward})
	check(stop.get("ok", false), "SHUNT: pull-in accepted")
	for i in 2400:
		driver.step(DT)
		traffic.step(DT, driver.seen())
		if driver.parking_state() != "pull_off" or absf(driver.velocity().x) < 0.1: continue
		var before := driver.velocity()
		var kick := Vector3(2., 0., -1.)
		driver.shunt(kick, 0.3)
		check(not driver.driving_itself() and driver.me.is_empty(), "SHUNT: parking still owns the car")
		check(driver.velocity().is_equal_approx(before + kick), "SHUNT: lost the velocity of the pull-off")
		return
	check(false, "SHUNT: never reached the moving turn")


func test_rescue_during_parking() -> void:
	var net := _build_straight_network("right")
	var ground := TestGround.new()
	var onward := net.point(0, 380.0)
	for target_state in ["pull_off", "parked", "wait_gap", "rejoin"]:
		var traffic := Traffic.new()
		traffic.setup(net, 17)
		traffic.ground = ground
		var driver := Driver.new()
		driver.setup(ground, traffic)
		driver.place(Vector3(1.83, 0.0, -40.0), 0.0)
		check(driver.go(onward), "RESCUE(%s): autopilot started" % target_state)
		var res := driver.pull_in(Vector3(6.0, 0.0, -180.0), {"continue_to": onward})
		check(res.get("ok", false), "RESCUE(%s): pull_in accepted" % target_state)
		var reached := false
		for _step in 2400:
			driver.step(DT, 0.0, 0.0, false, 0.0)
			traffic.step(DT, driver.seen())
			if target_state == "wait_gap" and driver.parking_state() == "parked":
				driver.rejoin(onward)
			elif target_state == "rejoin" and driver.parking_state() == "parked":
				driver.rejoin(onward)
			if driver.parking_state() == target_state:
				reached = true
				break
		check(reached, "RESCUE(%s): reached parking state" % target_state)
		driver.rescue()
		check(driver.parking_state() == "", "RESCUE(%s): parking state cleared after rescue" % target_state)
		check(driver.driving_itself(), "RESCUE(%s): autopilot resumes toward continuation goal" % target_state)
		check(driver.goal.distance_to(onward) < 1.0, "RESCUE(%s): continuation goal preserved" % target_state)
		check(absf(driver.pose.origin.x - 1.83) < 0.5, "RESCUE(%s): rescued back onto lane (x=%.2f)" % [target_state, driver.pose.origin.x])


# Lanes one behind the other along -Z: rows of where each begins and ends, how fast it is and what comes next.
func _lanes(rows: Array) -> Network:
	var net := Network.new()
	net.setup({"side": "right", "lanes": rows.map(func(r):
		var pts := []
		for i in 11: pts.append_array([0.0, 0.0, -lerpf(r[0], r[1], i / 10.0)])
		return {"road": 0, "width": 3.4, "clear": 6.0, "speed": r[2], "enter": true, "leave": true, "next": r[3], "points": pts})})
	return net


func _sets_off(from: float, to: float, closed_at := NAN, beside := 0.0) -> Dictionary:
	var net := _lanes([[0.0, 100.0, 14.0, []]])
	var traffic := Traffic.new()
	traffic.setup(net, 7)
	var driver := Driver.new()
	driver.setup(TestGround.new(), traffic)
	driver.place(net.point(0, from) + Vector3(beside, 0, 0), 0.0)
	var told := {"arrived": 0, "stuck": 0, "lost": 0, "joined": false, "far": 0.0}
	driver.arrived.connect(func(): told.arrived += 1)
	driver.stuck.connect(func(): told.stuck += 1)
	traffic.lost.connect(func(_v): told.lost += 1)
	told.goes = driver.go(net.point(0, to))
	if is_finite(closed_at): traffic.stand([{"pose": Transform3D(Basis(), net.point(0, closed_at)), "half": Vector2(0.96, 2.4)}])
	for i in 2400:
		driver.step(DT)
		traffic.step(DT, driver.seen())
		if driver.me and not driver.me.has("gone") and not driver.me.loose: told.joined = true
		told.far = maxf(told.far, absf(-driver.pose.origin.z - from))
		if told.arrived or told.stuck: break
	return told


func test_setting_off() -> void:
	var usual := _sets_off(10.0, 80.0)
	check(usual.arrived == 1 and usual.stuck == 0, "sets off and arrives: %s" % usual)
	# Somebody leaves a car across the lane after it was picked and before the first metre.
	var closed := _sets_off(10.0, 80.0, 50.0)
	check(not closed.joined and closed.arrived == 0, "a lane that has closed meanwhile is not taken: %s" % closed)
	for to in [10.0, 10.5, 9.4]:
		var there := _sets_off(10.0, to)
		check(there.goes and there.arrived == 1 and there.stuck == 0 and there.far < 1.0, "who stands where they want to go is there (%.1f): %s" % [to, there])
	var kerb := _sets_off(10.0, 12.0, NAN, 4.0)
	check(kerb.arrived == 1 and kerb.stuck == 0 and kerb.far < 14.0, "and whoever comes into the lane just past it stops there: %s" % kerb)


func test_quickest() -> void:
	# Cost and estimate of a long lane do not add up to the same number twice in 32 bits.
	var long := _lanes([[0.0, 100.0, 7.0, [1]], [100.0, 14436.0009765625, 7.0, []]])
	check(long.quickest(PackedInt32Array([0]), PackedFloat32Array([0.0]), 1) == PackedInt32Array([0, 1]), "a long lane is found")
	# Ends that do not quite meet: the straight line over the gap is quicker than any lane.
	var gap := _lanes([[-5.0, 0.0, 10.0, [1]], [0.049, 10.0, 10.0, [2]], [10.0, 20.0, 10.0, []]])
	check(gap.quickest(PackedInt32Array([0, 1]), PackedFloat32Array([0.0, 0.998]), 2) == PackedInt32Array([0, 1, 2]), "the estimate never promises too much: %s" % gap.quickest(PackedInt32Array([0, 1]), PackedFloat32Array([0.0, 0.998]), 2))
	var twice := _lanes([[0.0, 10.0, 10.0, [2]], [0.0, 10.0, 10.0, [2]], [10.0, 20.0, 10.0, []]])
	check(twice.quickest(PackedInt32Array([0, 0, 1]), PackedFloat32Array([0.0, 100.0, 1.1]), 2)[0] == 0, "a lane named twice counts as the nearer")
