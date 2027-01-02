extends SceneTree
# Props, floating hulls, the follow boom, lens cuts, tessellation and the
# key legend. Headless. Two unlike cases for each.
const Bench := preload("res://addons/anka_world/props/bench.gd")
const Sloop := preload("res://addons/anka_world/props/sloop.gd")
const StreetLamp := preload("res://addons/anka_world/props/street_lamp.gd")
const Carry := preload("res://addons/anka_world/props/carry.gd")
const Shapes := preload("res://addons/anka_world/props/shapes.gd")
const Hull := preload("res://addons/anka_world/water/float.gd")
const Boom := preload("res://addons/anka_world/camera/boom.gd")
const Sight := preload("res://addons/anka_world/camera/sight.gd")
const Ground := preload("res://addons/anka_world/walking/ground.gd")
const Lens := preload("res://addons/anka_world/vehicles/lens.gd")
const Refine := preload("res://addons/anka_world/people/refine.gd")
const Legend := preload("res://addons/anka_world/interface/legend.gd")
const Marks := preload("res://addons/anka_world/interface/marks.gd")
var failed := false


func check(ok: bool, label: String) -> void:
	if ok: return
	failed = true
	push_error(label)


func near(a: float, b: float, slack: float, label: String) -> void:
	check(absf(a - b) <= slack, "%s: %f is not %f" % [label, a, b])


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	carried()
	on_the_table()
	lamps()
	hulls()
	boom()
	lenses()
	tessellation()
	await legend()
	if not failed: print("ANKA CRAFT OK")
	quit(int(failed))


func lamps() -> void:
	for style in [{}, {"height": 5.0, "arm": 0.8, "rise": 0.3, "head": Vector3(0.3, 0.12, 0.5)}]:
		var row: Dictionary = StreetLamp.STYLE.merged(style, true)
		var mesh := StreetLamp.build(style)
		var box := mesh.get_aabb()
		check(mesh.get_surface_count() == 2 and absf(box.position.y) < 0.002, "a lamp of steel and glass on the ground")
		near(box.end.y, row.height + row.head.y * 0.5, 0.03, "Lamp height")
		near(-box.position.z, row.arm + row.head.z - 0.1, 0.02, "Lamp reach")
		var out := StreetLamp.lens(style)
		check((-out.basis.z).distance_to(Vector3.DOWN) < 1e-4 and out.origin.y < row.height and out.origin.z < -row.arm, "its light falls from the head")


func carried() -> void:
	var full := Carry.bottle(1.0).get_aabb()
	near(full.size.y, 0.205, 0.002, "Bottle height")
	near(full.size.x, 0.066, 0.002, "Bottle width")
	check(Carry.bottle(0.0).get_surface_count() == 2 and Carry.bottle(0.4).get_surface_count() == 3, "Empty bottles hold no water")
	var low: AABB = AABB(Vector3.ZERO, Vector3.ZERO)
	for fill in [0.25, 1.0]:
		var arrays := Carry.bottle(fill).surface_get_arrays(0)
		var top := -1.0
		for p in arrays[Mesh.ARRAY_VERTEX]: top = maxf(top, p.y)
		if fill < 1.0: low.size.y = top
		else: check(top > low.size.y + 0.1, "Water level follows fill")
	var pouch := Carry.pouch().get_aabb()
	check(pouch.size.x < 0.11 and pouch.size.z < 0.075 and pouch.size.y > 0.15, "Pouch size")
	# Outward normals on a turned solid.
	var ball := Shapes.new()
	ball.turned(Transform3D.IDENTITY, PackedVector2Array([Vector2(0, -1), Vector2(0.7, -0.7), Vector2(1, 0), Vector2(0.7, 0.7), Vector2(0, 1)]), 16, Color.WHITE)
	var out := 0
	for i in ball.points.size(): out += int(ball.normals[i].dot(ball.points[i]) > 0.2)
	check(out > ball.points.size() * 0.95, "Turned shapes face outwards")


func swell(x: float, z: float, t: float) -> float:
	return 0.4 * sin(x * 0.12 + z * 0.05 - t * 0.9)


