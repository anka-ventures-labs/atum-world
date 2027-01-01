extends SceneTree
## The way on foot without a grid, in an invented house with two storeys and in an invented yard, and the arrows along it.
## godot --headless --path . --script tests/anka_footpath.gd

const Ground := preload("res://addons/anka_world/walking/ground.gd")
const Walker := preload("res://addons/anka_world/walking/walker.gd")
const Footpath := preload("res://addons/anka_world/walking/footpath.gd")
const Arrows := preload("res://addons/anka_world/walking/arrows.gd")
const DT := 1.0 / 60.0

var failed := 0
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	failed += 1
	printerr("ANKA FOOTPATH FAIL: ", what)


func _initialize() -> void: _all.call_deferred()


func _all() -> void:
	house()
	yard()
	winding()
	if failed == 0: print("ANKA FOOTPATH OK, %d checks" % checks)
	quit(mini(failed, 1))


# Counts what it is asked.
class Asked extends Ground:
	var asked := 0
	func opens(from: Vector3, to: Vector3, radius: float, step: float, without := []) -> bool:
		asked += 1
		return super(from, to, radius, step, without)
	func floor_height_at(p: Vector3) -> float:
		asked += 1
		return super(p)


# A yard of many walls with a gap at one end and then at the other. No single step costs much, the last one neither.
func winding() -> void:
	for walls in [3, 12]:
		var g := Asked.new()
		g.floors = [{"min_x": -10.0, "max_x": 10.0, "min_z": 0.0, "max_z": 2.5 * (walls + 1), "y": 0.0}]
		for i in walls: _wall(g, "wall %d" % i, Vector2(-10.0 if i % 2 else -6.0, 2.5 * (i + 1)), Vector2(6.0 if i % 2 else 10.0, 2.5 * (i + 1)))
		var path := Footpath.new()
		path.limit = 9000
		path.seek(g, Vector3(0, 0, 1), Vector3(0, 0, 2.5 * walls + 1.2))
		check(Footpath.along(path.way, Vector3.ZERO).is_empty(), "nothing to walk along yet")
		var most := 0
		var steps := 0
		while steps < 200000:
			g.asked = 0
			steps += 1
			var done := path.step(0)
			most = maxi(most, g.asked)
			if done: break
		print("winding, %d walls: %d steps, at most %d questions in one, %d points" % [walls, steps, most, path.way.size()])
		check(path.whole and not path.busy and path.way[-1].z > 2.5 * walls, "through to the end")
		check(most < 60, "no step takes long: %d questions" % most)


func _wall(g: Ground, name: String, a: Vector2, b: Vector2, low := -1.0, high := 2.4) -> void:
	var middle := (a + b) * 0.5
	g.blocks[name] = {"at": Vector3(middle.x, 1.0, middle.y), "size": Vector3(maxf(absf(a.x - b.x), 0.12), 2.4, maxf(absf(a.y - b.y), 0.12)), "low": low, "high": high}


# Takes what it finds and walks it, as a game would. Returns where that ends and how many metres it took.
func _walk(g, from: Vector3, to: Vector3, path: Footpath) -> Dictionary:
	path.seek(g, from, to)
	var frames := 0
	while not path.step(1000) and frames < 100000: frames += 1
	var w := Walker.new()
	w.setup(g)
	w.place(from)
	w.body.y = from.y
	var metres := 0.0
	var on := {}
	for i in 60 * 120:
		on = Footpath.along(path.way, w.body)
		if on.is_empty() or on.left < 0.15: break
		var d: Vector3 = on.to - w.body
		metres += w.step(DT, Vector2(0, 1), atan2(-d.x, -d.z), 1.5)
	return {"body": w.body, "metres": metres, "frames": frames, "left": on.get("left", INF)}


