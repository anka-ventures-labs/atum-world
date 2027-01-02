extends SceneTree
## Plants, paving, lakes and street furniture without a graphics device, on what tests/planting.py made in the folder that follows `--`.
## Shaders are read, books are kept, and things stand on the ground and face outwards.

const Grove := preload("res://addons/anka_world/planting/grove.gd")
const Lawn := preload("res://addons/anka_world/planting/lawn.gd")
const Paving := preload("res://addons/anka_world/paving/paving.gd")
const Lagoon := preload("res://addons/anka_world/lagoon/lagoon.gd")
const Kit := preload("res://addons/anka_world/roadside/kit.gd")
const Courts := preload("res://addons/anka_world/roadside/courts.gd")
const Lamps := preload("res://addons/anka_world/roadside/lamps.gd")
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
	surfaces(folder)
	scanned(folder.get_base_dir().path_join("scanned_plants/scanned"))
	furniture()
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


# What tests/scanned_plants.py made of an invented scan. grove.gd opens it like any other plant, and the lawn wears its turf.
func scanned(folder: String) -> void:
	var plants := Grove.new()
	root.add_child(plants)
	expect(plants.open(folder), "Plants out of a scan do not open")
	for kind: String in plants.book.plants: plants.plant(kind, PackedFloat32Array([0, 0, 0, 0.4, 1.0, 60, 0, 0, 1.0, 1.0]))
	plants.finish()
	plants.update(Vector3(0, 1.6, 4))
	var told := plants.counts()
	expect(told.plants == plants.book.plants.size() * 2 and told.near >= plants.book.plants.size() and told.mid >= 1, "Plants out of a scan do not stand: %s" % told)
	plants.free()
	var image := Image.create(2, 2, false, Image.FORMAT_RGB8)
	image.fill(Color.RED)
	var many := []
	for turf in ["", folder]:
		var lawn := Lawn.new()
		root.add_child(lawn)
		lawn.setup(ImageTexture.create_from_image(image), Vector4(-50, -50, 100, 100), {"turf": turf})
		var count := 0
		for tile: MultiMeshInstance3D in lawn.get_children(): count += tile.multimesh.instance_count * tile.multimesh.mesh.surface_get_array_len(0) / 3
		many.append(count)
		expect(lawn.material.shader.resource_path.get_file() == ("turf.gdshader" if turf else "lawn.gdshader"), "The lawn wears the wrong grass")
		lawn.free()
	expect(many[1] < many[0], "Scanned turf costs more than blades: %s" % [many])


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
	for look in ["leaf", "far", "far_air"]:
		var code: String = (load("res://addons/anka_world/planting/%s.gdshader" % look) as Shader).code
		if look != "leaf": code += FileAccess.get_file_as_string("res://addons/anka_world/planting/far.gdshaderinc")
		expect(code.contains("ALPHA_SCISSOR_THRESHOLD =") and not code.contains("ALPHA_ANTIALIASING_EDGE =") and not code.contains("alpha_to_coverage"), look + " leaves the solid things")
	# A shader writing its own air gets none from the scene.
	for fogged in [false, true]:
		var some := Grove.new()
		some.profile = Grove.DEFAULTS.merged({"scene_fog": fogged}, true)
		var code: String = some._afar().code
		expect(code.contains("far.gdshaderinc") and code.contains("#define ANKA_AIR_BEFORE") != fogged, "far plants stand in the wrong air")
		some.free()
	# One kind has the slopes of its leaves beside their picture, the others have not and are lit as before.
	var both := folder.path_join("sloped")
	DirAccess.make_dir_recursive_absolute(both)
	for file in DirAccess.get_files_at(folder.path_join("plants")): DirAccess.copy_absolute(folder.path_join("plants").path_join(file), both.path_join(file))
	var told: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(both.path_join("planting.json")))
	DirAccess.copy_absolute(both.path_join(told.plants.round.leaf), both.path_join("round.leaf_n.bin"))
	told.plants.round.leaf_n = "round.leaf_n.bin"
	FileAccess.open(both.path_join("planting.json"), FileAccess.WRITE).store_string(JSON.stringify(told))
	var tilted := Grove.new()
	root.add_child(tilted)
	expect(tilted.open(both), "A grove with slopes does not open")
	for kind in ["round", "feather"]: tilted.plant(kind, PackedFloat32Array([0, 0, 0, 0, 1]))
	tilted.finish()
	var leaves := tilted.materials().filter(func(m): return m.shader.resource_path.ends_with("/leaf.gdshader"))
	var round_: Texture2D = tilted._kinds.round.leaf
	expect(leaves.any(func(m): return m.get_shader_parameter("sloped")) and leaves.all(func(m): return (m.get_shader_parameter("sloped") == true and m.get_shader_parameter("slopes") != null) == (m.get_shader_parameter("map") == round_)), "Slopes on the wrong leaves")
	tilted.free()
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
		# On foot the plants are sorted on another thread, and come out as if one had been put there.
		var there := func(of: Grove) -> Array: return of.get_children().filter(func(n): return n is MultiMeshInstance3D and of._lies.has(n)).map(func(n): return of._lies[n])
		var asked := 0
		for i in 30:
			var was: Vector3 = plants._sorted
			plants.update(place[0] + Vector3(i, 0, 0))
			if plants._sorted != was: asked += 1
			if plants._sorts >= 0: plants._lay()
		expect(asked in range(12, 17), "Sorted %d times in 30 m" % asked)
		var walked: Array = there.call(plants)
		var from_there: Vector3 = plants._sorted
		plants._sorted = Vector3.INF
		plants.update(from_there)
		expect(walked == there.call(plants), "Whoever walks sees other plants")
		plants.update(place[0] + Vector3(100000, 0, 0))
		expect(plants.counts().near + plants.counts().mid == 0, "Plants follow the eye")
		plants.free()
	# With a limit for the shade of leaves, whatever its distance each plant throws shade by one form: leaves up to it, the panes from there on.
	for limit in [35.0, 80.0]:
		var plants := Grove.new()
		root.add_child(plants)
		plants.open(folder.path_join("plants"), {"near": 20.0, "mid": 60.0, "shade": limit})
		var rows := PackedFloat32Array()
		for i in 40: rows.append_array([i * 5.0, 0.0, 0.0, i * 0.7, 1.0])
		plants.plant("round", rows)
		plants.finish()
		plants.update(Vector3.ZERO)
		var spans := []
		for node: MultiMeshInstance3D in plants.get_children().filter(func(n): return n is MultiMeshInstance3D and n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF):
			var look: ShaderMaterial = node.material_override if node.material_override else node.multimesh.mesh.surface_get_material(0)
			var span: Vector2 = look.get_shader_parameter("span")
			if span not in spans: spans.append(span)
		spans.sort()
		expect(spans.size() == 2 and spans[0].x == 0.0 and spans[0].y == spans[1].x and spans[1].y > 1e6, "Plants without a shade, or with two: %s with a limit of %.0f" % [spans, limit])
		plants.free()
	# Budget controls (Wish 07): far_shadows = false skips far billboard SHADOWS_ONLY blocks; min_shadow_height skips shadows for short plants both with and without `shade`.
	var low_rows := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 1.0, 10.0, 0.0, 0.0, 0.5, 1.0])
	var g_nofar := Grove.new()
	root.add_child(g_nofar)
	g_nofar.open(folder.path_join("plants"), {"near": 20.0, "mid": 60.0, "shade": 35.0, "far_shadows": false, "min_shadow_height": 100.0})
	g_nofar.plant("round", low_rows)
	g_nofar.finish()
	g_nofar.update(Vector3.ZERO)
	var active_shades := g_nofar.get_children().filter(func(n): return n is MultiMeshInstance3D and n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and n.multimesh.instance_count > 0)
	expect(active_shades.is_empty(), "far_shadows=false + high min_shadow_height must leave zero active shadow casters (got %d)" % active_shades.size())
	g_nofar.free()
	var g_midcut := Grove.new()
	root.add_child(g_midcut)
	g_midcut.open(folder.path_join("plants"), {"near": 20.0, "mid": 60.0, "shade": 0.0, "min_shadow_height": 100.0})
	g_midcut.plant("round", low_rows)
	g_midcut.finish()
	g_midcut.update(Vector3.ZERO)
	var mid_casters := g_midcut.get_children().filter(func(n): return n is MultiMeshInstance3D and n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	expect(mid_casters.is_empty(), "min_shadow_height must also disable mid form shadows when shade <= 0")
	g_midcut.free()
	for limit in [0.0, 35.0]:
		var mixed := Grove.new()
		root.add_child(mixed)
		mixed.open(folder.path_join("plants"), {"near": 20.0, "mid": 60.0, "shade": limit, "min_shadow_height": 3.0})
		var pair := PackedFloat32Array([0, 0, 0, 0, 0.1, 2, 0, 0, 0, 1])
		for kind in ["round", "row"]: mixed.plant(kind, pair)
		mixed.finish()
		mixed.update(Vector3.ZERO)
		for x in [0.0, 26.0]:
			mixed.update(Vector3(x, 0, 0))
			mixed._lay()
			var far_count := 0
			var close_count := 0
			for n in mixed.get_children():
				if not n is MultiMeshInstance3D or n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: continue
				if n in mixed._far: far_count += n.multimesh.instance_count
				else: close_count += n.multimesh.instance_count
			expect(far_count == 1 and close_count == 1, "Only the full-size tree should cast at %.0f m (shade %.0f, far %d, close %d)" % [x, limit, far_count, close_count])
		mixed.free()
	var scrub := Thicket.new()
	scrub.open(folder.path_join("plants"))
	expect(not scrub.profile.get("far_shadows", false), "Grove defaults turned on distant shadows for wild scrub")
	scrub.free()
	var lawn := Lawn.new()
	root.add_child(lawn)
	lawn.setup(ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGB8)), Vector4(0, 0, 8, 8))
	lawn.update(Vector3(5, 1.6, 5))
	expect(lawn.visible, "No lawn at the feet")
	lawn.update(Vector3(5, 40, 5))
	expect(not lawn.visible, "A lawn of blades is drawn from the air")
	lawn.free()


