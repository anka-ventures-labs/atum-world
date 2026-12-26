extends SceneTree
## Run with 60 Hz Jolt. Contact on an invented level road, with no controller.
const Body := preload("res://addons/anka_world/vehicles/free_chassis.gd")
const MODEL := "res://assets/cars/model_y"
const SALOON := "res://assets/cars/volvo_s90"
var failed := false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	if ok: return
	failed = true
	push_error(label)


func rig(x: float, speed: float, folder := MODEL, height := 0., modern := true, panels := false) -> Body:
	var car := Body.Car.new()
	root.add_child(car)
	car.open(folder, {"throws":false, "probe":false})
	car.wear(Body.Car.Wreck.new(folder))
	car.wreck.mortal = false
	car.position = Vector3(x,height,15.)
	var shell := Body.new()
	root.add_child(shell)
	shell.adaptive = true
	shell.dynamics6 = modern
	shell.collision_layer = 2
	shell.collision_mask = 9
	shell.latch_failure = panels
	shell.take(car, Vector3.FORWARD * speed, 1980.)
	return shell


func run() -> void:
	var road := StaticBody3D.new()
	var floor_ := CollisionShape3D.new()
	floor_.shape = WorldBoundaryShape3D.new()
	road.add_child(floor_)
	root.add_child(road)
	var post := StaticBody3D.new()
	var barrier := CollisionShape3D.new()
	barrier.shape = BoxShape3D.new()
	barrier.shape.size = Vector3(.92, 3., 1.)
	barrier.position.y = 1.5
	post.add_child(barrier)
	post.collision_layer = 8
	root.add_child(post)

	var second := post.duplicate() as StaticBody3D
	second.position.x = 85.
	root.add_child(second)
	var tether := rig(85., 53./3.6, MODEL, 0., true, true)
	var torn := []
	tether.panel_lost.connect(func(key, part):
		if key == "bumper-free": torn.append(part))
	var wreck := rig(0., 63./3.6)
	var braking := rig(24., 23.)
	var turning := rig(57., 16., SALOON)
	var landing := rig(-26., 5., MODEL, 1.5)
	var legacy := rig(-55., 0., MODEL, 0., false)
	var launch := rig(-71., 0.)
	check(legacy.tyres == null and not legacy.mechanical_state().has("axles"), "Opt-in changed legacy")
	for i in 12: await physics_frame
	check(landing.grounded == 0 and landing.wheels["wheel-fl"].load == 0., "Load without road")
	braking.brake = .93
	launch.drive_force = 13200.
	turning.steering = .105
	for i in 16: await physics_frame
	var front: Dictionary = braking.wheels["wheel-fr"]
	var rear: Dictionary = braking.wheels["wheel-rr"]
	print("Braking F/R ", front.load, " / ",rear.load, " squash ",front.squash," / ",rear.squash,
			" tread ",front.tread," vs ",-braking.linear_velocity.z)
	print("Turning L/R ",turning.wheels["wheel-fl"].load, " / ", turning.wheels["wheel-fr"].load, " yaw ",turning.rotation.y)
	print("Launch F/R ", launch.wheels["wheel-fl"].load, " / ",launch.wheels["wheel-rl"].load)
	check(front.load > rear.load*1.25 and front.squash > rear.squash + .004, "No braking load transfer")
	check(launch.wheels["wheel-rl"].load > launch.wheels["wheel-fl"].load*1.14, "No acceleration load transfer")
	check(turning.wheels["wheel-fr"].load > turning.wheels["wheel-fl"].load and turning.rotation.y > .01, "No outside wheel load")
	check(front.tread < -braking.linear_velocity.z and front.tread > 0., "No braking slip")
	var rubber := braking.car.body.node("wheel-fr","rubber")
	var plane: Vector4 = rubber.material_override.get_shader_parameter("tyre_plane")
	var down := Vector3(plane.x,plane.y,plane.z)
	check(absf(plane.w - down.dot(front.at) - (front.at.y-front.squash)) < .001, "Missing loaded footprint")
	check((rubber.basis * down).dot(-front.normal) > .99, "Footprint rotating with spokes")
	for key in turning.wheels:
		var w: Dictionary = turning.wheels[key]
		check(w.force.length() <= 1.07*turning.friction*w.load + .01, "Combined tyre grip exceeded")
	var peak := 0.
	for i in 86:
		await physics_frame
		peak = maxf(peak,landing.wheels["wheel-rl"].load)
	check(landing.grounded == 4 and peak > 8000. and absf(landing.position.y) < .04, "Suspension failed on landing")
	var motor := wreck.mechanics
	var saved := wreck.mechanical_state()
	print("Depth ",wreck.car.wreck.depth," front/rear ", motor.axle_power," net ", motor.power)
	check(wreck.car.wreck.depth[0] > .3 and motor.axle_power.x < .12 and motor.axle_power.y > .35, "Wrong end of drivetrain failed")
	var start := wreck.position
	check(tether._bumper_cover.side != 0. and torn.is_empty(),"First strike should only leave one clip")
	tether.drive_force = -9000.
	wreck.drive_force = -9000.
	for i in 136: await physics_frame
	print("Reversed ",wreck.position.z-start.z," stop drift ",braking.linear_velocity.length())
	check(wreck.position.z > start.z + 1.5, "Lost surviving drive")
	check(braking.linear_velocity.length() < .15, "Stopped tyres oscillating")
	var power := motor.power
	motor.impact(wreck,Vector3(0,.5,2.2),Vector3.FORWARD,370000.)
	check(motor.power < .001, "Still driven with both ends disabled")
	wreck.linear_velocity = Vector3.ZERO
	wreck.restore_mechanical(bytes_to_var(var_to_bytes(saved)))
	check(wreck.wheels["wheel-rr"].tread == 0., "Parked save retained launch speed")
	check(is_equal_approx(motor.power,power), "Lost partial drive on restore")
	wreck.car.wreck.heal()
	check(motor.power == 1. and motor.axle_power == Vector2.ONE,"Repair didn't reset drive")
	braking.retire_mechanics()
	check(braking.tyres == null and rubber.material_override.get_shader_parameter("tyre_plane") == Vector4.ZERO,
			"Tyre plane left on retired controller")
	# Hit the same post again under power. No impulse or pose reset.
	for i in 134: await physics_frame
	tether.drive_force = 15600.
	for i in 430:
		await physics_frame
		if torn: break
	check(torn.size() == 1 and "bumper-free" in tether.panels(), "Second hit failed to tear off the hanging cover")
	if torn:
		var part: RigidBody3D = torn[0]
		var where := part.global_position
		for i in 28: await physics_frame
		print("Released bumper moved ", part.position.distance_to(where), " m")
		check(part.get_child_count() == 4 and part.get_child(0).shape is ConvexPolygonShape3D, "Missing grille, paint, trim or hull")
		check(part.position.distance_to(where) > .10 and not tether.dragging, "Loose cover still stuck to car")
		var missing := tether.panels()
		tether.restore_panels(missing)
		await physics_frame
		check(not is_instance_valid(part) and "bumper-free" in tether.panels(), "Missing cover failed to restore")
		tether.car.wreck.heal()
		check("bumper-free" not in tether.panels(), "Cover still missing after repair")
	if not failed: print("ANKA DYNAMICS 6 OK")
	quit(int(failed))
