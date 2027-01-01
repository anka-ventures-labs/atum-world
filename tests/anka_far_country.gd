extends SceneTree
## Headless tests for addons/anka_world/landscape/far_country.gd and its 4 shaders
## (fields.gdshader, villages.gdshader, far_trees.gdshader, horizon_rim.gdshader).
## Covers two unlike contexts (flat low river plain at y=-6.5 with wet ditches and
## rolling upland dry-grain plateau at y=+50 with height_fn), open-data + rule generation,
## exclusion zones, rim elevation math, 4-draw-call stress test on thousands of items,
## and Compatibility Simple.turned() parity.

const FarCountry := preload("res://addons/anka_world/landscape/far_country.gd")
const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Clock := preload("res://addons/anka_world/lighting/clock.gd")
const Simple := preload("res://addons/anka_world/display/simple.gd")

const FORBIDDEN := [
	"novino", "ocean_park", "hanoi", "red_river", "dao_xuyen", "da_ton",
	"malibu", "pacific", "bixby", "wanderlust",
]

var _ok := true
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		return
	_ok = false
	push_error("ANKA FAR COUNTRY FAIL: " + msg)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_test_hygiene_and_shaders()
	_test_flat_river_plain()
	_test_rolling_upland_plateau()
	_test_steep_hills_and_a_hole()
	_test_thousands_stress_and_cost()
	if _ok:
		print("ANKA FAR COUNTRY OK (%d checks)" % _checks)
	quit(0 if _ok else 1)


func _test_hygiene_and_shaders() -> void:
	var files := [
		"res://addons/anka_world/landscape/far_country.gd",
		"res://addons/anka_world/landscape/fields.gdshader",
		"res://addons/anka_world/landscape/villages.gdshader",
		"res://addons/anka_world/landscape/far_trees.gdshader",
		"res://addons/anka_world/landscape/horizon_rim.gdshader",
	]
	for rel in files:
		var text := FileAccess.get_file_as_string(rel)
		_check(not text.is_empty(), "file exists: " + rel)
		var low := text.to_lower()
		for word in FORBIDDEN:
			_check(not low.contains(word), "%s must not mention '%s'" % [rel, word])
		var at := text.find("res://")
		while at >= 0:
			_check(text.substr(at).begins_with("res://addons/anka_world/"), "%s reaches outside addon" % rel)
			at = text.find("res://", at + 6)
		if rel.ends_with(".gdshader"):
			var sh: Shader = load(rel)
			_check(sh != null and not sh.get_shader_uniform_list().is_empty(), "shader compiles: " + rel)
			var adapted := Simple.turned(sh.code)
			_check(Simple.turned(adapted) == adapted, "Simple.turned idempotent on " + rel)


