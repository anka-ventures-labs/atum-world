extends SceneTree
## Renders side-by-side near vs far authored city blocks through fixed cameras
## (day and night, dense low town and street of towers) in Forward+ or Compatibility.
##
##   godot --path . --audio-driver Dummy --disable-render-loop --disable-vsync \
##     --script tests/anka_far_blocks_views.gd -- WORK_DIR OUT_DIR

const Blocks := preload("res://addons/anka_world/architecture/blocks.gd")
const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Clock := preload("res://addons/anka_world/lighting/clock.gd")

var _work := ""
var _out := ""
var _near_meshes := {}


func _initialize() -> void:
	run.call_deferred()


func _load_near() -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_work.path_join("near.json")))
	var raw := FileAccess.get_file_as_bytes(_work.path_join("near.bin")).to_float32_array()
	var floats := int(meta.floats)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://addons/anka_world/architecture/blocks.gdshader")
	for kind: String in meta.rows:
		var start := int(meta.rows[kind][0])
		var count := int(meta.rows[kind][1])
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var c := PackedColorArray()
		v.resize(count); n.resize(count); uv.resize(count); uv2.resize(count); c.resize(count)
		for k in range(0, count, 3):
			var c_mid := Vector3.ZERO
			for j in 3:
				var ii := (start + k + j) * floats
				c_mid += Vector3(raw[ii], raw[ii + 1], raw[ii + 2])
			c_mid /= 3.0
			var tri_seed := fposmod(absf(roundf(c_mid.x * 0.5) * 0.37 + roundf(c_mid.y * 0.5) * 0.23 + roundf(c_mid.z * 0.5) * 0.19), 1.0)
			for j in 3:
				var idx := k + j
				var i := (start + idx) * floats
				v[idx] = Vector3(raw[i], raw[i + 1], raw[i + 2])
				n[idx] = Vector3(raw[i + 3], raw[i + 4], raw[i + 5])
				uv[idx] = Vector2(v[idx].x + v[idx].z, v[idx].y)
				uv2[idx] = Vector2(raw[i + 9], tri_seed)
				c[idx] = Color(raw[i + 6], raw[i + 7], raw[i + 8], 0.85)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_COLOR] = c
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(0, mat)
		_near_meshes[kind] = mesh


