extends SceneTree
## Plants without a graphics device, on what tests/planting.py made in the folder that follows `--`: shaders are read and books are kept.

const Grove := preload("res://addons/anka_world/planting/grove.gd")
const Lawn := preload("res://addons/anka_world/planting/lawn.gd")
const Thicket := preload("res://addons/anka_world/planting/thicket.gd")
const Bits := preload("res://addons/anka_world/display/bits.gd")
var failed := 0


class PausedThicket extends Thicket:
	func _grow_some(_spend: float) -> void: pass


func expect(ok: bool, what: String) -> void:
	if ok: return
	failed += 1
	push_error(what)


func _initialize() -> void:
	var folder: String = OS.get_cmdline_user_args()[0].path_join("planting")
	grove(folder)
	shapes()
	elsewhere(folder)
	few(folder)
	toned(folder)
	# Only then is anything in the tree.
	await process_frame
	await rehearsed(folder)
	thicket_bits_exit(folder)
	relist_during_growth(folder)
	if failed == 0: print("ANKA PLANTING OK")
	quit(1 if failed else 0)


func relist_during_growth(folder: String) -> void:
	var patch := PausedThicket.new()
	root.add_child(patch)
	for shift in [Vector2.ZERO, Vector2(534, -128)]:
		expect(patch.open(folder.path_join("plants"), {"tile": 96.0, "far": 200.0}), "Test planting could not open")
		patch._grid = shift
		var eye := Vector3(shift.x + 2, 1, shift.y + 5)
		patch._ask(eye, 1.0)
		expect(patch._queue.has(Vector2i.ZERO), "Missing nearby tile")
		patch._slow = {"key": Vector2i.ZERO}
		patch._ask(eye + Vector3(28, 0, 0), 1.0)
		expect(not patch._queue.has(Vector2i.ZERO), "A tile under construction was queued twice")
		patch.clear()
		expect(patch._slow.is_empty() and patch._grid == Vector2.ZERO, "Reopening a planting kept a previous tile or origin")
	patch.free()


func grove(folder: String) -> void:
	# With an edge smoothed in the shader Godot draws leaves among the transparent things, at twice the price.
	for look in ["leaf.gdshader", "far.gdshaderinc"]:
		var code: String = load("res://addons/anka_world/planting/" + look).code
		expect(code.contains("ALPHA_SCISSOR_THRESHOLD =") and not code.contains("ALPHA_ANTIALIASING_EDGE =") and not code.contains("alpha_to_coverage"), look + " leaves the solid things")
	# Far plants have air of one sort or the other. A shader that writes FOG gets none of the scene's.
	for fogged in [false, true]:
		var some := Grove.new()
		some.profile = Grove.DEFAULTS.merged({"scene_fog": fogged}, true)
		var code: String = some._afar().code
		expect(code.contains("far.gdshaderinc") and code.contains("#define FAR_AIR") != fogged, "far plants stand in the wrong air")
		some.free()
	# Two groves unlike each other, one of them far from the origin.
	for place in [[Vector3.ZERO, {}], [Vector3(-4200, 3, 900), {"near": 20.0, "mid": 60.0, "band": 4.0}]]:
		var plants := Grove.new()
		root.add_child(plants)
		expect(plants.open(folder.path_join("plants"), place[1]), "The grove does not open")
		var rows := PackedFloat32Array()
		for i in 40: rows.append_array([place[0].x + i * 5.0, place[0].y, place[0].z, i * 0.7, 1.0])
		for kind in ["round", "feather", "row"]: plants.plant(kind, rows)
		plants.finish()
		var stems := plants.materials().filter(func(m): return m.shader.resource_path.ends_with("stem.gdshader") and m.get_shader_parameter("scan") != null)
		# Near and a street away, and each once more for its shade.
		expect(stems.size() == 4 and stems.all(func(m): return is_equal_approx(m.get_shader_parameter("metres"), 1.4)), "A plant with bark of its own does not wear it, or another one does")
		plants.update(place[0])
		var got := plants.counts()
		var near: float = plants.profile.near + plants.profile.step
		var mid: float = plants.profile.mid + plants.profile.step
		var from: float = plants.profile.near - plants.profile.band - plants.profile.step
		expect(plants.get_children().filter(func(n): return n is MultiMeshInstance3D and n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and n.visible).size() == 4, "Near plants throw no shade")
		expect(got.plants == 120, "Plants were lost")
		expect(got.near == 3 * range(40).filter(func(i): return i * 5.0 < near).size(), "Wrong number of plants near: %d" % got.near)
		expect(got.mid == 3 * range(40).filter(func(i): return i * 5.0 > from and i * 5.0 <= mid).size(), "Wrong number of plants a street away: %d" % got.mid)
		plants.update(place[0] + Vector3(100000, 0, 0))
		expect(plants.counts().near + plants.counts().mid == 0, "Plants follow the eye")
		plants.free()
	var lawn := Lawn.new()
	root.add_child(lawn)
	lawn.setup(ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGB8)), Vector4(0, 0, 8, 8))
	lawn.update(Vector3(5, 1.6, 5))
	expect(lawn.visible, "No lawn at the feet")
	lawn.update(Vector3(5, 40, 5))
	expect(not lawn.visible, "A lawn of blades is drawn from the air")
	lawn.free()


