extends SceneTree
# Unit, zero-cost-when-off, Novino-anchor-compatibility, and two-unlike-places tests for
# fronts/, paving/, lagoon/, environment/mirror.gd and environment/skyline.gd.
#
#   godot --headless --path . --script tests/anka_walls_and_water.gd -- WORK_DIR

const Fronts := preload("res://addons/anka_world/fronts/fronts.gd")
const Paving := preload("res://addons/anka_world/paving/paving.gd")
const Lagoon := preload("res://addons/anka_world/lagoon/lagoon.gd")
const Mirror := preload("res://addons/anka_world/environment/mirror.gd")
const Skyline := preload("res://addons/anka_world/environment/skyline.gd")
const Surroundings := preload("res://addons/anka_world/surroundings.gd")
const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Novino := preload("res://tests/fixtures/novino_walls_and_water.gd")

var failed := false


func check(cond: bool, msg: String) -> void:
	if cond:
		return
	failed = true
	push_error("FAIL: " + msg)


func _has_uniform(shader: Shader, uniform_name: String) -> bool:
	return shader != null and shader.get_shader_uniform_list().any(func(u): return u.name == uniform_name)


func _check_novino_anchors() -> void:
	var errs := Novino.verify_anchors()
	check(errs.is_empty(), "Novino shader anchors broken:\n  " + "\n  ".join(errs))
	# Verify that shaders patched with Novino's exact pairs still compile cleanly in Godot.
	var cell_s := Novino.fronts_shader("cell", Novino.WALLS_OCCLUSION.cell)
	check(cell_s != null and not cell_s.get_shader_uniform_list().is_empty(), "Novino patched cell.gdshader failed to compile")
	var shell_s := Novino.fronts_shader("shell", Novino.WALLS_OCCLUSION.shell + Novino.WALLS_FLAT)
	check(shell_s != null and not shell_s.get_shader_uniform_list().is_empty(), "Novino patched shell.gdshader failed to compile")
	var wet_s := Novino.wet_street_shader(Paving.SHADER)
	check(wet_s != null and not wet_s.get_shader_uniform_list().is_empty(), "Novino patched laid.gdshader failed to compile")
	# Hand-injected anchor fault: breaking any key anchor string must be caught by Novino.change()
	var broken_shell := FileAccess.get_file_as_string(Novino.FRONTS_DIR + "shell.gdshader").replace("if (!glass && !inside) color *=", "if (!glass && !inside) col *=")
	check(Novino.change(broken_shell, Novino.WALLS_FLAT).is_empty(), "anchor guard failed to catch broken shell.gdshader line")
	var broken_pool := FileAccess.get_file_as_string(Novino.POOL_SHADER).replace(Novino.POOL_ANCHOR, "MODEL_MATRIX[3].xyz)); }")
	check(not broken_pool.contains(Novino.POOL_ANCHOR), "anchor guard failed to catch broken pool.gdshader line")
	var broken_laid := FileAccess.get_file_as_string(Novino.PAVING_SHADER).replace("	SPECULAR = shine;", "	SPECULAR = 0.35;")
	check(Novino.change(broken_laid, Novino.MIRROR_WET_STREET_HEAD + Novino.MIRROR_WET_STREET_BODY).is_empty(), "anchor guard failed to catch broken laid.gdshader line")


