## GPU test for row-house glass. Run in a real Compatibility window with --resolution 320x180.
## The window seed, lamp flag and kind are constant per glass quad in tools/houses/terrace.py.
extends SceneTree

const SASH := "res://addons/anka_world/architecture/sash.gdshader"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(320, 180)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera3D.new()
	camera.fov = 52.0
	view.add_child(camera)
	camera.make_current()
	var glass := MeshInstance3D.new()
	view.add_child(glass)

	# Observe the three hashes that choose the curtains. The glass normally also reflects
	# the sky and admits an angle-dependent view of the room, which vary across a window.
	var source := FileAccess.get_file_as_string(SASH)
	source = source.replace('"pane.gdshaderinc"', '"' + SASH.get_base_dir() + '/pane.gdshaderinc"')
	source = source.replace("shader_type spatial;", "shader_type spatial;\nrender_mode unshaded, cull_disabled;")
	var probe := Shader.new()
	probe.code = source.left(source.rfind("}")) + "\n ALBEDO = vec3(h1, h2, h3); EMISSION = vec3(0.0);\n}"
	var material := ShaderMaterial.new()
	material.shader = probe
	glass.material_override = material
	var ok := true
	var seen: Array[Color] = []
	for sample in [
		["lit sash from below", Vector2(1.36, 2.05), Color(.729, 1, 0), Vector3(2.25, -1.4, 4.15)],
		["shop from above", Vector2(3.20, 2.30), Color(.563, 0, .5), Vector3(-3.42, 1.28, 4.9)]
	]:
		glass.mesh = _glass(sample[1], sample[2])
		camera.look_at_from_position(sample[3], Vector3.ZERO)
		await process_frame
		await RenderingServer.frame_post_draw
		var picture := view.get_texture().get_image()
		if picture == null or picture.is_empty():
			push_error("The sash test requires a rendering driver.")
			quit(1)
			return
		# Stay clear of the outer edges. Cross both triangles of the window.
		var centre := picture.get_pixel(160, 90)
		var different := 0
		for x in range(148, 172):
			for y in range(78, 102):
				if _apart(centre, picture.get_pixel(x, y)) > .015:
					different += 1
		print(sample[0], "  ", centre, "  ", different, " / 576 disagree")
		ok = ok and different == 0 and _apart(centre, picture.get_pixel(0, 0)) > .05
		seen.append(centre)
	ok = ok and _apart(seen[0], seen[1]) > .05
	if not ok:
		push_error("Expected one distinct blind pattern per window.")
	print("SASH OK" if ok else "SASH FAILED")
	quit(0 if ok else 1)

static func _apart(a: Color, b: Color) -> float:
	return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))

static func _glass(size: Vector2, payload: Color) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var axes := PackedVector2Array([Vector2.ZERO, Vector2(0, size.y), size, Vector2(size.x, 0)])
	var corners := PackedVector3Array()
	for uv in axes:
		corners.append(Vector3(uv.x - size.x * .5, uv.y - size.y * .5, 0))
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = axes
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([size, size, size, size])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([payload, payload, payload, payload])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
