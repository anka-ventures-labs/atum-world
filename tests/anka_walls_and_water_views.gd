extends SceneTree
# Render invented quarters under multiple modes for pixel-by-pixel verification, cost comparison,
# Compatibility vs Forward+ checks, second unlike place (northern brick town), and fault injection.
#
#   draw.py --draw-screen 480x270 --path . --resolution 480x270 --script tests/anka_walls_and_water_views.gd -- MODE PLACE_DIR OUT_DIR [FAULT]
#
# MODE:
#   off       - all new settings off (must match starting commit 9bef384c pixel-for-pixel)
#   fixture   - credited Novino runtime shader replacements & reference water/shore shaders
#   settings  - new Atum World module settings (must match fixture < 1/255 average). Pass "budget" as the fourth argument for 7 ripples and 3 sky rays.
#   wet_film  - paving.wet_film = true without planar mirror (skyline street lamp + car streaks)
#   place_b   - northern brick market town (latitude 55.9 N, brick/slate, stone quay, darker water)
#   fault     - settings mode with one named fault injected (4th arg)
#   bench     - measure draw calls, triangles, compiled shaders and frame time (off vs settings)

const Fronts := preload("res://addons/anka_world/fronts/fronts.gd")
const Paving := preload("res://addons/anka_world/paving/paving.gd")
const Lagoon := preload("res://addons/anka_world/lagoon/lagoon.gd")
const Mirror := preload("res://addons/anka_world/environment/mirror.gd")
const Skyline := preload("res://addons/anka_world/environment/skyline.gd")
const Relief := preload("res://addons/anka_world/shore/sand_relief.gd")
const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Novino := preload("res://tests/fixtures/novino_walls_and_water.gd")

const VIEWS := {
	"near": [Vector3(4.0, 1.7, 9.5), Vector3(8.0, 2.3, 0.0)],
	"mid": [Vector3(-16.0, 2.2, 13.5), Vector3(12.0, 5.0, 2.0)],
	"far": [Vector3(-48.0, 7.5, 42.0), Vector3(8.0, 6.0, 0.0)],
	"lake": [Vector3(0.0, 2.6, 15.5), Vector3(4.0, 4.0, 68.0)],
}
const HOURS := {
	"day": [14.5, 0.0],
	"dusk": [18.3, 0.35],
	"night": [21.5, 0.75],
}


static func _ground_mesh() -> ArrayMesh:
	var rects := [
		[-64.0, -32.0, 64.0, 18.0],
		[-64.0, 62.0, 64.0, 96.0],
		[-64.0, 18.0, -46.0, 62.0],
		[46.0, 18.0, 64.0, 62.0],
	]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	for r in rects:
		var a := Vector3(r[0], 0.0, r[1])
		var b := Vector3(r[2], 0.0, r[1])
		var c := Vector3(r[2], 0.0, r[3])
		var d := Vector3(r[0], 0.0, r[3])
		verts.append_array([a, b, c, a, c, d])
		for _i in 6:
			norms.append(Vector3.UP)
			uvs.append(Vector2.ZERO)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _capture_view(out_path: String, samples := 3) -> Dictionary:
	for _f in 2:
		RenderingServer.global_shader_parameter_set("anka_cloud_clock", 0.0)
		await process_frame
	var times: Array[float] = []
	var draws := 0
	var prims := 0
	var objs := 0
	for _s in samples:
		var t0 := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		times.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		draws = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prims = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		objs = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	if not out_path.is_empty():
		root.get_texture().get_image().save_png(out_path)
	times.sort()
	var sum := 0.0
	for t in times:
		sum += t
	return {
		"draw_calls": draws,
		"primitives": prims,
		"objects": objs,
		"frame_ms": times[times.size() / 2],
		"frame_ms_min": times[0],
		"frame_ms_max": times[times.size() - 1],
		"frame_ms_avg": sum / float(times.size()),
	}


