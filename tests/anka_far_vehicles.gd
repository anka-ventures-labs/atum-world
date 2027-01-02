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
		await stretches_cull_and_shadow()
		moving_across_stretches()
		hold_let_done_across_stretches()
		richer_again()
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
			if DisplayServer.get_name() != "headless":
				var want := Distant.told([at, Color(i / 400.0, 0.5, 0.2), i % 32, 0])
				# Compatibility stores the paint in half precision. The lamp bits are exact.
				if RenderingServer.get_current_rendering_method() == "gl_compatibility":
					var half := PackedByteArray([0, 0])
					for channel in 3:
						half.encode_half(0, want[channel])
						want[channel] = half.decode_half(0)
				check(one.multimesh.get_instance_custom_data(0).is_equal_approx(want), "vehicle %d wears another paint or other lamps" % i)
			check(one.custom_aabb.size.length() < 20.0 and one.custom_aabb.grow(0.01).encloses(one.multimesh.mesh.get_aabb()), "vehicle %d has a box of %s" % [i, one.custom_aabb.size])
			check(one.layers & eye.cull_mask and one.layers & 0xFFFFF == 0, "a camera sees vehicle %d twice" % i)
		else: check(one == null or maxf(absf(at.origin.x), absf(at.origin.z)) < 135.0, "vehicle %d is too far off for the picture" % i)
	check(due > 50 and seen.size() < MANY, "%d due, %d in the picture, %d in all" % [due, seen.size(), MANY])
	var tail := 0xFFFFF & ~(Surroundings.INSIDE | Surroundings.LAYER)
	for folder in all:
		var model: Dictionary = far.models[folder]
		for list in ["rows", "mids"]:
			var cells: Array = model.parts[list].values()
			if cells.is_empty(): continue
			for cell in cells:
				var node: MultiMeshInstance3D = cell.node
				check(node.layers & eye.cull_mask == 0, "a whole batch is in the picture")
				check(node.layers & tail and node.layers & Surroundings.LAYER, "who looks back over his own tail does not see it: %d" % node.layers)
				check(node.custom_aabb.size.length() < 300.0, "a stretch box too large: %.1f" % node.custom_aabb.size.length())
			for row in model.kept[list] + model[list]:
				var fit := cells.any(func(c): return c.node.custom_aabb.encloses(row[0] * c.node.multimesh.mesh.get_aabb()))
				check(fit, "a vehicle stands outside the box of its stretch")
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
	for folder in all:
		var all_restored: bool = far.models[folder].parts.rows.values().all(func(c): return c.node.layers & eye.cull_mask != 0)
		check(far.models[folder].single.is_empty() and all_restored, "nobody is in a picture of a single car")
	for node in [far, eye]: node.free()


# How many copies of one list the engine is told to draw, in all stretches together.
static func drawn(far: Distant, folder: String, list: String) -> int:
	return far.models[folder].parts[list].values().reduce(func(sum, part): return sum + (part.node.multimesh.visible_instance_count if part.node.visible else 0), 0)


static func _in_frustum(planes: Array[Plane], box: AABB) -> bool:
	if box == AABB(): return false
	for p in planes:
		if p.distance_to(box.get_support(-p.normal)) > 0.0: return false
	return true


static func _drawn_prims(far: Distant, planes: Array[Plane]) -> int:
	var total := 0
	for folder in far.models:
		for list in ["rows", "mids"]:
			for cell in far.models[folder].parts[list].values():
				var n: int = cell.node.multimesh.visible_instance_count
				if _in_frustum(planes, cell.node.custom_aabb):
					var m: ArrayMesh = cell.node.multimesh.mesh
					var tris: int = m.surface_get_array_index_len(0) / 3 if m.surface_get_array_index_len(0) > 0 else m.surface_get_array_len(0) / 3
					total += n * tris
	return total


