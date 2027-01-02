extends SceneTree
## The sky and the light it gives, the same in the full renderer and in the simple one (Compatibility, WebGL 2).
##
##   godot --headless --path . --script tests/anka_sky_compatibility.gd        # the sky looks after itself, and everything that includes it can be read
##   GODOT=... python3 tools/play/draw.py --path . --rendering-method gl_compatibility --script tests/anka_sky_compatibility.gd [-- --pictures OUT]
##
## With a graphics device each sky is drawn behind a white matt ball, and both are held against what lighting/atmosphere.gd reckons, not against a stored picture.
## Every shader that includes lighting/sky.gdshaderinc is then compiled and drawn, as it is written and as display/simple.gd turns it.

const Rig := preload("res://addons/anka_world/lighting/light_rig.gd")
const Simple := preload("res://addons/anka_world/display/simple.gd")
const ENGINE := "res://addons/anka_world/"
const SKY := ENGINE + "lighting/sky.gdshader"
const SHARED := ENGINE + "lighting/sky.gdshaderinc"
const SIZE := Vector2i(320, 200)
## The sun stands to the left, so that the side of the ball that looks right and toward the eye has the light of the sky alone.
const SUN := Vector3(-0.66, 0.75, 0.0)
const SHADED := Vector3(0.82, 0.0, 0.57)
## Where the sky is read, in parts of the picture: clear of the ball and of the sun.
const READ := [Vector2(0.55, 0.06), Vector2(0.9, 0.06), Vector2(0.72, 0.25), Vector2(0.94, 0.4)]
## What a shader needs to be told before it includes the sky.
const WORDS := {"lagoon/still.gdshader": ["ANKA_LAGOON_REFLECT"], "landscape/fields.gdshader": ["ANKA_FC_AIR"], "landscape/villages.gdshader": ["ANKA_FC_AIR"]}
const MUST := ["lagoon/still.gdshader", "weather/sea_mist.gdshader", "landscape/fields.gdshader", "landscape/villages.gdshader", "water/sea.gdshader"]
const BANDS := [0.34, 0.72, 0.5, 0.86, 0.42, 0.64, 0.36, 0.8, 0.55, 0.7, 0.38, 0.6]


class Errors extends Logger:
	var said: Array[String] = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor: bool, kind: int, _traces: Array) -> void:
		if kind != ERROR_TYPE_WARNING: said.append("%s:%d %s %s" % [file, line, code, rationale])


var failed := 0
var errors := Errors.new()
var view: SubViewport
var camera: Camera3D
var world: WorldEnvironment
var out := ""


func expect(ok: bool, what: String) -> void:
	if ok: return
	failed += 1
	push_error(what)


func _initialize() -> void:
	OS.add_logger(errors)
	var drawn := DisplayServer.get_name() != "headless"
	var code := FileAccess.get_file_as_string(SKY)
	for path: String in [SKY, SHARED]:
		var text := FileAccess.get_file_as_string(path)
		expect(Simple.turned(text) == text, path + " would be turned a second time")
	if drawn:
		var args := OS.get_cmdline_user_args()
		if "--pictures" in args: out = args[args.find("--pictures") + 1]
		# Drawn by hand, into a picture of its own: a Mac holds up the frames of a window that nobody sees to one a second.
		RenderingServer.render_loop_enabled = false
		await process_frame
		_stage()
		await curve()
		await skies(code)
	else:
		print("not drawn: headless")
	await everybody(drawn)
	OS.remove_logger(errors)
	if failed == 0: print("ANKA SKY COMPATIBILITY OK", " " + RenderingServer.get_current_rendering_method() if drawn else "")
	quit(1 if failed else 0)


func _stage() -> void:
	view = SubViewport.new()
	view.own_world_3d = true
	view.size = SIZE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	world = WorldEnvironment.new()
	view.add_child(world)
	camera = Camera3D.new()
	camera.fov = 70.0
	view.add_child(camera)
	camera.look_at_from_position(Vector3(0, 1.6, 4.5), Vector3(0, 2.2, 0))
	var white := StandardMaterial3D.new()
	white.roughness = 1.0
	white.metallic_specular = 0.0
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	(ball.mesh as SphereMesh).radius = 1.0
	(ball.mesh as SphereMesh).height = 2.0
	ball.material_override = white
	ball.position.y = 1.0
	view.add_child(ball)


