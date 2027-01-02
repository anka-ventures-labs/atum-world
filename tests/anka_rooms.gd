extends SceneTree
## Tests addons/anka_world/interior/rooms.gd on two unlike invented buildings:
##   1. Mountain Inn (two storeys with stairs, manual + auto doors, stairwell culling, eye adaptation, reach streaming)
##   2. Ferry Quay Terminal (rotated right-hand quay, locked office door, StoryGame integration + door-during-scene guard)
## Run: ~/tools/wait-memory.sh godot --headless --path . --script tests/anka_rooms.gd

const Rooms := preload("res://addons/anka_world/interior/rooms.gd")
const Ground := preload("res://addons/anka_world/walking/ground.gd")
const Walker := preload("res://addons/anka_world/walking/walker.gd")
const Boom := preload("res://addons/anka_world/camera/boom.gd")
const Sight := preload("res://addons/anka_world/camera/sight.gd")
const StoryGame := preload("res://addons/anka_world/story/story_game.gd")

var _failed := 0
var _checks := 0


func check(ok: bool, msg: String) -> void:
	_checks += 1
	if ok:
		return
	_failed += 1
	printerr("FAIL: " + msg)


func _initialize() -> void:
	_run.call_deferred()


func _inn_spec() -> Dictionary:
	return {
		"id": "mountain_inn",
		"at": [12.0, 2.0, -8.0],
		"yaw": 0.35,
		"ceiling": 2.9,
		"from_outside": 0.14,
		"inside_level": 0.22,
		"inside": [[-4.0, 0.0, 4.0, 10.0, -0.5, 6.8]],
		"stairwells": [[1.4, 3.5, 3.8, 9.6, -0.5, 6.8]],
		"anchors": {
			"porch": {"at": [0.0, 0.0, -1.5], "yaw": 0.0},
			"lobby": {"at": [0.0, 0.0, 2.2], "yaw": 0.0},
			"stair_foot": {"at": [2.6, 0.0, 8.6], "yaw": 0.0},
			"stair_top": {"at": [2.6, 3.2, 3.8], "yaw": 0.0},
			"upper_room": {"at": [-1.2, 3.2, 2.4], "yaw": 1.57},
		},
		"floors": [
			{"id": "yard", "min_x": -5.0, "max_x": 5.0, "min_z": -4.0, "max_z": 0.1, "y": 0.0, "indoor": false, "ceiling": 100.0, "storey": [-1.0, 2.4], "color": "#6a6f67"},
			{"id": "ground", "min_x": -4.0, "max_x": 4.0, "min_z": 0.0, "max_z": 10.0, "y": 0.0, "storey": [-1.0, 2.4], "color": "#7b6248"},
			{"id": "upper_landing", "min_x": -4.0, "max_x": 4.0, "min_z": 0.0, "max_z": 4.2, "y": 3.2, "storey": [2.4, 6.4], "color": "#8b7054"},
		],
		"stairs": [
			{"id": "main_stair", "bottom": [2.6, 0.0, 8.4], "top": [2.6, 3.2, 4.0], "width": 1.4, "risers": 18, "color": "#6b5038"},
		],
		"solids": [
			{"id": "front_left", "at": [-2.4, 1.4, 0.0], "size": [3.2, 2.8, 0.2], "storey": [-0.2, 2.8], "color": "#9b8c78"},
			{"id": "front_right", "at": [2.4, 1.4, 0.0], "size": [3.2, 2.8, 0.2], "storey": [-0.2, 2.8], "color": "#9b8c78"},
			{"id": "west_wall", "at": [-4.0, 3.2, 5.0], "size": [0.2, 6.4, 10.0], "color": "#8c7f6c"},
			{"id": "east_wall", "at": [4.0, 3.2, 5.0], "size": [0.2, 6.4, 10.0], "color": "#8c7f6c"},
			{"id": "back_wall", "at": [0.0, 3.2, 10.0], "size": [8.0, 6.4, 0.2], "color": "#8c7f6c"},
			{"id": "upper_divider", "at": [0.6, 4.6, 2.1], "size": [0.16, 2.8, 4.2], "storey": [3.0, 6.2], "color": "#a89c88"},
		],
		"doors": [
			{"id": "front", "at": [0.0, 1.05, 0.0], "size": [1.5, 2.1, 0.14], "open": false, "outside": true, "storey": [-0.2, 2.6], "draw": true, "color": "#583c28"},
			{"id": "inner_auto", "at": [-2.0, 1.05, 6.0], "size": [1.0, 2.1, 0.12], "open": false, "auto": true, "auto_radius": 1.6, "storey": [-0.2, 2.6], "draw": true, "color": "#6f4e37"},
		],
		"rooms": [
			{"id": "lobby", "ring": [[-4.0, 0.0], [4.0, 0.0], [4.0, 10.0], [-4.0, 10.0]], "storey": [-0.5, 2.6], "step": "step_wood", "shut": 26.0, "open": 14.0, "doors": ["front"]},
			{"id": "upper_suite", "ring": [[-4.0, 0.0], [4.0, 0.0], [4.0, 4.2], [-4.0, 4.2]], "storey": [2.6, 6.5], "step": "step_wood", "shut": 28.0, "open": 22.0, "doors": []},
		],
		"lamps": [
			{"at": [0.0, 2.5, 3.0], "range": 7.0, "energy": 1.1, "indoor": true},
			{"at": [0.0, 2.4, -0.6], "range": 5.0, "energy": 0.9, "indoor": false, "night_only": true},
		],
	}