static func _pipeline_compilations() -> Dictionary:
	return {
		"canvas": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS)),
		"mesh": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH)),
		"surface": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE)),
		"draw": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)),
		"specialization": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION)),
	}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0]
	var data_dir: String = args[1]
	var out_dir: String = args[2]
	var fault: String = args[3] if args.size() > 3 else ""
	DirAccess.make_dir_recursive_absolute(out_dir)

	var styles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data_dir.path_join("styles.json")))
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data_dir.path_join("meta.json")))
	var rect: Array = meta.town_rect
	var town_v := Vector4(rect[0], rect[1], rect[2], rect[3])
	var is_place_b := mode == "place_b"
	var lat := 55.9 if is_place_b else 21.0
	var declination := -8.0 if is_place_b else 60.0

	var rig := Rig.new()
	root.add_child(rig)
	rig.setup()
	rig.sun.shadow_enabled = true
	var world := WorldEnvironment.new()
	world.environment = rig.environment
	root.add_child(world)

	var camera := Camera3D.new()
	camera.fov = 58.0
	camera.far = 2000.0
	root.add_child(camera)

	var watch_cam: Camera3D = camera
	if mode == "sparing_ref" or fault == "sparing_flat_broken":
		# Watched player camera looks north while render camera looks south (like a reflection probe or rear-view mirror)
		watch_cam = Camera3D.new()
		watch_cam.fov = 58.0
		watch_cam.far = 2000.0
		root.add_child(watch_cam)

	# Bounce fill light with light_specular = 0 for testing dull_glass (only when fault == dull_glass_off or mode == dull_ref)
	var bounce_light: OmniLight3D = null
	if fault == "dull_glass_off" or mode == "dull_ref":
		bounce_light = OmniLight3D.new()
		bounce_light.position = Vector3(6.5, 2.0, 5.5)
		bounce_light.light_energy = 12.0
		bounce_light.light_specular = 0.0
		bounce_light.omni_range = 20.0
		root.add_child(bounce_light)

	var use_settings := mode in ["settings", "wet_film", "place_b", "fault", "dull_ref", "sparing_ref", "sparing_off"]
	var use_fixture := mode == "fixture"

	# 1. Fronts
	var fronts := Fronts.new()
	root.add_child(fronts)
	fronts.beside = FileAccess.get_file_as_bytes(data_dir.path_join("beside.bin"))
	fronts.apart = true
	fronts.fitted = true
	fronts.lived = true
	if use_settings:
		fronts.shops = fault != "shops_off"
		fronts.weathered_paint = fault != "weathered_paint_off"
		fronts.dull_glass = fault != "dull_glass_off"
		fronts.occlude_panes = fault != "occlude_panes_off"
		fronts.sparing = mode != "sparing_off"
		fronts.watched = watch_cam
		fronts.upper_walls = {} if fault == "upper_walls_fault" else ({"books": "plain", "hardware": "stock"} if is_place_b else {"books": "plain", "clothes": "plain"})
	elif use_fixture:
		fronts.sparing = true
		fronts.watched = camera
	fronts.setup(styles, data_dir.path_join("fronts"))

	if use_fixture:
		# Apply Novino's exact runtime shader replacements on top of our engine shaders!
		var word: Array = [["render_mode", "#define ANKA_FITTED\nrender_mode"]]
		var far: Array = word + [["render_mode", "#define ANKA_LIVED\nrender_mode"]]
		fronts._solid.shader = Novino.fronts_shader("cell", Novino.WALLS_OCCLUSION.cell + word + [["render_mode", "#define ANKA_WALLS\nrender_mode"]])
		fronts._panes.shader = Novino.fronts_shader("cell", Novino.WALLS_OCCLUSION.cell + word + [["render_mode", "#define ANKA_PANES\nrender_mode"]])
		fronts._blind.shader = Novino.fronts_shader("shell", Novino.WALLS_OCCLUSION.shell + far + [["render_mode", "#define ANKA_BLIND\nrender_mode"]])
		fronts._shell.shader = Novino.fronts_shader("shell", Novino.WALLS_OCCLUSION.shell + far + Novino.WALLS_FLAT)
		fronts._flat.shader = fronts._shell.shader
		fronts._flat.set_shader_parameter("novino_flat", true)
		fronts._tables(styles, null)
		fronts.tell("anka_front_curtains", 0.26)
		fronts.tell("anka_front_sorts", 0.6)

	fronts.near = 60.0 if (mode == "sparing_ref" or fault == "sparing_flat_broken") else 28.0
	fronts.shade = 24.0
	fronts.across(14.0, 12.0, Color("6d655c") if is_place_b else Color("b9ae98"))
	fronts.goods("res://assets/goods/shops")
	if use_fixture:
		var uppers = fronts._solid.get_shader_parameter("anka_front_upper")
		if uppers != null:
			var over: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/goods/shops/rooms/rooms.json")).layers.filter(func(n): return n.begins_with("over."))
			for i in fronts._trades.size():
				if fronts._trades[i] in ["books", "clothes"]:
					uppers[i] = over.find("over.plain") + 4 * (int(uppers[i]) >> 2)
			fronts.tell("anka_front_upper", uppers)
	fronts.carved(1.0)
	fronts.homely(1.0, 0.0)
	var streaks := Paving.picture("res://assets/finish/common/streaks.bin")
	fronts.weather(1.0, streaks, 0.8)
	fronts.open_shops(0.85, 0.2)
	fronts.rooms(1.0, Vector3(0.5, 0.36, 0.14), 0.15, 1.0, true)

	if fault == "sparing_flat_broken":
		fronts._flat.set_shader_parameter("anka_front_flat", false)

	# 2. Paving
	var paving := Paving.new()
	if use_settings:
		paving.mirror = (mode != "wet_film") and (fault != "paving_mirror_off") and (fault != "paving_wet_film_off")
		paving.wet_film = (mode == "wet_film") and (fault != "paving_wet_film_off")
	var rows := {
		"road": {"scan": "asphalt", "metres": 2.4, "low": [0.14, 0.14, 0.16] if is_place_b else [0.16, 0.16, 0.17], "high": [0.28, 0.29, 0.31] if is_place_b else [0.34, 0.34, 0.35], "rough": [0.75, 0.9], "street": true, "grain": 0.8},
		"pavement": {"scan": "granite" if is_place_b else "paver", "metres": 2.0, "low": [0.30, 0.30, 0.31] if is_place_b else [0.42, 0.40, 0.37], "high": [0.50, 0.49, 0.50] if is_place_b else [0.64, 0.61, 0.57], "rough": [0.78, 0.92], "joint": [0.35, 0.35, 0.012, 0.5] if is_place_b else [0.4, 0.4, 0.01, 0.5]},
		"grass": {"scan": "lawn", "metres": 2.2, "low": [0.14, 0.24, 0.12] if is_place_b else [0.18, 0.28, 0.12], "high": [0.26, 0.39, 0.18] if is_place_b else [0.32, 0.45, 0.19], "rough": [0.88, 0.96], "drift": {"tint": [1.3, 1.05, 0.95], "metres": 11.0}},
	}
	paving.open("res://assets/finish/common", rows, {
		"land": Paving.map(data_dir.path_join("land.bin"), true),
		"near_": Paving.map(data_dir.path_join("near.bin")),
		"town": town_v,
		"town_near": town_v,
		"pools": true,
	})
	var ground_mat := paving.material("")
	if use_fixture:
		ground_mat.shader = Novino.wet_street_shader(Paving.SHADER)
	ground_mat.set_shader_parameter("wet", 0.85)
	ground_mat.set_shader_parameter("falling", 0.0)
	ground_mat.set_shader_parameter("seconds", 0.0)
	var ground := MeshInstance3D.new()
	ground.mesh = _ground_mesh()
	ground.material_override = ground_mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ground)

	# 3. Lagoon + Shore
	var lakes := Lagoon.new()
	root.add_child(lakes)
	if use_settings:
		lakes.reflections = fault != "lagoon_reflections_off"
		lakes.detailed_shore = fault != "lagoon_shore_off"
		if mode == "settings" and fault == "budget":
			lakes.ripple_octaves = 7
			lakes.sky_rays = 3
	lakes.open(data_dir.path_join("shores.glb.bin"), meta.water, "res://assets/finish/common")
	var water_mat: ShaderMaterial = lakes.materials["lake"]
	var shore_mat: ShaderMaterial = lakes.materials["lake shore"]

	var relief: Relief = null
	var skip_relief := mode == "fault" and fault in ["shops_off", "trading_zero", "weathered_paint_off", "dull_glass_off", "occlude_panes_off", "upper_walls_fault", "paving_mirror_off", "lagoon_shore_off"]
	if (use_settings or use_fixture) and bool(meta.sandy) and not skip_relief:
		relief = Relief.new()
		root.add_child(relief)
		relief.setup(Relief.scanned("res://assets/sand/beach", PackedVector2Array([Vector2.ZERO, Vector2.RIGHT]), 256))

	if use_fixture:
		water_mat.shader = load("res://tests/fixtures/novino_water.gdshader")
		shore_mat.shader = load("res://tests/fixtures/novino_shore.gdshader")
		rig.bind(water_mat)
		if relief:
			shore_mat.set_shader_parameter("beach", 1.0)
			shore_mat.set_shader_parameter("beach_low", Paving.linear([0.52, 0.48, 0.40]))
			shore_mat.set_shader_parameter("beach_high", Paving.linear([0.78, 0.74, 0.65]))
			relief.bind(shore_mat)
	elif use_settings:
		if lakes.reflections:
			lakes.bind_rig(rig)
		if relief and lakes.detailed_shore:
			lakes.bind_sand(relief, Color(0.52, 0.48, 0.40), Color(0.78, 0.74, 0.65), ["lake"])

	# 4. Skyline + Mirror
	var skyline: Skyline = null
	var mirror: Mirror = null
	if use_settings or use_fixture:
		skyline = Skyline.new()
		if fault != "skyline_empty":
			skyline.open(data_dir.path_join("town/buildings.json"))
			var heads := PackedVector3Array()
			for lrow in meta.lamps:
				heads.append(Vector3(lrow[0], lrow[1], lrow[2]))
			skyline.hang(heads, data_dir.path_join("lies.bin"), rect)
		skyline.streets = mode == "wet_film"
		if use_fixture:
			water_mat.set_shader_parameter("skyline", skyline.picture)
			water_mat.set_shader_parameter("lamps", skyline.lamps)
		elif lakes.reflections:
			lakes.bind_skyline(skyline)

		lakes.set_water_layer(Mirror.SELF)
		mirror = Mirror.new()
		root.add_child(mirror)
		mirror.setup(camera, rig.environment, lakes.water_places())
		mirror.street(paving.materials())
		if use_fixture:
			# Fixture shaders use mirror_picture / mirror_on uniform names
			water_mat.set_shader_parameter("mirror_picture", mirror.texture())
			ground_mat.set_shader_parameter("mirror_picture", mirror.texture())
		if mode == "wet_film" or fault in ["mirror_off", "paving_wet_film_off"]:
			mirror.on = false

	var t0 := Time.get_ticks_msec()
	# Wait one frame for tree readiness, settle sand relief, and build shop signs
	await process_frame
	if relief:
		for _r in 6:
			if not relief.settling():
				break
			await RenderingServer.frame_post_draw
			relief.update()
	print("relief done at %d ms" % (Time.get_ticks_msec() - t0))
	await fronts.signs(styles.signs, Fronts.Boards.fonts("res://assets/finish/common/fonts"))
	print("signs done at %d ms" % (Time.get_ticks_msec() - t0))

	var town_tone := Vector3(0.24, 0.21, 0.20) if is_place_b else Vector3(0.34, 0.33, 0.30)
	var window_glow := Vector3(0.09, 0.07, 0.04) if is_place_b else Vector3(0.085, 0.06, 0.04)
	var stats := {}
	var capture_views := ["near", "mid", "far", "lake"]
	var capture_hours := ["day", "dusk", "night"]
	if mode == "wet_film":
		capture_views = ["near", "mid"]
		capture_hours = ["night"]
	elif mode == "dull_ref" or fault == "dull_glass_off":
		capture_views = ["near"]
		capture_hours = ["night"]
	elif mode == "sparing_ref":
		capture_views = ["lake"]
		capture_hours = ["day"]
	elif mode == "sparing_off":
		capture_views = ["near", "mid", "lake"]
		capture_hours = ["day"]
	elif mode == "fault":
		capture_hours = ["day", "night"]
		if fault in ["lagoon_reflections_off", "lagoon_shore_off", "skyline_empty"]:
			capture_views = ["lake"]
		elif fault == "paving_mirror_off":
			capture_views = ["near"]
		elif fault == "paving_wet_film_off":
			capture_views = ["near", "mid"]
			capture_hours = ["night"]
		elif fault == "sparing_flat_broken":
			capture_views = ["lake"]
			capture_hours = ["day"]
		elif fault == "mirror_off":
			capture_views = ["near", "lake"]
		else:
			capture_views = ["near"]

	for hname in capture_hours:
		var hinfo: Array = HOURS[hname]
		var hour_val := 16.7 if (is_place_b and hname == "dusk") else float(hinfo[0])
		rig.sun_direction = Rig.Atmosphere.sun_direction(lat, hour_val, declination)
		rig.update_light()
		rig.update_sky()
		var outside: Vector3 = rig.sky_light() + rig.sun_light() * 0.25
		fronts.light(outside, rig.sun_direction, float(hinfo[1]), 0.6 if hname == "night" else 0.0)
		if use_settings or use_fixture:
			var outside_shop: Vector3 = rig.sky_light() + rig.sun_light() * 0.15 * maxf(rig.sun_direction.y, 0.0)
			var trade_share := 0.0 if fault == "trading_zero" else 0.9
			var shop_lamp := 0.0 if fault == "trading_zero" else 0.8 * outside_shop.y * rig.day
			if use_fixture:
				fronts.tell("anka_front_trading", trade_share)
				fronts.tell("anka_front_shop_lamp", shop_lamp)
			else:
				fronts.trading(trade_share, shop_lamp)
			if use_fixture:
				var by_moon: bool = rig.sun_direction.y <= 0.0
				var mc: Color = rig.profile.get("moon_color", Color(0.62, 0.76, 1.0))
				var ms: float = float(rig.profile.get("moon_sky", 0.05))
				var shines_v: Vector3 = rig.sun_light() if not by_moon else Vector3(mc.r, mc.g, mc.b) * ms
				var sky_v: Vector3 = rig.sky_light()
				water_mat.set_shader_parameter("shines_from", rig.sun_direction if not by_moon else (rig.profile.moon_direction as Vector3).normalized())
				water_mat.set_shader_parameter("shines", shines_v)
				water_mat.set_shader_parameter("day", rig.day * (1.0 - rig.cover))
				water_mat.set_shader_parameter("town", town_tone * (sky_v * 0.62 + rig.sun_light() * 0.08) + window_glow * (1.0 - rig.day))
				water_mat.set_shader_parameter("town_in_sun", town_tone * rig.sun_light() * 0.55 * sqrt(maxf(1.0 - rig.sun_direction.y * rig.sun_direction.y, 0.0)))
				water_mat.set_shader_parameter("night", 1.0 - rig.day)
				shore_mat.set_shader_parameter("sun", rig.sun_direction)
			else:
				lakes.light(rig, town_tone, window_glow)
			if mode == "wet_film":
				var lamp_c := Color("ffd9a8").srgb_to_linear()
				paving.street_lamps(skyline.over_streets, Vector3(lamp_c.r, lamp_c.g, lamp_c.b), 1.0)
				paving.car_lamps([Vector4(4.0, 0.75, 5.0, 12.0), Vector4(12.0, 0.75, 8.0, 10.0)], [Vector3(1.0, 0.92, 0.75), Vector3(1.0, 0.15, 0.08)])

		for vname in capture_views:
			var v: Array = VIEWS[vname]
			camera.look_at_from_position(v[0], v[1])
			if watch_cam != camera:
				watch_cam.look_at_from_position(v[0], v[0] + Vector3(0.0, 0.0, -30.0))
			fronts.fill(v[0])
			if skyline:
				skyline.step(v[0], true)
			if mirror:
				mirror.on = (mode != "wet_film") and (fault != "mirror_off") and (fault != "skyline_empty") and (fault != "paving_wet_film_off")
				mirror.step(0.85, true)
				if use_fixture:
					water_mat.set_shader_parameter("mirror_on", float(water_mat.get_shader_parameter("anka_mirror_on") if water_mat.get_shader_parameter("anka_mirror_on") != null else 0.0))
					ground_mat.set_shader_parameter("mirror_on", float(ground_mat.get_shader_parameter("anka_mirror_on") if ground_mat.get_shader_parameter("anka_mirror_on") != null else 0.0))
			var key := "%s_%s" % [vname, hname]
			if fault == "skyline_empty" and vname == "lake":
				key = "lake_nomirror_%s" % hname
			stats[key] = await _capture_view(out_dir.path_join(key + ".png"))
			# Also capture open-air lake (skyline + lamp streaks without planar mirror) in settings and fixture modes
			if vname == "lake" and mode in ["settings", "fixture"]:
				mirror.on = false
				mirror.step(0.85, true)
				if use_fixture:
					water_mat.set_shader_parameter("mirror_on", 0.0)
					ground_mat.set_shader_parameter("mirror_on", 0.0)
				var nm_key := "lake_nomirror_%s" % hname
				stats[nm_key] = await _capture_view(out_dir.path_join(nm_key + ".png"))

	var unique_shaders := {}
	for mat in fronts.materials() + paving.materials() + lakes.materials.values():
		if mat is ShaderMaterial and mat.shader:
			unique_shaders[mat.shader.get_rid()] = true
	stats["_meta"] = {
		"mode": mode,
		"fault": fault,
		"renderer": RenderingServer.get_current_rendering_method(),
		"unique_shaders": unique_shaders.size(),
		"pipeline_compilations": _pipeline_compilations(),
		"fronts_counted": fronts.counted.duplicate(),
	}
	FileAccess.open(out_dir.path_join("stats.json"), FileAccess.WRITE).store_string(JSON.stringify(stats, "\t"))
	if skyline:
		skyline.close()
	print("VIEWS OK: mode=%s fault=%s renderer=%s out=%s" % [mode, fault, RenderingServer.get_current_rendering_method(), out_dir])
	quit()
