extends SceneTree
## What a browser build stands on: shaders turned for the simple renderer, many pictures in one, and files that come after the game has begun, from a server that fails at first.

const Simple := preload("res://addons/anka_world/display/simple.gd")
const Stack := preload("res://addons/anka_world/display/stack.gd")
const Ahead := preload("res://addons/anka_world/display/ahead.gd")
const Later := preload("res://addons/anka_world/onward/later.gd")
const Road := preload("res://addons/anka_world/onward/road.gd")
const Stretch := preload("res://addons/anka_world/onward/stretch.gd")
const Pictures := preload("res://addons/anka_world/pictures.gd")
const Ground := preload("res://addons/anka_world/landscape/ground.gd")
const Scanned := preload("res://addons/anka_world/environment/scanned.gd")
const Growth := preload("res://addons/anka_world/planting/growth.gd")
const Heights := preload("res://addons/anka_world/landscape/heights.gd")
var failed := 0


func expect(ok: bool, what: String) -> void:
	if ok: return
	failed += 1
	push_error(what)


func _init() -> void:
	turning()
	stacking()
	pouring()
	tinting()
	shading()
	leaving()
	lighter()
	ahead_coordinator()
	later_clear()
	road_light_helpers()
	road_jump_and_cap()
	streamed_growth()
	staged_floor_and_network()
	courier_pack_chunks()
	await kept_ahead()
	await coming()
	if failed == 0: print("ANKA BROWSER OK")
	quit(1 if failed else 0)


func turning() -> void:
	var wall := """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D paint : source_color, repeat_enable;
uniform sampler2D bumps : hint_normal;
uniform vec3 tint : source_color = vec3(0.5);
vec3 twice(sampler2D of, vec2 at) { return texture(of, at).rgb * 2.0; }
void fragment() {
	if (UV.x > 2.0) { ALBEDO = tint; return; }
	NORMAL_MAP = texture(bumps, UV).rgb;
	ALBEDO = twice(paint, UV * vec2(textureLod(paint, UV, 0.0).r, 1.0)) * tint;
}
"""
	var out := Simple.turned(wall)
	expect(out.contains("anka_to_light(texture(of, at))"), "A function that is only given colours is not turned inside")
	expect(out.contains("anka_to_light(textureLod(paint, UV, 0.0)).r"), "A colour read inside a call is missed")
	expect(out.contains("NORMAL_MAP = texture(bumps, UV).rgb"), "Directions were taken for a colour")
	expect(out.contains("uniform vec3 tint : source_color"), "The colour's own line was touched")
	expect(out.count("anka_to_light(tint)") == 2, "A plain colour is not turned wherever it is used")
	expect(out.count("ALBEDO = anka_to_screen(ALBEDO)") == 2, "One of two ways out is not turned")
	expect(out.find("#include") > out.find("render_mode"), "The help stands before the lines that must come first")
	expect(Simple.turned(out) == out, "Turned twice")
	var sky := "shader_type sky;\nuniform sampler2D deck : source_color;\nvoid sky() {\n\tCOLOR = texture(deck, SKY_COORDS).rgb;\n}\n"
	expect(Simple.turned(sky).contains("COLOR = anka_to_screen(COLOR)") and Simple.turned(sky).contains("anka_to_light(texture(deck, SKY_COORDS))"), "The sky is not turned")
	for own in ["shader_type spatial;\nvoid fragment() {\n\tALBEDO = OUTPUT_IS_SRGB ? vec3(1.0) : vec3(0.5);\n}\n", "shader_type canvas_item;\nuniform vec4 c : source_color;\nvoid fragment() {\n\tCOLOR = c;\n}\n"]:
		expect(Simple.turned(own) == own, "A shader that looks after itself was touched")
	var halves := "shader_type spatial;\n#ifdef FINE\nuniform sampler2D paint : source_color, filter_nearest;\n#else\nuniform sampler2D paint : source_color;\n#endif\nvoid fragment() {\n\tALBEDO = texture(paint, UV).rgb;\n}\n"
	expect(Simple.turned(halves).count("anka_to_light(") == 1, "A picture with two declarations is turned twice")
	# What it writes must be a shader. The headless renderer reads none, so its uniforms are asked of the file it is given.
	# A render_mode in one half of an #if: both halves need the functions, so they stand behind it.
	var ways := "shader_type spatial;\n#if CURRENT_RENDERER == RENDERER_COMPATIBILITY\nrender_mode unshaded;\n#else\n#if 1\nrender_mode blend_mul;\n#endif\n#endif\nvoid fragment() {\n	ALBEDO = vec3(.1);\n}\n"
	out = Simple.turned(ways)
	expect(out.find(Simple.HELP) > out.rfind("#endif") and out.contains("anka_to_screen(ALBEDO)"), "The functions stand in one half of an #if")
	out = Simple.turned(FileAccess.get_file_as_string("res://addons/anka_world/lighting/foot.gdshader"))
	expect(out.find(Simple.HELP) > out.find("#endif"), "The dark at the foot of things does not compile in a browser")
	for self_srgb in ["res://addons/anka_world/lighting/sky.gdshader", "res://addons/anka_world/lighting/sky.gdshaderinc"]:
		var raw := FileAccess.get_file_as_string(self_srgb)
		expect(Simple.turned(raw) == raw, self_srgb + " already handles Compatibility sRGB and must not be double-turned")
	expect(Simple.adapt(wall) == wall or Simple.needed(), "The full renderer was given a turned shader")


func leaving() -> void:
	var away: Node = preload("res://addons/anka_world/interface/away.gd").new()
	var said := []
	away.left.connect(func(): said.append(AudioServer.is_bus_mute(0)))
	away.back.connect(func(): said.append(AudioServer.is_bus_mute(0)))
	for hidden in [false, true, true, false]: away.look(hidden)
	AudioServer.set_bus_mute(0, true)
	for hidden in [true, false]: away.look(hidden)
	expect(said == [true, false, true, true], "A page out of sight is heard, or one that was silent before is loud again: %s" % [said])
	AudioServer.set_bus_mute(0, false)
	away.free()


func pouring() -> void:
	var rows := PackedFloat32Array(range(32))
	var out := Simple.whitened(rows)
	expect(out.size() == 40 and out.slice(0, 12) == rows.slice(0, 12) and out.slice(12, 16) == PackedFloat32Array([1, 1, 1, 1]) and out.slice(16, 20) == rows.slice(12, 16) and out.slice(20, 32) == rows.slice(16, 28) and out.slice(36) == rows.slice(28), "Rows are mixed up when white is put in")
	var was := Simple._needed
	for simple in [true, false]:
		Simple._needed = simple
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_custom_data = true
		many.instance_count = 2
		Simple.pour(many, rows)
		Simple.pour(many, rows)
		expect(many.use_colors == simple and many.instance_count == 2, "Rows with numbers and no colour are given to the simple renderer as they are" if simple else "The full renderer gets colours that nobody asked for")
	Simple._needed = was
	expect(_around("many.use_custom_data = true\nmany.buffer = rows\n") and not _around("many.use_colors = true\nmany.use_custom_data = true\nmany.buffer = rows\n") and not _around("many.use_custom_data = true\nSimple.pour(many, rows)\n"), "The search for ways around pour() is blind")
	for path in _scripts("res://addons/anka_world"):
		expect(not _around(FileAccess.get_file_as_string(path)), path + " fills a MultiMesh that has numbers and no colours without display/simple.gd, pour()")


func tinting() -> void:
	var was := Simple._needed
	var paint := StandardMaterial3D.new()
	paint.roughness = 0.3
	for simple in [true, false]:
		Simple._needed = simple
		paint.vertex_color_use_as_albedo = false
		expect(Simple.tinted(paint) == paint, "A material without colours at its corners was copied")
		paint.vertex_color_use_as_albedo = true
		for how in [BaseMaterial3D.SHADING_MODE_PER_PIXEL, BaseMaterial3D.SHADING_MODE_UNSHADED]:
			paint.shading_mode = how
			var out := Simple.tinted(paint)
			expect((out != paint) == simple, "Colours at corners are left to the simple renderer" if simple else "The full renderer was given a copy")
			if simple: expect(out.get_shader_parameter("vertex_tint") and is_equal_approx(out.get_shader_parameter("roughness"), 0.3) and out.shader.code.contains("ANKA_PLAIN"), "The copy lost something")
	Simple._needed = was


func shading() -> void:
	var was := Simple._needed
	var soft := StandardMaterial3D.new()
	soft.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	soft.albedo_color.a = 0.7
	soft.albedo_texture = picture(16, Color8(16, 8, 18, 200))
	Simple._needed = true
	var out := Simple.shade(soft)
	expect(out is ShaderMaterial and is_equal_approx(out.get_shader_parameter("strength"), 0.7), "A soft dark shade is left as it is")
	soft.albedo_texture = picture(16, Color(0.7, 0.6, 0.2, 0.8))
	expect(Simple.shade(soft) == soft, "A light print was taken for a shade")
	soft.albedo_texture = picture(16, Color8(16, 8, 18, 200))
	Simple._needed = false
	expect(Simple.shade(soft) == soft, "The full renderer was given another shade")
	Simple._needed = was


func _around(text: String) -> bool:
	return text.contains("use_custom_data = true") and not text.contains("use_colors = true") and RegEx.create_from_string("\\.buffer\\s*=[^=]").search(text) != null


func _scripts(folder: String) -> Array:
	var out: Array = Array(DirAccess.get_files_at(folder)).filter(func(f): return f.ends_with(".gd")).map(func(f): return folder.path_join(f))
	for one in DirAccess.get_directories_at(folder): out.append_array(_scripts(folder.path_join(one)))
	return out


func picture(side: int, colour: Color) -> ImageTexture:
	var image := Image.create_empty(side, side, false, Image.FORMAT_RGBA8 if colour.a < 1.0 else Image.FORMAT_RGB8)
	image.fill(colour)
	return ImageTexture.create_from_image(image)


