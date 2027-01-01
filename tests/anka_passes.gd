extends SceneTree
## people/passes.gd on two invented figures: a flat ribbon with two joints, and a stack of shells with eight weights a corner and a channel of its own. Headless for what needs no
## graphics card. With a window and --rendering-method gl_compatibility also the pose that stays without bones.
const Passes := preload("res://addons/anka_world/people/passes.gd")
const Glyphs := preload("res://addons/anka_world/lab/glyphs.gd")
var failed := 0
var held := 0


func check(ok: bool, what: String) -> void:
	held += 1
	if ok: return
	failed += 1
	push_error(what)


func _init() -> void:
	for mode in [Mesh.BLEND_SHAPE_MODE_NORMALIZED, Mesh.BLEND_SHAPE_MODE_RELATIVE]: baking(mode)
	merging()
	telling_apart()
	keeping()
	compressed()
	letters()
	await resting()
	if failed == 0: print("ANKA PASSES OK, %d checks" % held)
	quit(1 if failed else 0)


static func material(tone: Color) -> StandardMaterial3D:
	var out := StandardMaterial3D.new()
	out.albedo_color = tone
	return out


# `rows` of two corners each, up from the ground, with every surface beside the last.
static func figure(mode: int, tones: Array, bones := 4, rows := 9) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.blend_shape_mode = mode
	for shape in ["broad", "bent", "never"]: out.add_blend_shape(shape)
	for s in tones.size():
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var along := PackedFloat32Array()
		var joint := PackedInt32Array()
		var share := PackedFloat32Array()
		var own := PackedFloat32Array()
		var index := PackedInt32Array()
		for r in rows:
			var up := r / float(rows - 1)
			for side in 2:
				points.append(Vector3(0.3 * (side - 0.5) + s, up, 0))
				normals.append(Vector3.BACK)
				along.append_array([1.0, 0.0, 0.0, -1.0])
				for b in bones:
					joint.append(b % 2)
					share.append([1.0 - up, up][b] if b < 2 else 0.0)
				own.append(r + 0.25 * side)
			if r: index.append_array([2 * r - 2, 2 * r - 1, 2 * r, 2 * r, 2 * r - 1, 2 * r + 1])
		a[Mesh.ARRAY_VERTEX] = points
		a[Mesh.ARRAY_NORMAL] = normals
		a[Mesh.ARRAY_TANGENT] = along
		a[Mesh.ARRAY_BONES] = joint
		a[Mesh.ARRAY_WEIGHTS] = share
		a[Mesh.ARRAY_INDEX] = index
		a[Mesh.ARRAY_CUSTOM0] = own
		var shapes := []
		for k in 3:
			var b := []
			b.resize(Mesh.ARRAY_MAX)
			var p := PackedVector3Array()
			var n := PackedVector3Array()
			var t := PackedFloat32Array()
			for i in points.size():
				var by := [Vector3(signf(points[i].x - s) * 0.1, 0, 0), Vector3(0, 0, 0.2 * points[i].y), Vector3(0, 5, 0)][k] as Vector3
				var lean := [Vector3.ZERO, Vector3(0, 0.4, -0.1), Vector3.ZERO][k] as Vector3
				p.append(by if mode == Mesh.BLEND_SHAPE_MODE_RELATIVE else points[i] + by)
				n.append(lean if mode == Mesh.BLEND_SHAPE_MODE_RELATIVE else normals[i] + lean)
				t.append_array([1.0, 0.0, 0.0, -1.0] if k != 1 else [0.8, 0.0, -0.6, -1.0])
			b[Mesh.ARRAY_VERTEX] = p
			b[Mesh.ARRAY_NORMAL] = n
			b[Mesh.ARRAY_TANGENT] = t
			shapes.append(b)
		var flags := Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		if bones == 8: flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, shapes, {}, flags)
		out.surface_set_material(s, tones[s])
		out.surface_set_name(s, "part %d" % s)
	return out


