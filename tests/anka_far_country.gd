extends SceneTree
## Headless tests for addons/anka_world/landscape/far_country.gd and its shaders
## (fields.gdshader, villages.gdshader, far_trees.gdshader, horizon_rim.gdshader, far_band.gdshader).
## Covers legacy off-by-default compatibility, two unlike invented places from generated data
## (delta_plain with town maps, dykes, canals, 4 house kinds, Still/Canyon/Wet/LightRig grading;
## dry_upland with rolling hills, scattered farms, 3 house kinds, water drawing), outward mesh
## winding, zero houses/trees in water or on dykes, seed uniqueness, and Simple.turned() parity.
##
## Usage:
##   python3 tests/far_country_data.py WORK_DIR
##   godot --headless --path . --quit-after 300 --script tests/anka_far_country.gd -- WORK_DIR

const FarCountry := preload("res://addons/anka_world/landscape/far_country.gd")
const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Clock := preload("res://addons/anka_world/lighting/clock.gd")
const Simple := preload("res://addons/anka_world/display/simple.gd")
const Still := preload("res://addons/anka_world/environment/still.gd")
const Canyon := preload("res://addons/anka_world/environment/canyon.gd")
const Wet := preload("res://addons/anka_world/weather/wet.gd")

const FORBIDDEN := [
	"novino", "ocean_park", "hanoi", "red_river", "dao_xuyen", "da_ton",
	"malibu", "pacific", "bixby", "wanderlust",
]

var _ok := true
var _checks := 0
var _data_dir := ""


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		return
	_ok = false
	push_error("ANKA FAR COUNTRY FAIL: " + msg)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_data_dir = args[0] if not args.is_empty() else ""
	_run.call_deferred()


func _run() -> void:
	await process_frame
	if _data_dir.is_empty() or not FileAccess.file_exists(_data_dir.path_join("delta_plain/meta.json")) or not FileAccess.file_exists(_data_dir.path_join("dry_upland/meta.json")):
		push_error("ANKA FAR COUNTRY FAIL: missing data directory (run python3 tests/far_country_data.py WORK_DIR and pass -- WORK_DIR)")
		quit(1)
		return
	_test_hygiene_and_shaders()
	_test_map_frames_and_meshes()
	_test_flat_river_plain()
	_test_rolling_upland_plateau()
	_test_steep_hills_and_a_hole()
	_test_thousands_stress_and_cost()
	_test_delta_plain_data(_data_dir.path_join("delta_plain"))
	_test_dry_upland_data(_data_dir.path_join("dry_upland"))
	if _ok:
		print("ANKA FAR COUNTRY OK (%d checks)" % _checks)
	quit(0 if _ok else 1)


