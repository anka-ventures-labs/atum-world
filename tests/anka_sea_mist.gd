extends SceneTree
## Headless tests for addons/anka_world/weather/sea_mist.gd + sea_mist.gdshader.
## Covers two unlike coastal contexts (cold high-latitude west coast at dawn and warm
## southern-hemisphere east coast at noon), direct settings mode, weather/lighting
## composition (rain overcast, baseline haze, terrain sun access), 1,200-step diurnal
## middle continuity, non-zero sea_level, reference-latitude anchor, and 1,000-point cost.

const SeaMist := preload("res://addons/anka_world/weather/sea_mist.gd")
const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Clock := preload("res://addons/anka_world/lighting/clock.gd")
const Simple := preload("res://addons/anka_world/display/simple.gd")

const FORBIDDEN := [
	"pacific", "malibu", "bixby", "california", "santa_monica", "gorda",
	"monterey", "big_sur", "san_francisco", "wanderlust", "novino", "ocean_park",
]

var _ok := true
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		return
	_ok = false
	push_error("ANKA SEA MIST FAIL: " + msg)


func _initialize() -> void:
	_run.call_deferred()


func _make_cold_west_coast() -> Dictionary:
	# Invented high-latitude cold upwelling coast (~52N, running N -> S, sea on right = west).
	var coast := []
	for i in 25:
		var lat := 53.2 - float(i) * 0.1
		var lon := -10.5 + 0.04 * sin(float(i) * 0.35)
		coast.append([lat, lon])
	return {
		"version": 1,
		"sea_side": "right",
		"off_season": 0.35,
		"coast": coast,
		"stations": [
			{
				"id": "north_head", "at": [52.8, -10.5], "peak": 205, "share": 0.92,
				"top": 210.0, "base": 0.0, "thick": 0.0042, "reach": 2400.0,
				"haze": 0.95, "low": 0.15, "high": 0.30, "wind": [5.5, 2.5],
			},
			{
				"id": "south_bay", "at": [51.2, -10.5], "peak": 195, "share": 0.80,
				"top": 290.0, "base": 45.0, "thick": 0.0032, "reach": 4200.0,
				"haze": 0.85, "low": 0.12, "high": 0.25, "wind": [4.0, 1.0],
			},
		],
	}


func _make_warm_east_coast() -> Dictionary:
	# Invented subtropical southern-hemisphere east coast (~27S, running S -> N, sea on right = east).
	var coast := []
	for i in 17:
		var lat := -28.0 + float(i) * 0.125
		var lon := 153.4 + 0.02 * cos(float(i) * 0.4)
		coast.append([lat, lon])
	return {
		"version": 1,
		"sea_side": "right",
		"off_season": 0.45,
		"coast": coast,
		"stations": [
			{
				"id": "cape_warm", "at": [-27.0, 153.4], "peak": 165, "share": 0.58,
				"top": 440.0, "base": 160.0, "thick": 0.0018, "reach": 1800.0,
				"haze": 1.15, "low": 0.10, "high": 0.35, "wind": [-3.5, -1.5],
			},
		],
	}


func _run() -> void:
	await process_frame
	_test_hygiene_and_compat()
	_test_koschmieder_and_helpers()
	_test_cold_west_coast()
	_test_warm_east_coast_and_ref_lat()
	_test_direct_settings_mode()
	_test_weather_and_lighting_composition()
	_test_follow_settle_and_veiled()
	_test_thousand_point_cost()
	if _ok:
		print("ANKA SEA MIST OK (%d checks)" % _checks)
	quit(0 if _ok else 1)


