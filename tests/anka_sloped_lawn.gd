extends SceneTree
## Lawns of blades and of scanned turf on a hill 11 to 16 m high, and on level ground.
##
##   godot --headless --path . --script tests/anka_sloped_lawn.gd                    # what the shaders know, and how high the eye may be
##   GODOT=... python3 tools/play/draw.py --path . --rendering-method gl_compatibility --script tests/anka_sloped_lawn.gd [-- --pictures OUT]
##
## With a graphics device the grass is drawn red from the side, a centimetre to a pixel, and every red pixel is held against the height of the ground below it. `--pictures` also writes the lawns as a visitor sees them.

const Turf := preload("res://addons/anka_world/planting/turf.gd")
const Lawn := preload("res://addons/anka_world/planting/lawn.gd")
const SCANS := "res://assets/plants/street"
const NEEDS := ["reads", "weedy", "uneven", "heights", "level"]
## Blades, scanned turf, and both in the richer look.
const KINDS := {"blades": {}, "turf": {"turf": SCANS, "spacing": 0.08, "radius": 12.0}, "blades_lush": {"lush": true}, "turf_lush": {"turf": SCANS, "spacing": 0.08, "radius": 12.0, "lush": true}}
## A metre of a picture from the side, in pixels.
const FINE := 100.0
const SIDE := Vector2i(1200, 480)

var failed := 0
var view: SubViewport
var camera: Camera3D
var ground: MeshInstance3D
var air: Environment


func expect(ok: bool, what: String) -> void:
	if ok: return
	failed += 1
	push_error(what)


func _initialize() -> void:
	knows()
	from_the_brow()
	relaying()
	narrow_verge()
	if DisplayServer.get_name() == "headless":
		print("not drawn: headless")
	else:
		await process_frame
		_stage()
		await short_bank()
		for kind: String in KINDS:
			await on_a_hill(kind)
			await on_the_level(kind)
			await past_the_square(kind)
		var args := OS.get_cmdline_user_args()
		if "--pictures" in args: await pictures(args[args.find("--pictures") + 1])
	if failed == 0: print("ANKA SLOPED LAWN OK ", "headless" if DisplayServer.get_name() == "headless" else RenderingServer.get_current_rendering_method())
	quit(1 if failed else 0)


# A parameter that a shader does not have is set without a word, so each is asked for by name.
func knows() -> void:
	for kind: String in KINDS:
		var lawn := Lawn.new()
		root.add_child(lawn)
		lawn.setup(null, Vector4(0, 0, 1, 1), KINDS[kind])
		var has := lawn.material.shader.get_shader_uniform_list().map(func(u): return u.name)
		for key: String in NEEDS: expect(key in has, "The shader of %s knows no `%s`" % [kind, key])
		expect(("lamplit" in has) == kind.ends_with("lush"), "%s wears the wrong look" % kind)
		lawn.free()


func narrow_verge() -> void:
	# A strip 80 cm wide between the points of the old two-metre survey.
	var yard_map := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for x in 256:
		var inside := 0.4 - absf((x + 0.5) / 4.0 - 28.0)
		yard_map.fill_rect(Rect2i(x, 0, 1, 256), Color(maxf(0.0, 0.5 + inside / 2.0), 0, 0))
	var turf := Turf.new()
	root.add_child(turf)
	turf.setup(func(_id): return yard_map, 64.0, 1.0, hill)
	var eye := Vector3(28, hill(28, 28) + 1.7, 28)
	turf.fill(eye)
	expect(turf.lawn.visible, "The survey missed a narrow verge")
	yard_map.fill(Color.CYAN)
	turf.fill(eye)
	expect(not turf.lawn.visible, "A yard with only beds and paving still asks for heights")
	turf.free()


func relaying() -> void:
	var lawn := Lawn.new()
	root.add_child(lawn)
	var town := Vector4(-8, -8, 16, 16)
	lawn.setup(null, town)
	var heights := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RH))
	lawn.lay(null, town, heights, 10.0, -12.0)
	lawn.update(Vector3(0, 23.7, 0))
	expect(lawn.visible, "A downward height limit hid the whole bank")
	var box: AABB = lawn.get_child(0).custom_aabb
	expect(box.position.y <= -2.0 and box.end.y >= 22.0, "The bank lies outside the culling box")
	for width in [0.0, -1.0, 0.00000001]:
		lawn.lay(null, Vector4(0, 0, width, 16), null, 0.0, 0.0)
		lawn.update(Vector3.ZERO)
		expect(not lawn.visible, "A square of unusable width %s was drawn" % width)
	lawn.lay(null, town, null, -7.0, 0.0)
	lawn.update(Vector3(0, -5.3, 0))
	box = lawn.get_child(0).custom_aabb
	expect(lawn.visible and box.position.y == -7.0 and box.size.y < 1.0, "The previous bank's bounds survived lay()")
	expect(lawn.material.get_shader_parameter("heights") == null, "A new level kept the previous heights")
	lawn.free()


