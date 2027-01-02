extends SceneTree
## Renders two unlike invented places (delta_plain and dry_upland) from ground, roof and air
## across day, dusk, night, dry and wet in Forward+ or Compatibility, with a live loaded
## town-edge ground strip (paving/laid.gdshader) meeting FarCountry to verify zero seams,
## zero depth flicker, data-driven village silhouettes, dykes/canals, and fault injection.
##
## Usage:
##   python3 tests/far_country_data.py WORK_DIR
##   GODOT=... python3 tools/play/draw.py --draw-screen 960x540 --path . --resolution 960x540 \
##       --quit-after 300 --script tests/anka_far_country_suite.gd -- MODE PLACE_DIR OUT_DIR [FAULT]
##
## MODE:
##   on    - all new FarCountry settings enabled
##   off   - legacy baseline FarCountry (for cost comparison)
##   fault - on mode with one named fault injected (4th arg)

const FarCountry := preload("res://addons/anka_world/landscape/far_country.gd")
const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Still := preload("res://addons/anka_world/environment/still.gd")
const Canyon := preload("res://addons/anka_world/environment/canyon.gd")
const Paving := preload("res://addons/anka_world/paving/paving.gd")
const Simple := preload("res://addons/anka_world/display/simple.gd")

const DELTA_VIEWS := {
	"delta_ground_day": {"eye": Vector3(0.0, 2.2, -310.0), "look": Vector3(-80.0, 5.0, -1850.0), "sun_deg": 32.0, "az_deg": 132.0, "wet": 0.0},
	"delta_roof_dusk": {"eye": Vector3(80.0, 28.0, -240.0), "look": Vector3(-220.0, 6.0, -1950.0), "sun_deg": -5.5, "az_deg": 350.0, "wet": 0.0},
	"delta_roof_night_wet": {"eye": Vector3(80.0, 28.0, -240.0), "look": Vector3(-220.0, 6.0, -1950.0), "sun_deg": -22.0, "az_deg": 350.0, "wet": 0.85},
	"delta_air_day_dry": {"eye": Vector3(-160.0, 145.0, -140.0), "look": Vector3(-180.0, 0.0, -2050.0), "sun_deg": 34.0, "az_deg": 132.0, "wet": 0.0},
	"delta_air_day_wet": {"eye": Vector3(-160.0, 145.0, -140.0), "look": Vector3(-180.0, 0.0, -2050.0), "sun_deg": 28.0, "az_deg": 132.0, "wet": 0.88, "cover": 0.65},
	"delta_air_dusk": {"eye": Vector3(140.0, 130.0, -160.0), "look": Vector3(-240.0, 0.0, -2100.0), "sun_deg": -5.2, "az_deg": 348.0, "wet": 0.45},
}

const UPLAND_VIEWS := {
	"upland_ground_day": {"eye": Vector3(0.0, 2.2, -210.0), "look": Vector3(240.0, 12.0, -1180.0), "sun_deg": 30.0, "az_deg": 145.0, "wet": 0.0},
	"upland_roof_dusk": {"eye": Vector3(-60.0, 18.0, -180.0), "look": Vector3(-420.0, 8.0, -1550.0), "sun_deg": -5.5, "az_deg": 345.0, "wet": 0.0},
	"upland_roof_night_wet": {"eye": Vector3(-60.0, 18.0, -180.0), "look": Vector3(-420.0, 8.0, -1550.0), "sun_deg": -22.0, "az_deg": 345.0, "wet": 0.85},
	"upland_air_day": {"eye": Vector3(-120.0, 125.0, -90.0), "look": Vector3(120.0, 0.0, -1500.0), "sun_deg": 32.0, "az_deg": 140.0, "wet": 0.0},
}


static func _sun_dir(elev_deg: float, az_deg: float) -> Vector3:
	var e := deg_to_rad(elev_deg)
	var a := deg_to_rad(az_deg)
	return Vector3(cos(e) * sin(a), sin(e), -cos(e) * cos(a)).normalized()