func _test_hygiene_and_compat() -> void:
	for rel in ["res://addons/anka_world/weather/sea_mist.gd", "res://addons/anka_world/weather/sea_mist.gdshader"]:
		var text := FileAccess.get_file_as_string(rel)
		_check(not text.is_empty(), "file exists: " + rel)
		var low := text.to_lower()
		for word in FORBIDDEN:
			_check(not low.contains(word), "%s must not mention '%s'" % [rel, word])
		var at := text.find("res://")
		while at >= 0:
			_check(text.substr(at).begins_with("res://addons/anka_world/"), "%s reaches outside addon" % rel)
			at = text.find("res://", at + 6)
	var shader: Shader = load("res://addons/anka_world/weather/sea_mist.gdshader")
	_check(shader != null and not shader.get_shader_uniform_list().is_empty(), "sea_mist.gdshader compiles and exposes uniforms")
	# Verify Compatibility/WebGL sRGB adapter transforms sea_mist.gdshader cleanly and idempotently.
	var adapted := Simple.turned(shader.code)
	_check(adapted.contains("ALBEDO = anka_to_screen(ALBEDO)"), "Simple.turned adapts sea_mist.gdshader ALBEDO")
	_check(Simple.turned(adapted) == adapted, "Simple.turned is idempotent on sea_mist.gdshader")
	# Verify Compatibility sky-depth branch exists (raw_depth >= 0.99999 in OpenGL vs <= 0.00001 in Vulkan).
	_check(shader.code.contains("RENDERER_COMPATIBILITY") and shader.code.contains("0.99999"), "Compatibility sky depth guard present")


func _test_koschmieder_and_helpers() -> void:
	# WMO fog/mist boundary: V = 1000 m -> sigma = ln(20) / 1000 ~= 0.0029957 m^-1.
	var s_1km := SeaMist.extinction_for_visibility(1000.0)
	_check(absf(s_1km - 0.0029957) < 1e-5, "Koschmieder 1 km extinction (got %.6f)" % s_1km)
	_check(absf(SeaMist.visibility_for_extinction(s_1km) - 1000.0) < 0.05, "Koschmieder inverse 1 km")
	var mist := SeaMist.new()
	mist.visibility = 800.0
	_check(absf(mist.thickness - SeaMist.extinction_for_visibility(800.0)) < 1e-6, "visibility setter updates thickness")
	_check(absf(mist.visibility - 800.0) < 0.1, "visibility getter round-trips")
	# Bad data rejected cleanly with why populated and zero push_error.
	_check(not mist.read_coast({}) and not mist.why.is_empty(), "empty coast rejected")
	_check(not mist.read_coast({"version": 1, "coast": [[0.0, 0.0]], "stations": [{"at": [0.0, 0.0]}]}), "1-point coast rejected")
	_check(not mist.read_coast({"version": 1, "coast": [[0.0, 0.0], [1.0, 0.0]], "stations": []}), "empty stations rejected")
	# Geographic helpers.
	var p := SeaMist.place({"box": [50.0, -10.0, 50.2, -9.8]}, Vector3(0.0, 5.0, -1111.32))
	_check(p.distance_to(Vector2(50.11, -9.9)) < 1e-4, "place() north shift from box")
	_check(not SeaMist.place({}).is_finite(), "place() empty dict is non-finite")
	_check(absf(SeaMist.day_of(20.0) - 141.0) < 3.0, "day_of(+20 deg) ~= day 141")
	mist.free()


