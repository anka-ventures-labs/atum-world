extends SceneTree
## Renders 4 fixed coastal views in Forward+ or Compatibility to inspect sea_mist.gd visually:
##   1. cold_dawn_clear.png      - cold coast at dawn, veiled=false (reference without mist bank)
##   2. cold_dawn_mist.png       - same camera & hour with dense sea mist rolling ashore
##   3. warm_noon_offshore.png   - warm coast at noon with lifted offshore bank over the sea
##   4. overcast_rain_mist.png   - overcast rain (rig.cover=0.85) composed with sea mist
##
## Usage:
##   xvfb-run -a -s "-screen 0 960x540x24" godot --path . --audio-driver Dummy --disable-render-loop \
##     --disable-vsync --rendering-method forward_plus --script tests/anka_sea_mist_views.gd -- OUT_DIR

const SeaMist := preload("res://addons/anka_world/weather/sea_mist.gd")
const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Clock := preload("res://addons/anka_world/lighting/clock.gd")

var _out_dir := ""
var _rig: Node3D
var _mist: Node3D
var _cam: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out_dir = args[0] if not args.is_empty() else "/tmp/sea_mist_views"
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_run.call_deferred()


func _make_mat(col: Color, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m


func _build_coast_scene() -> void:
	# Sea plane at y = 0 stretching to horizon (west = -X is sea, east = +X is land).
	var sea := MeshInstance3D.new()
	var sea_plane := PlaneMesh.new()
	sea_plane.size = Vector2(20000.0, 20000.0)
	sea.mesh = sea_plane
	sea.position = Vector3(-4000.0, 0.0, 0.0)
	sea.material_override = _make_mat(Color(0.06, 0.14, 0.22), 0.25)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sea)

	# Coastal headland / bluff rising from shore (x=0) eastward (+X) along -Z.
	var bluff_mat := _make_mat(Color(0.28, 0.34, 0.20), 0.92)
	var cliff_mat := _make_mat(Color(0.42, 0.36, 0.30), 0.95)
	var headlands := [
		[Vector3(240.0, 35.0, -450.0), Vector3(440.0, 70.0, 500.0), bluff_mat],
		[Vector3(360.0, 55.0, -1100.0), Vector3(620.0, 110.0, 750.0), cliff_mat],
		[Vector3(520.0, 85.0, -2100.0), Vector3(880.0, 170.0, 1200.0), bluff_mat],
		[Vector3(750.0, 120.0, -3600.0), Vector3(1100.0, 240.0, 1800.0), cliff_mat],
	]
	for spec in headlands:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = spec[1]
		mi.mesh = box
		mi.position = spec[0]
		mi.material_override = spec[2]
		root.add_child(mi)

	# High-contrast coastal lighthouses standing along the headland crests at 280 m, 900 m, 1800 m.
	var tower_mat := _make_mat(Color(0.92, 0.89, 0.84), 0.7)
	var red_mat := _make_mat(Color(0.80, 0.16, 0.12), 0.6)
	for row in [
		[Vector3(45.0, 92.0, -320.0), 44.0],
		[Vector3(90.0, 138.0, -920.0), 56.0],
		[Vector3(140.0, 200.0, -1850.0), 66.0],
	]:
		var body := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 10.0
		cyl.bottom_radius = 14.0
		cyl.height = row[1]
		body.mesh = cyl
		body.position = row[0]
		body.material_override = tower_mat
		root.add_child(body)
		var cap := MeshInstance3D.new()
		var cap_m := CylinderMesh.new()
		cap_m.top_radius = 12.0
		cap_m.bottom_radius = 12.0
		cap_m.height = 14.0
		cap.mesh = cap_m
		cap.position = row[0] + Vector3(0.0, row[1] * 0.5 + 7.0, 0.0)
		cap.material_override = red_mat
		root.add_child(cap)


func _snap(filename: String) -> Dictionary:
	for _i in 4:
		await process_frame
		RenderingServer.force_draw(false, 0.016)
	var img := root.get_texture().get_image()
	var path := _out_dir.path_join(filename)
	img.save_png(path)
	var w := img.get_width()
	var h := img.get_height()
	var luma_sum := 0.0
	var sea_luma := 0.0
	var sea_n := 0
	var n := 0
	for y in range(0, h, 4):
		for x in range(0, w, 4):
			var c := img.get_pixel(x, y)
			var l := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			luma_sum += l
			n += 1
			# Lower-left quadrant looks out over the sea & coastal bank.
			if x < w / 2 and y > h * 4 / 10 and y < h * 8 / 10:
				sea_luma += l
				sea_n += 1
	var mean_luma := luma_sum / maxf(float(n), 1.0)
	var sea_mean := sea_luma / maxf(float(sea_n), 1.0)
	print("SHOT %s mean_luma=%.3f sea_band_luma=%.3f" % [filename, mean_luma, sea_mean])
	return {"mean_luma": mean_luma, "sea_luma": sea_mean}


