extends SceneTree
## Bench and 6-view capture for vehicles/distant.gd: 200 standing + 60 moving vehicles across 5 folders.
## Run: godot --path . --resolution 1280x720 --disable-vsync --script tests/far_vehicles_bench.gd -- [--stretch METRES, 1e9 for one batch a folder] [--frames N] [--pictures DIR]
const Distant := preload("res://addons/anka_world/vehicles/distant.gd")
const LIT := Distant.LIT
const FOLDERS := ["res://assets/cars/model_y", "res://assets/cars/toyota_vios", "res://assets/cars/vinfast_vf7", "res://assets/cars/vinfast_vinbus", "res://assets/bikes/vinfast_evo200"]
const PAINTS := ["#dfe1e2", "#1b1c1e", "#20304a", "#7a1418", "#5f6870", "#107a7a"]
const STANDING := 200; const MOVING := 60; const STREET_LEN := 600.0

func _initialize() -> void: run.call_deferred(OS.get_cmdline_user_args())
func _med(v: Array) -> float: var s := v.duplicate(); s.sort(); return float(s[s.size() / 2])
func _info(vp: RID, k: RenderingServer.ViewportRenderInfoType) -> Array:
	return [RenderingServer.viewport_get_render_info(vp, k, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), RenderingServer.viewport_get_render_info(vp, k, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)]

func _put(far: Distant, folder: String, at: Transform3D, paint: Color, lamps: int, away: float, plates: Array, idx: int) -> void:
	far.put(folder, at, paint, lamps, {}, away < 400.0, away > 45.0, away < 40.0)
	if away <= 60.0: far.sign_(at * Transform3D(Basis.IDENTITY, Vector3(0, 0.55, 2.25)), Vector2(0.45, 0.12), plates[idx % plates.size()])

func _stand(far: Distant, eye: Vector3, plates: Array, lamps := 0) -> void:
	for i in STANDING:
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := Transform3D(Basis(Vector3.UP, 0.0 if side > 0.0 else PI), Vector3(side * 7.8, 0.0, -10.0 - float(i / 2) * (STREET_LEN / (STANDING * 0.5))))
		far.hold(FOLDERS[i % FOLDERS.size()], i)
		_put(far, FOLDERS[i % FOLDERS.size()], at, Color(PAINTS[i % PAINTS.size()]), lamps, at.origin.distance_to(eye), plates, i)
		far.done()

func _move(far: Distant, eye: Vector3, t: float, plates: Array, lamps := LIT.on) -> int:
	var t0 := Time.get_ticks_usec(); far.begin()
	for i in MOVING:
		var lane := -1.0 if i % 2 == 0 else 1.0
		var pos := fposmod(float(i / 2) * (STREET_LEN / (MOVING * 0.5)) + (12.0 + float(i % 5) * 1.5) * (t if lane < 0.0 else -t), STREET_LEN)
		var at := Transform3D(Basis(Vector3.UP, 0.0 if lane < 0.0 else PI), Vector3(lane * 2.4, 0.0, -10.0 - pos))
		_put(far, FOLDERS[(i + 2) % FOLDERS.size()], at, Color(PAINTS[(i + 1) % PAINTS.size()]), lamps | (LIT.slow if i % 4 == 0 else 0) | (LIT.left if i % 7 == 0 else 0), at.origin.distance_to(eye), plates, i)
	far.finish(); return Time.get_ticks_usec() - t0

func _capture(dir: String, cam: Camera3D, sun: DirectionalLight3D, env: Environment, lamps: Node3D, far: Distant, plates: Array) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var shots := [
		["day_along", Vector3(0, 2.2, 5), Vector3(0, 1.8, -60), Vector3(-38, -28, 0), 1.6, 0.7, 1.0, false, 0, LIT.on],
		["day_middle", Vector3(0, 2.2, -300), Vector3(0, 1.8, -360), Vector3(-38, -28, 0), 1.6, 0.7, 1.0, false, 0, LIT.on],
		["low_sun_shadow", Vector3(0, 2.2, -24), Vector3(0, 1.4, -70), Vector3(-11, 8, 0), 1.8, 0.7, 1.0, false, 0, LIT.on],
		["night_lamps", Vector3(0, 2.2, -260), Vector3(0, 1.8, -320), Vector3(-38, -28, 0), 0.08, 0.10, 0.06, true, LIT.on, LIT.on | LIT.beam],
		["above", Vector3(55, 90, -170), Vector3(0, 0, -300), Vector3(-38, -28, 0), 1.6, 0.7, 1.0, false, 0, LIT.on],
	]
	for s in shots:
		sun.rotation_degrees = s[3]; sun.light_energy = s[4]; env.ambient_light_energy = s[5]; env.background_energy_multiplier = s[6]; lamps.visible = s[7]
		cam.look_at_from_position(s[1], s[2]); _stand(far, s[1], plates, s[8]); _move(far, s[1], 0.5, plates, s[9])
		for _f in 3: await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir.path_join(s[0] + ".png"))
	var eye := Vector3(0, 2.2, -40)
	cam.look_at_from_position(eye, Vector3(0, 1.8, 40)); _stand(far, eye, plates); _move(far, eye, 0.5, plates)
	for _f in 3: await RenderingServer.frame_post_draw
	cam.look_at_from_position(eye, Vector3(-18, 1.6, -72)); _move(far, eye, 0.5 + 1.0 / 60.0, plates)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("turn_left.png"))
	print("PICTURES WRITTEN: ", dir)

