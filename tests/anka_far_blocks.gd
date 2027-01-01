extends SceneTree
## Tests addons/anka_world/architecture/blocks.gd across two unlike contexts
## (dense low town with landmark exclusion & negative elevation, and a street of towers),
## checking draw-call budget, non-uniform stretch normals, negative-scale winding,
## near/far position/height/colour agreement, visibility_parent switch + zoom, and
## scale cost on 2,400 buildings.
##
##   godot --headless --path . --script tests/anka_far_blocks.gd -- WORK_DIR

const Blocks := preload("res://addons/anka_world/architecture/blocks.gd")

var ok := true
var checks := 0


func check(cond: bool, msg: String) -> void:
	checks += 1
	if cond: return
	ok = false
	push_error("ANKA FAR BLOCKS FAIL: " + msg)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var work := args[0] if args.size() > 0 else ""
	var meta_path := work.path_join("plain.json") if work else ""
	var bin_path := work.path_join("plain.bin") if work else ""
	if not meta_path or not FileAccess.file_exists(meta_path):
		push_error("ANKA FAR BLOCKS FAIL: missing plain.json in '%s' (run tests/far_blocks.py WORK first)" % work)
		quit(1)
		return

	Blocks.clear_cache()
	_test_dense_low_town(meta_path, bin_path)
	_test_street_of_towers(meta_path, bin_path)
	_test_stretch_normals_and_mirror(meta_path, bin_path)
	_test_thousands_of_buildings(meta_path, bin_path)
	_test_bad_pack()
	Blocks.clear_cache()

	if ok:
		print("ANKA FAR BLOCKS OK (%d checks)" % checks)
	quit(0 if ok else 1)


