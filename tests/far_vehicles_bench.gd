extends SceneTree
## Benchmark and fixed-view capture for vehicles/distant.gd on an invented street
## of 200 standing and 60 moving vehicles across 5 folders.
##
## Run on macOS (Metal):
##   godot --path . --resolution 1280x720 --disable-vsync --script tests/far_vehicles_bench.gd
## Run on Linux without a screen (software Vulkan — counts primitives/draws/script time, not GPU ms):
##   VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a godot --audio-driver Dummy --path . --resolution 1280x720 --script tests/far_vehicles_bench.gd
## Options after `--`:
##   --stretch METRES    override distant.stretch (ignored on older code without it)
##   --frames N          measured frames per view (default 20)
##   --pictures DIR      save the 6 comparison views as PNGs into DIR

const Distant := preload("res://addons/anka_world/vehicles/distant.gd")
const LIT := Distant.LIT

const FOLDERS := [
	"res://assets/cars/model_y",
	"res://assets/cars/toyota_vios",
	"res://assets/cars/vinfast_vf7",
	"res://assets/cars/vinfast_vinbus",
	"res://assets/bikes/vinfast_evo200",
]
const PAINTS := ["#dfe1e2", "#1b1c1e", "#20304a", "#7a1418", "#5f6870", "#107a7a"]
const STANDING := 200
const MOVING := 60
const STREET_LEN := 600.0
const MID_REACH := 40.0
const PLAIN_SHADE := 45.0
const FAR_SHADE := 400.0
const SIGN_REACH := 60.0


func _initialize() -> void:
	run.call_deferred(OS.get_cmdline_user_args())


func _make_plates() -> Array:
	var out := []
	for i in 8:
		var img := Image.create(64, 32, false, Image.FORMAT_RGB8)
		img.fill(Color(0.92, 0.92, 0.88))
		for x in range(8, 56):
			for y in range(10, 22):
				if ((x / 6) + i) % 2 == 0:
					img.set_pixel(x, y, Color(0.08, 0.08, 0.1))
		out.append(img)
	return out


func _standing_pose(i: int) -> Transform3D:
	var side := -1.0 if i % 2 == 0 else 1.0
	var z := -10.0 - float(i / 2) * (STREET_LEN / (STANDING * 0.5))
	var yaw := 0.0 if side > 0.0 else PI
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(side * 7.8, 0.0, z))


func _moving_pose(i: int, t: float) -> Transform3D:
	var lane := -1.0 if i % 2 == 0 else 1.0
	var base_z := float(i / 2) * (STREET_LEN / (MOVING * 0.5))
	var speed := 12.0 + float(i % 5) * 1.5
	var pos := fposmod(base_z + (speed * t if lane < 0.0 else -speed * t), STREET_LEN)
	var yaw := 0.0 if lane < 0.0 else PI
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(lane * 2.4, 0.0, -10.0 - pos))


func _put_vehicle(far: Distant, folder: String, at: Transform3D, paint: Color, lamps: int, away: float, plates: Array, idx: int) -> void:
	var mid := away < MID_REACH
	var shadow := away < FAR_SHADE
	var plain := away > PLAIN_SHADE
	far.put(folder, at, paint, lamps, {}, shadow, plain, mid)
	if away <= SIGN_REACH:
		var plate_at := at * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.55, 2.25))
		far.sign_(plate_at, Vector2(0.45, 0.12), plates[idx % plates.size()], false)


func _place_standing(far: Distant, eye: Vector3, plates: Array, lamps: int) -> void:
	for i in STANDING:
		var folder: String = FOLDERS[i % FOLDERS.size()]
		var at := _standing_pose(i)
		var paint := Color(PAINTS[i % PAINTS.size()])
		far.hold(folder, i)
		_put_vehicle(far, folder, at, paint, lamps, at.origin.distance_to(eye), plates, i)
		far.done()


