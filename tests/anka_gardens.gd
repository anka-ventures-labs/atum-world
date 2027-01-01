extends SceneTree
## A pair of hanging lamps. The bulbs determine both night light centres.
## A gate between them. The leaves determine the footprint, including the open angles.
const Kit := preload("res://addons/anka_world/roadside/kit.gd")
const Grounds := preload("res://addons/anka_world/roadside/grounds.gd")

class Feet:
	extends RefCounted
	var boxes := []
	func add_walls(_rows: Array) -> void: pass
	func furnish(rows: Array) -> void: boxes = rows

var failed := false

func check(ok: bool, what: String) -> void:
	if ok: return
	failed = true
	push_error(what)


func light(tall: float, reach: float, arms: int) -> void:
	var style := {"height": tall, "arm": reach, "lantern": true, "arms": arms}
	var mesh := Kit.lamp(style)
	var data := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var where := []
	for k in arms:
		var spot := Kit.lamp_at(style, k)
		where.append(spot)
		check(spot.is_equal_approx(Vector3(reach if k == 0 else -reach, tall, 0)), "Lantern hangs in the plane of the street")
		var included := false
		var box := AABB()
		for i in points.size():
			if colors[i].a > 0.01 or points[i].x * spot.x < 0: continue
			box = box.expand(points[i]) if included else AABB(points[i], Vector3.ZERO)
			included = true
		check(included and box.has_point(spot) and box.get_center().distance_to(spot) < 0.02, "Light inside globe")
	check(data[Mesh.ARRAY_INDEX].size() <= 3 * 1350, "Keep a long avenue affordable")
	print("LANTERNS ", where, " triangles ", data[Mesh.ARRAY_INDEX].size() / 3)


func house(angle: float) -> void:
	var how := {"rough": 0.68, "cap_rough": 0.6, "gate": {"crest": 0.22, "high": 1.85, "swing": angle, "pier_high": 2.0}}
	var row := {"main": true, "turn": -0.7, "post": 0.42, "wide": 3.0, "at": [5.0, 0.0, -7.0], "look": "garden"}
	var gate := Grounds.gate(how, row)
	var points: PackedVector3Array = gate.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var peak := 0.0
	for pt in points:
		if absf(pt.x) < 1.36: peak = maxf(peak, pt.y)
	check(peak > 2.04 and peak < 2.12, "Crowned gate leaves")
	var data := Grounds.pier(how).surface_get_arrays(0)
	var tones: PackedColorArray = data[Mesh.ARRAY_COLOR]
	check(absf(tones[0].a - 0.68) < 0.01, "Pier finish")
	var style := Grounds.new()
	style.book = {"gates":[row], "walls":[]}
	var feet := Feet.new()
	style.furnish(feet, {"garden": how})
	check(feet.boxes.size() == 4, "Footing includes the two posts and both leaves")
	var pose := Transform3D(Basis(Vector3.UP, row.turn), Vector3(5, 0, -7))
	for j in range(2, feet.boxes.size()):
		var box: Array = feet.boxes[j]
		var hinge := -1.0 if j == 2 else 1.0
		var yaw := angle * -hinge
		var mid := pose * (Vector3(hinge * 1.5, 0, 0) + Basis(Vector3.UP, yaw) * Vector3(-hinge * 0.735, 0, 0))
		check(Vector2(mid.x, mid.z).distance_to(Vector2(box[0], box[1])) < 0.002 and absf(box[2] - 0.735) < 0.001 and absf(box[4] - row.turn - yaw) < 0.001, "Leaf bounds follow the hinge")
	style.free()


## Bars drawn as steel near by and as one pane far off have to be the same bars.
func bars() -> void:
	var how := {"base": 0.5, "high": 1.9, "bars": 0.15}
	var long := 3.0
	var whole := Grounds.bay(how, long).surface_get_arrays(0)
	var wall := Grounds.bay(how, long, false).surface_get_arrays(0)
	var steel := Grounds.bars(how, long).surface_get_arrays(0)
	check(whole[Mesh.ARRAY_INDEX].size() == wall[Mesh.ARRAY_INDEX].size() + steel[Mesh.ARRAY_INDEX].size(), "Wall and bars are the whole bay")
	var middles := {}
	for i in steel[Mesh.ARRAY_VERTEX].size():
		var told: Vector2 = steel[Mesh.ARRAY_TEX_UV2][i]
		var at: Vector3 = steel[Mesh.ARRAY_VERTEX][i]
		if told.y > 0.03: check(is_equal_approx(told.x, at.x), "A rail is cut where it is")
		else:
			check(absf(absf(at.x - told.x) - Grounds.BAR * 0.5) < 1e-4, "A bar goes as a whole")
			middles[snappedf(told.x, 0.001)] = true
	var pane := Grounds.pane_of_bars(how, long).surface_get_arrays(0)
	var told: Vector2 = pane[Mesh.ARRAY_TEX_UV2][0]
	var own: PackedFloat32Array = pane[Mesh.ARRAY_CUSTOM0]
	check(middles.size() == 20 and is_equal_approx(told.y, Grounds.BAR), "Twenty bars")
	# As bars_far.gdshader counts them.
	for k in 20: check(middles.has(snappedf((k + 0.5) * told.x - own[3], 0.001)), "The pane has a bar where the steel one is")
	check(is_equal_approx(own[0], 0.68) and is_equal_approx(own[1], 1.78) and is_equal_approx(own[2], 1.9), "Its rails and tips are as high")
	var a: Color = pane[Mesh.ARRAY_COLOR][0]
	var b: Color = steel[Mesh.ARRAY_COLOR][0]
	check(absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.02 and absf(a.a - b.a) < 0.01, "It has their colour")
	check(Grounds.bars({"base": 1.0, "high": 1.1}) == null and Grounds.pane_of_bars({"base": 1.0, "high": 1.1}) == null, "A plain wall has no bars")
	print("BARS ", middles.size(), " steel triangles ", steel[Mesh.ARRAY_INDEX].size() / 3)