func _check_zero_cost_off(place_dir: String) -> void:
	var styles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(place_dir.path_join("styles.json")))
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(place_dir.path_join("meta.json")))
	# Default Fronts: unmodified shaders, no opt-in uniforms, 2 materials
	var f := Fronts.new()
	root.add_child(f)
	check(f.setup(styles, place_dir.path_join("fronts")), "default fronts setup failed")
	check(f._solid.shader == load("res://addons/anka_world/fronts/cell.gdshader"), "default fronts._solid should use unmodified cell.gdshader")
	check(f._shell.shader == load("res://addons/anka_world/fronts/shell.gdshader"), "default fronts._shell should use unmodified shell.gdshader")
	check(not _has_uniform(f._solid.shader, "anka_front_trading"), "default fronts should not define anka_front_trading")
	check(not _has_uniform(f._solid.shader, "anka_front_shop_lamp"), "default fronts should not define anka_front_shop_lamp")
	check(not _has_uniform(f._shell.shader, "anka_front_flat"), "default fronts should not define anka_front_flat")
	check(f.materials().size() == 2, "default fronts.materials() should have 2 entries")
	f.free()

	# Default Paving: unmodified laid.gdshader, no mirror or film uniforms
	var p := Paving.new()
	var rows := {"road": {"scan": "asphalt", "metres": 2.0, "low": [0.2, 0.2, 0.2], "high": [0.35, 0.35, 0.35], "street": true}}
	check(p.open("res://assets/finish/common", rows), "default paving open failed")
	var mat := p.material("road")
	check(mat.shader == Paving.SHADER, "default paving should use unmodified laid.gdshader")
	check(not _has_uniform(mat.shader, "anka_mirror_picture"), "default paving should not define anka_mirror_picture")
	check(not _has_uniform(mat.shader, "anka_street_lamps"), "default paving should not define anka_street_lamps")

	# Default Lagoon: unmodified still.gdshader and strand.gdshader
	var l := Lagoon.new()
	root.add_child(l)
	check(l.open(place_dir.path_join("shores.glb.bin"), meta.water, "res://assets/finish/common"), "default lagoon open failed")
	var water_mat: ShaderMaterial = l.materials["lake"]
	var shore_mat: ShaderMaterial = l.materials["lake shore"]
	check(water_mat.shader == load("res://addons/anka_world/lagoon/still.gdshader"), "default lagoon should use unmodified still.gdshader")
	check(shore_mat.shader == load("res://addons/anka_world/lagoon/strand.gdshader"), "default lagoon shore should use unmodified strand.gdshader")
	check(not _has_uniform(water_mat.shader, "anka_mirror_picture"), "default lagoon should not define anka_mirror_picture")
	check(not _has_uniform(water_mat.shader, "anka_water_skyline"), "default lagoon should not define anka_water_skyline")
	check(not _has_uniform(shore_mat.shader, "anka_sand_tread"), "default lagoon shore should not define anka_sand_tread")
	l.free()


