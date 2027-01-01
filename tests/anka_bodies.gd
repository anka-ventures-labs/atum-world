extends SceneTree
# Bodies that are made ready on another thread, for the blocks of a town and for cars: godot --headless --script tests/anka_bodies.gd -- WORK, with the towns of tests/streets.py

const Town := preload("res://addons/anka_world/streets/town.gd")
const Solid := preload("res://addons/anka_world/streets/solid.gd")
const Hulls := preload("res://addons/anka_world/streets/hulls.gd")
const CAR := "res://assets/cars/model_y"

var failed := 0
# A script error ends its part without a word. Each says when it came to its end.
var ended := 0


func check(good: bool, what: String) -> void:
	if good: return
	failed += 1
	print("FAIL ", what)


func frames() -> void: for i in 3: await physics_frame


func _initialize() -> void: run.call_deferred()


func run() -> void:
	create_timer(40.0).timeout.connect(func(): print("FAIL too long"); quit(1))
	await car()
	await blocks(OS.get_cmdline_user_args()[0])
	check(ended == 2, "%d of 2 parts came to their end" % ended)
	if failed == 0: print("ANKA BODIES OK")
	quit(mini(failed, 1))


# Read and sorted on another thread, a car has the same body, and it stops a shot just as well.
func car() -> void:
	var at_once: Dictionary = Hulls.shapes(CAR)
	Hulls._made.erase(CAR)
	var hulls := Hulls.new()
	root.add_child(hulls)
	hulls.prepare([CAR])
	var row := {"id": 1, "folder": CAR, "at": Transform3D(Basis(), Vector3(0, 0, 240))}
	hulls.sync([row], row.at.origin + Vector3(20, 0, 0))
	check(hulls.bodies.is_empty() and not Hulls._made.has(CAR), "a car that is being made ready is read a second time")
	var until := Time.get_ticks_msec() + 10000
	while not hulls.prepared() and Time.get_ticks_msec() < until: await process_frame
	check(Hulls._made.has(CAR), "a car made ready beforehand is not there")
	var made: Dictionary = Hulls.shapes(CAR)
	check(made.surfaces == at_once.surfaces and made.shapes.size() == at_once.shapes.size(), "made ready, it is another car: %s and %s" % [made.surfaces, at_once.surfaces])
	check(made.box.position.distance_to(at_once.box.position) < 0.001 and made.box.end.distance_to(at_once.box.end) < 0.001, "it has another size: %s and %s" % [made.box, at_once.box])
	for i in mini(made.shapes.size(), at_once.shapes.size()):
		var ours: PackedVector3Array = made.shapes[i].get_faces()
		var theirs: PackedVector3Array = at_once.shapes[i].get_faces()
		check(ours.size() == theirs.size(), "%s has %d corners instead of %d" % [made.surfaces[i], ours.size(), theirs.size()])
		# The mesh that is drawn has its corners rounded for the card, by some hundredths of a millimetre.
		var apart := 0.0
		for k in mini(ours.size(), theirs.size()): apart = maxf(apart, ours[k].distance_to(theirs[k]))
		check(apart < 0.0005, "%s lies %.4f m away" % [made.surfaces[i], apart])
	hulls.sync([row], row.at.origin)
	await frames()
	var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-6, 0.7, 240), Vector3(6, 0.7, 240)))
	check(hit and hit.collider == hulls.bodies[1], "nothing stops at it")
	# Whoever stands beside one that is not ready can hit it all the same.
	hulls.sync([], row.at.origin)
	Hulls._made.erase(CAR)
	hulls.prepare([CAR])
	hulls.sync([row], row.at.origin + Vector3(3, 0, 0))
	check(hulls.bodies.has(1), "a car beside the player has no body")
	until = Time.get_ticks_msec() + 10000
	while not hulls.prepared() and Time.get_ticks_msec() < until: await process_frame
	check(hulls.prepared() and is_same(hulls.bodies[1].get_child(0).shape, Hulls.shapes(CAR).shapes[0]), "it is made a second time")
	# Taken away while a thread is at work.
	Hulls._made.erase(CAR)
	hulls.prepare([CAR])
	await process_frame
	hulls.queue_free()
	await frames()
	ended += 1


# Joined blocks bring the triangles of their bodies along, and no mesh is asked for them: that holds up a picture until the card is through with its work.
func blocks(work: String) -> void:
	var town := Town.new()
	root.add_child(town)
	town.reach = 5000.0
	town.block = 128.0
	town.together = {"material": StandardMaterial3D.new(), "marks": {"road": Color8(1, 0, 0, 0), "pavement": Color8(2, 0, 0, 0), "kerb": Color8(3, 0, 0, 0), "ground": Color8(4, 0, 0, 0)}}
	var solid := Solid.new()
	root.add_child(solid)
	solid.take(town)
	town.open(work.path_join("town_right"))
	town.fill(Vector3.ZERO)
	check(town.shown.size() > 1 and solid.bodies.size() == town.shown.size(), "a body for each block")
	check(not solid.whole() and solid.bodies.values().all(func(body): return not body.is_inside_tree()), "the triangles of a block are sorted while everybody waits")
	var until := Time.get_ticks_msec() + 10000
	while not solid.whole() and Time.get_ticks_msec() < until: await process_frame
	check(solid.whole() and solid.bodies.values().all(func(body): return body.is_inside_tree()), "a body is missing")
	for id: String in town.shown:
		var drawn := 0
		for node: MeshInstance3D in town.shown[id].find_children("*", "MeshInstance3D", true, false):
			check(not node.has_meta("triangles"), "triangles are kept twice")
			if node.name != "cast": drawn += node.mesh.get_faces().size()
		var felt := 0
		for holder: CollisionShape3D in solid.bodies[id].get_children(): felt += holder.shape.get_faces().size()
		check(drawn == felt, "%s: %d corners drawn, %d felt" % [id, drawn, felt])
	await physics_frame
	await physics_frame
	var ground := town.footing.standing(Vector3(3, 0, 3))
	var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ground + Vector3.UP * 2.0, ground + Vector3.DOWN * 2.0))
	check(hit and absf(hit.position.y - ground.y) < 0.05, "what falls does not meet the street: %s at %s" % [hit, ground])
	# Gone again before they were ready, and a solid that goes while a thread is at work.
	var far := Vector3(90000, 0, 0)
	town.reach = 10.0
	town.follow(far)
	town.reach = 5000.0
	town.fill(Vector3.ZERO)
	town.reach = 10.0
	town.follow(far)
	check(town.shown.is_empty() and solid.bodies.is_empty(), "bodies stay behind")
	until = Time.get_ticks_msec() + 10000
	while not solid.whole() and Time.get_ticks_msec() < until: await process_frame
	check(solid.whole() and solid.bodies.is_empty(), "one that came too late is not let go")
	town.reach = 5000.0
	town.fill(Vector3.ZERO)
	solid.free()
	town.free()
	await process_frame
	ended += 1
