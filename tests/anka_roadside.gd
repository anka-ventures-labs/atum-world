extends SceneTree
# A road's edge as the game lays it: godot --headless --path . --script tests/anka_roadside.gd -- SHEET.json
# SHEET.json is what tools/streets/roadside.py wrote; tests/roadside.py runs this on its invented pass when GODOT is set.
const Roadside := preload("res://addons/anka_world/streets/roadside.gd")
const Footing := preload("res://addons/anka_world/streets/footing.gd")
var failed := false


func check(ok: bool, what: String) -> void:
	if ok: return
	push_error(what)
	failed = true


func _lay(sheet: Dictionary, more: Dictionary) -> Node3D:
	var side := Roadside.new()
	root.add_child(side)
	side.open(more)
	# Ground that lies 0.2 m under the road everywhere.
	check(side.lay(sheet, func(_x: float, _z: float) -> float: return 99.8), "it lays")
	return side


func _box(side: Node3D, material: Material) -> AABB:
	var box := AABB()
	var first := true
	for node in side.get_children():
		if not node is MeshInstance3D or node.material_override != material: continue
		var one: AABB = node.transform * node.mesh.get_aabb()
		box = one if first else box.merge(one)
		first = false
	return box


func _initialize():
	var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var side := _lay(sheet, {})
	var metres := 0.0
	for rail: Dictionary in sheet.rails: metres += (rail.points.size() / 3 - 1) * 1.905
	check(absf(side.laid.rail - metres) < metres * 0.01, "as many metres of rail as the sheet has: %.0f of %.0f" % [side.laid.rail, metres])
	check(side.laid.posts == sheet.posts.size() / 4 and side.laid.tufts > 1000 and side.laid.verge > 1000.0, "posts, tufts and verge: " + str(side.laid))
	# Laid a piece in each frame it is the same edge.
	var slow := Roadside.new()
	root.add_child(slow)
	slow.open({})
	check(slow.lay(sheet, func(_x: float, _z: float) -> float: return 99.8, true) and slow.get_child_count() == 0, "laid later, nothing lies yet")
	var turns := 1
	while slow.more(): turns += 1
	check(turns > 20 and str(slow.laid) == str(side.laid) and slow.get_child_count() == side.get_child_count(), "in %d pieces the same: %s, %d meshes of %d" % [turns, slow.laid, slow.get_child_count(), side.get_child_count()])
	slow.free()
	# Whoever carries it is moved while it is being laid (a road sets its zero anew at every join): it is laid in its own frame, so it is the same edge in the same places.
	var carried := Node3D.new()
	root.add_child(carried)
	var moved := Roadside.new()
	carried.add_child(moved)
	moved.open({})
	moved.lay(sheet, func(_x: float, _z: float) -> float: return 99.8, true)
	for k in turns / 2: moved.more()
	carried.position += Vector3(-1920.0, 0.0, 3840.0)
	while moved.more(): pass
	var same := moved.get_child_count() == side.get_child_count() and str(moved.laid) == str(side.laid)
	for k in mini(moved.get_child_count(), side.get_child_count()):
		var a: Node3D = moved.get_child(k)
		var b: Node3D = side.get_child(k)
		same = same and a.position.is_equal_approx(b.position)
		if a is MeshInstance3D and b is MeshInstance3D: same = same and a.mesh.get_aabb().is_equal_approx(b.mesh.get_aabb())
	check(same, "moved in the middle of laying it is another edge")
	carried.free()
	# Two neighbours whose sheets overlap lay each what begins on its own ground: together all of it, once.
	var split := 0.0
	var count := 0
	for edge: Dictionary in sheet.edges:
		for k in range(0, edge.points.size(), 4):
			split += edge.points[k]
			count += 1
	split /= count
	var halves := []
	for part: Rect2 in [Rect2(-1e6, -1e6, 1e6 + split, 2e6), Rect2(split, -1e6, 1e6, 2e6)]:
		var half := Roadside.new()
		root.add_child(half)
		half.open({})
		half.only = part
		half.lay(sheet, func(_x: float, _z: float) -> float: return 99.8)
		halves.append([half.laid, half.walls(sheet).size()])
		half.free()
	var l: Dictionary = halves[0][0]
	var r: Dictionary = halves[1][0]
	check(l.tufts > 0 and r.tufts > 0 and l.tufts + r.tufts == side.laid.tufts and l.posts + r.posts == side.laid.posts and absf(l.verge + r.verge - side.laid.verge) < 0.01 and absf(l.rail + r.rail - side.laid.rail) < 0.01
		and halves[0][1] + halves[1][1] == side.walls(sheet).size(), "two halves are not the whole: %s and %s of %s" % [l, r, side.laid])
	# For somebody who arrives with the sheet: what is nearest stands first and whole, each ring only when its ground is there, and in the end it is all of it.
	var first: Array = sheet.edges[0].points
	var ringed := Roadside.new()
	root.add_child(ringed)
	ringed.open({})
	ringed.near = Vector3(first[0], 0.0, first[2])
	ringed.rings = [150.0, 250.0]
	var there := [0.0]
	var asked := []
	ringed.drawn = func(places: PackedVector2Array) -> bool:
		var most := INF if places.is_empty() else 0.0
		for place in places: most = maxf(most, place.distance_to(Vector2(first[0], first[2])))
		if not asked.has(most): asked.append(most)
		return most <= there[0]
	ringed.lay(sheet, func(_x: float, _z: float) -> float: return 99.8, true)
	for k in 50: ringed.more()
	check(ringed.waiting and ringed.get_child_count() == 0 and asked.size() == 1 and asked[0] > 100.0 and asked[0] < 400.0, "nothing is laid before the nearest ground is there: %s" % [asked])
	there[0] = asked[0]
	var turns_left := 100000
	while ringed.more() and not ringed.waiting and turns_left > 0: turns_left -= 1
	var reach := 0.0
	for node in ringed.get_children():
		var box: AABB = node.transform * (node as GeometryInstance3D).get_aabb()
		reach = maxf(reach, Vector2(box.get_center().x - first[0], box.get_center().z - first[2]).length())
	check(ringed.waiting and ringed.get_child_count() > 2 and reach < asked[0] + 96.0 and ringed.laid.verge > 100.0 and ringed.laid.verge < side.laid.verge * 0.6 and ringed.laid.tufts > 0 and ringed.laid.posts == 0,
		"the first ring stands alone while the next waits: %d pieces as far as %.0f m, %s" % [ringed.get_child_count(), reach, ringed.laid])
	there[0] = INF
	while ringed.more(): pass
	var whole: Dictionary = ringed.laid
	check(asked.size() >= 4, "700 m of road in rings of 150 and then 250 m are three rings and what stands by posts: %s" % [asked])
	check(whole.tufts == side.laid.tufts and whole.posts == side.laid.posts and absf(whole.verge - side.laid.verge) < 0.01 and absf(whole.rail - side.laid.rail) < 0.01 and asked.has(INF),
		"in rings it is another edge: %s of %s" % [whole, side.laid])
	ringed.free()
	# The verge has the photograph's colour place by place where the sheet tells it: other numbers on the same shader, and no mesh more.
	var tones := {}
	var red := [0.0, 0.0]
	for node in side.get_children():
		var material := (node as GeometryInstance3D).material_override as ShaderMaterial
		if material == null or material.shader != side._gravel.shader: continue
		var tone: Vector3 = material.get_shader_parameter("tone")
		tones[tone] = true
		var k := 0 if node.position.z < 250.0 else 1 if node.position.z > 450.0 else -1
		if k >= 0: red[k] = maxf(red[k], tone.x / tone.z)
	if sheet.has("tints"):
		var plain: Dictionary = sheet.duplicate()
		plain.erase("tints")
		var untold := _lay(plain, {})
		check(tones.size() >= 2 and red[0] > red[1] * 1.5 and red[1] > 0.0, "the verge is redder in the south, as the sheet tells: %s of %s" % [red, tones.keys()])
		check(untold.get_child_count() == side.get_child_count() and str(untold.laid) == str(side.laid), "tints change nothing but colours")
		untold.free()
	else: check(tones.size() == 1, "one tone where the sheet tells none")
	var rails := _box(side, side._steel)
	check(absf(rails.end.y - (100.0 + 0.79)) < 0.05 and rails.position.y < 99.8, "a rail's top is 0.79 m over the road, its posts stand in the ground: %s" % rails)
	var meshes := 0
	var far := 0.0
	for node in side.get_children():
		if node is GeometryInstance3D:
			meshes += 1
			far = maxf(far, node.visibility_range_end)
			check(node.visibility_range_end > 0.0, "nothing is drawn without an end")
	# 700 m of road in squares of 96 m and more: tens of meshes, not thousands.
	check(meshes > 6 and meshes < 90, "few meshes: %d" % meshes)
	check(side.get_children().filter(func(n): return n is MultiMeshInstance3D and n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF).is_empty(), "grass and posts throw no shadow")
	# The same sheet a second time gives the same blades, and another region's sizes another rail.
	var again := _lay(sheet, {"rail": {"top": 0.6, "steel": "#70757a"}, "grass": {"thick": 1.0, "high": [0.1, 0.2]}, "verge": {"tone": [1.2, 1.5, 1.9]}})
	check(absf(_box(again, again._steel).end.y - 100.6) < 0.05, "a rail of 0.6 m where that is asked for")
	check(again.laid.tufts < side.laid.tufts * 0.6 and again.laid.tufts > side.laid.tufts * 0.4, "half the grass where half is asked for: %d of %d" % [again.laid.tufts, side.laid.tufts])
	check(again.profile.rail.steel == Color("70757a") and again.profile.grass.high == Vector2(0.1, 0.2), "colours and pairs as a file has them")
	var third := _lay(sheet, {})
	check(third.laid == side.laid, "the same twice")
	check(side.laid.stones == 0, "no stones without a folder of them")
	# Rails are walls: one for each span but the two that go into the ground, as high as the beam, and a ground that takes them stops whoever crosses one.
	var spans := 0
	for rail: Dictionary in sheet.rails: spans += maxi(rail.points.size() / 3 - 3, 0)
	var walls: Array = side.walls(sheet)
	check(walls.size() == spans and spans > 10, "a wall for each span of rail: %d of %d" % [walls.size(), spans])
	check(walls.all(func(w): return w[4] - w[5] > 0.79 and w[4] - w[5] < 1.6 and Vector2(w[0], w[1]).distance_to(Vector2(w[2], w[3])) < 2.2), "walls as high and as long as a span of rail")
	check(again.walls(sheet)[0][4] < walls[0][4] - 0.15, "a lower rail is a lower wall")
	var footing := Footing.new()
	var before: int = footing._walls.size() / 5
	footing.add_walls(walls)
	check(footing._walls.size() / 5 - before == spans, "the ground takes them")
	var mid: Array = footing.wall(before + spans / 2)
	var across: Vector2 = (mid[1] - mid[0]).orthogonal().normalized()
	var middle: Vector2 = (mid[0] + mid[1]) * 0.5
	var found := false
	for n in footing._near.get(Vector2i(floori(middle.x / Footing.BLOCK), floori(middle.y / Footing.BLOCK)), []):
		var w: Array = footing.wall(n)
		if Geometry2D.segment_intersects_segment(middle - across * 1.5, middle + across * 1.5, w[0], w[1]) != null: found = true
	check(found, "a path across the rail meets a wall where the ground looks for it")
	print("ANKA ROADSIDE FAILED" if failed else "ANKA ROADSIDE OK")
	quit(1 if failed else 0)