func stretches_cull_and_shadow() -> void:
	var all := ["res://assets/cars/model_y", "res://assets/cars/toyota_vios", "res://assets/cars/vinfast_vf7", "res://assets/cars/vinfast_vinbus"]
	var cam := Camera3D.new(); cam.far = 900.0; cam.fov = 55.0; root.add_child(cam)
	var sun := DirectionalLight3D.new(); sun.shadow_enabled = true; sun.directional_shadow_max_distance = 400.0; root.add_child(sun)
	var ground := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(200, 1400); ground.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color("6e6d6a"); ground.material_override = gm; ground.position = Vector3(0, 0, -300); root.add_child(ground)
	var far := Distant.new(); root.add_child(far)
	for f in all: far.add(f)
	var eye := Vector3(0, 2.2, 0)
	for i in 200:
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := Transform3D(Basis.IDENTITY, Vector3(side * 7.8, 0.0, -50.0 - float(i / 2) * 5.6))
		far.hold(all[i % all.size()], i)
		far.put(all[i % all.size()], at, Color.GRAY, 0, {}, at.origin.distance_to(eye) < 400.0, at.origin.distance_to(eye) > 45.0, false)
		far.done()
	# One car of each folder ahead of the eye so a single street-wide AABB cannot cull the 600 m behind.
	for i in all.size():
		far.hold(all[i], 1000 + i)
		far.put(all[i], Transform3D(Basis.IDENTITY, Vector3(-7.8, 0.0, 65.0 + i * 4.0)), Color.WHITE, 0, {}, true, true, false)
		far.done()
	far.begin()
	for i in 60:
		var lane := -1.0 if i % 2 == 0 else 1.0
		var at := Transform3D(Basis.IDENTITY, Vector3(lane * 2.4, 0.0, -50.0 - float(i / 2) * 18.0))
		far.put(all[(i + 1) % all.size()], at, Color.BLUE, 1, {}, at.origin.distance_to(eye) < 400.0, at.origin.distance_to(eye) > 45.0, false)
	far.finish()
	# Looking away from the street draws at least 80% fewer far vehicle primitives.
	cam.look_at_from_position(eye, Vector3(0, 1.8, -80))
	var along_prims := _drawn_prims(far, cam.get_frustum())
	cam.look_at_from_position(eye, Vector3(0, 1.8, 80))
	var away_prims := _drawn_prims(far, cam.get_frustum())
	check(along_prims > 100000 and away_prims <= along_prims * 0.20, "looking away must cut >=80%% primitives: along=%d away=%d (%.1f%% left)" % [along_prims, away_prims, 100.0 * away_prims / maxf(along_prims, 1)])
	var vp := root.get_viewport_rid()
	if DisplayServer.get_name() != "headless":
		far.visible = false
		cam.look_at_from_position(eye, Vector3(0, 1.8, -80))
		for _f in 3: await RenderingServer.frame_post_draw
		var empty_along := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		cam.look_at_from_position(eye, Vector3(0, 1.8, 80))
		for _f in 3: await RenderingServer.frame_post_draw
		var empty_away := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		far.visible = true
		cam.look_at_from_position(eye, Vector3(0, 1.8, -80))
		for _f in 3: await RenderingServer.frame_post_draw
		var r_along := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) - empty_along
		cam.look_at_from_position(eye, Vector3(0, 1.8, 80))
		for _f in 3: await RenderingServer.frame_post_draw
		var r_away := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) - empty_away
		check(r_along > 100000 and r_away <= r_along * 0.20, "rendered looking away must cut >=80%% primitives: along=%d away=%d" % [r_along, r_away])
	far.free()
	# Low sun behind the eye still throws the shadow of a vehicle standing behind the camera.
	var sfar := Distant.new(); root.add_child(sfar)
	var bus := "res://assets/cars/vinfast_vinbus"; sfar.add(bus)
	cam.look_at_from_position(Vector3(0, 2.2, 0), Vector3(0, 0.8, -14))
	sun.rotation_degrees = Vector3(-6, 0, 0); sun.light_energy = 2.0
	sfar.begin()
	sfar.hold(bus, 1); sfar.put(bus, Transform3D(Basis.IDENTITY, Vector3(0, 0, 24.0)), Color.RED, 0, {}, true, false, false); sfar.done()
	sfar.finish()
	var vis_cells: Array = sfar.models[bus].parts.rows.values()
	var shd_cells: Array = sfar.models[bus].parts.thrown.values()
	check(vis_cells.size() == 1 and not _in_frustum(cam.get_frustum(), vis_cells[0].node.custom_aabb), "bus behind eye must be outside camera frustum")
	check(shd_cells.size() == 1 and shd_cells[0].node.visible and shd_cells[0].node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "shadow stretch behind eye must remain active for light culling")
	check(shd_cells[0].node.custom_aabb.has_point(Vector3(0, 1.5, 24.0)), "shadow stretch box must enclose the out-of-view bus")
	if DisplayServer.get_name() != "headless":
		var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.6, 0.7, 0.85)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_energy = 0.25; cam.environment = env
		# Change only the body and its shadow. The ground shade and plates have draws of their own.
		for part in vis_cells + shd_cells: part.node.visible = false
		for _f in 3: await RenderingServer.frame_post_draw
		var lit_img := root.get_texture().get_image()
		var base_vis := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		var base_shd := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		for part in vis_cells + shd_cells: part.node.visible = true
		for _f in 3: await RenderingServer.frame_post_draw
		var shd_img := root.get_texture().get_image()
		var bus_vis := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) - base_vis
		var bus_shd := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) - base_shd
		check(bus_vis == 0 and bus_shd > 500, "behind-eye bus must draw 0 visible prims (%d) and cast >500 shadow prims (%d)" % [bus_vis, bus_shd])
		var w := lit_img.get_width(); var h := lit_img.get_height(); var drop := 0.0; var samples := 0
		for x in range(w * 3 / 8, w * 5 / 8, 8):
			for y in range(h * 6 / 10, h * 9 / 10, 8):
				drop += lit_img.get_pixel(x, y).get_luminance() - shd_img.get_pixel(x, y).get_luminance(); samples += 1
		check(drop / maxf(samples, 1) > 0.04, "road in view must receive shadow from bus behind eye (lum drop=%.4f)" % [drop / maxf(samples, 1)])
	for node in [sfar, ground, sun, cam]: node.free()