func _run() -> void:
	root.get_viewport().size = Vector2i(960, 540)

	_rig = Rig.new()
	root.add_child(_rig)
	_rig.setup(SeaMist.coastal_profile())
	_rig.sun.shadow_enabled = true
	_rig.sun.directional_shadow_max_distance = 500.0
	var env := WorldEnvironment.new()
	env.environment = _rig.environment
	root.add_child(env)

	_build_coast_scene()

	_mist = SeaMist.new()
	root.add_child(_mist)
	_mist.setup(_rig)
	_mist.inland_dir = Vector2(1.0, 0.0)
	_mist.shore_line = 0.0
	_mist.edge_width = 500.0
	_mist.lump_scale = 0.45
	_mist.clear_distance = 70.0
	_mist.use_diurnal = false

	_cam = Camera3D.new()
	_cam.fov = 55.0
	_cam.near = 0.5
	_cam.far = 15000.0
	root.add_child(_cam)
	_cam.make_current()
	var eye := Vector3(110.0, 95.0, 120.0)
	_cam.position = eye
	_cam.look_at(Vector3(-120.0, 45.0, -1600.0), Vector3.UP)

	var clock_cold := Clock.new(50.0, 18.0, 6.8)
	var clock_warm := Clock.new(28.0, 20.0, 13.0)

	# 1. Cold coast at dawn, clear reference (veiled=false, zero mist thickness).
	_rig.sun_direction = clock_cold.sun()
	_rig.cover = 0.0
	_mist.veiled = false
	_mist.base = 0.0
	_mist.top = 180.0
	_mist.visibility = 750.0
	_mist.reach = 600.0
	_mist.tell_local(eye, 6.8)
	_rig.haze = 0.08
	_rig.sun_access = 1.0
	_rig.update_light()
	_rig.update_sky()
	_mist.settle()
	_mist.follow(0.0, eye)
	var s_clear := await _snap("cold_dawn_clear.png")

	# 2. Cold coast at dawn, dense sea mist rolling ashore over sea and headlands.
	_mist.veiled = true
	_mist.base = 0.0
	_mist.top = 175.0
	_mist.visibility = 750.0
	_mist.reach = 550.0
	_mist.haze = 0.45
	_mist.tell_local(eye, 6.8)
	_rig.update_light()
	_rig.update_sky()
	_mist.settle()
	_mist.follow(0.0, eye)
	var s_dawn := await _snap("cold_dawn_mist.png")

	# 3. Warm coast at noon: lifted marine stratus bank standing offshore over the sea.
	_rig.sun_direction = clock_warm.sun()
	_rig.cover = 0.0
	_mist.veiled = true
	_mist.base = 35.0
	_mist.top = 240.0
	_mist.visibility = 1300.0
	_mist.reach = -550.0
	_mist.haze = 0.22
	_mist.tell_local(eye, 13.0)
	_rig.update_light()
	_rig.update_sky()
	_mist.settle()
	_mist.follow(0.0, eye)
	var s_noon := await _snap("warm_noon_offshore.png")

	# 4. Overcast rain composed WITH sea mist (rig.cover=0.85 preserved).
	_rig.sun_direction = clock_cold.sun()
	_rig.cover = 0.85
	_mist.veiled = true
	_mist.base = 0.0
	_mist.top = 210.0
	_mist.visibility = 850.0
	_mist.reach = 700.0
	_mist.haze = 0.50
	_mist.tell_local(eye, 6.8, 0.20, 1.0)
	_rig.update_light()
	_rig.update_sky()
	_mist.settle()
	_mist.follow(0.0, eye)
	var s_rain := await _snap("overcast_rain_mist.png")

	# Sanity check that the sea mist visibly changes the sea/horizon band.
	if absf(s_dawn.sea_luma - s_clear.sea_luma) < 0.05:
		push_error("Sea mist did not visibly brighten/veil the sea band (clear=%.3f mist=%.3f)" % [s_clear.sea_luma, s_dawn.sea_luma])
		quit(1)
		return
	if s_noon.mean_luma < 0.1 or s_rain.mean_luma < 0.05:
		push_error("Unexpected dark render in noon/rain shots")
		quit(1)
		return
	print("SEA MIST VIEWS OK")
	quit(0)
