extends SceneTree
# Render two unlike invented city streets across day, dusk, night, dry and wet for:
# - pixel-equal off-mode verification vs starting commit aed41fec (Forward+ and Compatibility)
# - visual inspection and comparison against real wet city evening photographs
# - fault-injection visual proof (turning off each evening-light setting one by one)
# - alternating-turn cost comparison (draw calls, primitives, frame ms ranges)
#
#   python3 tests/evening_light_data.py WORK_DIR
#   GODOT=... python3 tools/play/draw.py --draw-screen 800x450 --path . --resolution 800x450 \
#       --script tests/anka_evening_light_views.gd -- MODE PLACE_DIR OUT_DIR [FAULT]
#
# MODE:
#   off     - all new settings off (uses only APIs present at aed41fec; must match pixel-for-pixel)
#   on      - all new evening-light settings on (LightRig grade/air_fog/moon, Canyon, Lamps halo/cull/wet,
#             Beams, Spray, Paving wet_film/lawns/roads, Lawn lush, Tufts, Grove rich/bunches/round_crowns,
#             FaceLight 60 m warm-key + cool-rim, Fronts light_strip.gdshader)
#   fault   - on mode with one named fault injected (4th arg)

const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Still := preload("res://addons/anka_world/environment/still.gd")
const Skyline := preload("res://addons/anka_world/environment/skyline.gd")
const Lamps := preload("res://addons/anka_world/roadside/lamps.gd")
const Paving := preload("res://addons/anka_world/paving/paving.gd")
const Lawn := preload("res://addons/anka_world/planting/lawn.gd")
const Grove := preload("res://addons/anka_world/planting/grove.gd")
const FaceLight := preload("res://addons/anka_world/camera/face_light.gd")

const VIEWS := {
	"street_day_dry": {"eye": Vector3(-30.0, 2.2, 2.6), "look": Vector3(24.0, 4.5, -1.2), "sun_deg": 32.0, "az_deg": 145.0, "wet": 0.0, "night": 0.0},
	"street_dusk_wet": {"eye": Vector3(-30.0, 2.1, 2.6), "look": Vector3(24.0, 4.0, -1.0), "sun_deg": -7.2, "az_deg": 88.0, "wet": 0.85, "night": 0.72},
	"street_night_wet": {"eye": Vector3(-30.0, 2.1, 2.6), "look": Vector3(24.0, 4.0, -1.0), "sun_deg": -24.0, "az_deg": 88.0, "wet": 0.9, "night": 1.0},
	"street_night_dry": {"eye": Vector3(-30.0, 2.1, 2.6), "look": Vector3(24.0, 4.0, -1.0), "sun_deg": -24.0, "az_deg": 88.0, "wet": 0.0, "night": 1.0},
	"lawn_trees_night": {"eye": Vector3(-18.0, 1.85, 10.5), "look": Vector3(14.0, 1.6, 15.0), "sun_deg": -24.0, "az_deg": 88.0, "wet": 0.4, "night": 1.0},
	"crowns_far_day": {"eye": Vector3(-56.0, 3.5, 16.0), "look": Vector3(22.0, 6.0, 16.0), "sun_deg": 18.0, "az_deg": 135.0, "wet": 0.0, "night": 0.0},
	"strip_near_night": {"eye": Vector3(-10.0, 1.9, 6.2), "look": Vector3(12.0, 4.2, -7.5), "sun_deg": -24.0, "az_deg": 88.0, "wet": 0.85, "night": 1.0},
}


static func _sun_dir(elev_deg: float, az_deg: float) -> Vector3:
	var e := deg_to_rad(elev_deg)
	var a := deg_to_rad(az_deg)
	return Vector3(cos(e) * sin(a), sin(e), -cos(e) * cos(a)).normalized()


static func _ground_mesh(rect: Array) -> ArrayMesh:
	var x0 := float(rect[0])
	var z0 := float(rect[1])
	var x1 := x0 + float(rect[2])
	var z1 := z0 + float(rect[3])
	var verts := PackedVector3Array([
		Vector3(x0, 0.0, z0), Vector3(x1, 0.0, z0), Vector3(x1, 0.0, z1),
		Vector3(x0, 0.0, z0), Vector3(x1, 0.0, z1), Vector3(x0, 0.0, z1),
	])
	var norms := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _building_wall_shader(use_canyon: bool) -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode diffuse_lambert;
