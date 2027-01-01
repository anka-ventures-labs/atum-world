extends SceneTree
# Godot road and kerb poses for fitted scooters. Run with --headless --script tests/special_contact.gd.
# Optional folders follow --. tests/special_fairings.py covers the spin between poses.
const Fleet := preload("res://addons/anka_world/streets/fleet.gd")
const Car := preload("res://addons/anka_world/vehicles/car.gd")
const Scooter := preload("res://addons/anka_world/vehicles/scooter.gd")
const IDS := ["honda_vision", "honda_wave_alpha", "vinfast_evo200", "vinfast_evo_grand", "vinfast_klara_s", "vinfast_theon_s", "vinfast_vento_s"]
const STEP := 1.0 / 60
var failures := 0
var eye := Camera3D.new()


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, why: String) -> void:
	if ok: return
	failures += 1
	if failures < 20: printerr("FAIL ", why)


func run() -> void:
	root.add_child(eye)
	fixture()
	var folders := OS.get_cmdline_user_args()
	if folders.is_empty():
		for id in IDS: folders.append("res://assets/bikes/" + id)
	for folder in folders:
		street(folder)
		await process_frame
	if failures == 0:
		print("SCOOTER CONTACT OK ", folders.size())
	quit(mini(1, failures))


func three(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])


# Artificial machine with a round section in front and a wider elliptical one behind.
func fixture() -> void:
	var fork := {"role": "fork", "axis": [0, .92, .392], "pivot": [0, .87, -.25]}
	var a := {"role": "wheel", "on": "fork", "pivot": [0, .27, -.61], "radius": .27, "crown": [.05, .05]}
	var b := {"role": "wheel", "pivot": [0, .23, .65], "radius": .23, "crown": [.061, .036]}
	var sheet := {"parts": {"tube": fork, "a": a, "b": b}}
	var tread := Scooter.new()
	check(tread.fit(sheet), "The fixture should opt in")
	check(tread.settle(0., 0.) == Transform3D.IDENTITY, "The upright pose moved")
	var worst := 0.
	var raw := 0.
	for lean in [-.60, -.21, 0., .23, .60]:
		var slope := Transform3D(Basis(Vector3.BACK, lean), Vector3.ZERO)
		for bend in [-.60, -.25, 0., .20, .60]:
			var rest := slope * tread.settle(lean, bend)
			var axis := three(fork.axis).normalized()
			var angle := clampf(atan(tan(bend) * cos(lean) / axis.y), -.7, .7)
			var steer := Car.about(three(fork.pivot), axis, angle)
			for wheel in [a, b]:
				var turn := steer if wheel == a else Transform3D.IDENTITY
				raw = maxf(raw, absf(bottom(wheel, slope * turn)))
				worst = maxf(worst, absf(bottom(wheel, rest * turn)))
	check(raw > .01 and worst < .00015, "A steering and lean witness was missed, %s -> %s" % [raw, worst])
	b.crown = [.061, 0.]
	check(not tread.fit(sheet), "Accepted a crown without depth")
	b.erase("crown")
	check(not tread.fit(sheet), "One tyre profile cannot place two wheels")


# Independent reference by direct sampling across the crown.
func bottom(wheel: Dictionary, pose: Transform3D) -> float:
	var height := (pose * three(wheel.pivot)).y
	var x := pose.basis.x.y
	var down := Vector2(pose.basis.y.y, pose.basis.z.y).length()
	var low := INF
	for i in range(-64, 65):
		var t := i*PI/128
		var width: float = wheel.crown[0]*sin(t)
		var r: float = wheel.radius - wheel.crown[1]*(1. - cos(t))
		low = minf(low, height + width*x - r*down)
	return low


func lowest(bike: Car, group: String, match_name := "") -> float:
	var y := INF
	for node: MeshInstance3D in bike.body.parts[group]:
		if match_name and not match_name in node.name: continue
		var at := node.global_transform
		for v: Vector3 in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			y = minf(y, (at * v).y)
	return y


func check_pose(bike: Car, lean: float) -> float:
	var name: String = bike.sheet.id
	check(absf(asin(bike.global_basis.x.y) - lean) < .0002, name + " changed the requested lean")
	check(bike.under.global_transform.basis.y.is_equal_approx(Vector3.UP) and absf(bike.under.global_position.y) < .00001, name + " shade left the road")
	var worst := 0.
	for key in ["wheel-f", "wheel-r"]:
		var h := lowest(bike, key, "rubber")
		check(absf(h) < .0015, name + " %s touches the road at %.3f mm" % [key, 1000*h])
		worst = maxf(worst, absf(h))
	var hub := three(bike.sheet.parts["wheel-f"].pivot)
	var wheel: Node3D = bike.body.parts["wheel-f"][0]
	var fork: Node3D = bike.body.parts.fork[0]
	check((wheel.global_transform * hub).distance_to(fork.global_transform * hub) < .0001, name + " front wheel left the fork")
	return worst