func _test_cold_west_coast() -> void:
	var mist := SeaMist.new()
	var coast := _make_cold_west_coast()
	_check(mist.read_coast(coast), "cold coast loads")
	# Point inland (east of -10.5) vs offshore (west of -10.5).
	var inland_s := mist.shore_at(Vector2(52.4, -10.42))
	var sea_s := mist.shore_at(Vector2(52.4, -10.58))
	_check(absf(Vector2(inland_s.x, inland_s.y).length() - 1.0) < 1e-4, "cold coast inland vector unit length")
	_check(inland_s.x > 0.8 and inland_s.z > 2000.0, "cold coast inland is east and > 2 km (got %s)" % inland_s)
	_check(sea_s.z < -2000.0, "cold coast offshore is negative (got %.0f)" % sea_s.z)

	# Reversing coastline with sea_side='left' yields the same inland side.
	var rev := coast.duplicate(true)
	rev.coast.reverse()
	rev.sea_side = "left"
	var mist_rev := SeaMist.new()
	_check(mist_rev.read_coast(rev), "reversed coast with sea_side=left loads")
	var inland_rev := mist_rev.shore_at(Vector2(52.4, -10.42))
	_check(inland_rev.x > 0.8 and absf(inland_rev.z - inland_s.z) < 25.0, "sea_side=left matches reversed coastline (%s vs %s)" % [inland_rev, inland_s])
	mist_rev.free()

	# Dawn vs midday vs high elevation vs winter vs determinism.
	var where := Vector2(52.6, -10.48)
	var dawn := mist.reading(where, 6.0, 25.0, 1, 20.0)
	var mid_morn := mist.reading(where, 9.5, 25.0, 1, 20.0)
	var noon := mist.reading(where, 13.5, 25.0, 1, 20.0)
	var dusk := mist.reading(where, 19.0, 25.0, 1, 20.0)
	var high := mist.reading(where, 6.0, 850.0, 1, 20.0)
	var winter := mist.reading(where, 6.0, 25.0, 1, -20.0)
	_check(dawn.reach > 1200.0 and noon.reach < -1500.0, "advances onshore at dawn and retreats offshore at noon")
	_check(dawn.base < mid_morn.base and dawn.haze > noon.haze + 0.1, "base lifts during morning burn-off and dawn is hazier")
	_check(dusk.reach > noon.reach, "bank begins returning by evening")
	_check(dawn.visibility < 1000.0 and dawn.visibility > 400.0, "cold dawn visibility in WMO coastal fog range (%.0f m)" % dawn.visibility)
	_check(high.haze < dawn.haze * 0.6 and high.overhead < 0.01, "clear air and zero overhead dimming above inversion")
	_check(winter.amount < dawn.amount * 0.7, "off-season winter reduces marine layer")
	_check(mist.reading(where, 6.0, 25.0, 1, 20.0) == dawn, "deterministic repeat reading")

	# Middle-of-day continuity across 1,200 steps (every 0.02 h, including midnight wrap).
	var last := mist.reading(where, 23.98, 25.0)
	var worst := {"amount": 0.0, "haze": 0.0, "overhead": 0.0, "base": 0.0, "top": 0.0, "reach": 0.0, "thick": 0.0}
	for i in 1200:
		var cur := mist.reading(where, float(i) * 0.02, 25.0)
		for k in worst:
			worst[k] = maxf(worst[k], absf(float(cur[k]) - float(last[k])))
		last = cur
	_check(worst.amount < 0.015 and worst.haze < 0.015 and worst.overhead < 0.05 and worst.base < 3.5 and worst.top < 3.5 and worst.reach < 220.0 and worst.thick < 0.0002,
		"1200-step diurnal continuity holds across all middle hours: %s" % [worst])

	# Station interpolation in the middle of the coast (not just at station endpoints).
	var r_north := mist.reading(Vector2(52.8, -10.5), 6.0, 25.0)
	var r_mid := mist.reading(Vector2(52.0, -10.5), 6.0, 25.0)
	var r_south := mist.reading(Vector2(51.2, -10.5), 6.0, 25.0)
	_check(r_mid.top > r_north.top + 10.0 and r_mid.top < r_south.top - 10.0, "midpoint station top interpolates smoothly (%.1f < %.1f < %.1f)" % [r_north.top, r_mid.top, r_south.top])

	# Station order invariance.
	var swapped := coast.duplicate(true)
	swapped.stations.reverse()
	var mist2 := SeaMist.new()
	mist2.read_coast(swapped)
	_check(mist2.reading(Vector2(52.0, -10.5), 8.0, 30.0) == mist.reading(Vector2(52.0, -10.5), 8.0, 30.0), "station order invariance")
	mist2.free()
	mist.free()


