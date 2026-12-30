extends SceneTree
## Synthetic strikes, a frame crush and a blast against different glass layouts.
## Add -- timing for alternating old/new strike costs with warm meshes.
const Car := preload("res://addons/anka_world/vehicles/car.gd")
const CARS := ["model_y", "defender_110", "volvo_s90"]
var failed := false


func check(ok: bool, label: String) -> void:
	if ok: return
	failed = true
	push_error(label)


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var probe = Car.new()
	if not "layered_glass" in probe:
		probe.free()
		push_error("Missing laminated windscreen option")
		quit(1)
		return
	check(not probe.get("layered_glass"), "Opt-in became default")
	probe.free()
	for key in CARS:
		var folder: String = "res://assets/cars/" + key
		var car = Car.new()
		root.add_child(car)
		car.set("layered_glass", true)
		car.open(folder, {"throws": false, "probe": false})
		car.wear(Car.Wreck.new(folder))
		var panes: Array = car.wreck.form.panes
		var screen: Dictionary = panes.filter(func(p): return p.what == "laminated" and p.box.get_center().z < -.3)[0]
		var side: Dictionary = panes.filter(func(p): return p.what == "tempered" and p.box.get_center().x < -.45 and p.box.get_center().z < .2 and p.box.size.y > .28)[0]
		if "timing" in OS.get_cmdline_user_args():
			await timing(car, folder, screen.box.get_center(), side.box.get_center())
		else:
			exercise(car, screen, side)
		car.free()
	if not failed: print("ANKA GLASS10 OK")
	quit(int(failed))


func hit(car, point: Vector3, energy: float) -> void:
	car.wreck.hit({"kind":"blunt", "energy":energy, "at":car.to_global(point), "way":car.global_basis.z}, car.global_transform)