static func _loaded_strip_mesh(rect: Array, y_fn: Callable) -> ArrayMesh:
	var x0 := float(rect[0])
	var z0 := float(rect[1])
	var w := float(rect[2])
	var d := float(rect[3])
	var nx := 16
	var nz := 16
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var indices := PackedInt32Array()
	for j in range(nz + 1):
		var z := z0 + d * float(j) / float(nz)
		for i in range(nx + 1):
			var x := x0 + w * float(i) / float(nx)
			var y: float = y_fn.call(x, z)
			verts.append(Vector3(x, y, z))
			norms.append(Vector3.UP)
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			var b := a + 1
			var c := a + (nx + 1)
			var dd := c + 1
			indices.append_array([a, b, c, b, dd, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _initialize() -> void:
	_run.call_deferred()


func _snap(out_dir: String, filename: String) -> void:
	# Wait for shader pipeline compilation to settle so Lavapipe never captures untextured frames.
	var prev_pipe := -1
	var quiet := 0
	for _i in 24:
		await process_frame
		RenderingServer.force_draw(false, 0.016)
		var p_s := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE))
		var p_sp := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION))
		var cur := p_s + p_sp
		if cur == prev_pipe:
			quiet += 1
			if quiet >= 3:
				break
		else:
			prev_pipe = cur
			quiet = 0
	var t0 := Time.get_ticks_usec()
	RenderingServer.force_draw(false, 0.016)
	var ms := (Time.get_ticks_usec() - t0) * 0.001
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(filename))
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
	print("SHOT %s mean_luma=%.3f draws=%d tris=%d ms=%.1f" % [filename, luma, draws, tris, ms])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		push_error("Usage: -- MODE PLACE_DIR OUT_DIR [FAULT]")
		quit(1)
		return
	var mode := args[0]
	var place_dir := args[1]
	var out_dir := args[2]
	var fault := args[3] if args.size() >= 4 else ""
	var meta_path := place_dir.path_join("meta.json")
	if not FileAccess.file_exists(meta_path):
		push_error("Missing meta.json in " + place_dir)
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)

	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	var is_delta := str(meta.name) == "delta_plain"
	var use_on := mode != "off"

	var base_y := float(meta.ground_y)
	var has_hills := meta.has("hill_amp")
	var hill_fn := func(x: float, z: float) -> float:
		if not has_hills:
			return base_y
		var amp: Array = meta.hill_amp
		var freq: Array = meta.hill_freq
		return base_y + float(amp[0]) * sin(x * float(freq[0])) + float(amp[1]) * cos(z * float(freq[1]))

	var rig := Rig.new()
	root.add_child(rig)
	var rig_profile := {"atmosphere": {"aerosol_depth": 0.22}}
	if use_on and fault != "graded_air_off":
		rig_profile.merge({
			"night_meter": 2e-7,
			"adaptation": 0.45,
			"gain_range": Vector2(0.85, 9000.0),
			"grade": meta.grade,
			"air_fog": meta.air_fog,
			"moon_energy": float(meta.moon_energy),
			"city_way": Vector2(meta.city_way[0], meta.city_way[1]),
		}, true)
	var sky_sh: Shader = null
	if Simple.needed() and use_on:
		sky_sh = Shader.new()
		sky_sh.code = Simple.adapt(FileAccess.get_file_as_string("res://addons/anka_world/lighting/sky.gdshader"))
	rig.setup(rig_profile, sky_sh)
	var env := WorldEnvironment.new()
	env.environment = rig.environment
	root.add_child(env)

	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.near = 0.5
	cam.far = 20000.0
	root.add_child(cam)
	cam.make_current()

	var still := Still.new()
	still.open(place_dir.path_join("sky.bin"), meta.still)
	var canyon := Canyon.new()
	root.add_child(canyon)
	canyon.setup(still)

	# Build a loaded near-town foreground ground patch using a plain matching shader so the
	# near-town <-> unloaded-town seam is directly visible from ground, roof and air!
	var loaded_rect: Array = meta.loaded_rect
	var near_mat := ShaderMaterial.new()
	var near_sh := Shader.new()
	near_sh.code = """shader_type spatial;
render_mode world_vertex_coords, diffuse_lambert;
#include "res://addons/anka_world/vegetation/vegetation.gdshaderinc"
#include "res://addons/anka_world/environment/field.gdshaderinc"
#include "res://addons/anka_world/paving/lies.gdshaderinc"
uniform sampler2D land : filter_nearest, repeat_disable, hint_default_black;
uniform sampler2D drifts : hint_default_white, filter_linear, repeat_disable;
uniform vec4 town;
uniform vec3 tones[16];
uniform vec4 drift[16];
uniform int row_of[11];
uniform float wet = 0.0;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	vec2 pos = at.xz;
	vec2 where = (pos - town.xy) / town.zw;
	int finish = anka_lies(pos);
	int row = finish == ANKA_GROUND ? int(texture(land, where).r * 255.0 + 0.5) : row_of[clamp(finish, 0, 10)];
	if (row < 0 || row > 15) row = clamp(row_of[6], 0, 15);
	vec3 col = tones[row] * mix(0.85, 1.15, anka_patch(pos, 23.0, 5u)) * anka_lawn_tint(pos, drift[row], texture(drifts, where).r);
	float paved = (finish == ANKA_ROAD || finish == ANKA_PAVEMENT || finish == ANKA_PATH || finish == ANKA_KERB || finish == ANKA_HOUSE) ? 1.0 : 0.0;
	float rough = mix(0.95, 0.84, paved);
	float spec = mix(0.20, 0.34, paved);
	if (wet > 0.001) {
		col *= 1.0 - mix(0.28, 0.35, paved) * wet;
		rough = mix(rough, mix(0.52, 0.22, paved), wet);
		spec = mix(spec, mix(0.32, 0.48, paved), wet);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	float f_ao = anka_field(at).x;
	AO = f_ao;
	AO_LIGHT_AFFECT = 0.0;
	if (anka_canyon_shade.x > 0.0) {
		EMISSION = ALBEDO * anka_canyon_thrown * length(anka_canyon_shade.zw) * 0.5 * (1.0 - f_ao);
	}
}
"""
	near_sh.code = Simple.adapt(near_sh.code) if use_on else near_sh.code
	near_mat.shader = near_sh
	var lies_img := Image.new()
	lies_img.load_webp_from_buffer(FileAccess.get_file_as_bytes(place_dir.path_join("lies.bin")))
	lies_img.convert(Image.FORMAT_R8)
	var land_img := Image.new()
	land_img.load_webp_from_buffer(FileAccess.get_file_as_bytes(place_dir.path_join("land.bin")))
	land_img.convert(Image.FORMAT_R8)
	var drifts_img := Image.new()
	drifts_img.load_webp_from_buffer(FileAccess.get_file_as_bytes(place_dir.path_join("drifts.bin")))
	drifts_img.convert(Image.FORMAT_R8)
	var town_v := FarCountry.map_frame(meta.town_frame)
	near_mat.set_shader_parameter("anka_lies_map", ImageTexture.create_from_image(lies_img))
	near_mat.set_shader_parameter("anka_lies_frame", town_v)
	near_mat.set_shader_parameter("land", ImageTexture.create_from_image(land_img))
	near_mat.set_shader_parameter("drifts", ImageTexture.create_from_image(drifts_img))
	near_mat.set_shader_parameter("town", town_v)
	var tones := PackedVector3Array()
	var drift := PackedVector4Array()
	var keys := Array((meta.rows as Dictionary).keys())
	for rname in meta.rows:
		var r: Dictionary = meta.rows[rname]
		tones.append((Paving.linear(r.low) + Paving.linear(r.high)) * 0.5)
		drift.append(Paving.drift_of(r))
	while tones.size() < 16:
		tones.append(Vector3.ONE * 0.2)
	drift.resize(16)
	var row_of := PackedInt32Array()
	for rn in meta.row_of:
		row_of.append(maxi(keys.find(str(rn)), 0))
	near_mat.set_shader_parameter("tones", tones)
	near_mat.set_shader_parameter("drift", drift)
	near_mat.set_shader_parameter("row_of", row_of)
	still.bind(near_mat)
	canyon.bind([near_mat])

	var near_node := MeshInstance3D.new()
	near_node.mesh = _loaded_strip_mesh(loaded_rect, hill_fn)
	near_node.material_override = near_mat
	near_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(near_node)

	# Add a few simple near-town foreground block buildings on the side of the street for scale & context.
	var bldg_mat := StandardMaterial3D.new()
	bldg_mat.albedo_color = Color(0.68, 0.64, 0.56) if is_delta else Color(0.62, 0.56, 0.46)
	bldg_mat.roughness = 0.85
	var bldg_spots := [[-140.0, -190.0, 24.0, 22.0, 18.0], [160.0, -180.0, 26.0, 26.0, 20.0]] if is_delta else [[-120.0, -120.0, 16.0, 9.0, 12.0], [130.0, -130.0, 18.0, 10.0, 14.0]]
	for bs: Array in bldg_spots:
		var bi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(float(bs[2]), float(bs[3]), float(bs[4]))
		bi.mesh = bm
		bi.material_override = bldg_mat
		var by: float = hill_fn.call(float(bs[0]), float(bs[1]))
		bi.position = Vector3(float(bs[0]), by + float(bs[3]) * 0.5, float(bs[1]))
		root.add_child(bi)

	# Configure FarCountry!
	var country := FarCountry.new()
	root.add_child(country)
	var cfg := {
		"ground_y": base_y,
		"extent": float(meta.extent),
		"subdivisions": int(meta.subdivisions),
		"exclude": meta.exclude,
	}
	if has_hills:
		cfg.height_fn = hill_fn
	if use_on:
		cfg.depth_safe = fault != "graded_air_off"
		cfg.graded_air = fault != "graded_air_off"
		cfg.wet = fault != "wet_off"
		cfg.loaded_rect = loaded_rect
		if fault != "field_canyon_off":
			cfg.still = still
			cfg.canyon = canyon
		if fault != "town_maps_off":
			cfg.town = {
				"frame": meta.town_frame,
				"lies": place_dir.path_join("lies.bin"),
				"land": place_dir.path_join("land.bin"),
				"drifts": place_dir.path_join("drifts.bin"),
				"rows": meta.rows,
				"row_of": meta.row_of,
				"water": meta.water_mode,
				"blend": float(meta.town_blend),
			}
			if meta.has("water_color"):
				cfg.town.water_color = meta.water_color
		cfg.fields = (meta.fields as Dictionary).duplicate(true)
		if is_delta and fault != "dykes_canals_off":
			cfg.dykes = meta.dykes
			cfg.canals = meta.canals
		var vcfg: Dictionary = (meta.villages as Dictionary).duplicate(true)
		if fault == "silhouettes_off":
			vcfg.erase("kinds")
		cfg.villages = vcfg
		var tcfg: Dictionary = (meta.trees as Dictionary).duplicate(true)
		if fault == "rich_trees_off":
			tcfg.varied = false
			tcfg.erase("forms")
		cfg.trees = tcfg
		cfg.rim = {"enabled": fault != "horizon_rim_off", "radius": float(meta.extent) * 0.475, "graded": fault != "graded_air_off"}
	else:
		# Legacy baseline configuration (all new settings off).
		var f_leg := {
			"block": meta.fields.block,
			"warp": meta.fields.warp,
			"parcel": meta.fields.parcel,
			"crops": meta.fields.crops,
			"shares": meta.fields.shares,
			"widths": meta.fields.widths,
		}
		var v_leg := {
			"seed": meta.villages.seed,
			"count": meta.villages.count,
			"density": meta.villages.density,
			"inner_radius": meta.villages.inner_radius,
			"outer_radius": meta.villages.outer_radius,
			"centres": meta.villages.centres,
		}
		var t_leg := {
			"seed": meta.trees.seed,
			"along_fields": meta.trees.along_fields,
			"spacing": meta.trees.spacing,
			"inner_radius": meta.trees.inner_radius,
			"outer_radius": meta.trees.outer_radius,
			"tones": meta.trees.tones,
			"lines": meta.trees.lines,
		}
		cfg.hole = loaded_rect
		cfg.fields = f_leg
		cfg.villages = v_leg
		cfg.trees = t_leg

	var st := country.setup(rig, cfg)
	print("SUITE %s (%s%s): %s" % [meta.name, mode, (" fault=" + fault if not fault.is_empty() else ""), st])

	var views: Dictionary = DELTA_VIEWS if is_delta else UPLAND_VIEWS
	for vname: String in views:
		var v: Dictionary = views[vname]
		rig.sun_direction = _sun_dir(float(v.sun_deg), float(v.az_deg))
		rig.cover = float(v.get("cover", 0.0))
		rig.update_light()
		rig.update_sky()
		canyon.light(rig)
		var wet_v := 0.0 if fault == "wet_off" else float(v.wet)
		near_mat.set_shader_parameter("wet", wet_v)
		var eye: Vector3 = v.eye
		var look: Vector3 = v.look
		var gy_e: float = hill_fn.call(eye.x, eye.z)
		var gy_l: float = hill_fn.call(look.x, look.z)
		var cam_pos := Vector3(eye.x, gy_e + eye.y, eye.z)
		var cam_look := Vector3(look.x, gy_l + look.y, look.z)
		cam.position = cam_pos
		cam.look_at(cam_look, Vector3.UP)
		rig.toward = -cam.global_basis.z
		rig.update_light()
		country.follow(cam_pos)
		if use_on:
			country.sync_light(rig)
			country.set_wet(wet_v)
		else:
			country.set_night(1.0 - rig.day)
		if float(v.sun_deg) < 0.0:
			country.set_night(clampf(1.0 - rig.day, 0.75, 1.0), 2.1, 0.50)
		await _snap(out_dir, vname + ".png")

	print("FAR COUNTRY SUITE OK")
	quit(0)