func _test_warm_east_coast_and_ref_lat() -> void:
	var mist := SeaMist.new()
	_check(mist.read_coast(_make_warm_east_coast()), "warm east coast loads")
	var inland := mist.shore_at(Vector2(-27.0, 153.30))
	var offshore := mist.shore_at(Vector2(-27.0, 153.50))
	_check(inland.x < -0.8 and inland.z > 4000.0, "warm east coast: west is inland (%s)" % inland)
	_check(offshore.z < -4000.0, "warm east coast: east is offshore (%.0f)" % offshore.z)
	var noon := mist.reading(Vector2(-27.0, 153.38), 13.0, 50.0, 1, 20.0)
	_check(noon.base >= 160.0 and noon.top > 350.0, "warm east coast keeps lifted higher inversion (base=%.0f top=%.0f)" % [noon.base, noon.top])
	_check(noon.reach < -2000.0, "warm noon bank stands offshore (reach=%.0f)" % noon.reach)

	# Reference latitude test: longitude-to-metres anchor must use coast's own latitude (not hardcoded 36 deg).
	var rig := Rig.new()
	root.add_child(rig)
	rig.setup(SeaMist.coastal_profile())
	rig.sun_direction = Clock.new(60.0, 20.0, 8.0).sun()
	rig.update_light()
	rig.update_sky()
	var high_lat := SeaMist.new()
	root.add_child(high_lat)
	var arctic := {
		"version": 1, "coast": [[60.0, 5.0], [59.8, 5.0]],
		"stations": [{"id": "fjord", "at": [59.9, 5.0], "peak": 180, "share": 0.9, "top": 250.0, "base": 0.0, "thick": 0.003, "reach": 2000.0, "haze": 0.8, "low": 0.1, "high": 0.2, "wind": [0.0, 0.0]}],
	}
	high_lat.sea_level = 12.5
	_check(high_lat.setup(rig, arctic), "60N coast setup succeeds")
	high_lat.tell(Vector2(59.9, 5.1), 6.0, 22.5)
	high_lat.follow(0.0, Vector3.ZERO, Vector2(59.9, 5.1))
	var anchor: Vector2 = high_lat._air.get_shader_parameter("anka_mist_anchor")
	var expected_x := fposmod(0.1 * SeaMist.EAST * cos(deg_to_rad(59.9)), SeaMist.TILE)
	var wrong_36_x := fposmod(0.1 * SeaMist.EAST * cos(deg_to_rad(36.0)), SeaMist.TILE)
	_check(absf(anchor.x - expected_x) < 25.0 and absf(anchor.x - wrong_36_x) > 1000.0,
		"geographic anchor uses coast latitude cos(59.9) not hardcoded cos(36): got %.1f expected %.1f" % [anchor.x, expected_x])
	var heights: Vector4 = high_lat._air.get_shader_parameter("anka_mist_heights")
	_check(absf(heights.x - 12.5) < 1e-4, "non-zero sea_level forwarded to shader (got %.2f)" % heights.x)
	# Verify non-zero sea_level offsets eye height in tell() (at sea_level=12.5, eye y=12.5 is height=0, not 11.6).
	var r_at_sea := high_lat.reading(Vector2(59.9, 5.0), 6.0, 0.0)
	var t_at_sea := high_lat.tell(Vector2(59.9, 5.0), 6.0, 12.5)
	_check(absf(t_at_sea.overhead - r_at_sea.overhead) < 1e-4, "tell() subtracts configured sea_level, not hardcoded 0.9")

	high_lat.queue_free()
	rig.queue_free()
	mist.free()


func _test_direct_settings_mode() -> void:
	var rig := Rig.new()
	root.add_child(rig)
	rig.setup({})
	rig.sun_direction = Clock.new(40.0, 15.0, 7.0).sun()
	rig.update_light()
	rig.update_sky()

	var mist := SeaMist.new()
	root.add_child(mist)
	_check(mist.setup(rig), "direct-mode setup without coast JSON succeeds")
	_check(not mist.has_coast(), "has_coast() false in direct mode")
	mist.sea_level = -5.0
	mist.base = 20.0
	mist.top = 180.0
	mist.visibility = 600.0
	mist.wind = Vector2(6.0, -3.0)
	mist.inland_dir = Vector2(0.0, -1.0)
	mist.shore_line = 100.0
	mist.reach = 900.0
	mist.use_diurnal = false

	# Eye at z = -200 -> dot((0, -200), (0, -1)) - 100 = +100 m inland (< reach 900 m).
	var r_literal := mist.tell_local(Vector3(0.0, 35.0, -200.0), 14.0)
	_check(absf(r_literal.base - 20.0) < 1e-4 and absf(r_literal.top - 180.0) < 1e-4, "use_diurnal=false applies base/top literally")
	_check(absf(r_literal.visibility - 600.0) < 0.2, "use_diurnal=false applies visibility literally (%.1f)" % r_literal.visibility)
	_check(absf(r_literal.shore.z - 100.0) < 1e-3, "direct-mode signed shore distance (%.1f)" % r_literal.shore.z)

	# Turning use_diurnal=true makes hour modulate reach and thickness.
	mist.use_diurnal = true
	var r_dawn := mist.tell_local(Vector3(0.0, 35.0, -200.0), 6.0)
	var r_noon := mist.tell_local(Vector3(0.0, 35.0, -200.0), 14.0)
	_check(r_dawn.reach > 500.0 and r_noon.reach < -1000.0, "direct mode diurnal hour shifts bank onshore/offshore")
	_check(r_dawn.thick > r_noon.thick * 1.4, "direct mode diurnal hour thins midday bank")

	# Wind drift advances shader anchor in follow().
	mist.follow(0.0, Vector3(0.0, 35.0, -200.0))
	var a0: Vector2 = mist._air.get_shader_parameter("anka_mist_anchor")
	mist.rig.time = 40.0
	mist.follow(10.0, Vector3(0.0, 35.0, -200.0))
	# The game moves the clock of the clouds. Moved here as well they would fly at twice their speed.
	_check(is_equal_approx(mist.rig.time, 40.0), "follow() leaves the clock of the rig alone (%.1f)" % mist.rig.time)
	var a1: Vector2 = mist._air.get_shader_parameter("anka_mist_anchor")
	var expected_shift := (-mist.wind * 10.0)
	var diff := Vector2(fposmod(a1.x - a0.x + SeaMist.TILE * 0.5, SeaMist.TILE) - SeaMist.TILE * 0.5,
		fposmod(a1.y - a0.y + SeaMist.TILE * 0.5, SeaMist.TILE) - SeaMist.TILE * 0.5)
	_check(diff.distance_to(expected_shift) < 0.05, "wind moves billow anchor by -wind*dt (got %s expected %s)" % [diff, expected_shift])

	mist.queue_free()
	rig.queue_free()


