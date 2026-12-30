extends SceneTree

const Grid := preload("res://addons/anka_world/spatial/grid.gd")
const Sight := preload("res://addons/anka_world/spatial/sight.gd")

var failed := 0


func check(ok: bool, what: String) -> void:
	if ok: return
	failed += 1
	push_error(what)


func _initialize() -> void:
	run.call_deferred()


func index() -> void:
	var grid := Grid.new(2.0)
	# Moving transmitters and a static point high above the search plane.
	grid.put(1, Vector3(-3, 99, -4))
	grid.put(2, Vector3(5, 0, 5))
	check(grid.near(Vector3.ZERO, 5) == 2, "square includes corners")
	check(grid.in_radius(Vector3.ZERO, 5) == 1 and grid.hits[0] == 1, "circle includes tangent")
	grid.put(1, Vector3(6, 0, 0))
	grid.put(1, Vector3(7, 0, 0))
	check(grid.in_radius(Vector3.ZERO, 6) == 0, "movement within and across cells")
	grid.erase(2)
	check(grid.near(Vector3.ZERO, 6) == 0, "erased")
	# Map footprints crossing many cells, including a reversed extent.
	grid.put(3, Vector3(4, 0, 4), Vector3(-10, 1, -10))
	check(grid.in_radius(Vector3(-6, 3, -6), 0) == 1, "box corner")
	check(grid.in_radius(Vector3(5, 0, 4), 1) == 1, "edge distance")
	check(grid.near(Vector3.ZERO, 8) == 2, "one hit per id")
	grid.erase(3)
	check(grid.near(Vector3.ZERO, 8) == 1, "erase every occupied cell")


func ray(a: Vector3, b: Vector3) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b))


func run() -> void:
	index()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3.UP * 1.4
	var wall := StaticBody3D.new()
	root.add_child(wall)
	for x in [0, 4]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(0.6, 3, 0.2)
		shape.position = Vector3(x, 1.5, -1)
		wall.add_child(shape)
	await physics_frame
	await physics_frame
	var sight := Sight.new(ray)
	var feet := Vector3.ZERO
	var behind := Vector3(0, 0, 10)
	check(not sight.can_spawn_at(feet, Vector3.BACK, camera, 2), "too near")
	check(sight.can_spawn_at(feet, behind, camera, 2), "out of frame")
	check(sight.can_spawn_at(feet, -behind, camera, 2), "behind wall")
	check(not sight.can_spawn_at(feet, Vector3(6, 0, -10), camera, 2), "visible")
	var room := AABB(Vector3(-1, 1, 9), Vector3(2, 2, 2))
	sight.closed = room.has_point
	check(not sight.can_spawn_at(feet, behind, camera, 2), "chest inside closed room")
	sight.perch = func(p: Vector3) -> String: return "deck" if p.y > 3 else ""
	check(not sight.can_spawn_at(feet, behind + Vector3.UP * 5, camera, 2), "near perch")
	check(not sight.can_spawn_at(Vector3.UP * 5, behind * 10 + Vector3.UP * 5, camera, 2), "shared far perch")
	var eye := camera.position
	var chest := Vector3.UP
	var aim := Vector3(0, 1, -2)
	check(not sight.can_reach(eye, chest, aim, 3), "wall blocks both rays")
	check(not sight.can_reach(eye, chest, aim, 3, wall, 1), "another shape in one body")
	check(sight.can_reach(eye, chest, aim, 3, wall, 0), "own shape")
	check(sight.can_reach(eye, chest, Vector3(2, 1, 0), 3), "beside wall")
	check(not sight.can_reach(eye, chest, Vector3(4, 1, 0), 3), "out of reach")
	wall.free()
	camera.free()
	if not failed: print("ANKA SPATIAL OK")
	quit(int(failed > 0))
