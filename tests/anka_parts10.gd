extends SceneTree
## Invented repeated impulses at stock body mounts. The flat road takes
## the released parts under Jolt. Run at 60 Hz, with -- timing for costs.
const Body := preload("res://addons/anka_world/vehicles/free_chassis.gd")
const SALOON := "res://assets/cars/volvo_s90"
const UTILITY := "res://assets/cars/defender_110"
const MODEL := "res://assets/cars/model_y"
const FRONT := Vector3(.5,.7,-2.)
const REAR := Vector3(-.58,.4,2.)
const DOOR := Vector3(-.9,.75,-.1)
var failed := false
var released := 0


func _initialize() -> void: run.call_deferred()


func check(ok: bool, label: String) -> void:
	if ok: return
	failed = true
	push_error(label)


func rig(x: float, folder: String, enabled := true) -> Body:
	var car := Body.Car.new()
	root.add_child(car)
	car.open(folder, {"throws":false, "probe":false})
	car.wear(Body.Car.Wreck.new(folder))
	car.wreck.mortal = false
	car.position = Vector3(x,0.,0.)
	var shell := Body.new()
	shell.adaptive = true
	shell.dynamics6 = true
	shell.pair_crush = true
	shell.multi_crush = true
	shell.set("assemblies", enabled)
	shell.latch_failure = folder == MODEL
	shell.collision_layer = 2
	shell.collision_mask = 1
	root.add_child(shell)
	shell.take(car, Vector3.FORWARD * 14., 2040. if folder == SALOON else 2350.)
	shell.panel_lost.connect(func(key, _piece):
		if key in ["bumper","bonnet","door-fl","exhaust-l"]: released += 1)
	return shell


func strike(shell: Body, where: Vector3, dv: Vector3) -> void:
	shell.load_panels(shell.to_global(where), shell.global_basis * dv * shell.mass)