func stacking() -> void:
	var ground := ShaderMaterial.new()
	ground.shader = Shader.new()
	ground.shader.code = "shader_type spatial;\nuniform sampler2D sand : source_color, repeat_enable;\nuniform sampler2D rock : source_color, repeat_enable;\nuniform sampler2D ripples : repeat_enable;\nvoid fragment() {\n\tvec2 at = UV + texture(ripples, UV * 3.0).xy;\n\tALBEDO = texture(sand, at).rgb + textureGrad(rock, (at + texture(rock, at).xy), dFdx(UV), dFdy(UV)).rgb;\n}\n"
	ground.set_shader_parameter("sand", picture(64, Color.RED))
	ground.set_shader_parameter("rock", picture(128, Color.BLUE))
	ground.set_shader_parameter("ripples", picture(32, Color.GREEN))
	expect(Stack.lean(ground, ["sand", "rock"], ["ripples"], 96), "Two colours and one direction do not stack")
	var code := ground.shader.code
	expect(code.contains("texture(anka_stack_colour, vec3( at, 0.0))") and code.contains("textureGrad(anka_stack_colour, vec3( (at + texture(anka_stack_colour, vec3( at, 1.0)).xy), 1.0), dFdx(UV), dFdy(UV))"), "Reads inside reads: " + code)
	expect(code.contains("texture(anka_stack_plain, vec3( UV * 3.0, 0.0))") and code.count("sampler2D ") == 0, "A picture is left: " + code)
	# A second material with see-through layers and no numbers, and one that lacks a picture.
	var leaves := ShaderMaterial.new()
	leaves.shader = Shader.new()
	leaves.shader.code = "shader_type spatial;\nuniform sampler2D near : source_color;\nuniform sampler2D far : source_color;\nvoid fragment() {\n\tALBEDO = textureLod(near, UV, 1.0).rgb;\n\tALPHA = texture(far, UV).a;\n}\n"
	leaves.set_shader_parameter("near", picture(16, Color(0, 1, 0, 0.5)))
	expect(not Stack.lean(leaves, ["near", "far"]), "It stacks a picture that is not there")
	leaves.set_shader_parameter("far", picture(16, Color(1, 1, 0)))
	expect(Stack.lean(leaves, ["near", "far"]), "See-through layers do not stack")
	var one := Stack.layered([picture(16, Color.RED), picture(64, Color(0, 0, 1, 0.5))], 32)
	expect(one.get_layers() == 2 and one.get_width() == 32 and one.get_format() == Image.FORMAT_RGBA8, "The layers have another shape")


# A server of a few lines: the first ask of all is refused, and what it hands out says for which file it was.
var server := TCPServer.new()
var lines := []
var asked := []
var silent := []


## The lighter copies read from beside a model are those that would be made, and those of another model are left alone.
func lighter() -> void:
	const Lighter := preload("res://addons/anka_world/dressing/lighter.gd")
	const Bodywork := preload("res://addons/anka_world/dressing/bodywork.gd")
	var path := "user://body.glb.bin"
	for turns in [48, 64]:
		var ball := SphereMesh.new()
		ball.radial_segments = turns
		ball.rings = 32
		var one := MeshInstance3D.new()
		one.mesh = ArrayMesh.new()
		one.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ball.get_mesh_arrays())
		one.name = "body_paint"
		var top := Node3D.new()
		top.add_child(one)
		one.owner = top
		var state := GLTFState.new()
		var doc := GLTFDocument.new()
		doc.append_from_scene(top, state)
		var bytes := doc.generate_buffer(state)
		top.free()
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(bytes)
		file.close()
		# In the second turn the file beside it is still that of the first.
		expect(Lighter.read(path, bytes).is_empty(), "Copies of a model that is not this one")
		var made := _copies(Bodywork.read(path))
		var again := GLTFState.new()
		GLTFDocument.new().append_from_buffer(bytes, "", again)
		expect(Lighter.write(path, again.get_meshes().map(func(entry): return entry.mesh)), "The copies are not written")
		expect(Lighter.read(path, bytes).size() == 1, "The copies are not read")
		var kept := _copies(Bodywork.read(path))
		# A damaged file is none, and one that does not fit leaves the mesh alone.
		var whole := FileAccess.get_file_as_bytes(Lighter.beside(path))
		var bad := whole.duplicate()
		bad[bad.size() / 2] ^= 255
		for hurt in [bad, whole.slice(0, 40), PackedByteArray()]:
			var into := FileAccess.open(Lighter.beside(path), FileAccess.WRITE)
			into.store_buffer(hurt)
			into.close()
			expect(Lighter.read(path, bytes).is_empty(), "A damaged file of copies is read")
		var into := FileAccess.open(Lighter.beside(path), FileAccess.WRITE)
		into.store_buffer(whole)
		into.close()
		var mesh: ImporterMesh = again.get_meshes()[0].mesh
		for strange in [[7], [[[1.0]]], [[[1.0, PackedInt32Array([0])]]], null]: expect(not Lighter.give(mesh, strange) and mesh.get_surface_count() == 1, "A mesh is lost to %s" % [strange])
		expect(made.size() > 0 and kept == made, "%d copies were kept, and %d are made" % [kept.size(), made.size()])
	DirAccess.remove_absolute(Lighter.beside(path))
	DirAccess.remove_absolute(path)


func _copies(top: Node3D) -> Array:
	var out := []
	for node in top.find_children("*", "MeshInstance3D", true, false):
		var bare: ArrayMesh = node.mesh
		for i in bare.get_surface_count():
			for lod in RenderingServer.mesh_get_surface(bare.get_rid(), i).get("lods", []): out.append([lod.edge_length, lod.index_data])
	top.free()
	return out