func _test_hygiene_and_shaders() -> void:
	var files := [
		"res://addons/anka_world/landscape/far_country.gd",
		"res://addons/anka_world/landscape/far_air.gdshaderinc",
		"res://addons/anka_world/landscape/far_band.gdshader",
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


func _test_map_frames_and_meshes() -> void:
	# Unified map frame conversions matching paving/lies and environment/still.
	var r := Rect2(-1200.0, -1000.0, 2400.0, 2000.0)
	var mf := FarCountry.map_frame(r)
	_check(mf == Vector4(-1200.0, -1000.0, 2400.0, 2000.0), "map_frame from Rect2")
	_check(FarCountry.map_frame([-1200.0, -1000.0, 2400.0, 2000.0]) == mf, "map_frame from Array")
	_check(FarCountry.map_frame({"frame": r}) == mf, "map_frame from Dictionary")
	var sf := FarCountry.still_frame(r, 12.0)
	_check(absf(sf.x) < 1e-4 and absf(sf.y) < 1e-4 and absf(sf.z - 1.0 / 2400.0) < 1e-7 and absf(sf.w - 12.0) < 1e-4, "still_frame from map_frame")

	# Unified 24-triangle deformable house mesh: outward winding on all non-degenerate faces, base at y=0..1.
	var hm := FarCountry._house_mesh()
	var hfaces := hm.get_faces()
	_check(hfaces.size() == 72, "unified house mesh has 24 triangles (got %d)" % (hfaces.size() / 3))
	var haabb := hm.get_aabb()
	_check(is_zero_approx(haabb.position.y) and is_equal_approx(haabb.size.y, 1.0), "house mesh base sits at y=0..1")
	var h_out := 0
	for k in range(0, hfaces.size(), 3):
		var geo_n := (hfaces[k + 2] - hfaces[k]).cross(hfaces[k + 1] - hfaces[k])
		if geo_n.length() < 1e-5:
			continue
		geo_n = geo_n.normalized()
		var cen := (hfaces[k] + hfaces[k + 1] + hfaces[k + 2]) / 3.0
		var ref := Vector3(0.0, 0.5, 0.0)
		if geo_n.dot((cen - ref).normalized()) > 0.0:
			h_out += 1
	_check(h_out >= 18, "house mesh triangles wind outward (%d)" % h_out)

	# Rich organic crown mesh: outward winding and root skirt below y=0 so trees never float on slopes.
	var rcm := FarCountry._rich_crown_mesh()
	var rfaces := rcm.get_faces()
	var min_out := 1.0
	for k in range(0, rfaces.size(), 3):
		var geo_n := (rfaces[k + 2] - rfaces[k]).cross(rfaces[k + 1] - rfaces[k]).normalized()
		var cen := (rfaces[k] + rfaces[k + 1] + rfaces[k + 2]) / 3.0
		min_out = minf(min_out, geo_n.dot((cen - Vector3(0.0, 0.45, 0.0)).normalized()))
	_check(rfaces.size() == 147 and rcm.get_aabb().position.y < -0.04 and is_equal_approx(rcm.get_aabb().end.y, 1.0), "rich crown has 49 triangles with root skirt below y=0")
	_check(min_out > 0.15, "rich crown winds outward clockwise (min dot=%.3f)" % min_out)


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
				{"at": [0.0, 0.0], "size": [8.0, 12.0, 8.0], "yaw": 0.0},
				{"at": [2300.0, 2300.0], "size": [8.0, 12.0, 8.0], "yaw": 0.0},
			],
		},
		"trees": {
			"along_fields": 20,
			"spacing": 20.0,
			"lines": [
				[[1400.0, -600.0], [1400.0, 600.0]],
				[[-1500.0, 0.0], [1500.0, 0.0]],
			],
		},
	})
	_check(st.draw_calls == 4, "flat plain uses exactly 4 draw calls (got %d)" % st.draw_calls)
	_check(country.fields_material.shader == FarCountry.FIELDS_SHADER, "off-by-default uses unmodified fields.gdshader")
	_check(country.villages_material.shader == FarCountry.VILLAGES_SHADER, "off-by-default uses unmodified villages.gdshader")
	_check(country.trees_material.shader == FarCountry.TREES_SHADER, "off-by-default uses unmodified far_trees.gdshader")
	_check(country.rim_material.shader == FarCountry.RIM_SHADER, "off-by-default uses unmodified horizon_rim.gdshader")
	_check(country.dykes_node == null and country.canals_node == null, "off-by-default creates no dykes/canals")
	_check(st.houses > 200 and st.trees > 150, "flat plain populated houses=%d trees=%d" % [st.houses, st.trees])
	_check(absf(country.fields_node.position.y - (-6.54)) < 1e-4, "fields plane sits at ground_y - 0.04 (-6.54)")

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

	var crown: Mesh = t_mm.mesh
	var faces := crown.get_faces()
	var min_out := 1.0
	for k in range(0, faces.size(), 3):
		var geo_n := (faces[k + 2] - faces[k]).cross(faces[k + 1] - faces[k]).normalized()
		min_out = minf(min_out, geo_n.dot(((faces[k] + faces[k + 1] + faces[k + 2]) / 3.0 - Vector3(0.0, 0.45, 0.0)).normalized()))
	_check(faces.size() == 90 and is_zero_approx(crown.get_aabb().position.y) and is_equal_approx(crown.get_aabb().size.y, 1.0), "a crown of 30 triangles from the ground to one metre (%d)" % (faces.size() / 3))
	_check(min_out > 0.2, "far tree crown mesh winds outward clockwise (min dot=%.3f)" % min_out)

	country.follow(Vector3(120.0, 42.5, -80.0))
	var expected_above := 42.5 - (-6.5)
	_check(absf(country.rim_node.position.x - 120.0) < 1e-3 and absf(country.rim_node.position.z - (-80.0)) < 1e-3, "rim follows eye XZ")
	_check(absf(country.rim_node.scale.y - expected_above) < 1e-3, "rim scale.y spans eye.y - ground_y (got %.2f expected %.2f)" % [country.rim_node.scale.y, expected_above])
	_check(absf(country.rim_node.position.y - (-6.5 + expected_above * 0.5)) < 1e-3, "rim centre sits halfway between ground_y and eye.y (got %.2f)" % country.rim_node.position.y)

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
			"widths": [0.6, 5.0, 0.0],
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

	_check_stands(country, "upland", false)

	country.follow(Vector3(-400.0, 120.0, 300.0))
	_check(absf(country.rim_node.scale.y - 70.0) < 1e-3 and absf(country.rim_node.position.y - 85.0) < 1e-3,
		"elevated rim spans 50..120 (pos.y=%.1f scale.y=%.1f)" % [country.rim_node.position.y, country.rim_node.scale.y])

	country.queue_free()
	rig.queue_free()


