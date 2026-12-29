extends "res://tests/anka_street_flight.gd"
## A stopped wreck seen with room to brake, the same obstruction too close,
## and road/free/road ownership of the player and an ordinary traffic car.
const Traffic := preload("res://addons/anka_world/streets/traffic.gd")


func queue(town: Street, room: float, watch: bool) -> Dictionary:
	var traffic := Traffic.new()
	traffic.setup(town.network())
	traffic.watch_wrecks = watch
	var lead := traffic.add({}, 0, 30.)
	var place := traffic.net.point(0, 30. + room)
	var stopped := traffic.add_loose({}, Transform3D(Basis(), place))
	stopped.loose.wait = 60.
	lead.v = 17.
	var info := {"hits":0, "energy":0., "braked":false}
	traffic.secondary.connect(func(_a, _b, _patch, result):
		info.hits += 1
		info.energy += result.energy)
	var start := Time.get_ticks_usec()
	for i in 150:
		traffic.step(DT)
		if lead.brake and not lead.loose: info.braked = true
	info.us = (Time.get_ticks_usec() - start) / 150.
	info.gap = traffic.pose(lead).origin.z - place.z
	info.push = place.z - traffic.pose(stopped).origin.z
	return info


func run() -> void:
	wrecks.living = true
	if OS.get_cmdline_user_args():
		await on_map(OS.get_cmdline_user_args()[0])
		return
	var road := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(300, 1, 300)
	shape.position.y = -.5
	road.add_child(shape)
	root.add_child(road)
	var town := Street.new()
	town.footing = Flat.new()
	root.add_child(town)
	setup(town)
	var safe := queue(town, 34., ride.traffic.watch_wrecks)
	var late := queue(town, 11., ride.traffic.watch_wrecks)
	var control := queue(town, 11., false)
	print("Queue clear ", safe, " short ", late, " old ", control)
	check(safe.braked and safe.gap > 4.5 and safe.hits == 0 and safe.push == 0., "Failed to stop with room")
	check(late.braked and late.hits == 1 and late.energy > 1000. and late.push > 2., "No physical secondary impact when the road closed too late")
	check(control.hits == 0, "Legacy traffic changed")
	ride.set_down(Transform3D())
	wrecks.flight_mask = 1
	await tick()
	var intact: Mesh = ride.car.body.node("body", "paint").mesh
	wave(13000., Vector3(0, .5, 0), Vector3.UP)
	await tick()
	if not ride.in_flight() or not wrecks.flying.own.mechanics:
		check(false, "No physical drivetrain on a living street")
		quit(1)
		return
	var shell = wrecks.flying.own
	check(shell.dynamics6 and shell.skin != null, "No dynamic tyres or crush envelope")
	shell.mechanics.impact(shell, shell.wheels["wheel-fr"].at, Vector3.LEFT, 480000.)
	shell.restore_panels(["door-fr", "hinge-fl", "bumper-free"])
	for i in 3: await tick()
	var airborne := wrecks.state()
	check(airborne.running_gear.mechanical.loose.has("wheel-fr"), "No wheel in flight snapshot")
	for i in 300:
		await tick()
		if not ride.in_flight(): break
	check(not ride.in_flight(), "Upright three-wheel landing did not return to the road")
	if ride.in_flight(): wrecks.ground_car("own")
	await tick()
	var saved: Dictionary = bytes_to_var(var_to_bytes(wrecks.state()))
	var power: float = saved.running_gear.power
	print("Landed with ", power, " drive and panels ", saved.running_gear.panels)
	check(power > .01 and power < .8 and absf(ride.driver.worn.power-power) < .001, "Loss of propulsion did not reach road driver")
	check(ride.driver.worn.top <= 6. and ride.driver.worn.drag >= 1., "Failed wheel left no drag or speed loss")
	var traffic := Traffic.new()
	traffic.setup(town.network())
	traffic.watch_wrecks = true
	var driver := traffic.add({}, 0, 30.)
	driver.v = 0.
	driver.drive_limit = ride.driver.worn
	for i in 60: traffic.step(DT)
	check(driver.v > 0. and driver.v < driver.kind.pull * power, "Limp-home driver stalled or ignored damage")
	check(not ride.car.body.parts["wheel-fr"][0].visible and not ride.car.body.parts.has("door-fr"), "Model repaired itself at handoff")
	check(ride.car.body.node("body", "paint").mesh != intact, "Missing cover returned on landing")
	check(wrecks._loose.has("own") and wrecks._loose.own["wheel-fr"].is_inside_tree(), "Tyre disappeared on landing")
	ride.enter()
	ride.rescue()
	await tick()
	check(ride.car.body.parts["wheel-fr"][0].visible and ride.car.body.parts.has("door-fr") and wrecks.state().is_empty(), "Rescue left damage behind")
	check(ride.car.body.node("body", "paint").mesh == intact, "Rescue left the missing cover")
	wrecks.restore(saved, MODEL)
	await tick()
	check(not ride.car.body.parts["wheel-fr"][0].visible and not ride.car.body.parts.has("door-fr"), "Lost running gear on reload")
	check(ride.car.body.node("body", "paint").mesh != intact, "Missing cover returned on reload")
	check(wrecks._loose.has("own") and wrecks._loose.own["wheel-fr"].is_inside_tree(), "Wheel missing from reloaded road")
	var by := Vector3(10., 0., 17.)
	var old: Vector3 = saved.running_gear.mechanical.loose["wheel-fr"][0].origin
	wrecks.carry_over(by)
	check(wrecks.state().running_gear.mechanical.loose["wheel-fr"][0].origin.is_equal_approx(old+by), "Wheel lost during world shift")
	wave(13000., Vector3(0, .5, 0), Vector3.UP)
	await tick()
	shell = wrecks.flying.own
	check(shell.mechanics.loose.size() == 1 and shell.mechanics.loose.has("wheel-fr"), "Lost damaged wheel after re-launch")
	check(absf(shell.mechanics.power-power) < .001 and shell.panels().has("door-fr") and shell.panels().has("hinge-fl"), "Gear or panels changed on re-launch")
	check(shell.panels().has("bumper-free"), "Lost bumper damage on relaunch")
	ride.rescue()
	await tick()
	ride.set_down(Transform3D())
	var v := ride.traffic.add_loose(ride.driver.kind.merged({"model":0}), Transform3D(Basis(), Vector3(.4,0,-4.92)))
	v.loose.wait = 60.
	ride.fleet.setup(ride.traffic, ride.models)
	ride.driver.drive.speed = 25.
	# A second tap in the same frame must not erase the severe hit.
	ride.driver.crashed.connect(func(_what):
		wrecks.press(v.id, MODEL, ride.car.position, Vector3.RIGHT, 150.), CONNECT_ONE_SHOT)
	await tick()
	check(wrecks.flying.has(v.id) and wrecks.flying.has("own"), "No severe collision handoff")
	check(wrecks.flying.own.mechanics.power < 1. and wrecks.flying[v.id].mechanics.power < 1., "Initial road impact missing from drivetrain")
	print("Initial impact power ", wrecks.flying.own.mechanics.power, " other ", wrecks.flying[v.id].mechanics.power)
	wrecks.flying[v.id].mechanics.power = 0.
	wrecks.ground_car(v.id)
	v.loose.rest = 300.
	v.loose.wait = 0.
	ride.traffic._stray(v, DT)
	check(v.drive_limit.dead and v.loose.back == null, "Dead car planned a route back to its lane")
	wrecks.sync(ride)
	check(v.away, "Dead car did not leave after the maximum wait")
	await tick()
	check(not wrecks.flying.has(v.id) and not wrecks._landed.has(v.id), "Retired traffic kept a drivetrain")
	ride.rescue()
	await tick()
	if not failed: print("ANKA STREET6 OK")
	quit(mini(failed, 1))
