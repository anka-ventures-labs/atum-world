extends "res://tests/anka_street_flight.gd"
## A living street, a rolling electric car and an electric bus. No blasts.
const Steam := preload("res://addons/anka_world/vehicles/steam.gd")
const Cooling := preload("res://addons/anka_world/vehicles/cooling.gd")
const BUS := "res://assets/cars/vinfast_vinbus"


func plume(loop: Cooling) -> void:
	check(wrecks.steam.has("own"), "missing steam")
	if not wrecks.steam.has("own"): return
	var puff: Steam = wrecks.steam.own
	check(puff.emitting and puff.global_position.is_equal_approx(ride.car.global_transform * loop.source), "transformed vent")
	check(loop.source.z < -1 and puff.gravity.y > 0, "white plume rises from front")
	var mat: StandardMaterial3D = puff.mesh.material
	check(not mat.emission_enabled and puff.color.r == 1 and puff.color.g == 1 and puff.color.b == 1 and puff.color.a > 0,
		"zero fire, only translucent white")
	for c in puff.color_ramp.colors: check(c.r == 1 and c.g == 1 and c.b == 1, "white throughout lifetime")
	check(puff.get_child_count() == 0 and wrecks.get_child_count() == 2 and not puff.one_shot and
		not puff.is_in_group(Blow.BLASTS) and wrecks.flying.is_empty(), "zero explosion, only crumbs and continuous steam")


func strike(energy: float) -> void:
	var t := ride.car.global_transform
	Blow.land(Blow.of(t * Vector3(0.95, 0.6, 0), -t.basis.x, energy, 12, "blunt", {"on": hulls.bodies.own}))