#include "res://addons/anka_world/environment/field.gdshaderinc"
uniform vec3 wall_tone : source_color = vec3(0.7, 0.66, 0.6);
uniform vec3 win_glow : source_color = vec3(1.0, 0.82, 0.56);
uniform float night = 0.0;
varying vec3 v_world;
varying vec3 v_out;
void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_out = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float up_face = step(0.8, abs(v_out.y));
	vec2 q = vec2(abs(v_out.x) > 0.5 ? v_world.z : v_world.x, v_world.y);
	vec2 cell = fract(q / vec2(3.2, 3.4));
	float win = (1.0 - up_face) * step(0.18, cell.x) * step(cell.x, 0.82) * step(0.24, cell.y) * step(cell.y, 0.84) * step(1.2, v_world.y);
	float h = fract(sin(dot(floor(q / vec2(3.2, 3.4)), vec2(12.9898, 78.233))) * 43758.5453);
	vec3 col = mix(wall_tone * (0.9 + 0.14 * h), vec3(0.08, 0.10, 0.13), win * 0.85);
	ALBEDO = mix(col, wall_tone * 0.55, up_face);
	ROUGHNESS = mix(0.86, 0.18, win);
	SPECULAR = mix(0.25, 0.65, win);
	vec2 w_sky = anka_field_wall(v_world, v_out);
	AO = up_face > 0.5 ? anka_field(v_world).x : w_sky.x;
	EMISSION = win * step(0.38, h) * win_glow * night * (0.65 + 0.7 * h);
