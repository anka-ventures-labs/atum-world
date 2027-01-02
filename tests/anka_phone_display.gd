extends SceneTree
# Tests for display/rehearsal.gd isolated-layer material/light warm-up and
# display/ladder.gd opt-in adaptive quality ladder on invented data across two unlike settings.

const Rehearsal := preload("res://addons/anka_world/display/rehearsal.gd")
const Ladder := preload("res://addons/anka_world/display/ladder.gd")

var failed := false
var checks := 0


func check(ok: bool, what: String, extra: Variant = null) -> void:
	checks += 1
	if not ok:
		failed = true
		push_error(what if extra == null else "%s (%s)" % [what, str(extra)])


func _run_sim(lad: Node, ms_fn: Callable, seconds: float, busy_fn: Callable = Callable()) -> Dictionary:
	var elapsed := 0.0
	var reached_bottom := -1.0
	var unapplied_probe := false
	var last_idx: int = lad.ladder.size() - 1
	while elapsed < seconds:
		var dt := clampf(float(ms_fn.call(elapsed)) / 1000.0, 0.004, 0.2)
		elapsed += dt
		var is_b: bool = busy_fn.is_valid() and bool(busy_fn.call(elapsed))
		if lad.pending_scale and not is_b:
			lad.pending_scale = false
			lad._applied_share = lad.share
			lad._emit_scale(lad.share)
		if lad.frame(dt):
			lad.apply(false)
			if lad._probing == "pixels" and lad.pending_scale:
				unapplied_probe = true
		if reached_bottom < 0.0 and lad.level >= last_idx and lad.goal == 30:
			reached_bottom = elapsed
	return {"reached_bottom": reached_bottom, "unapplied_probe": unapplied_probe}


func _test_rehearsal() -> void:
	var world := Node3D.new()
	root.add_child(world)
	# Existing Rehearsal.of(root, eye) caller stays unchanged (no lights, layers untouched, cleans up).
	var prop := MeshInstance3D.new()
	prop.mesh = BoxMesh.new()
	prop.layers = 1
	world.add_child(prop)
	var before_children := world.get_child_count()
	await Rehearsal.of(prop, Vector3(0, 1.5, 0))
	await process_frame
	check(world.get_child_count() == before_children, "Rehearsal.of cleans up stage")
	check(prop.layers == 1, "Rehearsal.of does not alter original node layers")

	# Isolated-layer material & light warm-up (Rehearsal.build_stage + Rehearsal.materials).
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nuniform vec4 tint = vec4(1.0);\nvoid fragment() { ALBEDO = tint.rgb; }\n"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.5, 0.6)
	var stage := Rehearsal.build_stage([
		mat,
		sh,
		{"shader": sh, "params": {"tint": Color(0.8, 0.2, 0.1)}},
	], Vector3(0, 2, 0), {"spot_light": true, "omni_light": true})
	var meshes: Array = stage.find_children("*", "MeshInstance3D", true, false)
	var spots: Array = stage.find_children("*", "SpotLight3D", true, false)
	var omnis: Array = stage.find_children("*", "OmniLight3D", true, false)
	check(meshes.size() == 3, "build_stage creates 3 material quads", meshes.size())
	for m: MeshInstance3D in meshes:
		check((m.layers & Rehearsal.WARM_LAYER) != 0, "warm-up quad carries WARM_LAYER")
		check(m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "warm-up quad disables shadows")
	check(spots.size() == 1, "build_stage adds isolated SpotLight3D")
	var spot: SpotLight3D = spots[0]
	check(spot.light_cull_mask == Rehearsal.WARM_LAYER, "SpotLight3D light_cull_mask restricted to WARM_LAYER")
	check(is_equal_approx(spot.rotation.x, -PI * 0.5), "SpotLight3D aims straight down without look_at warning")
	check(not spot.shadow_enabled, "SpotLight3D shadow off by default")
	check(omnis.size() == 1, "build_stage adds isolated OmniLight3D")
	var omni: OmniLight3D = omnis[0]
	check(omni.light_cull_mask == Rehearsal.WARM_LAYER, "OmniLight3D light_cull_mask restricted to WARM_LAYER")
	check(not omni.shadow_enabled, "OmniLight3D shadow off by default for phones")
	check((prop.layers & spot.light_cull_mask) == 0, "world geometry on layer 1 is isolated from warm-up lights")
	stage.free()

	# Rehearsal.materials runs end-to-end and frees its stage cleanly.
	var c0 := world.get_child_count()
	await Rehearsal.materials(world, [mat, sh], Vector3(0, 2, 0), {"spot_light": true, "frames": 2})
	await process_frame
	check(world.get_child_count() == c0, "Rehearsal.materials frees temporary stage")
	world.free()