func _quay_spec() -> Dictionary:
	return {
		"id": "ferry_quay",
		"at": [-20.0, 0.5, 14.0],
		"yaw": -1.15,
		"ceiling": 3.4,
		"inside": [[-3.0, 0.0, 3.0, 6.0, -0.5, 3.6]],
		"anchors": {
			"pier": {"at": [0.0, 0.0, -2.0], "yaw": 0.0},
			"hall": {"at": [0.0, 0.0, 2.5], "yaw": 0.0},
			"office": {"at": [2.0, 0.0, 4.5], "yaw": 0.0},
		},
		"floors": [
			{"id": "apron", "min_x": -4.0, "max_x": 4.0, "min_z": -4.0, "max_z": 0.2, "y": 0.0, "indoor": false, "ceiling": 100.0, "color": "#5f6468"},
			{"id": "hall", "min_x": -3.0, "max_x": 3.0, "min_z": 0.0, "max_z": 6.0, "y": 0.0, "color": "#7c8084"},
		],
		"solids": [
			{"id": "front_w", "at": [-1.9, 1.5, 0.0], "size": [2.2, 3.0, 0.2], "color": "#647280"},
			{"id": "front_e", "at": [1.9, 1.5, 0.0], "size": [2.2, 3.0, 0.2], "color": "#647280"},
			{"id": "side_w", "at": [-3.0, 1.5, 3.0], "size": [0.2, 3.0, 6.0], "color": "#647280"},
			{"id": "side_e", "at": [3.0, 1.5, 3.0], "size": [0.2, 3.0, 6.0], "color": "#647280"},
			{"id": "back", "at": [0.0, 1.5, 6.0], "size": [6.0, 3.0, 0.2], "color": "#647280"},
		],
		"doors": [
			{"id": "gangway", "at": [0.0, 1.1, 0.0], "size": [1.6, 2.2, 0.14], "open": false, "outside": true, "draw": true, "color": "#2f4b5e"},
			{"id": "ticket_office", "at": [2.0, 1.1, 3.4], "size": [1.0, 2.2, 0.12], "open": false, "locked": true, "draw": true, "color": "#453932"},
		],
		"rooms": [
			{"id": "waiting_hall", "ring": [[-3.0, 0.0], [3.0, 0.0], [3.0, 6.0], [-3.0, 6.0]], "step": "step_stone", "shut": 24.0, "open": 10.0, "doors": ["gangway"]},
		],
	}