func _shot() -> Image:
	# Once for what has moved to reach the renderer. Then the table of the sky, the sky and the light gathered from it each take a turn.
	await process_frame
	await process_frame
	for i in 10: RenderingServer.force_draw(false)
	return view.get_texture().get_image()


# Of 255, around one place. A dot of 3 by 3, so that noise against banding does not count.
func _seen(image: Image, at: Vector2) -> Vector3:
	var sum := Vector3.ZERO
	for y in 3:
		for x in 3:
			var c := image.get_pixel(clampi(int(at.x) + x - 1, 0, SIZE.x - 1), clampi(int(at.y) + y - 1, 0, SIZE.y - 1))
			sum += Vector3(c.r, c.g, c.b)
	return sum * (255.0 / 9.0)


static func _screen(light: Vector3) -> Vector3:
	var c := Color(light.x, light.y, light.z).clamp(Color(0, 0, 0), Color.WHITE).linear_to_srgb()
	return Vector3(c.r, c.g, c.b) * 255.0


static func _light(seen: Vector3) -> Vector3:
	var c := Color(seen.x, seen.y, seen.z) / 255.0
	c = c.srgb_to_linear()
	return Vector3(c.r, c.g, c.b)


func _off(seen: Vector3, want: Vector3) -> float:
	var d := (seen - want).abs()
	return maxf(d.x, maxf(d.y, d.z))


func _even(body: String) -> Image:
	var shader := Shader.new()
	shader.code = "shader_type sky;\nrender_mode disable_fog;\n#include \"%s\"\nvoid sky() { %s }" % [SHARED, body]
	var material := ShaderMaterial.new()
	material.shader = shader
	var air := Environment.new()
	air.background_mode = Environment.BG_SKY
	air.sky = Sky.new()
	air.sky.sky_material = material
	world.environment = air
	return await _shot()


# An even sky of a known light comes out as that light, and so does a white ball under it. From a night to a bright cloud.
func curve() -> void:
	# Read the unfiltered cubemap itself. The extra conversion for matt surfaces can hide a floor in the black channels.
	# Magnify those two channels so the final screen conversion cannot hide them either. Blue proves the cubemap was read.
	var mirror := await _even("""
		if (AT_CUBEMAP_PASS) {
			COLOR = SKY_OUT(vec3(0.0, 0.000001, 0.2));
		} else {
			COLOR = textureLod(RADIANCE, EYEDIR, 0.0).rgb * vec3(8.0, 8.0, 1.0);
		}
	""")
	var reflected := _seen(mirror, Vector2(40, 30))
	expect(_off(reflected, _screen(Vector3(0.0, 0.000008, 0.2))) <= 2.0, "Black in the sky reflection came out as %s of 255" % reflected.round())
	for light: float in [0.0015, 0.004, 0.02, 0.2, 0.85]:
		var image := await _even("COLOR = SKY_OUT(vec3(%f));" % light)
		var want := _screen(Vector3.ONE * light)
		for row in [["sky", Vector2(40, 30)], ["ball", camera.unproject_position(Vector3(0, 1, 1))]]:
			var seen := _seen(image, row[1])
			expect(_off(seen, want) <= 2.0, "An even %s of %.4f came out as %.0f of 255, not %.0f" % [row[0], light, seen.y, want.y])


