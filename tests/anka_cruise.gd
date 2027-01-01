extends SceneTree
## A car with a speed of its own on two invented roads: godot --headless --path . --script tests/anka_cruise.gd
## 1. A country road, on the right: a long straight, a bend, another straight, with somebody slow ahead and somebody standing farther on.
## 2. A street with lights, on the left, where the speed is set while it drives, then lowered, then taken back.

const Network := preload("res://addons/anka_world/streets/network.gd")
const Traffic := preload("res://addons/anka_world/streets/traffic.gd")
const Driver := preload("res://addons/anka_world/streets/driver.gd")
const Ground := preload("res://tests/anka_parking.gd").TestGround
const DT := 1.0 / 60.0

var failed := 0
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	failed += 1
	printerr("ANKA CRUISE FAIL: ", what)


func _initialize() -> void:
	country()
	surprise()
	lights()
	if failed == 0: print("ANKA CRUISE OK, %d checks" % checks)
	quit(mini(failed, 1))


func _driver(net: Network, lane: int, s: float) -> Driver:
	var traffic := Traffic.new()
	traffic.setup(net, 5)
	var driver := Driver.new()
	driver.setup(Ground.new(), traffic, {}, {"pull": 3.0})
	driver.place(net.point(lane, s), atan2(-net.way(lane, s).x, -net.way(lane, s).z))
	return driver


func _lane(points: PackedVector3Array, next: Array, speed: float, more := {}) -> Dictionary:
	var flat := []
	for p in points: flat.append_array([p.x, p.y, p.z])
	return {"width": 3.6, "clear": 9.0, "speed": speed, "enter": true, "leave": next.is_empty(), "next": next, "points": flat}.merged(more)


# Lanes of 400 m, the last ten of them a seam that is a turn to the traffic.
func _road(lanes: Array, points: PackedVector3Array, last := false) -> void:
	var n := lanes.size()
	if last:
		lanes.append(_lane(points, [], 20.0, {"road": n}))
		return
	var way := (points[-1] - points[-2]).normalized()
	var seam := points[-1] - way * 10.0
	lanes.append(_lane(points.slice(0, -1) + PackedVector3Array([seam]), [n + 1], 20.0, {"road": n}))
	lanes.append(_lane(PackedVector3Array([seam, points[-1]]), [n + 2], 20.0, {"junction": n, "turn": "straight", "from": n, "phase": -1, "cross": [], "rank": 1}))


const TIGHT := 90.0
func country() -> void:
	var lanes := []
	for i in 10: _road(lanes, PackedVector3Array([Vector3(0, 0, -400 * i), Vector3(0, 0, -400 * (i + 1))]))
	var turned := PackedVector3Array()
	for i in 31:
		var a := PI / 2 * i / 30.0
		turned.append(Vector3(TIGHT * (1.0 - cos(a)), 0, -4000.0 - TIGHT * sin(a)))
	turned.append(turned[-1] + Vector3(20, 0, 0))
	_road(lanes, turned)
	for i in 6: _road(lanes, PackedVector3Array([turned[-1] + Vector3(400 * i, 0, 0), turned[-1] + Vector3(400 * (i + 1), 0, 0)]), i == 5)
	var net := Network.new()
	net.setup({"side": "right", "lanes": lanes})
	check(net.pace(4, 100.0) == 20.0 and net.bends(4, 100.0) > 90.0, "a straight is as fast as one likes: %.1f" % net.bends(4, 100.0))
	var bend := sqrt(Network.LIVELY * TIGHT)
	check(absf(net.bends(20, 70.0) - bend) < 1.5, "the bend is for %.1f m/s, not %.1f" % [bend, net.bends(20, 70.0)])
	var times := {}
	for cruise in [0.0, 12.0, 60.0]:
		var driver := _driver(net, 0, 10.0)
		var traffic := driver.traffic
		driver.cruise = cruise
		var slow := traffic.add({}, 0, 90.0)
		var goal := net.point(32, 380.0)
		check(driver.go(goal), "there is a way")
		var t := 0.0
		var top := 0.0
		var hardest := 0.0
		var through := 0.0
		var over := -INF
		var nearest := INF
		var was := 0.0
		while driver.driving_itself() and t < 900.0:
			driver.step(DT)
			traffic.step(DT, driver.seen())
			t += DT
			if driver.me.is_empty(): break
			var v: float = driver.me.v
			top = maxf(top, v)
			if driver.me.lane == 20: through = maxf(through, v)
			if driver.me.lane == 20: over = maxf(over, v - net.bends(20, driver.me.s))
			if v > 2.0: hardest = maxf(hardest, (was - v) / DT)
			was = v
			if driver.me.lead.gap < nearest and driver.me.lane == driver.me.lead.get("who", {}).get("lane", -1): nearest = driver.me.lead.gap
		times[cruise] = t
		var said := "at %.0f: %.0f s, top %.1f, in the bend %.1f, brakes %.1f, nearest %.1f m" % [cruise, t, top, through, hardest, nearest]
		print(said)
		check(driver.pose.origin.distance_to(goal) < 8.0, "it gets there, " + said)
		check(top <= maxf(cruise, 20.0 if cruise == 0.0 else 0.0) + 0.5, "no faster than asked, " + said)
		if cruise == 60.0: check(top > 50.0, "it goes as fast as asked although somebody is ahead, " + said)
		check(over < 1.0, "it slows down for the bend, " + said)
		check(hardest < 4.5, "it brakes as one would, " + said)
		check(nearest > 1.0, "it keeps its distance, " + said)
		if cruise == 0.0: check(slow.v < 20.5 and not slow.has("hurry"), "nobody is hurried along by a car that goes by the signs")
	check(times[60.0] < times[0.0] * 0.55 and times[12.0] > times[0.0] * 1.4, "the speed asked for counts: %s" % times)
	# Somebody stands in the road far ahead.
	var late := _driver(net, 0, 10.0)
	late.cruise = 69.0
	var still := late.traffic.add({}, 14, 200.0, PackedInt32Array([14]))
	check(late.go(net.point(32, 380.0)), "there is a way")
	var gap := INF
	for i in 60 * 150:
		late.step(DT)
		late.traffic.step(DT, late.seen())
		still.v = 0.0
		still.s = 200.0
		if late.me.is_empty(): break
		if late.me.lane == 14: gap = minf(gap, 200.0 - late.me.s - 4.6)
	check(gap > 0.5 and gap < 30.0 and late.me.get("v", 9.0) < 0.5, "it comes to rest behind somebody who stands, %.1f m" % gap)