func _step_moving(far: Distant, eye: Vector3, t: float, plates: Array, lamps: int) -> int:
	var t0 := Time.get_ticks_usec()
	far.begin()
	for i in MOVING:
		var folder: String = FOLDERS[(i + 2) % FOLDERS.size()]
		var at := _moving_pose(i, t)
		var paint := Color(PAINTS[(i + 1) % PAINTS.size()])
		var lit := lamps
		if i % 4 == 0: lit |= LIT.slow
		if i % 7 == 0: lit |= LIT.left
		_put_vehicle(far, folder, at, paint, lit, at.origin.distance_to(eye), plates, i)
	far.finish()
	return Time.get_ticks_usec() - t0


func _median(values: Array) -> float:
	if values.is_empty(): return 0.0
	var s := values.duplicate()
	s.sort()
	return float(s[s.size() / 2])


func _is_software(device: String) -> bool:
	var low := device.to_lower()
	return "llvmpipe" in low or "lavapipe" in low or "softpipe" in low or "swiftshader" in low


func _capture_pictures(pic_dir: String, camera: Camera3D, sun: DirectionalLight3D, env: Environment, lamps_root: Node3D, far: Distant, plates: Array) -> void:
	if DirAccess.make_dir_recursive_absolute(pic_dir) != OK:
		push_error("Cannot create " + pic_dir)
		return
	var night_bits: int = LIT.on | LIT.beam
	# 1. day_along: end of street looking along it
	sun.rotation_degrees = Vector3(-38, -28, 0)
	sun.light_energy = 1.6
	env.ambient_light_energy = 0.7
	env.background_energy_multiplier = 1.0
	lamps_root.visible = false
	var eye_along := Vector3(0.0, 2.2, 5.0)
	camera.look_at_from_position(eye_along, Vector3(0.0, 1.8, -60.0))
	_place_standing(far, eye_along, plates, 0)
	_step_moving(far, eye_along, 0.5, plates, LIT.on)
	for _f in 3: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(pic_dir.path_join("day_along.png"))

	# 2. day_middle: middle of street looking forward
	var eye_mid := Vector3(0.0, 2.2, -300.0)
	camera.look_at_from_position(eye_mid, Vector3(0.0, 1.8, -360.0))
	_place_standing(far, eye_mid, plates, 0)
	_step_moving(far, eye_mid, 0.5, plates, LIT.on)
	for _f in 3: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(pic_dir.path_join("day_middle.png"))

	# 3. low_sun_shadow: low sun behind eye, vehicles behind eye throwing shadows into view
	sun.rotation_degrees = Vector3(-11, 8, 0)
	sun.light_energy = 1.8
	var eye_sun := Vector3(0.0, 2.2, -24.0)
	camera.look_at_from_position(eye_sun, Vector3(0.0, 1.4, -70.0))
	_place_standing(far, eye_sun, plates, 0)
	_step_moving(far, eye_sun, 0.5, plates, LIT.on)
	for _f in 3: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(pic_dir.path_join("low_sun_shadow.png"))

	# 4. night_lamps: night with vehicle lamps, glowing displays, and street lamps
	sun.rotation_degrees = Vector3(-38, -28, 0)
	sun.light_energy = 0.08
	env.ambient_light_energy = 0.10
	env.background_energy_multiplier = 0.06
	lamps_root.visible = true
	var eye_night := Vector3(0.0, 2.2, -260.0)
	camera.look_at_from_position(eye_night, Vector3(0.0, 1.8, -320.0))
	_place_standing(far, eye_night, plates, LIT.on)
	_step_moving(far, eye_night, 0.5, plates, night_bits)
	for _f in 3: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(pic_dir.path_join("night_lamps.png"))

	# 5. turn_left: look away (+Z) for 3 frames, then turn fast onto the street and capture the very next frame
	sun.light_energy = 1.6
	env.ambient_light_energy = 0.7
	env.background_energy_multiplier = 1.0
	lamps_root.visible = false
	var eye_turn := Vector3(0.0, 2.2, -40.0)
	camera.look_at_from_position(eye_turn, Vector3(0.0, 1.8, 40.0))
	_place_standing(far, eye_turn, plates, 0)
	_step_moving(far, eye_turn, 0.5, plates, LIT.on)
	for _f in 3: await RenderingServer.frame_post_draw
	camera.look_at_from_position(eye_turn, Vector3(-18.0, 1.6, -72.0))
	_step_moving(far, eye_turn, 0.5 + 1.0 / 60.0, plates, LIT.on)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(pic_dir.path_join("turn_left.png"))

	# 6. above: high oblique overview
	var eye_above := Vector3(55.0, 90.0, -170.0)
	camera.look_at_from_position(eye_above, Vector3(0.0, 0.0, -300.0))
	_place_standing(far, eye_above, plates, 0)
	_step_moving(far, eye_above, 0.5, plates, LIT.on)
	for _f in 3: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(pic_dir.path_join("above.png"))
	print("PICTURES WRITTEN: ", pic_dir)