# At the edge of a cliff the middle of the square is far below, and the grass is at the feet all the same.
func from_the_brow() -> void:
	for most in [0.0, 2.0, 12.0]:
		var lawn := Lawn.new()
		root.add_child(lawn)
		lawn.setup(null, Vector4(0, 0, 1, 1))
		lawn.lay(null, Vector4(-28, -28, 56, 56), null, 20.0, most)
		lawn.update(Vector3(0, 20.0 + most + 1.7, 0))
		expect(lawn.visible, "No grass at the feet of somebody %.0f m over the middle of a slope" % most)
		lawn.update(Vector3(0, 20.0 + most + 9.5, 0))
		expect(not lawn.visible, "Blades are drawn from the air, %.0f m over the middle" % most)
		lawn.free()


static func hill(x: float, _z: float) -> float: return 13.5 + 2.5 * sin(0.13 * x)


static func hills(x: float, z: float) -> float: return 13.5 + 1.6 * sin(0.17 * x + 0.5) + 0.9 * sin(0.21 * z + 0.11 * x)


# Metres into the lawn: a garden of 18 by 16 m with a path of 1.6 m through it.
static func into(x: float, z: float) -> float: return minf(minf(9.0 - absf(x), 8.0 - absf(z)), absf(x - 2.0) - 0.8)


# As tools/streets/gardens.py keeps it: half is the edge, a whole step is two metres. Green and blue mean other things there and are full here.
static func yard(id: String) -> Image:
	var at := Vector2(int(id.split("_")[1]), int(id.split("_")[2])) * 64.0
	if at.x < -64.0 or at.x > 0.0 or at.y < -64.0 or at.y > 0.0: return null
	var out := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		for x in 256: out.set_pixel(x, y, Color(0.5 + into(at.x + (x + 0.5) / 4.0, at.y + (y + 0.5) / 4.0) / 2.0, 1, 1))
	return out


# As tools/streets keeps it for level ground: metres over 2.55, green where it lies raised, blue for weeds.
static func plain() -> ImageTexture:
	var out := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		for x in 256: out.set_pixel(x, y, Color(into((x + 0.5) / 8.0 - 16.0, (y + 0.5) / 8.0 - 16.0) / 2.55, 1, 0))
	return ImageTexture.create_from_image(out)


func _stage() -> void:
	view = SubViewport.new()
	view.own_world_3d = true
	view.size = SIDE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	air = Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color.BLACK
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color.WHITE
	var world := WorldEnvironment.new()
	world.environment = air
	view.add_child(world)
	camera = Camera3D.new()
	view.add_child(camera)


func _shot() -> Image:
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	return view.get_texture().get_image()


# From the side: metres over `height` of the lowest and the highest red pixel in each 10 cm, and how many there are.
func _measured(height: Callable) -> Array:
	var middle := Vector3(0, height.call(0.0, 0.0), 0)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = SIDE.y / FINE
	camera.transform = Transform3D(Basis(), middle + Vector3(0, 0, 40))
	var image: Image = await _shot()
	var out := []
	for k in SIDE.x / 10: out.append([INF, -INF, 0])
	for x in SIDE.x:
		var at := (x + 0.5 - SIDE.x / 2.0) / FINE
		for y in SIDE.y:
			var c := image.get_pixel(x, y)
			if c.r < 0.12 or c.r < 1.2 * c.b: continue
			var over: float = middle.y + (SIDE.y / 2.0 - y - 0.5) / FINE - height.call(at, 0.0)
			var row: Array = out[x / 10]
			out[x / 10] = [minf(row[0], over), maxf(row[1], over), row[2] + 1]
	return out