func ripple(x: float, z: float, t: float) -> float:
	return 0.08 * sin(x * 5.0 + z * 3.0 - t * 4.0)


func hulls() -> void:
	var flat := Hull.new()
	var still := flat.ride(func(_x, _z, _t): return 0.0, Vector2(3, 4), 0.7, 0.0, -0.3, 0.0, 0.0)
	near(still.origin.y, -0.3, 1e-5, "Still water")
	near(still.basis.y.dot(Vector3.UP), 1.0, 1e-5, "Level on still water")
	var ranges := []
	for field in [swell, ripple]:
		var boat := Hull.new()
		var low := INF
		var high := -INF
		var error := 0.0
		for i in 1200:
			var t := i / 30.0
			var pose := boat.ride(field, Vector2(10, -6), 1.1, 0.0, 0.0, t, 1.0 / 30.0)
			check(pose.is_finite(), "Finite hull")
			if i < 200: continue
			low = minf(low, pose.origin.y)
			high = maxf(high, pose.origin.y)
			error = maxf(error, absf(pose.origin.y - field.call(10.0, -6.0, t)))
		ranges.append(high - low)
		if field == swell: check(error < 0.2, "A hull keeps to a long swell: %f" % error)
	check(ranges[0] > 0.6, "Long swell lifts the hull")
	check(ranges[1] < 0.05, "Ripples shorter than the hull do not")
	# One long frame lands where thirty short ones do.
	var a := Hull.new()
	var b := Hull.new()
	for boat in [a, b]: boat.ride(swell, Vector2.ZERO, 0.0, 0.1, 0.0, 0.0, 0.0)
	for i in 60: a.ride(swell, Vector2.ZERO, 0.0, 0.1, 0.0, (i + 1) / 60.0, 1.0 / 60.0)
	for i in 20: b.ride(swell, Vector2.ZERO, 0.0, 0.1, 0.0, (i + 1) / 20.0, 1.0 / 20.0)
	near(a.heave, b.heave, 0.03, "Frame rate")


