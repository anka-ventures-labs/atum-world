extends SceneTree
# The two invented streets of tests/traced.py with the colours of their ground: python3 tests/traced.py WORK, then godot --script tests/anka_sheet.gd -- WORK

const Town := preload("res://addons/anka_world/streets/town.gd")
const Sheet := preload("res://addons/anka_world/streets/sheet.gd")

var failed := 0


func check(good: bool, what: String) -> void:
	if good: return
	failed += 1
	print("FAIL ", what)


func _initialize() -> void: run.call_deferred(OS.get_cmdline_user_args()[0])


# Whether a linear colour's chromaticity (CIE 1931, D65) lies inside four corners given in order, and how much of all light it is.
func inside(colour: Color, corners: Array) -> bool:
	var x := 0.4124564 * colour.r + 0.3575761 * colour.g + 0.1804375 * colour.b
	var y := 0.2126729 * colour.r + 0.7151522 * colour.g + 0.0721750 * colour.b
	var z := 0.0193339 * colour.r + 0.1191920 * colour.g + 0.9503041 * colour.b
	var p := Vector2(x, y) / (x + y + z)
	var turn := 0.0
	for k in corners.size():
		var a: Vector2 = corners[k]
		var b: Vector2 = corners[(k + 1) % corners.size()]
		var side := (b - a).cross(p - a)
		if side != 0.0 and turn != 0.0 and signf(side) != signf(turn): return false
		if side != 0.0: turn = side
	return true


func run(work: String) -> void:
	# Paint by numbers: the yellow line and the white one lie inside the boxes that the United States set for pavement markings by day
	# (23 CFR 655, appendix to subpart F, table 5), and are brighter than its 25 and 35 % of all light.
	var yellow: Color = Sheet.TINTS.line_yellow[1]
	var white: Color = Sheet.TINTS.line_white[1]
	check(inside(yellow, [Vector2(0.560, 0.440), Vector2(0.490, 0.510), Vector2(0.420, 0.440), Vector2(0.460, 0.400)]) and yellow.get_luminance() > 0.25 and yellow.g / yellow.r > 0.62,
		"the yellow line is the federal yellow, and not orange: %s" % yellow)
	check(inside(white, [Vector2(0.355, 0.355), Vector2(0.305, 0.305), Vector2(0.285, 0.325), Vector2(0.335, 0.375)]) and white.get_luminance() > 0.35, "the white line is the federal white: %s" % white)
	check(not inside(Color(0.60, 0.12, 0.02), [Vector2(0.560, 0.440), Vector2(0.490, 0.510), Vector2(0.420, 0.440), Vector2(0.460, 0.400)]), "orange is taken for yellow")
	# The avenue has a photograph and is dressed before anything of it is there, the lane has none and is dressed afterwards.
	for row in [["avenue_town", true], ["lane_town", false]]:
		var town := Town.new()
		root.add_child(town)
		check(town.open(work.path_join(row[0])), row[0] + " opens")
		var sheet := Sheet.new()
		if row[1]: sheet.dress(town)
		town.fill(Vector3.ZERO)
		if not row[1]: sheet.dress(town)
		var seen := 0
		for id: String in town.shown:
			for mesh: MeshInstance3D in town.shown[id].find_children("*", "MeshInstance3D", true, false):
				for i in mesh.mesh.get_surface_count():
					if mesh.mesh.surface_get_material(i).resource_name != "sheet": continue
					seen += 1
					var mat := mesh.get_surface_override_material(i) as ShaderMaterial
					check(mat != null and mat.shader == Sheet.SHADER, "every ground of %s is drawn by the sheet" % row[0])
					if mat == null: continue
					check((mat.get_shader_parameter("photographed") == true) == row[1], "colours only where there is a photograph")
					var kinds: PackedInt32Array = mat.get_shader_parameter("kinds")
					check(kinds[town.plan.sheet.find("road")] == 0 and kinds[town.plan.sheet.find("kerb")] == 2, "each finish is what it is called")
					if not row[1]: check(kinds[town.plan.sheet.find("concrete_road")] == 6 and kinds[town.plan.sheet.find("path")] != 6, "a street of concrete has its joints between the lanes")
					var most := 0.0
					var uv: PackedVector2Array = mesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_TEX_UV]
					for p in uv: most = maxf(most, p.x)
					check(most < town.plan.sheet.size(), "and no triangle is of a kind that nobody named")
					if row[1]:
						var at: Vector3 = mat.get_shader_parameter("place")
						var own: Dictionary = town.plan.sections.filter(func(one): return one.id == id)[0]
						check(absf(at.x - own.at[0]) < 0.01 and absf(at.y - own.at[1]) < 0.01 and absf(at.z - town.plan.section) < 0.01, "a section has the photograph of its own ground")
						check((mat.get_shader_parameter("colours") as Texture2D).get_width() == 128, "as large as it was made")
						check(mat.get_shader_parameter("light")[kinds.find(4)] == mat.get_shader_parameter("light")[0] or kinds[0] != 0, "paint lies on asphalt")
		check(seen == town.shown.size() and seen > 5, "%s: %d sections" % [row[0], seen])
		town.queue_free()
		await process_frame
	# Pictures that a section carries itself are those that lie in one file for all, and they go with it. With a photograph and without one.
	for name in ["avenue_town", "lane_town"]:
		var two := []
		for at in [name, name + "_carried"]:
			var town := Town.new()
			root.add_child(town)
			town.open(work.path_join(at))
			var sheet := Sheet.new()
			sheet.gardens = work.path_join(at + "_yards")
			sheet.dress(town)
			town.fill(Vector3.ZERO)
			two.append([town, sheet])
		var some := 0
		for id: String in two[0][0].shown:
			for what in ["picture", "yard"]:
				var a: Image = two[0][1].call(what, id)
				var b: Image = two[1][1].call(what, id)
				some += int(a != null)
				check((a == null) == (b == null) and (a == null or a.get_data() == b.get_data()), "%s: the %s of %s is the same out of its own file" % [name, what, id])
		check(some >= two[0][0].shown.size() - 1, "%s has %d pictures to compare" % [name, some])
		check(not two[1][1]._brought.is_empty(), name + ": some were carried")
		two[1][0].follow(Vector3(1e5, 0, 0))
		check(two[1][1]._brought.is_empty(), name + ": none stays when its section goes")
		for pair in two: pair[0].queue_free()
	if failed == 0: print("ANKA SHEET OK")
	quit(mini(failed, 1))
