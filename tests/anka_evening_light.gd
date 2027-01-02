extends SceneTree
# Unit, zero-cost-when-off, Novino-anchor-compatibility, fault-injection and two-unlike-places
# tests for evening lighting, depth air fog, moonlight, narrow-street canyon shade, lamp halos,
# near-pool culling, wet lamp pools, vehicle headlight beams, tyre spray, lawns/tufts/sward,
# rich foliage and 60 m warm-key/cool-rim crowd face lights.
#
#   python3 tests/evening_light_data.py WORK_DIR
#   godot --headless --path . --script tests/anka_evening_light.gd -- WORK_DIR

const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Still := preload("res://addons/anka_world/environment/still.gd")
const Canyon := preload("res://addons/anka_world/environment/canyon.gd")
const Skyline := preload("res://addons/anka_world/environment/skyline.gd")
const Lamps := preload("res://addons/anka_world/roadside/lamps.gd")
const Beams := preload("res://addons/anka_world/roadside/beams.gd")
const Spray := preload("res://addons/anka_world/weather/spray.gd")
const Paving := preload("res://addons/anka_world/paving/paving.gd")
const Lawn := preload("res://addons/anka_world/planting/lawn.gd")
const Tufts := preload("res://addons/anka_world/planting/tufts.gd")
const Grove := preload("res://addons/anka_world/planting/grove.gd")
const Fronts := preload("res://addons/anka_world/fronts/fronts.gd")
const FaceLight := preload("res://addons/anka_world/camera/face_light.gd")
const Novino := preload("res://tests/fixtures/novino_evening_light.gd")
const WallsFixture := preload("res://tests/fixtures/novino_walls_and_water.gd")

var failed := false


func check(cond: bool, msg: String) -> void:
	if cond:
		return
	failed = true
	push_error("FAIL: " + msg)


func _has_uniform(shader: Shader, uniform_name: String) -> bool:
	return shader != null and shader.get_shader_uniform_list().any(func(u): return u.name == uniform_name)


func _check_anchors() -> void:
	var errs := Novino.verify_anchors()
	check(errs.is_empty(), "Novino evening-light anchors broken:\n  " + "\n  ".join(errs))
	var wall_errs := WallsFixture.verify_anchors()
	check(wall_errs.is_empty(), "Novino walls-and-water anchors broken:\n  " + "\n  ".join(wall_errs))
	var patched_pool := Novino.pool_patched()
	check(patched_pool != null and not patched_pool.get_shader_uniform_list().is_empty(), "Novino patched pool.gdshader failed to compile")
	# Hand-injected anchor faults must each be caught.
	var fault_cases := [
		[Novino.FIELD_INC, "uniform sampler2D anka_field_near :", "uniform sampler2D anka_field_x :"],
		[Novino.FRONT_INC, "clamp(who, 0.01, 0.99)) / vec2(6.0, 2.0)", "clamp(who, 0.02, 0.98)) / vec2(6.0, 2.0)"],
		[Novino.CELL_SHADER, "EMISSION = lamp.rgb * lamp.a * anka_front_show;", "EMISSION = lamp.rgb * anka_front_show;"],
		[Novino.POOL_SHADER, "MODEL_MATRIX[3].xyz, eye)); }", "MODEL_MATRIX[3].xyz)); }"],
		[Novino.WARE_SHADER, "varying vec3 at;", "varying vec3 p_at;"],
		[Novino.LAID_SHADER, "AO = anka_field(at).x;", "AO = 1.0;"],
		[Novino.LAWN_INC, "	AO = sees;", "	AO = 1.0;"],
		[Novino.LEAF_SHADER, "	AO_LIGHT_AFFECT = 0.15;", "	AO_LIGHT_AFFECT = 0.2;"],
		[Novino.FAR_INC, "texture(faces, UV)", "texture(faces, spot)"],
		[Novino.FAR_INC, "right * n.x + up * n.y + out_ * (n.z", "rc_right * n.x + up * n.y + rc_ahead * (n.z"],
	]
	for row in fault_cases:
		var broken := FileAccess.get_file_as_string(row[0]).replace(row[1], row[2])
		check(not Novino.verify_anchors(row[0], broken).is_empty(), "anchor guard missed fault in %s" % row[0])