# A lane so long that it is fast long before the next one begins, and short ones after it that hide a hairpin.
func surprise() -> void:
	var lanes := []
	_road(lanes, PackedVector3Array([Vector3.ZERO, Vector3(0, 0, -3000)]))
	for i in 3: _road(lanes, PackedVector3Array([Vector3(0, 0, -3000 - 80 * i), Vector3(0, 0, -3080 - 80 * i)]))
	var turned := PackedVector3Array()
	for i in 21: turned.append(Vector3(15.0 * (1.0 - cos(PI * i / 20.0)), 0, -3240.0 - 15.0 * sin(PI * i / 20.0)))
	turned.append(turned[-1] + Vector3(0, 0, 20))
	_road(lanes, turned)
	_road(lanes, PackedVector3Array([turned[-1], turned[-1] + Vector3(0, 0, 400)]), true)
	# Somebody may cross at each seam, so that nobody looks past the next one without a reason.
	for i in [1, 3, 5]: lanes[i].cross = [9]
	var net := Network.new()
	net.setup({"side": "right", "lanes": lanes})
	var driver := _driver(net, 0, 10.0)
	driver.cruise = 69.0
	check(driver.go(net.point(10, 380.0)), "there is a way")
	var top := 0.0
	var through := 0.0
	var hardest := 0.0
	var was := 0.0
	var late := 0.0
	for i in 60 * 300:
		driver.step(DT)
		driver.traffic.step(DT, driver.seen())
		if driver.me.is_empty(): break
		var v: float = driver.me.v
		top = maxf(top, v)
		if driver.me.lane == 0 and driver.me.s < 2980.0: late = v
		if driver.me.lane == 8: through = maxf(through, v - net.bends(8, driver.me.s))
		if v > 2.0: hardest = maxf(hardest, (was - v) / DT)
		was = v
	print("hairpin: top %.1f, late %.1f, over the pace of its bend %.1f, brakes %.1f" % [top, late, through, hardest])
	check(late > 28.0, "it knows its way far enough ahead not to slow down for nothing: %.1f m/s, 260 m before the hairpin" % late)
	check(top > 60.0 and through < 1.5 and hardest < 4.5, "it sees a hairpin early behind short lanes: %.1f, %.1f, %.1f" % [top, through, hardest])


func lights() -> void:
	# One street across four others, 300 m apart.
	var lanes := []
	for i in 5:
		var z := -312.0 * i
		lanes.append(_lane(PackedVector3Array([Vector3(-1.8, 0, z), Vector3(-1.8, 0, z - 300.0)]), [lanes.size() + 1] if i < 4 else [], 12.0, {"road": i}))
		if i < 4: lanes.append(_lane(PackedVector3Array([Vector3(-1.8, 0, z - 300.0), Vector3(-1.8, 0, z - 312.0)]), [lanes.size() + 1], 12.0,
			{"junction": i, "turn": "straight", "from": lanes.size() - 1, "phase": i % 2, "cross": [], "rank": 1, "who": ["car"]}))
	var net := Network.new()
	net.setup({"side": "left", "lanes": lanes})
	var driver := _driver(net, 0, 10.0)
	var traffic := driver.traffic
	check(driver.go(net.point(8, 280.0)), "there is a way")
	var on := 0
	var top := 0.0
	var stops := 0
	var hardest := 0.0
	var was := 0.0
	var eased := 0.0
	var signs := 0.0
	var t := 0.0
	while driver.driving_itself() and t < 400.0:
		if t < 1.0 or driver.me.lane >= 6: driver.cruise = 0.0
		elif driver.me.lane >= 4: driver.cruise = 9.0
		else: driver.cruise = 40.0
		driver.step(DT)
		traffic.step(DT, driver.seen())
		t += DT
		if driver.me.is_empty(): break
		var v: float = driver.me.v
		if driver.me.lane != on:
			on = driver.me.lane
			if net.is_turn(on): check(traffic.light(on) != "red", "it does not go in on red at %.1f m/s" % v)
		if on < 4: top = maxf(top, v)
		if on == 5: eased = maxf(eased, v)
		if on == 8: signs = maxf(signs, v)
		stops += int(v < 0.1 and was >= 0.1)
		if v > 2.0: hardest = maxf(hardest, (was - v) / DT)
		was = v
	print("lights: %.0f s, top %.1f, %d stops, brakes %.1f, then %.1f, then %.1f" % [t, top, stops, hardest, eased, signs])
	check(top > 25.0, "it goes faster than the sign, %.1f" % top)
	check(eased < 10.0, "and slower when told, %.1f" % eased)
	check(signs > 10.0 and signs < 12.6, "and by the sign again, %.1f" % signs)
	check(hardest < 5.5, "it brakes as one would, %.1f" % hardest)
	check(driver.pose.origin.distance_to(net.point(8, 280.0)) < 8.0, "it gets there")