# Walk past a pillar and down a corridor. The eye never jumps or enters a wall.
func boom() -> void:
	var pillar := func(p: Vector3) -> bool: return Vector2(p.x, p.z - 2.0).length() > 0.45
	var corridor := func(p: Vector3) -> bool: return absf(p.x) < 0.9 and p.z < 6.0
	for room in [pillar, corridor]:
		var arm := Boom.new()
		var last := Vector3.INF
		var worst := 0.0
		for i in 240:
			var focus := Vector3(-2.4 + i * 0.02 if room == pillar else 0.0, 1.5, 0.0 if room == pillar else i * 0.02)
			var turn := 0.0 if room == pillar else i * 0.012
			var ray := Vector3(sin(turn), 0.1, cos(turn)).normalized()
			var side := Vector3(ray.z, 0, -ray.x).normalized()
			var eye := arm.place(room, focus, ray, 2.6, side, 0.4, 0.0 if i == 0 else 1.0 / 60.0)
			if last != Vector3.INF: worst = maxf(worst, eye.distance_to(last))
			last = eye
			check(eye.is_finite() and eye.distance_to(focus) < 2.75, "Arm length")
		var held := arm.length
		arm.place(room, Vector3(0, 1.5, 0), Vector3.BACK, 2.6, Vector3.RIGHT, 0.4, 0.0)
		check(arm.length == held, "Asking twice in one frame does not cut")
		check(worst < 0.22, "The view moved %f m in one frame" % worst)
	var still := Boom.new()
	check(still.place(corridor, Vector3(0, 1.5, 0), Vector3.BACK, 0.0, Vector3.RIGHT, 0.0, 1.0 / 60.0).is_finite(), "An arm of no length")
	near(Boom.reach(func(p): return p.z < 1.3, Vector3.ZERO, Vector3.BACK, 3.0), 1.3, 0.01, "Reach finds the wall")
	near(Boom.reach(func(_p): return true, Vector3.ZERO, Vector3.BACK, 3.0), 3.0, 1e-5, "Open air")
	# The same out of a house's boxes: a wall on a bearing, one that the eye looks over, a ceiling, and a wall in one's back.
	var house := Ground.new()
	house.indoor = true
	house.floors = [{"min_x": -3.0, "max_x": 3.0, "min_z": -3.0, "max_z": 3.0, "y": 0.0}]
	house.blocks = {"wall": {"at": Vector3(0, 1.2, 2.0), "size": Vector3(4, 2.4, 0.1), "rotation": 0.5}, "low": {"at": Vector3(-2.0, 0.4, 0), "size": Vector3(0.1, 0.8, 4)}}
	var sight = Sight.about(house, Vector3.UP * 1.2, 4.0)
	near(sight.reach(Vector3(0, 1.2, 0), Vector3.BACK, 3.3), 2.0 - 0.2 / cos(0.5), 1e-3, "The wall, whichever way it stands")
	near(sight.reach(Vector3(0, 1.2, 0), Vector3.LEFT, 3.3), 3.3, 1e-5, "Over the low one")
	near(sight.reach(Vector3(0, 0.6, 0), Vector3.LEFT, 3.3), 1.8, 1e-4, "Not through it")
	near(sight.reach(Vector3(0, 1.2, 0), Vector3.UP, 3.3), 1.15, 1e-4, "Under the ceiling")
	check(sight.reach(Vector3(-1.84, 0.6, 0), Vector3.LEFT, 1.0) == 0.0 and sight.reach(Vector3(-1.84, 0.6, 0), Vector3.RIGHT, 1.0) == 1.0, "Whoever leans on it looks away from it, not through")
	check(sight.fits(Vector3(0, 1.2, 1.0)) and not sight.fits(Vector3(0, 1.2, 2.05)) and not sight.fits(Vector3(0, 2.6, 0)) and sight.fits(Vector3(4, 2.6, 0)), "Room for the eye")
	check(Sight.about(house, Vector3.UP, 4.0, sight, 0.05) == sight and Sight.about(house, Vector3.UP, 4.0, sight, 0.2) != sight, "It looks round again")
	# Outdoors, a floor without a ceiling has none.
	var yard := Ground.new()
	yard.floors = [{"min_x": -3.0, "max_x": 3.0, "min_z": -3.0, "max_z": 3.0, "y": 0.0}]
	var outdoor = Sight.about(yard, Vector3.UP * 1.2, 4.0)
	near(outdoor.reach(Vector3(0, 1.2, 0), Vector3.UP, 3.3), 3.3, 1e-5, "Open sky outdoors")
	check(outdoor.fits(Vector3(0, 2.6, 0)), "No phantom ceiling outdoors")
	# Through a door with the camera high behind one: it stays under the wall over the door, which stops nobody who walks.
	var shop := Ground.new()
	shop.floors = [{"min_x": -4.0, "max_x": 4.0, "min_z": -5.0, "max_z": 5.0, "y": 0.0, "ceiling": 2.7}]
	shop.blocks = {"left": {"at": Vector3(-2.3, 1.0, 0), "size": Vector3(3.4, 2.0, 0.2)}, "right": {"at": Vector3(2.3, 1.0, 0), "size": Vector3(3.4, 2.0, 0.2)}}
	var through := []
	for some in [{}, {"lintel": {"at": Vector3(0, 2.4, 0), "size": Vector3(8, 0.6, 0.2)}}]:
		shop.overheads = some
		check(shop.opens(Vector3(0, 0, 3), Vector3(0, 0, -3), 0.2, 0.2), "Somebody goes through the door")
		var behind := Boom.new()
		var inside := 0
		for i in 330:
			var focus := Vector3(0, 1.18, 2.0 - i / 60.0)
			var eye := behind.place(Sight.about(shop, focus, 4.0), focus, Vector3(0, sin(0.5), cos(0.5)), 2.6, Vector3.RIGHT, 0.2, 0.0 if i == 0 else 1.0 / 60.0)
			if absf(eye.z) < 0.1 and eye.y > 2.1: inside += 1
		through.append(inside)
	check(through[0] > 0 and through[1] == 0, "The eye goes through the wall over a door for %d frames, and with it told for none: %d" % through)