func _test_flat_river_plain() -> void:
	var rig := Rig.new()
	root.add_child(rig)
	rig.setup({})
	rig.sun_direction = Clock.new(21.0, 10.0, 9.0).sun()
	rig.update_light()
	rig.update_sky()

	var ex_a := Rect2(-1200.0, -900.0, 2400.0, 1800.0)
	var ex_b := Rect2(2000.0, 2000.0, 600.0, 600.0)
	var country := FarCountry.new()
	country.retain_poses = true
	root.add_child(country)
	var st := country.setup(rig, {
		"ground_y": -6.5,
		"extent": 30000.0,
		"exclude": [ex_a, ex_b],
		"fields": {
			"block": [320.0, 240.0],
			"widths": [0.5, 6.0, 3.0],
		},
		"villages": {
			"count": 24,
			"density": 0.45,
			"inner_radius": 1500.0,
			"outer_radius": 5500.0,
			"records": [
				{"at": [1800.0, 100.0], "size": [6.0, 9.0, 14.0], "yaw": 0.3, "wall": Color(0.75, 0.72, 0.65)},
				# Inside ex_a -> MUST be excluded!
				{"at": [0.0, 0.0], "size": [8.0, 12.0, 8.0], "yaw": 0.0},
				# Inside ex_b -> MUST be excluded!
				{"at": [2300.0, 2300.0], "size": [8.0, 12.0, 8.0], "yaw": 0.0},
			],
		},
		"trees": {
			"along_fields": 20,
			"spacing": 20.0,
			"lines": [
				[[1400.0, -600.0], [1400.0, 600.0]],
				# Crosses ex_a in the middle -> interior trees MUST be excluded!
				[[-1500.0, 0.0], [1500.0, 0.0]],
			],
		},
	})
	_check(st.draw_calls == 4, "flat plain uses exactly 4 draw calls (got %d)" % st.draw_calls)
	_check(st.houses > 200 and st.trees > 150, "flat plain populated houses=%d trees=%d" % [st.houses, st.trees])
	_check(absf(country.fields_node.position.y - (-6.54)) < 1e-4, "fields plane sits at ground_y - 0.04 (-6.54)")

	# Verify EVERY house respects exclusion zones and sits cleanly on ground_y=-6.5.
	var v_mm: MultiMesh = country.villages_node.multimesh
	_check(country.house_poses.size() == v_mm.instance_count, "house_poses matches MultiMesh count")
	var bad_ex_h := 0
	var max_y_err_h := 0.0
	for xf: Transform3D in country.house_poses:
		var p2 := Vector2(xf.origin.x, xf.origin.z)
		if ex_a.has_point(p2) or ex_b.has_point(p2):
			bad_ex_h += 1
		var h := xf.basis.y.length()
		var base_y := xf.origin.y - h * 0.5
		max_y_err_h = maxf(max_y_err_h, absf(base_y - (-6.5)))
	_check(bad_ex_h == 0, "zero houses inside exclusion rects (found %d)" % bad_ex_h)
	_check(max_y_err_h < 1e-3, "all houses sit on ground_y=-6.5 (max err %.4f)" % max_y_err_h)

	# Verify EVERY tree respects exclusion zones and sits on ground_y=-6.5.
	var t_mm: MultiMesh = country.trees_node.multimesh
	_check(country.tree_poses.size() == t_mm.instance_count, "tree_poses matches MultiMesh count")
	var bad_ex_t := 0
	var max_y_err_t := 0.0
	for xf: Transform3D in country.tree_poses:
		var p2 := Vector2(xf.origin.x, xf.origin.z)
		if ex_a.has_point(p2) or ex_b.has_point(p2):
			bad_ex_t += 1
		max_y_err_t = maxf(max_y_err_t, absf(xf.origin.y - (-6.5)))
	_check(bad_ex_t == 0, "zero trees inside exclusion rects (found %d)" % bad_ex_t)
	_check(max_y_err_t < 1e-3, "all trees sit on ground_y=-6.5 (max err %.4f)" % max_y_err_t)

	# Every triangle of a crown faces outward, and the crown comes down to the ground.
	var crown: Mesh = t_mm.mesh
	var faces := crown.get_faces()
	var min_out := 1.0
	for k in range(0, faces.size(), 3):
		var geo_n := (faces[k + 2] - faces[k]).cross(faces[k + 1] - faces[k]).normalized()
		min_out = minf(min_out, geo_n.dot(((faces[k] + faces[k + 1] + faces[k + 2]) / 3.0 - Vector3(0.0, 0.45, 0.0)).normalized()))
	_check(faces.size() == 90 and is_zero_approx(crown.get_aabb().position.y) and is_equal_approx(crown.get_aabb().size.y, 1.0), "a crown of 30 triangles from the ground to one metre (%d)" % (faces.size() / 3))
	_check(min_out > 0.2, "far tree crown mesh winds outward clockwise (min dot=%.3f)" % min_out)

	# Verify horizon rim tracks eye above negative ground_y=-6.5 (NOT hardcoded y=0).
	country.follow(Vector3(120.0, 42.5, -80.0))
	var expected_above := 42.5 - (-6.5) # 49.0 m
	_check(absf(country.rim_node.position.x - 120.0) < 1e-3 and absf(country.rim_node.position.z - (-80.0)) < 1e-3, "rim follows eye XZ")
	_check(absf(country.rim_node.scale.y - expected_above) < 1e-3, "rim scale.y spans eye.y - ground_y (got %.2f expected %.2f)" % [country.rim_node.scale.y, expected_above])
	_check(absf(country.rim_node.position.y - (-6.5 + expected_above * 0.5)) < 1e-3, "rim centre sits halfway between ground_y and eye.y (got %.2f)" % country.rim_node.position.y)

	# Night window glow toggle.
	country.set_night(0.9, 1.6, 0.5)
	_check(absf(float(country.villages_material.get_shader_parameter("anka_vlg_night")) - 0.9) < 1e-4, "set_night updates anka_vlg_night")

	country.queue_free()
	rig.queue_free()