func baking(mode: int) -> void:
	var mesh := figure(mode, [material(Color.RED), material(Color.BLUE)], 8)
	mesh.set_meta("who", "invented")
	var out := Passes.bake(mesh, {"broad": 0.5, "bent": -0.25, "elsewhere": 1.0})
	check(out != mesh and out.get_blend_shape_count() == 0 and out.get_surface_count() == 2, "Shapes are still there")
	check(out.get_meta("who") == "invented" and out.surface_get_name(1) == "part 1" and out.surface_get_material(1) == mesh.surface_get_material(1), "A surface lost what it was")
	for s in 2:
		var was := mesh.surface_get_arrays(s)
		var now := out.surface_get_arrays(s)
		# A mesh keeps directions only, so the normal of a shape is no longer what was given. The renderer adds up what is kept, and so must this.
		var kept := mesh.surface_get_blend_shape_arrays(s)
		var far := 0.0
		var turned := 0.0
		var askew := 0.0
		for i in was[Mesh.ARRAY_VERTEX].size():
			var p: Vector3 = was[Mesh.ARRAY_VERTEX][i]
			var n: Vector3 = was[Mesh.ARRAY_NORMAL][i]
			var own := n if mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED else Vector3.ZERO
			n = (n + 0.5 * (kept[0][Mesh.ARRAY_NORMAL][i] - own) - 0.25 * (kept[1][Mesh.ARRAY_NORMAL][i] - own)).normalized()
			far = maxf(far, now[Mesh.ARRAY_VERTEX][i].distance_to(p + Vector3(signf(p.x - s) * 0.05, 0, -0.05 * p.y)))
			turned = maxf(turned, now[Mesh.ARRAY_NORMAL][i].distance_to(n))
			var t := direction(was[Mesh.ARRAY_TANGENT], i)
			own = t if mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED else Vector3.ZERO
			t = (t + 0.5 * (direction(kept[0][Mesh.ARRAY_TANGENT], i) - own) - 0.25 * (direction(kept[1][Mesh.ARRAY_TANGENT], i) - own)).normalized()
			askew = maxf(askew, direction(now[Mesh.ARRAY_TANGENT], i).distance_to(t) + absf(now[Mesh.ARRAY_TANGENT][i * 4 + 3] + 1.0))
		check(far < 1e-4, "A corner stands %.5f m away from where its shapes put it" % far)
		check(turned < 2e-3, "A normal is turned by %.4f" % turned)
		check(askew < 2e-3, "A tangent is turned by %.4f" % askew)
		check(now[Mesh.ARRAY_BONES] == was[Mesh.ARRAY_BONES] and now[Mesh.ARRAY_WEIGHTS] == was[Mesh.ARRAY_WEIGHTS], "Eight bones a corner did not survive")
		check(now[Mesh.ARRAY_CUSTOM0] == was[Mesh.ARRAY_CUSTOM0], "A channel of its own did not survive")
	check(Passes.bake(mesh, {"bent": -0.25, "broad": 0.5}) == out, "The same figure is made twice")
	check(Passes.bake(mesh, {"broad": 0.6}) != out, "Two figures share one mesh")
	var bare := Passes.bake(mesh, {})
	check(bare.get_blend_shape_count() == 0 and bare.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], "Without weights the mesh changed")
	check(Passes.bake(bare, {"broad": 1.0}) == bare, "A mesh without shapes was copied")


static func direction(tangents: PackedFloat32Array, i: int) -> Vector3:
	return Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2])


func merging() -> void:
	var red := material(Color.RED)
	# The third looks like the first and is another object.
	var mesh := figure(Mesh.BLEND_SHAPE_MODE_NORMALIZED, [red, material(Color.BLUE), material(Color.RED), red], 8)
	var out := Passes.merge(mesh)
	check(out.get_surface_count() == 2 and out.get_blend_shape_count() == 3, "%d surfaces where two look different" % out.get_surface_count())
	check(corners(out) == corners(mesh), "Triangles were lost, moved or given to another material")
	check(Passes.merge(mesh) == out, "Merged twice")
	var first := Passes.merge(mesh, true)
	check(first.get_surface_count() == 3 and first.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], "The first surface was to stay by itself")
	var two := figure(Mesh.BLEND_SHAPE_MODE_NORMALIZED, [red, material(Color.BLUE)])
	check(Passes.merge(two) == two, "There was nothing to merge")


# Every corner of every triangle with its tone, its own channel and where each shape takes it, whatever the order of the surfaces.
static func corners(mesh: ArrayMesh) -> Array:
	var out := []
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var shapes := mesh.surface_get_blend_shape_arrays(s)
		var tone: Color = mesh.surface_get_material(s).albedo_color
		for i: int in a[Mesh.ARRAY_INDEX]:
			out.append(var_to_str([a[Mesh.ARRAY_VERTEX][i], tone, a[Mesh.ARRAY_CUSTOM0][i], a[Mesh.ARRAY_WEIGHTS][i * 8 + 1], shapes.map(func(b): return b[Mesh.ARRAY_VERTEX][i])]))
	out.sort()
	return out


