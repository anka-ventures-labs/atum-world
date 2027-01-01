extends SceneTree
## Reflecting a single invalid sample spreads it across a car. Sample the shared
## shaders at clamped corners and where whole polygons use a single texel.
## Run with a display, Forward+ and --script tests/atlas_colours.gd.
func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Run atlas_colours.gd with a graphics device")
		quit(1)
		return
	exercise.call_deferred()


func exercise() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(368, 164)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	view.own_world_3d = true
	root.add_child(view)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1
	camera.position.z = 2.0
	view.add_child(camera)
	camera.current = true
	var sign := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.25, 1.01)
	sign.mesh = quad
	var image := Image.create(1024, 512, false, Image.FORMAT_RGBA8)
	var colour := Color(0.85, 0.60, 0.75)
	image.fill(colour)
	image.generate_mipmaps()
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded;
#include "res://addons/anka_world/fronts/front.gdshaderinc"
void fragment() {
	// Different slopes meet the same margin, including one that is constant in both directions.
	vec2 q = (UV - vec2(0.5)) * vec2(2.25, 1.7) + vec2(0.5);
	vec4 ink = anka_board(q, vec2(3.75, 0.8), 0.13);
	ALBEDO = any(isnan(ink)) || any(isinf(ink)) ? vec3(0.0) : ink.rgb;
}
"""
	var surface := ShaderMaterial.new()
	surface.shader = shader
	surface.set_shader_parameter("anka_front_word_rows", 4.0)
	surface.set_shader_parameter("anka_front_words", ImageTexture.create_from_image(image))
	sign.material_override = surface
	view.add_child(sign)
	for frame in 3: await RenderingServer.frame_post_draw
	var result := view.get_texture().get_image()
	var failed := 0
	# Ignore the rasterized edge of the card. The interior should be the
	# unshaded source colour everywhere, including all four clamped corners.
	if not result or result.get_size() != view.size:
		push_error("Could not read the sign test viewport")
		quit(1)
		return
	for y in range(1, result.get_height() - 1):
		for x in range(1, result.get_width() - 1):
			var p := result.get_pixel(x, y)
			if maxf(absf(p.r - colour.r), maxf(absf(p.g - colour.g), absf(p.b - colour.b))) > 0.04:
				failed += 1
	if failed: push_error("Invalid sign pixels %d" % failed)

	# seat.py gives every corner of the traffic seat and wheel the same UV.
	# Illuminate a card with those coordinates using the actual seated material.
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color.BLACK
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color.WHITE
	camera.environment = sky
	var arrays := quad.get_mesh_arrays()
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	uv.fill(Vector2(0.5, 1.0 - 8.0 / image.get_height()))
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var chair := ArrayMesh.new()
	chair.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	sign.mesh = chair
	var seated := ShaderMaterial.new()
	seated.shader = preload("res://addons/anka_world/people/seated.gdshader")
	seated.set_shader_parameter("map", ImageTexture.create_from_image(image))
	sign.material_override = seated
	for frame in 3: await RenderingServer.frame_post_draw
	result = view.get_texture().get_image()
	if not result or result.get_size() != view.size:
		push_error("Could not read the seat test viewport")
		quit(1)
		return
	var dark := 0
	for y in range(1, result.get_height() - 1):
		for x in range(1, result.get_width() - 1):
			var p := result.get_pixel(x, y)
			if p.r < 0.2 or p.g >= p.r: dark += 1
	if dark: push_error("Invalid seat pixels %d" % dark)
	if failed or dark:
		quit(1)
		return
	print("PASS shop lettering and traffic seats")
	quit()
