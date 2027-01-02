extends SceneTree
# Far vehicles and the picture that paint mirrors: everybody in it stands there alone, in a box of the right size, and the batches for the eye know how far they reach.
# godot --headless --path . --script tests/anka_far_vehicles.gd       (with a window also their paint and lamps)
# With a window, the same invented street is timed, or taken as a chrome ball mirrors it:
# godot --path . --resolution 1600x900 --disable-vsync --script tests/anka_far_vehicles.gd -- time | picture FILE.png

const Distant := preload("res://addons/anka_world/vehicles/distant.gd")
const Fleet := preload("res://addons/anka_world/streets/fleet.gd")
const Surroundings := preload("res://addons/anka_world/surroundings.gd")
const MANY := 340
const EVERY := 16
var failed := 0
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	failed += 1
	print("FAIL ", what)


func _initialize() -> void: run.call_deferred(OS.get_cmdline_user_args())


func run(args: PackedStringArray) -> void:
	if args.is_empty():
		tested()
		if failed == 0: print("ANKA FAR VEHICLES OK: %d checks" % checks)
		quit(mini(failed, 1))
	else: shown(args)


func folders() -> Array:
	var out := []
	for shelf in ["cars", "bikes"]:
		for name in DirAccess.get_directories_at("res://assets/" + shelf):
			var folder := "res://assets/%s/%s" % [shelf, name]
			if FileAccess.file_exists(folder.path_join("far.glb.bin")) and Distant.Folder.wrong(folder) == "": out.append(folder)
	return out


# Two streets that cross, 1.2 km each, with both sides full.
func stands(i: int) -> Transform3D:
	var along := (i / 4) * 14.0 - MANY / 4 * 7.0
	var side := 3.0 if i % 2 else -3.0
	return Transform3D(Basis(), Vector3(side, 0, along)) if i % 4 < 2 else Transform3D(Basis(Vector3.UP, PI / 2), Vector3(along, 0, side))


func tested() -> void:
	var all := folders().slice(0, 3)
	check(all.size() == 3, "%d folders with a far copy" % all.size())
	var eye := Surroundings.new()
	root.add_child(eye)
	eye.share(14.0, 110.0, 5.0)
	var far := Distant.new()
	root.add_child(far)
	check(far.add(all[0]), "the first folder")
	far.picture = eye
	for folder in all: far.add(folder)
	var street := func(push: float) -> void:
		far.begin()
		for i in range(MANY / 2, MANY): far.put(all[i % 3], stands(i).translated(Vector3(push, 0, 0)), Color(i / 400.0, 0.5, 0.2), i % 32, {}, true, false, i % 7 == 0)
		far.finish()
	for i in MANY / 2:
		far.hold(all[i % 3], i)
		far.put(all[i % 3], stands(i), Color(i / 400.0, 0.5, 0.2), i % 32, {}, true, false, i % 7 == 0)
		far.done()
	street.call(0.0)
	var where := func() -> Dictionary:
		var out := {}
		for folder in all:
			for one in far.models[folder].single:
				if one.visible: out[[folder, one.global_transform.origin.snapped(Vector3.ONE * 0.01)]] = one
		return out
	var seen: Dictionary = where.call()
	var due := 0
	for i in MANY:
		var at := stands(i)
		var one = seen.get([all[i % 3], at.origin.snapped(Vector3.ONE * 0.01)])
		if maxf(absf(at.origin.x), absf(at.origin.z)) < 110.0:
			due += 1
			check(one != null, "vehicle %d is not in the picture" % i)
			if one == null: continue
			check(one.global_basis.is_equal_approx(at.basis), "vehicle %d is turned" % i)
			# Without a window Godot keeps no such numbers.
			if DisplayServer.get_name() != "headless": check(one.multimesh.get_instance_custom_data(0).is_equal_approx(Distant.told([at, Color(i / 400.0, 0.5, 0.2), i % 32, 0])), "vehicle %d wears another paint or other lamps" % i)
			check(one.custom_aabb.size.length() < 20.0 and one.custom_aabb.grow(0.01).encloses(one.multimesh.mesh.get_aabb()), "vehicle %d has a box of %s" % [i, one.custom_aabb.size])
			check(one.layers & eye.cull_mask and one.layers & 0xFFFFF == 0, "a camera sees vehicle %d twice" % i)
		else: check(one == null or maxf(absf(at.origin.x), absf(at.origin.z)) < 135.0, "vehicle %d is too far off for the picture" % i)
	check(due > 50 and seen.size() < MANY, "%d due, %d in the picture, %d in all" % [due, seen.size(), MANY])
	var tail := 0xFFFFF & ~(Surroundings.INSIDE | Surroundings.LAYER)
	for folder in all:
		var model: Dictionary = far.models[folder]
		for pair in [[model.node, model.kept.rows + model.rows], [model.mid, model.kept.mids + model.mids]]:
			if pair[0] == null: continue
			var node: MultiMeshInstance3D = pair[0]
			check(node.layers & eye.cull_mask == 0, "a whole batch is in the picture")
			check(node.layers & tail and node.layers & Surroundings.LAYER, "who looks back over his own tail does not see it: %d" % node.layers)
			if pair[1].is_empty(): continue
			check(node.custom_aabb.size.length() < 2500.0, "a batch as large as the world")
			for row in pair[1]: check(node.custom_aabb.encloses(row[0] * node.multimesh.mesh.get_aabb()), "a vehicle stands outside the box of its batch")
	# Until the picture is there they follow. Then they rest, and for the next one they are where they should be.
	street.call(3.0)
	var moved := func(push: float) -> bool: return where.call().has([all[(MANY / 2) % 3], stands(MANY / 2).translated(Vector3(push, 0, 0)).origin.snapped(Vector3.ONE * 0.01)])
	check(moved.call(3.0), "who moves is not followed")
	while not eye.whole(): eye._went_on()
	street.call(6.0)
	check(moved.call(3.0), "written although no picture is due")
	eye.about(Vector3(30, 2, 0), 1.0)
	street.call(9.0)
	check(moved.call(9.0), "the next picture has them where they were")
	# Without such a picture the batches are in those that single cars take.
	far.picture = null
	for folder in all: check(far.models[folder].single.is_empty() and far.models[folder].node.layers & eye.cull_mask, "nobody is in a picture of a single car")
	for node in [far, eye]: node.free()