func run() -> void:
	var road := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(300, 1, 300)
	shape.position.y = -0.5
	road.add_child(shape)
	root.add_child(road)
	var town := Street.new()
	town.footing = Flat.new()
	root.add_child(town)
	wrecks.living = true
	wrecks.flight_mask = 1
	wrecks.blunt_stall_joules = 450
	setup(town)
	ride.set_down(Transform3D(Basis(Vector3.UP, 0.8), Vector3(5, 0, 4)))
	await tick()
	var dents := wrecks.of("own", MODEL)
	dents.mortal = false
	var loop: Cooling = wrecks.cooling.own
	check(loop.electric and loop.oil == 0, "electric circuit")
	dents.press(Vector3(0.95, 0.5, 0), Vector3.LEFT, 145e3)
	await tick()
	check(dents.depth[3] + dents.depth[2] > 0 and loop.puncture == 0 and not loop.failed and wrecks.steam.is_empty(), "side scrape stays dry")
	wrecks.heal("own")
	var front := Ride.Car.ends(ride.car.sheet).x
	dents.press(Vector3(0, 0.56, -front), Vector3.BACK, 145e3)
	check(loop.puncture > 0, "front compression leaks")
	var before := loop.coolant
	ride.enter()
	ride.step(0.08, Vector2(0, 1))
	wrecks.sync(ride)
	check(absf(loop.coolant - (before - 0.08 * loop.puncture * 1.76)) < 0.000001, "one thermal tick across steering substeps")
	plume(loop)
	loop.temperature = loop.normal + 28
	await tick()
	var power := loop.factor
	check(power > 0 and power < 1 and is_equal_approx(ride.driver.worn.power, power), "lane derating")
	var saved: Dictionary = bytes_to_var(var_to_bytes(wrecks.state()))
	wrecks.restore(saved, MODEL)
	check(loop.state() == saved.cooling, "lane-only snapshot")
	var launched := wrecks._launch(ride, "own", {}, ride.driver.drive.car.mass, Vector3.ZERO, Vector3.ZERO)
	check(launched, "adaptive launch")
	if launched:
		var shell: Wrecks.Flight = wrecks.flying.own
		check(shell.mechanics.cooling == loop and is_equal_approx(shell.mechanics.power, power), "circuit on shell")
		before = loop.coolant
		await tick()
		check(absf(loop.coolant - (before - DT * loop.puncture * 1.76)) < 0.000001, "one thermal tick in flight")
		saved = wrecks.state()
		check(saved.cooling == loop.state() and shell.mechanical_state().cooling == loop.state(), "flight save")
		wrecks.ground_car("own")
		wrecks.sync(ride)
		check(saved.cooling == loop.state() and is_equal_approx(ride.driver.worn.power, loop.factor), "landing does not reset or double derate")
		await tick()
		loop.temperature = loop.normal + 43
		await tick()
		check(loop.failed == "overheat" and ride.driver.worn.dead and ride.driver.worn.power == 0, "thermal trip cuts lane drive")
		wrecks.restore(saved, MODEL)
		check(saved.cooling == loop.state() and not ride.driver.worn.dead, "restore airborne snapshot")
	# Hand off undamaged to test the landed override of the crush cutoff.
	wrecks.heal("own")
	await tick()
	if wrecks._launch(ride, "own", {}, ride.driver.drive.car.mass, Vector3.ZERO, Vector3.ZERO):
		wrecks.ground_car("own")
	await tick()
	check(wrecks._landed.has("own"), "running gear for bat case")
	strike(50)
	check(dents.blunt_joules == 0, "light tap ignored")
	strike(150)
	strike(150)
	await tick()
	check(not dents.stalled and dents.blunt_joules == 300 and not ride.driver.worn.dead, "below threshold")
	saved = bytes_to_var(var_to_bytes(wrecks.state()))
	wrecks.restore(saved, MODEL)
	strike(150)
	await tick()
	check(dents.stalled and dents.depth[0] < 0.3 and not dents.mortal and dents.limits().dead, "bat stall at 450 J without frontal crush")
	check(loop.failed == "blunt" and loop.puncture == 0 and ride.driver.worn.dead and ride.driver.worn.power == 0, "living bat stall")
	plume(loop)
	saved = bytes_to_var(var_to_bytes(wrecks.state()))
	wrecks.heal("own")
	check(not dents.stalled and not loop.failed and wrecks.steam.is_empty(), "repair resets stall and steam")
	wrecks.restore(saved, MODEL)
	await tick()
	check(dents.stalled and loop.failed == "blunt" and ride.driver.worn.dead, "saved bat stall")
	for direction in [-1, 1]:
		ride.step(DT, Vector2(0, direction))
		check(is_zero_approx(ride.driver.speed()), "stalled car cannot accelerate")
	plume(loop)
	wrecks.heal("own")
	ride.step(DT, Vector2(0, 1))
	check(ride.driver.speed() > 0 and dents.whole() and not loop.failed, "repair restores drive")
	ride.set_down(Transform3D())
	ride.leave()
	# A lane driver without a free chassis must also obey a latched stall.
	var v := ride.traffic.add({"model": 0}, 0, 20)
	v.v = 0
	var t := ride.traffic.pose(v)
	wrecks.place(v.id, t)
	for i in 2:
		wrecks.hit(v.id, MODEL, Blow.of(t * Vector3(0.95, 0.6, 0), -t.basis.x, 900, 12))
		check(wrecks.all[v.id].stalled == (i == 1), "one hit cannot stall a car")
	ride.step(DT)
	wrecks.sync(ride)
	check(v.drive_limit.dead and v.drive_limit.power == 0 and v.v == 0, "traffic stall before flight")
	wrecks.heal(v.id)
	check(not v.has("drive_limit"), "traffic repair")
	ride.traffic.remove(v)
	wrecks.sync(ride)
	check(not wrecks.cooling.has(v.id), "retired circuit")
	# Keep the first vehicle's damage distinct when taking a second one.
	strike(150)
	var parked_loop := loop.state()
	var bus := {"id": "coach", "folder": BUS, "axles": Transform3D(Basis(Vector3.UP, -1.2), Vector3(-10, 0, 6)), "remove": func(): return true}
	check(ride.take(bus), "bus handoff")
	var parked: Dictionary = ride.fleet.standing[0]
	check(wrecks.all[parked.id].blunt_joules == 150 and wrecks.cooling[parked.id].state() == parked_loop, "parked damage rebound")
	var bus_wreck := wrecks.of("own", BUS)
	check(bus_wreck.blunt_joules == 0, "fresh bus")
	loop = wrecks.cooling.own
	front = Ride.Car.ends(ride.car.sheet).x
	bus_wreck.press(Vector3(0, 0.6, -front), Vector3.BACK, 260e3)
	ride.step(DT)
	wrecks.sync(ride)
	print("Bus front ", front, " m, crush ", bus_wreck.depth[0], " m, leak ", loop.puncture)
	check(loop.electric and loop.puncture > 0 and loop.sump == 0 and loop.source.z < -front + 1.0, "bus front vent")
	plume(loop)
	wrecks.heal("own")
	check(loop.coolant == loop.capacity and not loop.failed and wrecks.steam.is_empty(), "bus repair")
	if not failed: print("ANKA STEAM OK")
	quit(mini(failed, 1))
