extends SceneTree
# Real library actor on invented parts. The visitor, its obstacle and the camera
# share a local frame. The ground callback and the bones are read in world space.
const Fixture := preload("person_fixture.gd")
const Visitors := preload("res://addons/anka_world/people/visitors.gd")
const Ground := preload("res://addons/anka_world/walking/ground.gd")
const HALF := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)

var failed := false


func check(ok: bool, what: String) -> void:
	if ok: return
	failed = true
	push_error(what)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for size in Fixture.SIZES:
		var book := Fixture.new(size)
		var actor := book.person({"like": "guest"})
		root.add_child(actor)
		actor.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		actor.play("Walk", 0.0)
		actor.player.advance(0.25)
		await process_frame
		var rig := actor.rig
		var left := rig.get_bone_global_pose(rig.find_bone("LeftFoot")).origin
		var right := rig.get_bone_global_pose(rig.find_bone("RightFoot")).origin
		check(right.y - left.y > 0.03 * size, "The walking actor did not lift its right foot at size %s" % size)
		check(actor.walks and actor.transform == Transform3D.IDENTITY, "The old actor no longer moves in +Z")
		actor.free()
		check(book.spawn({"body": "absent"}) == null, "Missing body produced a person")
		await visit(book)
	if not failed: print("ANKA PERSON OK: both sizes walk, face forward and stay put for ten seconds and a return trip")
	quit(1 if failed else 0)


func presence(one: MeshInstance3D, ground: Ground, close: bool) -> void:
	var drawn := int(one.mesh != null and one.is_visible_in_tree())
	for node in one.find_children("*", "MeshInstance3D", true, false):
		if node.mesh and node.is_visible_in_tree(): drawn += 1
	check(drawn == 1 and (one.mesh == null) == close, "Wrong visitor or %d bodies drawn" % drawn)
	check(ground.blocks.size() == 1 and ground.blocks.values()[0].at == one.position + 0.9 * Vector3.UP, "Visitor lost or doubled its block")


func mark(rig: Skeleton3D, name: String, point: Array) -> Vector3:
	var i := rig.find_bone(name)
	var offset := Vector3(point[0], point[1], point[2]) - rig.get_bone_global_rest(i).origin
	return rig.global_transform * (rig.get_bone_global_pose(i) * offset)


func facing(one: MeshInstance3D) -> void:
	var person := one.get_child(0) as Fixture.Controller
	check(person != null and person.global_transform.is_equal_approx(one.global_transform), "Visitor root moved or turned")
	if person == null: return
	var rig: Skeleton3D = person.figure.rig
	# After this signal Godot restores the pose from before the contacts.
	await rig.skeleton_updated
	for side in ["Left", "Right"]:
		var sole: Dictionary = person.figure.about.measures[side]
		var heel := mark(rig, side + "Foot", sole.heel)
		var toe := mark(rig, side + "Toes", sole.toe)
		var product := heel.direction_to(toe).dot(-one.global_basis.z)
		check(product > 0.99, "%s toe faces backwards, dot %.6f" % [side, product])
	check(person.figure.transform.is_equal_approx(HALF), "Wrong figure transform")
	await process_frame


func visit(book: Fixture) -> void:
	var room := Node3D.new()
	room.position = Vector3(1, 3, -2)
	room.rotation.y = 0.7
	root.add_child(room)
	var guests := Visitors.new()
	room.add_child(guests)
	var floor := Ground.new()
	floor.floors = [{"min_x": -10, "max_x": 10, "min_z": -10, "max_z": 10, "y": 2.5}]
	guests.set_down([{"who": "f08", "at": [1, 2], "yaw": 0.4, "like": "guest"}], "res://assets/people/lookout", floor, book)
	var one := guests.people[0]
	var eye := one.position + Vector3.UP
	presence(one, floor, false)
	for trip in 2:
		guests.step(0.1, eye)
		presence(one, floor, false)
		while guests.loading: await process_frame
		guests.step(0.1, eye)
		await process_frame
		presence(one, floor, true)
		await facing(one)
		if trip == 1: break
		var person := one.get_child(0) as Fixture.Controller
		if person == null: break
		var actor: Fixture.Actor = person.figure
		check(actor.player.current_animation == "Idle", "Visitor did not start its own clip")
		actor.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		actor.play("Turn", 0.0)
		var travel := Transform3D.IDENTITY
		for tick in 600:
			if tick == 60: actor.play("Idle", 0.0)
			actor.player.advance(1.0 / 60.0)
			if tick < 60: travel *= actor.went()
			guests.step(1.0 / 60.0, eye)
			await process_frame
		check(absf(travel.origin.length() - 0.45) < 0.005 and absf(travel.basis.get_euler().y - PI / 2) < 0.001,
			"Turn clip did not travel and turn: %s" % travel)
		check(actor.transform.is_equal_approx(HALF), "Figure escaped by %.6f m" % actor.position.length())
		presence(one, floor, true)
		guests.step(0.1, eye + Vector3.RIGHT * 40)
		presence(one, floor, false)
		guests.step(0.1, eye)
		presence(one, floor, true)
		await facing(one)
		guests.step(0.1, eye + Vector3.RIGHT * 125)
		await process_frame
		check(not is_instance_valid(person), "Far person was kept")
		presence(one, floor, false)
	room.free()
	check(floor.blocks.is_empty(), "A block remained after departure")
