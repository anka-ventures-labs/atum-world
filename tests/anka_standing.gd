extends SceneTree
# What stands beside the streets of the two invented towns of tests/streets.py, and in the way: godot --script tests/anka_standing.gd -- WORK

const Town := preload("res://addons/anka_world/streets/town.gd")
const Traffic := preload("res://addons/anka_world/streets/traffic.gd")
const Street := preload("res://addons/anka_world/kerbside/street.gd")
const Rehearsal := preload("res://addons/anka_world/display/rehearsal.gd")
const Driver := preload("res://addons/anka_world/streets/driver.gd")

var failed := 0


func check(good: bool, what: String) -> void:
	if good: return
	failed += 1
	print("FAIL ", what)


func _initialize() -> void:
	run.call_deferred(OS.get_cmdline_user_args()[0])


func run(work: String) -> void:
	for name in ["town_right", "town_left"]:
		var town := Town.new()
		root.add_child(town)
		check(town.open(work.path_join(name)), name + " opens")
		standing(town, name)
		town.free()
	for name in ["town_left", "town_high"]: await things(work, name)
	if failed == 0: print("ANKA STANDING OK")
	quit(mini(failed, 1))


# What tests/kerb_street.py set beside the streets of two towns.
func things(work: String, name: String) -> void:
	var town := Town.new()
	town.open(work.path_join(name))
	var street := Street.new()
	root.add_child(street)
	check(street.open(work.path_join("things_" + name), town.footing), name + ": nothing stands beside its streets")
	var made: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(work.path_join("things_" + name).path_join("street.json")))
	check(street.get_child_count() > 1 and street.get_children().all(func(node): return node.mesh.get_surface_count() > 0 and node.visibility_range_end > 0.0), name + ": an empty square")
	check(street.lamps.size() == 1 and town.footing.blocks.is_empty(), name + ": its lamp, and nothing among the blocks that every step asks")
	for post in made.posts:
		var at := Vector3(post[0], town.footing.base(post[0], post[1]) + 0.1, post[1])
		check(town.footing.hit(at + Vector3(1.2, 0, 0.1), at - Vector3(1.2, 0, 0.1), 0.18) >= 0, name + ": somebody walks through a post at %s" % at)
	# One of each kind is shown behind the curtain, far from where any stands, and goes again.
	var kinds := {}
	for node in street.get_children(): kinds[Rehearsal.kind_of(node, node.mesh)] = true
	var stood := root.get_child_count()
	var own := street.get_child_count()
	street.rehearse(Vector3(5000, 0, 5000))
	check(root.get_child_count() == stood + 1 and root.get_child(stood).get_child_count() == kinds.size() and kinds.size() > 1, "%s: %d kinds stand beside the streets, and not each is rehearsed once" % [name, kinds.size()])
	for i in Rehearsal.FRAMES + 2: await process_frame
	check(root.get_child_count() == stood and street.get_child_count() == own, name + ": the rehearsal leaves something behind")
	street.free()
	town.free()


func kept(town: Town) -> Array:
	return [town.footing._walls.duplicate(), town.footing._feet.duplicate(), town.footing._near.duplicate(true)]


func back(town: Town, was: Array) -> void:
	town.footing._walls = was[0]
	town.footing._feet = was[1]
	town.footing._near = was[2]


# How many walls a body there asks.
func about(town: Town, at: Vector3) -> int:
	return town.footing._near.get(Vector2i(floori(at.x / town.footing.BLOCK), floori(at.z / town.footing.BLOCK)), PackedInt32Array()).size()