func _drawn_at(faces: TriangleMesh, x: float, z: float) -> float:
	var hit := faces.intersect_ray(Vector3(x, 5000.0, z), Vector3.DOWN)
	return NAN if hit.is_empty() else float(hit.position.y)


func _check_stands(country: Node3D, label: String, base_at_zero: bool) -> void:
	var faces: TriangleMesh = country.fields_node.mesh.generate_triangle_mesh()
	var hangs := 0.0
	var buried := 0.0
	for xf: Transform3D in country.house_poses:
		var low := xf.origin.y if base_at_zero else (xf.origin.y - xf.basis.y.length() * 0.5)
		var middle := _drawn_at(faces, xf.origin.x, xf.origin.z)
		var least := middle
		for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
			var at := xf * Vector3(c.x, 0.0, c.y)
			least = minf(least, _drawn_at(faces, at.x, at.z))
		hangs = maxf(hangs, low - least)
		buried = maxf(buried, least - low)
	var bury_lim := 0.25 if base_at_zero else 0.06
	_check(hangs < 0.06 and buried < bury_lim, "%s: houses stand on the ground that is drawn (hang %.2f m, buried %.2f m)" % [label, hangs, buried])
	var off := 0.0
	for xf: Transform3D in country.tree_poses:
		off = maxf(off, absf(xf.origin.y - _drawn_at(faces, xf.origin.x, xf.origin.z)))
	_check(off < 0.06, "%s: trees stand on the ground that is drawn (%.2f m off)" % [label, off])


func _test_steep_hills_and_a_hole() -> void:
	var hills := func(x: float, z: float) -> float:
		return 60.0 * sin(x * 0.007) * cos(z * 0.006)
	var country := FarCountry.new()
	country.retain_poses = true
	root.add_child(country)
	country.setup(null, {"extent": 20000.0, "subdivisions": 50, "height_fn": hills, "villages": {"count": 12, "density": 0.3}, "trees": {"along_fields": 10},
		"exclude": [Rect2(-700.0, -500.0, 1400.0, 1000.0)], "hole": Rect2(-600.0, -400.0, 1200.0, 800.0)})
	_check(country.house_poses.size() > 100, "steep hills: %d houses" % country.house_poses.size())
	_check_stands(country, "steep hills", false)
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


