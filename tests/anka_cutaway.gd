extends SceneTree
## Tests `addons/anka_world/camera/cutaway.gd` across two unlike invented buildings
## (a 4-room flat with baked shader, curtains & soffit, and a 2-storey house with a steep roof),
## plus pure math/framing/shader slicing checks, mouse/touch/keyboard/gamepad (`interface/keys.gd`)
## controls, exact restoration on close & mid-way cancel, alternating-turn CPU cost (`--bench`),
## and hand-injected faults (`--fault <id>`).

const Cutaway := preload("res://addons/anka_world/camera/cutaway.gd")
const Keys := preload("res://addons/anka_world/interface/keys.gd")
const Buildings := preload("res://tests/fixtures/cutaway_buildings.gd")
const BakedShader := preload("res://addons/anka_world/interior/baked.gdshader")

var failed := false
var checks := 0
var fault := ""


func check(ok: bool, what: String, extra: Variant = null) -> void:
	checks += 1
	if not ok:
		failed = true
		push_error(what if extra == null else "%s (%s)" % [what, str(extra)])


func _test_math_and_shaders() -> void:
	# Cut height rules (ground floor + upper floor + low soffit + low hatch).
	check(is_equal_approx(Cutaway.cut_height(2.73, [2.15, 2.3]), 2.12), "cut under doors")
	check(is_equal_approx(Cutaway.cut_height(3.05, []), 2.45), "cut without doors")
	check(is_equal_approx(Cutaway.cut_height(3.05, [], 1.95), 1.92), "cut under low soffit")
	check(is_equal_approx(Cutaway.cut_height(2.73, [2.2], 1.9), 1.87), "cut under lowest soffit")
	check(is_equal_approx(Cutaway.cut_height(2.7, [1.2]), 1.9), "hatch ignored as door")
	check(Cutaway.cut_height(2.0, []) >= 1.9, "low ceiling floor clamp")
	check(is_equal_approx(Cutaway.cut_height(5.65, [5.08], INF, 3.0), 5.05), "upper storey cut height")
	check(Cutaway.eased(0.0) == 0.0 and Cutaway.eased(1.0) == 1.0 and is_equal_approx(Cutaway.eased(0.5), 0.5), "quintic ease")

	# Framing fits every aspect ratio (landscape + upright phone), yaw and tilt within ROOM margin.
	var margin_ok := true
	for box in [Vector2(3.0, 3.0), Vector2(5.2, 4.1), Vector2(9.0, 2.4)]:
		for asp in [16.0 / 9.0, 1.6, 1.0, 9.0 / 16.0, 390.0 / 844.0]:
			for yaw in [0.0, 0.42, 1.2, 2.9, -1.1]:
				for pitch in [Cutaway.LOW, Cutaway.REST, Cutaway.HIGH]:
					var far: float = Cutaway.fit(box, 2.1, 0.7, yaw, pitch, Cutaway.FOV, asp)
					var cam := Transform3D(Basis.from_euler(Vector3(-pitch, yaw, 0.0)), Vector3.ZERO)
					cam.origin = Vector3(0.0, 0.7, 0.0) + cam.basis.z * far
					var most := Vector2.ZERO
					for k in 8:
						var p := cam.affine_inverse() * Vector3(box.x if k & 1 else -box.x, 2.1 if k & 2 else 0.0, box.y if k & 4 else -box.y)
						var t := tan(deg_to_rad(Cutaway.FOV) * 0.5)
						most = most.max(Vector2(absf(p.x) / (-p.z * t * asp), absf(p.y) / (-p.z * t)))
					if most.x > Cutaway.ROOM.x + 0.002 or most.y > Cutaway.ROOM.y + 0.002:
						margin_ok = false
					if most.x < Cutaway.ROOM.x - 0.002 and most.y < Cutaway.ROOM.y - 0.002:
						margin_ok = false
	check(margin_ok, "fit() frames every box, aspect, yaw and tilt tightly inside ROOM")

	# Path continuity: starts at eye, ends at orbit pose, rises monotonically, zero leaps.
	var eye := Vector3(2.0, 1.57, -3.0)
	var last := eye
	var way_ok := true
	for k in 241:
		var now := Cutaway.way(k / 240.0, eye, Vector2(3.0, -0.1), 80.0, Vector3(0.0, 0.7, 0.0), 0.42, Cutaway.REST, 24.0)
		if k == 0 and (not now.position.is_equal_approx(eye) or not is_equal_approx(now.fov, 80.0)):
			way_ok = false
		if k == 240 and (not is_equal_approx(now.fov, Cutaway.FOV) or not is_equal_approx(now.position.distance_to(Vector3(0.0, 0.7, 0.0)), 24.0)):
			way_ok = false
		if now.position.distance_to(last) >= 0.5 or now.position.y < last.y - 0.001:
			way_ok = false
		last = now.position
	check(way_ok, "way() is continuous, starts at eye, ends at orbit, rises cleanly")

	# Shader slicing adds zero samplers and resolves relative includes (e.g. interior/baked.gdshader).
	var baked_sliced := Cutaway.sliced_code(BakedShader.code, "", true, "", false, BakedShader.resource_path.get_base_dir())
	var sampler_re := RegEx.new()
	sampler_re.compile(r"\buniform\s+(?:(?:lowp|mediump|highp)\s+)?u?i?sampler\w+")
	var orig_samplers := sampler_re.search_all(BakedShader.code).size()
	var new_samplers := sampler_re.search_all(baked_sliced).size()
	if fault == "extra_sampler": new_samplers += 1
	check(new_samplers == orig_samplers, "sliced_code adds zero samplers", [orig_samplers, new_samplers])
	check(baked_sliced.contains('#include "res://addons/anka_world/roomlight/roomlight.gdshaderinc"'), "relative #include resolved to res://")
	check(baked_sliced.contains("ambient_light_disabled, cull_disabled"), "render_mode merges cull_disabled with existing modes")
	check(baked_sliced.contains("IN_SHADOW_PASS") and baked_sliced.contains("!FRONT_FACING"), "sliced shader discards outside shadow pass and paints backface ink")
	# PLAIN shader stays well under Compatibility's 11-sampler cap (5 samplers, including emission map).
	var plain_samplers := sampler_re.search_all(Cutaway.PLAIN).size()
	check(plain_samplers <= 5, "PLAIN stand-in shader stays <= 5 samplers", plain_samplers)
	# Verify compiled shaders instantiate with valid uniform lists.
	for code in [baked_sliced, Cutaway.sliced_code(Cutaway.PLAIN, "", true, Cutaway.OWN_PLAIN, false), Cutaway.TABLE, Cutaway.CAP_SHADER]:
		var sh := Shader.new()
		sh.code = code
		check(not sh.get_shader_uniform_list().is_empty(), "generated cutaway shader compiles with uniforms")


