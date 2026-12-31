extends SceneTree
# The two banks of tests/bank.py beside their towns: python3 tests/bank.py WORK, then godot --script tests/anka_bank.gd -- WORK

const Town := preload("res://addons/anka_world/streets/town.gd")
const Bank := preload("res://addons/anka_world/streets/bank.gd")

var failed := 0


func check(good: bool, what: String) -> void:
	if good: return
	failed += 1
	print("FAIL ", what)


## What lies beside the bank, for whoever plants on both.
class Flat extends RefCounted:
	func height_at(_x: float, _z: float) -> float: return 77.0


func _initialize() -> void: run.call_deferred(OS.get_cmdline_user_args()[0])


func run(work: String) -> void:
	for name in ["town_left", "town_high"]:
		var town := Town.new()
		root.add_child(town)
		check(town.open(work.path_join(name)), name + " opens")
		var walls: int = town.footing._walls.size()
		var bank := Bank.new()
		root.add_child(bank)
		check(bank.open(work.path_join("bank_" + name), town.footing, {"mean": .2}), name + ": no bank")
		check(town.footing._walls.size() > walls, name + ": one walks through its wall")
		var finishes := {}
		for node: MeshInstance3D in bank.get_children():
			check(node.visibility_range_end > bank.reach, name + ": a square is drawn for ever")
			for i in node.mesh.get_surface_count(): finishes[node.mesh.surface_get_material(i).get_shader_parameter("wall") == 1.0] = true
		check(finishes.size() == 2, name + ": earth and wall look alike")
		var heights := Bank.Heights.read(work.path_join("bank_" + name))
		for row in JSON.parse_string(FileAccess.get_file_as_string(work.path_join("bank_%s.json" % name))):
			var y := bank.height_at(row[0], row[1])
			if row[2] == null:
				check(is_nan(y) and is_nan(heights.height_at(row[0], row[1])), name + ": it knows ground beside it")
				heights.beside = Flat.new()
				check(heights.height_at(row[0], row[1]) == 77.0, name + ": and does not ask who does")
			else: check(absf(y - row[2]) < .25 and y == heights.height_at(row[0], row[1]), "%s: %.2f instead of %.2f" % [name, y, row[2]])
		# Opened again, as when somebody comes back, it need not tell of its walls twice.
		walls = town.footing._walls.size()
		bank.free()
		bank = Bank.new()
		root.add_child(bank)
		check(bank.open(work.path_join("bank_" + name)) and town.footing._walls.size() == walls, name + ": twice the walls")
		bank.free()
		town.free()
	if failed == 0: print("ANKA BANK OK")
	quit(mini(failed, 1))