func _test_delta_plain_data(place_dir: String) -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(place_dir.path_join("meta.json")))
	var rig := Rig.new()
	root.add_child(rig)
	rig.setup({
		"night_meter": 2e-7,
		"adaptation": 0.45,
		"gain_range": Vector2(0.85, 9000.0),
		"grade": meta.grade,
		"air_fog": meta.air_fog,
		"moon_energy": float(meta.moon_energy),
		"city_way": Vector2(meta.city_way[0], meta.city_way[1]),
	})
	rig.sun_direction = Vector3(0.0, sin(deg_to_rad(-6.0)), -cos(deg_to_rad(-6.0))).normalized()
	rig.update_light()
	rig.update_sky()

	var still := Still.new()
	_check(still.open(place_dir.path_join("sky.bin"), meta.still), "delta_plain: still.open failed")
	var canyon := Canyon.new()
	root.add_child(canyon)
	_check(canyon.setup(still), "delta_plain: canyon.setup failed")
	canyon.light(rig)

	var wet := Wet.new()
	var country := FarCountry.new()
	country.retain_poses = true
	root.add_child(country)
	var st := country.setup(rig, {
		"ground_y": float(meta.ground_y),
		"extent": float(meta.extent),
		"subdivisions": int(meta.subdivisions),
		"exclude": meta.exclude,
		"loaded_rect": meta.loaded_rect,
		"depth_safe": true,
		"graded_air": true,
		"wet": true,
		"still": still,
		"canyon": canyon,
		"town": {
			"frame": meta.town_frame,
			"lies": place_dir.path_join("lies.bin"),
			"land": place_dir.path_join("land.bin"),
			"drifts": place_dir.path_join("drifts.bin"),
			"rows": meta.rows,
			"row_of": meta.row_of,
			"water": meta.water_mode,
			"blend": float(meta.town_blend),
		},
		"fields": meta.fields,
		"dykes": meta.dykes,
		"canals": meta.canals,
		"villages": meta.villages,
		"trees": meta.trees,
		"rim": {"radius": 19000.0, "graded": true},
	})
	_check(st.draw_calls == 6, "delta_plain uses 6 draw calls (fields+dykes+canals+villages+trees+rim, got %d)" % st.draw_calls)
	_check(st.dykes == 3 and st.canals == 2, "delta_plain built 3 dykes and 2 canals")
	_check(st.houses > 400 and st.trees > 400, "delta_plain populated houses=%d trees=%d" % [st.houses, st.trees])
	_check(country.fields_material.get_shader_parameter("anka_lies_frame") == FarCountry.map_frame(meta.town_frame), "delta_plain unified map frame on lies")
	_check(country.fields_material.get_shader_parameter("anka_fld_town") == FarCountry.map_frame(meta.town_frame), "delta_plain unified map frame on fields")
	_check(country.fields_material.get_shader_parameter("anka_field_far") != null, "delta_plain bound Still sky visibility field")
	_check(country.fields_material.get_shader_parameter("anka_fld_loaded") == FarCountry.map_frame(meta.loaded_rect), "delta_plain loaded_rect cutout set")

	# Verify ALL 4 data-driven house kinds and multiple roof silhouettes were generated.
	var seen_kinds := {}
	for k in country.house_kinds:
		seen_kinds[k] = seen_kinds.get(k, 0) + 1
	_check(seen_kinds.size() == 4, "delta_plain generated all 4 house kinds (got %d)" % seen_kinds.size())
	var has_gable_or_hip := false
	var has_shed := false
	var has_parapet := false
	for f in country.house_forms:
		if f >= 0.0 and f < 1.0:
			has_gable_or_hip = true
		elif f >= 1.0 and f < 2.0:
			has_shed = true
		elif f >= 2.0:
			has_parapet = true
	_check(has_gable_or_hip and has_shed and has_parapet, "delta_plain generated gable/hip, shed and parapet silhouettes")

	# Verify ZERO houses in water or on dykes, and ZERO trees in water!
	var houses_in_water := 0
	var houses_on_dyke := 0
	for xf: Transform3D in country.house_poses:
		var p := Vector2(xf.origin.x, xf.origin.z)
		if country.is_water(p):
			houses_in_water += 1
		if country.is_on_dyke(p):
			houses_on_dyke += 1
	_check(houses_in_water == 0, "delta_plain: zero houses in water (found %d)" % houses_in_water)
	_check(houses_on_dyke == 0, "delta_plain: zero houses on dykes (found %d)" % houses_on_dyke)

	var trees_in_water := 0
	for xf: Transform3D in country.tree_poses:
		var p := Vector2(xf.origin.x, xf.origin.z)
		if country.is_water(p):
			trees_in_water += 1
	_check(trees_in_water == 0, "delta_plain: zero trees in water (found %d)" % trees_in_water)

	# Sync LightRig evening grading + depth fog + wet + flat fields follow.
	country.sync_light(rig)
	_check(country.rim_material.get_shader_parameter("anka_dusk_glow") == rig.dusk_glow, "delta_plain rim receives dusk glow")
	var df: Vector4 = country.fields_material.get_shader_parameter("anka_fc_depth_fog")
	_check(df.w > 0.05 and is_equal_approx(df.x, float(meta.air_fog.begin)), "delta_plain fields receives LightRig depth fog")

	country.adopt_wet(wet)
	wet.step(0.0, 0.85, true)
	_check(absf(float(country.fields_material.get_shader_parameter("wet")) - 0.85) < 1e-4, "delta_plain wet.adopt updates fields")
	_check(absf(float(country.dykes_material.get_shader_parameter("wet")) - 0.85) < 1e-4, "delta_plain wet.adopt updates dykes")

	# Follow snaps flat fields plane on large camera travel so horizon never ends.
	country.follow(Vector3(3400.0, 95.0, -2800.0))
	_check(absf(country.fields_node.position.x - 3000.0) < 1.0 and absf(country.fields_node.position.z - (-3000.0)) < 1.0, "depth_safe snaps flat fields plane to eye")
	_check(country.rim_node.scale.y > 105.0, "graded rim spans below ground_y and above eye.y")

	country.queue_free()
	canyon.queue_free()
	rig.queue_free()