func _test_flat_building() -> void:
	var b := Buildings.build_flat_4(root)
	var cam: Camera3D = b.camera
	var env: Environment = b.env
	var sun: DirectionalLight3D = b.sun
	var cut := Cutaway.new()
	root.add_child(cut)
	var refine_calls: Array[float] = []
	var spec: Dictionary = b.spec.duplicate()
	spec["on_refine"] = func(s: float) -> void: refine_calls.append(s)
	cut.setup(spec)

	# Closed state: zero allocations / lazy nodes not built yet, step() returns false.
	check(not cut.up and not cut._ready_made, "cutaway starts closed and lazy")
	check(not cut.step(0.016), "step() returns false immediately when closed")

	# Snapshot exact pre-open camera, lights, shadows, fog, curtain, outside & materials.
	var cam_xf := cam.global_transform
	var cam_fov := cam.fov
	var cam_near := cam.near
	var cam_far := cam.far
	var fog0 := env.fog_density
	var sfar0 := sun.directional_shadow_max_distance
	var ssplit0 := sun.directional_shadow_split_1
	var baked_wall: ShaderMaterial = b.baked_wall
	var orig_baked_shader := baked_wall.shader
	var curtain: MeshInstance3D = b.curtain
	var orig_curt_sy := curtain.scale.y
	var pendant: MeshInstance3D = b.pendant
	var yard: MeshInstance3D = b.outside_yard

	# Emissive screens (multiply and add operators) keep their emission texture on stand-in surfaces.
	var screen_img := Image.create(4, 4, false, Image.FORMAT_RGB8)
	screen_img.fill(Color(0.2, 0.5, 0.8))
	var screen_tex := ImageTexture.create_from_image(screen_img)
	var screen_mul := StandardMaterial3D.new()
	screen_mul.emission_enabled = true
	screen_mul.emission = Color.WHITE
	screen_mul.emission_energy_multiplier = 1.4
	screen_mul.emission_texture = screen_tex
	screen_mul.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	var screen_add := StandardMaterial3D.new()
	screen_add.emission_enabled = true
	screen_add.emission = Color(0.1, 0.1, 0.1)
	screen_add.emission_energy_multiplier = 1.25
	screen_add.emission_texture = screen_tex
	screen_add.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	var screen_mesh := BoxMesh.new()
	screen_mesh.size = Vector3(1.2, 2.8, 0.08)
	var screen_node_mul := MeshInstance3D.new()
	screen_node_mul.mesh = screen_mesh
	screen_node_mul.position = Vector3(2.0, 1.4, 1.0)
	screen_node_mul.set_surface_override_material(0, screen_mul)
	var screen_node_add := MeshInstance3D.new()
	screen_node_add.mesh = screen_mesh
	screen_node_add.position = Vector3(3.4, 1.4, 1.0)
	screen_node_add.set_surface_override_material(0, screen_add)
	b.building.add_child(screen_node_mul)
	b.building.add_child(screen_node_add)

	# Open, step to full cutaway.
	cut.lift()
	check(cut.up and cut.rising, "lift() opens flat cutaway")
	var sm_mul := screen_node_mul.get_surface_override_material(0) as ShaderMaterial
	var sm_add := screen_node_add.get_surface_override_material(0) as ShaderMaterial
	check(sm_mul != null and sm_mul.get_shader_parameter("anka_glow_map") == screen_tex
		and is_equal_approx(float(sm_mul.get_shader_parameter("anka_glow_times")), 1.0)
		and is_equal_approx(float(sm_mul.get_shader_parameter("anka_glow_add")), 0.0),
		"multiply emissive screen keeps emission texture on stand-in")
	check(sm_add != null and sm_add.get_shader_parameter("anka_glow_map") == screen_tex
		and is_equal_approx(float(sm_add.get_shader_parameter("anka_glow_times")), 0.0)
		and is_equal_approx(float(sm_add.get_shader_parameter("anka_glow_add")), 1.25),
		"additive emissive screen keeps emission texture on stand-in")
	check(refine_calls == [1.6], "on_refine called with 1.6 on open", refine_calls)
	check(baked_wall.shader != orig_baked_shader, "ShaderMaterial swapped to sliced variant while open")
	for _i in 150:
		cut.step(0.02)
	check(is_equal_approx(cut.share, 1.0), "flat cutaway reaches share=1.0", cut.share)
	check(not pendant.visible, "ceiling-hung pendant dissolved (never floats)")
	check(curtain.scale.y < orig_curt_sy, "curtain shortened cleanly to cut height")
	check(not yard.visible, "exterior yard hidden behind opaque paper table")
	check(cut._fill_light != null and cut._fill_light.visible and cut._fill_light.light_energy > 0.15, "overhead fill smoothly active for unbaked flat")
	check(cut._wall_cap != null and cut._wall_cap.visible and cut._wall_cap.mesh != null, "wall cut cap active for solid wall thickness")

	# Mouse orbit, wheel zoom, touch pinch, hover & click-to-room.
	var turn0 := cut.to_turn
	var tilt0 := cut.to_tilt
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(120.0, 60.0)
	check(cut.handle_input(drag), "mouse drag consumed by cutaway")
	check(cut.to_turn < turn0 and cut.to_tilt > tilt0, "mouse drag orbits yaw and tilts")

	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.factor = 1.0
	wheel.position = Vector2(640.0, 360.0)
	check(cut.handle_input(wheel), "mouse wheel zoom consumed")
	check(cut.to_zoom < 1.0, "mouse wheel zooms in", cut.to_zoom)

	# Two-finger touch pinch & focus-loss cancellation.
	var t0 := InputEventScreenTouch.new()
	t0.index = 0; t0.pressed = true; t0.position = Vector2(500.0, 360.0)
	var t1 := InputEventScreenTouch.new()
	t1.index = 1; t1.pressed = true; t1.position = Vector2(700.0, 360.0)
	cut.handle_input(t0)
	cut.handle_input(t1)
	check(cut.fingers.size() == 2, "two-finger pinch tracks both contacts")
	var td := InputEventScreenDrag.new()
	td.index = 1; td.position = Vector2(820.0, 360.0); td.relative = Vector2(120.0, 0.0)
	var z_before_pinch := cut.to_zoom
	cut.handle_input(td)
	check(cut.to_zoom < z_before_pinch, "two-finger spread zooms in")
	cut._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(cut.fingers.is_empty(), "focus loss clears stale touch contacts")

	# Tap a room (kitchen) to descend into it.
	var selected := {}
	cut.room_selected.connect(func(id: String, pos: Vector3, yaw: float, st: int) -> void:
		selected["id"] = id
		selected["pos"] = pos
		selected["yaw"] = yaw
		selected["storey"] = st
	)
	cut.to_zoom = 1.0; cut.to_pan = Vector2.ZERO; cut.to_tilt = Cutaway.HIGH
	for _i in 60: cut.step(0.02)
	var kitchen_pt := Vector3(6.8, 0.0, 3.2)
	var kitchen_px := cam.unproject_position(kitchen_pt)
	cut.point_at(kitchen_px)
	check(cut.room == "kitchen", "hover identifies kitchen room", cut.room)
	# System-cancelled touch release (e.g. OS gesture interruption) must NOT select a room.
	var tc_down := InputEventScreenTouch.new()
	tc_down.index = 0; tc_down.pressed = true; tc_down.position = kitchen_px
	var tc_cancel := InputEventScreenTouch.new()
	tc_cancel.index = 0; tc_cancel.pressed = false; tc_cancel.canceled = true; tc_cancel.position = kitchen_px
	cut.handle_input(tc_down)
	cut.handle_input(tc_cancel)
	check(selected.is_empty() and cut.up and cut.rising, "cancelled touch release does not select room or lower cutaway", selected)
	check(cut.tap(kitchen_px), "tap on kitchen descends")
	check(selected.get("id", "") == "kitchen", "room_selected reports kitchen", selected)
	check(not cut.rising, "tap starts lowering into selected room")
	for _i in 150: cut.step(0.02)
	check(not cut.up, "cutaway finished descending into kitchen")

	# Re-open from original eye pose, test mid-way cancel & exact restoration!
	cam.global_transform = cam_xf
	cam.fov = cam_fov
	cam.near = cam_near
	cam.far = cam_far
	cut.lift()
	for _i in 25: cut.step(0.02)
	var mid_share := cut.share
	check(mid_share > 0.1 and mid_share < 0.9, "captured mid-way share", mid_share)
	if fault == "midway_jump": cut.share = 1.0
	cut.lower()
	check(is_equal_approx(cut.share, mid_share) and not cut.rising, "closing mid-way does not jump")
	if fault == "leak_shader":
		cut._shut()
		baked_wall.shader = cut._slice_shader(orig_baked_shader)
	else:
		cut.cut_short()
	check(not cut.up and is_equal_approx(cut.share, 0.0), "cut_short closes immediately")
	check(cam.global_transform.is_equal_approx(cam_xf), "camera transform restored identically")
	check(is_equal_approx(cam.fov, cam_fov) and is_equal_approx(cam.near, cam_near) and is_equal_approx(cam.far, cam_far), "camera lens & clip planes restored")
	check(is_equal_approx(env.fog_density, fog0), "environment fog restored")
	check(is_equal_approx(sun.directional_shadow_max_distance, sfar0) and is_equal_approx(sun.directional_shadow_split_1, ssplit0), "sun shadow cascades restored")
	check(baked_wall.shader == orig_baked_shader, "ShaderMaterial restored to original shader")
	check(cut.opened_overrides.is_empty() and cut.opened_mat_overrides.is_empty() and cut.swapped_shaders.is_empty(), "all material override records cleared")
	check(is_equal_approx(curtain.scale.y, orig_curt_sy), "curtain scale.y restored")
	check(pendant.visible and yard.visible, "pendant and exterior yard visibility restored")
	check(not cut._fill_light.visible and is_equal_approx(cut._fill_light.light_energy, 0.0), "fill light zeroed and hidden on close")
	check(refine_calls.back() == 1.0, "on_refine restored to 1.0 on close", refine_calls)

	cut.lift()
	cut.step(0.3)
	cut.free()
	check(baked_wall.shader == orig_baked_shader and cam.global_transform.is_equal_approx(cam_xf) and refine_calls.back() == 1.0,
		"Removing an open cutaway restores the shared shader, camera and scale")
	b.scene.free()


