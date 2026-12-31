extends SceneTree
# Godot --headless --script tests/anka_take_ride.gd -- WORK (tests/streets.py)
const Life := preload("res://addons/anka_world/streets/life.gd")
const Buses := preload("res://addons/anka_world/streets/buses.gd")
const Ride := preload("res://addons/anka_world/streets/ride.gd")
const Wrecks := preload("res://addons/anka_world/streets/wrecks.gd")
const Player := preload("res://addons/anka_world/people/player.gd")
const OWN := "res://assets/cars/model_y"
const BUS := "res://assets/cars/vinfast_vinbus"
const BIKE := "res://assets/bikes/vinfast_evo200"
const RED := "#a61912"
const BLUE := "#1649a0"
var failed := false


func check(ok: bool, label: String) -> void:
	if ok: return
	failed = true
	push_error(label)


func _initialize() -> void: run.call_deferred()


func run() -> void:
	for side in ["right", "left"]:
		var town := Ride.Town.new()
		root.add_child(town)
		check(town.open(OS.get_cmdline_user_args()[0].path_join("town_" + side)), "open " + side)
		var ride := Ride.new()
		root.add_child(ride)
		var plate := Image.create_empty(32, 16, false, Image.FORMAT_RGB8)
		var models := [{"folder": OWN, "paints": [BLUE], "plates": [plate]}, {"folder": BUS}, {"folder": BIKE}]
		var settings := {"own": OWN, "models": models, "drivers": [], "with": {"probe": false, "pigment": RED}}
		var life: Life
		if side == "left":
			settings.own = "res://assets/cars/vinfast_vf7"
			life = Life.new()
			root.add_child(life)
			check(life.setup(town, {"cars": [OWN, BUS, BIKE], "drivers": "", "how": {"vehicles": 0, "parked": {}}}), "shared traffic")
			settings.merge({"fleet": life.fleet, "traffic": life.traffic})
		check(ride.setup(town, settings), "setup")
		var wrecks := Wrecks.new()
		root.add_child(wrecks)
		wrecks.join(ride)
		var net := ride.traffic.net
		var lane := 0
		for i in net.lanes.size():
			if net.length(i) > net.length(lane): lane = i
		var direction := Basis.looking_at(net.way(lane, 12))
		ride.set_down(Transform3D(direction, net.point(lane, 8)))
		var kinds := Ride.Fleet.kinds(models)
		var donor := ride.traffic.add_loose(kinds[0 if side == "right" else 1], Transform3D(direction, net.point(lane, 25)))
		donor.v = 3.0
		check(not ride.take(donor) and not donor.has("gone"), "moving donor refused")
		donor.v = 0.0
		ride.enter()
		check(not ride.take(donor) and ride.give_up().is_empty(), "seated refusal")
		check(ride.leave().is_finite(), "dismount")
		wrecks.flying.own = true
		check(not ride.take(donor) and ride.give_up().is_empty(), "flight refusal")
		wrecks.flying.clear()
		wrecks._pending[donor.id] = {}
		check(not ride.take(donor), "pending refusal")
		wrecks._pending.clear()
		var refused := {"id": "missing", "folder": "res://absent", "axles": ride.car.transform, "remove": func(): return true}
		check(not ride.take(refused) and not donor.has("gone"), "missing asset before release")
		check(not ride.take(donor, {"remove": func(): return false}) and not donor.has("gone") and ride.folder == settings.own, "controller veto")
		if side == "right": cars(ride, wrecks, donor, plate)
		else: scooter(ride, wrecks, donor, life, Transform3D(direction, net.point(lane, 45)))
		wrecks.free()
		ride.free()
		if life: life.free()
		town.free()
	if not failed: print("ANKA TAKE RIDE OK")
	quit(int(failed))


