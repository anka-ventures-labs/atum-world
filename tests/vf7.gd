extends SceneTree
## Drive the exported reference car through both steering stops in the real rig.
const Series := preload("vf_series.gd")
const Car := preload("res://addons/anka_world/vehicles/car.gd")


func _initialize() -> void:
	check.call_deferred()


func check() -> void:
	var car := Car.new()
	root.add_child(car)
	var args := OS.get_cmdline_user_args()
	var folder := args[0] if not args.is_empty() else "res://assets/cars/vinfast_vf7"
	car.open(folder, {"inside": true, "probe": false})
	var liner := car.body.node("body", "liner")
	if not liner or not car.body.node("body", "roof"):
		return fail("Missing wheel liner or roof")
	if not Series.check_wipers(car, "VF 7"):
		return fail("Wiper chart does not follow the packed windscreen")
	if not Series.check_finishes(car):
		return fail("Missing exterior finish")
	var walls := Vector2.ZERO
	for point in liner.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if Vector2(point.y - .358, point.z + 1.42).length() < .387:
			walls = walls.max(Vector2(-point.x, point.x))
	if walls.x <= 0 or walls.y <= 0:
		return fail("Neither wall can be omitted")
	var least := INF
	var peak := Vector2.ZERO
	# Use the body limits as well as the level car. The tyre is planted.
	# 0.62 rad covers the steering input of the player and the traffic.
	var poses := [Vector3.ZERO]
	for pitch in [-.074, .074]:
		for roll in [-.095, .095]:
			for heave in [-.0028, .0028]:
				poses.append(Vector3(pitch, roll, heave))
	if not is_equal_approx(car.sheet.get("bump_travel", 0.), .055):
		return fail("Missing fitted suspension travel")
	# Also try the unmounted suspension at its hard angular stops. The inner
	# wall has to clear even that conservative sweep on the reference car.
	for sample in poses.size() * 2:
		if sample == poses.size(): car.springs = Car.Chassis.new()
		var pose: Vector3 = poses[sample % poses.size()]
		car.springs.pitch = pose.x
		car.springs.roll = pose.y
		car.springs.heave = pose.z
		for i in range(-6, 7):
			car.move(0., 0., i * .62 / 6.0)
			for j in 2:
				var key := "wheel-fl" if j == 0 else "wheel-fr"
				var wheel := car.body.node(key, "rubber")
				var pivot: Array = car.sheet.parts[key].pivot
				var at := Vector3(pivot[0], pivot[1], pivot[2])
				var in_car := car.global_transform.affine_inverse() * wheel.global_transform
				var sprung := car.global_transform.affine_inverse() * liner.global_transform
				if sample < poses.size() and absf((sprung * at - at).y) > .059:
					return fail("Travel stop did not limit body displacement")
				if (in_car * at).distance_to(at) > .0001:
					return fail("Steering or springs moved a planted hub")
				peak[j] = maxf(peak[j], absf(in_car.basis.get_euler().y))
				var local := liner.global_transform.affine_inverse() * wheel.global_transform
				var side := -1. if j == 0 else 1.
				var vertices: PackedVector3Array = wheel.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				# A point turns in the plane perpendicular to the axle. The
				# radius times this projection sweeps its whole lateral range.
				var reach := Vector2(local.basis.y.x, local.basis.z.x).length()
				var x := (local * at).x
				for v in vertices:
					var radius := Vector2(v.y - at.y, v.z - at.z).length()
					var centre := x + (v.x - at.x) * local.basis.x.x
					least = minf(least, centre * side - radius * reach - walls[j])
	if peak.x < .72 or peak.y < .72 or least < .010:
		return fail("Check sprung steering sweep %s and clearance %f" % [peak, least])
	print("VF 7 RIG OK  peak ", peak, " rad, closest tyre to inner wall ", snappedf(least * 1000., .1), " mm")
	quit()


func fail(message: String) -> void:
	printerr(message)
	quit(1)