## The same for the leaves of a gate, with and without a crown.
func leaves() -> void:
	for how: Dictionary in [{"gate": {"crest": 0.22, "high": 1.85, "swing": 0.0, "bars": 0.13}}, {"gate": {"leaf": "bars"}}]:
		var row := {"main": true, "post": 0.42, "wide": 3.2}
		var p := Grounds.look(how)
		var whole := Grounds.gate(how, row).surface_get_arrays(0)
		var rest := Grounds.gate(how, row, false).surface_get_arrays(0)
		var steel := Grounds.leaf_bars(how, row.wide).surface_get_arrays(0)
		check(whole[Mesh.ARRAY_INDEX].size() == rest[Mesh.ARRAY_INDEX].size() + 2 * steel[Mesh.ARRAY_INDEX].size(), "Gate and bars are the whole gate")
		# Each corner of a leaf stands where the whole gate has one. The arc has five sides and is turned round on one of the two, hence a centimetre.
		var there := {}
		for at: Vector3 in whole[Mesh.ARRAY_VERTEX]: there[at.snappedf(0.01)] = true
		var near := func(at: Vector3) -> bool:
			for x in [-0.01, 0.0, 0.01]: for y in [-0.01, 0.0, 0.01]: for z in [-0.01, 0.0, 0.01]: if there.has((at + Vector3(x, y, z)).snappedf(0.01)): return true
			return false
		var hung := Grounds.leaves(p, row)
		check(hung.size() == 2, "Two leaves")
		for pose in hung:
			var lost := 0
			for at: Vector3 in steel[Mesh.ARRAY_VERTEX]: if not near.call(pose * at): lost += 1
			check(lost == 0, "Leaves hang where they did: %d corners do not" % lost)
		var middles := {}
		var top := 0.0
		for i in steel[Mesh.ARRAY_VERTEX].size():
			var told: Vector2 = steel[Mesh.ARRAY_TEX_UV2][i]
			if told.y < 0.03: middles[snappedf(told.x, 0.001)] = true
			top = maxf(top, steel[Mesh.ARRAY_VERTEX][i].y)
		var pane := Grounds.pane_of_leaf(how, row.wide).surface_get_arrays(0)
		var each: Vector2 = pane[Mesh.ARRAY_TEX_UV2][0]
		var own: PackedFloat32Array = pane[Mesh.ARRAY_CUSTOM0]
		var more: PackedFloat32Array = pane[Mesh.ARRAY_CUSTOM1]
		# As bars_far.gdshader counts them.
		var seen := 0
		for k in roundi(own[3] * 2.0 / each.x):
			var x := (k + 0.5) * each.x - own[3]
			if absf(x) >= more[2]: continue
			seen += 1
			check(middles.has(snappedf(x, 0.001)) or middles.has(snappedf(x - 0.0005, 0.001)) or middles.has(snappedf(x + 0.0005, 0.001)), "The pane has a bar where the steel one is")
		check(seen == middles.size(), "As many bars: %d and %d" % [seen, middles.size()])
		check(absf(own[2] + more[1] - top) < 0.03, "Its free end is as high")
		print("LEAF ", seen, " steel triangles ", steel[Mesh.ARRAY_INDEX].size() / 3)
	check(Grounds.leaves(Grounds.look({"gate": {"leaf": "lattice"}}), {"wide": 8.0}).is_empty(), "A sliding gate has no leaves")


func neighbours() -> void:
	var grounds := Grounds.new()
	var ware := StandardMaterial3D.new()
	var first := {"main": true, "name": "", "turn": -0.7, "post": 0.42, "wide": 3.0, "at": [5.0, 0.0, -7.0], "look": "garden", "repeat": true, "plot": 35}
	var next := first.merged({"at": [15.0, 0.0, -7.0], "plot": 36}, true)
	grounds.book = {"gates": [first, next], "walls": [], "boards": [], "flats": []}
	grounds.build({"garden": {"gate": {"crest": 0.22, "swing": 1.25}}}, ware, RefCounted.new())
	check(grounds.get_child_count() == 2, "One visible draw for both neighbours plus near shadows")
	var face := grounds.get_child(0) as MultiMeshInstance3D
	var shade := grounds.get_child(1) as MultiMeshInstance3D
	if face and shade:
		check(face.multimesh.instance_count == 2 and face.multimesh == shade.multimesh, "Share the two poses")
		check(face.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and shade.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "No second visible gate")
		check(face.material_override == ware and shade.material_override == ware and face.visibility_range_end > shade.visibility_range_end, "Same finish and a shorter shadow range")
	else: check(false, "Repeat plain gates across plots")
	grounds.free()


func _initialize() -> void:
	light(3.25, 0.49, 2)
	light(4.1, 0.62, 1)
	check(Kit.lamp_at().is_equal_approx(Vector3(0, 8.25, 1.648)), "Keep the standard road light")
	house(0.0)
	house(1.25)
	neighbours()
	bars()
	leaves()
	if not failed: print("GARDEN FURNITURE OK")
	quit(1 if failed else 0)