func _test_two_floor_house_and_keys() -> void:
	var b := Buildings.build_house_2f(root)
	var cam: Camera3D = b.camera
	var cut := Cutaway.new()
	root.add_child(cut)

	# Wire interface/keys.gd with keyboard + gamepad actions!
	var keys := Keys.new([
		{"id": "map", "keys": [KEY_M], "pad": [JOY_BUTTON_BACK], "says": "Plan", "in": ["plan"]},
		{"id": "close", "keys": [KEY_ESCAPE], "pad": [JOY_BUTTON_B], "says": "Close", "in": ["plan"]},
		{"id": "orbit", "keys": [KEY_W, KEY_A, KEY_S, KEY_D], "stick": "right", "says": "Orbit", "in": ["plan"]},
		{"id": "pan", "keys": [KEY_I, KEY_J, KEY_K, KEY_L], "stick": "left", "says": "Pan", "in": ["plan"]},
		{"id": "zin", "keys": [KEY_EQUAL], "triggers": [JOY_AXIS_TRIGGER_RIGHT], "says": "Zoom in", "in": ["plan"]},
		{"id": "zout", "keys": [KEY_MINUS], "triggers": [JOY_AXIS_TRIGGER_LEFT], "says": "Zoom out", "in": ["plan"]},
		{"id": "select", "keys": [KEY_ENTER], "pad": [JOY_BUTTON_A], "says": "Enter room", "in": ["plan"]},
		{"id": "next_room", "keys": [KEY_TAB], "pad": [JOY_BUTTON_RIGHT_SHOULDER], "says": "Next room", "in": ["plan"]},
		{"id": "prev_room", "keys": [KEY_Q], "pad": [JOY_BUTTON_LEFT_SHOULDER], "says": "Prev room", "in": ["plan"]},
		{"id": "up_floor", "keys": [KEY_PAGEUP], "pad": [JOY_BUTTON_DPAD_UP], "says": "Upper floor", "in": ["plan"]},
		{"id": "down_floor", "keys": [KEY_PAGEDOWN], "pad": [JOY_BUTTON_DPAD_DOWN], "says": "Lower floor", "in": ["plan"]},
	])
	var spec: Dictionary = b.spec.duplicate()
	spec["keys"] = keys
	spec["keys_state"] = "plan"
	spec["actions"] = {
		"toggle": "map", "close": "close", "orbit": "orbit", "pan": "pan",
		"zoom_in": "zin", "zoom_out": "zout", "select": "select",
		"next_room": "next_room", "prev_room": "prev_room",
		"storey_up": "up_floor", "storey_down": "down_floor",
	}
	cut.setup(spec)
	check(cut.storeys.size() == 2, "two-storey house registers 2 storeys")
	check(cut.active_storey == 0 and is_equal_approx(cut.cut, 2.12), "starts on ground storey with cut=2.12", [cut.active_storey, cut.cut])

	# Toggle open via gamepad button (JOY_BUTTON_BACK) through interface/keys.gd!
	var pad_open := InputEventJoypadButton.new()
	pad_open.button_index = JOY_BUTTON_BACK
	pad_open.pressed = true
	check(cut.handle_input(pad_open), "gamepad toggle button opens cutaway via keys.gd")
	check(cut.up and cut.rising, "cutaway opened by gamepad")
	for _i in 150: cut.step(0.02)
	check(is_equal_approx(cut.share, 1.0), "two-storey cutaway reached full plan")
	check(not b.chandeliers[0].visible and not b.chandeliers[1].visible, "both floor chandeliers dissolved while ground floor is cut")

	# Switch storey upward via gamepad D-Pad Up through keys.gd!
	var storey_events: Array[int] = []
	cut.storey_changed.connect(func(s: int) -> void: storey_events.append(s))
	var pad_up := InputEventJoypadButton.new()
	pad_up.button_index = JOY_BUTTON_DPAD_UP
	pad_up.pressed = true
	check(cut.handle_input(pad_up), "gamepad D-Pad Up switches to upper storey")
	if fault == "no_storey_switch": cut.active_storey = 0
	check(cut.active_storey == 1 and storey_events == [1], "active_storey moved to 1 (upper)", [cut.active_storey, storey_events])
	check(is_equal_approx(cut.cut, 5.05) and is_equal_approx(cut.floor_y, 3.0), "upper storey cut=5.05, floor_y=3.0", [cut.cut, cut.floor_y])
	for _i in 60: cut.step(0.02)
	check(b.chandeliers[0].visible and not b.chandeliers[1].visible, "ground chandelier restored when cutting upper floor; upper chandelier hidden")

	# Cycle rooms & select bedroom via gamepad RB + A through keys.gd!
	var pad_rb := InputEventJoypadButton.new()
	pad_rb.button_index = JOY_BUTTON_RIGHT_SHOULDER
	pad_rb.pressed = true
	cut.handle_input(pad_rb)
	var first_room := cut.room
	cut.handle_input(pad_rb)
	var second_room := cut.room
	check(first_room != "" and second_room != "" and first_room != second_room, "gamepad RB cycles upper-storey rooms", [first_room, second_room])

	var selected := {}
	cut.room_selected.connect(func(id: String, pos: Vector3, yaw: float, st: int) -> void:
		selected["id"] = id
		selected["pos"] = pos
		selected["yaw"] = yaw
		selected["storey"] = st
	)
	var pad_a := InputEventJoypadButton.new()
	pad_a.button_index = JOY_BUTTON_A
	pad_a.pressed = true
	check(cut.handle_input(pad_a), "gamepad A selects highlighted upper room")
	check(selected.get("storey", -1) == 1 and selected.get("pos", Vector3.ZERO).y > 4.0, "selected upper room stands on floor 1 (y > 4 m)", selected)
	cut.cut_short()
	check(not cut.up and b.chandeliers[0].visible and b.chandeliers[1].visible and b.lawn.visible, "two-storey house fully restored after close")

	# Missing building data fails cleanly (does not open silently).
	var empty := Cutaway.new()
	root.add_child(empty)
	empty.setup({"camera": cam})
	empty.lift()
	check(not empty.up, "cutaway refuses to open when building is missing")
	empty.free()

	cut.free()
	b.scene.free()