func _check_fronts_settings(place_dir: String, label: String, upper_override: Dictionary) -> void:
	var styles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(place_dir.path_join("styles.json")))
	var cam := Camera3D.new()
	cam.fov = 58.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(4.0, 1.7, 9.5), Vector3(8.0, 2.3, 0.0))

	var f := Fronts.new()
	root.add_child(f)
	f.beside = FileAccess.get_file_as_bytes(place_dir.path_join("beside.bin"))
	f.apart = true
	f.fitted = true
	f.lived = true
	f.shops = true
	f.weathered_paint = true
	f.dull_glass = true
	f.occlude_panes = true
	f.sparing = true
	f.watched = cam
	f.upper_walls = upper_override
	check(f.setup(styles, place_dir.path_join("fronts")), "%s: fronts setup failed" % label)

	# Verify defines and compiled uniforms
	for mat in [f._solid, f._panes, f._shell, f._blind]:
		check(mat.shader.code.contains("#define ANKA_SHOPS\n"), "%s: missing ANKA_SHOPS" % label)
		check(mat.shader.code.contains("#define ANKA_WEATHERED_PAINT\n"), "%s: missing ANKA_WEATHERED_PAINT" % label)
		check(mat.shader.code.contains("#define ANKA_DULL_GLASS\n"), "%s: missing ANKA_DULL_GLASS" % label)
		check(mat.shader.code.contains("#define ANKA_PANE_OCCLUSION\n"), "%s: missing ANKA_PANE_OCCLUSION" % label)
		check(_has_uniform(mat.shader, "anka_front_trading"), "%s: missing anka_front_trading uniform" % label)
		check(_has_uniform(mat.shader, "anka_front_shop_lamp"), "%s: missing anka_front_shop_lamp uniform" % label)

	check(f._shell.shader.code.contains("#define ANKA_FLAT_SHELL\n"), "%s: missing ANKA_FLAT_SHELL" % label)
	check(_has_uniform(f._shell.shader, "anka_front_flat"), "%s: missing anka_front_flat uniform" % label)
	check(f.materials().size() == 5, "%s: apart + sparing should expose 5 materials (got %d)" % [label, f.materials().size()])
	check(f._flat.shader == f._shell.shader, "%s: _flat should share _shell.shader" % label)
	check(f._flat.get_shader_parameter("anka_front_flat") == true, "%s: _flat should set anka_front_flat=true" % label)

	# trading() propagates to all fronts materials and adopted spill material
	var spill := ShaderMaterial.new()
	spill.shader = load("res://addons/anka_world/fronts/spill.gdshader")
	f.adopt(spill)
	f.trading(0.85, 1.35)
	for mat in f.materials() + [spill]:
		check(is_equal_approx(float(mat.get_shader_parameter("anka_front_trading")), 0.85), "%s: trading not propagated" % label)
	check(is_equal_approx(float(f._panes.get_shader_parameter("anka_front_shop_lamp")), 1.35), "%s: shop_lamp not propagated" % label)
	check(_has_uniform(spill.shader, "anka_spill_reach") and _has_uniform(spill.shader, "anka_spill_lift") and _has_uniform(spill.shader, "anka_spill_strength"), "%s: spill uniforms missing" % label)

	# goods() + upper_walls override
	f.goods("res://assets/goods/shops")
	var uppers = f._solid.get_shader_parameter("anka_front_upper")
	if uppers != null:
		var over: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/goods/shops/rooms/rooms.json")).layers.filter(func(n): return n.begins_with("over."))
		for trade_name in upper_override:
			var idx := f._trades.find(trade_name)
			if idx >= 0:
				var want_idx := over.find("over." + str(upper_override[trade_name]))
				check((int(uppers[idx]) & 3) == want_idx, "%s: upper_walls override for %s not applied" % [label, trade_name])

	# Shop helpers and named()
	check(f.named(), "%s: named() should be true in headless" % label)
	var srows := f.shop_strips()
	check(srows.size() > 0, "%s: shop_strips() found no shops" % label)
	var place0 := f.strip_place(srows[0])
	check(place0.origin.is_finite() and absf(place0.basis.z.length() - 1.0) < 1e-3, "%s: strip_place invalid" % label)
	check(Fronts.sign_row(0.42, 6) >= 0 and Fronts.sign_row(0.42, 6) < 6, "%s: sign_row out of range" % label)

	# Sparing culling vs all cells: looking south (away from north buildings) should cull more cells into _flats
	f.near = 60.0
	f.shade = 35.0
	f.fill(Vector3(4.0, 1.7, 9.5))
	var seen_facing := _count_visible_instances(f._seen_nodes)
	cam.look_at_from_position(Vector3(4.0, 1.7, 9.5), Vector3(4.0, 1.7, 50.0))
	f.follow(Vector3(4.0, 1.7, 9.5))
	var seen_away := _count_visible_instances(f._seen_nodes)
	var flat_away := f._flats.multimesh.visible_instance_count if f._flats and f._flats.visible else 0
	check(seen_facing > 0, "%s: sparing drew 0 cells when facing walls" % label)
	check(flat_away > 0, "%s: culled walls missing from flat fallback strips" % label)
	# Turning sparing off restores all cells in range (strictly more than either culled direction)
	f.sparing = false
	f.follow(Vector3(4.0, 1.7, 9.5))
	var seen_all := _count_visible_instances(f._seen_nodes)
	check(seen_all > seen_facing and seen_all > seen_away, "%s: sparing=true did not cull cells (%d facing, %d away, %d all)" % [label, seen_facing, seen_away, seen_all])

	f.free()
	cam.free()


func _count_visible_instances(nodes: Dictionary) -> int:
	var total := 0
	for node: MultiMeshInstance3D in nodes.values():
		if not node.visible:
			continue
		var mm := node.multimesh
		total += mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	return total