func serve() -> void:
	while server.is_connection_available(): lines.append({"to": server.take_connection(), "head": ""})
	for line in lines.duplicate():
		line.to.poll()
		var n: int = line.to.get_available_bytes()
		if n > 0: line.head += line.to.get_string(n)
		if not line.head.contains("\r\n\r\n"): continue
		lines.erase(line)
		var path: String = line.head.get_slice(" ", 1)
		asked.append(path)
		var body := path.to_utf8_buffer()
		if path.contains("large"): body.resize(300000)
		if path.ends_with("crowd.pck"): body = FileAccess.get_file_as_bytes("user://crowd.pck")
		# Another folder than the one that was asked for comes the first time.
		if path.ends_with("choir.pck"):
			var c_try := asked.count(path)
			body = FileAccess.get_file_as_bytes("user://crowd.pck" if (c_try == 1 or c_try == 3) else "user://choir.pck")
		if path.ends_with("pair.pck"):
			var p_try := asked.count(path)
			if p_try == 1:
				line.to.put_data("HTTP/1.1 503 Busy\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".to_utf8_buffer())
				line.to.disconnect_from_host()
				continue
			body = FileAccess.get_file_as_bytes("user://pair.pck")
		# This one is answered with silence the first time.
		if path.contains("silent") and asked.count(path) == 1:
			silent.append(line.to)
			continue
		var good: bool = asked.size() > 1
		line.to.put_data(("HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % ["200 OK" if good else "503 Busy", body.size()]).to_utf8_buffer())
		line.to.put_data(body)
		line.to.disconnect_from_host()


class AheadStub:
	var counts := {}
	var calls := []
	var last_at := ""
	var curtain_events := []

	func at(tag: String) -> void:
		last_at = tag
		calls.append(["at", tag])

	func soon(names: String, urgent: bool) -> void:
		calls.append(["soon", names, urgent])

	func over(names: String) -> void:
		calls.append(["over", names])

	func pending(needed: String) -> int:
		var total := 0
		for name in needed.split(" ", false):
			total += int(counts.get(name, 0))
		calls.append(["pending", needed, total])
		return total

	func curtain(open: bool, first_open: bool) -> void:
		curtain_events.append([open, first_open])


func ahead_coordinator() -> void:
	# Setting 1: Malibu-like driving occasions (drive, dark, rain, foot).
	var stub := AheadStub.new()
	stub.counts = {"dark": 400, "rain": 40, "foot": 12}
	var now := [1000]
	var coord := Ahead.new()
	coord.enabled = true
	coord.bridge = stub
	coord.clock = func(): return now[0]
	# Curtain calls seen() once on the first open, not on later re-opens.
	coord.curtain(false)
	coord.curtain(true)
	coord.curtain(false)
	coord.curtain(true)
	expect(stub.curtain_events == [[false, false], [true, true], [false, false], [true, false]], "curtain() did not fire seen() exactly once: %s" % [stub.curtain_events])
	# Proactive prediction deduplicates background asks, skips base_name, and ignores drops of unasked names.
	coord.predict("drive", ["drive", "dark"], ["rain", "foot"])
	coord.predict("drive", ["dark"], ["rain"])
	expect(stub.calls.filter(func(c): return c[0] == "at") == [["at", "drive"]], "Duplicate at() calls were sent")
	expect(stub.calls.filter(func(c): return c[0] == "soon") == [["soon", "dark", false]], "Unexpected soon() calls: %s" % [stub.calls])
	expect(stub.calls.filter(func(c): return c[0] == "over").is_empty(), "Dropped an unasked occasion")
	# Large abrupt jump (> curtain_over) closes curtain and promotes dark to urgent.
	expect(coord.wait_curtain("dark", false), "Expected curtain wait when 400 dark shaders pending")
	expect(stub.calls.has(["soon", "dark", true]), "wait_curtain did not promote dark to urgent")
	# Once curtain is already shut, it stays shut even below curtain_over until pending reaches 0.
	stub.counts["dark"] = 20
	expect(coord.wait_curtain("dark", true), "Curtain opened before dark reached 0 pending")
	stub.counts["dark"] = 0
	expect(not coord.wait_curtain("dark", true), "Curtain stayed shut after dark became ready")
	# Ready cache avoids redundant pending() calls until drop() invalidates it.
	var before_pending := stub.calls.filter(func(c): return c[0] == "pending").size()
	expect(coord.ready("dark"), "Ready cache did not keep dark ready")
	expect(stub.calls.filter(func(c): return c[0] == "pending").size() == before_pending, "Ready cache still polled bridge")
	coord.drop("dark")
	expect(stub.calls.has(["over", "dark"]), "drop() did not call over()")
	# Two occasions may use exactly the same program. Ending its only active owner also affects the other.
	stub.counts["mist"] = 0
	coord.ask("dark")
	expect(coord.ready("mist"), "The shared program was not ready")
	coord.drop("dark")
	stub.counts["mist"] = 1
	expect(not coord.ready("mist"), "A shared program was still ready after dropping its only active owner")
	stub.counts["dark"] = 10
	expect(not coord.ready("dark"), "drop() did not invalidate ready cache")
	# Small jump (<= curtain_over) does not shut curtain, holds sky values until ready or hold_limit_ms.
	expect(not coord.wait_curtain("rain", false), "Small rain jump should not shut curtain")
	var initial := coord.hold("drive", {"hour": 9.0, "rain": 0.0}, false)
	expect(not initial.held and initial.shown.hour == 9.0, "First hold() call should commit baseline values")
	var held := coord.hold("rain", {"hour": 13.0, "rain": 1.0}, false)
	expect(held.held and held.shown.hour == 9.0 and held.shown.rain == 0.0, "hold() did not keep prior sky values while rain pending")
	# Changing needed key resets the hold timer; advancing past hold_limit_ms releases hold.
	now[0] += 15000
	var held_foot := coord.hold("foot", {"hour": 13.0, "rain": 0.0}, false)
	expect(held_foot.held and held_foot.shown.hour == 9.0, "hold() did not reset timer when needed key changed")
	now[0] += 19999
	expect(coord.hold("foot", {"hour": 13.0, "rain": 0.0}, false).held, "hold() timed out before hold_limit_ms")
	now[0] += 1
	var released := coord.hold("foot", {"hour": 13.0, "rain": 0.0}, false)
	expect(not released.held and released.shown.hour == 13.0, "hold() did not release at hold_limit_ms")

	# Setting 2: Invented alpine/cave place with different base_name, thresholds, and state keys.
	var alpine_stub := AheadStub.new()
	alpine_stub.counts = {"blizzard": 60, "cave": 15}
	var clock2 := [5000]
	var alpine := Ahead.new()
	alpine.enabled = true
	alpine.base_name = "trail"
	alpine.curtain_over = 50
	alpine.hold_limit_ms = 5000
	alpine.bridge = alpine_stub
	alpine.clock = func(): return clock2[0]
	alpine.predict("trail", ["trail", "cave"], [])
	expect(alpine_stub.calls.filter(func(c): return c[0] == "soon") == [["soon", "cave", false]], "Invented base_name was not skipped")
	expect(alpine.wait_curtain("blizzard", false), "Custom curtain_over threshold not honoured")
	clock2[0] += 5000
	expect(not alpine.wait_curtain("blizzard", true) and not alpine.wait_curtain("blizzard", false), "A stalled compiler kept the curtain shut or shut it again")
	expect(not alpine.wait_curtain("cave", false), "Cave below custom curtain_over should not shut curtain")
	alpine.hold("trail", {"snow": 0.0, "fog": 0.1}, false)
	var alpine_held := alpine.hold("cave", {"snow": 0.0, "fog": 0.9}, false)
	expect(alpine_held.held and absf(alpine_held.shown.fog - 0.1) < 1e-6, "Generic dictionary hold failed for invented keys")
	alpine_stub.counts["cave"] = 0
	var alpine_ready := alpine.hold("cave", {"snow": 0.0, "fog": 0.9}, false)
	expect(not alpine_ready.held and absf(alpine_ready.shown.fog - 0.9) < 1e-6, "Hold did not release once invented occasion became ready")
	# Disabled coordinator is a no-op and never holds or shuts the curtain.
	alpine.enabled = false
	alpine_stub.counts["blizzard"] = 999
	expect(not alpine.wait_curtain("blizzard", false) and not alpine.hold("blizzard", {"snow": 1.0}, false).held, "Disabled coordinator should never wait or hold")

	# F2: urgent ask() and drop() work for base_name ("drive") so reload-at-Bixby -> return-to-SM and leave/return both work.
	var ret_stub := AheadStub.new()
	ret_stub.counts = {"drive": 25}
	var ret := Ahead.new()
	ret.enabled = true
	ret.bridge = ret_stub
	# Reload at Bixby: drive was deferred at boot; urgent ask("drive", true) must NOT be suppressed by base_name.
	ret.ask("drive", true)
	expect(ret_stub.calls.has(["soon", "drive", true]), "Urgent ask for base_name 'drive' was suppressed")
	expect(ret.wait_curtain("drive", true), "Curtain did not wait for deferred 'drive'")
	ret_stub.counts["drive"] = 0
	expect(not ret.wait_curtain("drive", true), "Curtain stayed shut after 'drive' finished")
	# Leaving SM releases base_name 'drive' once (no spam on repeat), and returning asks for it again (even non-urgent).
	var fresh_stub := AheadStub.new()
	fresh_stub.counts = {"drive": 0}
	var fresh := Ahead.new()
	fresh.enabled = true
	fresh.bridge = fresh_stub
	fresh.drop("drive")
	fresh.drop("drive")
	expect(fresh_stub.calls.filter(func(c): return c[0] == "over") == [["over", "drive"]], "drop('drive') did not release base_name exactly once: %s" % [fresh_stub.calls])
	fresh_stub.counts["drive"] = 12
	expect(not fresh.ready("drive"), "drop('drive') did not invalidate ready cache")
	fresh.ask("drive", false)
	expect(fresh_stub.calls.has(["soon", "drive", false]), "Re-asking 'drive' after drop() was suppressed")


func later_clear() -> void:
	var dir := OS.get_temp_dir().path_join("atum-clear-test-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir.path_join("sub"))
	var f := FileAccess.open(dir.path_join("sub/data.bin"), FileAccess.WRITE)
	f.store_buffer(PackedByteArray([1, 2, 3, 4]))
	f.close()
	Later.clear_dir(dir)
	expect(not DirAccess.dir_exists_absolute(dir), "Later.clear_dir did not remove disposable staging dir")
	# Stretch.Reader fails cleanly on missing directory without leaking.
	var reader := Stretch.Reader.begin(dir)
	expect(reader.step() and reader.done and reader.result.is_empty(), "Stretch.Reader did not fail cleanly on missing folder")
	# Road.open() recognizes stretches listed in manifest.json even when town/town.json is not local.
	var mroot := OS.get_temp_dir().path_join("atum-manifest-test-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(mroot.path_join("stretches"))
	var rf := FileAccess.open(mroot.path_join("road.json"), FileAccess.WRITE)
	rf.store_string(JSON.stringify([
		{"id": "alpha", "at": [0, 0], "own": [-100, -100, 100, 100], "ends": [3]},
		{"id": "beta", "at": [0, 200], "own": [-100, -100, 100, 100], "ends": [1, 3]},
		{"id": "missing", "at": [0, 400], "own": [-100, -100, 100, 100], "ends": [1]},
	]))
	rf.close()
	var mf := FileAccess.open(mroot.path_join("stretches/manifest.json"), FileAccess.WRITE)
	mf.store_string(JSON.stringify({"alpha": ["town/town.json"], "beta": ["town/town.json"]}))
	mf.close()
	var road := Road.new()
	road.incremental = true
	expect(road.open(mroot.path_join("road.json"), mroot.path_join("stretches")), "Road.open failed with manifest.json")
	expect(road.files_ahead("alpha", 1, 4).size() == road._files("alpha").size() + road._files("beta").size() and road.files_ahead("alpha")[0].begins_with(mroot.path_join("stretches/alpha")), "What lies ahead: %s" % [road.files_ahead("alpha")])
	expect(road.list.size() == 2 and road.list[0].id == "alpha" and road.list[1].id == "beta", "Road.open did not filter manifest stretches: %s" % [road.list])
	expect(not road.ready_stretch("alpha"), "Remote stretch reported ready before staging")
	# A jump interrupts a download. Returning must get a new callback, even if the first request never replied.
	var loader := Later.new()
	road.later = loader
	road.bring("alpha")
	road.bring("beta")
	road.bring("alpha")
	var path := road.folder.path_join("alpha/town/town.json")
	expect(loader.waiting() == 1 and loader._wait.has(path), "A jump left a superseded download alive")
	var reply: Dictionary = loader._wait[path]
	loader._wait.erase(path)
	loader._answer(path, reply, HTTPRequest.RESULT_SUCCESS, 200, "{}".to_utf8_buffer())
	expect(road.ready_stretch("alpha"), "The returning stretch never finished staging")
	# An unreadable neighbour has consumed its staged files. A later jump must be able to fetch it again.
	road._coming = road.row("alpha")
	road._accept_stretch({})
	expect(not road.ready_stretch("alpha") and road.failed_stretch("alpha"), "A rejected remote stretch still reports ready")
	road.bring("alpha")
	expect(loader._wait.has(path) and not road.failed_stretch("alpha"), "Retry did not fetch a fresh stretch")
	if loader._wait.has(path):
		# A town without surveyed land is valid in isolation but cannot start a stretch.
		reply = loader._wait[path]
		loader._wait.erase(path)
		var town := {"version": 1, "kerb": 0.1, "cell": 1, "section": 32, "slope": {}, "sections": []}
		loader._answer(path, reply, HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify(town).to_utf8_buffer())
		expect(not road.start("alpha", Vector3.ZERO) and not road.ready_stretch("alpha"), "An unsuccessful start kept consumed files marked ready")
		road.bring("alpha")
		expect(loader._wait.has(path), "An unsuccessful start could not be retried")
		road._cancel_stage("alpha")
	Later.clear_dir(road._stage_root)
	road.free()
	loader.free()
	Later.clear_dir(mroot)


func road_light_helpers() -> void:
	var root_dir := OS.get_temp_dir().path_join("atum-road-light-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(root_dir)
	# 1. Ground.picture() loads WebP and ATEX packed textures without copying via slice().
	var raw_img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	raw_img.fill(Color(0.2, 0.5, 0.3, 0.8))
	var webp_path := root_dir.path_join("ground.webp")
	raw_img.save_webp(webp_path)
	var webp_tex := Ground.picture(webp_path)
	expect(webp_tex != null and webp_tex.get_width() == 16, "Ground.picture failed on plain WebP")
	var atex := Pictures.encode_image(raw_img, Image.COMPRESS_S3TC)
	expect(Pictures.is_packed(atex), "Pictures.encode_image did not produce ATEX")
	var atex_path := root_dir.path_join("ground.atex")
	var af := FileAccess.open(atex_path, FileAccess.WRITE)
	af.store_buffer(atex)
	af.close()
	var atex_tex := Ground.picture(webp_path)
	expect(atex_tex != null and atex_tex.get_width() == 16, "Ground.picture failed with side-by-side .atex")
	# 2. Scanned deduplicates GPU textures across tints, supports streamed put_bytes/release_raw, and has().
	var scans := Scanned.new()
	scans.rows = {"rock": {"metres": [2.0, 2.0], "files": {"rock_diff.jpg": true, "rock_nor_gl.jpg": true}},
		"wall": {"metres": [1.0, 1.0], "files": {"wall_diff.jpg": true, "wall_nor_gl.jpg": true}}}
	expect(not scans.has("rock"), "Scanned.has should be false before bytes arrive")
	expect(scans.put_bytes("rock", "diff", atex) and scans.put_bytes("rock", "nor_gl", atex), "Scanned.put_bytes failed")
	expect(scans.has("rock"), "Scanned.has should be true after put_bytes")
	var m1 := scans.surface("rock", Color.WHITE)
	var m2 := scans.surface("rock", Color(0.8, 0.9, 1.0))
	expect(m1 != m2 and m1.albedo_texture == m2.albedo_texture and m1.normal_texture == m2.normal_texture, "Scanned did not share GPU textures across tints")
	expect(scans.put_bytes("wall", "diff", atex, true) and scans.put_bytes("wall", "nor_gl", atex, true), "Scanned.put_bytes keep_raw failed")
	expect(scans.has("wall") and scans.image("wall", "diff") != null, "Scanned.image failed on raw bytes")
	scans.release_raw()
	expect(scans.has("wall") and scans._raw.is_empty(), "Scanned.release_raw did not clear raw bytes while keeping known")
	# 3. Growth.open_floor() reads footprint & floor name without growth.bin.
	var gf := FileAccess.open(root_dir.path_join("growth.json"), FileAccess.WRITE)
	gf.store_string(JSON.stringify({"version": 2, "at": [-10.0, -20.0], "step": 2.0, "columns": 8, "rows": 10, "floor": "floor.webp", "file": "missing.bin"}))
	gf.close()
	var g := Growth.new()
	expect(g.open_floor(root_dir.path_join("growth.json")) and g.below == "floor.webp" and g.ground().size.is_equal_approx(Vector2(16, 20)), "Growth.open_floor failed")
	# 4. Stretch.drop_staged_core() drops consumed files while preserving houses/.
	DirAccess.make_dir_recursive_absolute(root_dir.path_join("houses"))
	var hf := FileAccess.open(root_dir.path_join("houses/index.json"), FileAccess.WRITE)
	hf.store_string("{}")
	hf.close()
	Stretch.drop_staged_core(root_dir)
	expect(not FileAccess.file_exists(webp_path) and not FileAccess.file_exists(atex_path) and FileAccess.file_exists(root_dir.path_join("houses/index.json")), "Stretch.drop_staged_core failed")
	# 5. Banded Stretch.picture() converts Heights > 256 rows cleanly.
	var vals := PackedFloat32Array()
	vals.resize(4 * 300)
	for i in vals.size(): vals[i] = float(i % 17) - 5.0
	var h := Heights.new({"cell": 2.0, "x": 0.0, "z": 0.0, "columns": 4, "rows": 300}, vals)
	var bed := Stretch.picture(h)
	expect(bed != null and bed.get_width() == 4 and bed.get_height() == 300, "Banded Stretch.picture failed")
	# 6. Pictures.texture_from_atex_parts() decodes split header+payload without slice() copy.
	var raw_atex := Pictures.encode_image(raw_img, Image.COMPRESS_S3TC, false, false, "", true)
	expect(Pictures.is_packed(raw_atex), "Raw ATEX encode failed")
	var split_tex := Pictures.texture_from_atex_parts(raw_atex.slice(0, Pictures.HEADER_SIZE), raw_atex.slice(Pictures.HEADER_SIZE))
	expect(split_tex != null and split_tex.get_width() == 16 and split_tex.get_height() == 16, "Pictures.texture_from_atex_parts failed")
	# 7. Footing sparse _lay_over() matches ground heights and bridge overrides without copying ground.y.
	const Footing := preload("res://addons/anka_world/streets/footing.gd")
	var foot := Footing.new()
	foot.open_from_bytes({"kerb": 0.1, "cell": 1.0, "section": 32.0, "sections": [], "slope": {"over": "land", "x": 0.0, "z": 0.0, "cell": 2.0, "columns": 4, "rows": 300, "points": [5, 10], "y": [42.5, 99.25]}}, root_dir, PackedByteArray(), PackedByteArray(), h)
	expect(foot._heights.is_empty() and is_equal_approx(foot.base(2.0, 2.0), 42.5) and is_equal_approx(foot.base(0.0, 0.0), vals[0]), "Sparse Footing _lay_over mismatch")
	foot.release_memory()
	# 8. Heights.Decoder budgeted stepping produces identical heights and taken bytes.
	var raw_bytes := PackedByteArray()
	raw_bytes.resize(4 * 4 * 2 + 3 * 3)
	raw_bytes.encode_s16(0, 10)
	for c in range(1, 16): raw_bytes.encode_s16(c * 2, 1)
	raw_bytes[32] = 1
	var comp := raw_bytes.compress(FileAccess.COMPRESSION_DEFLATE)
	var hmeta := {"file": "land.bin", "cell": 2.0, "x": 0.0, "z": 0.0, "columns": 4, "rows": 4, "unit": 0.5, "first": 0.0}
	var dec := Heights.Decoder.begin_bytes(hmeta, comp, Heights)
	while not dec.step(1): pass
	var sync_h := Heights.read_bytes(hmeta, comp)
	expect(dec.result.heights.y == sync_h.heights.y and dec.result.taken == sync_h.taken, "Budgeted Heights.Decoder diverged from read_bytes")
	# 9. Dash._simplify_2d prunes 2D collinear elevation samples while preserving corners and endpoints.
	const Dash := preload("res://addons/anka_world/streets/dash.gd")
	var straight := PackedVector3Array([Vector3(0, 0, 0), Vector3(10, 5, 0), Vector3(20, 12, 0), Vector3(30, 8, 0), Vector3(30, 8, 25)])
	var simp := Dash._simplify_2d(straight, 0.05)
	expect(simp.size() == 3 and simp[0] == Vector2(0, 0) and simp[1] == Vector2(30, 0) and simp[2] == Vector2(30, 25), "Dash._simplify_2d unexpected result: %s" % [simp])
	# 10. Road.max_stretches evicts behind stretch before starting ahead stretch.
	var mroad := Road.new()
	mroad.max_stretches = 2
	mroad.incremental = true
	mroad.fetch = 500.0
	mroad.drop = 5000.0
	mroad.list = [
		{"id": "s0", "at": [0, 0], "own": [-100, -100, 100, 100], "ends": [3]},
		{"id": "s1", "at": [0, 200], "own": [-100, -100, 100, 100], "ends": [1, 3]},
		{"id": "s2", "at": [0, 400], "own": [-100, -100, 100, 100], "ends": [1]},
	]
	mroad._manifest = {"s2": ["town/town.json"]}
	var mock_later := Later.new()
	mroad.later = mock_later
	var st0 := Stretch.new()
	st0.id = "s0"; st0.at = Vector2i(0, 0); st0.own = Rect2(-100, -100, 200, 200)
	var st1 := Stretch.new()
	st1.id = "s1"; st1.at = Vector2i(0, 200); st1.own = Rect2(-100, -100, 200, 200)
	mroad.add_child(st0); mroad.add_child(st1)
	mroad.stretches = {"s0": st0, "s1": st1}
	mroad.here = st1
	mroad.origin = Vector2i(0, 200)
	st0.position = Vector3(0, 0, -200); st1.position = Vector3.ZERO
	# Near s0 (z=-80): s0 is 20m away, s2 is 180m away -> must NOT evict s0 or start s2.
	expect(not mroad._next(Vector3(0, 0, -80)) and mroad.stretches.size() == 2 and mroad._reader == null, "Evicted near behind stretch prematurely")
	# Past midpoint toward s2 (z=+80): s0 is 180m behind, s2 is 20m ahead -> evicts s0 BEFORE reading s2.
	expect(not mroad._next(Vector3(0, 0, 80)) and not mroad.stretches.has("s0") and mroad._reader == null and mroad._evict_wait == 2, "Did not evict behind stretch before starting ahead stretch")
	# Next call after eviction starts s2 cleanly with <= 2 stretches.
	expect(mroad._next(Vector3(0, 0, 80)) and mroad._reader != null and mroad.stretches.size() == 1, "Did not start ahead stretch after evicting behind")
	mroad._reader.cancel()
	mroad._reader = null
	# Heading towards s2 at z=-80, the s0 sheet is still closer now. Prefer s2
	# after the eviction as well, until the driver turns back.
	mroad._manifest.s0 = ["town/town.json"]
	mroad._going = Vector3(0, 0, 8)
	var at := Vector3(0, 0, -80)
	expect(mroad._next(at) and mroad._coming.id == "s2", "A nearer sheet behind us stole the request for the road ahead")
	mroad._cancel_reader()
	var st2 := Stretch.new()
	st2.id = "s2"
	st2.own = st1.own
	st2.position = Vector3(0, 0, 200)
	mroad.add_child(st2)
	mroad.stretches.s2 = st2
	expect(not mroad._next(at) and mroad.stretches.has("s2"), "The prediction evicted its own choice on the next frame")
	mroad._going = -mroad._going
	expect(not mroad._next(at) and not mroad.stretches.has("s2") and mroad._next(at) and mroad._coming.id == "s0", "Reversing did not bring the road back")
	mroad._cancel_reader()
	mroad.free()
	mock_later.free()
	Later.clear_dir(root_dir)


func _make_tiny_stretch(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir.path_join("town"))
	var vals := PackedByteArray()
	vals.resize(4 * 4 * 2 + 3 * 3)
	vals.encode_s16(0, 0)
	var lf := FileAccess.open(dir.path_join("town/land.bin"), FileAccess.WRITE)
	lf.store_buffer(vals.compress(FileAccess.COMPRESSION_DEFLATE))
	lf.close()
	var tf := FileAccess.open(dir.path_join("town/town.json"), FileAccess.WRITE)
	tf.store_string(JSON.stringify({
		"version": 1, "kerb": 0.1, "cell": 2.0, "section": 32.0, "slope": {}, "sections": [],
		"land": {"file": "land.bin", "cell": 2.0, "x": -4.0, "z": -4.0, "columns": 4, "rows": 4, "unit": 0.25, "first": 5.0},
	}))
	tf.close()
	var nf := FileAccess.open(dir.path_join("town/network.json"), FileAccess.WRITE)
	nf.store_string(JSON.stringify({"version": 1, "side": "right", "lanes": []}))
	nf.close()
	var img := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.3, 0.5, 0.3, 1.0))
	img.save_webp(dir.path_join("ground.webp"))


func road_jump_and_cap() -> void:
	# Finding 9: neutral engine defaults (opt-in compression and stretch cap).
	const LandScript := preload("res://addons/anka_world/landscape/land.gd")
	var def_land := LandScript.new()
	var def_road := Road.new()
	expect(not def_land.compress_vertices, "Finding 9: Land.compress_vertices must default to false (opt-in)")
	expect(def_road.max_stretches == 0, "Finding 9: Road.max_stretches must default to 0 (opt-in)")
	def_land.free()
	def_road.free()

	var root_dir := OS.get_temp_dir().path_join("atum-road-jump-%d" % Time.get_ticks_usec())
	var sroot := root_dir.path_join("stretches")
	var remote_src := root_dir.path_join("remote")
	DirAccess.make_dir_recursive_absolute(sroot)
	_make_tiny_stretch(sroot.path_join("alpha"))
	_make_tiny_stretch(remote_src.path_join("beta"))
	_make_tiny_stretch(remote_src.path_join("gamma"))
	_make_tiny_stretch(remote_src.path_join("bad_dest"))
	var bf := FileAccess.open(remote_src.path_join("bad_dest/town/town.json"), FileAccess.WRITE)
	bf.store_string(JSON.stringify({"version": 1, "kerb": 0.1, "cell": 1, "section": 32, "slope": {}, "sections": []}))
	bf.close()
	var rf := FileAccess.open(root_dir.path_join("road.json"), FileAccess.WRITE)
	rf.store_string(JSON.stringify([
		{"id": "alpha", "at": [0, 0], "own": [-100, -100, 100, 100], "ends": [3]},
		{"id": "beta", "at": [0, 200], "own": [-100, -100, 100, 100], "ends": [1, 3]},
		{"id": "gamma", "at": [0, 6000], "own": [-100, -100, 100, 100], "ends": [1]},
		{"id": "bad_dest", "at": [0, 12000], "own": [-100, -100, 100, 100], "ends": [1]},
	]))
	rf.close()
	var core := ["town/town.json", "town/land.bin", "town/network.json", "ground.webp"]
	var mf := FileAccess.open(sroot.path_join("manifest.json"), FileAccess.WRITE)
	mf.store_string(JSON.stringify({"alpha": core, "beta": core, "gamma": core, "bad_dest": core}))
	mf.close()

	var scans := Scanned.new()
	scans.rows = {"flat": {"metres": [2.0, 2.0]}}
	var road := Road.new()
	var loader := Later.new()
	loader.together = 0
	road.later = loader
	road.incremental = true
	road.max_stretches = 2
	road.fetch = 500.0
	road.drop = 1000.0
	road.look = {"scans": scans, "ground": {"plants": "flat", "soil": "flat", "rock": "flat", "cliff": "flat"}}
	root.add_child(road)
	expect(road.open(root_dir.path_join("road.json"), sroot), "road_jump_and_cap: open failed")
	expect(road.start("alpha", Vector3.ZERO, 50.0), "road_jump_and_cap: start alpha failed")

	# Finding 2: follow() starts remote _reader for beta and queues its first later.ask();
	# bring("beta") while follow() is paused must cancel _reader and complete staging.
	road.follow(0.016, Vector3(0, 0, 50))
	road.follow(0.016, Vector3(0, 0, 50))
	expect(road._reader != null and road._reader.is_remote(), "Finding 2 setup: remote reader should be active on beta")
	expect(loader.waiting() > 0, "Finding 2 setup: remote reader queued first request in later")
	road.bring("beta", 0.0)
	var guard := 0
	while not loader._wait.is_empty() and guard < 20:
		guard += 1
		var p: String = loader._wait.keys()[0]
		var row: Dictionary = loader._wait[p]
		loader._wait.erase(p)
		var rel := p.trim_prefix(sroot + "/")
		var bytes := FileAccess.get_file_as_bytes(remote_src.path_join(rel))
		loader._answer(p, row, HTTPRequest.RESULT_SUCCESS, 200, bytes)
	expect(road.ready_stretch("beta"), "Finding 2: bring() on stretch already being fetched by _reader must complete staging")

	# Finding 3: with alpha + beta resident (2 stretches), explicit jump to gamma must stay <= 2 and evict obsolete stretches before fill().
	if road.ready_stretch("beta"):
		expect(road.start("beta", Vector3.ZERO, 50.0), "Finding 3 setup: start beta failed")
		expect(road.stretches.size() == 2, "Finding 3 setup: alpha + beta resident (%d)" % road.stretches.size())
		road.bring("gamma", 0.0)
		expect(road.stretches.size() == 1 and road.stretches.has("beta"), "Finding 3: bring(gamma) must evict non-current neighbour alpha before fetching (%s)" % [road.stretches.keys()])
		guard = 0
		while not loader._wait.is_empty() and guard < 20:
			guard += 1
			var p: String = loader._wait.keys()[0]
			var row: Dictionary = loader._wait[p]
			loader._wait.erase(p)
			var rel := p.trim_prefix(sroot + "/")
			var bytes := FileAccess.get_file_as_bytes(remote_src.path_join(rel))
			loader._answer(p, row, HTTPRequest.RESULT_SUCCESS, 200, bytes)
		expect(road.ready_stretch("gamma"), "Finding 3: gamma staged")
		expect(road.start("gamma", Vector3.ZERO, 50.0), "Finding 3: start gamma failed")
		expect(road.stretches.keys() == ["gamma"], "Finding 3: obsolete stretches must be released on far jump (%s)" % [road.stretches.keys()])

	# Finding 2 cancel cleanup: cancel_bring clears pending staging & requests.
	road.bring("gamma", 0.0)
	if not road.ready_stretch("gamma"):
		expect(loader.waiting() > 0, "Cancel test: gamma requests queued")
	else:
		road._staged.erase("beta")
		if road.stretches.has("beta"): road._leave("beta")
		road.bring("beta", 0.0)
		expect(loader.waiting() > 0, "Cancel test: beta requests queued")
	if road.has_method("cancel_bring"):
		road.cancel_bring()
	expect(loader.waiting() == 0, "Finding 2: cancel_bring must clear pending staging requests")

	road.free()
	loader.free()

	# Finding 1 (P0): one stretch mounted (< max_stretches), neighbour downloading via remote _reader,
	# start() on current stretch must cancel _reader and NOT spin forever in fill().
	var road1 := Road.new()
	var loader1 := Later.new()
	loader1.together = 0
	road1.later = loader1
	road1.incremental = true
	road1.max_stretches = 2
	road1.fetch = 500.0
	road1.drop = 1000.0
	road1.look = {"scans": scans, "ground": {"plants": "flat", "soil": "flat", "rock": "flat", "cliff": "flat"}}
	root.add_child(road1)
	expect(road1.open(root_dir.path_join("road.json"), sroot), "Finding 1 setup: open failed")
	expect(road1.start("alpha", Vector3.ZERO, 50.0), "Finding 1 setup: start alpha failed")
	road1.follow(0.016, Vector3(0, 0, 50))
	road1.follow(0.016, Vector3(0, 0, 50))
	expect(road1.stretches.size() == 1 and road1._reader != null and road1._reader.is_remote(), "Finding 1 setup: 1 stretch + remote reader active on beta")
	expect(road1.start("alpha", Vector3(10, 0, 10), 50.0), "Finding 1: start() on current stretch while remote _reader active must not hang")
	expect(road1._reader == null, "Finding 1: explicit start() must cancel and clear remote _reader")

	# Point B (occupied ground in first 16 m after seam): alpha (here) + beta resident,
	# player stands at z=105 (inside beta.own, < PAST=16 m so cross() keeps here=alpha).
	# bring("gamma") must keep beta (occupied) and evict alpha instead of evicting the ground underfoot.
	road1.bring("beta", 0.0)
	guard = 0
	while not loader1._wait.is_empty() and guard < 20:
		guard += 1
		var p: String = loader1._wait.keys()[0]
		var row: Dictionary = loader1._wait[p]
		loader1._wait.erase(p)
		var rel := p.trim_prefix(sroot + "/")
		var bytes := FileAccess.get_file_as_bytes(remote_src.path_join(rel))
		loader1._answer(p, row, HTTPRequest.RESULT_SUCCESS, 200, bytes)
	expect(road1.ready_stretch("beta"), "Point B setup: beta staged")
	expect(road1.start("beta", Vector3.ZERO, 50.0), "Point B setup: beta mounted")
	expect(road1.start("alpha", Vector3(0, 0, 95), 500.0), "Point B setup: alpha=here with beta resident (%s)" % [road1.stretches.keys()])
	var seam_pos := Vector3(0, 0, 105) # 5 m into beta.own (< PAST = 16 m)
	expect(not road1.cross(seam_pos) and road1.here.id == "alpha" and road1.whose(seam_pos) == road1.stretches.get("beta"), "Point B setup: in 16 m seam band, here=alpha while whose=beta")
	road1.bring("gamma", 0.0)
	expect(road1.stretches.has("beta") and not road1.stretches.has("alpha") and road1.here.id == "beta", "Point B: eviction must keep occupied stretch beta and drop alpha (got stretches=%s here=%s)" % [road1.stretches.keys(), road1.here.id if road1.here else "none"])
	if road1.has_method("cancel_bring"): road1.cancel_bring()

	# Point B straddle case: walker on alpha (z=95) and car on beta (z=105) -> NEITHER occupied stretch may be evicted!
	expect(road1.start("alpha", Vector3(0, 0, 95), 500.0), "Point B straddle setup: alpha + beta resident")
	if road1.has_method("occupy"):
		road1.occupy([Vector3(0, 0, 95), Vector3(0, 0, 105)])
	road1.bring("gamma", 0.0)
	expect(road1.stretches.has("alpha") and road1.stretches.has("beta"), "Point B: when walker and car occupy both stretches, neither may be evicted (%s)" % [road1.stretches.keys()])
	if road1.has_method("cancel_bring"): road1.cancel_bring()

	# Point A engine helper: trim_to_current releases non-current neighbour and cancels readers.
	if road1.has_method("occupy"):
		road1.occupy([Vector3(0, 0, 20)])
	expect(road1.has_method("trim_to_current"), "Point A: Road must provide trim_to_current()")
	if road1.has_method("trim_to_current"):
		road1.call("trim_to_current", [Vector3(0, 0, 20)])
		expect(road1.stretches.keys() == ["alpha"], "Point A: trim_to_current leaves only occupied stretch (%s)" % [road1.stretches.keys()])

	# P1 a: jump to a distant stretch whose download completes but does not validate
	# must leave the current occupied stretch completely intact (heights, plan, footing, drivable)
	# and mark the malformed destination no longer ready.
	road1.bring("bad_dest", 0.0)
	guard = 0
	while not loader1._wait.is_empty() and guard < 20:
		guard += 1
		var p: String = loader1._wait.keys()[0]
		var row: Dictionary = loader1._wait[p]
		loader1._wait.erase(p)
		var rel := p.trim_prefix(sroot + "/")
		var bytes := FileAccess.get_file_as_bytes(remote_src.path_join(rel))
		loader1._answer(p, row, HTTPRequest.RESULT_SUCCESS, 200, bytes)
	expect(road1.ready_stretch("bad_dest"), "P1 a setup: malformed bad_dest downloaded and staged")
	var before_h := road1.height_at(0.0, 0.0)
	expect(not road1.start("bad_dest", Vector3.ZERO, 50.0), "P1 a: start() on malformed destination must return false")
	expect(not road1.ready_stretch("bad_dest"), "P1 a: malformed destination must no longer report ready_stretch()")
	expect(road1.here != null and road1.here.id == "alpha" and road1.stretches.has("alpha"), "P1 a: occupied stretch alpha must remain mounted after failed jump")
	expect(road1.here.land != null and road1.here.land.heights != null, "P1 a: occupied stretch land.heights destroyed by failed jump")
	expect(road1.here.town != null and not road1.here.town.plan.is_empty(), "P1 a: occupied stretch town.plan destroyed by failed jump")
	expect(is_finite(before_h) and absf(road1.height_at(0.0, 0.0) - before_h) < 0.01, "P1 a: cannot drive on occupied stretch after failed jump (h=%s)" % [road1.height_at(0.0, 0.0)])

	road1.free()
	loader1.free()
	Later.clear_dir(root_dir)


## P1 b (staged floor texture in _preloaded_tex, both floor-only & full-plants, .webp & .atex)
## and P2 e (Stretch.take() hands network to town/footing after network.json is consumed, and Town.network() works repeatedly).
func staged_floor_and_network() -> void:
	var root_dir := OS.get_temp_dir().path_join("atum-floor-net-%d" % Time.get_ticks_usec())
	var sroot := root_dir.path_join("stretches")
	var remote_src := root_dir.path_join("remote")
	DirAccess.make_dir_recursive_absolute(sroot)
	var fdir := remote_src.path_join("forest")
	_make_tiny_stretch(fdir)
	# Give forest a real traffic lane so _find_streets() populates _streets from the Network object.
	var nf := FileAccess.open(fdir.path_join("town/network.json"), FileAccess.WRITE)
	nf.store_string(JSON.stringify({"version": 1, "side": "right", "lanes": [
		{"id": 0, "kind": "road", "width": 3.5, "speed": 15.0, "points": [-50.0, 5.0, 0.0, 50.0, 5.0, 0.0], "next": []},
	]}))
	nf.close()
	# Add growth.json + floor.webp (and a minimal growth.bin for full-plants mode).
	var gf := FileAccess.open(fdir.path_join("growth.json"), FileAccess.WRITE)
	gf.store_string(JSON.stringify({
		"version": 2, "at": [-4.0, -4.0], "columns": 2, "rows": 2, "step": 4.0,
		"floor": "floor.webp", "file": "growth.bin", "bytes": 8, "trees": 0, "kinds": [], "scrub": [],
	}))
	gf.close()
	var gbf := FileAccess.open(fdir.path_join("growth.bin"), FileAccess.WRITE)
	var gbuf := PackedByteArray(); gbuf.resize(8)
	gbf.store_buffer(gbuf.compress(FileAccess.COMPRESSION_DEFLATE))
	gbf.close()
	var floor_img := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	floor_img.fill(Color(0.2, 0.3, 0.1, 1.0))
	floor_img.save_webp(fdir.path_join("floor.webp"))
	var floor_bytes := FileAccess.get_file_as_bytes(fdir.path_join("floor.webp"))

	var rf := FileAccess.open(root_dir.path_join("road.json"), FileAccess.WRITE)
	rf.store_string(JSON.stringify([{"id": "forest", "at": [0, 0], "own": [-100, -100, 100, 100], "ends": []}]))
	rf.close()
	var mf := FileAccess.open(sroot.path_join("manifest.json"), FileAccess.WRITE)
	mf.store_string(JSON.stringify({"forest": ["town/town.json", "town/land.bin", "town/network.json", "ground.webp", "growth.json", "floor.webp"]}))
	mf.close()

	var scans := Scanned.new()
	scans.rows = {"flat": {"metres": [2.0, 2.0]}}
	# 1. Floor-only remote staging via road.bring() + road.start() (web path: floor.webp in _staged_textures only, NOT on disk).
	var road := Road.new()
	var loader := Later.new()
	loader.together = 0
	road.later = loader
	road.incremental = true
	road.max_stretches = 2
	road.look = {"scans": scans, "ground": {"plants": "flat", "soil": "flat", "rock": "flat", "cliff": "flat"}}
	root.add_child(road)
	expect(road.open(root_dir.path_join("road.json"), sroot), "P1 b/e setup: road.open failed")
	road.bring("forest", 0.0)
	var guard := 0
	while not loader._wait.is_empty() and guard < 20:
		guard += 1
		var p: String = loader._wait.keys()[0]
		var row: Dictionary = loader._wait[p]
		loader._wait.erase(p)
		var rel := p.trim_prefix(sroot + "/")
		var bytes := FileAccess.get_file_as_bytes(remote_src.path_join(rel))
		loader._answer(p, row, HTTPRequest.RESULT_SUCCESS, 200, bytes)
	expect(road.ready_stretch("forest"), "P1 b/e setup: forest staged")
	expect(road.start("forest", Vector3.ZERO, 50.0), "P1 b/e setup: start forest failed")
	var st: Stretch = road.here
	expect(st.land.material.get_shader_parameter("below") != null, "P1 b: staged floor.webp lost (material 'below' is null)")
	# P2 e: network.json was consumed by consume_staged; town.network() must work repeatedly and footing must find streets.
	expect(not FileAccess.file_exists(st.folder.path_join("town/network.json")), "P2 e setup: staged network.json was consumed")
	expect(st.town.network() == st.net, "P2 e: first town.network() must return stretch.net")
	expect(st.town.network() == st.net, "P2 e: second town.network() must still return stretch.net")
	st.town.footing._streets.clear()
	st.town.footing._find_streets()
	expect(not st.town.footing._streets.is_empty(), "P2 e: footing._find_streets() failed after network.json was consumed")
	# Closed yard: gets_out() must return false when surrounded by walls (returns true if _streets is empty).
	st.town.footing.blocks["yard_n"] = {"at": Vector3(0, 5, 28), "size": Vector3(6, 3, 0.5), "rotation": 0.0}
	st.town.footing.blocks["yard_s"] = {"at": Vector3(0, 5, 32), "size": Vector3(6, 3, 0.5), "rotation": 0.0}
	st.town.footing.blocks["yard_w"] = {"at": Vector3(-2.5, 5, 30), "size": Vector3(0.5, 3, 6), "rotation": 0.0}
	st.town.footing.blocks["yard_e"] = {"at": Vector3(2.5, 5, 30), "size": Vector3(0.5, 3, 6), "rotation": 0.0}
	expect(not st.town.footing.gets_out(Vector3(0, 5, 30), 0.35, 0.4, {}), "P2 e: gets_out() said yes to a closed yard after network.json was consumed")
	road.free()
	loader.free()

	# 2. Full-plants mode (look.has("plants")) with floor.atex in preloaded_tex only (not on disk).
	var full_dir := root_dir.path_join("full_copy")
	_make_tiny_stretch(full_dir)
	var gf2 := FileAccess.open(full_dir.path_join("growth.json"), FileAccess.WRITE)
	gf2.store_string(FileAccess.get_file_as_string(fdir.path_join("growth.json")))
	gf2.close()
	var gbf2 := FileAccess.open(full_dir.path_join("growth.bin"), FileAccess.WRITE)
	gbf2.store_buffer(FileAccess.get_file_as_bytes(fdir.path_join("growth.bin")))
	gbf2.close()
	var pre_tex := {"floor.atex": Pictures.texture_from_bytes(floor_bytes)}
	var r2 := Stretch.Reader.begin(full_dir, {"id": "forest", "at": [0, 0], "own": [-100, -100, 100, 100], "ends": []},
		{"scans": scans, "ground": {"plants": "flat", "soil": "flat", "rock": "flat", "cliff": "flat"}, "plants": {"folder": "", "scrub": [], "trees": []}},
		"", false, pre_tex)
	while not r2.step(0): pass
	expect(r2.result.get("below") != null, "P1 b: full-plants Reader lost preloaded floor.atex (not on disk)")
	Later.clear_dir(root_dir)


## Fake courier for deterministic chunk-boundary & cleanup testing (P3 h) without WebGL/JS.
class FakeCourier extends RefCounted:
	var payloads := {}
	var fail_at_offset := {}
	var released := 0
	var dropped := []
	func ask(_id: int, _url: String, _mode: String) -> void: pass
	func code(id: int) -> int: return 200 if payloads.has(id) else -1
	func come(id: int) -> int: return payloads[id].size() if payloads.has(id) else 0
	func size(id: int) -> int: return payloads[id].size() if payloads.has(id) else 0
	func slice(id: int, a: int, b: int) -> PackedByteArray:
		if fail_at_offset.get(id, -1) == a: return PackedByteArray()
		var buf: PackedByteArray = payloads[id]
		return buf.slice(a, mini(b, buf.size()))
	func release(_buf) -> void: released += 1
	func drop(id: int) -> void: dropped.append(id)


## P3 h: chunked courier pack boundaries (1, 1 MiB, 1 MiB + 1, 2 MiB - 55) + cleanup of rejected/half-written temp files.
func courier_pack_chunks() -> void:
	var fake := FakeCourier.new()
	var tmp_dir := OS.get_temp_dir().path_join("atum-chunk-test-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var sizes := [1, 1 << 20, (1 << 20) + 1, (2 << 20) - 55]
	var helper := Later.new()
	var has_chunk := helper.has_method("_write_courier_pack")
	for idx in sizes.size():
		var sz: int = sizes[idx]
		var src := PackedByteArray()
		src.resize(sz)
		# Put distinct non-repeating markers at start, 1 MiB - 1, 1 MiB, and end.
		src[0] = (0x31 + idx) & 0xFF
		src[sz - 1] = (0xA5 + idx) & 0xFF
		if sz > (1 << 20):
			src[(1 << 20) - 1] = 0x5A
			src[1 << 20] = 0xC3
		elif sz == (1 << 20):
			src[(1 << 20) - 1] = 0x7E
		fake.payloads[idx + 1] = src
		var dst := tmp_dir.path_join("chunk_%d.pck" % sz)
		var wrote: bool = helper.call("_write_courier_pack", fake, idx + 1, dst) if has_chunk else false
		expect(wrote, "P3 h: chunk write failed for size %d" % sz)
		if wrote:
			var got := FileAccess.get_file_as_bytes(dst)
			expect(got == src, "P3 h: chunk boundary mismatch for size %d (got=%d)" % [sz, got.size()])
			DirAccess.remove_absolute(dst)
	# Half-written temp file must be removed immediately when a mid-stream chunk fails.
	var two_mb := PackedByteArray()
	two_mb.resize((1 << 20) + 64)
	two_mb[0] = 0x42
	fake.payloads[99] = two_mb
	fake.fail_at_offset[99] = 1 << 20
	var half_dst := tmp_dir.path_join("half_fail.pck")
	if has_chunk:
		expect(not helper.call("_write_courier_pack", fake, 99, half_dst), "P3 h: mid-stream failure must return false")
		expect(not FileAccess.file_exists(half_dst), "P3 h: half-written temp file stayed on disk after failure")
	helper.free()
	Later.clear_dir(tmp_dir)


class AheadCourier extends RefCounted:
	var asked := []
	var codes := {}
	var dropped := []
	func ask(id: int, url: String, mode: String) -> void: asked.append([id, url, mode])
	func code(id: int) -> int: return codes.get(id, -1)
	func come(_id: int) -> int: return 0
	func peek(_id: int) -> Variant: return null
	func inflated(_id: int) -> bool: return false
	func drop(id: int) -> void: dropped.append(id)


## What lies further on travels into the browser's store: one at a time, after everything that somebody waits for, and again after the line was gone.
func kept_ahead() -> void:
	var later := Later.new()
	var line := AheadCourier.new()
	later._courier = line
	later.from = "parts/"
	root.add_child(later)
	var here := "res://addons/anka_world/onward/later.gd"
	var paths := PackedStringArray([here, "res://far/a.bin", "res://far/b.bin", "res://far/c.bin"])
	later.keep_ahead(paths)
	later.ask("res://near.bin", func(_bytes): return true)
	later._process(0.0)
	later._process(0.0)
	expect(line.asked.size() == 1 and line.asked[0][1].ends_with("near.bin") and line.asked[0][2] == "", "What is wanted now does not go first: %s" % [line.asked])
	later.cancel("res://near.bin")
	later._process(0.0)
	expect(line.asked.size() == 1, "It does not wait until all is calm")
	later._keep_after = 0
	later._process(0.0)
	later._process(0.0)
	expect(line.asked.size() == 2 and line.asked[1][1].ends_with("far/a.bin") and line.asked[1][2] == "keep", "Not one at a time, the nearest first: %s" % [line.asked])
	expect(later.waiting() == 0, "Somebody would wait behind a curtain for what is only kept")
	line.codes[line.asked[1][0]] = 200
	later._process(0.0)
	expect(later.kept(paths) == 1 and line.dropped.has(line.asked[1][0]) and line.asked.size() == 3, "The next does not follow")
	# The line goes. Nothing is asked for at once, and then the same again.
	line.codes[line.asked[2][0]] = 0
	later._process(0.0)
	expect(line.asked.size() == 3 and later.kept(paths) == 1 and later.silent() == 0.0, "It asks without a rest, or says that somebody waits")
	later._keep_after = 0
	later._process(0.0)
	expect(line.asked.size() == 4 and line.asked[3][1].ends_with("far/b.bin"), "It is not asked for again")
	# One that the server does not have holds nobody up.
	line.codes[line.asked[3][0]] = 404
	later._process(0.0)
	expect(line.asked.size() == 5 and line.asked[4][1].ends_with("far/c.bin") and later.kept(paths) == 1, "A missing one holds up the rest")
	line.codes[line.asked[4][0]] = 200
	later._process(0.0)
	later.keep_ahead(paths)
	later._process(0.0)
	expect(line.asked.size() == 5 and later.kept(paths) == 2, "What is there is fetched again")
	# One that says nothing is given up.
	later.patience = 0.0
	later.keep_ahead(PackedStringArray(["res://far/d.bin"]))
	later._process(0.0)
	await create_timer(0.01).timeout
	later._process(0.0)
	expect(line.dropped.has(line.asked[-1][0]) and later._keeping.is_empty(), "A silent one is waited for without end")
	later.free()


func coming() -> void:
	expect(server.listen(0, "127.0.0.1") == OK, "No port")
	var later := Later.new()
	later.from = "http://127.0.0.1:%d/parts" % server.get_local_port()
	later.together = 1
	root.add_child(later)
	await process_frame
	# Eviction must release pending section requests before another town asks for the same paths.
	var town := preload("res://addons/anka_world/streets/town.gd").new()
	root.add_child(town)
	town.later = later
	town.folder = "res://missing"
	town._rows = {"cell": {"low": [0, 0, 0], "high": [1, 1, 1]}}
	town.follow(Vector3.ZERO)
	expect(later.waiting() == 1, "The section was never requested")
	town.free()
	expect(later.waiting() == 0, "A freed town still owns a section request")
	later.cancel("res://missing/cell.glb.bin")
	# Whoever turns back lets go of a whole folder.
	later.bring("res://missing_folder", func(): pass, 5.0)
	expect(later.waiting() == 1, "The folder was never requested")
	later.leave("res://missing_folder")
	expect(later.waiting() == 0 and not Later.whole("res://missing_folder"), "A folder that nobody comes for is still fetched")
	var come := {}
	# What lies in the game is there at once, without a word to the server.
	later.ask("res://addons/anka_world/onward/later.gd", func(bytes): come.here = bytes.size())
	expect(come.get("here", 0) > 100 and later.waiting() == 0, "A file of the game does not come at once")
	later.ask("res://data/far away.bin", func(bytes): come.far = bytes, 900.0)
	later.ask("res://data/large.bin", func(bytes): come.large = bytes, 500.0)
	later.ask("res://data/near.bin", func(bytes): come.near = bytes, 10.0)
	# Asked again from nearer by: it goes first now, and comes once.
	later.ask("res://data/far away.bin", func(_bytes): come.twice = true, 1.0)
	var since := Time.get_ticks_msec()
	while come.size() < 4 and Time.get_ticks_msec() - since < 20000:
		serve()
		await process_frame
	expect(come.get("far", PackedByteArray()).get_string_from_utf8() == "/parts/data/far%20away.bin", "The refused one did not come: %s" % [asked])
	expect(come.get("large", PackedByteArray()).size() == 300000, "The large one is not whole")
	expect(asked.slice(0, 3) == ["/parts/data/far%20away.bin", "/parts/data/near.bin", "/parts/data/large.bin"], "Not the nearest first: %s" % [asked])
	expect(not come.has("twice") and later.waiting() == 0 and later.failed == 1, "Counted wrongly")
	# One that is not what it should be, and one that never says a word.
	later.patience = 0.5
	var looks := [0]
	later.ask("res://data/half.bin", func(bytes):
		looks[0] += 1
		if looks[0] == 1: return false
		come.half = bytes
		return true)
	later.ask("res://data/silent.bin", func(bytes): come.silent = bytes)
	since = Time.get_ticks_msec()
	while not (come.has("half") and come.has("silent")) and Time.get_ticks_msec() - since < 15000:
		serve()
		await process_frame
	expect(come.has("half") and looks[0] == 2 and asked.count("/parts/data/half.bin") == 2, "What was refused is not fetched again")
	expect(come.has("silent") and later.failed == 3 and later.waiting() == 0, "It waits for ever for a server that says nothing")
	# A folder that comes as one file, and one that is there already.
	var parcel := PCKPacker.new()
	var word := FileAccess.open("user://crowd.txt", FileAccess.WRITE)
	word.store_string("hello")
	word.close()
	parcel.pck_start("user://crowd.pck")
	parcel.add_file("res://data/crowd/one/who.txt", "user://crowd.txt")
	parcel.flush()
	later.bring("res://addons/anka_world/onward", func(): come.there = true)
	expect(come.has("there") and later.waiting() == 0, "A folder of the game does not come at once")
	later.bring("res://data/crowd", func(): come.crowd = [DirAccess.get_directories_at("res://data/crowd"), FileAccess.get_file_as_string("res://data/crowd/one/who.txt")])
	since = Time.get_ticks_msec()
	while not come.has("crowd") and Time.get_ticks_msec() - since < 15000:
		serve()
		await process_frame
	expect(come.get("crowd", []) == [PackedStringArray(["one"]), "hello"], "A parcel does not lie where its folder was: %s" % [come.get("crowd")])
	# A folder of which a part was there from the start.
	word = FileAccess.open("user://crowd.txt", FileAccess.WRITE)
	word.store_string("music")
	word.close()
	parcel.pck_start("user://crowd.pck")
	parcel.add_file("res://data/crowd/one/song.txt", "user://crowd.txt")
	parcel.flush()
	later.bring("res://data/crowd", func(): come.song = FileAccess.get_file_as_string("res://data/crowd/one/song.txt"), 0.0, "one/song.txt")
	expect(not come.has("song"), "A folder without its proof is taken for whole")
	since = Time.get_ticks_msec()
	while not come.has("song") and Time.get_ticks_msec() - since < 15000:
		serve()
		await process_frame
	expect(come.get("song") == "music" and FileAccess.get_file_as_string("res://data/crowd/one/who.txt") == "hello", "A second parcel overwrote the first parcel's bytes")
	parcel.pck_start("user://choir.pck")
	parcel.add_file("res://data/choir/one/who.txt", "user://crowd.txt")
	parcel.flush()
	later.bring("res://data/choir", func(): come.choir = DirAccess.get_directories_at("res://data/choir"))
	since = Time.get_ticks_msec()
	while not come.has("choir") and Time.get_ticks_msec() - since < 15000:
		serve()
		await process_frame
	expect(come.get("choir") == PackedStringArray(["one"]) and asked.count("/parts/data/choir.pck") == 2, "A parcel without the folder is taken for it")
	Later.drop_pack("res://data/choir")
	# P2 c: after drop_pack(), whole() with ANY proof (even one never asked before) must be false,
	# AND a replacement parcel with wrong contents (try 3 serves crowd.pck) must be rejected and retried!
	expect(not Later.whole("res://data/choir") and not Later.whole("res://data/choir", "one/who.txt"), "P2 c: discarded parcel still reports whole() for an unasked proof")
	later.bring("res://data/choir", func(): come.again = true)
	expect(not come.has("again"), "A discarded parcel is reported ready on return")
	since = Time.get_ticks_msec()
	while not come.has("again") and Time.get_ticks_msec() - since < 15000:
		serve()
		await process_frame
	expect(asked.count("/parts/data/choir.pck") == 4 and come.has("again") and FileAccess.get_file_as_string("res://data/choir/one/who.txt") == "music", "P2 c: wrong replacement parcel was accepted after drop (asks=%d)" % asked.count("/parts/data/choir.pck"))
	# P2 f: multiple callers of bring() on the same folder (queued, in-flight, and across a failed try) must ALL get called.
	var pair_a := FileAccess.open("user://pair_a.txt", FileAccess.WRITE); pair_a.store_string("A"); pair_a.close()
	var pair_b := FileAccess.open("user://pair_b.txt", FileAccess.WRITE); pair_b.store_string("B"); pair_b.close()
	parcel.pck_start("user://pair.pck")
	parcel.add_file("res://data/pair/a.txt", "user://pair_a.txt")
	parcel.add_file("res://data/pair/b.txt", "user://pair_b.txt")
	parcel.flush()
	var pair_hits := [0, 0, 0]
	later.bring("res://data/pair", func(): pair_hits[0] += 1, 10.0, "a.txt")
	later.bring("res://data/pair", func(): pair_hits[1] += 1, 5.0, "b.txt")
	await process_frame # first request is now in flight (or retrying after 503)
	later.bring("res://data/pair", func(): pair_hits[2] += 1, 1.0, "a.txt")
	since = Time.get_ticks_msec()
	while (pair_hits[0] == 0 or pair_hits[1] == 0 or pair_hits[2] == 0) and Time.get_ticks_msec() - since < 15000:
		for row in later._wait.values(): row.not_before = 0
		serve()
		await process_frame
	expect(pair_hits == [1, 1, 1], "P2 f: all bring() callers must receive callbacks across queue/in-flight/retry (got %s)" % [pair_hits])
	# P3 h: rejected parcel temp file must be removed immediately.
	later.bring("res://data/bad_pack", func(): pass, 0.0)
	since = Time.get_ticks_msec()
	var saw_bad := false
	while Time.get_ticks_msec() - since < 5000:
		serve()
		await process_frame
		if asked.count("/parts/data/bad_pack.pck") >= 1 and later.failed > 0:
			saw_bad = true
			break
	var leftover := Array(DirAccess.get_files_at(OS.get_temp_dir())).filter(func(n): return n.begins_with("bad_pack-") and n.ends_with(".pck"))
	expect(saw_bad and leftover.is_empty(), "P3 h: rejected parcel temp file stayed on disk (%s)" % [leftover])
	later.cancel("res://data/bad_pack.pck")
	# Cancel removes queued or in-flight requests cleanly.
	var cancelled_called := [false]
	later.ask("res://data/never.bin", func(_bytes): cancelled_called[0] = true)
	later.cancel("res://data/never.bin")
	expect(later.waiting() == 0 and not cancelled_called[0], "Later.cancel did not drop request")
	# Nobody there at all.
	expect(later.silent() == 0.0, "Silent, though nothing is wanted")
	var tries := later.failed
	server.stop()
	expect(not later.trouble(), "Trouble without any")
	later.ask("res://data/gone.bin", func(_bytes): pass)
	for i in 3:
		since = Time.get_ticks_msec()
		while later.failed <= tries + i and Time.get_ticks_msec() - since < 15000: await process_frame
		for row in later._wait.values(): row.not_before = 0
	expect(later.trouble() and later.waiting() == 1, "Three failures are not called trouble")
	expect(later.silent() > 0.0, "No line, and nobody is told")
	later._hear()
	expect(later.silent() == 0.0, "Something came, and it is still called silent")
	later.queue_free()


# What the loader waits for is answered out of a folder, as a server would.
func _answer_all(loader: Later, here: String, there: String) -> int:
	var answered := 0
	while not loader._wait.is_empty() and answered < 40:
		answered += 1
		var p: String = loader._wait.keys()[0]
		var row: Dictionary = loader._wait[p]
		loader._wait.erase(p)
		loader._answer(p, row, HTTPRequest.RESULT_SUCCESS, 200, FileAccess.get_file_as_bytes(there.path_join(p.trim_prefix(here + "/"))))
	return answered


# A stretch that has come without what grows on it (as one that streams in piece by piece does) gets its plants and its roadside afterwards, where plants are wanted;
# one that has gone meanwhile gets nothing, and without plants nobody asks.
func streamed_growth() -> void:
	const Roadside := preload("res://addons/anka_world/streets/roadside.gd")
	var root_dir := OS.get_temp_dir().path_join("atum-road-grow-%d" % Time.get_ticks_usec())
	var sroot := root_dir.path_join("stretches")
	var remote_src := root_dir.path_join("remote")
	DirAccess.make_dir_recursive_absolute(sroot)
	_make_tiny_stretch(sroot.path_join("alpha"))
	_make_tiny_stretch(remote_src.path_join("beta"))
	# A survey of two by two cells with one tree, and a sheet with one rail of three spans.
	var raw := PackedByteArray()
	raw.resize(4 + 4 + 24)
	for i in 4: raw[i] = 50
	for i in 6: raw.encode_float(8 + i * 4, [1.0, 1.0, 9.0, 2.0, 0.0, 0.5][i])
	var gf := FileAccess.open(remote_src.path_join("beta/growth.bin"), FileAccess.WRITE)
	gf.store_buffer(raw.compress(FileAccess.COMPRESSION_DEFLATE))
	gf.close()
	gf = FileAccess.open(remote_src.path_join("beta/growth.json"), FileAccess.WRITE)
	gf.store_string(JSON.stringify({"version": 2, "file": "growth.bin", "bytes": raw.size(), "columns": 2, "rows": 2, "at": [0, 0], "step": 2.0, "trees": 1, "kinds": ["pine"], "scrub": ["sage"]}))
	gf.close()
	gf = FileAccess.open(remote_src.path_join("beta/roadside.json"), FileAccess.WRITE)
	gf.store_string(JSON.stringify({"version": 1, "rails": [{"points": [-3, 5, -3, -1, 5, -3, 1, 5, -3, 3, 5, -3]}], "edges": [], "posts": []}))
	gf.close()
	var rf := FileAccess.open(root_dir.path_join("road.json"), FileAccess.WRITE)
	rf.store_string(JSON.stringify([
		{"id": "alpha", "at": [0, 0], "own": [-100, -100, 100, 100], "ends": [3]},
		{"id": "beta", "at": [0, 200], "own": [-100, -100, 100, 100], "ends": [1]},
	]))
	rf.close()
	var core := ["town/town.json", "town/land.bin", "town/network.json", "ground.webp"]
	var mf := FileAccess.open(sroot.path_join("manifest.json"), FileAccess.WRITE)
	mf.store_string(JSON.stringify({"alpha": core, "beta": core}))
	mf.close()
	var scans := Scanned.new()
	scans.rows = {"flat": {"metres": [2.0, 2.0]}}
	var road := Road.new()
	var loader := Later.new()
	loader.together = 0
	road.later = loader
	road.look = {"scans": scans, "ground": {"plants": "flat", "soil": "flat", "rock": "flat", "cliff": "flat"}}
	root.add_child(road)
	expect(road.open(root_dir.path_join("road.json"), sroot) and road.start("alpha", Vector3.ZERO, 50.0), "streamed_growth: the road does not open")
	# A player can jump to the very neighbour that is arriving ahead of the car.
	# No old request may hold one of its staging paths.
	var whole_manifest := core + ["growth.json", "growth.bin", "roadside.json"]
	road._manifest.beta = whole_manifest
	road.incremental = true
	road.look.plants = {}
	Roadside.along(road, {})
	for attempt in 2:
		expect(road._next(Vector3.ZERO, 400.0), "The next sheet should be requested again")
		expect(loader._wait.has(sroot.path_join("beta/growth.json")) and loader._wait.has(sroot.path_join("beta/roadside.json")), "Early survey or verge request missing")
		if attempt == 0:
			road._cancel_reader()
			expect(loader.waiting() == 0 and not road._survey_asked.has("beta"), "A cancelled neighbour kept files in flight")
		else:
			road.bring("beta")
			_answer_all(loader, sroot, remote_src)
			expect(road.ready_stretch("beta"), "An early request blocked the jump to the same stretch")
			road.cancel_bring()
			Later.clear_dir(road._stage_root.path_join("beta"))
			road._staged.clear()
			road._staged_textures.clear()
	road.look.erase("plants")
	road._manifest.beta = core
	road.bring("beta", 0.0)
	_answer_all(loader, sroot, remote_src)
	expect(road.ready_stretch("beta") and road.start("beta", Vector3.ZERO, 50.0), "streamed_growth: beta does not come")
	var beta = road.stretches.get("beta")
	expect(beta != null and beta.growth == null, "streamed_growth: beta came bare")
	# Now the server has more for it, as for a stretch that streams in.
	road._manifest.beta = whole_manifest
	expect(road.brings("beta", "roadside.json") and not road.brings("alpha", "roadside.json") and not road.brings("beta", "falls.json"), "streamed_growth: brings() tells what travels")
	road._grow_later(beta)
	expect(loader.waiting() == 0, "streamed_growth: without plants nobody asks for growth")
	road.look.plants = {}
	road._grow_later(beta)
	# The courier can supply already inflated data. A short answer must leave the request
	# with Later so it retries even when the owning stretch is already in view.
	var json_path := sroot.path_join("beta/growth.json")
	var bin_path := sroot.path_join("beta/growth.bin")
	var answer: Dictionary = loader._wait[json_path]
	loader._wait.erase(json_path)
	loader._answer(json_path, answer, HTTPRequest.RESULT_SUCCESS, 200, FileAccess.get_file_as_bytes(remote_src.path_join("beta/growth.json")))
	answer = loader._wait[bin_path]
	loader._wait.erase(bin_path)
	var before_bad: int = loader.failed
	loader._answer(bin_path, answer, HTTPRequest.RESULT_SUCCESS, 200, raw.slice(0, 7), true)
	expect(loader.failed == before_bad + 1 and loader._wait.has(bin_path) and road._survey_asked.has("beta"), "streamed_growth: a short survey gets another chance")
	expect(_answer_all(loader, sroot, remote_src) == 1, "streamed_growth: only growth.bin needs asking again")
	# The survey is sorted and handed over among the road's bits, some in each frame.
	expect(beta.growth == null and not road.bits.empty(), "streamed_growth: the survey holds no frame up")
	# Nothing is planted over ground that is not drawn yet.
	beta.land.fill(Vector3.ZERO)
	var whole: Array = beta.land._left.duplicate()
	beta.land._left = [Vector2i.ZERO] as Array[Vector2i]
	road.follow(0.016, Vector3.ZERO)
	expect(road.bits.empty() and beta.growth == null, "streamed_growth: a small survey is done in one frame, and waits for its ground")
	beta.land._left.assign(whole)
	# The piece that was asked for meanwhile is built on another thread.
	for turn in 400:
		road.follow(0.016, Vector3.ZERO)
		if beta.growth != null: break
		OS.delay_msec(5)
	expect(beta.growth != null and beta.growth.count == 1 and beta.growth.trees(Rect2(-64, -64, 128, 128)).size() == 8, "streamed_growth: the plants of beta are there")
	expect(road.grown.parts.size() == 1, "streamed_growth: and the road knows them: %d" % road.grown.parts.size())
	# The same survey serves shrubs and distant trees. A missing patch at the
	# observer holds back both, one a few hundred metres away only the trees.
	const Thicket := preload("res://addons/anka_world/planting/thicket.gd")
	var shrubs := Thicket.new()
	var trees := Thicket.new()
	shrubs.profile = {"far": 300.0, "tile": 48.0}
	trees.profile = {"far": 1200.0, "tile": 192.0}
	road._planted.assign([shrubs, trees])
	beta.land.fill(Vector3.ZERO)
	beta.land._left = [Vector2i.ZERO] as Array[Vector2i]
	road._grown_waiting.append([beta, "beta", beta.growth, beta.folder])
	beta.growth = null
	road._plant_grown(Vector3.ZERO)
	expect(shrubs._from == null and trees._from == null, "Plants appear over a local gap")
	road._plant_grown(Vector3(-220, 0, 0))
	expect(shrubs._from != null and shrubs._from.parts.size() == 1 and trees._from == null, "A distant gap should delay only the trees")
	beta.land._left.clear()
	road._plant_grown(Vector3(-220, 0, 0))
	expect(trees._from != null and trees._from.parts.size() == 1 and beta.growth != null and road._early.is_empty(), "The trees never caught up")
	road._planted.clear()
	shrubs.free()
	trees.free()
	road._grow_later(beta)
	expect(loader.waiting() == 0, "streamed_growth: nobody asks twice")
	# Its roadside comes the same way, once.
	road.came.emit(beta)
	expect(not beta.has_node("Roadside") and _answer_all(loader, sroot, remote_src) == 1, "streamed_growth: the sheet is asked for")
	var side = beta.get_node_or_null("Roadside")
	if side != null:
		side.drawn = func(_places): return false
		side.more()
		expect(side.waiting and side.laid.rail == 0.0, "A single rail went up before its ground")
		side.drawn = func(_places): return true
	road.bits.all()
	expect(side != null and side.laid.rail > 5.0, "streamed_growth: the roadside of beta is laid: %s" % [side.laid if side else "none"])
	# One that leaves before the answer gets nothing, and nothing breaks.
	beta.growth = null
	road._survey_asked.erase("beta")
	road._grow_later(beta)
	expect(loader.waiting() > 0, "No survey was in flight when leaving")
	road.start("alpha", Vector3.ZERO, 50.0)
	road._leave("beta")
	expect(loader.waiting() == 0, "Leaving a stretch kept its optional downloads alive")
	_answer_all(loader, sroot, remote_src)
	expect(not road.stretches.has("beta") and road.grown.parts.is_empty(), "streamed_growth: a stretch that left stays gone")
	road.free()
	loader.free()
	Later.clear_dir(root_dir)