func run(args: PackedStringArray) -> void:
	var stretch_override := -1.0
	var sweep: Array[float] = []
	var measured_frames := 8
	var pic_dir := ""
	var i := 0
	while i < args.size():
		if args[i] == "--stretch" and i + 1 < args.size():
			stretch_override = float(args[i + 1])
			i += 2
		elif args[i] == "--sweep" and i + 1 < args.size():
			for tok in args[i + 1].split(","): sweep.append(float(tok))
			i += 2
		elif args[i] == "--frames" and i + 1 < args.size():
			measured_frames = maxi(3, int(args[i + 1]))
			i += 2
		elif args[i] == "--pictures" and i + 1 < args.size():
			pic_dir = args[i + 1]
			i += 2
		else:
			i += 1

	var camera := Camera3D.new()
	camera.far = 900.0
	camera.fov = 55.0
	root.add_child(camera)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c0cce2")
	env.ambient_light_energy = 0.7
	camera.environment = env

	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 400.0
	sun.rotation_degrees = Vector3(-38, -28, 0)
	sun.light_energy = 1.6
	root.add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200.0, 1400.0)
	ground.mesh = plane
	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_color = Color("5a5957")
	ground.material_override = road_mat
	ground.position = Vector3(0.0, 0.0, -300.0)
	root.add_child(ground)

	var lamps_root := Node3D.new()
	lamps_root.visible = false
	for k in 4:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(-9.0 if k % 2 == 0 else 9.0, 7.5, -270.0 - k * 25.0)
		lamp.omni_range = 32.0
		lamp.light_energy = 3.5
		lamp.light_color = Color(1.0, 0.85, 0.65)
		lamps_root.add_child(lamp)
	root.add_child(lamps_root)

	var far := Distant.new()
	if stretch_override >= 0.0 and "stretch" in far:
		far.set("stretch", stretch_override)
	root.add_child(far)
	for folder in FOLDERS:
		assert(far.add(folder), "Missing far vehicle folder: " + folder)
	var plates := _make_plates()
	far.plates(plates)
	far._wait()

	var device := RenderingServer.get_video_adapter_name()
	var headless := DisplayServer.get_name() == "headless"
	var software := _is_software(device)
	var stretch_val: Variant = far.get("stretch") if "stretch" in far else "none"
	print("DEVICE: %s | stretch=%s | standing=%d moving=%d folders=%d" % [device, str(stretch_val), STANDING, MOVING, FOLDERS.size()])
	if software:
		print("NOTE: software Vulkan (%s) — GPU frame ms are not measured here; count primitives, draw calls, writes and script time." % device)

	if pic_dir != "":
		if headless:
			push_error("--pictures needs a window (run under Xvfb + Lavapipe or macOS)")
			quit(1)
			return
		await _capture_pictures(pic_dir, camera, sun, env, lamps_root, far, plates)
		quit(0)
		return

	var views := [
		["along", Vector3(0.0, 2.2, -55.0), Vector3(0.0, 1.8, -120.0)],
		["away", Vector3(0.0, 2.2, -55.0), Vector3(0.0, 1.8, 20.0)],
		["middle", Vector3(0.0, 2.2, -300.0), Vector3(0.0, 1.8, -360.0)],
		["above", Vector3(0.0, 140.0, -300.0), Vector3(0.0, 0.0, -300.5)],
	]

	var vp := root.get_viewport_rid()
	if not headless:
		RenderingServer.viewport_set_measure_render_time(vp, true)

	# Empty-street baseline (ground only) so callers know exact vehicle-only primitives.
	var empty_vis := {}
	var empty_shd := {}
	if not headless:
		far.visible = false
		for view in views:
			camera.look_at_from_position(view[1], view[2])
			for _f in 3: await RenderingServer.frame_post_draw
			empty_vis[view[0]] = [
				RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
				RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			]
			empty_shd[view[0]] = [
				RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
				RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			]
		far.visible = true

	var rounds: Array = sweep if not sweep.is_empty() else [stretch_override]
	for s_val in rounds:
		if s_val >= 0.0 and "stretch" in far:
			far.set("stretch", s_val)
		if sweep.size() > 0:
			print("--- STRETCH %s ---" % str(far.get("stretch") if "stretch" in far else "none"))
		# Pure script benchmark: 200 standing + 60 moving advancing across stretches for 200 frames.
		var bench_eye := Vector3(0.0, 2.2, -300.0)
		_place_standing(far, bench_eye, plates, 0)
		for _w in 20: _step_moving(far, bench_eye, float(_w) * 0.05, plates, LIT.on)
		var pure_us := []
		var pure_written := []
		for f in 200:
			pure_us.append(_step_moving(far, bench_eye, 1.0 + float(f) * 0.1, plates, LIT.on))
			pure_written.append(far.written)
		print("SCRIPT_PURE: median_us=%.1f written_med=%d" % [_median(pure_us), int(_median(pure_written))])

		for view in views:
			var name: String = view[0]
			var eye: Vector3 = view[1]
			var look: Vector3 = view[2]
			camera.look_at_from_position(eye, look)
			_place_standing(far, eye, plates, 0)
			var us_list := []
			var w_list := []
			var v_draws := []
			var v_prims := []
			var s_draws := []
			var s_prims := []
			var frame_ms := []
			var last := Time.get_ticks_usec()
			for f in 3 + measured_frames:
				var us := _step_moving(far, eye, float(f) * 0.1, plates, LIT.on)
				if headless:
					await process_frame
				else:
					await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				if f >= 3:
					us_list.append(us)
					w_list.append(far.written)
					frame_ms.append((now - last) / 1000.0)
					if not headless:
						v_draws.append(RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
						v_prims.append(RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
						s_draws.append(RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
						s_prims.append(RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
				last = now
			if headless:
				print("VIEW %-6s: script_us=%.1f written=%d (headless: no render info)" % [name, _median(us_list), int(_median(w_list))])
			else:
				var ev: Array = empty_vis[name]
				var es: Array = empty_shd[name]
				var vd := int(_median(v_draws))
				var vp_ := int(_median(v_prims))
				var sd := int(_median(s_draws))
				var sp := int(_median(s_prims))
				var extra := "" if software else " frame_ms=%.2f" % _median(frame_ms)
				print("VIEW %-6s: script_us=%.1f written=%d vis_draws=%d(veh=%d) vis_prims=%d(veh=%d) shd_draws=%d(veh=%d) shd_prims=%d(veh=%d)%s" % [
					name, _median(us_list), int(_median(w_list)),
					vd, vd - int(ev[0]), vp_, vp_ - int(ev[1]),
					sd, sd - int(es[0]), sp, sp - int(es[1]), extra,
				])
	quit(0)