func skies(code: String) -> void:
	var low := Vector3(-0.99, 0.09, -0.1)
	for row in [["day", SUN, 0.0], ["overcast", SUN, 1.0], ["dusk", low, 0.0], ["night", Vector3(-0.8, -0.5, 0.0), 0.0]]:
		var pictures := []
		for text: String in [code, Simple.adapt(code)]:
			var shader := Shader.new()
			shader.code = text
			var rig := Rig.new()
			view.add_child(rig)
			# What the sky shows, unchanged by a tone curve. Stars would stand in the way of reading it.
			rig.setup({"tonemap_mode": Environment.TONE_MAPPER_LINEAR, "exposure": Vector2.ONE, "star_energy": 0.0}, shader)
			rig.sun_direction = (row[1] as Vector3).normalized()
			rig.cover = row[2]
			if row[0] == "overcast": rig.set_overcast(_clouds(), Vector3(0.0, 0.0, 0.6366), 0.3)
			world.environment = rig.environment
			rig.update_light()
			rig.update_sky()
			var image: Image = await _shot()
			if pictures.is_empty():
				_held(row[0], rig, image)
				if out: image.save_png(out.path_join("%s_%s.png" % [row[0], RenderingServer.get_current_rendering_method()]))
			pictures.append(image)
			world.environment = null
			rig.free()
		var apart := 0
		var a: PackedByteArray = pictures[0].get_data()
		var b: PackedByteArray = pictures[1].get_data()
		for i in a.size(): apart = maxi(apart, absi(a[i] - b[i]))
		expect(apart <= 1, "%s: the sky is another after Simple.adapt(), by %d of 255" % [row[0], apart])


# Bands round the sky, each of one grey, so that what stands in the middle of one is known to the last number.
static func _clouds() -> ImageTexture:
	var image := Image.create(BANDS.size() * 32, 64, false, Image.FORMAT_RGB8)
	for i in BANDS.size(): image.fill_rect(Rect2i(i * 32, 0, 32, 64), Color(BANDS[i], BANDS[i], BANDS[i]))
	return ImageTexture.create_from_image(image)


# The light from one direction, as sky.gdshaderinc means it and the tested model reckons it.
func _radiance(rig: Rig, dir: Vector3) -> Vector3:
	var above := Vector3(dir.x, maxf(dir.y, 0.0), dir.z).normalized()
	var own := rig.sky_material
	if rig.cover >= 1.0:
		if dir.y < 0.0: return own.get_shader_parameter("anka_ground_radiance")
		var grey := Color(1, 1, 1) * float(BANDS[_band(above)])
		return rig.overcast_light * lerpf(0.86, grey.srgb_to_linear().g / 0.3, smoothstep(-0.02, 0.16, above.y))
	if dir.y < 0.0: return own.get_shader_parameter("anka_ground_radiance")
	var light := rig.model.radiance(above, rig.sun_direction) * float(own.get_shader_parameter("anka_sky_energy"))
	light += rig.model.radiance(above, (rig.profile.moon_direction as Vector3).normalized()) * (own.get_shader_parameter("anka_moon_light") as Vector3)
	return light + (own.get_shader_parameter("anka_night") as Vector3) * (1.0 + 1.6 * exp(-9.0 * above.y))


static func _band(dir: Vector3) -> int:
	return posmod(int(floorf(-atan2(dir.x, dir.z) / TAU * BANDS.size())), BANDS.size())


func _held(what: String, rig: Rig, image: Image) -> void:
	var said := PackedStringArray()
	for part: Vector2 in READ:
		var at := part * Vector2(SIZE)
		var dir := camera.project_ray_normal(at + Vector2(0.5, 0.5))
		# The edge of a band is no place to read.
		if what == "overcast": at = _middle(at)
		dir = camera.project_ray_normal(at.floor() + Vector2(0.5, 0.5))
		var seen := _seen(image, at)
		var want := _screen(_radiance(rig, dir))
		said.append("%.0f,%.0f,%.0f (%.0f,%.0f,%.0f)" % [seen.x, seen.y, seen.z, want.x, want.y, want.z])
		expect(_off(seen, want) <= 4.0, "%s: the sky at %s is %s of 255, not %s" % [what, part, seen.round(), want.round()])
	# What a matt white face gathers, with the share and the even fill that the rig has set.
	var face := SHADED.normalized()
	var sum := Vector3.ZERO
	var weight := 0.0
	for i in 600:
		var y := 1.0 - (i + 0.5) / 300.0
		var dir := Vector3(cos(i * 2.39996) * sqrt(1.0 - y * y), y, sin(i * 2.39996) * sqrt(1.0 - y * y))
		var share := maxf(dir.dot(face), 0.0)
		if share <= 0.0: continue
		sum += _radiance(rig, dir).min(Vector3.ONE) * share
		weight += share
	var air := rig.environment
	var fill := air.ambient_light_color.srgb_to_linear()
	var gathered := (Vector3(fill.r, fill.g, fill.b).lerp(sum / weight, air.ambient_light_sky_contribution)) * air.ambient_light_energy
	var ball := _seen(image, camera.unproject_position(Vector3(0, 1, 0) + face))
	var ratio := Rig.Atmosphere.luminance(_light(ball)) / Rig.Atmosphere.luminance(gathered)
	print("%s: sky seen (reckoned) %s, shade on white %.0f,%.0f,%.0f, %.2f of what is reckoned" % [what, "  ".join(said), ball.x, ball.y, ball.z, ratio])
	# The renderers gather a low sun's sky each in its own rough way (light_rig.gd, `even_sky`). Before the sky was turned this was 0.48 by day and 0.56 at dusk.
	expect(ratio > 0.75 and ratio < 1.3, "%s: the shaded side of a white ball has %.2f of its light" % [what, ratio])