func seated(fleet: Fleet, at: Transform3D) -> void:
	check(fleet.riders.size() == 2, "Expected a rider and a pillion")
	for person in fleet.riders:
		check(person.at.is_equal_approx(at), "A seated cast pose no longer follows its scooter")


func street(folder: String) -> void:
	var sheet := Car.sheet_of(folder)
	var tread := Scooter.new()
	if not tread.fit(sheet):
		check(false, folder + " needs both measured tyre profiles")
		return
	for i in range(-60, 61):
		var tilt := .01 * i
		var full := Transform3D(Basis(Vector3.BACK, tilt), Vector3.ZERO) * tread.settle(tilt, 0.)
		check(full.is_equal_approx(tread.straight_fork(tilt)), folder + " distant fork changed pitch")
	var fleet := Fleet.new()
	root.add_child(fleet)
	fleet.near = 18.
	fleet.pause = 0
	var clips := ["ride-" + sheet.id, "pillion-" + sheet.id]
	fleet.dress([{"folder": folder, "riders": {"cast": 1, "two": 1., "clips": clips}}])
	fleet.prepare()
	var row := {"model": 0, "id": "bike", "at": Transform3D.IDENTITY, "lean": 0.}
	eye.position = Vector3(0., 1., 5.)
	fleet.show_rows([row], STEP, STEP, eye)
	if not fleet.cars.has(row.id):
		check(false, folder + " did not load")
		fleet.free()
		return
	var bike: Car = fleet.cars.bike
	var worst := check_pose(bike, 0.)
	check(bike.global_basis.is_equal_approx(Basis.IDENTITY), folder + " at-rest orientation changed")
	seated(fleet, bike.global_transform)
	# Force the steering input at a standstill. A generated bend exercises
	# the estimator below without relying on it for the extreme poses.
	for lean in [-.6, 0., .6]:
		row.lean = lean
		for bend in [-.6, 0., .6]:
			fleet._bend.bike = bend
			fleet.show_rows([row], STEP, STEP, eye)
			worst = maxf(worst, check_pose(bike, lean))
			check(is_equal_approx(bike.wheel_angle, bend) and absf(bike.speed) < .0001, folder + " pose fed back into motion")
			seated(fleet, bike.global_transform)
	row.empty = true
	fleet.show_rows([row], STEP, STEP, eye)
	worst = maxf(worst, check_pose(bike, bike.stand_lean()))
	var foot := lowest(bike, "stand")
	check(absf(foot) < .012 and fleet.riders.is_empty(), folder + " stand at %.2f mm" % (1000*foot))
	var near := bike.global_transform
	# Keep the parked pose even though the light copies have rigid forks.
	var mid := light(fleet, row, folder, 26., "mids")
	var far := light(fleet, row, folder, 55., "rows")
	check(mid.is_equal_approx(far), folder + " pose jumped between the two light copies")
	var jump := 0.
	for z in [-1., 0., 1.]:
		var p := Vector3(0., .8, z)
		jump = maxf(jump, absf((near*p).y - (mid*p).y))
	check(jump < .0001, folder + " kerb switch moved %.2f mm" % (1000*jump))
	# The traffic also has a cache of quiet, parked copies. Check that
	# it uses the same transform and responds to a newly parked fork.
	eye.position = Vector3(0., 1., 26.)
	for steer in [Fleet.LEFT, 0.]:
		var quiet := row.merged({"awake": false, "steer": steer}, true)
		fleet.standing = [quiet]
		fleet._stand([], eye.position, {})
		var kept: Array = fleet.distant.models[folder].kept.mids
		check(kept.size() == 1, folder + " expected a single parked copy")
		if kept.size() == 1:
			if steer == Fleet.LEFT: check(mid.is_equal_approx(kept[0][0]), folder + " parked copy moved")
			else: check(not mid.is_equal_approx(kept[0][0]), folder + " parked fork kept its old pose")
	fleet.standing.clear()
	row.empty = false
	row.lean = .45
	eye.position = Vector3(0., 1., 5.)
	fleet.show_rows([row], STEP, STEP, eye)
	fleet._bend.bike = .33
	fleet.show_rows([row], STEP, STEP, eye)
	bike = fleet.cars.bike
	near = bike.global_transform
	seated(fleet, near)
	mid = light(fleet, row, folder, 26., "mids")
	seated(fleet, mid)
	for z in [-1., 0., 1.]:
		var p := Vector3(0., .8, z)
		check(absf((near*p).y - (mid*p).y) < .015, folder + " rider jumped when the fork straightened")
	# At six metres per second around a 12 m bend neither pitch correction
	# nor the rider's position may enter the estimate of speed and bend.
	row.erase("lean")
	row.v = 6.
	eye.position = Vector3(0., 1., 3.)
	for i in range(75):
		var yaw := i * STEP * .5
		row.at = Transform3D(Basis(Vector3.UP, yaw), Vector3(12*(cos(yaw)-1), 0., -12*sin(yaw)))
		fleet.show_rows([row], STEP, STEP, eye)
	bike = fleet.cars.bike
	worst = maxf(worst, check_pose(bike, fleet._lean.bike))
	check(absf(bike.speed-6.) < .002 and absf(bike.wheel_angle-atan(bike.axle/12)) < .001, folder + " route changed")
	seated(fleet, bike.global_transform)
	sign_distance(fleet, row, folder)
	print("%s contact %.3f mm, foot %.2f mm, kerb switch %.2f mm" % [sheet.id, 1000*worst, 1000*foot, 1000*jump])
	fleet.free()


