extends SceneTree
## Headless verification of `addons/anka_world/place/mounted.gd` on invented places
## (`harbor_slate` and `hill_cedar`, neither Ocean Park nor California).
## Driven by `tests/mounted_place.py` (which also injects faults to verify every check fails).

const Mounted := preload("res://addons/anka_world/place/mounted.gd")
const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Walker := preload("res://addons/anka_world/walking/walker.gd")
const StoryGame := preload("res://addons/anka_world/story/story_game.gd")

var failed := 0


func expect(ok: bool, msg: String) -> void:
	if ok: return
	failed += 1
	push_error("FAIL: " + msg)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0] if args.size() > 0 else "main"
	if mode == "bad_data":
		_test_bad_data()
		if failed == 0: print("ANKA MOUNTED BAD DATA OK")
		quit(1 if failed else 0)
		return

	await _test_present_absent_and_catalog()
	await _test_disable_and_replace()
	await _test_side_by_side()
	await _test_teardown_and_restand_no_leaks()
	await _test_walker_ground_and_landmark_solid()
	var story := StoryGame.new()
	story.data_dir = "res://data"
	story.defer_start = true
	root.add_child(story)
	expect(story.rig == null, "mounted story should respect the disabled rig")
	story.step_world(0.05)
	expect(story.mounted != null and story.buildings.has("office"), "mounted story lost its building")
	expect(story.place_point("office/desk").is_finite(), "mounted story lost its mission anchor")
	story.start_new()
	var now := story.clock.total_hours()
	story.step_world(0.05)
	expect(story.clock.total_hours() > now, "disabling the lighting rig froze the story clock")
	story.free()
	await process_frame

	if failed == 0: print("ANKA MOUNTED PLACE OK")
	quit(1 if failed else 0)


func _test_present_absent_and_catalog() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	var world := Mounted.new()
	root.add_child(world)
	var ok := world.stand("harbor_slate", {"camera": cam, "immediate": true})
	expect(ok, "harbor_slate failed to stand")
	expect(world.ready_to_show() and world.progress() >= 1.0, "progress() did not reach 1.0")
	expect(world.stage() == "ready", "stage() expected 'ready', got '%s'" % world.stage())

	# Parts with data in harbor_slate must stand.
	for present in ["rig", "ground", "landmarks", "porches", "furniture", "lamps", "far_country"]:
		expect(world.part(present) != null, "expected part '%s' to stand" % present)
	# Parts with no data in harbor_slate must stand nothing.
	for absent in ["town", "finish", "water", "shore", "corridor", "road", "fences", "shopfronts"]:
		expect(world.part(absent) == null, "expected absent part '%s' to be null" % absent)

	# Catalog, views, hulls and facts overlay.
	expect(world.views().size() == 2, "expected 2 views, got %d" % world.views().size())
	expect(world.place_at("ferry_slip").has("at"), "named stop 'ferry_slip' missing")
	expect(world.place_at("harbor-day").has("at"), "named view 'harbor-day' missing")
	expect(world.hulls().landmarks.has("slate_obelisk"), "hulls().landmarks missing slate_obelisk")
	expect(is_equal_approx(world.clock.latitude, 58.4), "latitude mismatch")

	# Step day, evening and night cleanly.
	world.light(true, 10.0)
	world.step(0.05, Vector3(0.0, 1.7, 12.0))
	world.light(true, 18.5)
	world.step(0.05, Vector3(0.0, 1.7, 12.0))
	world.light(true, 22.0)
	world.step(0.05, Vector3(0.0, 1.7, 12.0))
	await process_frame

	world.teardown()
	root.remove_child(world)
	world.free()
	root.remove_child(cam)
	cam.free()


func _test_disable_and_replace() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	var world := Mounted.new()
	root.add_child(world)

	var custom := Node3D.new()
	custom.name = "CustomLandmarks"
	var ok := world.stand("harbor_slate", {
		"camera": cam,
		"immediate": true,
		"facts": {"hour": 21.5},
		"parts": {
			"lamps": false,
			"far_country": false,
			"landmarks": custom,
		},
	})
	expect(ok, "harbor_slate failed with disabled/replaced parts")
	expect(is_equal_approx(world.clock.hour, 21.5), "facts overlay did not override hour")
	expect(world.part("lamps") == null, "lamps should be disabled")
	expect(world.part("far_country") == null, "far_country should be disabled")
	expect(world.part("landmarks") == custom, "landmarks should be replaced by custom node")
	expect(custom.get_parent() == world, "custom replacement node not parented to Mounted")
	expect(world.landmarks == null, "default Landmarks should not be built when replaced")
	await process_frame

	world.teardown()
	root.remove_child(world)
	world.free()
	root.remove_child(cam)
	cam.free()