# The middle of the band that is seen there, along the same row.
func _middle(at: Vector2) -> Vector2:
	var here := _band(camera.project_ray_normal(at))
	var from := int(at.x)
	var to := int(at.x)
	while from > 0 and _band(camera.project_ray_normal(Vector2(from - 1, at.y))) == here: from -= 1
	while to < SIZE.x - 1 and _band(camera.project_ray_normal(Vector2(to + 1, at.y))) == here: to += 1
	return Vector2((from + to) / 2, at.y)


# Every shader with the sky in it, through however many files.
func everybody(drawn: bool) -> void:
	var found := {}
	_gather(ENGINE, found)
	var names := found.keys()
	for name: String in MUST: expect(name in names, name + " does not include the sky any more: look for another")
	var pane: MeshInstance3D
	if drawn:
		world.environment = Environment.new()
		pane = MeshInstance3D.new()
		var quad := PlaneMesh.new()
		quad.size = Vector2(6, 6)
		quad.orientation = PlaneMesh.FACE_Z
		pane.mesh = quad
		pane.position = Vector3(0, 1.6, 2)
		view.add_child(pane)
	var count := 0
	for name: String in names:
		var words := ""
		for word: String in WORDS.get(name, []): words += "\n#define " + word
		var code: String = (found[name] as String).replace("shader_type spatial;", "shader_type spatial;" + words)
		# Without a path of its own a shader finds nothing beside it.
		for path in RegEx.create_from_string("#include \"(?!res://)([^\"]+)\"").search_all(code):
			code = code.replace(path.get_string(), "#include \"%s\"" % (ENGINE + name.get_base_dir()).path_join(path.get_string(1)).simplify_path())
		for turned in [false, true]:
			errors.said.clear()
			var shader := Shader.new()
			shader.code = Simple.turned(code) if turned else code
			var material := ShaderMaterial.new()
			material.shader = shader
			var knows := shader.get_shader_uniform_list().map(func(u): return u.name)
			if drawn:
				pane.material_override = material
				await process_frame
				for i in 2: RenderingServer.force_draw(false)
			var said := errors.said.duplicate()
			expect("anka_sky_lut" in knows and said.is_empty(), "%s%s does not compile: %s" % [name, " turned" if turned else "", "; ".join(said)])
			count += 1
	print("%d shaders with the sky in them, %d ways" % [names.size(), count])


func _gather(folder: String, found: Dictionary) -> void:
	for name in DirAccess.get_files_at(folder):
		if name.get_extension() != "gdshader": continue
		var text := FileAccess.get_file_as_string(folder.path_join(name))
		if text.contains("shader_type spatial;") and _has_sky(folder.path_join(name), {}): found[folder.path_join(name).trim_prefix(ENGINE)] = text
	for name in DirAccess.get_directories_at(folder): _gather(folder.path_join(name), found)


func _has_sky(path: String, seen: Dictionary) -> bool:
	if path == SHARED: return true
	if seen.has(path): return false
	seen[path] = true
	for one in RegEx.create_from_string("#include \"([^\"]+)\"").search_all(FileAccess.get_file_as_string(path)):
		var next := one.get_string(1)
		if not next.begins_with("res://"): next = path.get_base_dir().path_join(next).simplify_path()
		if _has_sky(next, seen): return true
	return false