func light(fleet: Fleet, row: Dictionary, folder: String, distance: float, key: String) -> Transform3D:
	eye.position = Vector3(0., 1., distance)
	fleet.show_rows([row], STEP, STEP, eye)
	var copies: Array = fleet.distant.models[folder][key]
	check(copies.size() == 1, folder + " expected a single " + key + " copy")
	if copies.is_empty(): return Transform3D.IDENTITY
	var at: Transform3D = copies[0][0]
	var sheet: Dictionary = fleet._sorts[0].sheet
	var lean: float = sheet.parts.stand.lean if row.empty else row.lean
	check(absf(asin(at.basis.x.y) - lean) < .0002, folder + " light copy changed lean")
	# Check the actual meshes. At the earlier of the two handovers a
	# pixel at a 62-degree vertical field on a 1080-line image is 20 mm.
	var model: Dictionary = fleet.distant.models[folder]
	var node: MultiMeshInstance3D = model.mid if key == "mids" else model.node
	var low := Vector2(INF, INF)
	for v: Vector3 in node.multimesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if v.z < -.28: low.x = minf(low.x, (at*v).y)
		if v.z > .28: low.y = minf(low.y, (at*v).y)
	var change := fleet.near if key == "mids" else fleet.mid_reach
	var pixel := tan(deg_to_rad(31.)) * change / 540.
	check(maxf(absf(low.x), absf(low.y)) < .75 * pixel, folder + " contact of %s in pixels %s" % [key, low/pixel])
	return at


# Exercise traffic.gd's real pose reader and the separate fast path used
# beyond twice the sign distance. Keep the route still as the eye crosses
# that boundary. Then keep riding around the same bend in the far path.
func sign_distance(fleet: Fleet, row: Dictionary, folder: String) -> void:
	var road := Fleet.Traffic.new()
	var v := {"id": row.id, "kind": {"model": 0}, "away": false, "brake": false, "blink": 0, "v": row.v, "loose": {"pose": row.at}}
	road.vehicles.append(v)
	fleet._traffic = road
	var change := 2. * fleet.sign_reach
	var before := Transform3D.IDENTITY
	for distance in [change - .5, change + .5, change - .5]:
		eye.position = row.at.origin + Vector3(0., 0., distance)
		fleet.show_at(0., eye)
		var copies: Array = fleet.distant.models[folder].rows
		check(copies.size() == 1, folder + " no vehicle across the sign distance")
		if copies.is_empty(): return
		var pose: Transform3D = copies[0][0]
		check(pose.basis.x.y > .25, folder + " lost its lean across the sign distance")
		if before != Transform3D.IDENTITY:
			check(before.is_equal_approx(pose), folder + " jumped across the sign distance")
		seated(fleet, pose)
		before = pose
	eye.position = row.at.origin + Vector3(0., 0., change + 10.)
	for i in range(75, 81):
		var yaw := i * STEP * .5
		v.loose.pose = Transform3D(Basis(Vector3.UP, yaw), Vector3(12*(cos(yaw)-1), 0., -12*sin(yaw)))
		road.clock += STEP
		fleet.show_at(STEP, eye)
		var pose: Transform3D = fleet.distant.models[folder].rows[0][0]
		check(absf(asin(pose.basis.x.y) - atan(3./9.81)) < .001, folder + " distant bend changed")
		seated(fleet, pose)
	fleet._sorts[0].tread = null
	fleet.show_at(0., eye)
	var old: Transform3D = fleet.distant.models[folder].rows[0][0]
	check(old.basis.is_equal_approx(v.loose.pose.basis), folder + " changed the distant pose of an unfitted bike")
	seated(fleet, old)