func _check_defaults_off(place_dir: String) -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(place_dir.path_join("meta.json")))
	# Default LightRig
	var rig := Rig.new()
	root.add_child(rig)
	rig.setup()
	rig.sun_direction = Rig.Atmosphere.sun_direction(float(meta.latitude), 21.5, float(meta.declination))
	rig.update_light()
	rig.update_sky()
	var plain := rig.environment.tonemap_exposure
	check(rig.lens == 1.0 and plain > 0.0, "lens must start neutral")
	for scale: float in [0.0, -2.0, 1.75, 1.0]:
		rig.lens = scale
		rig.update_light()
		check(is_equal_approx(rig.environment.tonemap_exposure, plain * maxf(scale, 0.0)), "plain exposure at lens %s" % scale)
	check(rig.now.is_empty(), "default rig.now should be empty")
	check(rig.balance == Vector3.ONE, "default rig.balance should be Vector3.ONE")
	check(rig.city_glow == Vector3.ZERO and rig.dusk_glow == Vector3.ZERO, "default city/dusk glow should be zero")
	check(not rig.moon.visible and rig.moon.light_energy == 0.0, "default rig.moon should stay hidden")
	check(not rig.environment.adjustment_enabled, "default rig adjustment should be off")
	check(rig.environment.fog_mode == Environment.FOG_MODE_EXPONENTIAL, "default rig fog_mode should stay exponential")
	rig.free()

	# Default Lamps: unmodified pool.gdshader, 0 halo draw calls
	var lamps := Lamps.new()
	root.add_child(lamps)
	var rows := []
	for l in meta.lamps:
		rows.append([Vector3(l[0], l[1], l[2]), float(l[1])])
	lamps.setup(rows)
	check(lamps._look.shader == load("res://addons/anka_world/roadside/pool.gdshader"), "default lamps should use unmodified pool.gdshader")
	check(lamps.halo_draw_calls() == 0, "default lamps should create 0 halo draw calls")
	lamps.night = 1.0
	check(lamps.halo_draw_calls() == 0, "default lamps should keep 0 halo draw calls at night")
	lamps.free()

	# Default Beams: hidden by day
	var beams := Beams.new()
	root.add_child(beams)
	beams.setup()
	beams.step(Vector3.ZERO, 0.0, [])
	check(not beams.visible and beams.active_instances() == 0, "beams should be hidden by day")
	beams.free()

	# Default Spray: hidden when dry
	var spray := Spray.new()
	root.add_child(spray)
	spray.step(0.016, Vector3.ZERO, [], 0.0, Vector3.ONE)
	check(not spray.visible and spray.active_wheels() == 0, "spray should be hidden when dry")
	spray.free()

	# Default Paving: unmodified laid.gdshader, no lawns/sward uniforms
	var paving := Paving.new()
	var p_rows := {"road": {"scan": "asphalt", "metres": 2.0, "low": [0.2, 0.2, 0.2], "high": [0.35, 0.35, 0.35], "street": true}}
	check(paving.open("res://assets/finish/common", p_rows), "default paving open failed")
	var mat := paving.material("road")
	paving.set_mends(0.78, 1.25)
	check(paving.open("res://assets/finish/common", p_rows) and paving.material("road").get_shader_parameter("mend_tones") == Vector2(0.78, 1.25), "opening scans lost previously selected tones")
	check(mat.shader == Paving.SHADER, "default paving should use unmodified laid.gdshader")
	check(not _has_uniform(mat.shader, "anka_lawns"), "default paving should not define anka_lawns")
	check(not _has_uniform(mat.shader, "anka_sward"), "default paving should not define anka_sward")

	paving.wet_film = true
	var film := paving.material("road").shader
	paving.worn_lawns = false
	check(paving.material("road").shader == film, "disabled detailed lawns compiled another film shader")

	# Places that include the shared sward directly use the original five arguments.
	var old_sward := Shader.new()
	old_sward.code = """shader_type spatial;
#include "res://addons/anka_world/paving/sward.gdshaderinc"
void fragment() { ALBEDO = anka_sward_look(vec3(1.0), UV, vec3(0.0, 1.0, 0.0), 0.01, 0.5); }"""
	check(_has_uniform(old_sward, "anka_sward"), "the original sward call no longer compiles")

	# Default Lawn: unmodified lawn.gdshader
	var lawn := Lawn.new()
	root.add_child(lawn)
	var rect: Array = meta.town_rect
	lawn.setup(Paving.map(place_dir.path_join("lawn_blades.bin")), Vector4(rect[0], rect[1], rect[2], rect[3]))
	check(lawn.material.shader == load("res://addons/anka_world/planting/lawn.gdshader"), "default lawn should use unmodified lawn.gdshader")
	check(not _has_uniform(lawn.material.shader, "lamplit"), "default lawn should not define lamplit")
	# Tens of thousands of cards, and the sums of their shader are done for every corner.
	var card := Lawn._card()
	check(card.surface_get_array_len(0) == 4 and card.surface_get_array_index_len(0) == 6, "a card of turf has more corners than it needs: %d" % card.surface_get_array_len(0))
	var faces := card.get_faces()
	var corners := PackedVector3Array([Vector3(-0.5, 1, 0), Vector3(0.5, 1, 0), Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0)])
	check(faces == PackedVector3Array([corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]]), "turf changed winding or diagonal")
	lawn.free()

	# Default FaceLight: off, close range, rim hidden
	var fl := FaceLight.new()
	root.add_child(fl)
	check(not fl.enabled and not fl.wide and not fl.rim_enabled, "default face_light flags should be false")
	check(is_equal_approx(fl.throw_range, 3.2), "default face_light throw_range should remain 3.2 m")
	check(not fl.lamp.visible and not fl.rim.visible, "default face_light lamps should be hidden")
	fl.free()

	# Default Fronts: living_guests & calm_strips off, unmodified stock shaders
	var fronts := Fronts.new()
	root.add_child(fronts)
	check(not fronts.living_guests and not fronts.calm_strips, "default fronts living_guests/calm_strips should be false")
	var stock_cell: Shader = load("res://addons/anka_world/fronts/cell.gdshader")
	check(not _has_uniform(stock_cell, "anka_front_guest_heads") and not _has_uniform(stock_cell, "anka_front_strip_near"), "stock cell.gdshader should not expose living_guests/calm_strips uniforms")
	fronts.free()