func cars(ride: Ride, wrecks: Wrecks, donor: Dictionary, plate: Image) -> void:
	var own := wrecks.of("own", OWN)
	var other := wrecks.of(donor.id, OWN)
	own.press(Vector3(0, 0.5, -2.4), Vector3.BACK, 100e3)
	other.press(Vector3(0, 0.5, 2.4), Vector3.FORWARD, 83e3)
	check(not own.whole() and not other.whole() and own.depth != other.depth, "different dents")
	var where := Ride.Hulls.axles_of(OWN, ride.traffic.pose(donor))
	check(ride.take(donor), "same-model swap")
	if not donor.has("gone"): return
	check(ride.car.position.distance_to(where.origin) < 0.05 and ride.traffic.vehicles.is_empty(), "one owner at donor")
	var left: Dictionary = ride.fleet.standing[0]
	check(ride.town.footing.blocks.has(left.id) and ride.traffic.parked.size() == 1, "both blockers")
	check(ride.car.sheet.finishes.paint.pigment == BLUE and ride._livery.plate == plate, "donor paint and plate")
	check(ride.car.wreck != other and ride.car.wreck.depth == other.depth and not wrecks.all.has(donor.id), "donor dents rebound")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = left.at.origin + Vector3(0, 3, 6)
	ride.show_at(0.016, camera)
	wrecks.sync(ride)
	var parked: Ride.Car = ride.fleet.cars[left.id]
	check(parked.sheet.finishes.paint.pigment == RED and parked.wreck != own and parked.wreck.depth == own.depth, "standing paint and dents")
	camera.free()
	ride.enter()
	ride.view = "wide"
	var saved: Dictionary = bytes_to_var(var_to_bytes(ride.state()))
	var damage := wrecks.state()
	check(ride.leave().is_finite() and ride.take(left), "reclaim standing car")
	check(ride.car.wreck.depth == own.depth and not ride.town.footing.blocks.has(left.id), "original restored")
	ride.restore(saved)
	wrecks.restore(damage, ride.folder)
	wrecks.sync(ride)
	check(ride.seated and ride._livery.plate.get_data() == plate.get_data() and ride.view == "wide" and ride.car.wreck.depth == other.depth and wrecks.all[left.id].depth == own.depth, "two-car reload")
	check(ride.leave().is_finite(), "leave after load")
	var given := ride.give_up()
	check(given and not ride.car.visible and not ride.near(ride.car.position) and ride.take(given), "release and reclaim")
	print("right: two dented cars, standing return and reload")
	for model in ["vinfast_vf9", "vinfast_ecvan"]:
		var external := {"id": model, "folder": "res://assets/cars/" + model, "axles": where.translated_local(Vector3(0, 0, -12 if model == "vinfast_vf9" else -24)), "remove": func(): return true}
		check(ride.take(external) and not ride.car.cabin and ride.view == "chase", "exterior adapter " + model)