func run() -> void:
	var probe := Body.new()
	if not "assemblies" in probe:
		probe.free()
		push_error("This chassis has no progressive mounts")
		quit(1)
		return
	check(not probe.get("assemblies"), "Changed default chassis")
	probe.free()
	var road := StaticBody3D.new()
	var floor_ := CollisionShape3D.new()
	floor_.shape = WorldBoundaryShape3D.new()
	road.add_child(floor_)
	root.add_child(road)
	if "timing" in OS.get_cmdline_user_args():
		await timing()
		quit()
		return
	var fleet := [rig(0.,MODEL), rig(12.,UTILITY), rig(24.,SALOON)]
	var y = fleet.front()
	var full_mass := {}
	for s in fleet: full_mass[s] = s.mass
	var legacy = rig(-24.,MODEL,false)
	var original: Mesh = legacy.car.body.node("body", "paint").mesh
	check(not legacy.get("mounts") and not legacy.mechanical_state().has("assemblies"), "Changed previous mode")
	check(original != y.car.body.node("body", "paint").mesh,"Changed shared source")
	for s in fleet:
		for stock in s.mounts._stock:
			var total: int = stock.mesh.surface_get_array_index_len(0)
			for child in stock.get_children(): total += child.mesh.surface_get_array_index_len(0)
			check(total == s.mounts._stock[stock].surface_get_array_index_len(0), "Lost or duplicated a triangle")
		strike(s, FRONT, Vector3.BACK)
	for i in 12: await physics_frame
	y.car.wreck.press(Vector3(.45,.62,-2.32), Vector3.BACK, 82000., {"wide":.44})
	for s in fleet:
		check(s.mounts.yielded() == 0, "Parking tap popped a panel")
		strike(s, FRONT, Vector3.BACK*7.)
	for i in 20: await physics_frame
	for s in fleet:
		check(s.mounts.yielded() == 2 and s.mounts.loose.is_empty(), "First clips failed out of order")
		check(s.mounts.joints.bonnet.angle > .1, "Bonnet never rose")
		var hanging := bytes_to_var(var_to_bytes(s.mechanical_state())) as Dictionary
		s.restore_panels([])
		s.restore_mechanical(hanging)
		check(s.mounts.joints == hanging.assemblies.joints, "Lost a hinge on restore")
		strike(s, FRONT, Vector3.BACK*13.)
	for i in 24: await physics_frame
	for s in fleet:
		check(s.mounts.loose.has("bumper") and s.mounts.loose.has("bonnet"), "Fresh strike did not tear remaining clips")
		strike(s, REAR, Vector3.FORWARD*6.)
	var bonnet: RigidBody3D = y.mounts.loose.bonnet
	var skin: ShaderMaterial = bonnet.get_child(1).material_override
	var frozen: Texture3D = skin.get_shader_parameter("bent_grid")
	y.car.wreck.press(Vector3(-.51,.64,-2.31), Vector3.BACK, 72000., {"wide":.4})
	check(frozen and frozen != y.car.wreck._picture and frozen == skin.get_shader_parameter("bent_grid"), "New dent reached a released panel")
	strike(y, DOOR, Vector3.RIGHT*3.)
	for i in 16: await physics_frame
	check(y.dangling.has("door-fl"), "Door latch held")
	for s in fleet:
		check(s.mounts.joints.has("exhaust-l") == (s != y), "Wrong first hanger or fabricated an exhaust")
		strike(s, REAR, Vector3.FORWARD*7.)
	for i in 3:
		strike(y, DOOR, Vector3.RIGHT*3.7)
		for j in 14: await physics_frame
		if i == 0: check(y.dangling.has("door-fl"), "One moderate hit tore the hinge")
	check(y.mounts.loose.has("door-fl") and not y.dangling.has("door-fl"), "Repeated hits did not tear the hinge")
	y.mechanics.impact(y, y.wheels["wheel-fr"].at, Vector3.BACK, 550000.)
	for i in 3: await physics_frame
	check(y.mechanics.loose.has("wheel-fr"), "No simultaneous wheel loss")
	for s in fleet:
		print(s.car.wreck.folder.get_file(), " released ", s.panels(), " chassis kg ", s.mass)
		var parts := 0.
		for piece in s.mounts.loose.values(): parts += piece.mass
		var hubs := 0.
		for wheel in s.mechanics.loose.values(): hubs += wheel.mass
		check(parts == (56. if s == y else 29.), "Wrong released panel masses")
		check(is_equal_approx(s.mass + parts + hubs, full_mass[s]), "Lost or gained total mass")
		check(s.mounts.loose.has("exhaust-l") == (s != y), "Wrong exhaust released")
		check(not s.mounts.loose.has("exhaust-r"), "Other corner released")
		var snapshot := bytes_to_var(var_to_bytes(s.mechanical_state())) as Dictionary
		var names: Array = s.panels()
		var dent: Dictionary = s.car.wreck.state()
		var calls := released
		s.car.wreck.heal()
		check(s.mounts.loose.is_empty() and s.panels().is_empty(), "Repair failed")
		check(is_equal_approx(s.mass, full_mass[s]), "Wrong repair mass")
		s.car.wreck.restore(dent)
		s.restore_panels(names)
		check(s.panels() == names and not s.mounts._pieces.bonnet[0].visible, "Visibility-only restore failed")
		check(is_equal_approx(s.mass + parts, full_mass[s]), "Missing panels kept their mass")
		s.restore_mechanical(s.mechanical_state())
		check(is_equal_approx(s.mass + parts, full_mass[s]), "Missing panel mass returned without repair")
		for i in 2:
			s.restore_mechanical(snapshot)
			check(is_equal_approx(s.mass + parts + hubs, full_mass[s]), "Mass drift on reload")
		check(s.mounts.loose.size() == names.size() and calls == released, "Restored wrong count or replayed release")
		for key in s.mounts.loose:
			var part: RigidBody3D = s.mounts.loose[key]
			var saved: Array = snapshot.assemblies.loose[key]
			check(part.global_transform.is_equal_approx(saved[0]), "Lost rigid pose")
			check(part.get_child(0).shape.points == saved[3], "Lost original hull")
			check(s in part.get_collision_exceptions() and part.collision_mask == s.collision_mask, "Bad collision filters")
	for i in 120: await physics_frame
	check(released == 9, "Duplicate or missing signals")
	for s in fleet:
		for part in s.mounts.loose.values():
			check(part.position.is_finite() and part.position.y > -.1 and part.position.y < 1., "Did not settle on the road")
		s.car.wreck.heal()
		s.car.wreck.heal()
		s.retire_mechanics()
		check(is_equal_approx(s.mass, full_mass[s]), "Mass drift on repeated reset")
		s.queue_free()
	for i in 2: await physics_frame
	check(not is_instance_valid(bonnet), "Leaked a loose part")
	check(original == legacy.car.body.node("body", "paint").mesh, "Mutated another instance")
	print("ANKA PARTS10 ", "FAILED" if failed else "OK")
	quit(int(failed))


func timing() -> void:
	var held := []
	for folder in [MODEL, UTILITY, SALOON]: held.append(Body.Car.kept(folder))
	for enabled in [false,true,true,false,false,true,true,false]:
		var t := Time.get_ticks_usec()
		var fleet := [rig(0.,MODEL,enabled),rig(12.,UTILITY,enabled),rig(24.,SALOON,enabled)]
		var setup := Time.get_ticks_usec() - t
		for i in 10: await physics_frame
		for s in fleet: strike(s, FRONT, Vector3.BACK*8.)
		var times := PackedInt64Array()
		for i in 180:
			t = Time.get_ticks_usec()
			await physics_frame
			times.append(Time.get_ticks_usec()-t)
		times.sort()
		print("parts=", enabled, " setup ", setup, " us, median ", times[90], " us, p95 ", times[170], " us")
		for s in fleet:
			s.queue_free()
			s.car.queue_free()
		for i in 3: await physics_frame