func _walk_to(walker: Walker, target: Vector3, max_steps := 450, dt := 0.04) -> bool:
	for _i in max_steps:
		var flat := Vector2(target.x - walker.body.x, target.z - walker.body.z)
		if flat.length() < 0.25 and absf(walker.body.y - target.y) < 0.4:
			return true
		var yaw := atan2(-flat.x, -flat.y)
		walker.step(dt, Vector2(0.0, 1.0), yaw, 1.6)
	return Vector2(target.x - walker.body.x, target.z - walker.body.z).length() < 0.35 and absf(walker.body.y - target.y) < 0.45


func _test_mountain_inn() -> void:
	var inn := Rooms.new()
	root.add_child(inn)
	var spec := _inn_spec()
	spec.doors[1].block = true
	spec.doors[1].auto_radius = 0.35
	check(inn.open(spec, {"reach": 40.0}), "mountain inn opens with reach")
	check(not inn.drawn(), "visuals wait until eye comes within reach")
	check(inn.anchors.has("porch") and inn.anchors.has("upper_room"), "named anchors available before draw")

	var ground := Ground.new()
	var terrain := {"min_x": -40.0, "max_x": 40.0, "min_z": -40.0, "max_z": 40.0, "y": 2.0}
	ground.floors.append(terrain)
	inn.attach_to(ground)
	var porch := inn.anchor("porch")
	var lobby := inn.anchor("lobby")
	var stair_foot := inn.anchor("stair_foot")
	var stair_top := inn.anchor("stair_top")
	var upper_room := inn.anchor("upper_room")
	check(is_equal_approx(ground.floor_height_at(upper_room), upper_room.y), "loading upstairs stays above the outdoor floor")

	# Proximity streaming in & out.
	inn.step(0.05, porch + Vector3(0.0, 1.6, 0.0), porch, 1.0)
	check(inn.drawn(), "visuals mount when eye is within reach")
	inn.step(0.05, porch + Vector3(60.0, 1.6, 0.0), porch, 1.0)
	check(not inn.drawn(), "visuals unload beyond reach * 1.2")
	inn.step(0.05, porch + Vector3(0.0, 1.6, 0.0), porch, 1.0)
	check(inn.drawn(), "visuals re-mount on return")

	# Eye-from-outside adaptation & stairwell visibility.
	inn.arrive(porch + Vector3(0.0, 1.6, 0.0), porch, 1.0)
	var out_eye := inn.eye_scale
	check(out_eye < 0.5, "eye outside in bright daylight dims interior (got %.3f)" % out_eye)
	check(is_equal_approx(inn.local_level(porch + Vector3(0, 1.6, 0)), 1.0), "local_level outside is 1.0")
	check(inn.local_level(lobby + Vector3(0, 1.6, 0)) < 0.5, "local_level indoors is dimmed")
	check(inn.outside_visible(lobby + Vector3(0, 1.6, 0)), "outside visible from lobby")
	check(not inn.outside_visible(stair_foot + Vector3(0, 1.6, 0)), "outside culled inside stairwell")

	# Walker blocked by shut front door, then walks in and climbs to second storey.
	var walker := Walker.new()
	walker.setup(ground)
	walker.place(porch)
	check(not _walk_to(walker, lobby, 120), "shut front door stops walker from entering")
	check(not inn.is_inside(walker.body), "walker stays outside shut door")

	# Door refuses player toggle while a scene is running.
	inn.scene_running = true
	check(not inn.set_door_open("front", true, ground), "front door refuses toggle while scene runs")
	check(not inn.door_open("front"), "front door remains shut during scene")
	inn.scene_running = false

	# Open door, walk inside, verify doorway clearance guard (won't slam shut on body).
	var door_events := []
	inn.door_changed.connect(func(did: String, is_o: bool): door_events.append([did, is_o]))
	check(inn.set_door_open("front", true, ground), "front door opens when scene is not running")
	check(door_events.size() == 1 and door_events[0][0] == "front" and door_events[0][1] == true, "door_changed emitted")
	var door_world := inn.anchor("front")
	check(not inn.set_door_open("front", false, ground, false, door_world), "door refuses to slam shut on walker in doorway")
	for _i in 30:
		inn.step(0.05, lobby + Vector3(0.0, 1.6, 0.0), lobby, 1.0)
	check(not inn.door_open("front"), "pending close completes once walker steps clear of doorway")
	check(inn.set_door_open("front", true, ground), "re-open front door for walk-in")
	for _i in 25:
		inn.step(0.05, lobby + Vector3(0.0, 1.6, 0.0), lobby, 1.0)
	check(absf(inn.door_angle("front")) > 1.2, "hinged door leaf swings open")
	check(inn.eye_scale > 0.95, "eye adapts to full interior brightness indoors (got %.3f)" % inn.eye_scale)

	walker.place(porch)
	check(_walk_to(walker, lobby, 220), "walker enters lobby through open front door")
	check(inn.is_inside(walker.body), "walker is inside lobby")
	check(inn.room_at(walker.body).get("id", "") == "lobby", "room_at identifies ground lobby")

	# Auto door opens on proximity and shuts on leaving.
	var auto_pos := inn.anchor("inner_auto")
	inn.step(0.05, auto_pos, auto_pos, 1.0)
	check(inn.door_open("inner_auto"), "auto door opens when walker approaches")
	var edge := inn.to_world_point(Vector3(-1.45, 0.0, 6.0))
	inn.step(0.05, edge, edge, 1.0)
	check(inn.door_open("inner_auto"), "automatic door stays open while the walker overlaps the jamb")
	inn.step(0.05, lobby, lobby, 1.0)
	check(not inn.door_open("inner_auto"), "auto door shuts when walker leaves")

	# Walk to stair foot, climb up the multi-storey stairs to stair top, and verify upper storey separation.
	check(_walk_to(walker, stair_foot, 320), "walker reaches foot of stairs")
	check(_walk_to(walker, stair_top, 380), "walker climbs stairs to second storey (y=%.2f vs %.2f)" % [walker.body.y, stair_top.y])
	check(absf(walker.body.y - stair_top.y) < 0.35, "walker stands on upper storey height")
	check(inn.room_at(walker.body).get("id", "") == "upper_suite", "room_at identifies upper storey suite (not ground lobby)")

	# Upper divider wall stops walker on upper storey, but does NOT block ground floor below!
	var ground_under_divider := inn.to_world_point(Vector3(0.6, 0.0, 2.1))
	check(ground.passes(ground.blocks, inn.to_world_point(Vector3(0.0, 0.0, 2.1)), inn.to_world_point(Vector3(1.2, 0.0, 2.1)), 0.25),
		"upper storey wall does not block ground floor underneath")
	check(not ground.passes(ground.blocks, inn.to_world_point(Vector3(0.0, 3.2, 2.1)), inn.to_world_point(Vector3(1.2, 3.2, 2.1)), 0.25),
		"upper storey wall blocks walker on upper storey")
	check(upper_room.is_finite() and ground_under_divider.is_finite(), "world points finite")

	# Detach leaves the original outdoor ground.
	inn.detach_from(ground)
	check(ground.floors == [terrain] and ground.blocks.is_empty(), "detach_from removes all building floors and blocks")
	inn.close()
	inn.free()