func _stands(rows: Array, what: String, first: float, last: float) -> void:
	var least := INF
	var most := -INF
	var bare := 0
	var hung := 0
	var strayed := 0
	var at_rim := 0
	for k in rows.size():
		var x := (k + 0.5) / 10.0 - SIDE.x / FINE / 2.0
		var inside := into(x, 0.0)
		if inside < -0.3: strayed += rows[k][2]
		if inside > first and inside < last: at_rim += rows[k][2]
		if rows[k][2] == 0:
			if inside > 0.5: bare += 1
			continue
		least = minf(least, rows[k][0])
		most = maxf(most, rows[k][1])
		if inside > 0.5 and rows[k][0] > 0.02: hung += 1
	print("%s: grass from %.3f to %.3f m over the ground, %d pixels at the rim" % [what, least, most, at_rim])
	expect(bare == 0, "%s: %d stretches of 10 cm have no grass" % [what, bare])
	expect(hung == 0, "%s: in %d stretches of 10 cm the grass hangs in the air" % [what, hung])
	expect(least > -0.025, "%s: blades start %.3f m under the ground" % [what, -least])
	expect(most < 0.2, "%s: weeds of %.2f m" % [what, most])
	expect(strayed == 0, "%s: %d pixels of grass on the path" % [what, strayed])
	expect(at_rim > 20, "%s: bare along the edge of the lawn, %d pixels" % [what, at_rim])


func on_a_hill(kind: String) -> void:
	var turf := Turf.new()
	view.add_child(turf)
	turf.setup(yard, 64.0, 1.0, hill, {"low": Color.RED, "high": Color.RED}.merged(KINDS[kind]))
	turf.fill(Vector3(0, hill(0, 0) + 1.7, 0))
	_stands(await _measured(hill), kind + " on a hill", 0.0, 0.1)
	await _shaded(kind)
	# And seen from above the ground does not hide it.
	camera.size = 12.0
	camera.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(-1, 40, 0))
	var alone := await _red()
	ground = _ground(hill, Color.BLUE)
	var seen := await _red()
	print("%s on a hill: %d of %d pixels from above are left over the ground" % [kind, seen, alone])
	expect(alone > 1000 and seen > alone * 0.8, "%s on a hill: the ground hides the grass" % kind)
	ground.free()
	turf.free()


# The ground rises along the given axis. The grass is brighter when the sun faces the bank.
func _shaded(kind: String, axis := Vector3.RIGHT) -> float:
	var sun := DirectionalLight3D.new()
	view.add_child(sun)
	air.ambient_light_energy = 0.0
	var light := []
	for side in [-1.0, 1.0]:
		sun.look_at_from_position(axis * side + Vector3.UP, Vector3.ZERO)
		var image: Image = await _shot()
		var sum := 0.0
		for x in range(0, SIDE.x, 2):
			for y in range(0, SIDE.y, 2): sum += image.get_pixel(x, y).srgb_to_linear().r
		light.append(sum)
	air.ambient_light_energy = 1.0
	sun.free()
	print("%s on a hill: %.2f times as bright towards the sun as away from it" % [kind, light[0] / maxf(light[1], 0.001)])
	expect(light[0] > light[1] * 1.08, "%s on a hill: lit as if it stood on a level" % kind)
	return light[0] / maxf(light[1], 0.001)


# The same plane rising along +Z. On the two-row map both neighbours clamp to
# the outermost samples. They are one step apart, while the inner pair is two.
func short_bank() -> void:
	var lawn := Lawn.new()
	view.add_child(lawn)
	var town := Vector4(-8, -8, 16, 16)
	var map := Image.create(1, 1, false, Image.FORMAT_RGB8)
	map.fill(Color.RED)
	var cover := ImageTexture.create_from_image(map)
	lawn.setup(cover, town, {"radius": 3.5, "low": Color.RED, "high": Color.RED})
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.0
	camera.look_at_from_position(Vector3(-10, 0, 0), Vector3.ZERO)
	var reference := 0.0
	for rows in [8, 2]:
		var heights := Image.create(1, rows, false, Image.FORMAT_RH)
		for z in rows: heights.set_pixel(0, z, Color(((z + 0.5) * 16.0 / rows - 8.0) * 0.5, 0, 0))
		lawn.lay(cover, town, ImageTexture.create_from_image(heights), 0.0, 4.0)
		lawn.update(Vector3(0, 1.7, 0))
		var ratio := await _shaded("%d rows" % rows, Vector3.BACK)
		if rows == 8: reference = ratio
		else: expect(absf(ratio - reference) < 0.03, "Clamping the neighbours changed the light on the same bank")
	lawn.free()


func _red() -> int:
	var image: Image = await _shot()
	var red := 0
	for x in range(0, SIDE.x, 2):
		for y in range(0, SIDE.y, 2):
			var c := image.get_pixel(x, y)
			if c.r > 0.12 and c.r > c.b: red += 1
	return red


func on_the_level(kind: String) -> void:
	var lawn := Lawn.new()
	view.add_child(lawn)
	lawn.setup(plain(), Vector4(-16, -16, 32, 32), {"low": Color.RED, "high": Color.RED, "ground": 0.125}.merged(KINDS[kind]))
	lawn.update(Vector3(0, 1.7, 0))
	_stands(await _measured(func(_x, _z): return 0.125), kind + " on the level", 0.1, 0.4)
	lawn.free()