func _check_part_b(place_dir: String, label: String) -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(place_dir.path_join("meta.json")))
	var rect: Array = meta.town_rect
	var town_v := Vector4(rect[0], rect[1], rect[2], rect[3])

	var rig := Rig.new()
	root.add_child(rig)
	rig.setup()
	var cam := Camera3D.new()
	cam.fov = 58.0
	root.add_child(cam)

	# Paving mirror + wet_film settings
	var paving := Paving.new()
	paving.mirror = true
	paving.wet_film = true
	var rows := {
		"road": {"scan": "asphalt", "metres": 2.4, "low": [0.16, 0.16, 0.17], "high": [0.34, 0.34, 0.35], "street": true, "grain": 0.8},
		"pavement": {"scan": "paver", "metres": 2.0, "low": [0.42, 0.40, 0.37], "high": [0.64, 0.61, 0.57], "joint": [0.4, 0.4, 0.01, 0.5]},
	}
	check(paving.open("res://assets/finish/common", rows, {"land": Paving.map(place_dir.path_join("land.bin"), true), "near_": Paving.map(place_dir.path_join("near.bin")), "town": town_v, "town_near": town_v, "pools": true}), "%s: paving open failed" % label)
	var mat := paving.material("")
	check(_has_uniform(mat.shader, "anka_mirror_picture") and _has_uniform(mat.shader, "anka_mirror_on"), "%s: paving mirror uniforms missing" % label)
	check(_has_uniform(mat.shader, "anka_wet_film") and _has_uniform(mat.shader, "anka_street_lamps") and _has_uniform(mat.shader, "anka_car_count"), "%s: paving wet_film uniforms missing" % label)

	# Lagoon reflections + detailed_shore settings
	var lakes := Lagoon.new()
	root.add_child(lakes)
	lakes.reflections = true
	lakes.detailed_shore = true
	check(lakes.open(place_dir.path_join("shores.glb.bin"), meta.water, "res://assets/finish/common"), "%s: lagoon open failed" % label)
	var water_mat: ShaderMaterial = lakes.materials["lake"]
	var shore_mat: ShaderMaterial = lakes.materials["lake shore"]
	check(_has_uniform(water_mat.shader, "anka_mirror_picture") and _has_uniform(water_mat.shader, "anka_water_skyline") and _has_uniform(water_mat.shader, "anka_water_lamps") and _has_uniform(water_mat.shader, "shines_from"), "%s: lagoon water uniforms missing" % label)
	check(_has_uniform(shore_mat.shader, "anka_sand_tread") and _has_uniform(shore_mat.shader, "beach"), "%s: lagoon shore uniforms missing" % label)
	var places := lakes.water_places()
	check(places.size() == 1 and places[0].faces.size() >= 6, "%s: water_places empty" % label)
	lakes.set_water_layer(Mirror.SELF)
	lakes.bind_rig(rig)

	# Wish 07: Lagoon ripple_octaves & sky_rays browser budgets.
	var lakes_lite := Lagoon.new()
	root.add_child(lakes_lite)
	lakes_lite.reflections = true
	lakes_lite.ripple_octaves = 7
	lakes_lite.sky_rays = 3
	check(lakes_lite.open(place_dir.path_join("shores.glb.bin"), meta.water, "res://assets/finish/common"), "%s: lite lagoon open failed" % label)
	var lite_code: String = (lakes_lite.materials["lake"] as ShaderMaterial).shader.code
	check(lite_code.contains("#define ANKA_WATER_RIPPLES 7") and lite_code.contains("#define ANKA_WATER_RAYS 3"), "%s: lagoon budget defines missing" % label)
	lakes_lite.free()
	var lakes_noref := Lagoon.new()
	root.add_child(lakes_noref)
	lakes_noref.reflections = false
	lakes_noref.sky_rays = 2
	check(lakes_noref.open(place_dir.path_join("shores.glb.bin"), meta.water, "res://assets/finish/common"), "%s: noref lagoon open failed" % label)
	check((lakes_noref.materials["lake"] as ShaderMaterial).shader == load("res://addons/anka_world/lagoon/still.gdshader"), "%s: sky_rays alone should reuse the default shader" % label)
	lakes_noref.free()
	check(lite_code.contains("pow(0.74,") and not lite_code.contains("pow(0.027,"), "Ripple spacing must retain the original wavelength endpoints")
	check(lite_code.contains("abs(2 * w_i + 1 - ANKA_WATER_RAYS) <= 1"), "Even ray counts must treat both central rays alike")
	for budget in [[-1, -2, 3, 1], [15, 10, 13, 5], [6, 2, 6, 2], [5, 4, 5, 4]]:
		var test := Lagoon.new()
		test.reflections = true
		test.ripple_octaves = budget[0]
		test.sky_rays = budget[1]
		check(test.open(place_dir.path_join("shores.glb.bin"), meta.water, "res://assets/finish/common"), "lagoon budget open")
		var shader: Shader = test.materials["lake"].shader
		var header := shader.code.get_slice("render_mode", 0)
		check(header.contains("ANKA_WATER_RIPPLES %d" % budget[2]) and header.contains("ANKA_WATER_RAYS %d" % budget[3]) and not shader.get_shader_uniform_list().is_empty(), "Invalid budget %s" % [budget])
		test.free()

	# Wish 09: anka_bills() stays unrolled (no `for` loop that breaks Chrome ANGLE/NVIDIA depth prepass).
	var front_inc := FileAccess.get_file_as_string("res://addons/anka_world/fronts/front.gdshaderinc")
	var bills_at := front_inc.find("void anka_bills(")
	var bills_body := front_inc.substr(bills_at, 320) if bills_at >= 0 else ""
	check(bills_at >= 0 and not bills_body.contains("for (") and bills_body.contains("anka_bill(color, along, high, pixel, 0.0);\n\tanka_bill(color, along, high, pixel, 1.0);"), "%s: anka_bills() must keep both calls in order" % label)

	# Skyline ring + lamp rings
	var skyline := Skyline.new()
	skyline.open(place_dir.path_join("town/buildings.json"))
	var heads := PackedVector3Array()
	for row in meta.lamps:
		heads.append(Vector3(row[0], row[1], row[2]))
	skyline.hang(heads, place_dir.path_join("lies.bin"), rect)
	skyline.streets = true
	skyline.step(Vector3(0.0, 2.0, 14.0), true)
	# North direction (z < 0) has tall buildings 14 m away -> elevation 10 deg is blocked; high elevation 70 deg is open
	check(not skyline.open_to(Vector3(0.0, 0.15, -1.0).normalized()), "%s: skyline should block low ray toward north buildings" % label)
	check(skyline.open_to(Vector3(0.0, 0.95, -0.3).normalized()), "%s: skyline should clear high ray over roofs" % label)
	check(skyline.hidden(Vector3(0.0, 2.0, 14.0), Vector3(0.0, 4.0, -25.0)), "%s: point behind north buildings should be hidden" % label)
	check(not skyline.hidden(Vector3(0.0, 2.0, 14.0), Vector3(0.0, 4.0, 30.0)), "%s: point over open lake should not be hidden" % label)
	var rim_data := skyline.rim()
	var max_slope := 0.0
	for x in range(0, rim_data.size(), 2):
		max_slope = maxf(max_slope, rim_data[x])
	check(max_slope > 0.5, "%s: skyline ring max roof slope too low (%f)" % [label, max_slope])
	var lamp_img := skyline.lamps_image()
	var found_lamps := 0
	if lamp_img:
		for x in lamp_img.get_width():
			if lamp_img.get_pixel(x, 0).a > 0.0:
				found_lamps += 1
	check(found_lamps > 0, "%s: skyline found no waterside lamps" % label)
	var street_img := skyline.streets_image()
	var found_street := 0
	if street_img:
		for x in street_img.get_width():
			if street_img.get_pixel(x, 0).a > 0.0:
				found_street += 1
	check(found_street > 0, "%s: skyline found no street lamps" % label)
	_check_parts(place_dir, heads, rect, skyline, label)
	lakes.bind_skyline(skyline)
	paving.street_lamps(skyline.over_streets, Vector3(1.0, 0.85, 0.65), 1.0)
	paving.car_lamps([Vector4(5.0, 0.7, 6.0, 8.0)], [Vector3(1.0, 0.9, 0.8)])
	check(int(mat.get_shader_parameter("anka_car_count")) == 1, "%s: car_lamps count wrong" % label)
	lakes.light(rig, Vector3(0.32, 0.30, 0.28), Vector3(0.08, 0.06, 0.04))

	# Mirror node: water vs wet street selection, priority, off switch
	var mirror := Mirror.new()
	root.add_child(mirror)
	mirror.fine = 0.5
	mirror.setup(cam, rig.environment, places)
	mirror.street(paving.materials())

	# Facing lake from close shore -> lake mirror active, street mirror off
	cam.look_at_from_position(Vector3(0.0, 2.5, 15.5), Vector3(0.0, 1.0, 45.0))
	mirror.step(0.85, true)
	check(mirror.active() and is_equal_approx(mirror.active_level(), float(meta.water.lake.level)), "%s: lake should claim mirror near shore (got active=%s level=%f)" % [label, mirror.active(), mirror.active_level()])
	check(float(water_mat.get_shader_parameter("anka_mirror_on")) == 1.0 and float(mat.get_shader_parameter("anka_mirror_on")) == 0.0, "%s: mirror_on flags wrong at lake" % label)

	# The lake behind the houses draws nothing; between them and over their roofs it is there
	var to_lake := Vector3(0.0, -2.0, 45.0)
	cam.look_at_from_position(Vector3(-11.0, 1.7, -18.0), to_lake)
	mirror.step(0.0, true)
	check(mirror.active(), "%s: without a sight test the lake should claim the mirror through the houses" % label)
	mirror.sight = skyline.sight
	mirror.step(0.0, true)
	check(not mirror.active(), "%s: the lake behind the houses should not draw the mirror" % label)
	mirror.step(0.85, true)
	check(mirror.active() and is_equal_approx(mirror.active_level(), 0.0), "%s: a wet street should get the mirror that hidden water leaves" % label)
	cam.look_at_from_position(Vector3(-1.0, 1.7, -18.0), to_lake)
	mirror.step(0.0, true)
	check(mirror.active(), "%s: the lake should be seen between two houses" % label)
	cam.look_at_from_position(Vector3(-11.0, 24.0, -18.0), to_lake)
	mirror.step(0.0, true)
	check(mirror.active(), "%s: the lake should be seen over the roofs" % label)
	var land := Image.create(40, 40, false, Image.FORMAT_R8)
	land.fill_rect(Rect2i(10, 10, 10, 10), Color8(skyline.house_code, 0, 0))
	var small := Skyline.new()
	small.hang(PackedVector3Array(), land, [0, 0, 40, 40])
	check(absf(small.sight(Vector3(15.0, 1.7, 2.0), Vector2(0, 1), 50.0) - 8.0) < 1.6, "%s: a house 8 m away ends the view there" % label)
	check(small.sight(Vector3(15.0, 1.7, 15.0), Vector2(0, 1), 50.0) == 50.0, "%s: whoever stands in a house looks out of it" % label)
	check(small.sight(Vector3(25.0, 1.7, 2.0), Vector2(0, 1), 50.0) == 50.0, "%s: beside the house the view is free" % label)
	cam.look_at_from_position(Vector3(0.0, 2.5, 15.5), Vector3(0.0, 1.0, 45.0))
	mirror.step(0.0, true)
	check(mirror.active(), "%s: the lake should keep the mirror on its own shore" % label)
	mirror.sight = Callable()

	# Far from lake (> water_priority=6m) on wet street -> street mirror active, lake mirror off
	cam.look_at_from_position(Vector3(0.0, 1.7, 4.0), Vector3(15.0, 1.7, 4.0))
	mirror.step(0.85, true)
	check(mirror.active() and is_equal_approx(mirror.active_level(), 0.0), "%s: wet street should claim mirror away from lake" % label)
	check(float(mat.get_shader_parameter("anka_mirror_on")) == 1.0 and float(water_mat.get_shader_parameter("anka_mirror_on")) == 0.0, "%s: mirror_on flags wrong on wet street" % label)
	var added := mat.duplicate() as ShaderMaterial
	mirror.street([mat, added])
	mirror.step(0.85)
	check(mat.get_shader_parameter("anka_mirror_on") == 1.0 and added.get_shader_parameter("anka_mirror_on") == 1.0,
		"%s: streamed and existing streets must both reflect while wet" % label)
	var evicted: WeakRef = weakref(added)
	added = null
	check(evicted.get_ref() == null, "%s: mirror retained an evicted street material" % label)

	# Dry street facing away from lake -> mirror inactive
	cam.look_at_from_position(Vector3(0.0, 1.7, 4.0), Vector3(0.0, 1.7, -20.0))
	mirror.step(0.0, true)
	check(not mirror.active() and float(mat.get_shader_parameter("anka_mirror_on")) == 0.0, "%s: dry street facing away from lake should not activate mirror" % label)

	# on = false disables mirror even at lake
	cam.look_at_from_position(Vector3(0.0, 2.5, 15.5), Vector3(0.0, 1.0, 45.0))
	mirror.on = false
	mirror.step(0.85, true)
	check(not mirror.active() and float(water_mat.get_shader_parameter("anka_mirror_on")) == 0.0, "%s: mirror.on=false did not disable mirror" % label)

	mirror.on = true
	mirror.step(0.85, true)
	mirror.setup(cam, null, [])
	mirror.step(0.85)
	check(not mirror.active() and water_mat.get_shader_parameter("anka_mirror_on") == 0.0 and mat.get_shader_parameter("anka_mirror_on") == 0.0,
		"%s: a new place without water or paving inherited the previous mirror" % label)
	skyline.open([])
	skyline.step(Vector3(0.0, 2.0, 14.0), true)
	check(skyline.lamps_image() == null and skyline.streets_image() == null and not skyline.hidden(Vector3(0, 2, 14), Vector3(0, 4, -25)),
		"%s: an empty place inherited the last town's lamps or land cover" % label)
	mirror.street([mat])
	mirror.step(0.85)
	check(mirror.active(), "%s: replacement street should reflect" % label)
	cam.free()
	mirror.step(0.85)
	check(not mirror.active() and mat.get_shader_parameter("anka_mirror_on") == 0.0, "%s: lost camera left the mirror rendering" % label)
	skyline.close()
	mirror.free()
	lakes.free()
	rig.free()