func surfaces(folder: String) -> void:
	for scan in ["one", "two"]:
		var image := Image.create(64, 64, false, Image.FORMAT_RGB8)
		image.fill(Color(0.5, 0.5, 0.5))
		FileAccess.open(folder.path_join(scan + ".scan.bin"), FileAccess.WRITE).store_buffer(image.save_jpg_to_buffer())
	var paving := Paving.new()
	var rows := {"street": {"scan": "one", "metres": 2.0, "low": [0.2, 0.2, 0.2], "high": [0.4, 0.4, 0.4], "street": true},
		"stones": {"scan": "two", "metres": 1.0, "low": [0.4, 0.4, 0.4], "high": [0.6, 0.6, 0.6], "joint": [0.4, 0.2, 0.005, 0.5]}}
	expect(paving.open(folder, rows), "The paving does not open")
	paving.split("stones", "street", "stones", 2.0, 3.0)
	expect(paving.material("stones").get_shader_parameter("row") == 1 and paving.material("").get_shader_parameter("row") == -1, "Wrong rows")
	var lakes := Lagoon.new()
	root.add_child(lakes)
	var kind := {"level": -0.8, "loss": [1, 1, 1], "body": [0.1, 0.2, 0.2], "bed": {"scan": "one", "metres": 2.0, "tone": [0.5, 0.5, 0.5]}, "shore": {"scan": "two", "metres": 2.0, "low": [0.2, 0.2, 0.2], "high": [0.5, 0.5, 0.5]}}
	expect(lakes.open(folder.path_join("shores.glb.bin"), {"ditch": kind}, folder), "The lakes do not open")
	lakes.free()