func _test_dense_low_town(meta_path: String, bin_path: String) -> void:
	var holder := Node3D.new()
	root.add_child(holder)

	var far := Blocks.new()
	far.block_size = 64.0
	far.switch_distance = 110.0
	far.fade_margin = 14.0
	far.tall_limit = 13.5
	holder.add_child(far)
	check(far.open(meta_path, bin_path), "dense town: open plain pack")
	check(far.has_form("cottage") and far.has_form("low_shop") and far.has_form("low_gable") and far.has_form("tower_zero"), "dense town: expected forms loaded")
	# Non-zero base_y form height is preserved (not assumed y=0).
	check(absf(far.form_height("low_gable") - 6.6) < 0.05, "low_gable height %.2f" % far.form_height("low_gable"))

	var buildings := []
	# 120 low buildings across a 4x2 grid of 64 m blocks, plus 3 tall landmarks (> 13.5 m).
	for gx in 12:
		for gz in 10:
			var kind := "cottage" if (gx + gz) % 2 == 0 else "low_shop"
			var stretch := 0.85 + 0.1 * ((gx * 3 + gz) % 5)
			buildings.append({
				"type": kind,
				"at": Vector3(gx * 20.0 + 6.0, -4.0 + 0.5 * gz, gz * 12.0 + 5.0),
				"yaw": ((gx + gz) % 4) * PI * 0.5,
				"stretch": stretch,
			})
	for k in 3:
		buildings.append({
			"type": "tower_zero",
			"at": Vector3(30.0 + k * 70.0, 0.0, 40.0),
			"yaw": 0.0,
		})

	var st := far.build(buildings)
	check(st.buildings == 120, "dense town: 120 low buildings merged (got %d)" % st.buildings)
	check(st.skipped_tall == 3, "dense town: 3 tall landmarks kept near (got %d)" % st.skipped_tall)
	check(st.blocks > 0 and st.blocks <= 8, "dense town: <= 8 block draw calls for 120 houses (got %d)" % st.blocks)
	check(st.draw_calls == st.blocks, "dense town: 1 draw call per block")
	for cell in far.blocks:
		var node: MeshInstance3D = far.blocks[cell]
		check(node.mesh.get_surface_count() == 1, "block %s has 1 surface" % [cell])
		# Godot counts from the middle of the box. No house of a block may turn nearer than the distance that was asked for.
		var box := node.get_aabb()
		var nearest := node.visibility_range_begin - Vector2(box.size.x, box.size.z).length() * 0.5
		check(absf(nearest - 110.0) < 0.1, "block %s: its nearest corner turns at %.1f m" % [cell, nearest])
		check(is_equal_approx(node.visibility_range_begin_margin, 14.0), "block %s margin=14" % [cell])
		check(node.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_DEPENDENCIES, "block %s fade dependencies" % [cell])

	# Near-to-far attachment & non-popping switch wiring (check first, middle, and last buildings).
	var near_nodes: Array[MeshInstance3D] = []
	for idx in [0, 55, 119]:
		var b: Dictionary = buildings[idx]
		var n := MeshInstance3D.new()
		n.position = b.at
		holder.add_child(n)
		near_nodes.append(n)
		check(far.attach_near(n, b.at, far.form_height(b.type)), "attach near house #%d" % idx)
		var target := n.get_node_or_null(n.visibility_parent)
		check(target == far.block_for(b.at, far.form_height(b.type)), "house #%d visibility_parent resolves to its block" % idx)

	# Landmark taller than tall_limit must NOT attach to far block.
	var lm := MeshInstance3D.new()
	lm.position = buildings[120].at
	holder.add_child(lm)
	check(not far.attach_near(lm, lm.position, far.form_height("tower_zero")), "tall landmark stays near")
	check(lm.visibility_parent.is_empty(), "tall landmark has no visibility_parent")

	# Caller step: zoom() scales range & margin without mutating switch_distance.
	far.zoom(2.5)
	for node: MeshInstance3D in far.blocks.values():
		var half := Vector2(node.get_aabb().size.x, node.get_aabb().size.z).length() * 0.5
		check(absf(node.visibility_range_begin - 275.0 - half) < 0.1, "zoom 2.5 begin")
		check(is_equal_approx(node.visibility_range_begin_margin, 35.0), "zoom 2.5 margin")
	far.zoom(1.0)
	check(is_equal_approx(far.switch_distance, 110.0), "switch_distance unmutated after zoom")
	for node: MeshInstance3D in far.blocks.values():
		var half := Vector2(node.get_aabb().size.x, node.get_aabb().size.z).length() * 0.5
		check(absf(node.visibility_range_begin - 110.0 - half) < 0.1, "zoom 1.0 restores begin")

	# Two houses of one kind do not light the same windows at night.
	var twins := Blocks.new()
	holder.add_child(twins)
	twins.block_size = 0.0
	twins.open(meta_path, bin_path)
	twins.build([{"type": "cottage", "at": Vector3.ZERO}, {"type": "cottage", "at": Vector3(20.0, 0.0, 0.0)}])
	var two: PackedVector2Array = (twins.blocks[Vector2i.ZERO] as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var panes := 0
	var alike := 0
	for k in two.size() / 2:
		if two[k].x > -0.5: continue
		panes += 1
		if absf(two[k].y - two[k + two.size() / 2].y) < 0.001: alike += 1
	check(panes > 0 and alike == 0, "twins: %d of %d windows alike" % [alike, panes])

	# Night window parameter updates without error.
	far.set_night(0.9, 1.5, 0.5)
	var mat := far.active_material() as ShaderMaterial
	check(mat != null and is_equal_approx(float(mat.get_shader_parameter("anka_blocks_night")), 0.9), "night uniform updated")

	holder.free()


func _test_street_of_towers(meta_path: String, bin_path: String) -> void:
	var holder := Node3D.new()
	root.add_child(holder)

	var far := Blocks.new()
	far.block_size = 128.0
	far.switch_distance = 180.0
	far.fade_margin = 20.0
	far.tall_limit = INF
	holder.add_child(far)
	check(far.open(meta_path, bin_path), "towers: open pack")

	# Elevated street of 40 towers (base_y in form is +42.0, placed along a 720 m avenue inside one Z strip).
	var towers := []
	for i in 40:
		var side := -1.0 if i % 2 == 0 else 1.0
		towers.append({
			"type": "high_tower",
			"at": Vector3(i * 18.0 + 4.0, 0.0, 64.0 + side * 22.0),
			"yaw": 0.0 if side < 0.0 else PI,
		})
	var st := far.build(towers)
	check(st.buildings == 40, "towers: all 40 merged")
	# Spanning 720 m in X with block_size = 128 -> <= 6 draw calls for 40 towers (fewer than 1 per 64 m block!).
	check(st.draw_calls <= 6, "towers: <= 6 draw calls for 40 towers across 720 m (got %d)" % st.draw_calls)

	# Verify middle block vertices lie at the true elevated height (42.0 to 66.6 m) and contain window vertices.
	var mid_node := far.block_for(Vector3(360.0, 0.0, 64.0 + 22.0))
	check(mid_node != null, "towers: middle block exists")
	if mid_node != null:
		var aabb := mid_node.mesh.get_aabb()
		check(absf(aabb.position.y - 42.0) < 0.05, "towers: middle block min_y=%.2f (expected 42.0)" % aabb.position.y)
		check(absf(aabb.end.y - 66.6) < 0.05, "towers: middle block max_y=%.2f (expected 66.6)" % aabb.end.y)
		var arrays := mid_node.mesh.surface_get_arrays(0)
		var uv2s: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var win_verts := 0
		for u in uv2s:
			if u.x < -0.5:
				win_verts += 1
		check(win_verts > 100, "towers: middle block carries cut-in window vertices (%d)" % win_verts)

	# block_size <= 0 merges the entire district into 1 single draw call.
	far.block_size = 0.0
	var st_one := far.build(towers)
	check(st_one.draw_calls == 1 and st_one.buildings == 40, "block_size<=0 merges all 40 towers into 1 draw call")

	holder.free()


func _test_stretch_normals_and_mirror(meta_path: String, bin_path: String) -> void:
	var holder := Node3D.new()
	root.add_child(holder)

	var far := Blocks.new()
	far.block_size = 64.0
	holder.add_child(far)
	far.open(meta_path, bin_path)

	# Stretched gable house (2.5x along X, 0.6x along Z -> changes roof slope normal!).
	far.build([{"type": "cottage", "at": Vector3(10.0, 2.0, 10.0), "yaw": 0.4, "scale": Vector3(2.5, 1.0, 0.6)}])
	var node: MeshInstance3D = far.block_for(Vector3(10.0, 2.0, 10.0))
	check(node != null, "stretched cottage built")
	if node != null:
		var arr := node.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var worst_dot := 0.0
		var worst_wind := 1.0
		for i in range(0, verts.size(), 3):
			var a := verts[i]
			var b := verts[i + 1]
			var c := verts[i + 2]
			var n := norms[i]
			# Godot clockwise: (c - a) x (b - a) aligns with outward normal.
			var gn := (c - a).cross(b - a).normalized()
			worst_wind = minf(worst_wind, gn.dot(n))
			worst_dot = maxf(worst_dot, absf(n.dot((b - a).normalized())))
		check(worst_dot < 0.01, "stretched roof/wall normals stay perpendicular to faces (max |n·edge|=%.4f)" % worst_dot)
		check(worst_wind > 0.99, "stretched winding stays outward (min dot=%.4f)" % worst_wind)

	# Negative scale (mirrored building) must still have outward clockwise winding!
	far.build([{"type": "cottage", "at": Vector3(10.0, 0.0, 10.0), "yaw": 0.0, "scale": Vector3(-1.0, 1.0, 1.0)}])
	var mnode: MeshInstance3D = far.block_for(Vector3(10.0, 0.0, 10.0))
	check(mnode != null, "mirrored cottage built")
	if mnode != null:
		var arr := mnode.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var min_dot := 1.0
		for i in range(0, verts.size(), 3):
			var gn := (verts[i + 2] - verts[i]).cross(verts[i + 1] - verts[i]).normalized()
			min_dot = minf(min_dot, gn.dot(norms[i]))
		check(min_dot > 0.99, "mirrored cottage keeps outward clockwise winding (min dot=%.4f)" % min_dot)

	holder.free()


func _test_thousands_of_buildings(meta_path: String, bin_path: String) -> void:
	var holder := Node3D.new()
	root.add_child(holder)

	var far := Blocks.new()
	far.block_size = 64.0
	holder.add_child(far)
	far.open(meta_path, bin_path)

	# 2,400 buildings across 8x8 = 64 blocks (512 m x 512 m city).
	var buildings := []
	buildings.resize(2400)
	for i in 2400:
		var gx := i % 60
		var gz := i / 60
		buildings[i] = {
			"type": "cottage" if (gx + gz) % 2 == 0 else "low_shop",
			"at": Vector3(gx * 8.5, 0.0, gz * 12.5),
			"yaw": (i % 4) * PI * 0.5,
			"stretch": 1.0,
		}
	var st := far.build(buildings)
	check(st.buildings == 2400, "2400 buildings merged (got %d)" % st.buildings)
	check(st.draw_calls <= 64, "2400 buildings in <= 64 draw calls (got %d)" % st.draw_calls)
	check(st.triangles > 0 and st.triangles < 2400 * 300, "triangle budget reasonable (%d tris)" % st.triangles)
	print("far blocks 2400 buildings: %d blocks/draws, %d tris, build %.1f ms" % [st.draw_calls, st.triangles, st.build_ms])

	holder.free()


func _test_bad_pack() -> void:
	var far := Blocks.new()
	check(not far.open("/nonexistent/plain.json", "/nonexistent/plain.bin"), "missing pack returns false")
	check(not far.why.is_empty(), "missing pack explains why")
	far.free()