func scooter(ride: Ride, wrecks: Wrecks, bus: Dictionary, life: Life, at: Transform3D) -> void:
	var buses := Buses.new()
	buses.all.append({"v": bus})
	check(ride.take(bus) and ride.folder == BUS and not ride.car.cabin, "cabinless bus")
	buses.step(0.016)
	check(buses.all.is_empty(), "bus left route")
	var row := {"id": "life depot", "model": 2, "at": at, "empty": true, "awake": false}
	life.stood.append({"at": at, "row": row, "size": Vector3(0.7, 1.2, 1.85)})
	life._stand(at.origin, true)
	ride.traffic.stand([{"pose": at, "half": Vector2(0.35, 0.93)}], true)
	check(ride.take(row) and ride.bike and ride.folder == BIKE, "bus to scooter")
	if not ride.bike: return
	life._stand(at.origin + Vector3.RIGHT * 1000, true)
	life._stand(at.origin, true)
	check(not life.fleet.standing.has(row) and not ride.town.footing.blocks.has(row.id) and ride.traffic.parked.size() == 2, "claimed slot stays clear after streaming")
	check(ride.hull_rows().size() == 3 and life.fleet.standing.size() == 2, "returned vehicles keep hulls across streaming")
	ride.enter()
	var saved := ride.state()
	ride.leave()
	ride.restore(saved)
	check(ride.seated and ride.bike and ride.view == "chase", "seated scooter reload")
	ride.view = "seat"
	ride.bonnet = true
	check(not ride.bonnet and ride.view == "chase" and ride.next_view() == "wide" and ride.next_view() == "chase", "external views")
	check(ride.driver.kind.two_wheels and ride.driver.drive.car.mass == 115.0 and ride._tread != null, "bike geometry and mass")
	ride.driver.drive.speed = 40.0 / 3.6
	for i in 15: ride.step(1.0 / 60, Vector2(-0.45, 0.1))
	print("left: bus to scooter at ", ride.driver.speed() * 3.6, " km/h, lean ", ride.lean)
	check(ride.lean > 0.05 and ride.car.basis.y.dot(ride.driver.pose.basis.x) < -0.04, "leans into left bend")
	var player := Player.new()
	root.add_child(player)
	check(player.open("res://assets/people/players/pm"), "rider")
	player.step(0.016, {"how": "astride", "at": ride.car.global_transform, "car": ride.car})
	check(joint(player, "Pelvis").distance_to(ride.anchor().origin) < 0.001, "banked hip")
	check(ride.anchor(true).origin.is_finite() and ride.anchor(true).origin.distance_to(ride.anchor().origin) > 0.2, "pillion")
	var fork := ride.car._fork()
	var bars := Ride.Car.about(Player._point(fork.pivot), Player._point(fork.axis), ride.car.bar_angle(fork))
	contacts(player, ride.car.global_transform * ride.car.springs.body(), ride.car.sheet.rider, bars)
	for model in ["vinfast_klara_s", "vinfast_theon_s"]:
		var seat: Dictionary = Ride.Car.sheet_of("res://assets/bikes/" + model).rider
		player.step(0.016, {"how": "astride", "at": at, "rider": seat})
		contacts(player, at, seat, Transform3D.IDENTITY)
	player.step(0.016, {"how": "astride", "at": ride.car.global_transform, "car": ride.car, "pillion": true})
	check(joint(player, "Pelvis").distance_to(ride.anchor(true).origin) < 0.001, "pillion hip")
	player.free()
	var falls := []
	ride.fell.connect(func(pos, kick): falls.append([pos, kick]))
	ride.driver.crashed.emit({"from": ride.driver.pose, "at": ride.driver.pose * Vector3(0, 0.5, -0.9),
		"normal": ride.driver.pose.basis.z, "way": -ride.driver.pose.basis.z, "closing": 18.0, "wide": 0.25, "energy": 18000.0})
	ride.step(0.016)
	wrecks.sync(ride)
	check(not ride.seated and falls.size() == 1 and not wrecks.busy("own") and not ride.car.wreck.whole(), "scuff and one fall, no chassis launch")


func joint(player: Player, bone: String) -> Vector3:
	return player.rig.to_global(player.rig.get_bone_global_pose(player.rig.find_bone("Bip01_" + bone)).origin)


func contacts(player: Player, at: Transform3D, seat: Dictionary, bars: Transform3D) -> void:
	for side in ["L_", "R_"]:
		var sign_ := -1.0 if side == "L_" else 1.0
		var grip := at * bars * Player._point(seat.grips, sign_)
		var span := (joint(player, side + "Finger1") + joint(player, side + "Finger4")) * 0.5
		var palm := joint(player, side + "Hand").lerp(span, 0.82)
		check(palm.distance_to(grip) < 0.045, side + " grip %f" % palm.distance_to(grip))
		check(joint(player, side + "Foot").distance_to(at * Player._point(seat.feet, sign_)) < 0.005, side + " foot")