func lenses() -> void:
	var red := StandardMaterial3D.new()
	red.albedo_color = Color.RED
	for turned in [0.0, 0.8]:
		var car := Node3D.new()
		var panel := MeshInstance3D.new()
		panel.mesh = BoxMesh.new()
		panel.material_override = red
		panel.transform = Transform3D(Basis(Vector3.UP, turned), Vector3(2, 0, 0))
		car.add_child(panel)
		# A holder with no mesh yet, and a wire drawn in the lens's material.
		car.add_child(MeshInstance3D.new())
		var wire := MeshInstance3D.new()
		wire.mesh = ArrayMesh.new()
		var ends := []
		ends.resize(Mesh.ARRAY_MAX)
		ends[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(2, 0, 0), Vector3(2.1, 0, 0)])
		wire.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, ends)
		wire.material_override = red
		car.add_child(wire)
		var lens := Lens.cut(car, AABB(Vector3(1, -1, -1), Vector3(2, 2, 2)), func(m): return m == red, 0.01)
		check(lens.get_surface_count() == 1, "Lens found")
		var points: PackedVector3Array = lens.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		check(points.size() == 36, "Whole lens")
		var local := panel.transform.affine_inverse()
		for p in points:
			var q: Vector3 = local * p
			near(maxf(absf(q.x), maxf(absf(q.y), absf(q.z))), 0.51, 1e-3, "Lifted off the lens, not into it")
		check(Lens.cut(car, AABB(Vector3(5, 5, 5), Vector3.ONE), func(_m): return true).get_surface_count() == 0, "Nothing outside the box")
		car.free()


func tessellation() -> void:
	# A tube whose upper half belongs to a hand bone. Splitting it must not
	# open a crack where the split part meets the rest.
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for j in 7:
		for i in 8:
			var a := TAU * i / 8
			points.append(Vector3(cos(a), j * 0.5, sin(a)))
			normals.append(Vector3(cos(a), 0, sin(a)))
			uvs.append(Vector2(i / 8.0, j / 6.0))
			bones.append_array([1 if j > 3 else 0, 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])
	for j in 6:
		for i in 8:
			var a := j * 8 + i
			var b := j * 8 + (i + 1) % 8
			index.append_array([a, b, a + 8, b, b + 8, a + 8])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = index
	for levels in [1, 2]:
		var fine: Array = Refine.surface(arrays, PackedStringArray(["Forearm", "Hand"]), ["Hand"], levels)
		var at: PackedVector3Array = fine[Mesh.ARRAY_VERTEX]
		var ids: PackedInt32Array = fine[Mesh.ARRAY_INDEX]
		check(ids.size() > index.size(), "More triangles")
		var edges := {}
		for i in range(0, ids.size(), 3):
			for k in 3:
				var a := at[ids[i + k]].snappedf(1e-4)
				var b := at[ids[i + (k + 1) % 3]].snappedf(1e-4)
				var key := [a, b] if a < b else [b, a]
				edges[key] = edges.get(key, 0) + 1
		var open := 0
		for key in edges:
			# The two rims of the tube are meant to be open.
			var rim: bool = (key[0].y < 0.01 and key[1].y < 0.01) or (key[0].y > 2.99 and key[1].y > 2.99)
			if edges[key] != 2 and not rim: open += 1
		check(open == 0, "%d cracked edges at level %d" % [open, levels])
		# Rounder: the middle of a split face moves out towards the circle.
		var least := 1.0
		for p in at:
			if p.y > 2.4: least = minf(least, Vector2(p.x, p.z).length())
		check(least > cos(PI / 8) + 0.01, "Rounded towards the true surface")