func _test_wall_over_a_door() -> void:
	# The eye behind somebody does not go through the wall over the door, which stops nobody.
	var inside := []
	for told in [false, true]:
		var spec := {"id": "barn", "at": [0, 0, 0], "floors": [{"min_x": -4.0, "max_x": 4.0, "min_z": -5.0, "max_z": 5.0, "y": 0.0, "ceiling": 2.7}],
			"solids": [{"id": "left", "at": [-2.3, 1.0, 0], "size": [3.4, 2.0, 0.2]}, {"id": "right", "at": [2.3, 1.0, 0], "size": [3.4, 2.0, 0.2]}]}
		if told: spec.solids.append({"id": "over", "at": [0, 2.4, 0], "size": [8, 0.6, 0.2], "overhead": true})
		var barn := Rooms.new()
		check(barn.open(spec), "the barn opens")
		var ground := Ground.new()
		barn.attach_to(ground)
		check(ground.opens(Vector3(0, 0, 3), Vector3(0, 0, -3), 0.2, 0.2), "somebody goes through the barn's door")
		check(ground.overheads.size() == int(told) and ground.blocks.size() == 2, "the wall over the door is told as such")
		var boom := Boom.new()
		var frames := 0
		for i in 330:
			var focus := Vector3(0, 1.18, 2.0 - i / 60.0)
			var eye := boom.place(Sight.about(ground, focus, 4.0), focus, Vector3(0, sin(0.5), cos(0.5)), 2.6, Vector3.RIGHT, 0.2, 0.0 if i == 0 else 1.0 / 60.0)
			if absf(eye.z) < 0.1 and eye.y > 2.1: frames += 1
		inside.append(frames)
		barn.detach_from(ground)
		check(ground.overheads.is_empty() and ground.blocks.is_empty(), "the barn takes its walls along")
		barn.free()
	check(inside[0] > 0 and inside[1] == 0, "the eye goes through the wall over a door in %d frames, and with it told in %d" % inside)


