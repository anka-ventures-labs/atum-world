extends SceneTree
## Renders 4 fixed countryside views in Forward+ or Compatibility to inspect far_country.gd:
##   1. plain_day_high.png    - wet river plain parcels, water ditches, villages, tree lines & horizon rim (day)
##   2. plain_night_high.png  - same river plain at night with warm lit village windows
##   3. upland_dry_day.png    - rolling upland dry-grain plateau (height_fn hills, ground_y=50, no ditches)
##   4. upland_low_view.png   - lower perspective across tree line & hamlet toward horizon rim
##
## Usage:
##   xvfb-run -a -s "-screen 0 960x540x24" godot --path . --audio-driver Dummy --disable-render-loop \
##     --disable-vsync --rendering-method forward_plus --script tests/anka_far_country_views.gd -- OUT_DIR

const FarCountry := preload("res://addons/anka_world/landscape/far_country.gd")
const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Clock := preload("res://addons/anka_world/lighting/clock.gd")

var _out_dir := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out_dir = args[0] if not args.is_empty() else "/tmp/far_country_views"
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_run.call_deferred()


func _snap(filename: String) -> Dictionary:
	for _i in 4:
		await process_frame
		RenderingServer.force_draw(false, 0.016)
	var img := root.get_texture().get_image()
	img.save_png(_out_dir.path_join(filename))
	var w := img.get_width()
	var h := img.get_height()
	var sum := 0.0
	var n := 0
	for y in range(0, h, 4):
		for x in range(0, w, 4):
			var c := img.get_pixel(x, y)
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	var luma := sum / maxf(float(n), 1.0)
	var draws := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	print("SHOT %s mean_luma=%.3f draws=%d tris=%d" % [filename, luma, draws, tris])
	return {"luma": luma, "draws": draws, "tris": tris}


func _run() -> void:
	root.get_viewport().size = Vector2i(960, 540)

	var rig := Rig.new()
	root.add_child(rig)
	rig.setup({"atmosphere": {"aerosol_depth": 0.14}, "distance": 0.0})
	var env := WorldEnvironment.new()
	env.environment = rig.environment
	root.add_child(env)

	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.near = 1.0
	cam.far = 20000.0
	root.add_child(cam)
	cam.make_current()

	var country := FarCountry.new()
	root.add_child(country)

	# Context 1: Flat wet river plain with dense low villages, ditches and tree lines.
	var st_plain := country.setup(rig, {
		"ground_y": 0.0,
		"extent": 40000.0,
		"exclude": [Rect2(-350.0, -350.0, 700.0, 700.0)],
		"fields": {
			"block": [320.0, 240.0],
			"widths": [0.5, 6.0, 3.2],
		},
		"villages": {
			"count": 32,
			"density": 0.55,
			"inner_radius": 650.0,
			"outer_radius": 4800.0,
			"centres": [
				{"at": [-260.0, -900.0], "radius": 140.0, "density": 0.60, "yaw": 0.25},
				{"at": [340.0, -1450.0], "radius": 170.0, "density": 0.55, "yaw": 1.05},
			],
		},
		"trees": {
			"along_fields": 26,
			"spacing": 16.0,
			"inner_radius": 500.0,
			"outer_radius": 4500.0,
			"lines": [
				[[-420.0, -680.0], [260.0, -680.0]],
				[[180.0, -1100.0], [180.0, -560.0]],
			],
		},
	})
	print("PLAIN STATS: %s" % [st_plain])

	var clock_day := Clock.new(21.0, 12.0, 9.5)
	rig.sun_direction = clock_day.sun()
	rig.update_light()
	rig.update_sky()
	var eye_plain := Vector3(0.0, 75.0, 100.0)
	cam.position = eye_plain
	cam.look_at(Vector3(40.0, 0.0, -1500.0), Vector3.UP)
	country.follow(eye_plain)
	country.set_night(0.0)
	await _snap("plain_day_high.png")

	# Shot 2: Same river plain at night with glowing village windows.
	var clock_night := Clock.new(21.0, 12.0, 22.0)
	rig.sun_direction = clock_night.sun()
	rig.update_light()
	rig.update_sky()
	country.set_night(0.95, 2.2, 0.55)
	await _snap("plain_night_high.png")

	# Context 2: Rolling upland dry-grain plateau at ground_y=50 with height_fn hills and stone hamlets.
	var hill_fn := func(x: float, z: float) -> float:
		return 50.0 + 22.0 * sin(x * 0.0009) + 16.0 * cos(z * 0.0007)
	var st_up := country.setup(rig, {
		"ground_y": 50.0,
		"extent": 24000.0,
		"subdivisions": 60,
		"height_fn": hill_fn,
		"exclude": [Rect2(-250.0, -250.0, 500.0, 500.0)],
		"fields": {
			"block": [460.0, 360.0],
			"warp": [850.0, 180.0],
			"parcel": [45.0, 60.0, 110.0, 75.0],
			"crops": [Color(0.30, 0.23, 0.09), Color(0.14, 0.17, 0.06), Color(0.22, 0.18, 0.08), Color(0.16, 0.12, 0.07)],
			"shares": [0.42, 0.72, 0.88],
			"border_color": Color(0.08, 0.09, 0.04),
			"track_color": Color(0.22, 0.18, 0.12),
			"widths": [0.8, 5.5, 0.0],
		},
		"villages": {
			"count": 18,
			"density": 0.35,
			"inner_radius": 700.0,
			"outer_radius": 4500.0,
			"storeys": [1, 2],
			"wall_tones": [Color(0.68, 0.63, 0.54), Color(0.62, 0.56, 0.48), Color(0.74, 0.70, 0.62)],
			"roof_tones": [Color(0.24, 0.12, 0.08), Color(0.18, 0.18, 0.19), Color(0.30, 0.25, 0.20)],
			"centres": [
				{"at": [220.0, -850.0], "radius": 115.0, "density": 0.45, "yaw": 0.6},
				{"at": [-360.0, -1400.0], "radius": 140.0, "density": 0.40, "yaw": 1.3},
			],
		},
		"trees": {
			"along_fields": 18,
			"spacing": 18.0,
			"inner_radius": 500.0,
			"outer_radius": 4200.0,
			"tones": [Color(0.06, 0.09, 0.03), Color(0.08, 0.10, 0.035), Color(0.045, 0.07, 0.025)],
			"lines": [
				[[-380.0, -560.0], [340.0, -560.0]],
			],
		},
	})
	print("UPLAND STATS: %s" % [st_up])

	var clock_upland := Clock.new(47.0, 15.0, 15.5)
	rig.sun_direction = clock_upland.sun()
	rig.update_light()
	rig.update_sky()
	country.set_night(0.0)
	var eye_up := Vector3(-120.0, float(hill_fn.call(-120.0, 140.0)) + 85.0, 140.0)
	cam.position = eye_up
	cam.look_at(Vector3(60.0, 50.0, -1600.0), Vector3.UP)
	country.follow(eye_up)
	await _snap("upland_dry_day.png")

	var eye_low := Vector3(-80.0, float(hill_fn.call(-80.0, -180.0)) + 16.0, -180.0)
	cam.position = eye_low
	cam.look_at(Vector3(160.0, float(hill_fn.call(160.0, -900.0)) + 10.0, -900.0), Vector3.UP)
	country.follow(eye_low)
	await _snap("upland_low_view.png")

	print("FAR COUNTRY VIEWS OK")
	quit(0)