# Two kinds unlike each other, a street tree and a pine: each plant wears the shape that is nearest to its own. Whether it is grown large or small says less than whether it is slender.
func shapes() -> void:
	# A shrub in blossom takes the colour that somebody chose. A tree from a photograph keeps some of its own green, and neither gets black.
	var own := Vector3(.05, .055, .025)
	var pink := Color8(170, 62, 112).srgb_to_linear()
	var bloom := own * Thicket._tint(170 * 65536 + 62 * 256 + 112, own, Vector2(1.0, 1.9))
	expect(is_equal_approx(bloom.x, own.x * 1.9) and is_equal_approx(bloom.y, pink.g), "Blossom is not of the colour chosen: %s" % bloom)
	var tree := Thicket._tint(170 * 65536 + 62 * 256 + 112, own)
	expect(is_equal_approx(tree.x, 1.2), "A tree gets lighter than before: %s" % tree)
	expect(Thicket._tint(0, own) == Vector3.ONE * .45 and Thicket._tint(-1, own, Vector2(1.0, 1.9)) == Vector3.ONE, "A plant is black, or one without a colour gets one")
	for made in [[[0, 7.0, 6.5, 4.2], [1, 8.0, 6.5, 7.8]], [[4, 15.0, 15.0, 6.3], [5, 15.0, 15.0, 12.0]]]:
		var tall: float = made[0][2]
		for i in 40:
			var size := 0.6 + i * 0.03
			for v in 2:
				var broad: float = made[v][3] * size
				expect(Thicket._variant(PackedFloat32Array([0, i * 3.1, 0, i, 0, tall * size, broad, -1]), 0, made) == v, "A tree of %s m, %s m broad, is pulled out of shape" % [tall * size, broad])
		# As broad as it is made, or all of one shape: a throw of dice, the same each time.
		for same in [[made, 0.0], [[made[0], made[0]], 5.0]]:
			var thrown := {}
			for i in 40:
				var row := PackedFloat32Array([0, i * 3.1, 0, i, 0, tall, same[1], -1])
				var v := Thicket._variant(row, 0, same[0])
				expect(v == Thicket._variant(row, 0, same[0]), "A tree changes its shape")
				thrown[v] = true
			expect(thrown.size() == 2, "All trees are the same")


# A place that stands turned and far from the world's zero counts in its own frame, and its shaders in the world's. Told the eye of the one they drew every plant there from afar.
func elsewhere(folder: String) -> void:
	for pose in [Transform3D(Basis(Vector3.UP, 0.0), Vector3(436, 12, 1229)), Transform3D(Basis(Vector3.UP, 1.1), Vector3(-90, 0, 2600))]:
		var place := Node3D.new()
		root.add_child(place)
		place.transform = pose
		var plants := Grove.new()
		place.add_child(plants)
		plants.open(folder.path_join("plants"))
		plants.plant("round", PackedFloat32Array([3, 0, 4, 0, 1]))
		plants.finish()
		plants.update(Vector3(3, 1.7, 9))
		for mat in plants.materials():
			var root_: Vector3 = pose * Vector3(3, 0, 4)
			expect(absf(root_.distance_to(mat.get_shader_parameter("eye")) - Vector3(0, 1.7, 5).length()) < 0.001, "The shaders count another distance than the grove")
		place.free()


# Where every draw counts a grove takes one variant of each kind: a third of the meshes, and the same plants stand.
func few(folder: String) -> void:
	var counts := []
	for most in [0, 1]:
		var plants := Grove.new()
		root.add_child(plants)
		expect(plants.open(folder.path_join("plants"), {"variants": most}), "The grove does not open with %d variants" % most)
		var kinds := 0
		for kind: String in plants.book.plants:
			if most > 0: expect(plants.book.plants[kind].variants.size() == 1, "More than one variant of " + kind)
			var rows := PackedFloat32Array()
			for i in 24: rows.append_array([i * 7.3, 0, i * 3.1, 0, 1])
			plants.plant(kind, rows)
			kinds += 1
		plants.finish()
		plants.update(Vector3(0, 1.7, 0))
		# Without a word every plant keeps the green it was grown with.
		expect(plants.materials().all(func(mat): return mat.shader.resource_path.get_file() == "stem.gdshader" or mat.get_shader_parameter("hue") == Vector3.ONE), "A grove that was told no tone has one")
		counts.append([kinds, plants.get_children().filter(func(n): return n is MultiMeshInstance3D and n.multimesh.mesh.get_surface_count() > 0 and n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and n.multimesh.mesh.get_faces().size() > 12).size()])
		plants.free()
	expect(counts[0][1] > counts[1][1] and counts[1][1] >= counts[1][0], "One variant of each kind is fewer meshes than all of them, and every kind still stands: %s" % [counts])