""" + ("""	EMISSION += ALBEDO * anka_canyon_back(v_world, v_out);
""" if use_canyon else "") + "}\n"
	return sh


func _build_buildings(meta: Dictionary, wall_mat: Material, use_strip: bool, strip_mat: Material) -> Node3D:
	var group := Node3D.new()
	root.add_child(group)
	var b_idx := 0
	for b in meta.buildings:
		var box: Array = b.box
		var top := float(b.top)
		var sx := float(box[2]) - float(box[0])
		var sz := float(box[3]) - float(box[1])
		var cx := 0.5 * (float(box[0]) + float(box[2]))
		var cz := 0.5 * (float(box[1]) + float(box[3]))
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(sx, top, sz)
		mi.mesh = bm
		mi.material_override = wall_mat
		mi.position = Vector3(cx, top * 0.5, cz)
		group.add_child(mi)
		# Attach vertical architectural light fins to the main north-central tower facing the street
		if b_idx == 1 or b_idx == 2:
			for fx in [-sx * 0.35, 0.0, sx * 0.35]:
				var fin := MeshInstance3D.new()
				var fm := BoxMesh.new()
				fm.size = Vector3(0.16, top - 2.0, 0.12)
				fin.mesh = fm
				fin.position = Vector3(cx + fx, top * 0.5 + 0.5, float(box[3]) + 0.08)
				if use_strip and strip_mat:
					fin.material_override = strip_mat
				else:
					var plain := StandardMaterial3D.new()
					plain.albedo_color = Color(0.75, 0.78, 0.85)
					fin.material_override = plain
				fin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				group.add_child(fin)
		b_idx += 1
	return group


func _build_lamp_poles(meta: Dictionary) -> Array[StandardMaterial3D]:
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.22, 0.24, 0.27)
	pole_mat.roughness = 0.55
	var head_mat := StandardMaterial3D.new()
	var tone := Color(str(meta.lamp_tone))
	head_mat.albedo_color = tone
	head_mat.emission_enabled = true
	head_mat.emission = tone
	head_mat.emission_energy_multiplier = 0.0
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.07
	pole_mesh.bottom_radius = 0.11
	pole_mesh.height = 1.0
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.18
	head_mesh.height = 0.24
	for l in meta.lamps:
		var h := float(l[1])
		var pole := MeshInstance3D.new()
		pole.mesh = pole_mesh
		pole.material_override = pole_mat
		pole.scale = Vector3(1.0, h, 1.0)
		pole.position = Vector3(float(l[0]), h * 0.5, float(l[2]))
		root.add_child(pole)
		var bulb := MeshInstance3D.new()
		bulb.mesh = head_mesh
		bulb.material_override = head_mat
		bulb.position = Vector3(float(l[0]), h, float(l[2]))
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bulb)
	return [head_mat]


func _build_vehicles(meta: Dictionary) -> Array:
	var vehs := []
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.24, 0.28, 0.34)
	body_mat.roughness = 0.28
	body_mat.metallic = 0.45
	var cabin_mat := StandardMaterial3D.new()
	cabin_mat.albedo_color = Color(0.08, 0.10, 0.13)
	cabin_mat.roughness = 0.12
	for v in meta.vehicles:
		var xf := Transform3D(Basis(Vector3.UP, float(v.yaw)), Vector3(v.at[0], v.at[1], v.at[2]))
		var kind: Dictionary = v.kind
		var length := float(kind.length)
		var width := float(kind.width)
		var car := Node3D.new()
		car.transform = xf
		root.add_child(car)
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(width, 0.72, length)
		body.mesh = bm
		body.material_override = body_mat
		body.position = Vector3(0.0, 0.58, 0.0)
		car.add_child(body)
		var cabin := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(width * 0.86, 0.52, length * 0.48)
		cabin.mesh = cm
		cabin.material_override = cabin_mat
		cabin.position = Vector3(0.0, 1.15, -length * 0.05)
		car.add_child(cabin)
		vehs.append({"pose": xf, "kind": kind, "brake": bool(v.brake), "id": int(v.id), "v": float(v.v)})
	return vehs


func _build_crowd(meta: Dictionary) -> Node3D:
	var crowd := Node3D.new()
	root.add_child(crowd)
	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.74, 0.58, 0.46)
	skin_mat.roughness = 0.62
	var coat_mat := StandardMaterial3D.new()
	coat_mat.albedo_color = Color(0.24, 0.28, 0.34)
	coat_mat.roughness = 0.82
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.14
	head_mesh.height = 0.30
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.22
	torso_mesh.height = 1.15
	for p in meta.people:
		var person := Node3D.new()
		person.position = Vector3(p.at[0], p.at[1], p.at[2])
		person.rotation.y = float(p.yaw)
		crowd.add_child(person)
		var torso := MeshInstance3D.new()
		torso.mesh = torso_mesh
		torso.material_override = coat_mat
		torso.position = Vector3(0.0, 0.78, 0.0)
		person.add_child(torso)
		var head := MeshInstance3D.new()
		head.mesh = head_mesh
		head.material_override = skin_mat
		head.position = Vector3(0.0, 1.56, 0.0)
		person.add_child(head)
	return crowd


func _capture(out_path: String, samples := 2) -> Dictionary:
	# Wait for any async Vulkan pipeline specialization to settle before capturing.
	var prev_comp := -1
	var stable := 0
	for _w in 12:
		RenderingServer.global_shader_parameter_set("anka_cloud_clock", 0.0)
		await RenderingServer.frame_post_draw
		var comp := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE)) \
			+ int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION))
		if comp == prev_comp:
			stable += 1
			if stable >= 2:
				break
		else:
			prev_comp = comp
			stable = 0
	var times: Array[float] = []
	var draws := 0
	var prims := 0
	var objs := 0
	for _s in samples:
		var t0 := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		times.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		draws = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prims = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		objs = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	if not out_path.is_empty():
		root.get_texture().get_image().save_png(out_path)
	times.sort()
	var total := 0.0
	for t in times:
		total += t
	return {
		"draw_calls": draws,
		"primitives": prims,
		"objects": objs,
		"frame_ms": times[times.size() / 2],
		"frame_ms_min": times[0],
		"frame_ms_max": times[times.size() - 1],
		"frame_ms_avg": total / float(times.size()),
	}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "on"
	var place_dir: String = args[1] if args.size() > 1 else ""
	var out_dir: String = args[2] if args.size() > 2 else ""
	var fault: String = args[3] if args.size() > 3 else ""
	DirAccess.make_dir_recursive_absolute(out_dir)

	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(place_dir.path_join("meta.json")))
	var rect: Array = meta.town_rect
	var town_v := Vector4(rect[0], rect[1], rect[2], rect[3])
	var is_on := mode != "off"

	# 1. LightRig
	var rig: Node = Rig.new()
	root.add_child(rig)
	if is_on and fault != "grade_off":
		rig.setup({
			"night_meter": 2e-7,
			"adaptation": 0.45,
			"gain_range": Vector2(0.85, 9000.0),
			"grade": meta.grade,
			"air_fog": meta.air_fog,
			"moon_energy": float(meta.moon_energy),
			"city_way": Vector2(meta.city_way[0], meta.city_way[1]),
		})
	else:
		rig.setup()
	rig.sun.shadow_enabled = true
	var world := WorldEnvironment.new()
	world.environment = rig.environment
	root.add_child(world)

	var camera := Camera3D.new()
	camera.fov = 56.0
	camera.far = 2000.0
	root.add_child(camera)

	# 2. Still + Canyon
	var still := Still.new()
	still.open(place_dir.path_join("sky.bin"), meta.still)
	var canyon: Node = null
	if is_on:
		var canyon_script = load("res://addons/anka_world/environment/canyon.gd")
		canyon = canyon_script.new()
		root.add_child(canyon)
		canyon.setup(still)
		if fault == "canyon_off":
			canyon.on = false

	# 3. Buildings + optional light_strip.gdshader fins
	var wt: Array = meta.wall_tone
	var wall_mat := ShaderMaterial.new()
	wall_mat.shader = _building_wall_shader(is_on)
	wall_mat.set_shader_parameter("wall_tone", Color(wt[0], wt[1], wt[2]))
	still.bind(wall_mat)
	var strip_mat: ShaderMaterial = null
	if is_on:
		strip_mat = ShaderMaterial.new()
		strip_mat.shader = load("res://addons/anka_world/fronts/light_strip.gdshader")
		strip_mat.set_shader_parameter("tone", Color(0.85, 0.92, 1.0))
		strip_mat.set_shader_parameter("near_cap", 1.9)
		strip_mat.set_shader_parameter("far_ref", 7.0)
	_build_buildings(meta, wall_mat, is_on, strip_mat)

	# 4. Paving
	var paving: RefCounted = Paving.new()
	var use_lawns := is_on and fault != "lawns_off"
	if is_on:
		paving.set("wet_film", true)
		paving.set("detailed_lawns", use_lawns)
		paving.set("detailed_roads", true)
		paving.set("worn_lawns", fault != "lawns_even")
	var p_rows := {
		"road": {"scan": "asphalt", "metres": 2.4, "low": [0.15, 0.15, 0.16], "high": [0.32, 0.32, 0.34], "rough": [0.76, 0.9], "street": true, "grain": 0.8},
		"pavement": {"scan": "paver", "metres": 2.0, "low": [0.40, 0.38, 0.35], "high": [0.62, 0.59, 0.55], "rough": [0.78, 0.92], "joint": [0.4, 0.4, 0.01, 0.5]},
		"grass": {"scan": "lawn", "metres": 1.6, "low": meta.grass_low, "high": meta.grass_high, "rough": [0.88, 0.96], "drift": {"tint": [1.32, 1.05, 0.94], "metres": 9.0}},
	}
	paving.open("res://assets/finish/common", p_rows, {
		"land": Paving.map(place_dir.path_join("land.bin"), true),
		"near_": Paving.map(place_dir.path_join("near.bin")),
		"town": town_v,
		"town_near": town_v,
		"pools": true,
	})
	paving.split("pavement", "grass", "pavement", 2.0, 2.0)
	var ground_mat: ShaderMaterial = paving.material("")
	still.bind(ground_mat)
	var lawns_img := Image.new()
	lawns_img.load_webp_from_buffer(FileAccess.get_file_as_bytes(place_dir.path_join("lawns.bin")))
	if use_lawns:
		var lawns_r: Image = lawns_img.duplicate()
		lawns_r.convert(Image.FORMAT_R8)
		paving.call("set_lawns", ImageTexture.create_from_image(lawns_r))
		var sward_sheet := Image.new()
		sward_sheet.load_webp_from_buffer(FileAccess.get_file_as_bytes(place_dir.path_join("sward.bin")))
		var paving_cls: GDScript = Paving
		paving.call("set_sward", paving_cls.call("pack_sward_sheet", sward_sheet), 1.0)
	if canyon:
		canyon.bind([wall_mat] + paving.materials())
	var ground := MeshInstance3D.new()
	ground.mesh = _ground_mesh(rect)
	ground.material_override = ground_mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ground)

	# 5. Street lamps + poles + Skyline sharing lamps.heads()
	var lamp_heads := _build_lamp_poles(meta)
	var lamps: Node = Lamps.new()
	root.add_child(lamps)
	var l_rows := []
	for l in meta.lamps:
		l_rows.append([Vector3(l[0], l[1], l[2]), float(l[1])])
	if is_on:
		lamps.setup(l_rows, {
			"tone": meta.lamp_tone,
			"cull_pools": true,
			"halo": 0.0 if fault == "halo_off" else 0.16,
			"wet_pool": 0.12,
			"wet_specular": 0.3,
			"dark_stop": 1.65,
		})
	else:
		lamps.setup(l_rows, {"tone": meta.lamp_tone})

	var skyline: Skyline = null
	if is_on:
		skyline = Skyline.new()
		skyline.open(place_dir.path_join("buildings.json"))
		skyline.streets = true
		skyline.hang(lamps.heads(), place_dir.path_join("lies.bin"), rect)

	# 6. Vehicles + Beams + Spray
	var vehs := _build_vehicles(meta)
	var spray: Node = null
	var beams: Node = null
	if is_on:
		var spray_script = load("res://addons/anka_world/weather/spray.gd")
		spray = spray_script.new()
		root.add_child(spray)
		lamps.reach([spray.look])
		var beams_script = load("res://addons/anka_world/roadside/beams.gd")
		beams = beams_script.new()
		root.add_child(beams)
		beams.setup(paving, spray)

	# 7. Lawn + Tufts
	var blades_img := Image.new()
	blades_img.load_webp_from_buffer(FileAccess.get_file_as_bytes(place_dir.path_join("lawn_blades.bin")))
	if use_lawns:
		var lawn_cls: GDScript = Lawn
		lawn_cls.call("clear_mask", blades_img, lawns_img)
	var lawn: Node = Lawn.new()
	root.add_child(lawn)
	var gl: Array = meta.grass_low
	var gh: Array = meta.grass_high
	var lawn_opts := {"low": Color(gl[0], gl[1], gl[2]), "high": Color(gh[0], gh[1], gh[2])}
	if use_lawns:
		lawn_opts["lush"] = true
	if fault == "scanned_turf": lawn_opts["turf"] = "res://assets/plants/street"
	lawn.setup(ImageTexture.create_from_image(blades_img), town_v, lawn_opts)
	still.bind(lawn.material)
	var tufts: Node = null
	if use_lawns:
		var tufts_script = load("res://addons/anka_world/planting/tufts.gd")
		tufts = tufts_script.new()
		root.add_child(tufts)
		tufts.setup(lawn.material)
		for tmat in tufts.looks:
			still.bind(tmat)

	# 8. Grove (real street trees: near, mid and far round_crowns)
	var grove := Grove.new()
	root.add_child(grove)
	var g_opts := {"near": 16.0, "mid": 30.0, "far": 400.0, "band": 4.0, "variants": 1, "scene_fog": true}
	if is_on:
		g_opts["rich_foliage"] = true
		g_opts["foliage_bunches"] = true
		g_opts["round_crowns"] = fault != "round_crowns_off"
		g_opts["temporal_dither"] = true
	if grove.open("res://assets/plants/street", g_opts):
		var tree_rows := PackedFloat32Array([
			-14.0, 0.0, 12.0, 0.4, 0.95,
			-2.0, 0.0, 15.0, 1.3, 1.05,
			10.0, 0.0, 13.0, 2.2, 0.92,
			22.0, 0.0, 15.5, 0.9, 1.08,
			34.0, 0.0, 13.5, 1.8, 0.98,
		])
		grove.plant("shade", tree_rows)
		var wide_rows := PackedFloat32Array([
			-8.0, 0.0, 21.0, 0.7, 0.95,
			6.0, 0.0, 22.0, 1.9, 1.0,
			18.0, 0.0, 20.5, 2.8, 0.92,
			28.0, 0.0, 22.0, 0.3, 1.05,
		])
		grove.plant("broadleaf", wide_rows)
		grove.finish()
		for gmat in grove.materials():
			still.bind(gmat)
		lamps.reach(grove.materials())

	# 9. Crowd + FaceLight (60 m warm-key + cool-rim)
	var crowd := _build_crowd(meta)
	var fl: Node = FaceLight.new()
	root.add_child(fl)
	if is_on:
		fl.use_street([crowd], false)
		fl.enabled = true

	var capture_views := VIEWS.keys()
	if mode == "fault":
		match fault:
			"canyon_off": capture_views = ["street_day_dry"]
			"grade_off": capture_views = ["street_day_dry", "street_dusk_wet", "street_night_wet"]
			"halo_off", "beams_off", "spray_off": capture_views = ["street_night_wet"]
			"lawns_off", "lawns_even", "scanned_turf": capture_views = ["street_day_dry", "lawn_trees_night"]
			"round_crowns_off": capture_views = ["crowns_far_day"]
			"face_light_off", "light_strip_off": capture_views = ["strip_near_night", "street_night_wet"]

	var stats := {}
	var lamp_c := Color(str(meta.lamp_tone)).srgb_to_linear()
	var lamp_v := Vector3(lamp_c.r, lamp_c.g, lamp_c.b)
	await process_frame

	for vname: String in capture_views:
		var v: Dictionary = VIEWS[vname]
		var eye: Vector3 = v.eye
		var look: Vector3 = v.look
		var wet := float(v.wet)
		var night := float(v.night)

		camera.look_at_from_position(eye, look)
		rig.sun_direction = _sun_dir(float(v.sun_deg), float(v.az_deg))
		if is_on and fault != "grade_off":
			rig.opens = lamps.exposure_open(eye, rig.sun_direction.y, true)
		rig.update_light()
		rig.update_sky()
		wall_mat.set_shader_parameter("night", night)
		lamp_heads[0].emission_energy_multiplier = 4.5 * night
		if strip_mat:
			strip_mat.set_shader_parameter("strength", 0.0 if fault == "light_strip_off" else 7.0 * night)

		if canyon:
			canyon.light(rig)

		lamps.night = night
		if is_on:
			lamps.wet = wet
		lamps.update(eye)

		ground_mat.set_shader_parameter("wet", wet)
		ground_mat.set_shader_parameter("falling", 0.6 if wet > 0.5 else 0.0)
		ground_mat.set_shader_parameter("seconds", 0.0)
		if use_lawns:
			paving.set_lamplit(night)
			lawn.set_lamplit(night)
			tufts.set_lamplit(night)
			tufts.update(eye)
		lawn.update(eye)
		grove.light(rig.sky_light() + rig.sun_light() * 0.3)
		grove.update(eye)

		if skyline:
			skyline.step(eye, true)
			paving.street_lamps(skyline.over_streets, lamp_v * night, 1.0 if wet > 0.01 else 0.0)

		if beams:
			if fault == "beams_off":
				beams.step(eye, 0.0, [], 0.0, 0.0, skyline)
			else:
				beams.step(eye, night, vehs, wet, 0.6 if wet > 0.5 else 0.0, skyline)
		if spray:
			var sky_l: Vector3 = rig.sky_light() + rig.sun_light() * 0.25
			if fault == "spray_off":
				spray.step(0.05, eye, [], 0.0, sky_l)
			else:
				spray.step(0.05, eye, vehs, wet, sky_l)
				# Advance a few steps so droplets are distributed behind moving wheels
				for _k in 4:
					spray.step(0.05, eye, vehs, wet, sky_l)

		if is_on:
			var active_fl := fault != "face_light_off"
			fl.update_street(camera.global_transform, night, lamps.unlit_share(eye), 0.0, active_fl)

		stats[vname] = await _capture(out_dir.path_join(vname + ".png"), 2)
		print("  captured %s (%d draws, %d prims, %.1f ms)" % [vname, stats[vname].draw_calls, stats[vname].primitives, stats[vname].frame_ms])

	stats["_meta"] = {
		"mode": mode,
		"fault": fault,
		"place": str(meta.name),
		"renderer": RenderingServer.get_current_rendering_method(),
		"halo_draws": lamps.halo_draw_calls() if is_on else 0,
		"beams_instances": beams.active_instances() if beams else 0,
		"spray_wheels": spray.active_wheels() if spray else 0,
		"tufts_tiles": tufts.visible_tiles() if tufts else 0,
	}
	FileAccess.open(out_dir.path_join("stats.json"), FileAccess.WRITE).store_string(JSON.stringify(stats, "\t"))
	if skyline:
		skyline.close()
	print("EVENING VIEWS OK: mode=%s fault=%s place=%s renderer=%s" % [mode, fault, str(meta.name), RenderingServer.get_current_rendering_method()])
	quit()