func _test_shell_scene() -> void:
	# A building that is a scene: its walls over the doors count, and coming near `gently` it is not paid for in one call.
	var scene := Node3D.new()
	for row in [["Floors", "floor", Vector3(0, -0.1, 0), Vector3(8, 0.2, 8)], ["Solids", "gate", Vector3(0, 1, 0), Vector3(1, 2, 0.2)], ["Overheads", "lintel", Vector3(0, 2.4, 0), Vector3(8, 0.6, 0.2)]]:
		var group := Node3D.new()
		group.name = row[0]
		scene.add_child(group)
		group.owner = scene
		var box := MeshInstance3D.new()
		box.name = row[1]
		box.mesh = BoxMesh.new()
		box.mesh.size = row[3]
		box.position = row[2]
		if row[1] == "gate":
			box.set_meta(&"door", true)
			box.set_meta(&"anchor", "stoop")
		group.add_child(box)
		box.owner = scene
	var dir := "user://anka_shell_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(dir)
	var packed := PackedScene.new()
	packed.pack(scene)
	scene.free()
	ResourceSaver.save(packed, dir + "/mill.tscn")
	var around := GDScript.new()
	around.source_code = "extends Node3D\n"
	ResourceSaver.save(around, dir + "/around.gd")
	var mill := Rooms.new()
	root.add_child(mill)
	check(mill.open({"id": "mill", "shell": dir + "/mill.tscn", "outside": dir + "/around.gd", "reach": 50.0}), "the mill opens")
	check(mill.overheads.size() == 1 and mill.overheads["mill:lintel"].at.is_equal_approx(Vector3(0, 2.4, 0)), "the mill's wall over its door is told: %s" % mill.overheads)
	check(mill.doors.gate.anchor == "stoop", "the mill's door says where one stands before it")
	var came := [0]
	mill.came.connect(func(): came[0] += 1)
	mill.near(Vector3(0, 0, 200), true)
	var steps := []
	for i in 4: steps.append([mill.near(Vector3(0, 0, 20), true), mill.drawn(), is_instance_valid(mill.outside), came[0]])
	check(steps == [[false, false, false, 0], [true, true, false, 0], [true, true, true, 1], [false, true, true, 1]], "gently it comes a piece at a time: %s" % [steps])
	mill.near(Vector3(0, 0, 200))
	check(not mill.drawn() and mill.outside == null, "far away it goes")
	check(mill.near(Vector3(0, 0, 20)) and mill.drawn() and mill.outside != null and came[0] == 2, "and at once it comes whole")
	mill.free()
	for file in ["/mill.tscn", "/around.gd"]: DirAccess.remove_absolute(dir + file)
	DirAccess.remove_absolute(dir)