func _test_weather_and_lighting_composition() -> void:
	var rig := Rig.new()
	root.add_child(rig)
	rig.setup(SeaMist.coastal_profile())
	var clock := Clock.new(52.4, 20.0, 7.0)
	rig.sun_direction = clock.sun()
	var mist := SeaMist.new()
	root.add_child(mist)
	mist.setup(rig, _make_cold_west_coast())

	# Existing weather rain/overcast and terrain shadow MUST be preserved, not clobbered.
	rig.cover = 0.78
	mist.tell(Vector2(52.6, -10.48), 7.0, 20.0, 1, 20.0, 0.30, 0.60)
	_check(absf(rig.cover - 0.78) < 1e-5, "sea mist must NOT clobber weather rig.cover (got %.3f)" % rig.cover)
	_check(rig.haze >= 0.30 and rig.haze <= 1.0, "sea mist preserves baseline haze >= 0.30 (got %.3f)" % rig.haze)
	_check(rig.sun_access > 0.2 and rig.sun_access <= 0.60, "sea mist composes multiplicatively with terrain_sun_access=0.60 (got %.3f)" % rig.sun_access)
	rig.update_light()
	rig.update_sky()
	mist.follow(0.016, Vector3.ZERO, Vector2(52.6, -10.48))
	_check(absf(float(mist._air.get_shader_parameter("anka_overcast")) - 0.78) < 1e-4, "bound mist shader receives rig anka_overcast=0.78")
	var sun_overcast: Vector3 = mist._air.get_shader_parameter("anka_mist_sun_light")
	rig.cover = 0.0
	rig.update_light()
	rig.update_sky()
	mist.follow(0.016, Vector3.ZERO, Vector2(52.6, -10.48))
	var sun_clear: Vector3 = mist._air.get_shader_parameter("anka_mist_sun_light")
	_check(sun_overcast.length() < sun_clear.length() * 0.15, "overcast rain dims mist sun scattering (%.3f vs %.3f)" % [sun_overcast.length(), sun_clear.length()])

	# LUT churn check: 12-hour drive (600 steps) should not exceed clear-sky LUT updates by > 2%.
	var lut_counts := []
	for with_mist in [false, true]:
		var r2 := Rig.new()
		root.add_child(r2)
		r2.setup(SeaMist.coastal_profile())
		var c2 := Clock.new(52.4, 20.0)
		var m2: Node3D = null
		if with_mist:
			m2 = SeaMist.new()
			root.add_child(m2)
			m2.setup(r2, _make_cold_west_coast())
		for i in 600:
			c2.hour = 5.0 + float(i) * 0.02
			r2.sun_direction = c2.sun()
			if with_mist:
				m2.tell(Vector2(52.6 - float(i) * 0.001, -10.48), c2.hour, 35.0 + 40.0 * sin(float(i) * 0.3))
			r2.update_light()
			r2.update_sky()
		lut_counts.append(r2.lut_updates)
		if with_mist:
			var before := r2.lut_updates
			for h in 400:
				m2.tell(Vector2(52.6, -10.48), 8.5, float(h))
				r2.update_sky()
			_check(r2.lut_updates - before < 16, "400 m climb causes < 16 LUT updates (got %d)" % (r2.lut_updates - before))
			m2.queue_free()
		r2.queue_free()
	_check(lut_counts[1] <= int(ceil(float(lut_counts[0]) * 1.02)) + 2, "12h drive LUT updates comparable: %s" % [lut_counts])
	print("sea mist 12h LUT updates (clear vs mist): %s" % [lut_counts])

	mist.queue_free()
	rig.queue_free()