func _check_place(place_dir: String, label: String) -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(place_dir.path_join("meta.json")))
	var rect: Array = meta.town_rect
	var town_v := Vector4(rect[0], rect[1], rect[2], rect[3])
	var lat := float(meta.latitude)
	var decl := float(meta.declination)

	# 1. LightRig: grading, depth air fog, city/dusk sky glow, moonlight, opens, closed_white
	var rig := Rig.new()
	root.add_child(rig)
	rig.setup({
		"night_meter": 2e-7,
		"adaptation": 0.45,
		"gain_range": Vector2(0.85, 9000.0),
		"grade": meta.grade,
		"air_fog": meta.air_fog,
		"moon_energy": float(meta.moon_energy),
		"city_way": Vector2(meta.city_way[0], meta.city_way[1]),
	})
	check(rig.environment.fog_enabled and rig.environment.fog_mode == Environment.FOG_MODE_DEPTH, "%s: air_fog depth mode not enabled" % label)
	check(is_equal_approx(rig.environment.fog_depth_begin, float(meta.air_fog.begin)), "%s: air_fog begin mismatch" % label)
	check(rig.environment.adjustment_enabled and rig.environment.adjustment_color_correction != null, "%s: grade colour LUT missing" % label)

	# Day check: sun visible, moon off, dusk/city glow zero, white balance active
	rig.sun_direction = Rig.Atmosphere.sun_direction(lat, 13.5, decl)
	rig.cover = 0.0
	rig.update_light()
	rig.update_sky()
	check(rig.sun.visible and not rig.moon.visible, "%s: day should show sun and hide moon" % label)
	check(rig.city_glow.length() < 1e-4 and rig.dusk_glow.length() < 1e-4, "%s: day should have zero city/dusk glow" % label)
	check(absf(Rig.Atmosphere.luminance(rig.balance) - 1.0) < 0.02, "%s: white balance luminance should stay ~1" % label)
	var clear_white := rig.environment.tonemap_agx_white
	rig.closed_white = 4.5
	rig.cover = 1.0
	rig.update_light()
	check(rig.environment.tonemap_agx_white < clear_white, "%s: closed_white should lower AgX white under overcast day" % label)
	rig.closed_white = 0.0
	rig.cover = 0.0

	# Dusk check (-8 deg sun elevation): blue-hour dusk glow active
	rig.sun_direction = Vector3(0.0, sin(deg_to_rad(-8.0)), -cos(deg_to_rad(-8.0))).normalized()
	rig.update_light()
	rig.update_sky()
	check(rig.dusk_glow.z > 0.05, "%s: dusk should produce blue-hour glow (got %s)" % [label, rig.dusk_glow])

	# Night check (-25 deg sun): moon visible, sun hidden, city glow active, opens scales exposure
	rig.sun_direction = Vector3(0.0, sin(deg_to_rad(-25.0)), -cos(deg_to_rad(-25.0))).normalized()
	rig.opens = 1.0
	rig.update_light()
	rig.update_sky()
	var exp_lit := rig.environment.tonemap_exposure
	check(not rig.sun.visible and rig.moon.visible and rig.moon.light_energy > 0.05, "%s: night should light moon without sun" % label)
	check(rig.city_glow.length() > 0.01, "%s: night should produce city dome glow" % label)
	check(rig.sky_material.get_shader_parameter("anka_city_glow") == rig.city_glow, "%s: sky_material missing anka_city_glow" % label)
	rig.opens = 1.6
	rig.update_light()
	check(rig.environment.tonemap_exposure > exp_lit * 1.4, "%s: rig.opens should brighten night exposure" % label)
	rig.opens = 1.0
	rig.lens = 2.0
	rig.update_light()
	check(is_equal_approx(rig.environment.tonemap_exposure, exp_lit * 2.0), "%s: a scene that opens the camera should double the exposure" % label)
	rig.lens = 1.0
	rig.update_light()
	check(is_equal_approx(rig.environment.tonemap_exposure, exp_lit), "%s: and give it back" % label)
	_check_last_red(meta, label)

	# 2. Canyon shade & bounce light
	var still := Still.new()
	check(still.open(place_dir.path_join("sky.bin"), meta.still), "%s: still.open failed" % label)
	var canyon := Canyon.new()
	root.add_child(canyon)
	check(canyon.setup(still), "%s: canyon.setup failed" % label)

	# 3. Paving with detailed_lawns + detailed_roads + wet_film + canyon bind
	var paving := Paving.new()
	paving.wet_film = true
	paving.detailed_lawns = true
	paving.detailed_roads = true
	var p_rows := {
		"road": {"scan": "asphalt", "metres": 2.4, "low": [0.16, 0.16, 0.17], "high": [0.34, 0.34, 0.35], "street": true, "grain": 0.8},
		"pavement": {"scan": "paver", "metres": 2.0, "low": [0.42, 0.40, 0.37], "high": [0.64, 0.61, 0.57], "joint": [0.4, 0.4, 0.01, 0.5]},
		"grass": {"scan": "lawn", "metres": 1.6, "low": meta.grass_low, "high": meta.grass_high, "drift": {"tint": [1.35, 1.05, 0.92], "metres": 9.0}},
	}
	check(paving.open("res://assets/finish/common", p_rows, {
		"land": Paving.map(place_dir.path_join("land.bin"), true),
		"near_": Paving.map(place_dir.path_join("near.bin")),
		"town": town_v,
		"town_near": town_v,
		"pools": true,
	}), "%s: paving open failed" % label)
	paving.split("pavement", "grass", "pavement", 2.0, 2.0)
	var p_mat := paving.material("")
	check(_has_uniform(p_mat.shader, "anka_lawns") and _has_uniform(p_mat.shader, "anka_sward") and _has_uniform(p_mat.shader, "anka_lamplit"), "%s: detailed_lawns uniforms missing" % label)
	check(_has_uniform(p_mat.shader, "anka_canyon_shade") and _has_uniform(p_mat.shader, "anka_canyon_thrown"), "%s: canyon uniforms missing on paving" % label)
	# Implicit mip and derivative instructions have undefined results in a non-uniform branch.
	var lawn_path := p_mat.shader.code.get_slice("if (!upright && drift[r].w > 0.0) {", 1).get_slice("#ifdef ANKA_PAVING_ROADS", 0)
	check(not lawn_path.is_empty() and not lawn_path.contains("dFdx(") and not lawn_path.contains("dFdy(") and not lawn_path.contains("texture("), "divergent lawn sampling depends on neighbouring fragments")
	var sward := FileAccess.get_file_as_string("res://addons/anka_world/paving/sward.gdshaderinc")
	check(not sward.contains("texture("), "sward samples implicit mip levels inside the lawn branch")
	var lawns_img := Image.new()
	check(lawns_img.load_webp_from_buffer(FileAccess.get_file_as_bytes(place_dir.path_join("lawns.bin"))) == OK, "%s: lawns.bin load failed" % label)
	var lawns_r: Image = lawns_img.duplicate()
	lawns_r.convert(Image.FORMAT_R8)
	paving.set_lawns(ImageTexture.create_from_image(lawns_r))
	var sward_sheet := Image.new()
	check(sward_sheet.load_webp_from_buffer(FileAccess.get_file_as_bytes(place_dir.path_join("sward.bin"))) == OK, "%s: sward.bin load failed" % label)
	var sward_tex := Paving.pack_sward_sheet(sward_sheet)
	check(sward_tex != null and sward_tex.get_format() == Image.FORMAT_RG8, "%s: pack_sward_sheet should produce FORMAT_RG8" % label)
	paving.set_sward(sward_tex, 1.0)
	paving.set_lamplit(0.9)
	still.bind(p_mat)
	canyon.bind(paving.materials())
	check(_has_uniform(p_mat.shader, "mend_tones"), "%s: nothing sets how dark a filled hole is" % label)
	paving.set_mends(-1.0, 1.5)
	check(p_mat.get_shader_parameter("mend_tones") == Vector2(0, 1.5), "negative mend or clipped highlight")
	paving.set_mends(1.2, 0.5)
	check(paving.together({"road": ["road"]}).material.get_shader_parameter("mend_tones") == Vector2(0.5, 1.2), "mend endpoints out of order")
	paving.set_mends(0.9, 1.05)
	check(p_mat.get_shader_parameter("mend_tones") == Vector2(0.9, 1.05) and paving.material("road").get_shader_parameter("mend_tones") == Vector2(0.9, 1.05), "%s: filled holes should be as dark as told, in later materials too" % label)
	paving.worn_lawns = false
	var even := paving.material("").shader
	check(even != p_mat.shader and even.code.contains("#define ANKA_PAVING_LAWNS_EVEN") and _has_uniform(even, "anka_sward"), "%s: lawns without worn places should be a shader of their own, with blades" % label)
	check(not p_mat.shader.code.contains("#define ANKA_PAVING_LAWNS_EVEN"), "%s: a lawn should have its worn places unless told otherwise" % label)
	paving.worn_lawns = true

	# Test canyon daylight vs night vs on=false
	rig.sun_direction = Rig.Atmosphere.sun_direction(lat, 14.0, decl)
	rig.update_light()
	canyon.light(rig)
	check(canyon.shade.x > 0.9 and canyon.thrown.length() > 0.05, "%s: canyon should activate by day" % label)
	check(p_mat.get_shader_parameter("anka_canyon_shade") == canyon.shade, "%s: canyon shade not bound to paving" % label)
	canyon.update_light(1.0, Vector3.RIGHT, Vector3.ONE * 0.0001)
	canyon.update_light(1.0, Vector3.RIGHT, Vector3.ZERO)
	check(canyon.thrown == Vector3.ZERO, "tiny residual bounce when the light switches off")
	canyon.light(rig)
	var later := paving.material("road")
	canyon.bind_material(later)
	check(later.get_shader_parameter("anka_canyon_thrown") == canyon.thrown, "late material missed the current bounce")
	var energy := rig.sun.light_energy
	rig.sun.light_energy = 0.0
	canyon.light(rig)
	check(later.get_shader_parameter("anka_canyon_thrown") == Vector3.ZERO, "fixed sun direction masked a changed energy")
	rig.sun.light_energy = energy
	canyon.paint *= 0.5
	canyon.throws = 0.31
	canyon.light(rig)
	check(is_equal_approx(later.get_shader_parameter("anka_canyon_shade").y, 0.31) and canyon.thrown.is_equal_approx(rig.sun_light() * canyon.paint * canyon.shade.x), "fixed sun direction masked settings")
	later.set_shader_parameter("anka_canyon_shade", Vector4.ZERO)
	canyon.bind_material(later)
	check(later.get_shader_parameter("anka_canyon_shade") == canyon.shade, "rebinding did not restore shade")
	var told := canyon.told
	for i in 5: canyon.light(rig)
	check(canyon.told == told, "%s: a canyon whose light stands still should tell nobody" % label)
	rig.environment.ambient_light_energy += 0.5
	canyon.light(rig)
	check(canyon.told == told, "ambient light should not alter direct sun bounce")
	rig.sun.light_color = Color.RED
	canyon.light(rig)
	check(canyon.told == told + 1 and canyon.thrown.x > 0 and canyon.thrown.y == 0, "fixed sun direction masked a colour change")
	told = canyon.told
	rig.sun_direction = Rig.Atmosphere.sun_direction(lat, 14.3, decl)
	rig.update_light()
	canyon.light(rig)
	check(canyon.told == told + 1 and p_mat.get_shader_parameter("anka_canyon_shade") == Vector4(canyon.shade.x, canyon.throws, rig.sun_direction.x, rig.sun_direction.z), "%s: a sun that has moved should reach the paving" % label)
	canyon.on = false
	canyon.light(rig)
	told = canyon.told
	canyon.update_light(1.0, Vector3.RIGHT, Vector3.ONE)
	check(canyon.told == told, "disabled canyon kept updating materials")
	check(canyon.shade.x == 0.0 and canyon.thrown == Vector3.ZERO, "%s: canyon.on=false should zero shade and bounce" % label)
	canyon.on = true
	rig.sun_direction = Vector3(0.0, sin(deg_to_rad(-25.0)), -cos(deg_to_rad(-25.0))).normalized()
	rig.update_light()
	canyon.light(rig)
	check(canyon.shade.x == 0.0, "%s: canyon should turn off at night" % label)

	# 4. Lamps: single head list, cull_pools, halos, wet damping, nearby_light / exposure_open
	var lamps := Lamps.new()
	root.add_child(lamps)
	var l_rows := []
	for l in meta.lamps:
		l_rows.append([Vector3(l[0], l[1], l[2]), float(l[1])])
	lamps.setup(l_rows, {
		"tone": meta.lamp_tone,
		"cull_pools": true,
		"halo": 0.14,
		"wet_pool": 0.12,
		"wet_specular": 0.3,
		"dark_stop": 1.65,
	})
	check(lamps.heads().size() == meta.lamps.size(), "%s: lamps.heads() count mismatch" % label)
	check(lamps._look.shader.code.contains("#define ANKA_POOL_CULL"), "%s: cull_pools define missing" % label)
	lamps.night = 0.0
	check(lamps.halo_draw_calls() == 0, "%s: halos should have 0 draws by day" % label)
	lamps.night = 1.0
	check(lamps.halo_draw_calls() >= 1 and lamps.halo_draw_calls() <= 4, "%s: halos should batch into few draws (got %d)" % [label, lamps.halo_draw_calls()])
	var pool_dry := float(lamps._look.get_shader_parameter("night"))
	lamps.wet = 0.9
	var pool_wet := float(lamps._look.get_shader_parameter("night"))
	check(pool_wet < pool_dry * 0.35, "%s: wet_pool should dim far lamp pools in rain (dry=%.3f wet=%.3f)" % [label, pool_dry, pool_wet])
	check(lamps._lights[0].light_specular < 0.36, "%s: wet_specular should soften lamp specular" % label)
	var lit_eye := Vector3(0.0, 1.7, 0.0)
	var dark_eye := Vector3(220.0, 1.7, 220.0)
	check(lamps.unlit_share(lit_eye) < lamps.unlit_share(dark_eye), "%s: unlit_share should be lower on lit street" % label)
	var open_lit := lamps.exposure_open(lit_eye, -1.0, true)
	var open_dark := lamps.exposure_open(dark_eye, -1.0, true)
	check(open_dark > open_lit + 0.3, "%s: exposure_open should widen in dark area (lit=%.2f dark=%.2f)" % [label, open_lit, open_dark])

	# 5. Beams & Spray + Skyline occluder sharing lamps.heads()
	var skyline := Skyline.new()
	skyline.open(place_dir.path_join("buildings.json"))
	skyline.hang(lamps.heads(), place_dir.path_join("lies.bin"), rect)
	skyline.step(lit_eye, true)

	var spray := Spray.new()
	root.add_child(spray)
	lamps.reach([spray.look])
	var beams := Beams.new()
	root.add_child(beams)
	beams.setup(paving, spray)

	var vehs := []
	for v in meta.vehicles:
		var xf := Transform3D(Basis(Vector3.UP, float(v.yaw)), Vector3(v.at[0], v.at[1], v.at[2]))
		vehs.append({"pose": xf, "kind": v.kind, "brake": bool(v.brake), "id": int(v.id), "v": float(v.v)})

	# Night + wet: beams draw in 1 MultiMesh, spray draws wheels, car lamps reach paving & spray
	beams.step(lit_eye, 1.0, vehs, 0.85, 0.6, skyline)
	check(beams.visible and beams.active_instances() > 0, "%s: beams should draw active instances at night" % label)
	check(beams.seen_count > 0, "%s: beams should forward visible car lamps on wet road" % label)
	check(int(p_mat.get_shader_parameter("anka_car_count")) == beams.seen_count, "%s: paving did not receive car_lamps count" % label)
	check(int(spray.look.get_shader_parameter("anka_spray_cars")) == beams.seen_count, "%s: spray did not receive car_lamps count" % label)

	spray.step(0.05, lit_eye, beams.near, 0.85, Vector3(0.05, 0.05, 0.05))
	check(spray.visible and spray.active_wheels() >= 4, "%s: spray should draw moving wheels on wet road (got %d)" % [label, spray.active_wheels()])
	# Dry or slow -> 0 spray wheels
	spray.step(0.05, lit_eye, beams.near, 0.0, Vector3.ONE)
	check(not spray.visible and spray.active_wheels() == 0, "%s: dry road should hide spray" % label)
	var slow_vehs := [{"pose": Transform3D(Basis.IDENTITY, Vector3(0, 0, 2)), "kind": {"length": 4.4, "width": 1.8}, "v": 1.0}]
	spray.step(0.05, lit_eye, slow_vehs, 0.9, Vector3.ONE)
	check(not spray.visible and spray.active_wheels() == 0, "%s: slow vehicle should produce 0 spray" % label)

	# Day -> beams hidden
	beams.step(lit_eye, 0.0, vehs, 0.85, 0.6, skyline)
	check(not beams.visible and beams.active_instances() == 0, "%s: day should hide beams" % label)
	skyline.close()

	# 6. Lawn (lush) + Tufts (distance rings & street tile culling) + clear_mask
	var blades_img := Image.new()
	check(blades_img.load_webp_from_buffer(FileAccess.get_file_as_bytes(place_dir.path_join("lawn_blades.bin"))) == OK, "%s: lawn_blades.bin load failed" % label)
	Lawn.clear_mask(blades_img, lawns_img)
	# Pixel on the road (z=0 -> row 64) should be cleared to 0 after clear_mask
	check(blades_img.get_pixel(64, 64).r == 0.0, "%s: Lawn.clear_mask failed to clear paved pixel" % label)
	var lawn := Lawn.new()
	root.add_child(lawn)
	lawn.setup(ImageTexture.create_from_image(blades_img), town_v, {
		"low": Color(meta.grass_low[0], meta.grass_low[1], meta.grass_low[2]),
		"high": Color(meta.grass_high[0], meta.grass_high[1], meta.grass_high[2]),
		"lush": true,
	})
	check(_has_uniform(lawn.material.shader, "lamplit"), "%s: lush lawn missing lamplit uniform" % label)
	lawn.set_lamplit(0.9)
	check(is_equal_approx(float(lawn.material.get_shader_parameter("lamplit")), 0.9), "%s: lawn.set_lamplit failed" % label)

	var tufts := Tufts.new()
	root.add_child(tufts)
	check(tufts.setup(lawn.material), "%s: tufts.setup failed" % label)
	tufts.set_lamplit(0.9)
	tufts.set_temporal(0.618, 0.5)
	tufts.update(Vector3(0.0, 1.7, 14.0))
	var over_lawn := tufts.visible_tiles()
	check(over_lawn > 0, "%s: tufts should show tiles over lawn" % label)
	tufts.update(Vector3(0.0, 1.7, -50.0))
	# Force all rings to refresh after big move
	tufts.update(Vector3(0.0, 1.7, -50.0))
	tufts.update(Vector3(0.0, 1.7, -50.0))
	var far_from_lawn := tufts.visible_tiles()
	check(far_from_lawn < over_lawn, "%s: tufts should cull street tiles without lawn (%d vs %d)" % [label, far_from_lawn, over_lawn])
	tufts.update(Vector3(0.0, 20.0, 14.0))
	check(not tufts.visible, "%s: tufts should hide above max_eye_height" % label)
	var tiles := tufts.get_child_count()
	check(tufts.setup(lawn.material) and tufts.get_child_count() == tiles and tufts.looks.size() == 3,
		"%s: reopening a lawn must replace the old rings" % label)

	# 7. Grove rich_foliage + foliage_bunches + round_crowns + temporal_dither shader compilation
	var grove := Grove.new()
	root.add_child(grove)
	grove.profile = Grove.DEFAULTS.merged({"rich_foliage": true, "foliage_bunches": true, "round_crowns": true, "temporal_dither": true}, true)
	for sh_file in ["leaf.gdshader", "far_air.gdshader", "far_fogged.gdshader", "stem.gdshader"]:
		var s := grove._shader(sh_file)
		check(s != null and not s.get_shader_uniform_list().is_empty(), "%s: grove %s failed to compile with rich_foliage + round_crowns" % [label, sh_file])
	# Also verify round_crowns compiles on its own (without foliage_bunches or temporal_dither)
	grove.profile = Grove.DEFAULTS.merged({"round_crowns": true}, true)
	var rc_only := grove._shader("far_fogged.gdshader")
	check(rc_only != null and not rc_only.get_shader_uniform_list().is_empty() and rc_only.code.contains("#define ANKA_ROUND_CROWNS"), "%s: round_crowns standalone compile failed" % label)
	check(Grove.calm_for_speed(0.0) == 1.0 and Grove.calm_for_speed(12.0) < 0.2, "%s: Grove.calm_for_speed out of range" % label)
	grove.free()

	# 7b. Fronts living_guests (data-driven head table) + calm_strips + light_strip.gdshader
	var fronts := Fronts.new()
	root.add_child(fronts)
	fronts.living_guests = true
	fronts.calm_strips = true
	fronts.strip_near = 1.75
	fronts._solid.shader = fronts._worded("cell")
	fronts._shell.shader = fronts._worded("shell")
	fronts._roomy = PackedStringArray(["cafe", "salon"])
	check(_has_uniform(fronts._solid.shader, "anka_front_strip_near"), "%s: calm_strips uniform missing on cell" % label)
	check(_has_uniform(fronts._shell.shader, "anka_front_strip_near"), "%s: calm_strips uniform missing on shell" % label)
	if OS.get_name() != "Web" and RenderingServer.get_current_rendering_method() != "gl_compatibility":
		check(_has_uniform(fronts._solid.shader, "anka_front_guest_heads") and _has_uniform(fronts._solid.shader, "anka_front_guest_head_rows"), "%s: living_guests uniforms missing on cell" % label)
	fronts.tell("anka_front_strip_near", fronts.strip_near)
	check(is_equal_approx(float(fronts._solid.get_shader_parameter("anka_front_strip_near")), 1.75), "%s: strip_near not bound" % label)
	# Keyed trade format (two sets -> 4 rows for 2 room kinds)
	fronts._load_guest_heads({
		"cafe": {"near": [[0.2, 0.45, 1.0]], "mid": [[0.5, 0.4, 0.0]], "near_2": [[0.3, 0.44, 1.0]], "mid_2": [[0.7, 0.38, 1.0]]},
		"salon": {"near": [[0.25, 0.48, 1.0]], "mid": [], "near_2": [[0.6, 0.42, 0.0]], "mid_2": [[0.8, 0.35, 1.0]]},
		"counter": [0.51, 0.49, 1.0],
	}, 2)
	check(int(fronts._solid.get_shader_parameter("anka_front_guest_head_rows")) == 8, "%s: keyed heads should produce 8 rows for 2 kinds x 2 sets" % label)
	var loaded_heads: PackedVector3Array = fronts._solid.get_shader_parameter("anka_front_guest_heads")
	check(loaded_heads.size() == 64 and is_equal_approx(loaded_heads[0].x, 0.2) and loaded_heads[1].z < 0.0, "%s: guest_heads table values mismatch" % label)
	check(is_equal_approx(Vector3(fronts._solid.get_shader_parameter("anka_front_counter_head")).x, 0.51), "%s: counter_head mismatch" % label)
	# Flat array format & {rows, counter} dictionary format
	fronts._load_guest_heads([[[0.15, 0.42, 0.0], [0.65, 0.47, 1.0]]], 1)
	check(int(fronts._solid.get_shader_parameter("anka_front_guest_head_rows")) == 1, "%s: flat array heads row count mismatch" % label)
	fronts._load_guest_heads({"rows": [[[0.33, 0.46, 1.0]], [[0.72, 0.39, 0.0]]], "counter": [0.0, 0.0, -1.0]}, 1)
	check(int(fronts._solid.get_shader_parameter("anka_front_guest_head_rows")) == 2 and Vector3(fronts._solid.get_shader_parameter("anka_front_counter_head")).z < 0.0, "%s: {rows, counter} format mismatch" % label)
	# Standalone exterior light_strip.gdshader
	var strip_shader: Shader = load("res://addons/anka_world/fronts/light_strip.gdshader")
	check(strip_shader != null and _has_uniform(strip_shader, "near_cap") and _has_uniform(strip_shader, "segment_length") and _has_uniform(strip_shader, "strength_span"), "%s: light_strip.gdshader uniforms missing" % label)
	fronts.free()

	# 8. FaceLight wide 60 m warm-key + cool-rim crowd mode (Row 18a)
	var crowd_root := Node3D.new()
	root.add_child(crowd_root)
	var crowd_mesh := MeshInstance3D.new()
	crowd_root.add_child(crowd_mesh)
	var skel := Skeleton3D.new()
	root.add_child(skel)
	var person_mesh := MeshInstance3D.new()
	skel.add_child(person_mesh)
	var wall_mesh := MeshInstance3D.new()
	root.add_child(wall_mesh)

	var fl := FaceLight.new()
	root.add_child(fl)
	fl.use_street([crowd_root], true)
	for i in 12:
		var group := Node3D.new()
		root.add_child(group)
		fl.add_crowd(group)
		group.free()
	fl.add_crowd(crowd_root)
	check(fl._crowds.size() == 1, "%s: freed crowd roots must not accumulate in the mesh watcher" % label)
	root.remove_child(fl)
	root.add_child(fl)
	fl.enabled = true
	# Spawn a late crowd member after start_watching() to verify node_added auto-marking
	var late_mesh := MeshInstance3D.new()
	crowd_root.add_child(late_mesh)
	check((person_mesh.layers & fl.layer) != 0, "%s: FaceLight should auto-mark Skeleton3D descendant" % label)
	check((crowd_mesh.layers & fl.layer) != 0 and (late_mesh.layers & fl.layer) != 0, "%s: FaceLight should mark existing and newly added crowd meshes" % label)
	check((wall_mesh.layers & fl.layer) == 0, "%s: FaceLight must never mark walls" % label)
	check(is_equal_approx(fl.lamp.omni_range, 60.0) and is_equal_approx(fl.rim.omni_range, 60.0), "%s: street FaceLight should reach 60 m" % label)
	check(fl.lamp.light_color.r > fl.lamp.light_color.b and fl.rim.light_color.b > fl.rim.light_color.r, "%s: FaceLight should have warm key and cool rim" % label)

	var cam_xf := Transform3D(Basis.IDENTITY, lit_eye)
	fl.update_street(cam_xf, 1.0, lamps.unlit_share(lit_eye), 0.0, true)
	var e_lit := fl.lamp.light_energy
	check(fl.lamp.visible and fl.rim.visible, "%s: street FaceLight key and rim should be visible at night" % label)
	check(is_equal_approx(fl.rim.light_energy, e_lit * fl.rim_ratio), "%s: rim energy should track key * rim_ratio" % label)
	fl.update_street(Transform3D(Basis.IDENTITY, dark_eye), 1.0, lamps.unlit_share(dark_eye), 0.0, true)
	var e_dark := fl.lamp.light_energy
	check(e_dark > e_lit + 0.05, "%s: FaceLight should brighten away from street lamps (lit=%.3f dark=%.3f)" % [label, e_lit, e_dark])
	# Scene lighting its own faces switches it off
	fl.update_street(cam_xf, 1.0, 1.0, 0.0, false)
	check(not fl.lamp.visible and not fl.rim.visible and fl.lamp.light_energy == 0.0, "%s: active=false must switch off key and rim" % label)
	# Daytime switches it off
	fl.update_street(cam_xf, 0.0, 1.0, 0.0, true)
	check(not fl.lamp.visible and not fl.rim.visible, "%s: daytime must switch off key and rim" % label)

	var spare := spray.look.duplicate() as ShaderMaterial
	var unloaded: WeakRef = weakref(spare)
	lamps.reach([spare, spray.look])
	spare = null
	check(unloaded.get_ref() == null, "%s: lamp updates kept an unloaded material alive" % label)
	lamps.setup([], {"lights": 1})
	lamps.night = 1.0
	check(lamps.get_child_count() == 1 and not lamps._lights[0].visible and lamps._map == null,
		"%s: place without lamps inherited old lights, pools or halos" % label)
	check(spray.look.get_shader_parameter("anka_lamp_tone") == Vector3.ZERO,
		"%s: previous place still receives lamplight" % label)

	fl.free()
	wall_mesh.free()
	skel.free()
	crowd_root.free()
	tufts.free()
	lawn.free()
	beams.free()
	spray.free()
	lamps.free()
	canyon.free()
	rig.free()