func _test_side_by_side() -> void:
	var rig := Rig.new()
	root.add_child(rig)
	rig.setup({"distance": 1.0, "even_sky": true, "atmosphere": {"aerosol_depth": 0.1}})
	var cam := Camera3D.new()
	root.add_child(cam)

	var a := Mounted.new()
	var b := Mounted.new()
	root.add_child(a)
	root.add_child(b)
	expect(a.stand("harbor_slate", {"rig": rig, "camera": cam, "immediate": true}), "place A failed to stand")
	expect(b.stand("hill_cedar", {"rig": rig, "camera": cam, "offset": Vector3(200.0, 0.0, 0.0), "immediate": true}), "place B failed to stand")
	expect(a.position == Vector3.ZERO and b.position == Vector3(200.0, 0.0, 0.0), "side-by-side offset mismatch")
	expect(a.landmarks != null and b.landmarks != null and a.landmarks != b.landmarks, "side-by-side landmarks collided")
	expect(b.part("lamps") == null and b.part("far_country") == null, "hill_cedar should have no lamps or far_country")
	expect(b.start_pose().at.x > 190.0, "place B start_pose did not include offset")

	a.step(0.05, Vector3(0.0, 1.7, 12.0))
	b.step(0.05, Vector3(200.0, 1.7, 8.0))
	await process_frame

	# Tear down B; A and shared rig must remain healthy.
	b.teardown()
	root.remove_child(b)
	b.free()
	expect(is_instance_valid(rig) and rig.get_parent() == root, "shared rig was disturbed by teardown of B")
	expect(a.ready_to_show() and is_instance_valid(a.landmarks), "place A disturbed by teardown of B")
	a.step(0.05, Vector3(0.0, 1.7, 12.0))

	a.teardown()
	root.remove_child(a)
	a.free()
	root.remove_child(cam)
	cam.free()
	root.remove_child(rig)
	rig.free()


func _test_teardown_and_restand_no_leaks() -> void:
	await process_frame
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var cam := Camera3D.new()
	root.add_child(cam)
	var world := Mounted.new()
	root.add_child(world)
	for cycle in 2:
		expect(world.stand("harbor_slate", {"camera": cam, "immediate": true}), "re-stand cycle %d failed" % cycle)
		for _f in 3:
			world.step(0.03, Vector3(0.0, 1.7, 12.0))
			await process_frame
		world.teardown()
		expect(world.get_child_count() == 0, "Mounted kept %d children after teardown" % world.get_child_count())
		expect(world.active_parts().is_empty(), "active_parts() not empty after teardown")
		await process_frame
	root.remove_child(world)
	world.free()
	root.remove_child(cam)
	cam.free()
	await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	expect(after <= before, "orphan node leak after teardown/re-stand: before=%d after=%d" % [before, after])


func _test_walker_ground_and_landmark_solid() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	var world := Mounted.new()
	root.add_child(world)
	expect(world.stand("harbor_slate", {"camera": cam, "immediate": true}), "harbor_slate failed for walker test")

	var walker := Walker.new()
	walker.setup(world.ground())
	# Place walker 5 m south of slate_obelisk (at x=10, z=5, size 2.4x7x2.4 -> south face at z=6.2).
	walker.place(Vector3(10.0, 0.0, 10.0))
	expect(absf(walker.body.y) < 0.05, "walker did not stand on quay floor (y=%.3f)" % walker.body.y)

	# Walk north straight toward slate_obelisk for 4 seconds.
	for _i in 120:
		walker.step(1.0 / 30.0, Vector2(0.0, 1.0), 0.0, 2.5)
	expect(walker.body.z < 9.0, "walker failed to move across open quay (z=%.3f)" % walker.body.z)
	expect(walker.body.z >= 6.1, "walker passed through slate_obelisk landmark solid (z=%.3f)" % walker.body.z)

	# Also verify standing on open floor away from the obelisk reaches z=5.0 freely.
	walker.place(Vector3(2.0, 0.0, 10.0))
	for _i in 120:
		walker.step(1.0 / 30.0, Vector2(0.0, 1.0), 0.0, 2.5)
	expect(walker.body.z < 4.5, "walker blocked on open floor (z=%.3f)" % walker.body.z)

	world.teardown()
	root.remove_child(world)
	world.free()
	root.remove_child(cam)
	cam.free()


func _test_bad_data() -> void:
	var world := Mounted.new()
	root.add_child(world)
	expect(not world.stand("no_such_place"), "missing place should be refused")
	expect(not world.stand("bad_format"), "invalid manifest format should be refused")
	expect(not world.stand("bad_id"), "manifest id mismatch should be refused")
	expect(not world.stand("needs_more"), "a place whose shared folders are missing should be refused")
	expect(not world.stand("bad_shared"), "a malformed shared folder should be refused")
	expect(not world.stand("bad_json"), "malformed place.json should be refused")
	expect(not world.stand("harbor_slate", {"parts": {"bogus_part": false}}), "unknown part name should be refused")
	expect(not world.stand("harbor_slate", {"quality": "ultra"}), "unknown quality should be refused")
	world.teardown()
	root.remove_child(world)
	world.free()