func _test_dry_upland_data(place_dir: String) -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(place_dir.path_join("meta.json")))
	var amp: Array = meta.hill_amp
	var freq: Array = meta.hill_freq
	var base_y := float(meta.ground_y)
	var hill_fn := func(x: float, z: float) -> float:
		return base_y + float(amp[0]) * sin(x * float(freq[0])) + float(amp[1]) * cos(z * float(freq[1]))

	var rig := Rig.new()
	root.add_child(rig)
	rig.setup({"grade": meta.grade, "air_fog": meta.air_fog, "moon_energy": float(meta.moon_energy)})
	rig.sun_direction = Clock.new(float(meta.latitude), float(meta.declination), 15.0).sun()
	rig.update_light()
	rig.update_sky()

	var still := Still.new()
	_check(still.open(place_dir.path_join("sky.bin"), meta.still), "dry_upland: still.open failed")

	var country := FarCountry.new()
	country.retain_poses = true
	root.add_child(country)
	var cfg := {
		"ground_y": base_y,
		"extent": float(meta.extent),
		"subdivisions": int(meta.subdivisions),
		"height_fn": hill_fn,
		"exclude": meta.exclude,
		"loaded_rect": meta.loaded_rect,
		"depth_safe": true,
		"graded_air": true,
		"wet": 0.4,
		"still": still,
		"town": {
			"frame": meta.town_frame,
			"lies": place_dir.path_join("lies.bin"),
			"land": place_dir.path_join("land.bin"),
			"drifts": place_dir.path_join("drifts.bin"),
			"rows": meta.rows,
			"row_of": meta.row_of,
			"water": meta.water_mode,
			"water_color": meta.water_color,
			"blend": float(meta.town_blend),
		},
		"fields": meta.fields,
		"villages": meta.villages,
		"trees": meta.trees,
	}
	var st := country.setup(rig, cfg)
	_check(st.draw_calls == 4, "dry_upland without dykes/canals stays at 4 draw calls (got %d)" % st.draw_calls)
	_check(st.houses > 120 and st.trees > 150, "dry_upland populated houses=%d trees=%d" % [st.houses, st.trees])
	_check(absf(float(country.fields_material.get_shader_parameter("anka_fld_water_cutout"))) < 1e-4, "dry_upland draws unloaded town pond water")
	_check(absf(float(country.fields_material.get_shader_parameter("wet")) - 0.4) < 1e-4, "dry_upland initial wet value applied")

	var seen_kinds := {}
	for k in country.house_kinds:
		seen_kinds[k] = seen_kinds.get(k, 0) + 1
	_check(seen_kinds.size() == 3, "dry_upland generated all 3 house kinds (got %d)" % seen_kinds.size())
	_check_stands(country, "dry_upland", true)

	# Changing village seed produces genuinely different placements (no two alike).
	var first_poses := country.house_poses.duplicate()
	var cfg2 := cfg.duplicate(true)
	cfg2.villages.seed = int(meta.villages.seed) + 1
	country.setup(rig, cfg2)
	var differed := first_poses.size() != country.house_poses.size()
	if not differed:
		for i in mini(first_poses.size(), 10):
			if first_poses[i].origin.distance_to(country.house_poses[i].origin) > 1.0:
				differed = true
				break
	_check(differed, "dry_upland: changing village seed alters house placements")

	country.queue_free()
	rig.queue_free()