func _check_no_place_names() -> void:
	var forbidden := ["hanoi", "ocean park", "novino", "sapphire", "vinhomes", "vinuni", "vietnam", "pho ", "bun cha"]
	for folder in ["res://addons/anka_world/fronts/", "res://addons/anka_world/paving/", "res://addons/anka_world/lagoon/", "res://addons/anka_world/environment/"]:
		for file in DirAccess.get_files_at(folder):
			if not file.get_extension() in ["gd", "gdshader", "gdshaderinc"]:
				continue
			var text := FileAccess.get_file_as_string(folder + file).to_lower()
			for word in forbidden:
				# Allow "vietnamese" only in existing boards.gd font subset tag if already present
				if word == "vietnam" and file == "boards.gd":
					continue
				check(not text.contains(word), "%s%s contains forbidden place/game word '%s'" % [folder, file, word])


# Where there are no worker threads, as in a browser, the same rings come a part in each frame. Their sum is what a thread reckons at once.
func _check_parts(place_dir: String, heads: PackedVector3Array, rect: Array, whole: Skyline, label: String) -> void:
	var slow := Skyline.new()
	slow.parts = 8
	slow.open(place_dir.path_join("town/buildings.json"))
	slow.hang(heads, place_dir.path_join("lies.bin"), rect)
	slow.streets = true
	var eye := Vector3(0.0, 2.0, 14.0)
	slow.step(eye, true)
	check(_same_rings(slow, whole), "%s: a skyline in parts should be that of a thread" % label)
	# The eye goes on, and the work is done over several frames.
	var there := eye + Vector3(12.0, 0.0, 3.0)
	slow.step(there)
	check(slow.rim() == whole.rim(), "%s: one frame should not do all of it" % label)
	# A new lamp pass must wait for the roof slices that decide which heads it can see.
	check(slow.lamps_image() != null and slow.lamps_image().get_data() == whole.lamps_image().get_data(), "partial lamp table published")
	for i in 23: slow.step(there)
	var other := Skyline.new()
	other.parts = 1
	other.open(place_dir.path_join("town/buildings.json"))
	other.hang(heads, place_dir.path_join("lies.bin"), rect)
	other.streets = true
	other.step(there, true)
	check(_same_rings(slow, other), "%s: frame by frame it should come to the same" % label)
	check(other.rim() != whole.rim(), "%s: the eye did not move far enough to prove anything" % label)
	var simple := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	check(slow.picture.get_format() == (Image.FORMAT_RGH if simple else Image.FORMAT_RGF), "%s: a browser cannot blend 32 bits" % label)
	slow.close()
	other.close()


