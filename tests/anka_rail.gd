extends SceneTree
const Shapes := preload("res://addons/anka_world/props/shapes.gd")
const Foot := preload("res://addons/anka_world/lighting/foot.gd")
const Kit := preload("res://addons/anka_world/roadside/kit.gd")
const Grounds := preload("res://addons/anka_world/roadside/grounds.gd")
const Spread := preload("res://addons/anka_world/roadside/spread.gd")

var failed := false


func check(ok: bool, what: String) -> void:
	if ok: return
	failed = true
	push_error(what)


func _initialize() -> void:
	var plan := {"posts": [[0, 0, 0], [2, 0, 0], [2, 0.25, 2]], "high": 1.1, "radius": 0.05}
	var mesh := Kit.rope_rail(plan, {"cords": [0.5], "sag": 0.05})
	var arrays := mesh.surface_get_arrays(0)
	check(mesh.get_surface_count() == 1 and arrays[Mesh.ARRAY_INDEX].size() < 2500, "Rail cost")
	check(absf(mesh.get_aabb().end.y - 1.35) < 0.0001, "Last post not on its step")
	var found := 0
	for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		if absf(p.x - 1.0) < 0.01 and absf(p.y - 0.45) < 0.011: found += 1
	check(found >= 5, "The middle of the cord should sag by 100 mm")
	for n: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
		check(n.is_normalized() and n.is_finite(), "Bad rail normal")
	var block := Shapes.new()
	block.bar(Transform3D.IDENTITY, Vector3(2, 3, 4), Color.WHITE, 0)
	var cube := Kit._done(block)
	check(cube.surface_get_array_index_len(0) == 36 and cube.get_aabb().size == Vector3(2, 3, 4), "Unbevelled bar")
	var bare := Grounds.stakes()
	var braced := Grounds.stakes({"sides": 4, "braces": 2, "high": 1.9})
	check(Foot.feet_of(bare).size() == 3 and Foot.feet_of(braced).size() == 4, "Shadows of stakes")
	check(braced.get_aabb().end.y > 1.89 and bare.get_aabb().end.y < 1.72, "Stake height")
	check(braced.surface_get_array_index_len(0) > bare.surface_get_array_index_len(0), "Missing crosspieces")
	check(braced.get_surface_count() == 1 and braced.surface_get_array_index_len(0) < 2400, "Stakes cost")
	for n: Vector3 in braced.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]:
		check(n.is_finite() and n.is_normalized(), "Bad stake normal")
	var parent := Node3D.new()
	var poses: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D(Basis(), Vector3(5, 1, 0))]
	var look := StandardMaterial3D.new()
	var custom := PackedColorArray([Color.RED, Color.BLUE])
	check(Spread.lay(parent, mesh, poses, look, 200, true, custom, "rope", 50) == 2, "Split shadows")
	if parent.get_child_count() == 2:
		var draw := parent.get_child(0) as MultiMeshInstance3D
		var shade := parent.get_child(1) as MultiMeshInstance3D
		check(draw.multimesh == shade.multimesh and shade.multimesh.use_custom_data and shade.material_override == look, "Two sets of transforms or a lost material")
		check(draw.visibility_range_end > shade.visibility_range_end and shade.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "Shadow distance")
		check(draw.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Twice the shadows")
	check(Spread.lay(parent, mesh, poses, look, 200) == 1, "Default should make one copy")
	check(Spread.lay(parent, mesh, poses, look, 200, false, custom, "cold", 50) == 1, "No shadow requested")
	parent.free()
	if not failed: print("ANKA RAIL OK: upright posts, sag and one set of poses for two ranges")
	quit(1 if failed else 0)
