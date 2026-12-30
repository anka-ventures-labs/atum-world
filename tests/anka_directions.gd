extends SceneTree
## No pictures or map downloads. A four-way crossing and a fork after a bend.
const Driver := preload("../addons/anka_world/streets/driver.gd")
const Traffic := preload("../addons/anka_world/streets/traffic.gd")
const Network := preload("../addons/anka_world/streets/network.gd")
const Directions := preload("../addons/anka_world/streets/directions.gd")

var ok := true


func check(good: bool, why: String) -> void:
	if good: return
	push_error("DIRECTIONS: " + why)
	ok = false


func lane(points: Array, next: Array, name := "", turn := "") -> Dictionary:
	var row := {"next": next, "name": name, "width": 3.4, "clear": 6.0, "speed": 11.0, "leave": next.is_empty(), "points": []}
	for pair in points: row.points.append_array([pair[0], 0, pair[1]])
	if turn != "": row.merge({"junction": 0, "turn": turn, "cross": [], "rank": 1.0, "phase": -1})
	return row


func car(lanes: Array) -> Driver:
	var net := Network.new()
	for i in lanes.size(): lanes[i].id = i
	net.setup({"side": "right", "lanes": lanes})
	var traffic := Traffic.new()
	traffic.setup(net)
	var driver := Driver.new()
	driver.setup(null, traffic)
	return driver


func _initialize() -> void:
	var driver := car([
		lane([[0,100],[0,0]], [1,3,5], "Oak"),
		lane([[0,0],[0,-20]], [2], "", "straight"),
		lane([[0,-20],[0,-110]], [], "Pine"),
		lane([[0,0],[10,-10]], [4], "", "right"),
		lane([[10,-10],[100,-10]], [], "West"),
		lane([[0,0],[-10,-10]], [6], "", "left"),
		lane([[-10,-10],[-100,-10]], []),
	])
	# The same outgoing lane can follow a contested or a free turn. A new
	# driver has no reservations covering the previous vehicle's tail.
	var straight: Dictionary = driver.traffic.net.lanes[1]
	for phase in [-1, 0]:
		straight.phase = phase
		driver.place(Vector3(0., 0., -21.),0.)
		driver.drive.speed = 7.
		check(driver.go(Vector3(0.,0.,-92.)), "through road disconnected")
		check(driver.me.loose.is_empty() == (phase < 0), "rear still in the intersection, phase %d" % phase)
		driver.release()
	straight.phase = -1
	var sign := Directions.new()
	var goal := Vector3(60, 0, -10)
	driver.place(Vector3(0, 0, 40), 0.0)
	var cue := sign.follow(driver, goal, 0.0)
	check(cue.side == "right" and cue.street == "West" and is_equal_approx(cue.distance, 40.0), "right before a named street")
	check(absf(cue.left - (40.0 + sqrt(200.0) + 50.0)) < .01, "include the turn and only part of each end lane")
	check(driver.me.is_empty() and driver.traffic.vehicles.is_empty(), "planning never engages the driver")
	driver.place(Vector3(10, 0, -10), -PI/2)
	cue = sign.follow(driver, goal, .1)
	check(cue.side == "" and absf(cue.left - 50.0) < .01, "turn finished")
	driver.place(Vector3(0, 0, 40), 0)
	cue = sign.follow(driver, Vector3(-60,0,-10), 0)
	check(cue.side == "left" and cue.street == "", "a new goal immediately, unnamed street")
	cue = sign.follow(driver, Vector3(0,0,-90), 0)
	check(cue.side == "" and is_equal_approx(cue.left, 130.0), "no turn going through a junction, even with a name change")
	driver.place(Vector3(50,0,-10), -PI/2)
	sign.follow(driver, Vector3(0,0,-90), .9)
	check(not sign.path.is_empty(), "no new search within one second")
	check(sign.follow(driver, Vector3(0,0,-90), .11).is_empty(), "no route from an isolated lane")
	check(sign.follow(driver, Vector3.INF, 1).is_empty() and sign.path.is_empty(), "clear destination")

	driver = car([
		lane([[-60,50],[-60,0],[0,0]], [1,3], "Old"),
		lane([[0,0],[10,-3]], [2], "", "straight"),
		lane([[10,-3],[100,-30]], [], "Hill"),
		lane([[0,0],[10,3]], [4], "", "straight"),
		lane([[10,3],[100,30]], [], "Vale"),
	])
	driver.place(Vector3(-60,0,40), 0)
	goal = Vector3(80,0,-24)
	cue = sign.follow(driver, goal, 0)
	check(cue.side == "left" and cue.distance == 100 and cue.street == "Hill", "bend ignored, shallow left fork")
	goal = Vector3(80,0,24)
	cue = sign.follow(driver, goal, 0)
	check(cue.side == "right" and cue.distance == 100 and cue.street == "Vale", "shallow right fork")
	check(driver.go(goal), "driver accepts the same goal")
	check(driver.me.loose.lane == sign.path[0] and driver.me.to == sign.path[-1], "same start and end")
	driver.release()
	# Traffic looking for any lane still gets one even though it has no destination.
	var loose := driver.traffic.add_loose(driver.kind, driver.pose, 0)
	check(driver.traffic._lane_for(loose) == 0, "a car finding its way back without a destination")
	driver.traffic.remove(loose)
	if ok: print("ANKA DIRECTIONS OK")
	quit(0 if ok else 1)