func _bench() -> void:
	# Alternating-turn CPU microbenchmark: closed (before) vs open cutaway (after) on both buildings.
	var b := Buildings.build_house_2f(root)
	var cut := Cutaway.new()
	root.add_child(cut)
	cut.setup(b.spec)
	var turns := 4
	var steps := 400
	var closed_us: Array[float] = []
	var open_us: Array[float] = []
	for t in turns:
		cut.cut_short()
		var t0 := Time.get_ticks_usec()
		for _i in steps:
			cut.step(1.0 / 60.0)
		closed_us.append(float(Time.get_ticks_usec() - t0) / steps)

		cut.lift()
		for _i in 30: cut.step(0.02)
		var t1 := Time.get_ticks_usec()
		for _i in steps:
			cut.step(1.0 / 60.0)
		open_us.append(float(Time.get_ticks_usec() - t1) / steps)
		cut.cut_short()
	closed_us.sort()
	open_us.sort()
	print("CUTAWAY BENCH (4 turns x %d steps, house_2f): closed=%.2f..%.2f us/step, open=%.2f..%.2f us/step" % [
		steps, closed_us[0], closed_us[-1], open_us[0], open_us[-1]
	])
	cut.free()
	b.scene.free()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	if "--fault" in args and args.find("--fault") + 1 < args.size():
		fault = args[args.find("--fault") + 1]
	_test_math_and_shaders()
	_test_flat_building()
	_test_two_floor_house_and_keys()
	if "--bench" in args:
		_bench()
	if not failed and checks > 0:
		print("ANKA CUTAWAY OK (%d checks)" % checks)
	quit(1 if (failed or checks == 0) else 0)
