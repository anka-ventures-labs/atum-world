extends SceneTree
# A hung bridge as the game reads it: godot --headless --path . --script tests/anka_suspension.gd -- FOLDER
# FOLDER is what tools/streets/suspension.py made; tests/suspension.py runs this on its invented bridge over a strait when GODOT is set.
const Suspension := preload("res://addons/anka_world/streets/suspension.gd")
var failed := false


func check(ok: bool, what: String) -> void:
	if ok: return
	push_error(what)
	failed = true


func _initialize():
	var folder: String = OS.get_cmdline_user_args()[0]
	var bridge := Suspension.new()
	root.add_child(bridge)
	check(bridge.open(folder), "it opens")
	var names := {}
	for node: MeshInstance3D in bridge.get_children(): names[String(node.name)] = node
	check(names.keys().size() == 5 and names.has("bars") and names.has("bars_far") and names.has("strands"), "near, far, bars, strands and the bars' strands: " + str(names.keys()))
	for name in ["strands", "bars_far"]:
		var node: MeshInstance3D = names[name]
		check(node.get_surface_override_material(0) == bridge.strand and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, name + " are strands and throw no shadow")
	for name in ["near", "far", "bars"]:
		var paint := names[name].get_surface_override_material(0) as StandardMaterial3D
		check(names[name].mesh.get_surface_count() == 1 and paint and paint.vertex_color_use_as_albedo, name + " is one surface that takes its points' colours")
	# The boxes of the bars are drawn as far as the file says, their strands from there on.
	check(names.bars.visibility_range_end > 100.0 and is_equal_approx(names.bars.visibility_range_end, names.bars_far.visibility_range_begin), "boxes near, their strands far")
	check(bridge.lamps.size() > 30 and bridge.beacons.size() == 4 and bridge.measures.main_span == 900.0, "its lamps, its lights for aircraft and its measures")
	var box: AABB = names.far.mesh.get_aabb().merge(names.near.mesh.get_aabb())
	check(absf(box.end.y - 199.2) < 0.01 and box.size.z > 1700.0, "as high and as long as its sheet")
	print("ANKA SUSPENSION FAILED" if failed else "ANKA SUSPENSION OK")
	quit(1 if failed else 0)