func exercise(car, screen: Dictionary, side: Dictionary) -> void:
	var glass = car.glazing
	var wreck = car.wreck
	var mat: ShaderMaterial = car.body.finishes[screen.finish]
	car.position = Vector3(2., .4, -4.)
	car.rotation.y = .62
	var p: Vector3 = screen.box.get_center() + Vector3(.13, 0., 0.)
	hit(car, p, 1.)
	check(wreck.whole() and not glass.bursts, "Soft tap broke glass")
	hit(car, p, 60.)
	var small: float = wreck.cracks[0].w
	hit(car, p, 860.)
	check(glass.stars == 1 and wreck.cracks[0].w > small, "Second strike did not extend a star")
	hit(car, p - Vector3.RIGHT * .31, 230.)
	var runs: PackedVector4Array = mat.get_shader_parameter("crack")
	check(glass.stars == 2 and mat.get_shader_parameter("cracks") == 2, "Separate stars lost")
	check(Vector3(runs[0].x, runs[0].y, runs[0].z).is_equal_approx(p), "World to body transform lost")
	check(glass.bursts == 0 and wreck.gone.is_empty(), "Laminated pane burst")
	var body := RigidBody3D.new()
	root.add_child(body)
	body.global_transform = car.global_transform
	# The chassis has moved. Pair loads can break a window before
	# free_chassis has updated the car mesh for this physics step.
	body.position += Vector3(.38, .19, -.57)
	body.rotation.y += .29
	body.linear_velocity = Vector3(-11., 0., 7.)
	glass.carrier = body
	hit(car, side.box.get_center(), 200.)
	hit(car, side.box.get_center(), 500.)
	check(glass.broken_count == 1 and glass.bursts == 1, "One pane must spray exactly once")
	var chips = glass._chips
	var cloud: MultiMeshInstance3D = chips._heaps[0]
	var instances := cloud.multimesh
	check(instances.visible_instance_count > 40 and instances.visible_instance_count <= 700, "Unbounded or absent pieces")
	# The headless dummy renderer discards per-instance transforms and
	# custom data. Also run with -- gpu under a real rendering backend.
	var born: Vector3 = body.to_global(side.box.get_center())
	var flown: Vector3 = born + body.linear_velocity * 1.6
	var expected := AABB(born, Vector3.ZERO).expand(flown).grow(12.)
	check(cloud.custom_aabb.is_equal_approx(expected), "Culling lost launch position or carrier velocity")
	if "gpu" in OS.get_cmdline_user_args():
		for i in instances.visible_instance_count:
			var at: Vector3 = body.to_local(instances.get_instance_transform(i).origin)
			if not side.box.grow(.004).has_point(at):
				check(false, "Chip born outside side pane")
				break
		var v := instances.get_instance_custom_data(0)
		check(Vector3(v.r, v.g, v.b).distance_to(body.linear_velocity) < 8., "Lost incoming velocity")
	car._place(.05)
	check(is_zero_approx(cloud.material_override.get_shader_parameter("since")), "Fresh burst advanced during its birth step")
	car._place(.05)
	check(is_equal_approx(cloud.material_override.get_shader_parameter("since"), .05), "Burst did not advance")
	var saved: Dictionary = bytes_to_var(var_to_bytes(wreck.state()))
	wreck.restore(saved)
	check(glass.broken_count == 1 and not glass.bursts and not glass._chips, "Restore replayed a spray or lost a hole")
	check(mat.get_shader_parameter("crack") == runs and glass.stars == 2, "Crack paths changed on load")
	wreck.heal()
	check(wreck.whole() and not glass.broken_count and not glass.stars and mat.get_shader_parameter("cracks") == 0, "Repair left glass damage")
	wreck.press(Vector3(.44,.60,-2.25), Vector3.BACK, 350000., {"wide":.66, "low":.16, "high":.99, "plastic":true})
	check(glass.stars >= 1, "Crush left no windshield strain")
	wreck.heal()
	var from: Vector3 = screen.box.get_center() + screen.normal * 2.
	wreck.hit({"kind":"blast", "way":-screen.normal, "at":from, "energy":100., "share":.99, "push":1.}, Transform3D.IDENTITY)
	check(glass.stars >= 1 and not wreck.gone.has(wreck.form.panes.find(screen)), "Blast removed the laminate")
	print(wreck.folder.get_file(), " hit sample ", instances.visible_instance_count, " chips, blast ", glass.broken_count, " burst panes, ", glass.stars, " stars")
	wreck.heal()
	var panes := 0
	for i in wreck.form.panes.size():
		if wreck.form.panes[i].what != "tempered": continue
		wreck._lose(i, {"broke":[]})
		panes += 1
	wreck.changed.emit()
	check(glass.bursts == panes and glass.broken_count == panes, "Unmatched glass triangles")
	check(glass._chips._heaps.size() == mini(10, panes), "Unexpected retained shard budget")
	if side.finish == "pane-l":
		wreck.heal()
		car.body.window(side.finish, .5)
		hit(car, side.box.get_center(), 400.)
		var lowered: int = glass._chips._heaps[0].multimesh.visible_instance_count
		check(lowered > 0 and lowered < instances.visible_instance_count, "Hidden glass still emitted pieces")
		wreck.heal()
		car.body.window(side.finish, 1.)
		hit(car, side.box.get_center(), 400.)
		check(not glass.bursts, "Fully lowered glass sprayed from inside the door")
		car.body.window(side.finish, 0.)
	# Attack all lamp and window indices. Flat panes have no box volume
	# but must still get a shader slot before small lamp shards.
	saved.gone = []
	for i in wreck.form.panes.size():
		if wreck.form.panes[i].what != "laminated": saved.gone.append(i)
	wreck.restore(saved)
	var removed: PackedVector3Array = mat.get_shader_parameter("gone_at")
	for pane in wreck.form.panes:
		if pane.what == "tempered":
			check(removed.has(pane.box.get_center()), "A lamp displaced a broken side pane")
	car.wear(null)
	check(not car.glazing and not mat.get_shader_parameter("flat_pane"), "Detached glass left a live effect")
	car.set("layered_glass", false)
	car.wear(wreck)
	check(not car.glazing and not mat.get_shader_parameter("flat_pane"), "Option persisted across wearers")
	body.free()


func timing(car, folder: String, screen: Vector3, side: Vector3) -> void:
	var cost := [[], []]
	for i in 18:
		for j in 2:
			var mode := (i + j) % 2
			car.set("layered_glass", bool(mode))
			car.wear(Car.Wreck.new(folder))
			var begin := Time.get_ticks_usec()
			hit(car, screen, 860.)
			hit(car, side, 400.)
			if i >= 2: cost[mode].append(Time.get_ticks_usec() - begin)
			car.wreck.heal()
		await process_frame
	for samples in cost: samples.sort()
	for i in 2:
		print(folder.get_file(), " layered=", bool(i), " min/median/max us ", cost[i][0], "/", cost[i][8], "/", cost[i][15])