func _test_rolling_upland_plateau() -> void:
	var rig := Rig.new()
	root.add_child(rig)
	rig.setup({})
	rig.sun_direction = Clock.new(47.0, 15.0, 11.0).sun()
	rig.update_light()
	rig.update_sky()

	var hill_fn := func(x: float, z: float) -> float:
		return 50.0 + 18.0 * sin(x * 0.0008) + 12.0 * cos(z * 0.0006)

	var country := FarCountry.new()
	country.retain_poses = true
	root.add_child(country)
	var st := country.setup(rig, {
		"ground_y": 50.0,
		"extent": 20000.0,
		"subdivisions": 40,
		"height_fn": hill_fn,
		"exclude": [Rect2(-500.0, -500.0, 1000.0, 1000.0)],
		"fields": {
			"block": [480.0, 380.0],
			"parcel": [45.0, 55.0, 110.0, 70.0],
			"crops": [Color(0.28, 0.22, 0.09), Color(0.14, 0.16, 0.06), Color(0.22, 0.17, 0.08), Color(0.17, 0.12, 0.07)],
			"shares": [0.40, 0.72, 0.88],
			"widths": [0.6, 5.0, 0.0], # dry uplands: no water ditches
		},
		"villages": {
			"centres": [
				{"at": [1800.0, -1400.0], "radius": 130.0, "density": 0.35, "yaw": 0.4},
				{"at": [-2200.0, 1600.0], "radius": 150.0, "density": 0.30, "yaw": 1.1},
			],
			"storeys": [1, 2],
			"roof_tones": [Color(0.20, 0.18, 0.17), Color(0.26, 0.14, 0.10), Color(0.32, 0.29, 0.25)],
		},
		"trees": {
			"along_fields": 12,
			"inner_radius": 900.0,
			"outer_radius": 3800.0,
			"points": [{"at": [900.0, 900.0], "height": 11.0, "radius": 4.5}],
		},
	})
	_check(st.draw_calls == 4, "rolling upland uses 4 draw calls (got %d)" % st.draw_calls)
	_check(st.villages == 2 and st.houses > 30, "open-data centres generated 2 hamlets (houses=%d)" % st.houses)

	# Verify displaced fields mesh follows hill_fn in the middle AND has tilted slope normals.
	var arr := country.fields_node.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var max_mesh_err := 0.0
	var tilted_normals := 0
	for i in verts.size():
		var v := verts[i]
		var want_y: float = hill_fn.call(v.x, v.z) - 0.04
		max_mesh_err = maxf(max_mesh_err, absf(v.y - want_y))
		if absf(norms[i].x) + absf(norms[i].z) > 0.004:
			tilted_normals += 1
		if i % 200 == 0: _check(absf(norms[i].length() - 1.0) < 1e-3, "upland vertex normal unit length")
	_check(max_mesh_err < 1e-3, "upland mesh vertices follow height_fn (max err %.4f)" % max_mesh_err)
	_check(tilted_normals > verts.size() / 2, "upland mesh carries sloped normals (%d/%d tilted)" % [tilted_normals, verts.size()])

	_check_stands(country, "upland")

	# Verify horizon rim above elevated ground_y=+50.
	country.follow(Vector3(-400.0, 120.0, 300.0))
	_check(absf(country.rim_node.scale.y - 70.0) < 1e-3 and absf(country.rim_node.position.y - 85.0) < 1e-3,
		"elevated rim spans 50..120 (pos.y=%.1f scale.y=%.1f)" % [country.rim_node.position.y, country.rim_node.scale.y])

	country.queue_free()
	rig.queue_free()


