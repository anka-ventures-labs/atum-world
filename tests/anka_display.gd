extends SceneTree
# Panel plans for ordinary and dense screens, with and without an upscaler.
# With a display it also fits a real window and reads back what it got.
const Panel_ := preload("res://addons/anka_world/display/panel.gd")
var failed := false
var checks := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed = true
		push_error(what)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var fault := args[args.find("--fault") + 1] if "--fault" in args and args.find("--fault") + 1 < args.size() else ""
	for metal in [false, true]:
		var plain := Panel_.plan(1.0, true, metal)
		check(plain.scale == 1.0 and plain.mode == Viewport.SCALING_3D_MODE_BILINEAR, "An ordinary screen is upscaled")
	check(Panel_.plan(2.0, true, true) == {"scale": 0.5, "mode": Viewport.SCALING_3D_MODE_METALFX_SPATIAL}, "Retina without MetalFX")
	check(Panel_.plan(2.0, true, false).mode == Viewport.SCALING_3D_MODE_FSR, "No upscaler off Metal")
	check(Panel_.plan(2.0, false, false).mode == Viewport.SCALING_3D_MODE_BILINEAR, "FSR on Compatibility")
	check(absf(Panel_.plan(1.5, true, false).scale - 2.0 / 3.0) < 1e-6, "A 150% screen draws the wrong share")
	check(Panel_.plan(3.0, true, true).scale == 0.5, "Asks more than twofold of an upscaler")
	# Pixel-budget sharpness: never drops below 1/density, never overshoots budget or top.
	check(is_equal_approx(Panel_.budget_for(false, false), 1.0e6), "Native pixel budget")
	check(is_equal_approx(Panel_.budget_for(true, false), 2.6e6), "Desktop web pixel budget")
	check(is_equal_approx(Panel_.budget_for(true, true), 1.6e6), "Touch web pixel budget")
	var mac_share := Panel_.share(2560.0 * 1600.0, 2.0, 1.0e6, 1.0)
	if fault == "no_density_floor": mac_share = sqrt(1.0e6 / (2560.0 * 1600.0))
	check(is_equal_approx(mac_share, 0.5), "Retina Mac never drops below 1/density")
	var web_super := Panel_.share(1280.0 * 800.0, 1.0, 2.6e6, 1.6)
	check(web_super > 1.5 and web_super <= 1.6 and 1280.0 * 800.0 * web_super * web_super <= 2.6e6 + 1.0, "Ordinary web supersamples within budget")
	var phone_super := Panel_.share(780.0 * 1688.0, 2.0, 1.6e6, 1.6)
	if fault == "overshoot_phone_budget": phone_super = 1.6
	check(780.0 * 1688.0 * phone_super * phone_super <= 1.6e6 + 1.0, "Phone pixel budget respected even with refine")
	check(is_equal_approx(Panel_.share(0.0, 2.0, 1.0e6, 1.0), 1.0), "Zero-pixel canvas returns 1.0")
	var plan_super := Panel_.plan_budget(Vector2i(1280, 800), 1.0, 2.6e6, true, true, 1.6)
	check(plan_super.scale > 1.5 and plan_super.mode == Viewport.SCALING_3D_MODE_BILINEAR, "Supersampling uses bilinear, not spatial upscaler")
	var plan_ret := Panel_.plan_budget(Vector2i(2560, 1600), 2.0, 1.6e6, true, true, 1.0)
	check(plan_ret.scale > 0.6 and plan_ret.scale < 0.65 and plan_ret.mode == Viewport.SCALING_3D_MODE_METALFX_SPATIAL, "Retina sub-native budget picks MetalFX Spatial")
	var plan_floor_off := Panel_.plan_budget(Vector2i(2560, 1600), 2.0, 1.0e6 * 0.65 * 0.65, true, true, 1.0, 0.25)
	check(absf(plan_floor_off.scale - sqrt(1.0e6 * 0.65 * 0.65 / (2560.0 * 1600.0))) < 1e-4 and plan_floor_off.mode == Viewport.SCALING_3D_MODE_BILINEAR, "Explicit min_scale disables 1/density floor and falls back to bilinear below 0.5")
	# A 13 inch MacBook Air, an ordinary monitor to its left, a small laptop.
	var air := Rect2i(0, 74, 2560, 1500)
	check(Panel_.frame(Vector2i(1280, 720), 2.0, air) == Rect2i(0, 104, 2560, 1440), "Window on a Retina panel")
	check(Panel_.frame(Vector2i(1280, 720), 1.0, Rect2i(-1920, 30, 1920, 965)) == Rect2i(-1600, 152, 1280, 720), "Window on another screen")
	var small := Panel_.frame(Vector2i(1280, 720), 2.0, Rect2i(0, 0, 2304, 1200))
	check(small.size.x <= 2304 and small.size.y <= 1200 and absf(small.size.aspect() - 16.0 / 9.0) < 0.01, "The window leaves the screen")
	check(Panel_.frame(Vector2i(1280, 480), 2.0, Rect2i(0, 0, 1, 2)).size == Vector2i.ONE, "Tiny window collapsed")
	if DisplayServer.get_name() == "headless":
		var before := root.size
		Panel_.fit(root, Vector2i(640, 360))
		check(root.size == before, "Changed a headless window")
	else:
		await process_frame
		var before := root.size
		Panel_.fit(root, Vector2i(640, 360))
		var connections := root.dpi_changed.get_connections().size()
		Panel_.fit(root, Vector2i(640, 360))
		check(root.dpi_changed.get_connections().size() == connections, "Duplicate DPI listener")
		for i in 5: await process_frame
		var density := DisplayServer.screen_get_scale(root.current_screen)
		if DisplayServer.get_name() == "macOS": density = DisplayServer.screen_get_max_scale()
		check(root.size == before if density <= 1.0 else absf(root.size.x / density - 640.0) <= 1.0, "The window is %s at density %s" % [root.size, density])
		check(absf(root.scaling_3d_scale * minf(density, 2.0) - 1.0) < 1e-6, "3D is not one pixel a point")
		check((root.screen_space_aa != Viewport.SCREEN_SPACE_AA_DISABLED) == (density > 1.0), "The upscaler gets raw stair steps, or an ordinary screen changed")
		print("ANKA DISPLAY window ", root.size, " density ", density, " 3D ", root.scaling_3d_scale, " mode ", root.scaling_3d_mode)
	if not failed: print("ANKA DISPLAY OK (%d checks)" % checks)
	quit(1 if failed else 0)