func _test_ferry_quay_and_story() -> void:
	# Standalone Ferry Quay checks (locked door, negative open checks).
	var bad := Rooms.new()
	root.add_child(bad)
	check(not bad.open("/nonexistent/building.json", {"quiet": true}), "missing building file fails cleanly")
	check(not bad.open(12345, {"quiet": true}), "invalid spec type fails cleanly")
	bad.free()

	var quay := Rooms.new()
	root.add_child(quay)
	check(quay.open(_quay_spec()), "ferry quay opens standalone")
	var g := Ground.new()
	quay.attach_to(g)
	check(not quay.set_door_open("ticket_office", true, g), "locked door refuses player open")
	check(quay.set_door_open("ticket_office", true, g, true), "locked door opens when forced by story")
	quay.detach_from(g)
	quay.close()
	quay.free()

	# StoryGame integration: building declared in place.json, walker walks in, door refuses during scene, save/restore preserves doors.
	var tmp := OS.get_user_data_dir().path_join("test_rooms_story_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(tmp.path_join("words"))
	var model := FileAccess.open(tmp.path_join("pier.gltf"), FileAccess.WRITE)
	model.store_string(JSON.stringify({"asset": {"version": "2.0"}, "nodes": [{"name": "Pier"}], "scenes": [{"nodes": [0]}], "scene": 0}))
	model.close()
	var interior := FileAccess.open(tmp.path_join("pier.json"), FileAccess.WRITE)
	interior.store_string(JSON.stringify({"schema": "anka.interior/1", "model": "pier.gltf", "blocks": {},
		"floors": [{"id": "pier", "min": [-2, -2], "max": [2, 2], "y": 3, "sound": "wood"}]}))
	interior.close()
	var pier := Rooms.new()
	root.add_child(pier)
	check(pier.open({"id": "pier", "reach": 10, "parts": [{"furnished": tmp.path_join("pier.json"), "merge_ground": true}]}), "pier opens")
	pier.attach_to(g)
	for i in 3:
		pier.near(Vector3.ZERO)
		pier.near(Vector3(30, 0, 0))
	check(pier.floors.size() == 1 and g.floors.size() == 1, "streaming furnished visuals never accumulates floors")
	pier.close()
	pier.free()
	var quay_inline := _quay_spec()
	quay_inline["at"] = [0.0, 0.0, 4.0]
	quay_inline["yaw"] = 0.0
	var manifest := {
		"root": ".", "hours_per_day": 24, "languages": ["en", "vi"],
		"language_names": {"en": "English", "vi": "Tiếng Việt"},
		"title": "game.title", "subtitle": "game.sub", "end_title": "game.done",
		"files": {
			"stops": "missions.json", "dialogues": "dialogues.json", "choices": "choices.json",
			"place": "place.json", "people": "people.json", "regard": "regard.json",
			"schedules": "schedules.json", "texts": {"en": "words/en.json", "vi": "words/vi.json"},
		},
	}
	var place_doc := {
		"latitude": 48.0, "hour": 14.0,
		"start": {"at": [0.0, 0.0, 2.2], "yaw": 0.0},
		"floors": [{"min_x": -10.0, "max_x": 10.0, "min_z": -10.0, "max_z": 16.0, "y": 0.0, "indoor": false, "ceiling": 100.0}],
		"blocks": {},
		"places": {"dock": {"at": [0.0, 0.0, 1.5], "yaw": 0.0}},
		"buildings": [quay_inline],
	}
	var people_doc := {
		"library": "",
		"player": {"id": "player", "name": "cast.p"},
		"cast": {"harbourmaster": {"name": "cast.h", "known_at_start": true}},
	}
	var missions_doc := {
		"stops": [{
			"id": "board", "name": "m.name",
			"steps": [{
				"id": "talk", "kind": "talk", "text": "m.step", "label": "m.talk",
				"mark": {"who": "harbourmaster", "place": "ferry_quay/hall"},
				"fact": "talked", "done": ["fact talked"],
			}],
			"beats": [{"at": "start", "kind": "scene", "id": "intro"}],
		}],
	}
	var dialogues_doc := {"scenes": {"intro": [{"who": "harbourmaster", "text": "d.line", "place": "dock"}]}}
	var sched_doc := {"harbourmaster": [{"from": 0, "to": 24, "place": "ferry_quay/hall"}]}
	var en := {"game.title": "Quay", "game.sub": "Sub", "game.done": "Done", "cast.p": "You", "cast.h": "Master", "m.name": "Board", "m.step": "Enter hall", "m.talk": "Talk", "d.line": "Welcome aboard."}
	var vi := {"game.title": "Bến", "game.sub": "Phụ", "game.done": "Xong", "cast.p": "Bạn", "cast.h": "Trưởng bến", "m.name": "Lên phà", "m.step": "Vào sảnh", "m.talk": "Nói", "d.line": "Chào mừng."}
	for pair in [
		["manifest.json", manifest], ["place.json", place_doc], ["people.json", people_doc],
		["missions.json", missions_doc], ["dialogues.json", dialogues_doc], ["choices.json", {}],
		["regard.json", {}], ["schedules.json", sched_doc], ["words/en.json", en], ["words/vi.json", vi],
	]:
		var f := FileAccess.open(tmp.path_join(pair[0]), FileAccess.WRITE)
		f.store_string(JSON.stringify(pair[1]))
		f.close()

	var game := StoryGame.new()
	game.data_dir = tmp
	game.saves = tmp.path_join("save")
	game.defer_start = true
	root.add_child(game)
	await process_frame
	check(game.buildings.has("ferry_quay"), "StoryGame mounts building from place.json")
	check(game.place_point("ferry_quay/hall").is_finite(), "StoryGame registers building anchor into places")
	check(game.ui.say("spot.open_door") == "Open door", "EN default door word available")
	game.loc.set_language("vi")
	check(game.ui.say("spot.open_door") == "Mở cửa", "VI default door word available")
	game.loc.set_language("en")

	game.start_new()
	await process_frame
	# Intro scene is playing now -> door toggle MUST be refused and door spot hidden!
	check(game.cinema.playing(), "intro scene runs on start_new")
	game.step_world(0.05)
	var b: Rooms = game.buildings["ferry_quay"]
	check(b.scene_running, "building knows scene is running")
	check(not b.set_door_open("gangway", true, game.ground), "door cannot be opened by player while scene runs")

	# End scene, open gangway door via StoryGame, walk into hall, save & restore!
	game.cast_host.abort_scene()
	game.presenting.cancel()
	game.step_world(0.05)
	check(not b.scene_running, "building scene_running clears when scene ends")
	game._toggle_building_door("ferry_quay", "gangway")
	check(b.door_open("gangway"), "StoryGame opens building door after scene")
	var snap := game.snapshot()
	check(snap.has("buildings") and bool(snap.buildings.ferry_quay.doors.gangway), "snapshot stores door state")
	b.set_door_open("gangway", false, game.ground, true)
	check(not b.door_open("gangway"), "door shut before restore")
	game.restore(snap)
	check(b.door_open("gangway"), "restore brings open door state back")
	check(_walk_to(game.walker, game.place_point("ferry_quay/hall"), 220), "StoryGame walker walks inside through open gangway door")
	b.set_door_open("ticket_office", true, game.ground, true)
	game.start_new()
	check(not b.door_open("ticket_office"), "New Game restores the locked office door")
	var key: String = b.doors.gangway.block_key
	b.set_door_open("gangway", false, game.ground, true)
	check(game.ground.blocks.has(key), "closed door is solid before freeing its building")
	b.free()
	game.step_world(0.05)
	check(not game.ground.blocks.has(key), "freeing a building removes its solid doors")
	check(not game.acoustics.has_rooms(), "freeing a building removes its sound boundaries")

	game.queue_free()
	await process_frame
	_remove_dir(tmp)


static func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var n := dir.get_next()
	while n != "":
		if n != "." and n != "..":
			var sub := path.path_join(n)
			if dir.current_is_dir():
				_remove_dir(sub)
			else:
				DirAccess.remove_absolute(sub)
		n = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


func _run() -> void:
	_test_mountain_inn()
	_test_wall_over_a_door()
	_test_shell_scene()
	await _test_ferry_quay_and_story()
	if _failed == 0:
		print("ANKA ROOMS OK, %d checks" % _checks)
	quit(1 if _failed > 0 else 0)