# A red in the west that one row alone has: under an open sky it is there, clouds hide it, and lamps below them still light them up.
func _check_last_red(meta: Dictionary, label: String) -> void:
	var rows: Array = (meta.grade as Array).duplicate(true)
	var at := 1
	while float(rows[at].sun) < -6.0 and at < rows.size() - 2: at += 1
	rows[at].behind = [0.2, 0.05, 0.02]
	var red := Rig.new()
	root.add_child(red)
	red.setup({"grade": rows})
	var high := deg_to_rad(float(rows[at].sun))
	red.sun_direction = Vector3(0.0, sin(high), -cos(high))
	var city := Vector3(rows[at].city[0], rows[at].city[1], rows[at].city[2])
	red.cover = 0.0
	red.update_light()
	check(red.city_glow.is_equal_approx(city + Vector3(0.2, 0.05, 0.02)), "%s: no red in the west under an open sky (%s)" % [label, red.city_glow])
	red.cover = 1.0
	red.update_light()
	check(red.city_glow.is_equal_approx(city * 1.7), "%s: clouds should hide the red and keep the lamps (%s)" % [label, red.city_glow])
	red.cover = 0.0
	for step: int in [-1, 1]:
		high = deg_to_rad(lerpf(float(rows[at].sun), float(rows[at + step].sun), 0.5))
		red.sun_direction = Vector3(0.0, sin(high), -cos(high))
		red.update_light()
		var beside := Vector3(rows[at + step].city[0], rows[at + step].city[1], rows[at + step].city[2])
		check((red.city_glow - (city + beside) * 0.5 - Vector3(0.1, 0.025, 0.01)).length() < 1e-4, "%s: between two rows half of the red should be left (%s)" % [label, red.city_glow])
	red.profile.grade = [{"sun": -10.0, "tint": Vector3.ONE, "high": [1, 1, 1], "behind": Vector3(-1, 0, 2)}, {"sun": 0.0}]
	red.sun_direction = Vector3.FORWARD
	red.update_light()
	check(red.balance == Vector3.ONE and red.now.high == Vector3.ONE, "missing tint/high must leave the picture neutral")
	red.profile.grade = [{"sun": 0.0, "behind": [-1, 0, 2]}]
	red.cover = 0.5
	red.update_light()
	check(red.city_glow.is_equal_approx(Vector3(0, 0, 2) * 0.25 * 1.35), "partial cover or negative glow in a single row")
	red.cover = 1.5
	red.update_light()
	check(red.city_glow == Vector3.ZERO, "excess cloud cover brought back the sunset")
	red.cover = -1.0
	red.profile.grade = [{"sun": -10.0, "behind": Vector3(2, 1, 0)}, {"sun": 10.0, "behind": [0, 1, 2]}]
	red.update_light()
	check(red.city_glow.is_equal_approx(Vector3.ONE), "mixed array and vector colours or negative cover")
	red.profile.exposure = Vector2(1.0, 1.0)
	red.profile.grade = [{"sun": -10.0, "exposure": 3.0, "cloud": 0.83, "haze": 2.4}, {"sun": 0.0}, {"sun": 10.0}]
	red.sun_direction = Vector3(0.0, -0.5, -sqrt(0.75))
	red.update_light()
	red.sun_direction = Vector3(0.0, 0.5, -sqrt(0.75))
	red.update_light()
	check(is_equal_approx(red.environment.tonemap_exposure, 1.0), "a previous grade overwrote the base exposure")
	check(red.profile.cloud_amount == Rig.DEFAULTS.cloud_amount and red.profile.distance == Rig.DEFAULTS.distance, "a previous grade overwrote the weather")
	red.profile.grade = [{"behind": [1.0, 0.0, 0.0]}]
	red.update_light()
	check(red.city_glow == Vector3.RIGHT, "a constant grade should need no sun position")
	red.queue_free()


