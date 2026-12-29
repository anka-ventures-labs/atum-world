extends SceneTree
# What a place builds a bit at a time is the same as at once: godot --headless --path . --script tests/anka_bits.gd -- FOLDER       with town_left, town_high, their streets and banks as the tests before it made them
const Bits := preload("res://addons/anka_world/display/bits.gd")
const Glb := preload("res://addons/anka_world/display/glb_meshes.gd")
const Town := preload("res://addons/anka_world/streets/town.gd")
const Street := preload("res://addons/anka_world/kerbside/street.gd")
const Bank := preload("res://addons/anka_world/streets/bank.gd")
const Signals := preload("res://addons/anka_world/streets/signals.gd")
const Sea := preload("res://addons/anka_world/water/sea.gd")
const LotCars := preload("res://addons/anka_world/streets/lot_cars.gd")

var failed := 0


func check(fine: bool, what: String) -> void:
	if fine: return
	failed += 1
	printerr("WRONG: " + what)


func _initialize() -> void: run.call_deferred(OS.get_cmdline_user_args()[0])


# Godot's reader joins corners that are alike in large meshes, so by what each triangle shows.
func same(a: Array, b: Array) -> bool: return a[Mesh.ARRAY_INDEX].size() == b[Mesh.ARRAY_INDEX].size() and triangles(a) == triangles(b)


# Its corners in turn, whatever comes first.
func triangles(a: Array) -> Dictionary:
	var out := {}
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var kinds := [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR].filter(func(kind): return a[kind] != null)
	for i in range(0, index.size(), 3):
		var said := range(3).map(func(k): return str(kinds.map(func(kind): return a[kind][index[i + k]].to_html() if kind == Mesh.ARRAY_COLOR else a[kind][index[i + k]])))
		var first := said.find(said.min())
		var key := "".join(range(3).map(func(k): return said[(first + k) % 3]))
		out[key] = out.get(key, 0) + 1
	return out


func finished(bits: Bits) -> int:
	var frames := 1
	while bits.more(0.0): frames += 1
	return frames


class Builder extends RefCounted:
	var bits := Bits.new()
	var made := 0

	func begin(deep: bool) -> void:
		var its := bits
		for i in 3: bits.add(func():
			made += 1
			if deep: its.add(func(): made += 1))


# Nobody holds it any more but its own work.
func half(deep: bool) -> Array:
	var one := Builder.new()
	one.begin(deep)
	one.bits.more(0.0)
	return [weakref(one)]


func run(work: String) -> void:
	var order := []
	var bits := Bits.new()
	bits.add(func():
		order.append(1)
		bits.add(func(): order.append(2))
		bits.each([3, 4, 5], 2, func(some): order.append_array(some)))
	bits.add(func(): order.append(6))
	check(finished(bits) == 5 and order == [1, 2, 3, 4, 5, 6] and bits.empty(), "bits come in another order: " + str(order))
	# Left half done, a builder goes with its bits, whether it holds them or a bit does. Without the word that it is left, neither.
	for says in [false, true]:
		for deep in [false, true]:
			var left := half(deep)
			var held: WeakRef = left[0]
			check(held.get_ref() != null and not held.get_ref().bits.empty() and held.get_ref().made == 1, "it did not stop half way")
			if says: held.get_ref().bits.drop()
			check((held.get_ref() == null) == says, "half a place %s" % ("stays in memory" if says else "goes by itself, and drop() is not needed"))
			if held.get_ref(): held.get_ref().bits.drop()
	for name in ["town_left", "town_high"]:
		for path in ["things_%s/street.glb.bin" % name, "bank_%s/bank.glb.bin" % name]:
			var file := Glb.open(work.path_join(path))
			check(file != null, path + " is not read")
			if file == null: continue
			var state := GLTFState.new()
			GLTFDocument.new().append_from_buffer(FileAccess.get_file_as_bytes(work.path_join(path)), "", state)
			check(state.meshes.size() == file.count and file.count > 0, path + ": other meshes")
			for i in file.count:
				var from: ImporterMesh = state.meshes[i].mesh
				var parts: Array = file.surfaces(i)
				check(parts.size() == from.get_surface_count(), path + ": other surfaces")
				for k in parts.size(): check(parts[k][0] == from.get_surface_material(k).resource_name and same(from.get_surface_arrays(k), parts[k][1]), "%s: mesh %d, %s is another" % [path, i, parts[k][0]])
		var grounds := []
		for slowly in [false, true]:
			var town := Town.new()
			root.add_child(town)
			town.open(work.path_join(name))
			var things := Street.new()
			var bank := Bank.new()
			var signals := Signals.new()
			var cars := LotCars.new()
			cars.still = true
			var masts := range(4).map(func(i): return {"at": Transform3D(Basis(), Vector3(i * 9.0, 0, 0)), "id": "a/%d" % (i % 2), "arm": 9.0 + i % 2, "heads": [8.0], "beside": [0.0], "walk": [0.0]})
			var stand := range(5).map(func(i): return {"at": [i * 7.0, 12.0], "yaw": 0.3 * i, "car": ["model_y", "van"][i % 2]})
			for one in [things, bank, signals, cars]: root.add_child(one)
			if slowly:
				var slow := Bits.new()
				things.begin(work.path_join("things_" + name), town.footing, slow)
				bank.begin(work.path_join("bank_" + name), town.footing, {}, slow)
				signals.begin(masts, slow)
				cars.begin_beside(stand, "res://assets/cars", town.footing, slow)
				check(things.get_child_count() == 0, name + ": it did not wait")
				check(finished(slow) > 12, name + ": all in one go")
			else:
				things.open(work.path_join("things_" + name), town.footing)
				bank.open(work.path_join("bank_" + name), town.footing)
				signals.setup(masts)
				cars.beside(stand, "res://assets/cars", town.footing)
			signals.show_as("a/1", "green")
			check(signals.get_child(0).mesh == signals.get_child(2).mesh and signals.get_child(0).mesh != signals.get_child(1).mesh, name + ": masts that are alike are built twice, or others once")
			# Whoever drives away and comes back finds the cars again, and the ground knows them already.
			var known: int = town.footing._walls.size()
			var again := LotCars.new()
			again.still = true
			root.add_child(again)
			again.beside(stand, "res://assets/cars", town.footing)
			check(known > 0 and town.footing._walls.size() == known, name + ": %d walls more for cars that the ground knew" % ((town.footing._walls.size() - known) / 5))
			again.free()
			grounds.append([things.get_child_count(), bank.get_child_count(), signals.get_child_count(), signals.posts, signals.lamps, cars.cars.size(), town.footing._walls, town.footing._feet])
			for one in [things, bank, signals, cars, town]: one.free()
		check(grounds[0] == grounds[1] and grounds[0][5] > 1, name + ": bit by bit it is another place")
	# The same water as before it was made in bits.
	var water := Bits.new()
	Sea.ahead(water)
	check(finished(water) > 300, "the sea is made in one go")
	Sea.ahead(water)
	check(water.empty(), "and made twice")
	check(hash(Sea.ripples().get_image().get_data()) == 1669251730 and hash(Sea._round.surface_get_arrays(0)[Mesh.ARRAY_INDEX]) == 2862242598, "it is another sea than it was")
	if failed == 0: print("ANKA BITS OK")
	quit(mini(failed, 1))