func furniture() -> void:
	var kit := Kit.new()
	# What it is, a style unlike its own, and how high it may be.
	for row in [["lamp", {"height": 5.0, "arms": 2}, 5.6], ["lamp", {"height": 3.0, "globe": 0.2}, 3.5], ["signal_post", {"arm": 3.0}, 6.6], ["shelter", {"long": 5.0}, 2.8], ["bin", {"tones": ["777777"]}, 1.1],
			["charger", {"high": 1.4}, 1.7], ["bollard", {}, 0.8], ["planter", {}, 0.6], ["booth", {}, 2.7], ["lift_gate", {"up": 1.2}, 4.6], ["lounger", {}, 0.9], ["lounger", {"slats": true}, 0.9], ["parasol", {}, 2.6], ["parasol", {"thatch": true}, 3.6], ["railing", {"rails": 3}, 1.1],
			["fence", {"high": 3.0}, 3.1], ["hoop", null, 4.1], ["goal", null, 2.1], ["play_tower", null, 3.4], ["swings", null, 2.5], ["cable_pole", {}, 8.8], ["manhole", {}, 0.02], ["drain", {}, 0.02],
			["open_roof", {"long": 40.0, "deep": 9.0, "high": 4.0}, 4.6], ["crane", {"high": 30.0, "jib": 24.0}, 37.0], ["hoarding", {"high": 2.0}, 2.1], ["cabin", {"storeys": 3}, 8.0]]:
		var mesh: ArrayMesh = kit.call(row[0]) if row[1] == null else kit.call(row[0], row[1])
		var box := mesh.get_aabb()
		expect(box.end.y < row[2] and box.position.y > -0.06, "%s stands from %.2f to %.2f" % [row[0], box.position.y, box.end.y])
		expect(mesh.surface_get_array_index_len(0) / 3 < 1700, "%s has %d triangles" % [row[0], mesh.surface_get_array_index_len(0) / 3])
	# A roof covers its posts, and leaves the room between them open.
	var posts := Kit.open_roof_posts({"long": 40.0, "deep": 9.0, "every": 8.0})
	expect(posts.size() == 12, "%d posts" % posts.size())
	for at in posts: expect(absf(at.x) < 20.0 and absf(at.y) < 4.5 and absf(at.y) > 2.0, "A post at %s" % at)
	var ware := ShaderMaterial.new()
	ware.shader = load("res://addons/anka_world/roadside/ware.gdshader")
	for name in ["plate", "signal", "pool", "mesh_fence"]: expect(load("res://addons/anka_world/roadside/%s.gdshader" % name) != null, "No shader " + name)
	var courts := Courts.new()
	root.add_child(courts)
	var rows := []
	for sport in Courts.LOOK:
		for size in [[36.0, 18.0], [9.0, 8.0]]: rows.append({"id": sport + str(size), "sport": sport, "at": [10, 0.1, -20], "turn": 0.4, "size": size, "ring": [[4, -24], [18, -24], [18, -12], [4, -12]]})
	# One that brings its own colours.
	rows.append({"id": "own", "sport": "badminton", "at": [60, 0, 0], "turn": 0.0, "size": [16.0, 8.0], "look": ["ff0000", "0000ff", "ffffff", 0.0]})
	courts.setup(rows, ware)
	expect(courts.get_child_count() == rows.size(), "Courts are missing")
	var worn := false
	for part: MeshInstance3D in courts.get_child(courts.get_child_count() - 1).get_children():
		var tints = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		if tints: worn = worn or tints[0].b > 0.9 and tints[0].r < 0.1
	expect(worn, "A court does not wear its own colours")
	for court in courts.get_children():
		for part: MeshInstance3D in court.get_children(): expect((part.transform * part.mesh.get_aabb()).position.y > -0.06, "Something of a court is under the ground")
	courts.free()
	var lamps := Lamps.new()
	root.add_child(lamps)
	var heads := []
	for i in 200: heads.append([Vector3(i * 20.0, 8, 0), 8.0])
	lamps.setup(heads, {"lights": 6})
	lamps.update(Vector3.ZERO)
	expect(not lamps.visible, "Lamps burn by day")
	lamps.update(Vector3(2000, 2, 0))
	# Turned on after the eye has stopped, as in a picture.
	lamps.night = 1.0
	var lights := lamps.get_children().filter(func(n): return n is SpotLight3D and n.visible and n.light_energy > 0.0)
	expect(lights.size() > 3 and lights.size() <= 6 and lights.all(func(l): return l.position.distance_to(Vector3(2000, 8, 0)) < 80.0 and not l.shadow_enabled), "The nearest lamps do not shine")
	lamps.free()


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
	expect(thicket._gathered == Vector3.ONE and thicket._sorts == -1, "fill tried to gather before the first species")
	bits.more(0.0)
	thicket.fill(Vector3(10, 0, 10))
	expect(thicket._gathered == Vector3.ONE and thicket._sorts == -1, "fill tried to gather while species were still loading")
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