func _check_no_place_names() -> void:
	var forbidden := ["hanoi", "ocean park", "novino", "sapphire", "vinhomes", "vinuni", "vietnam", "pho ", "bun cha"]
	var folders := [
		"res://addons/anka_world/lighting/",
		"res://addons/anka_world/environment/",
		"res://addons/anka_world/roadside/",
		"res://addons/anka_world/weather/",
		"res://addons/anka_world/planting/",
		"res://addons/anka_world/paving/",
		"res://addons/anka_world/finish/",
		"res://addons/anka_world/shore/",
		"res://addons/anka_world/camera/",
		"res://addons/anka_world/fronts/",
		"res://addons/anka_world/vegetation/",
	]
	for folder in folders:
		for file in DirAccess.get_files_at(folder):
			if not file.get_extension() in ["gd", "gdshader", "gdshaderinc"]:
				continue
			var text := FileAccess.get_file_as_string(folder + file).to_lower()
			for word in forbidden:
				if word == "vietnam" and file in ["boards.gd", "grounds.gd"]:
					continue
				check(not text.contains(word), "%s%s contains forbidden place/game word '%s'" % [folder, file, word])


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var work: String = args[0] if args.size() > 0 else ""
	var there := not work.is_empty() and FileAccess.file_exists(work.path_join("place_a/meta.json")) and FileAccess.file_exists(work.path_join("place_b/meta.json"))
	check(there, "Pass WORK_DIR generated by tests/evening_light_data.py")
	if there:
		_check_anchors()
		_check_defaults_off(work.path_join("place_a"))
		_check_place(work.path_join("place_a"), "place_a")
		_check_place(work.path_join("place_b"), "place_b")
		_check_no_place_names()
	if not failed:
		print("ANKA EVENING LIGHT OK")
	quit(1 if failed else 0)