func shown(args: PackedStringArray) -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.far = 900.0
	var env := Environment.new()
	camera.environment = env
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-39, -31, 0)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(1400, 1400)
	ground.material_override = StandardMaterial3D.new()
	ground.material_override.albedo_color = Color("696765")
	root.add_child(ground)
	var mirror := Surroundings.new()
	root.add_child(mirror)
	mirror.share(14.0, 110.0, 5.0)
	var all := folders()
	var fleet := Fleet.new()
	root.add_child(fleet)
	fleet.near = 0.01
	fleet.most = 1
	fleet.mirror = mirror
	fleet.dress(all.map(func(folder): return {"folder": folder, "paints": ["#8a3020", "#d0d2d4", "#20406a"]}))
	fleet.prepare()
	var rows := range(MANY).map(func(i): return {"id": i, "model": i % all.size(), "at": stands(i), "v": 8.0 if i % 2 else 0.0})
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	ball.mesh.radius = 1.6
	ball.mesh.height = 3.2
	ball.material_override = StandardMaterial3D.new()
	ball.material_override.metallic = 1.0
	ball.material_override.roughness = 0.03
	ball.layers = Surroundings.LAYER
	ball.position = Vector3(0, 2.4, 0)
	root.add_child(ball)
	var timing := args[0] == "time"
	# Most of the town is behind the eye for one half of the time.
	var around := [Vector3(0, 2.2, 7.5), Vector3(0, 2.2, 560)] if timing else [Vector3(0, 2.6, 5.5)]
	for spot: Vector3 in around:
		camera.look_at_from_position(spot, Vector3(0, 2.2, 0) if spot.z < 100 else spot + Vector3.BACK)
		var plain := []
		var burst := []
		var script := []
		var last := Time.get_ticks_usec()
		for frame in 60 + EVERY * 40 if timing else 90:
			for i in rows.size(): if i % 2 and timing: rows[i].at = stands(i).translated_local(Vector3(0, 0, -fmod(frame * 0.13, 14.0)))
			var from := Time.get_ticks_usec()
			fleet.show_rows(rows, 1.0 / 60, 1.0 / 60, camera)
			mirror._spots.clear()
			mirror.about(Vector3(0, 2.4, 0) + (Vector3(5.1, 0, 0) if timing and frame / EVERY % 2 else Vector3.ZERO), 1.0)
			script.append(Time.get_ticks_usec() - from)
			await process_frame
			var now := Time.get_ticks_usec()
			# The sides are drawn in one of the three frames after the picture was asked for.
			if frame >= 60: (burst if (frame - 60 + 60 % EVERY) % EVERY < 4 else plain).append((now - last) / 1000.0)
			last = now
		if timing:
			plain.sort()
			script.sort()
			var peaks := []
			for i in range(0, burst.size() - 3, 4): peaks.append(burst.slice(i, i + 4).max())
			peaks.sort()
			print("eye %s: frame %.2f ms, with a new picture %.2f ms, script %.2f ms" % [spot, plain[plain.size() / 2], peaks[peaks.size() / 2], script[script.size() / 2] / 1000.0])
		else: root.get_texture().get_image().save_png(args[1])
	quit()