func moving_across_stretches() -> void:
	var folder := "res://assets/cars/model_y"
	var far := Distant.new(); root.add_child(far); far.add(folder)
	for i in 40:
		far.hold(folder, i)
		far.put(folder, Transform3D(Basis.IDENTITY, Vector3(7.0, 0.0, -10.0 - i * 10.0)), Color.WHITE)
		far.done()
	# First pass warms stretch cell capacities; second pass verifies every crossing writes only the moving vehicle.
	var bad_count := 0; var max_writes := 0; var been := {}
	for pass_idx in 2:
		for step in 96:
			var z := -5.0 - step * 5.0
			far.begin()
			far.put(folder, Transform3D(Basis.IDENTITY, Vector3(-2.4, 0.0, z)), Color.BLUE, 1)
			far.finish()
			var bodies := drawn(far, folder, "rows") + drawn(far, folder, "mids")
			var shades := drawn(far, folder, "thrown") + drawn(far, folder, "hulls")
			if bodies != 41 or shades != 41: bad_count += 1
			for where in far.models[folder].parts.rows: been[where] = true
			if pass_idx == 1: max_writes = maxi(max_writes, far.written)
	check(bad_count == 0, "moving car across 6 stretches must be drawn exactly once every frame (%d bad)" % bad_count)
	check(been.size() >= 6, "car must traverse at least 6 stretches (%d)" % been.size())
	check(max_writes <= 3, "crossing a stretch boundary must write only the moving car (max_writes=%d)" % max_writes)
	far.free()