# The square that goes with the eye ends somewhere, and what it says of its last metre holds for no other.
func past_the_square(kind: String) -> void:
	var lawn := Lawn.new()
	view.add_child(lawn)
	lawn.setup(null, Vector4(0, 0, 1, 1), {"low": Color.RED, "high": Color.RED}.merged(KINDS[kind]))
	var map := Image.create(8, 8, false, Image.FORMAT_RGB8)
	map.fill(Color.WHITE)
	# With no height map the shader's black default must put the feet exactly at level.
	lawn.lay(ImageTexture.create_from_image(map), Vector4(-3, -8, 6, 16), null, 14.0, 0.0)
	lawn.material.set_shader_parameter("weedy", 0.0)
	lawn.update(Vector3(0, 15.7, 0))
	var rows := await _measured(func(_x, _z): return 14.0)
	var inside := 0
	var outside := 0
	var lowest := INF
	for k in rows.size():
		var x := absf((k + 0.5) / 10.0 - SIDE.x / FINE / 2.0)
		if x < 3.0:
			inside += rows[k][2]
			lowest = minf(lowest, rows[k][0])
		elif x > 3.3: outside += rows[k][2]
	expect(inside > 500 and outside == 0, "%s: %d pixels of grass in the square and %d where nothing is known" % [kind, inside, outside])
	expect(absf(lowest) < 0.02, "%s: missing height map moved the lawn by %.3f m" % [kind, lowest])
	lawn.free()


func _ground(height: Callable, plain_tone = null) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 112
	for j in n + 1:
		for i in n + 1:
			var x := i * 0.25 - 14.0
			var z := j * 0.25 - 14.0
			tool.add_vertex(Vector3(x, height.call(x, z), z))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			for k in [a, a + 1, a + n + 2, a, a + n + 2, a + n + 1]: tool.add_index(k)
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	if plain_tone != null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = plain_tone
		node.material_override = mat
	else:
		var mat := ShaderMaterial.new()
		mat.shader = Shader.new()
		mat.shader.code = """shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec3 green : source_color;
varying vec2 at;
void vertex() { at = VERTEX.xz; }
void fragment() {
	float into = min(min(9.0 - abs(at.x), 8.0 - abs(at.y)), abs(at.x - 2.0) - 0.8);
	ALBEDO = mix(vec3(0.33, 0.32, 0.3), green, smoothstep(-0.01, 0.01, into));
	ROUGHNESS = 1.0;
}"""
		mat.set_shader_parameter("green", Color(0.2, 0.28, 0.1).lerp(Color(0.42, 0.5, 0.2), 0.35))
		node.material_override = mat
	view.add_child(node)
	return node


# What a visitor sees, by day with the sun from the side.
func pictures(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 60, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	view.add_child(sun)
	air.background_color = Color(0.62, 0.74, 0.88)
	air.ambient_light_color = Color(0.75, 0.85, 1.0)
	air.ambient_light_energy = 0.55
	air.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	view.msaa_3d = Viewport.MSAA_4X
	view.size = Vector2i(1280, 720)
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 60.0
	var level := func(_x, _z): return 0.125
	for kind: String in KINDS:
		for where in ["hill", "level"]:
			var height: Callable = hills if where == "hill" else level
			ground = _ground(height)
			var lawn: Node3D
			for look in [["walking", Vector3(-3, 1.65, 7.0), Vector3(3.0, 0.0, -2.0)], ["edge", Vector3(0.2, 0.55, 3.0), Vector3(2.2, 0.05, 1.0)], ["down", Vector3(3.6, 1.65, 0.5), Vector3(2.4, 0.0, -0.6)]]:
				var eye: Vector3 = look[1] + Vector3(0, height.call(look[1].x, look[1].z), 0)
				var to: Vector3 = look[2] + Vector3(0, height.call(look[2].x, look[2].z), 0)
				if where == "hill":
					lawn = Turf.new()
					view.add_child(lawn)
					lawn.setup(yard, 64.0, 1.0, height, KINDS[kind])
					lawn.fill(eye)
				else:
					lawn = Lawn.new()
					view.add_child(lawn)
					lawn.setup(plain(), Vector4(-16, -16, 32, 32), KINDS[kind])
					lawn.update(eye)
				camera.look_at_from_position(eye, to)
				var image: Image = await _shot()
				image.save_png(folder.path_join("%s_%s_%s_%s.png" % [where, kind, look[0], RenderingServer.get_current_rendering_method()]))
				lawn.free()
			ground.free()