# Nothing is kept for a figure that is gone.
func keeping() -> void:
	check(Passes.live() == 0, "%d meshes outlived their figures" % Passes.live())
	var mesh := figure(Mesh.BLEND_SHAPE_MODE_NORMALIZED, [material(Color.RED)])
	var out := Passes.bake(mesh, {"broad": 1.0})
	check(Passes.live() == 1 and out != null, "A mesh in use is not counted")
	# Merging alone tidies up too.
	for i in 5: Passes.merge(figure(Mesh.BLEND_SHAPE_MODE_NORMALIZED, [material(Color.RED), material(Color.RED)]))
	check(Passes._merged.size() <= 1 and Passes._prepared.size() <= 1, "%d merged meshes and the corners of %d are kept for nobody" % [Passes._merged.size(), Passes._prepared.size()])
	mesh.surface_set_material(0, material(Color.BLUE))
	Passes.clear()
	check(Passes.bake(mesh, {"broad": 1.0}).surface_get_material(0).albedo_color == Color.BLUE, "A mesh that was changed comes back as it was")


# Two surfaces whose materials differ in one thing stay two, whatever that thing is.
func telling_apart() -> void:
	var shader := Shader.new()
	shader.code = "shader_type spatial; uniform float worn = 0.0; uniform sampler2D cloth;"
	var painted := func(worn: float) -> ShaderMaterial:
		var out := ShaderMaterial.new()
		out.shader = shader
		out.set_shader_parameter("worn", worn)
		return out
	var pairs := [[painted.call(0.1), painted.call(0.100001)]]
	for what in {"next_pass": material(Color.BLUE), "render_priority": 1}.keys() + ["blend_mode", "no_depth_test", "texture_filter", "disable_receive_shadows", "emission_energy_multiplier", "roughness"]:
		for make: Callable in [material.bind(Color.RED), painted.bind(0.1)]:
			var one: Material = make.call()
			var two: Material = make.call()
			if not what in two: continue
			two.set(what, material(Color.BLUE) if what == "next_pass" else true if two.get(what) is bool else 1 if two.get(what) is int else 0.5)
			pairs.append([one, two])
	check(pairs.size() == 11, "%d pairs" % pairs.size())
	for pair in pairs: check(Passes.merge(figure(Mesh.BLEND_SHAPE_MODE_NORMALIZED, pair)).get_surface_count() == 2, "Two looks became one: %s" % [pair])
	var fringed := func() -> Material:
		var out: Material = painted.call(0.3)
		out.next_pass = material(Color.BLUE)
		out.resource_name = str(randi())
		return out
	check(Passes.merge(figure(Mesh.BLEND_SHAPE_MODE_NORMALIZED, [fringed.call(), fringed.call()])).get_surface_count() == 1, "One look stayed two")


# Corners that Godot packed tighter. Without shapes they merge, with shapes the mesh comes back as it was.
func compressed() -> void:
	var out := ArrayMesh.new()
	for s in 2:
		var box := BoxMesh.new().get_mesh_arrays()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	check(Passes.merge(out).get_surface_count() == 1, "Two packed boxes were to become one")
	var shaped := ArrayMesh.new()
	shaped.add_blend_shape("broad")
	for s in 2:
		var box := BoxMesh.new().get_mesh_arrays()
		var broad := []
		broad.resize(Mesh.ARRAY_MAX)
		for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT]: broad[slot] = box[slot]
		shaped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box, [broad], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	check(Passes.merge(shaped) == shaped and Passes.bake(shaped, {"broad": 0.5}) == shaped, "A mesh that cannot be read was made anew")