func legend() -> void:
	var box := Legend.new()
	box.show_rows([])
	check(not box.visible, "a legend that never had anything to show is hidden")
	root.add_child(box)
	box.show_rows([[["E", "Order"]], [], [["WASD", "Walk"], ["F", "Get in", 0.5]]])
	check(box.text == "E Order\nWASD Walk   F Get in", "Words: " + box.text)
	var tall := box.size
	box.show_rows([[["E", "Order"]]])
	check(box.size.y < tall.y and box.size.x < tall.x, "The panel shrinks again")
	box.show_rows([])
	check(not box.visible, "Nothing to say, nothing drawn")
	# A fourth group can arrive after the key chart was first laid out.
	box.columns = PackedFloat32Array([80., 52., 92.])
	var quick := [["N", "On"], ["W", "Walk through the snow"], ["R", "Back"], ["7", "Picture"]]
	var more := [["Ctrl + S", "Save"], ["", ""]]
	box.show_rows([quick, more])
	var room := box.size.x - 2. * box.pad.x
	var need := box._item(more[0]) + box._item(quick[1]) + box._item(quick[2]) + box._item(quick[3])
	check(room >= need + box.gap * 3., "A new group of keys extends beyond its plate")
	var large := box.size.x
	box.show_rows([[["", "5"], ["", "4"], ["", "3"]]])
	check(box.size.x < large and box.size.x == 80. + 52. + 92. + box.pad.x * 2.,
			"A short score table should still use the specified widths")
	box.columns = PackedFloat32Array()
	box.show_rows([quick])
	check(is_equal_approx(box.size.x, box._row(quick) + 2. * box.pad.x), "The unaligned row stays centred")
	var stage := SubViewport.new()
	stage.size = Vector2i(400, 300)
	root.add_child(stage)
	var camera := Camera3D.new()
	stage.add_child(camera)
	await process_frame
	var middle = Marks.place(camera, Vector3(0, 0, -5), Vector2(400, 300))
	check(middle != null and middle.distance_to(Vector2(200, 150)) < 1.0, "A mark ahead")
	check(Marks.place(camera, Vector3(0, 0, 5), Vector2(400, 300)) == null, "No mark behind the camera")
	check(Marks.place(camera, Vector3(50, 0, -5), Vector2(400, 300)) == null, "No mark off the screen")
	box.queue_free()
	stage.queue_free()


func on_the_table() -> void:
	var props = load("res://addons/anka_world/props/carry.gd")
	if not props.has_method("cup") or not props.has_method("sandwich"):
		check(false, "Serving needs a lidded cup and a bun")
		return
	for tint in [Color("2b5845"), Color("9f4224")]:
		var cup: ArrayMesh = props.cup(tint)
		var box := cup.get_aabb()
		near(box.position.y, -0.076, 0.001, "Cup stands on its foot")
		near(box.size.x, 0.096, 0.002, "Cup lid width")
		near(box.end.y, 0.092, 0.002, "Drinking lip height")
		check(cup.get_surface_count() == 1, "One surface for sleeve, lid and rim")
		var parts := cup.surface_get_arrays(0)
		var slot := Vector3.ZERO
		var count := 0
		for i in parts[Mesh.ARRAY_VERTEX].size():
			var vertex: Vector3 = parts[Mesh.ARRAY_VERTEX][i]
			var ink: Color = parts[Mesh.ARRAY_COLOR][i]
			if vertex.y > 0.09 and ink.v < 0.01:
				slot += vertex
				count += 1
		var lip: Vector3 = preload("res://addons/anka_world/gestures/serving.gd").LIP
		check(count > 0 and (slot / count - lip).slide(Vector3.UP).length() < 0.003, "The mouth meets the drinking opening")
	var before := 1.0
	for amount in [1.0, 0.666, 0.333]:
		var bun: ArrayMesh = props.sandwich(amount)
		var box := bun.get_aabb()
		near(box.position.y, -0.046, 0.001, "Heel touches the plate")
		near(box.end.y, 0.060, 0.003, "Toasted cap")
		check(box.size.z < before and box.end.z >= 0.052 and bun.get_surface_count() == 1, "Turn the bite away and keep the next edge in reach")
		before = box.size.z
		var points: PackedVector3Array = bun.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var distance := 1.0
		for point in points:
			distance = minf(distance, point.distance_to(Vector3(0.0, 0.05, 0.042)))
		check(distance < 0.006, "Fresh edge meets the mouth within 6 mm")
