extends SceneTree
# Small houses out of a survey and the gardens round them, from tests/homes.py and tests/traced.py: godot --headless --path . --script tests/anka_homes.gd -- WORK
const Homes := preload("res://addons/anka_world/architecture/homes.gd")
const Bits := preload("res://addons/anka_world/display/bits.gd")
const Town := preload("res://addons/anka_world/streets/town.gd")
const Sheet := preload("res://addons/anka_world/streets/sheet.gd")
const Turf := preload("res://addons/anka_world/planting/turf.gd")

var failed := 0


func check(good: bool, what: String) -> void:
	if good: return
	failed += 1
	print("FAIL ", what)


func _initialize() -> void: run.call_deferred(OS.get_cmdline_user_args()[0])


func corners(homes: Node3D) -> int:
	var out := 0
	for one: MeshInstance3D in homes.get_children():
		for i in one.mesh.get_surface_count(): out += one.mesh.surface_get_array_len(i)
	return out


func run(work: String) -> void:
	for name in ["flat", "steep"]:
		var folder := work.path_join("homes_" + name)
		var once := Homes.new()
		root.add_child(once)
		check(once.open(folder), name + " opens")
		var bits := Bits.new()
		var slowly := Homes.new()
		root.add_child(slowly)
		check(slowly.begin(folder, bits), name + " begins")
		var frames := 1
		while bits.more(0.0): frames += 1
		check(frames > 1 and slowly.get_child_count() == once.get_child_count() and corners(slowly) == corners(once), "%s: the same a bit at a time" % name)
		var names := once.get_children().map(func(n): return String(n.name))
		check(names.has("0_0_base") and names.has("0_0_fine"), "%s: what one sees from afar, and what from near: %s" % [name, names])
		for one: MeshInstance3D in once.get_children():
			check(one.mesh.get_surface_count() <= 3, "three draws a square at most")
			var near := String(one.name).ends_with("fine")
			check((one.visibility_range_end < 200.0) == near and (one.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) == near, "gutters and bars end early and throw no shadow")
			for i in one.mesh.get_surface_count(): check(one.mesh.surface_get_material(i) in [once.looks.wall, once.looks.glass, once.roofs], "each surface has its material")
		var paints: Texture2D = once.looks.wall.get_shader_parameter("palette")
		check(paints != null and paints.get_width() == 32, "and its paints")
		check(once.told.walls.size() >= 8, "walls to run into: %d" % once.told.walls.size())
		once.light(Color(.2, .3, .6), Color(.6, .6, .6), 1.0, 0.0)
		once.queue_free()
		slowly.queue_free()
	for name in ["avenue", "lane"]:
		var town := Town.new()
		root.add_child(town)
		check(town.open(work.path_join(name + "_town")), name + " opens")
		var sheet := Sheet.new()
		sheet.gardens = work.path_join("gardens_" + name)
		sheet.dress(town)
		town.fill(Vector3.ZERO)
		var laid := 0
		for id: String in town.shown:
			var its := sheet.yard(id)
			for mesh: MeshInstance3D in town.shown[id].find_children("*", "MeshInstance3D", true, false):
				for i in mesh.mesh.get_surface_count():
					if mesh.mesh.surface_get_material(i).resource_name != "sheet": continue
					var mat := mesh.get_surface_override_material(i) as ShaderMaterial
					check((mat.get_shader_parameter("gardened") == true) == (its != null), "%s: gardens where there are some" % id)
					if its == null: continue
					laid += 1
					check((mat.get_shader_parameter("yards") as Texture2D).get_width() == 256, "a quarter of a metre a point")
					var at: Vector3 = mat.get_shader_parameter("place")
					var own: Dictionary = town.plan.sections.filter(func(one): return one.id == id)[0]
					check(absf(at.x - own.at[0]) < .01 and absf(at.y - own.at[1]) < .01 and absf(at.z - town.plan.section) < .01, "%s: they lie where they were drawn" % id)
		check(laid > 0, "%s: %d sections with gardens" % [name, laid])
		# Blades stand where those pictures have a lawn, on the ground of the town however it lies.
		var lawn := Vector2.INF
		for id: String in town.shown:
			var its := sheet.yard(id)
			if its == null: continue
			for k in 256 * 256:
				if its.get_pixel(k % 256, k / 256).r > .95:
					lawn = Vector2(int(id.split("_")[1]), int(id.split("_")[2])) * town.plan.section + Vector2(k % 256 + .5, k / 256 + .5) * .25
					break
			if lawn.is_finite(): break
		check(lawn.is_finite(), name + ": a lawn")
		var slope := func(x, z): return 30.0 + .2 * x - .1 * z
		var turf := Turf.new()
		root.add_child(turf)
		turf.setup(sheet.yard, town.plan.section, 1.0, slope)
		var eye := Vector3(lawn.x + 6.0, slope.call(lawn.x, lawn.y) + 1.6, lawn.y - 5.0)
		turf.fill(eye)
		check(turf.lawn.visible, name + ": blades by the lawn")
		var spot: Vector4 = turf.lawn.material.get_shader_parameter("town")
		var map: Image = turf.lawn.material.get_shader_parameter("lawn").get_image()
		var high: Image = turf.lawn.material.get_shader_parameter("heights").get_image()
		var share := (lawn - Vector2(spot.x, spot.y)) / Vector2(spot.z, spot.w)
		check(map.get_pixelv(Vector2i(share * map.get_width())).r > .9, name + ": the map lies where the lawn is")
		var cell := Vector2i(share * high.get_width())
		var middle := Vector2(spot.x, spot.y) + (Vector2(cell) + Vector2.ONE * .5) * spot.z / high.get_width()
		check(absf(high.get_pixelv(cell).r + float(turf.lawn.material.get_shader_parameter("level")) - slope.call(middle.x, middle.y)) < .02, name + ": and so do the heights")
		# On the way the next square is made bit by bit, and until then the old one stays.
		var steps := 0
		while turf.lawn.material.get_shader_parameter("town") == spot and steps < 60:
			steps += 1
			turf.follow(eye + Vector3(6.0, 0, 0))
		check(steps > 5 and steps < 60, "%s: the next square after %d frames" % [name, steps])
		turf.follow(eye + Vector3(4000.0, 0, 0))
		check(not turf.lawn.visible, name + ": no blades where there is no lawn")
		turf.free()
		town.queue_free()
		await process_frame
	if failed == 0: print("ANKA HOMES OK")
	quit(mini(failed, 1))