# A trunk, a hedge's end, a box and a railing overhead, on the straightest street: the first three stop a fast car as a house does, and it always gets away again.
func standing(town: Town, name: String) -> void:
	var net := town.network()
	var long := range(net.lanes.size()).filter(func(id): return not net.is_turn(id) and net.length(id) > 45.0 and net.way(id, 2.0).dot(net.way(id, 44.0)) > 0.99)
	check(not long.is_empty(), name + ": no straight street to drive on")
	if long.is_empty(): return
	var id: int = long[0]
	var way := net.way(id, 20.0)
	var beside := way.cross(Vector3.UP)
	var before: int = town.footing._walls.size()
	var there := net.point(id, 38.0)
	var tried := {
		"nothing": func(_at): pass,
		"house": func(at): town.footing.add_walls([[at.x - beside.x * 9, at.z - beside.z * 9, at.x + beside.x * 9, at.z + beside.z * 9, at.y + 6.0, at.y - 1.0]]),
		"trunk": func(at): town.footing.add_posts([[at.x, at.z, 0.4]]),
		"thin post": func(at): town.footing.add_posts([[at.x, at.z, 0.08]]),
		"box": func(at): town.footing.add_boxes([{"at": at + Vector3.UP * 0.7, "size": Vector3(1.8, 1.4, 4.6), "rotation": 0.6}]),
		"railing overhead": func(at): town.footing.add_walls([[at.x - beside.x * 5, at.z - beside.z * 5, at.x + beside.x * 5, at.z + beside.z * 5, at.y + 6.0, at.y + 5.0]]),
	}
	for what: String in tried:
		for off: float in [0.0, 0.5, 0.95]:
			var fresh := kept(town)
			tried[what].call(there + beside * off)
			var traffic := Traffic.new()
			traffic.setup(net, 1)
			var driver := Driver.new()
			driver.setup(town.footing, traffic)
			var blows := []
			driver.bumped.connect(func(speed, _normal): blows.append(speed))
			driver.crashed.connect(func(crash): blows.append(crash.closing))
			driver.place(net.point(id, 6.0), atan2(-way.x, -way.z))
			driver.drive.speed = 14.0
			var stands := what in ["house", "trunk", "thin post", "box"]
			var most := 0.0
			var inside := 0
			var after := INF
			var since := 0
			for i in 60 * 3:
				driver.step(1 / 60.0, 1.0)
				most = maxf(most, (driver.pose.origin - there * Vector3(1, 0, 1)).dot(way))
				inside += int(not town.footing.body_clear(driver.pose, driver._half * 0.98))
				# How slow it gets within a second of the blow.
				if blows: since += 1
				if blows and since < 60: after = minf(after, absf(driver.drive.speed))
			if not stands:
				check(blows.is_empty() and most > 4.0, "%s: %s stops a car %.1f m before it" % [name, what, -most])
			else:
				# Kept on the pedal it finds its way round, as from the corner of a house, but it is stopped first and never goes through.
				check(inside == 0, "%s: a car stands in a %s for %d frames" % [name, what, inside])
				if off < 0.9: check(not blows.is_empty() and blows.max() > 8.0 and after < 7.0, "%s: a car at 14 m/s meets a %s, %.1f m off its middle, and keeps %.1f m/s, blows %s" % [name, what, off, after, blows])
			# Whoever hit it is not caught by it: back or on.
			var from := driver.pose.origin
			var far := 0.0
			for pedal in [-1.0, 1.0]:
				for i in 60 * 3:
					driver.step(1 / 60.0, pedal)
					far = maxf(far, driver.pose.origin.distance_to(from))
			check(far > 3.0, "%s: a car hangs on a %s, %.1f m off its middle, and gets %.1f m away" % [name, what, off, far])
			back(town, fresh)
	check(town.footing._walls.size() == before, "the test leaves its trunks behind")
	# On foot: round a trunk and not through it.
	var at := net.point(id, 30.0)
	var fresh := kept(town)
	town.footing.add_posts([[at.x, at.z, 0.5]])
	check(town.footing.hit(at - way * 0.8, at + way * 0.8, 0.18) >= 0 and town.footing.hit(at - way * 0.8 + beside * 0.6, at + way * 0.8 + beside * 0.6, 0.18) < 0, name + ": a trunk is no trunk for feet")
	# A forest far away asks nothing of who drives here.
	var many := []
	for i in 3000: many.append([at.x + 400.0 + i % 60 * 3.0, at.z + 400.0 + i / 60 * 3.0, 0.3])
	var near: int = about(town, at)
	town.footing.add_posts(many)
	check(about(town, at) == near and town.footing.blocks.is_empty(), name + ": every wheel asks trunks that are far away")
	back(town, fresh)