func _same_rings(a: Skyline, b: Skyline) -> bool:
	if not a.lamps_image() or not b.lamps_image() or not a.streets_image() or not b.streets_image(): return false
	return a.rim() == b.rim() and a.lamps_image().get_data() == b.lamps_image().get_data() and a.streets_image().get_data() == b.streets_image().get_data()


func _check_drop(path: String) -> void:
	for loading in [true, false]:
		var ring := Skyline.new()
		ring.parts = 1
		ring.streets = true
		ring.open([])
		ring.hang(PackedVector3Array([Vector3(3, 4, 2)]), path, [-100, -100, 200, 200])
		if not loading:
			ring.step(Vector3.ZERO, true)
			ring.step(Vector3(20, 2, 0))
		var ref: WeakRef = weakref(ring)
		ring = null
		check(ref.get_ref() == null, "worker retained its skyline (loading %s)" % loading)
		if ref.get_ref(): ref.get_ref().close()


func _check_rebuild() -> void:
	var water := Image.create(16, 16, false, Image.FORMAT_R8)
	water.fill(Color8(9, 0, 0))
	var frame := [-100, -100, 200, 200]
	var eye := Vector3(0, 2, 0)
	var heads := PackedVector3Array()
	for i in 24:
		heads.append(Vector3(8 + i, 4, -0.1))
	for count in [1, 8]:
		var ring := Skyline.new()
		ring.parts = count
		ring.open([])
		ring.hang(heads, water, frame)
		ring.step(eye, true)
		check(ring.streets_image() == null, "street table allocated while disabled")
		ring.streets = true
		ring.step(eye, true)
		check(ring.streets_image() != null and ring.streets_image().get_pixel(ring.street_bins - 1, 0).r == 8, "stationary eye missed street lamps")
		ring.step(eye + Vector3(3, 0, 0))
		ring.streets = false
		ring.hang(PackedVector3Array(), water, frame)
		for i in 20: ring.step(eye)
		check(ring.lamps_image() == null and ring.streets_image() == null, "old lamps survived replacement")
		ring.close()

	var slow := Skyline.new()
	slow.parts = 8
	slow.lamp_bins = 11
	slow.street_bins = 5
	slow.streets = true
	slow.open([])
	slow.hang(heads, water, frame)
	slow.step(eye, true)
	check(slow.lamps_image() != null and slow.lamps_image().get_pixel(10, 0).r == 8 and slow.streets_image().get_pixel(4, 0).r == 8, "last bins lost with uneven or small tables")
	var front := [{"top": 12, "fronts": []}]
	for i in 8: front[0].fronts.append([5, -4, 5, 4])
	slow.open(front)
	var far := PackedVector3Array()
	for i in 24: far.append(Vector3(30 + i, 4, -0.1))
	slow.hang(far, water, frame)
	slow.step(Vector3(12, 2, 0), true)
	check(slow.lamps_image().get_pixel(10, 0).a > 0, "test needs a lamp in view")
	for i in 24: slow.step(eye)
	check(slow.lamps_image().get_pixel(10, 0).a == 0, "lamps used the previous roof ring after crossing a wall")
	slow.open([])
	slow.hang(heads, water, frame)
	slow.step(eye, true)
	slow.step(eye + Vector3(3, 0, 0))
	slow.lamp_power = 0.0
	for i in 18: slow.step(eye + Vector3(3, 0, 0))
	check(slow.lamps_image().get_pixel(10, 0).a == 0.0, "lamp power changed partway through a table")
	slow.trees = Vector2(0.5, 40.0)
	slow.step(eye + Vector3(3, 0, 0), true)
	check(slow.rim()[0] == 0.5, "stationary roof settings were ignored")
	slow.trees = Vector2(0.012, 500)
	var bound := slow.picture
	slow.round_size = 33
	slow.lamp_bins = 17
	slow.street_bins = 9
	check(slow.picture.get_width() == 33 and slow.lamps.get_width() == 17 and slow.over_streets.get_width() == 9, "resizing left mismatched textures")
	var block := [{"top": 10, "fronts": [[0, -5, 2, -5], [2, -5, 2, -3], [2, -3, 0, -3]]}]
	slow.open(block)
	check(bound == slow.picture, "reopening stranded bound materials on an old skyline")
	slow.step(eye)
	slow.parts = 1
	slow.step(eye, true)
	check(not slow.rim().is_empty() and not slow.open_to(Vector3(1, 0.1, -4)), "switching to a worker lost an unfinished roof")
	slow.parts = 8
	slow.open(block)
	slow.step(eye)
	slow.close()
	slow.step(eye, true)
	check(not slow.rim().is_empty(), "closing lost the next stationary update")
	slow.open([])
	slow.step(eye, true)
	check(slow.open_to(Vector3(1, 0.1, -4)), "new empty town retained a previous roof")
	slow.close()


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var work: String = args[0] if args.size() > 0 else ""
	var there := not work.is_empty() and FileAccess.file_exists(work.path_join("place_a/meta.json")) and FileAccess.file_exists(work.path_join("place_b/meta.json"))
	check(there, "Pass WORK_DIR generated by tests/walls_and_water_data.py")
	if there:
		_check_drop(work.path_join("place_a/lies.bin"))
		_check_rebuild()
		_check_novino_anchors()
		_check_zero_cost_off(work.path_join("place_a"))
		_check_fronts_settings(work.path_join("place_a"), "place_a", {"books": "plain", "clothes": "plain"})
		_check_fronts_settings(work.path_join("place_b"), "place_b", {"books": "plain", "hardware": "stock"})
		_check_part_b(work.path_join("place_a"), "place_a")
		_check_part_b(work.path_join("place_b"), "place_b")
		_check_no_place_names()
	if not failed:
		print("ANKA WALLS AND WATER OK")
	quit(1 if failed else 0)
