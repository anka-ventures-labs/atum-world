extends SceneTree
## Other colours for a player: godot --headless --script tests/anka_looks.gd
const Player := preload("res://addons/anka_world/people/player.gd")
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	if ok: return
	failed += 1
	printerr("FAIL ", what)


func run() -> void:
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 0, 0, 0))
	var mask := ImageTexture.create_from_image(image)
	var one := {"parts": mask, "of": ["skin", "top"], "mean": [[0.2, 0.1, 0.05], [0.1, 0.1, 0.1]], "folds": [2.0, 6.0]}
	var sheet := {"body": one, "head": one, "opacity": one}
	for id in ["pf", "pm"]:
		var you := Player.new()
		root.add_child(you)
		if not you.open("res://assets/people/players/" + id):
			quit(1)
			return
		check(not you.dress({"body": one}) and you._parts.all(func(part): return part.get_surface_override_material(0) == null), "half a sheet changes nothing")
		check(you.dress(sheet), "it is dressed")
		var mats: Array = you._parts.map(func(part): return part.get_surface_override_material(0))
		var shaders := {}
		for mat in mats:
			shaders[mat.shader] = true
			check(mat.get_shader_parameter("picture") is Texture2D, "it keeps its picture")
			check(mat.get_shader_parameter("paint")[0].w == 0.0, "without a colour it stays as it was")
		check(shaders.size() == 2, "two shaders for all of it (%d)" % shaders.size())
		check(you.dress(sheet, {"skin": Color("#808080")}, {"top": {"folds": 3.0}}), "and again")
		for i in mats.size():
			var mat = you._parts[i].get_surface_override_material(0)
			check(mat == mats[i], "a change is no new material")
			var paint: PackedVector4Array = mat.get_shader_parameter("paint")
			check(absf(paint[0].x - 0.2159) < 0.001 and paint[0].w == 1.0 and paint[1].w == 0.0, "the colour goes over as light, and only where it was asked for")
			check(is_equal_approx(mat.get_shader_parameter("depth")[1].x, 0.5) and mat.get_shader_parameter("depth")[0].x == 1.0, "deep folds are made shallower")
		you.glow(Vector3.ONE, Vector3(0, 3, 0))
		check(mats[0].get_shader_parameter("glow_from") == Vector3.UP, "light from above")
		# The turntable: the feet stay with the floor.
		var here := Transform3D(Basis(), Vector3(2, 0, 1))
		for i in 60: you.step(1.0 / 60, {"how": "foot", "at": here, "spin": i * 0.1})
		var toes: Array = ["L", "R"].map(func(side): return you.rig.to_global(you.rig.get_bone_global_pose(you.rig.find_bone("Bip01_%s_Toe0" % side)).origin))
		for toe: Vector3 in toes: check(absf(toe.y) < 0.03 and (toe - here.origin).length() < 0.5, "it turns on the spot (%s)" % toe)
		you.free()
	if failed == 0: print("ANKA LOOKS OK")
	quit(1 if failed else 0)