func house() -> void:
	# Two rooms with a door in the corner, a stair in the second and a landing over the first. The goal is up there.
	var g := Ground.new()
	g.floors = [{"min_x": 0.0, "max_x": 4.0, "min_z": 0.0, "max_z": 9.0, "y": 3.0, "low": 2.0, "high": 5.0}]
	for i in 15: g.floors.append({"min_x": 4.0, "max_x": 8.0, "min_z": 1.0 + i * 0.4, "max_z": 1.4 + i * 0.4, "y": 0.2 * (i + 1), "low": 0.2 * i - 0.9, "high": 0.2 * i + 1.2})
	g.floors.append({"min_x": 4.0, "max_x": 8.0, "min_z": 7.0, "max_z": 9.0, "y": 3.0, "low": 2.0, "high": 5.0})
	g.floors.append({"min_x": 0.0, "max_x": 8.0, "min_z": 0.0, "max_z": 9.0, "y": 0.0, "low": -1.0, "high": 1.0})
	_wall(g, "west", Vector2(0, 0), Vector2(0, 9), -1, 6)
	_wall(g, "east", Vector2(8, 0), Vector2(8, 9), -1, 6)
	_wall(g, "north", Vector2(0, 0), Vector2(8, 0), -1, 6)
	_wall(g, "south", Vector2(0, 9), Vector2(8, 9), -1, 6)
	# Its door is 0.9 m wide, between z 0.05 and 0.95. Nothing above.
	_wall(g, "between", Vector2(4, 0.95), Vector2(4, 9))
	var path := Footpath.new()
	var from := Vector3(1, 0, 7)
	var to := Vector3(1, 3, 7.5)
	var went := _walk(g, from, to, path)
	print("house: %d places, %d points, %.1f m, ends at %s" % [path.looked, path.way.size(), went.metres, went.body])
	check(path.whole and went.body.distance_to(to) < 0.5, "up the stairs to the room above")
	check(went.metres > 15.5 and went.metres < 26.0, "by the door and the stairs, and not much farther: %.1f m" % went.metres)
	for i in range(1, path.way.size()):
		for k in 9:
			var p := path.way[i - 1].lerp(path.way[i], k / 8.0)
			check(absf(g.floor_height_at(p) - p.y) < 0.55, "the way runs along the stairs and not through the air: %s" % p)
	check(path.way[-1].y == 3.0 and path.way[0].y == 0.0, "the way is on the floor")
	check(range(1, path.way.size()).all(func(i): return g.opens(path.way[i - 1], Vector3(path.way[i].x, path.way[i - 1].y, path.way[i].z), 0.184, 0.2)), "nothing stands in it")
	# The door shut: as near as one gets, and it says so.
	_wall(g, "door", Vector2(4, 0), Vector2(4, 0.95))
	went = _walk(g, from, to, path)
	check(not path.whole and path.way.size() > 0 and went.body.x < 4.0, "behind a shut door it does not claim to get there")
	# Somewhere else is asked for while it looks.
	g.blocks.erase("door")
	path.seek(g, from, to)
	path.step(1)
	path.seek(g, from, Vector3(3, 0, 8))
	while not path.step(): pass
	check(path.whole and path.way.size() == 2 and path.way[1] == Vector3(3, 0, 8), "the last one asked for counts, straight across an empty room")
	path.stop()
	check(path.way.is_empty() and not path.step(), "and it stops")


func yard() -> void:
	# A sloping yard in steps, with a wall that stands askew and a goal in a chair. Far from the origin.
	var o := Vector3(700, 20, -400)
	var g := Ground.new()
	for i in 40: g.floors.append({"min_x": o.x - 20, "max_x": o.x + 20, "min_z": o.z + i, "max_z": o.z + i + 1.0, "y": o.y + i * 0.15})
	g.blocks["askew"] = {"at": o + Vector3(0, 3, 20), "size": Vector3(30, 9, 0.3), "rotation": 0.5}
	g.blocks["chair"] = {"at": o + Vector3(2, 5, 36), "size": Vector3(0.7, 1, 0.7)}
	var path := Footpath.new()
	path.near = 0.9
	var to := o + Vector3(2, 36 * 0.15, 36)
	var went := _walk(g, o + Vector3(-2, 0, 2), to, path)
	print("yard: %d places, %d points, %.1f m" % [path.looked, path.way.size(), went.metres])
	check(path.looked < 2500, "it ends as soon as it is near enough: %d places" % path.looked)
	check(path.whole and went.body.distance_to(to) < 1.1, "round the wall and up to the chair, %.2f m" % went.body.distance_to(to))
	check(went.metres < 52.0, "without a long way round: %.1f m" % went.metres)
	# A flat piece and then steps: one could walk it in one line, but the way bends up where the steps begin.
	var steps := Ground.new()
	steps.floors = [{"min_x": -1.0, "max_x": 1.0, "min_z": 0.0, "max_z": 7.0, "y": 0.0}]
	for i in 20: steps.floors.append({"min_x": -1.0, "max_x": 1.0, "min_z": 7.0 + i * 0.35, "max_z": 7.35 + i * 0.35, "y": 0.18 * (i + 1)})
	var up := Footpath.new()
	up.rooms = [0.184]
	up.seek(steps, Vector3(0.6, 0, 0.5), Vector3(-0.6, 3.6, 13.8))
	while not up.step(): pass
	check(up.whole, "up the steps")
	for i in range(1, up.way.size()):
		for k in 9:
			var p := up.way[i - 1].lerp(up.way[i], k / 8.0)
			check(absf(steps.floor_height_at(p) - p.y) < 0.75, "the way lies on the steps: %s" % p)
	# The arrows lie on it, stay where they are while somebody walks, and end with it.
	var arrows := Arrows.new()
	root.add_child(arrows)
	arrows.setup()
	arrows.lay(path.way, path.way[0], g)
	var many := arrows.places.size()
	check(many > 12 and many <= 18, "%d arrows" % many)
	var first := {}
	for t in arrows.places:
		first[t.origin.snapped(Vector3.ONE * 0.01)] = true
		check(absf(t.origin.y - g.floor_height_at(t.origin) - Arrows.LIFT) < 0.06, "an arrow lies on the ground")
		var on := Footpath.along(path.way, t.origin)
		check(on.off < 0.1 and (-t.basis.z).dot((on.to - t.origin).normalized()) > 0.6, "and points along the way")
	arrows.lay(path.way, path.way[0].move_toward(path.way[1], 2.0), g)
	var same := arrows.places.filter(func(t): return first.has(t.origin.snapped(Vector3.ONE * 0.01))).size()
	check(same >= many - 3, "they lie still while somebody walks: %d of %d" % [same, many])
	arrows.lay(path.way, path.way[-1], g)
	check(arrows.places.size() == 0, "none at the end")
	arrows.mark(to + Vector3.UP * 2)
	check(arrows._over.visible, "a mark over the goal")
	arrows.clear()
	check(not arrows._over.visible, "and none when cleared")
	arrows.free()