func _render_shot(cam: Camera3D, pos: Vector3, look_at_pt: Vector3, fname: String) -> void:
	cam.look_at_from_position(pos, look_at_pt, Vector3.UP)
	for _i in 3:
		await process_frame
		RenderingServer.force_draw(false, 0.016)
	var img := root.get_texture().get_image()
	img.save_png(_out.path_join(fname))
	var mean := 0.0
	var step := maxi(1, img.get_width() * img.get_height() / 4096)
	var samples := 0
	for y in range(0, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			mean += img.get_pixel(x, y).get_luminance()
			samples += 1
	print("SHOT %s mean_luma=%.3f draws=%d tris=%d" % [
		fname,
		mean / maxf(samples, 1),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
	])


func run() -> void:
	var args := OS.get_cmdline_user_args()
	_work = args[0]
	_out = args[1]
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(960, 540)
	_load_near()

	var rig := Rig.new()
	root.add_child(rig)
	rig.setup({"atmosphere": {"aerosol_depth": 0.08}})
	rig.sun.shadow_enabled = true
	rig.sun.directional_shadow_max_distance = 160.0
	var world := WorldEnvironment.new()
	world.environment = rig.environment
	root.add_child(world)

	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.near = 0.2
	cam.far = 2000.0
	root.add_child(cam)
	cam.make_current()

	# Ground plane.
	var gnd := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1200, 1200)
	gnd.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.32, 0.34, 0.28)
	gm.roughness = 0.95
	gnd.material_override = gm
	root.add_child(gnd)

	# Scene 1: Dense low town — LEFT row (x < 0) is NEAR detailed houses, RIGHT row (x > 0) is FAR merged block (1 draw!).
	var holder := Node3D.new()
	root.add_child(holder)
	var far_town := Blocks.new()
	far_town.block_size = 0.0
	far_town.switch_distance = 0.0 # Force visible beside near for direct side-by-side comparison.
	far_town.fade_margin = 0.0
	holder.add_child(far_town)
	far_town.open(_work.path_join("plain.json"), _work.path_join("plain.bin"))
	far_town.bind_rig(rig, 0.5)

	var far_list := []
	for i in 4:
		var kind := "cottage" if i % 2 == 0 else "low_shop"
		var z := -i * 11.0
		# Near on left (x = -10), far on right (x = +10) — mirrored symmetry around x = 0.
		var near_node := MeshInstance3D.new()
		near_node.mesh = _near_meshes[kind]
		near_node.position = Vector3(-10.0, 0.0, z)
		near_node.rotation.y = 0.15
		holder.add_child(near_node)
		far_list.append({"type": kind, "at": Vector3(10.0, 0.0, z), "yaw": 0.15})
	far_town.build(far_list)

	var clock := Clock.new(38.0, 15.0, 10.0)
	rig.sun_direction = clock.sun()
	rig.update_light()
	rig.update_sky()
	await _render_shot(cam, Vector3(0.0, 9.0, 26.0), Vector3(0.0, 3.0, -14.0), "town_near_left_far_right_day.png")

	# Night view of the same pair: lit windows glow on both near and far.
	clock.hour = 21.5
	rig.sun_direction = clock.sun()
	rig.update_light()
	rig.update_sky()
	far_town.set_night(1.0, 1.8, 0.55)
	var near_mat := (_near_meshes["cottage"] as ArrayMesh).surface_get_material(0) as ShaderMaterial
	near_mat.set_shader_parameter("anka_blocks_night", 1.0)
	near_mat.set_shader_parameter("anka_blocks_glow", 1.8)
	near_mat.set_shader_parameter("anka_blocks_lit_share", 0.55)
	await _render_shot(cam, Vector3(0.0, 9.0, 26.0), Vector3(0.0, 3.0, -14.0), "town_near_left_far_right_night.png")

	# Scene 2: Street of towers (day) — left = near, right = far 1-draw block.
	holder.free()
	var tholder := Node3D.new()
	root.add_child(tholder)
	var far_towers := Blocks.new()
	far_towers.block_size = 0.0
	far_towers.switch_distance = 0.0
	far_towers.fade_margin = 0.0
	tholder.add_child(far_towers)
	far_towers.open(_work.path_join("plain.json"), _work.path_join("plain.bin"))
	far_towers.bind_rig(rig, 0.5)
	far_towers.set_night(0.0)
	near_mat.set_shader_parameter("anka_blocks_night", 0.0)

	var tlist := []
	for i in 3:
		var z := -i * 22.0
		var near_t := MeshInstance3D.new()
		near_t.mesh = _near_meshes["tower_zero"]
		near_t.position = Vector3(-16.0, 0.0, z)
		tholder.add_child(near_t)
		tlist.append({"type": "tower_zero", "at": Vector3(16.0, 0.0, z), "yaw": 0.0})
	far_towers.build(tlist)

	clock.hour = 14.5
	rig.sun_direction = clock.sun()
	rig.update_light()
	rig.update_sky()
	await _render_shot(cam, Vector3(0.0, 22.0, 48.0), Vector3(0.0, 11.0, -20.0), "towers_near_left_far_right_day.png")

	# Scene 3: Live visibility_parent switch across switch_distance = 60 m (fade_margin = 10 m).
	tholder.free()
	var sholder := Node3D.new()
	root.add_child(sholder)
	var sw_far := Blocks.new()
	sw_far.block_size = 64.0
	sw_far.switch_distance = 60.0
	sw_far.fade_margin = 10.0
	sholder.add_child(sw_far)
	sw_far.open(_work.path_join("plain.json"), _work.path_join("plain.bin"))
	sw_far.bind_rig(rig, 0.5)
	var sw_list := []
	var sw_near: Array[MeshInstance3D] = []
	for i in 3:
		var kind := "cottage" if i % 2 == 0 else "low_shop"
		var pos := Vector3(10.0 + i * 11.0, 0.0, 10.0)
		var nn := MeshInstance3D.new()
		nn.mesh = _near_meshes[kind]
		nn.position = pos
		sholder.add_child(nn)
		sw_near.append(nn)
		sw_list.append({"type": kind, "at": pos, "yaw": 0.0})
	sw_far.build(sw_list)
	for i in sw_near.size():
		sw_far.attach_near(sw_near[i], sw_near[i].position)
	await _render_shot(cam, Vector3(21.0, 7.0, 55.0), Vector3(21.0, 3.0, 10.0), "switch_45m_near.png")
	await _render_shot(cam, Vector3(21.0, 7.0, 70.0), Vector3(21.0, 3.0, 10.0), "switch_60m_mid.png")
	await _render_shot(cam, Vector3(21.0, 7.0, 85.0), Vector3(21.0, 3.0, 10.0), "switch_75m_far.png")

	sholder.free()
	Blocks.clear_cache()
	quit(0)