func hold_let_done_across_stretches() -> void:
	var folder := "res://assets/cars/toyota_vios"
	var far := Distant.new(); root.add_child(far); far.add(folder)
	var spots := [
		Vector3(-120, 0, -240), Vector3(-120, 0, 0), Vector3(-120, 0, 240),
		Vector3(0, 0, -240), Vector3(0, 0, 0), Vector3(0, 0, 240),
		Vector3(120, 0, -240), Vector3(120, 0, 0), Vector3(120, 0, 240),
		Vector3(240, 0, -160), Vector3(-240, 0, 160), Vector3(240, 0, 160),
	]
	far.begin()
	for i in spots.size():
		far.hold(folder, i); far.put(folder, Transform3D(Basis.IDENTITY, spots[i]), Color.RED); far.done()
	far.finish()
	check(drawn(far, folder, "rows") == spots.size() and drawn(far, folder, "thrown") == spots.size(), "all 12 held cars drawn across stretches")
	var parts: Dictionary = far.models[folder].parts.rows
	check(parts.size() >= 9, "12 spread cars occupy >=9 stretches (%d)" % parts.size())
	var nodes := far.get_child_count()
	far.begin(); far.finish()
	check(far.written == 0, "quiet frame writes 0 (%d)" % far.written)
	# Re-hold id 0 into a brand new stretch: old stretch empties and hides, new stretch shows.
	far.begin()
	far.hold(folder, 0); far.put(folder, Transform3D(Basis.IDENTITY, Vector3(400, 0, 400)), Color.GREEN); far.done()
	far.finish()
	check(drawn(far, folder, "rows") == spots.size(), "re-holding across stretches keeps exact total")
	check(far.written <= 4, "re-holding one car across stretches writes only that car (%d)" % far.written)
	check(parts.size() == spots.size() and parts.values().all(func(part): return part.kept and part.node.visible), "a stretch without anybody is gone")
	# Whoever drives through a whole city leaves no nodes behind.
	for i in 100:
		far.begin()
		far.put(folder, Transform3D(Basis.IDENTITY, Vector3(0, 0, 1000 + i * 90)), Color.BLUE)
		far.finish()
		check(drawn(far, folder, "rows") == spots.size() + 1, "one drives through")
	check(far.get_child_count() <= nodes + 4, "%d draws before a long drive and %d after" % [nodes, far.get_child_count()])
	far.begin(); far.finish()
	for i in spots.size():
		far.begin(); far.let(i); far.finish()
		check(drawn(far, folder, "rows") == spots.size() - 1 - i, "let(%d) leaves %d drawn" % [i, spots.size() - 1 - i])
	far.begin(); far.finish()
	check(drawn(far, folder, "rows") == 0 and far.written == 0, "after letting all, 0 drawn and 0 written")
	far.free()


func richer_again() -> void:
	# A fleet can dress again with the same folder. Neither the old mesh nor another node should stay behind.
	var folder := "res://assets/cars/model_y"
	var far := Distant.new()
	root.add_child(far)
	far.add(folder)
	var model: Dictionary = far.models[folder]
	far.begin()
	far.hold(folder, 1)
	far.put(folder, stands(0), Color.WHITE, 0, {}, false, false, true)
	far.done()
	far.put(folder, stands(2), Color.GRAY, 0, {}, false, false, true)
	far.finish()
	far.begin()
	far.finish()
	var nodes := far.get_child_count()
	var next: ArrayMesh = model.mid.multimesh.mesh.duplicate()
	far.give(folder, next)
	check(far.get_child_count() == nodes, "giving the richer copy again leaks a node")
	check(model.parts.mids.values()[0].node.multimesh.mesh == next and model.spare.mids[0].multimesh.mesh == next, "a standing or spare stretch kept the old mesh")
	far.free()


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