func _test_ladder() -> void:
	# 1. Off by default: enabled == false leaves state and Engine untouched.
	var idle := Ladder.new()
	root.add_child(idle)
	check(not idle.enabled, "Ladder is OFF by default")
	check(idle.level == 0 and idle.goal == 60 and is_equal_approx(idle.share, 1.0), "Default Ladder starts at rung 0 / 60 FPS")
	idle.free()

	# 2. Setting A: Invented 3D action game on a phone (default 7-rung ladder + busy/combat seam).
	var combat := {"busy": false}
	var applied_scales: Array[float] = []
	var applied_rows: Array[Dictionary] = []
	var lad := Ladder.new()
	lad.enabled = true
	lad.is_busy = func() -> bool: return combat.busy
	lad.on_scale = func(s: float) -> void: applied_scales.append(s)
	lad.on_apply = func(st: Dictionary) -> void: applied_rows.append(st)
	root.add_child(lad)

	# 2a. Sudden 14 FPS emergency breaks an active hold and reaches lowest rung within 3 s.
	lad.arrived()
	_run_sim(lad, func(_t: float) -> float: return 33.3, 10.0)
	var res_14 := _run_sim(lad, func(_t: float) -> float: return 1000.0 / 14.0, 6.0)
	check(res_14.reached_bottom >= 0.0 and res_14.reached_bottom <= 3.0 and lad.level == lad.ladder.size() - 1 and lad.goal == 30,
		"14 FPS emergency breaks hold and reaches bottom rung in <= 3 s", [res_14.reached_bottom, lad.level, lad.goal])

	# 2b. Combat/busy mode: geometry-bound phone probes geometry first without deferring an unapplied scale probe.
	lad.arrived()
	combat.busy = true
	applied_scales.clear()
	var res_geo := _run_sim(lad, func(_t: float) -> float: return maxf(16.7, 14.0 + 22.0 * (1.0 - lad.detail * 0.20)), 15.0, func(_t: float) -> bool: return true)
	check(not res_geo.unapplied_probe and lad.detail >= 2 and lad.bound == "geometry",
		"Busy/combat probes geometry first without unapplied pixel probe", [lad.detail, lad.bound, res_geo.unapplied_probe])
	check(applied_scales.is_empty(), "No scale reallocation emitted while busy")
	# Also verify an emergency scale cut during combat defers until combat ends.
	_run_sim(lad, func(_t: float) -> float: return 1000.0 / 14.0, 4.0, func(_t: float) -> bool: return true)
	check(lad.pending_scale and applied_scales.is_empty(), "Emergency scale change deferred while busy", [lad.pending_scale, applied_scales])
	combat.busy = false
	_run_sim(lad, func(_t: float) -> float: return 33.3, 0.2, func(_t: float) -> bool: return false)
	check(not lad.pending_scale and not applied_scales.is_empty() and applied_scales[-1] < 0.99,
		"Deferred scale applies immediately once busy clears", [lad.pending_scale, applied_scales])

	# 2c. 30 Hz cap / Low Power Mode: holds steady 30 at level 0, breaks hold when overloaded, recovers when load eases.
	combat.busy = false
	lad.arrived()
	_run_sim(lad, func(_t: float) -> float: return 33.3, 20.0)
	check(lad.goal == 30 and lad.level == 0 and is_equal_approx(lad.share, 1.0) and lad.bound == "locked30",
		"30 Hz cap holds steady 30 at rung 0", [lad.goal, lad.level, lad.share, lad.bound])
	_run_sim(lad, func(_t: float) -> float: return maxf(33.3, 49.0 - float(lad.detail) * 4.0), 20.0)
	check(lad.goal == 30 and lad.detail >= 3, "30 Hz cap breaks hold and steps down when overloaded", [lad.goal, lad.level, lad.detail])
	var stepped_lvl: int = lad.level
	_run_sim(lad, func(_t: float) -> float: return 33.3, 90.0)
	check(lad.goal == 30 and lad.level < stepped_lvl, "30 Hz cap climbs back when load eases", [lad.goal, lad.level, stepped_lvl])

	# 2d. Thermal drift over 50 s (>20% slower from cool baseline) triggers proactive step-down.
	lad.arrived()
	_run_sim(lad, func(_t: float) -> float: return 17.0, 20.0)
	check(lad.level == 0 and lad.goal == 60, "Cool steady 58 FPS stays at rung 0")
	_run_sim(lad, func(_t: float) -> float: return 21.5, 50.0)
	check(lad.level >= 1, "Thermal drift >20% over 45 s steps down proactively", [lad.level, lad.detail])
	lad.free()

	# 3. Setting B: Unlike context — invented isometric strategy game with custom 4-rung ladder,
	#    pixel-bound GPU, persistence to temp ConfigFile, and deterministic benchmark pinning.
	var cfg_path := OS.get_user_data_dir().path_join("test_phone_ladder_%d.cfg" % OS.get_process_id())
	var strat := Ladder.new()
	strat.enabled = true
	strat.ladder = [
		{"scale": 1.00, "units": 200},
		{"scale": 0.80, "units": 150},
		{"scale": 0.65, "units": 100},
		{"scale": 0.55, "units": 50},
	]
	strat.persist_path = cfg_path
	root.add_child(strat)
	strat.arrived()
	# Pixel-bound GPU: frame time scales with share^2 (so cutting resolution helps > 7%).
	_run_sim(strat, func(_t: float) -> float: return 12.0 + 18.0 * strat.share * strat.share, 35.0)
	check(strat.bound == "pixels" and strat.level >= 1 and strat.share < 0.99,
		"Pixel-bound custom ladder detects pixels and scales down", [strat.bound, strat.level, strat.share])
	check(FileAccess.file_exists(cfg_path), "Steady custom ladder persisted to ConfigFile")
	var saved_level := strat.level
	var saved_share := strat.share

	# Reload persisted state into a fresh Ladder instance.
	var strat2 := Ladder.new()
	strat2.enabled = true
	strat2.ladder = strat.ladder.duplicate(true)
	strat2.persist_path = cfg_path
	root.add_child(strat2)
	check(strat2.level == saved_level and is_equal_approx(strat2.share, saved_share),
		"Reloaded Ladder restores persisted rung and scale", [strat2.level, saved_level, strat2.share, saved_share])

	# Deterministic pin() override for benchmarks.
	strat2.pin(2)
	check(strat2.level == 2 and strat2.detail == 2 and strat2.goal == 30 and strat2.current_state().row.units == 100,
		"pin(2) sets rung 2 and goal 30", strat2.current_state())
	check(strat2.status_text() == "level=2 scale=0.65 goal=30", "status_text matches pinned state", strat2.status_text())
	strat2.pin(0)
	check(strat2.level == 0 and strat2.goal == 60, "pin(0) resets to rung 0 and goal 60")

	strat2.reset_saved()
	check(not FileAccess.file_exists(cfg_path), "reset_saved removes ConfigFile")
	strat.free()
	strat2.free()

	# 4. Pixel-budget single-owner mode (replacing sharp.gd without a second ladder).
	var args := OS.get_cmdline_user_args()
	var fault := args[args.find("--fault") + 1] if "--fault" in args and args.find("--fault") + 1 < args.size() else ""
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 800)
	root.add_child(vp)
	var sharp := Ladder.new()
	sharp.enabled = true
	sharp.pixel_budget = 2.6e6
	sharp.ladder = Ladder.pixel_rungs(6, 0.7)
	sharp.least_scale = 0.25
	sharp.test_viewport_size = Vector2i(1280, 800)
	sharp.test_density = 1.0
	var sharp_scales: Array[float] = []
	sharp.on_scale = func(s: float) -> void: sharp_scales.append(s)
	root.add_child(sharp)
	sharp.bind_viewport(vp)
	check(is_equal_approx(vp.scaling_3d_scale, 1.0), "1x desktop starts at scale 1.0", vp.scaling_3d_scale)
	# Refine for cutaway on 1x desktop supersamples within 2.6M pixel budget.
	sharp.refine(1.6)
	var expected_super := sqrt(2.6e6 / (1280.0 * 800.0))
	check(absf(vp.scaling_3d_scale - expected_super) < 0.01, "refine(1.6) supersamples within 2.6M budget", [vp.scaling_3d_scale, expected_super])
	check(1280.0 * 800.0 * vp.scaling_3d_scale * vp.scaling_3d_scale <= 2.6e6 + 1.0, "Supersampled pixels stay within budget")
	# Simulate slow frames while refined: ladder steps down while refined, then refine(1.0) restores walking state!
	_run_sim(sharp, func(_t: float) -> float: return 14.0 + 25.0 * sharp.share * sharp.share, 20.0)
	check(sharp.level >= 1, "Slow refined view steps down single ladder", sharp.level)
	if fault == "no_refine_restore": sharp._refined_saved.clear()
	sharp.refine(1.0)
	check(sharp.level == 0 and is_equal_approx(sharp.share, 1.0) and is_equal_approx(vp.scaling_3d_scale, 1.0),
		"refine(1.0) restores saved walking ladder state and viewport scale", [sharp.level, sharp.share, vp.scaling_3d_scale])
	# Phone dense canvas (390x844 @ 2x = 780x1688, budget 1.6M): refine(1.6) still caps pixels <= 1.6M.
	sharp.pixel_budget = 1.6e6
	sharp.test_viewport_size = Vector2i(780, 1688)
	sharp.test_density = 2.0
	sharp.refine(1.6)
	check(780.0 * 1688.0 * vp.scaling_3d_scale * vp.scaling_3d_scale <= 1.6e6 + 1.0, "Phone refine obeys 1.6M pixel ceiling", vp.scaling_3d_scale)
	sharp.refine(1.0)
	# Retina 2560x1600 @ 2x with 1.0M budget floors cleanly at 1/density = 0.5.
	sharp.pixel_budget = 1.0e6
	sharp.test_viewport_size = Vector2i(2560, 1600)
	sharp.test_density = 2.0
	sharp.apply_viewport()
	check(is_equal_approx(vp.scaling_3d_scale, 0.5), "Retina 2x floors at 1/density = 0.5", vp.scaling_3d_scale)
	# Exercise the real deferred path without an on_scale callback writing the viewport.
	sharp.pixel_budget = 2.6e6
	sharp.apply_viewport()
	var walking_scale := vp.scaling_3d_scale
	combat.busy = true
	sharp.is_busy = func() -> bool: return combat.busy
	sharp.share = 0.65
	sharp.apply()
	check(sharp.pending_scale and is_equal_approx(vp.scaling_3d_scale, walking_scale), "Busy viewport stays put")
	combat.busy = false
	sharp._process(0.016)
	check(not sharp.pending_scale and vp.scaling_3d_scale < walking_scale and is_equal_approx(vp.scaling_3d_scale, sharp_scales[-1]),
		"Deferred cut reaches the bound viewport and the callback together", [vp.scaling_3d_scale, sharp_scales[-1]])
	# Unbind cleanly drops signal connections.
	sharp.unbind_viewport()
	check(not vp.size_changed.is_connected(sharp.apply_viewport), "unbind_viewport disconnects size_changed")
	sharp.free()
	vp.free()

	# 5. Draw-call-bound slow phone (48 ms regardless of pixel scale): keeps resolution once pixel probe fails.
	var draw_bound := Ladder.new()
	draw_bound.enabled = true
	draw_bound.pixel_budget = 1.6e6
	draw_bound.ladder = Ladder.pixel_rungs(6, 0.7)
	draw_bound.least_scale = 0.25
	draw_bound.test_viewport_size = Vector2i(1170, 2532)
	draw_bound.test_density = 3.0
	root.add_child(draw_bound)
	draw_bound.arrived()
	_run_sim(draw_bound, func(_t: float) -> float: return 48.0, 35.0)
	check(draw_bound._pixels_idle and is_equal_approx(draw_bound.share, 1.0),
		"Draw-call-bound phone does not sacrifice resolution when fewer pixels do not help",
		[draw_bound._pixels_idle, draw_bound.share, draw_bound.level, draw_bound.goal])
	draw_bound.free()

	# 6. refine() saves and restores walking adaptive timers, flags, and probe/retry origins.
	var ref_lad := Ladder.new()
	ref_lad.enabled = true
	ref_lad.pixel_budget = 2.6e6
	ref_lad.ladder = Ladder.pixel_rungs(6, 0.7)
	ref_lad.test_viewport_size = Vector2i(1280, 800)
	ref_lad.test_density = 1.0
	root.add_child(ref_lad)
	ref_lad._rise = 77.0
	ref_lad._rise_next = 80.0
	ref_lad._raised = true
	ref_lad._hold_next = 120.0
	ref_lad._retry_60 = 42.0
	ref_lad._retry_60_next = 240.0
	ref_lad._trying_60 = true
	ref_lad._floor_slow = 2
	ref_lad._probe_applied = false
	ref_lad._from_level = 1
	ref_lad._from_detail = 2
	ref_lad._from_share = 0.82
	ref_lad._was = 24.5
	ref_lad._retry_from_level = 2
	ref_lad._retry_from_detail = 3
	ref_lad._retry_from_share = 0.74
	ref_lad._pixels_idle = true
	ref_lad._plunge_mean = 47.5
	ref_lad._plunge_share = 0.91
	ref_lad.refine(1.6)
	_run_sim(ref_lad, func(_t: float) -> float: return 14.0 + 25.0 * ref_lad.share * ref_lad.share, 30.0)
	ref_lad.refine(1.0)
	check(is_equal_approx(ref_lad._rise, 77.0) and is_equal_approx(ref_lad._rise_next, 80.0)
		and ref_lad._raised and is_equal_approx(ref_lad._hold_next, 120.0)
		and is_equal_approx(ref_lad._retry_60, 42.0) and is_equal_approx(ref_lad._retry_60_next, 240.0)
		and ref_lad._trying_60 and ref_lad._floor_slow == 2
		and not ref_lad._probe_applied and ref_lad._from_level == 1 and ref_lad._from_detail == 2
		and is_equal_approx(ref_lad._from_share, 0.82) and is_equal_approx(ref_lad._was, 24.5)
		and ref_lad._retry_from_level == 2 and ref_lad._retry_from_detail == 3
		and is_equal_approx(ref_lad._retry_from_share, 0.74) and ref_lad._pixels_idle
		and is_equal_approx(ref_lad._plunge_mean, 47.5) and is_equal_approx(ref_lad._plunge_share, 0.91),
		"refine(1.0) restores full walking timers, flags, and probe/retry origins",
		[ref_lad._rise, ref_lad._retry_60, ref_lad._from_share, ref_lad._pixels_idle])
	ref_lad.free()

	# 7. density_floor = false turns off the 1/density floor on every path (bind_viewport,
	#    effective_viewport_scale, apply_viewport, apply, refine, deferred _process, state & status_text).
	var vp_nf := SubViewport.new()
	vp_nf.size = Vector2i(2560, 1600)
	root.add_child(vp_nf)
	var nf := Ladder.new()
	nf.enabled = true
	nf.pixel_budget = 1.0e6
	nf.density_floor = false
	nf.least_scale = 0.25
	nf.test_viewport_size = Vector2i(2560, 1600)
	nf.test_density = 2.0
	var nf_scales: Array[float] = []
	nf.on_scale = func(s: float) -> void: nf_scales.append(s)
	root.add_child(nf)
	nf.bind_viewport(vp_nf)
	var exp_base := sqrt(1.0e6 / (2560.0 * 1600.0)) # ~0.4941 < 1/density (0.5)
	check(absf(nf.effective_viewport_scale() - exp_base) < 1e-4,
		"density_floor=false effective_viewport_scale drops below 1/density",
		[nf.effective_viewport_scale(), exp_base])
	check(absf(vp_nf.scaling_3d_scale - exp_base) < 1e-4 and vp_nf.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR,
		"density_floor=false bind_viewport/apply_viewport drops below 0.5 with bilinear mode",
		[vp_nf.scaling_3d_scale, vp_nf.scaling_3d_mode, exp_base])
	check(absf(float(nf.current_state().viewport_scale) - exp_base) < 1e-4,
		"density_floor=false current_state().viewport_scale drops below 0.5", nf.current_state().viewport_scale)
	check(nf.status_text() == "level=0 scale=%.2f goal=60" % exp_base,
		"density_floor=false status_text reports unclamped scale", nf.status_text())
	# apply() on a lower rung drops further below 0.5 and stays clamped by least_scale.
	nf.share = 0.65
	nf.apply(true)
	var exp_cut := sqrt(1.0e6 * 0.65 * 0.65 / (2560.0 * 1600.0)) # ~0.3212
	check(absf(vp_nf.scaling_3d_scale - exp_cut) < 1e-4 and absf(nf_scales[-1] - exp_cut) < 1e-4,
		"density_floor=false apply() reaches ~0.32 on both viewport and callback",
		[vp_nf.scaling_3d_scale, nf_scales[-1], exp_cut])
	# Clamps cleanly at least_scale when budget*share^2 would go lower.
	nf.share = 0.40
	nf.apply(true)
	check(is_equal_approx(vp_nf.scaling_3d_scale, 0.25) and is_equal_approx(nf.effective_viewport_scale(), 0.25),
		"density_floor=false clamps at least_scale=0.25", [vp_nf.scaling_3d_scale, nf.effective_viewport_scale()])
	# refine(1.6) and refine(1.0) keep density_floor=false honored on both transitions.
	nf.refine(1.6)
	check(absf(vp_nf.scaling_3d_scale - exp_base) < 1e-4,
		"density_floor=false refine(1.6) respects budget without 1/density floor", vp_nf.scaling_3d_scale)
	nf.refine(1.0)
	check(is_equal_approx(vp_nf.scaling_3d_scale, 0.25),
		"density_floor=false refine(1.0) restores below-0.5 scale", vp_nf.scaling_3d_scale)
	# Deferred _process path when busy clears.
	var nf_busy := {"on": true}
	nf.is_busy = func() -> bool: return nf_busy.on
	nf.share = 0.70
	nf.apply(false)
	var exp_def := sqrt(1.0e6 * 0.70 * 0.70 / (2560.0 * 1600.0)) # ~0.3459
	check(nf.pending_scale and is_equal_approx(vp_nf.scaling_3d_scale, 0.25),
		"density_floor=false defers scale while busy")
	nf_busy.on = false
	nf._process(0.016)
	check(not nf.pending_scale and absf(vp_nf.scaling_3d_scale - exp_def) < 1e-4 and absf(nf_scales[-1] - exp_def) < 1e-4,
		"density_floor=false deferred _process applies below-0.5 scale to viewport and callback",
		[vp_nf.scaling_3d_scale, nf_scales[-1], exp_def])
	nf.unbind_viewport()
	nf.free()
	vp_nf.free()


func _initialize() -> void:
	await _test_rehearsal()
	_test_ladder()
	if not failed:
		print("ANKA PHONE DISPLAY OK (%d checks)" % checks)
	quit(1 if failed else 0)