func _test_follow_settle_and_veiled() -> void:
	var rig := Rig.new()
	root.add_child(rig)
	rig.setup({})
	rig.sun_direction = Clock.new(45.0, 15.0, 7.0).sun()
	rig.update_light()
	rig.update_sky()

	var mist := SeaMist.new()
	root.add_child(mist)
	mist.setup(rig)
	mist.use_diurnal = false
	mist.base = 0.0
	mist.top = 150.0
	mist.thickness = 0.004
	mist.tell_local(Vector3.ZERO, 7.0)
	mist.follow(0.016, Vector3.ZERO)
	_check(mist._veil.visible, "veil visible by default")
	# Change top smoothly vs settle().
	mist.top = 350.0
	mist.tell_local(Vector3.ZERO, 7.0)
	mist.follow(0.1, Vector3.ZERO)
	var mid_h: Vector4 = mist._air.get_shader_parameter("anka_mist_heights")
	_check(mid_h.z > 155.0 and mid_h.z < 200.0, "follow() eases top smoothly (%.1f)" % mid_h.z)
	mist.settle()
	mist.follow(0.1, Vector3.ZERO)
	var snapped_h: Vector4 = mist._air.get_shader_parameter("anka_mist_heights")
	_check(absf(snapped_h.z - 350.0) < 0.01, "settle() snaps top immediately after jump (%.1f)" % snapped_h.z)
	# veiled = false hides fullscreen mesh while keeping rig haze active.
	mist.veiled = false
	_check(not mist._veil.visible and rig.haze > 0.1, "veiled=false hides veil while keeping rig haze")
	mist.layer_mask = 1 << 12
	_check(mist._veil.layers == (1 << 12), "layer_mask updates veil layers")

	mist.queue_free()
	rig.queue_free()


func _test_thousand_point_cost() -> void:
	# 1,000-point coastline stress & cost measurement.
	var coast := []
	for i in 1000:
		coast.append([55.0 - float(i) * 0.01, -12.0 + 0.05 * sin(float(i) * 0.08)])
	var data := {
		"version": 1, "coast": coast,
		"stations": [
			{"id": "a", "at": [54.0, -12.0], "peak": 190, "share": 0.9, "top": 220.0, "base": 0.0, "thick": 0.0038, "reach": 2000.0, "haze": 0.9, "low": 0.1, "high": 0.3, "wind": [4.0, 2.0]},
			{"id": "b", "at": [46.0, -12.0], "peak": 175, "share": 0.6, "top": 400.0, "base": 140.0, "thick": 0.0020, "reach": 3500.0, "haze": 1.1, "low": 0.1, "high": 0.3, "wind": [3.0, -1.0]},
		],
	}
	var mist := SeaMist.new()
	_check(mist.read_coast(data), "1000-point coast loads")
	var t0 := Time.get_ticks_usec()
	for i in 100:
		mist.reading(Vector2(50.0 - float(i) * 0.02, -11.98), 7.5, 40.0)
	var read_us := float(Time.get_ticks_usec() - t0) / 100.0
	_check(read_us < 15000.0, "1000-point reading within budget (%.1f us)" % read_us)
	print("sea mist 1000-point coast: reading %.2f ms/call" % (read_us * 0.001))
	mist.free()