func letters() -> void:
	var folder := OS.get_temp_dir().path_join("anka_glyphs_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder.path_join("left"))
	var write := func(name: String, text: String) -> void: FileAccess.open(folder.path_join(name), FileAccess.WRITE).store_string(text)
	write.call("a.gd", "# \u4e00 in a comment\nvar a := \"plain \\\" \u4e8c\" # '\u4e09'\nvar b := '''many\nlines \u56db'''\n")
	write.call("b.json", JSON.stringify({"rows": [{"said": "\u4e94"}], "n": 3}))
	write.call("left/c.gd", "var c := \"\u516d\"")
	write.call("d.txt", "\"\u4e03\"")
	var font := FontFile.new()
	font.data = ThemeDB.fallback_font.data if ThemeDB.fallback_font is FontFile else PackedByteArray()
	check(font.has_char(0x41), "No font to ask")
	var out := Glyphs.lacking([font], folder, [folder.path_join("left")], "\u4e94")
	check(out.keys() == ["\u4e8c", "\u56db"], "Lacking, it says: %s" % out)
	check(out.get("\u4e8c") == folder.path_join("a.gd"), "It does not say where")
	check(Glyphs.lacking([font], folder).size() == 4, "Without exceptions two more are lacking")
	for name in ["a.gd", "b.json", "left/c.gd", "d.txt", "left"]: DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func resting() -> void:
	var bones := Skeleton3D.new()
	root.add_child(bones)
	for i in 2:
		bones.add_bone("b%d" % i)
		bones.set_bone_rest(i, Transform3D(Basis(), Vector3(0, 0.5 * i, 0)))
	bones.set_bone_parent(1, 0)
	bones.reset_bone_poses()
	var skin := Skin.new()
	for i in 2: skin.add_bind(i, bones.get_bone_global_rest(i).affine_inverse())
	var tones := [material(Color.RED), material(Color.BLUE)]
	var parts: Array[MeshInstance3D] = []
	for i in 3:
		var part := MeshInstance3D.new()
		part.mesh = figure(Mesh.BLEND_SHAPE_MODE_NORMALIZED, tones)
		bones.add_child(part)
		part.skin = skin
		part.skeleton = part.get_path_to(bones)
		part.set_blend_shape_value(0, 0.94)
		part.set_blend_shape_value(1, 0.27)
		parts.append(part)
	var over := material(Color.GREEN)
	parts[1].set_surface_override_material(1, over)
	parts[2].hide()
	var bend := Quaternion(Vector3.FORWARD, 0.8)
	# A pose given before the first frame is set back to rest as the skeleton comes into the tree.
	await process_frame
	bones.set_bone_pose_rotation(1, bend)
	var drawn := DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var rest := Passes.new(bones, parts)
	check(not rest.step() and rest.resting.is_empty(), "The bones had no time to arrive")
	if drawn:
		await process_frame
		await process_frame
		check(not rest.step() and rest.resting.size() == 1, "One part a frame")
		rest.wake()
		as_before(parts, skin, over)
		rest = Passes.new(bones, parts)
		for i in 12:
			if rest.step(): break
			await process_frame
		check(rest.resting.size() == 2, "%d of two parts came to rest" % rest.resting.size())
		for part: MeshInstance3D in rest.resting:
			check(part.skin == null and part.get_blend_shape_count() == 0, "It still moves with its bones")
			for s in 2: check(part.mesh.surface_get_material(s) == tones[s] and part.mesh.surface_get_name(s) == "part %d" % s, "A surface lost its material")
			var was: Array = rest.resting[part].mesh.surface_get_arrays(0)
			var now: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var far := 0.0
			for i in now.size():
				var p: Vector3 = was[Mesh.ARRAY_VERTEX][i]
				var share: float = was[Mesh.ARRAY_WEIGHTS][i * 4 + 1]
				p += Vector3(signf(p.x) * 0.094, 0, 0.054 * p.y)
				var turned := Vector3(0, 0.5, 0) + Basis(bend) * (p - Vector3(0, 0.5, 0))
				far = maxf(far, now[i].distance_to(p.lerp(turned, share)))
			check(far < 1e-3, "It lies %.4f m from where it fell" % far)
		check(parts[1].get_surface_override_material(1) == over, "An override was lost in coming to rest")
	else:
		for i in 7: check(not rest.step(), "The second part was not tried")
		check(rest.step() and rest.resting.is_empty(), "Without a graphics card it has to give up")
	rest.wake()
	as_before(parts, skin, over)
	check(parts[2].skin == skin, "A part that nobody sees was touched")
	# One part is gone while the others lie still. They wake all the same.
	var lying := Passes.new(bones, [])
	var gone := MeshInstance3D.new()
	for part: MeshInstance3D in [gone, parts[0]]: lying.resting[part] = {"mesh": figure(Mesh.BLEND_SHAPE_MODE_NORMALIZED, tones), "skin": skin, "skeleton": NodePath(".."), "weights": {}}
	gone.free()
	parts[0].skin = null
	lying.wake()
	check(parts[0].skin == skin and lying.resting.is_empty(), "It lies for ever beside a part that is gone")
	if drawn: print("ANKA PASSES DRAWN")
	bones.free()


func as_before(parts: Array, skin: Skin, over: Material) -> void:
	check(parts.all(func(p): return p.skin == skin and p.get_node(p.skeleton) == p.get_parent() and p.get_blend_shape_count() == 3), "Bones or shapes did not come back")
	check(parts.all(func(p): return is_equal_approx(p.get_blend_shape_value(0), 0.94) and is_equal_approx(p.get_blend_shape_value(1), 0.27)), "It woke with another face")
	check(parts[1].get_surface_override_material(1) == over and parts[0].get_surface_override_material(1) == null, "It woke in other clothes")