func run(args: PackedStringArray) -> void:
	var stretch_val := -1.0; var frames := 8; var pic_dir := ""
	for i in args.size():
		if args[i] == "--stretch" and i + 1 < args.size(): stretch_val = float(args[i + 1])
		elif args[i] == "--frames" and i + 1 < args.size(): frames = maxi(3, int(args[i + 1]))
		elif args[i] == "--pictures" and i + 1 < args.size(): pic_dir = args[i + 1]
	var cam := Camera3D.new(); cam.far = 900.0; cam.fov = 55.0; root.add_child(cam)
	var env := Environment.new(); env.background_mode = Environment.BG_SKY; env.sky = Sky.new(); env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("c0cce2"); env.ambient_light_energy = 0.7; cam.environment = env
	var sun := DirectionalLight3D.new(); sun.shadow_enabled = true; sun.directional_shadow_max_distance = 400.0; sun.rotation_degrees = Vector3(-38, -28, 0); sun.light_energy = 1.6; root.add_child(sun)
	var ground := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(200, 1400); ground.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color("5a5957"); ground.material_override = gm; ground.position = Vector3(0, 0, -300); root.add_child(ground)
	var lamps := Node3D.new(); lamps.visible = false
	for k in 4:
		var l := OmniLight3D.new(); l.position = Vector3(-9.0 if k % 2 == 0 else 9.0, 7.5, -270.0 - k * 25.0); l.omni_range = 32.0; l.light_energy = 3.5; l.light_color = Color(1, 0.85, 0.65); lamps.add_child(l)
	root.add_child(lamps)
	var far := Distant.new(); root.add_child(far)
	if stretch_val > 0.0 and "stretch" in far: far.set("stretch", stretch_val)
	for f in FOLDERS: assert(far.add(f), "Missing: " + f)
	var plates := []
	for i in 8:
		var img := Image.create(64, 32, false, Image.FORMAT_RGB8); img.fill(Color(0.92, 0.92, 0.88))
		img.fill_rect(Rect2i(8 + (i % 4) * 6, 10, 28, 12), Color(0.08, 0.08, 0.1))
		plates.append(img)
	far.plates(plates); far._wait()
	var dev := RenderingServer.get_video_adapter_name(); var headless := DisplayServer.get_name() == "headless"
	var soft := "llvmpipe" in dev.to_lower() or "lavapipe" in dev.to_lower() or "softpipe" in dev.to_lower() or "swiftshader" in dev.to_lower()
	print("DEVICE: %s | stretch=%s | standing=%d moving=%d folders=%d%s" % [dev, str(far.get("stretch") if "stretch" in far else "none"), STANDING, MOVING, FOLDERS.size(), " (software Vulkan: count primitives, not GPU ms)" if soft else ""])
	if pic_dir != "": await _capture(pic_dir, cam, sun, env, lamps, far, plates); quit(0); return
	var views := [["along", Vector3(0, 2.2, -55), Vector3(0, 1.8, -120)], ["away", Vector3(0, 2.2, -55), Vector3(0, 1.8, 20)], ["middle", Vector3(0, 2.2, -300), Vector3(0, 1.8, -360)], ["above", Vector3(0, 140, -300), Vector3(0, 0, -300.5)]]
	var vp := root.get_viewport_rid(); var empty := {}
	if not headless:
		far.visible = false
		for v in views:
			cam.look_at_from_position(v[1], v[2])
			for _f in 3: await RenderingServer.frame_post_draw
			empty[v[0]] = [_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE), _info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW)]
		far.visible = true
	var bench_eye := Vector3(0, 2.2, -300); _stand(far, bench_eye, plates)
	for w in 20: _move(far, bench_eye, w * 0.05, plates)
	var pure_us := []; var pure_w := []
	for f in 200: pure_us.append(_move(far, bench_eye, 1.0 + f * 0.1, plates)); pure_w.append(far.written)
	print("SCRIPT_PURE: median_us=%.1f written=%d" % [_med(pure_us), int(_med(pure_w))])
	for v in views:
		cam.look_at_from_position(v[1], v[2]); _stand(far, v[1], plates)
		var us := []; var ws := []; var vd := []; var vp_ := []; var sd := []; var sp := []; var fms := []; var last := Time.get_ticks_usec()
		for f in 3 + frames:
			var t_us := _move(far, v[1], f * 0.1, plates)
			if headless: await process_frame
			else: await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			if f >= 3:
				us.append(t_us); ws.append(far.written); fms.append((now - last) / 1000.0)
				if not headless:
					var vi := _info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE); var si := _info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW)
					vd.append(vi[0]); vp_.append(vi[1]); sd.append(si[0]); sp.append(si[1])
			last = now
		if headless: print("VIEW %-6s: script_us=%.1f written=%d" % [v[0], _med(us), int(_med(ws))])
		else:
			var ev: Array = empty[v[0]][0]; var es: Array = empty[v[0]][1]
			print("VIEW %-6s: script_us=%.1f written=%d vis_draws=%d(veh=%d) vis_prims=%d(veh=%d) shd_draws=%d(veh=%d) shd_prims=%d(veh=%d)%s" % [v[0], _med(us), int(_med(ws)), int(_med(vd)), int(_med(vd)) - int(ev[0]), int(_med(vp_)), int(_med(vp_)) - int(ev[1]), int(_med(sd)), int(_med(sd)) - int(es[0]), int(_med(sp)), int(_med(sp)) - int(es[1]), "" if soft else " frame_ms=%.2f" % _med(fms)])
	quit(0)
