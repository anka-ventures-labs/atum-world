extends SceneTree
## Verify the exported clearcoat, glazing and blade paths on the game rig.
const Car := preload("res://addons/anka_world/vehicles/car.gd")


func _initialize() -> void:
	check.call_deferred()


func check() -> void:
	var args := OS.get_cmdline_user_args()
	var folders := args[0] if not args.is_empty() else "res://assets/cars"
	for model in ["vf3", "vf5", "vf6", "vf8", "vf9", "herio"]:
		var cabin: bool = model not in ["vf6", "vf9"]
		var car := Car.new()
		root.add_child(car)
		car.open(folders.path_join("vinfast_" + model), {"inside": cabin, "probe": false})
		var passed: bool = check_finishes(car) and check_steering(car, model) and (not cabin or check_wipers(car, model))
		car.free()
		if not passed:
			printerr("Check paint, glazing and steering on ", model)
			quit(1)
			return
	print("VF SERIES OK")
	quit()


static func check_finishes(car: Car) -> bool:
	for key in ["paint", "windscreen", "lens", "roof", "tint", "pane-l", "pane-r", "rearscreen", "smoke"]:
		if not car.sheet.finishes.has(key):
			if key in ["paint", "windscreen", "lens", "tint"]: return false
			if key == "roof" and car.sheet.has("cabin"): return false
			continue
		var finish: Dictionary = car.sheet.finishes[key]
		if not car.body.finishes.has(key): return false
		var uniforms := ["coat_roughness", "gap", "rough"] if finish.kind == "paint" else ["outside_specular"]
		for uniform_name in uniforms:
			if not finish.has(uniform_name): return false
			var actual = car.body.finishes[key].get_shader_parameter(uniform_name)
			if actual == null or not is_equal_approx(actual, finish[uniform_name]): return false
	return true


# The rain shader samples a chart in the cabin sheet, separate from the
# solid pane. Compare the actual blade paths with the exported triangles.
static func check_wipers(car: Car, label: String) -> bool:
	var pane := car.body.node("body", "windscreen")
	if not pane or not car.glass: return false
	var solid := TriangleMesh.new()
	# Work in mm. Godot can miss the thin triangles around a seal in metres.
	var mm := Transform3D(Basis.from_scale(Vector3.ONE * 1000.0))
	if not solid.create_from_faces(mm * pane.mesh.get_faces()): return false
	var blades: Array = car.sheet.cabin.rain.wipers
	if blades.size() != 2: return false
	var probe := Vector3(0, 40, -20)
	var peak := 0.0
	var missed := 0
	var samples := 0
	var chart := car.glass.glass
	for point in chart.points:
		var pos := point * 1000.0
		var hit := solid.intersect_segment(pos + probe, pos - probe)
		if hit.is_empty() or pos.distance_to(hit.position) > 1.5:
			printerr(label, " rain chart leaves the glass at ", point)
			return false
	for step in 81:
		car.glass.state.phase = PI * step / 80.0
		var way := Vector2.from_angle(car.glass.state.angle)
		for blade in blades:
			for i in 65:
				var uv := Vector2(blade[0], blade[1]) + way * lerpf(blade[2], blade[3], i / 64.0)
				var point := chart.point(uv.x, uv.y) * 1000.0
				var hit := solid.intersect_segment(point + probe, point - probe)
				samples += 1
				if hit.is_empty(): missed += 1
				else: peak = maxf(peak, point.distance_to(hit.position))
	car.glass.state.phase = 0.0
	print("%s wipers: %d samples, %d missed, maximum glass offset %.2f mm" % [label, samples, missed, peak])
	return missed == 0 and peak < 1.5


static func check_steering(car: Car, model: String) -> bool:
	# Probe the liner with the car upright and at the limits of its springs.
	# In each pose, roll the inside tyre to the point nearest the centre.
	var finish: String = {"vf5": "liner", "herio": "liner", "vf8": "trim"}.get(model, "within")
	var liner := car.body.node("body", finish)
	if not liner: return false
	var solid := TriangleMesh.new()
	var mm := Transform3D(Basis.from_scale(Vector3.ONE * 1000.0))
	if not solid.create_from_faces(mm * liner.mesh.get_faces()): return false
	var poses := [Vector3.ZERO]
	for pitch in [-.074, .074]:
		for roll in [-.095, .095]:
			for heave in [-.0028, .0028]:
				poses.append(Vector3(pitch, roll, heave))
	var smallest := INF
	var below := 0
	for hand in 2:
		var side := -1. if hand == 0 else 1.
		var key := "wheel-fl" if hand == 0 else "wheel-fr"
		var wheel := car.body.node(key, "rubber")
		if not wheel: return false
		var pivot: Array = car.sheet.parts[key].pivot
		var hub := Vector3(pivot[0], pivot[1], pivot[2])
		var tyre: PackedVector3Array = wheel.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for pose: Vector3 in poses:
			car.springs.pitch = pose.x
			car.springs.roll = pose.y
			car.springs.heave = pose.z
			car.move(0., 0., -side * .60)
			var planted := car.global_transform.affine_inverse() * wheel.global_transform
			if (planted * hub).distance_to(hub) > .0001: return false
			if -side * planted.basis.get_euler().y < .65: return false
			var local := liner.global_transform.affine_inverse() * wheel.global_transform
			var toward := Vector2(local.basis.y.x, local.basis.z.x).normalized() * -side
			var inner := local * hub
			for point in tyre:
				var radius := Vector2(point.y - hub.y, point.z - hub.z).length()
				var at := local * Vector3(point.x, hub.y + radius * toward.x, hub.z + radius * toward.y)
				if side * at.x < side * inner.x: inner = at
			var start := Vector3(hub.x, inner.y, inner.z)
			var end := Vector3(0., inner.y, inner.z)
			var hit := solid.intersect_segment(start * 1000., end * 1000.)
			if hit.is_empty():
				# The innermost point can fall below the sill at full travel.
				if pose == Vector3.ZERO: return false
				below += 1
				continue
			smallest = minf(smallest, side * (inner.x * 1000. - hit.position.x))
	car.springs.reset()
	car.move(0., 0., 0.)
	print("%s minimum lateral clearance at steering stop %.1f mm, %d of %d rays missed the liner" %
		[model, smallest, below, 2 * poses.size()])
	return smallest > 10.