# A place's photographs say how dark its plants are: every leaf, near and far, takes that, in another place another.
func toned(folder: String) -> void:
	for tone in [[0.4, 0.38, 0.5], [1.3, 1.1, 0.7]]:
		var plants := Grove.new()
		root.add_child(plants)
		plants.open(folder.path_join("plants"), {"tone": tone})
		for kind: String in plants.book.plants: plants.plant(kind, PackedFloat32Array([4, 0, 3, 0, 1, 300, 0, 40, 1, 1]))
		plants.finish()
		var leaves := plants.materials().filter(func(mat): return mat.shader.resource_path.get_file() != "stem.gdshader")
		expect(leaves.size() > 2 and leaves.all(func(mat): return mat.get_shader_parameter("hue").is_equal_approx(Vector3(tone[0], tone[1], tone[2]))), "Not every leaf has the place's tone %s" % [tone])
		plants.free()


# A rehearsal draws one plant of each form in the way that the grove does, and leaves nothing behind. Here with rows of one sort and the other, near zero and far from it.
func rehearsed(folder: String) -> void:
	for at in [Vector3.ZERO, Vector3(5000, 30, -900)]:
		var plants := Grove.new()
		root.add_child(plants)
		plants.open(folder.path_join("plants"))
		plants.plant("round" if at == Vector3.ZERO else "feather", PackedFloat32Array([at.x + 90.0, at.y, at.z, 0, 1]))
		plants.finish()
		plants.update(at)
		var before := plants.get_children()
		plants.rehearse(at)
		var more := plants.get_children().filter(func(n): return not n in before)
		expect(more.size() == 3 and more.all(func(n): return n.visible and n.multimesh.instance_count == 1), "Not all forms are rehearsed")
		for i in 5: await process_frame
		expect(plants.get_children() == before, "A rehearsal leaves plants behind")
		plants.free()


# Leaving the tree while begin_bits() is still running stops all queued work and never asks the source afterwards.
func thicket_bits_exit(folder: String) -> void:
	var asked := [0]
	var source := RefCounted.new()
	var thicket := Thicket.new()
	root.add_child(thicket)
	expect(thicket.open(folder.path_join("plants"), {"far": 150.0, "mid": 50.0, "near": 15.0}), "Thicket does not open for begin_bits")
	thicket.take(source, &"none", ["round", "feather"])
	var bits := Bits.new()
	thicket.begin_bits(bits)
	expect(thicket._preparing and not bits.empty(), "begin_bits did not queue work")
	# A saved game can call fill during the initial loading curtain.
	# No sorting worker exists until the species have actually arrived.
	thicket._gathered = Vector3.ONE
	thicket.fill(Vector3.ZERO)
	expect(thicket._gathered == Vector3.ONE and thicket._sort == -1, "fill tried to gather before the first species")
	bits.more(0.0)
	thicket.fill(Vector3(10, 0, 10))
	expect(thicket._gathered == Vector3.ONE and thicket._sort == -1, "fill tried to gather while species were still loading")
	var before_kinds := thicket._kinds.size()
	root.remove_child(thicket)
	expect(not thicket._preparing and thicket._exited, "_exit_tree did not clear _preparing")
	bits.all()
	expect(thicket._kinds.size() == before_kinds, "begin_bits kept opening kinds after leaving the tree")
	# follow() after leaving the tree must be a no-op and never touch source.
	thicket.follow(Vector3.ZERO)
	expect(thicket._task < 0 and asked[0] == 0, "follow() ran after leaving the tree")
	thicket.free()
	# Broken parcel (missing far.bin / mesh) marks failed cleanly without hanging _preparing.
	var broken_dir := folder.path_join("broken_plants")
	DirAccess.make_dir_recursive_absolute(broken_dir)
	var f := FileAccess.open(broken_dir.path_join("planting.json"), FileAccess.WRITE)
	f.store_string(FileAccess.get_file_as_string(folder.path_join("plants/planting.json")))
	f.close()
	var bad := Thicket.new()
	root.add_child(bad)
	expect(bad.open(broken_dir), "Broken plants dir did not open json")
	bad.take(source, &"none", ["round"])
	var bbits := Bits.new()
	bad.begin_bits(bbits)
	bbits.all()
	expect(bad.failed and not bad._preparing and bad._pane == null, "Broken parcel did not mark Thicket.failed cleanly")
	bad.follow(Vector3.ZERO)
	expect(bad._task < 0, "Failed Thicket still spawned worker tasks")
	bad.free()