## The ground that is drawn, straight down from above, whatever the country says of itself.
func _drawn_at(faces: TriangleMesh, x: float, z: float) -> float:
	var hit := faces.intersect_ray(Vector3(x, 5000.0, z), Vector3.DOWN)
	return NAN if hit.is_empty() else float(hit.position.y)


## No corner of a house hangs over the ground that is drawn, and none is buried to the windows. Trees stand on it.
func _check_stands(country: Node3D, name: String) -> void:
	var faces: TriangleMesh = country.fields_node.mesh.generate_triangle_mesh()
	var hangs := 0.0
	var buried := 0.0
	for xf: Transform3D in country.house_poses:
		var low := xf.origin.y - xf.basis.y.length() * 0.5
		var middle := _drawn_at(faces, xf.origin.x, xf.origin.z)
		var least := middle
		for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
			var at := xf * Vector3(c.x, 0.0, c.y)
			least = minf(least, _drawn_at(faces, at.x, at.z))
		hangs = maxf(hangs, low - least)
		buried = maxf(buried, least - low)
	_check(hangs < 0.06 and buried < 0.06, "%s: houses stand on the ground that is drawn (hang %.2f m, buried %.2f m)" % [name, hangs, buried])
	var off := 0.0
	for xf: Transform3D in country.tree_poses:
		off = maxf(off, absf(xf.origin.y - _drawn_at(faces, xf.origin.x, xf.origin.z)))
	_check(off < 0.06, "%s: trees stand on the ground that is drawn (%.2f m off)" % [name, off])


func _test_steep_hills_and_a_hole() -> void:
	# Hills shorter than the cells of the plane, so the ground that is drawn is not the ground of the function.
	var hills := func(x: float, z: float) -> float:
		return 60.0 * sin(x * 0.007) * cos(z * 0.006)
	var country := FarCountry.new()
	country.retain_poses = true
	root.add_child(country)
	country.setup(null, {"extent": 20000.0, "subdivisions": 50, "height_fn": hills, "villages": {"count": 12, "density": 0.3}, "trees": {"along_fields": 10},
		"exclude": [Rect2(-700.0, -500.0, 1400.0, 1000.0)], "hole": Rect2(-600.0, -400.0, 1200.0, 800.0)})
	_check(country.house_poses.size() > 100, "steep hills: %d houses" % country.house_poses.size())
	_check_stands(country, "steep hills")
	# Where a place has ground of its own the plane leaves a hole, or its coarse hills come through that ground.
	_check(country.fields_material.get_shader_parameter("anka_fld_hole") == Vector4(-600.0, -400.0, 1200.0, 800.0), "the hole reaches the shader")
	_check("anka_fld_hole" in FarCountry.FIELDS_SHADER.code, "the shader knows the hole")
	country.queue_free()


func _test_thousands_stress_and_cost() -> void:
	var country := FarCountry.new()
	root.add_child(country)
	var st := country.setup(null, {
		"ground_y": 0.0,
		"exclude": [Rect2(-1400.0, -1400.0, 2800.0, 2800.0)],
		"villages": {
			"count": 72,
			"density": 0.55,
			"inner_radius": 1800.0,
			"outer_radius": 8500.0,
		},
		"trees": {
			"along_fields": 60,
			"spacing": 16.0,
			"inner_radius": 1600.0,
			"outer_radius": 8000.0,
		},
	})
	_check(st.draw_calls == 4, "stress test stays at 4 draw calls (got %d)" % st.draw_calls)
	_check(st.houses >= 3000 and st.trees >= 1500, "stress test built thousands of houses (%d) and trees (%d)" % [st.houses, st.trees])
	_check(st.build_ms < 5000.0, "stress test build within budget (%.1f ms)" % st.build_ms)
	print("far country stress: %d villages, %d houses, %d trees, %d draw calls, build %.1f ms" % [
		st.villages, st.houses, st.trees, st.draw_calls, st.build_ms])
	country.clear()
	_check(country.fields_node == null and country.villages_node == null and country.trees_node == null and country.rim_node == null, "clear() releases all nodes")
	country.queue_free()
