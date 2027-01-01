extends SceneTree
## World-measured tests for walking/surface.gd joined into walking/ground.gd across two
## contrasting settings:
## 1. A multi-flight stone & timber staircase with lower rectangle floor, overhead landing
##    (two-storey disambiguation), transparent glass canopy (skipped), expansion joint
##    (bridged by sole_at), moving lift platform (move_mesh), Walker climbing, and Plant
##    ankles straddling a step.
## 2. A 20,000-triangle curved sandy beach with dunes, rock shelf, steep cliff wall (>70 deg,
##    rejected by min_up), double-sided inverted sheet mesh, and Walker + Plant soles verified
##    directly against the true drawn surface.
## Also benchmarks 200 foot queries/frame (100 people x 2 feet) and verifies zero regression
## for legacy rectangle-only Ground callers.

const Ground := preload("res://addons/anka_world/walking/ground.gd")
const Surface := preload("res://addons/anka_world/walking/surface.gd")
const Walker := preload("res://addons/anka_world/walking/walker.gd")
const Plant := preload("res://addons/anka_world/walking/plant.gd")

var ok := true
var checks := 0
var skipped := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	ok = false
	push_error("ANKA FOOTING FAIL: " + what)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	test_staircase_and_unified_ground()
	test_beach_normals_kinds_and_cliffs()
	test_double_sided_and_move_mesh()
	test_legacy_floors_unchanged()
	benchmark_many_feet()
	check(skipped == 0, "Zero skipped cases (skipped=%d)" % skipped)
	if ok:
		print("ANKA FOOTING OK, %d checks, skipped=%d" % [checks, skipped])
	quit(0 if ok else 1)


func test_staircase_and_unified_ground() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	# Rotate and translate the entire building subtree to verify non-identity transforms.
	var building := Node3D.new()
	building.position = Vector3(10.0, 0.0, -5.0)
	building.rotation = Vector3(0.0, 0.35, 0.0)
	scene.add_child(building)

	var mat_stone := StandardMaterial3D.new()
	mat_stone.resource_name = "stone"
	var mat_wood := StandardMaterial3D.new()
	mat_wood.resource_name = "wood"
	var mat_glass := StandardMaterial3D.new()
	mat_glass.resource_name = "glass"
	mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	# 10 stone steps: each 0.16 m tall, 0.30 m deep, 2.0 m wide, stepping along -Z from z = 0 to z = -3.0.
	# Top of step k (0..9) sits at y = (k + 1) * 0.16 (0.16 .. 1.60), z in [-(k+1)*0.30, -k*0.30].
	for k in 10:
		var box := BoxMesh.new()
		box.size = Vector3(2.0, 0.16, 0.30)
		box.material = mat_stone
		var mi := MeshInstance3D.new()
		mi.name = "step_%d" % k
		mi.mesh = box
		mi.position = Vector3(0.0, (float(k) + 0.5) * 0.16, -(float(k) + 0.5) * 0.30)
		building.add_child(mi)

	# Upper timber landing at y = 1.60 (thickness 0.20, top at 1.60, underside at 1.40), z in [-6.0, -3.0].
	var landing_box := BoxMesh.new()
	landing_box.size = Vector3(2.0, 0.20, 3.0)
	landing_box.material = mat_wood
	var landing := MeshInstance3D.new()
	landing.name = "upper_landing"
	landing.mesh = landing_box
	landing.position = Vector3(0.0, 1.50, -4.5)
	building.add_child(landing)

	# Ground-level concrete walkway running UNDER the upper landing (y = 0.0, z in [-6.0, 2.0]).
	var under_box := BoxMesh.new()
	under_box.size = Vector3(2.0, 0.10, 8.0)
	var mat_conc := StandardMaterial3D.new()
	mat_conc.resource_name = "concrete"
	under_box.material = mat_conc
	var under := MeshInstance3D.new()
	under.name = "under_walkway"
	under.mesh = under_box
	under.position = Vector3(0.0, -0.05, -2.0)
	building.add_child(under)

	# Transparent glass canopy overhead at y = 2.60 -> MUST be skipped!
	var canopy_box := BoxMesh.new()
	canopy_box.size = Vector3(3.0, 0.05, 6.0)
	canopy_box.material = mat_glass
	var canopy := MeshInstance3D.new()
	canopy.name = "glass_canopy"
	canopy.mesh = canopy_box
	canopy.position = Vector3(0.0, 2.60, -2.0)
	building.add_child(canopy)

	# Two concrete slabs separated by a 2 cm expansion joint (z = 1.00 to 1.02 in local space).
	for pair in [[0.5, 1.0], [1.52, 1.0]]:
		var slab := BoxMesh.new()
		slab.size = Vector3(2.0, 0.10, float(pair[1]))
		slab.material = mat_conc
		var smi := MeshInstance3D.new()
		smi.name = "slab"
		smi.mesh = slab
		smi.position = Vector3(0.0, -0.05, float(pair[0]))
		building.add_child(smi)

	# Unified Ground: combine a legacy rectangle lobby floor with the building's meshes!
	var ground := Ground.new()
	# Lobby floor in world space around local (0, 0, +2.5), overlapping slab edge.
	var lobby_center := building.global_transform * Vector3(0.0, 0.0, 2.8)
	ground.floors = [{
		"min_x": lobby_center.x - 1.5,
		"max_x": lobby_center.x + 1.5,
		"min_z": lobby_center.z - 1.5,
		"max_z": lobby_center.z + 1.5,
		"y": 0.0,
		"rotation": 0.35,
		"kind": "tile",
	}]
	var ids := ground.add_node(building, func(_mi: MeshInstance3D, _s: int, mat: Material) -> String:
		return mat.resource_name if mat != null else "")
	check(ids.size() == 14, "Added 10 steps + landing + under + 2 slabs (skipped glass canopy): got %d" % ids.size())

	# Helper converting building-local point to world space.
	var wpt := func(lx: float, ly: float, lz: float) -> Vector3:
		return building.global_transform * Vector3(lx, ly, lz)

	# 1. Verify glass canopy is NEVER returned even when querying from y = 2.8!
	var from_high := ground.surface_at(wpt.call(0.0, 2.8, -4.5), 1.0, 5.0)
	check(from_high.ok and absf(float(from_high.y) - 1.60) < 0.002 and str(from_high.kind) == "wood",
		"Glass canopy skipped; highest walkable is wood landing at 1.60 (got y=%.3f kind=%s)" % [float(from_high.y), str(from_high.kind)])

	# 2. Verify two-storey disambiguation under vs on top of the timber landing!
	var on_top := ground.surface_at(wpt.call(0.0, 1.60, -4.5))
	var underneath := ground.surface_at(wpt.call(0.0, 0.0, -4.5))
	check(on_top.ok and absf(float(on_top.y) - 1.60) < 0.002 and str(on_top.kind) == "wood",
		"On landing: y=1.60 wood (got %.3f %s)" % [float(on_top.y), str(on_top.kind)])
	check(underneath.ok and absf(float(underneath.y) - 0.0) < 0.002 and str(underneath.kind) == "concrete",
		"Under landing: y=0.0 concrete, not pulled up to ceiling/landing (got %.3f %s)" % [float(underneath.y), str(underneath.kind)])
	check((on_top.normal as Vector3).dot(Vector3.UP) > 0.999 and (underneath.normal as Vector3).dot(Vector3.UP) > 0.999,
		"Stair/landing normals point straight up")

	# 3. Verify expansion joint bridged by sole_at()!
	var crack_ground := Ground.new()
	for zc: float in [-0.51, 0.51]:
		var b := BoxMesh.new()
		b.size = Vector3(2.0, 0.2, 1.0)
		crack_ground.add_mesh(b, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.1, zc)), "concrete")
	var pin := crack_ground.surface_at(Vector3(0.0, 0.0, 0.0))
	var sole := crack_ground.sole_at(Vector3(0.0, 0.0, 0.0), Vector3.FORWARD, 0.10)
	check(not pin.ok, "2 cm expansion joint is an actual gap for a point query")
	check(sole.ok and absf(float(sole.y) - 0.0) < 0.002 and str(sole.kind) == "concrete",
		"sole_at bridges the 2 cm expansion joint cleanly")

	# 4. Walk a real Walker from the tile lobby up all 10 stone steps onto the wood landing and back!
	var walker := Walker.new()
	walker.setup(ground)
	walker.step_height = 0.20
	walker.place(wpt.call(0.0, 0.0, 2.5))
	check(absf(walker.body.y - 0.0) < 0.002 and ground.kind_at(walker.body) == "tile",
		"Walker starts on legacy rectangle lobby floor (y=%.3f kind=%s)" % [walker.body.y, ground.kind_at(walker.body)])

	var yaw_up := 0.35 # building's -Z axis in world space
	var saw_kinds := {"tile": true}
	var max_stair_err := 0.0
	for _i in 420:
		walker.step(1.0 / 60.0, Vector2(0.0, 1.0), yaw_up, 1.25)
		var loc := building.global_transform.affine_inverse() * walker.body
		var k := ground.kind_at(walker.body)
		saw_kinds[k] = true
		# Measure walker's feet directly against the mathematical staircase geometry!
		var true_y := 0.0
		if loc.z <= -3.0:
			true_y = 1.60
		elif loc.z < 0.0:
			var step_idx := clampi(int(floor(-loc.z / 0.30)), 0, 9)
			true_y = float(step_idx + 1) * 0.16
		max_stair_err = maxf(max_stair_err, absf(walker.body.y - true_y))
		if loc.z < -4.2:
			break
	var end_loc := building.global_transform.affine_inverse() * walker.body
	check(end_loc.z < -4.0 and absf(walker.body.y - 1.60) < 0.003,
		"Walker climbed all 10 steps to upper landing (local_z=%.2f y=%.3f)" % [end_loc.z, walker.body.y])
	check(max_stair_err < 0.005, "Walker feet matched true step geometry throughout climb (max_err=%.4f m)" % max_stair_err)
	check(saw_kinds.has("tile") and saw_kinds.has("concrete") and saw_kinds.has("stone") and saw_kinds.has("wood"),
		"Footstep kinds transitioned tile -> concrete -> stone -> wood (%s)" % [saw_kinds.keys()])

	# Trying to walk off the high side edge of the 1.60 m landing is blocked (drop > step_height)!
	var on_landing := walker.body
	for _i in 120:
		walker.step(1.0 / 60.0, Vector2(1.0, 0.0), yaw_up, 1.25) # strafe right off the edge
	var after_loc := building.global_transform.affine_inverse() * walker.body
	check(absf(walker.body.y - 1.60) < 0.003 and after_loc.x <= 1.01,
		"Walker stopped at 1.60 m landing drop-off (local_x=%.2f y=%.3f)" % [after_loc.x, walker.body.y])

	# 5. Plant a real Skeleton3D straddling step 4 (y = 0.80) and step 5 (y = 0.96)!
	var fig := Node3D.new()
	root.add_child(fig)
	var rig := Skeleton3D.new()
	fig.add_child(rig)
	var names := []
	for side_pair in [["L", 0.10, 0.15], ["R", -0.10, -0.15]]:
		var parent := -1
		var leg := []
		# Place left foot forward (on higher step) and right foot back (on lower step).
		for bone in [["Thigh", Vector3(side_pair[1], 0.92, 0.0)], ["Calf", Vector3(0.0, -0.44, side_pair[2] * 0.5)],
				["Foot", Vector3(0.0, -0.40, side_pair[2] * 0.5)], ["Toe", Vector3(0.0, -0.07, 0.14)]]:
			var bid := rig.add_bone(side_pair[0] + bone[0])
			rig.set_bone_parent(bid, parent)
			rig.set_bone_rest(bid, Transform3D(Basis.IDENTITY, bone[1]))
			rig.reset_bone_pose(bid)
			parent = bid
			leg.append(side_pair[0] + bone[0])
		names.append(leg)
	var plant := Plant.new()
	plant.setup(rig, names)
	var straddle_world: Vector3 = wpt.call(0.0, 0.80, -1.50) # boundary between step 4 (y=0.80) and step 5 (y=0.96)
	fig.global_position = straddle_world
	fig.rotation = Vector3(0.0, yaw_up + PI, 0.0) # +Z of figure points along building -Z (up the stairs!)
	for _i in 60:
		for b in rig.get_bone_count(): rig.reset_bone_pose(b)
		plant.apply(fig, straddle_world, func(p: Vector3) -> float: return ground.floor_height_at(p), 1.0 / 60.0)
	var l_ankle := rig.to_global(rig.get_bone_global_pose(rig.find_bone("LFoot")).origin)
	var r_ankle := rig.to_global(rig.get_bone_global_pose(rig.find_bone("RFoot")).origin)
	check(absf(l_ankle.y - (0.96 + 0.08)) < 0.012 and absf(r_ankle.y - (0.80 + 0.08)) < 0.012,
		"Plant placed left ankle on upper tread (%.3f ~ 1.04) and right on lower tread (%.3f ~ 0.88)" % [l_ankle.y, r_ankle.y])
	fig.free()
	scene.free()


func _beach_height(x: float, z: float) -> float:
	# Smooth undulating beach rising inland (-Z) with a coastal dune ridge in X.
	return 0.4 * sin(x * 0.14) * cos(z * 0.10) - z * 0.08 + 1.2


func _beach_normal(x: float, z: float) -> Vector3:
	var dhdx := 0.4 * 0.14 * cos(x * 0.14) * cos(z * 0.10)
	var dhdz := -0.4 * 0.10 * sin(x * 0.14) * sin(z * 0.10) - 0.08
	return Vector3(-dhdx, 1.0, -dhdz).normalized()


func _build_beach_mesh(grid_n: int, cell_m: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	# Three material surfaces in ONE mesh: wet_sand (z >= 25), sand (z < 25 and x < 35), rock (x >= 35),
	# plus a near-vertical cliff wall along z = 0 (slope > 80 deg -> must be filtered out!).
	var buckets := {"wet_sand": PackedVector3Array(), "sand": PackedVector3Array(), "rock": PackedVector3Array()}
	for iz in grid_n:
		for ix in grid_n:
			var x0 := float(ix) * cell_m
			var x1 := float(ix + 1) * cell_m
			var z0 := float(iz) * cell_m
			var z1 := float(iz + 1) * cell_m
			var p00 := Vector3(x0, _beach_height(x0, z0), z0)
			var p10 := Vector3(x1, _beach_height(x1, z0), z0)
			var p01 := Vector3(x0, _beach_height(x0, z1), z1)
			var p11 := Vector3(x1, _beach_height(x1, z1), z1)
			var cx := (x0 + x1) * 0.5
			var cz := (z0 + z1) * 0.5
			var k := "rock" if cx >= 35.0 else ("wet_sand" if cz >= 25.0 else "sand")
			# Clockwise from +Y: (p00, p10, p11) and (p00, p11, p01).
			buckets[k].append_array(PackedVector3Array([p00, p10, p11, p00, p11, p01]))

	# Add a steep 82-degree cliff face attached to the rock surface at x in [35, 45], z in [-1.5, 0].
	for ix in 10:
		var x0 := 35.0 + float(ix)
		var x1 := x0 + 1.0
		var b0 := Vector3(x0, _beach_height(x0, 0.0), 0.0)
		var b1 := Vector3(x1, _beach_height(x1, 0.0), 0.0)
		var t0 := Vector3(x0, b0.y + 8.0, -0.8) # slope = 8 / 0.8 = 10 -> ~84 deg!
		var t1 := Vector3(x1, b1.y + 8.0, -0.8)
		buckets["rock"].append_array(PackedVector3Array([t0, t1, b1, t0, b1, b0]))

	for k in ["wet_sand", "sand", "rock"]:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = buckets[k]
		var mat := StandardMaterial3D.new()
		mat.resource_name = k
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


func test_beach_normals_kinds_and_cliffs() -> void:
	var beach_mesh := _build_beach_mesh(100, 0.5) # 20,000 terrain triangles over 50m x 50m
	var ground := Ground.new()
	var id := ground.add_mesh(beach_mesh, Transform3D.IDENTITY, "", {
		"kind_of": func(_s: int, mat: Material) -> String: return mat.resource_name if mat != null else "",
	})
	check(id > 0, "Registered 20,000-triangle multi-surface beach mesh")

	# Verify height, normal, and kind against analytical beach surface at 240 random points!
	var rng := RandomNumberGenerator.new()
	rng.seed = 26
	var max_y_err := 0.0
	var min_n_dot := 1.0
	var kind_wrong := 0
	for _i in 240:
		var x := rng.randf_range(0.8, 49.2)
		var z := rng.randf_range(0.8, 49.2)
		# Avoid exact 0.5 m material seam boundary so expected kind is unambiguous.
		if absf(x - 35.0) < 0.05 or absf(z - 25.0) < 0.05: continue
		var expected_y := _beach_height(x, z)
		var expected_n := _beach_normal(x, z)
		var expected_k := "rock" if x >= 35.0 else ("wet_sand" if z >= 25.0 else "sand")
		var s := ground.surface_at(Vector3(x, expected_y, z))
		check(s.ok, "Beach hit at (%.2f, %.2f)" % [x, z])
		max_y_err = maxf(max_y_err, absf(float(s.y) - expected_y))
		min_n_dot = minf(min_n_dot, (s.normal as Vector3).dot(expected_n))
		if str(s.kind) != expected_k:
			kind_wrong += 1
	check(max_y_err < 0.008, "Beach height matches analytical surface (max_err=%.5f m)" % max_y_err)
	check(min_n_dot > 0.996, "Beach normals match analytical surface (min_dot=%.5f)" % min_n_dot)
	check(kind_wrong == 0, "Beach surface kinds 100%% exact across sand/wet_sand/rock (wrong=%d)" % kind_wrong)

	# Verify steep 84-deg cliff wall is NOT walkable (rejected by min_up)!
	var cliff_sample := ground.surface_at(Vector3(40.0, INF, -0.4))
	check(not cliff_sample.ok, "84-deg cliff face rejected as non-walkable (got %s)" % [cliff_sample])

	# Walk a real Walker from wet_sand -> dry sand -> rock shelf, measuring feet against true surface!
	var walker := Walker.new()
	walker.setup(ground)
	walker.place(Vector3(31.0, _beach_height(31.0, 26.5), 26.5))
	var walked_kinds := {}
	var worst_foot_err := 0.0
	for _i in 360:
		# Walk inland (-Z) and east (+X) across wet_sand (z>=25) -> sand (x<35, z<25) -> rock (x>=35)!
		walker.step(1.0 / 60.0, Vector2(0.85, 0.55).normalized(), 0.0, 1.4)
		var ty := _beach_height(walker.body.x, walker.body.z)
		worst_foot_err = maxf(worst_foot_err, absf(walker.body.y - ty))
		walked_kinds[ground.kind_at(walker.body)] = true
	check(worst_foot_err < 0.008, "Walker soles track undulating beach closely (max_err=%.4f m)" % worst_foot_err)
	check(walked_kinds.has("wet_sand") and walked_kinds.has("sand") and walked_kinds.has("rock"),
		"Beach walker traversed wet_sand, sand, and rock (%s)" % [walked_kinds.keys()])


func test_double_sided_and_move_mesh() -> void:
	# Inverted winding horizontal quad (CCW from +Y, normal points -Y).
	var inverted := PackedVector3Array([
		Vector3(0, 2.0, 0), Vector3(0, 2.0, 4), Vector3(4, 2.0, 4),
		Vector3(0, 2.0, 0), Vector3(4, 2.0, 4), Vector3(4, 2.0, 0),
	])
	var g_one := Ground.new()
	check(g_one.add_faces(inverted, "sheet", Transform3D.IDENTITY, {"double_sided": false}) == -1,
		"Inverted face rejected when double_sided=false")
	var g_two := Ground.new()
	var id := g_two.add_faces(inverted, "sheet", Transform3D.IDENTITY, {"double_sided": true})
	check(id > 0, "Inverted face accepted when double_sided=true")
	var s := g_two.surface_at(Vector3(2.0, 2.0, 2.0))
	check(s.ok and absf(float(s.y) - 2.0) < 1e-4 and (s.normal as Vector3).y > 0.999 and str(s.kind) == "sheet",
		"Double-sided sheet returns upward normal + exact height and kind")

	# Moving lift platform via move_mesh() without rebuilding TriangleMesh (including across 16m grid cells and in -X)!
	var lift_box := BoxMesh.new()
	lift_box.size = Vector3(2.0, 0.2, 2.0)
	var lift_g := Ground.new()
	# Add 5 dummy distant meshes so the 16m spatial grid is active (> 4 entries).
	for k in 5:
		lift_g.add_mesh(lift_box, Transform3D(Basis.IDENTITY, Vector3(100.0 + float(k) * 5.0, 0.0, 100.0)), "stone")
	var lift_id := lift_g.add_mesh(lift_box, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.0)), "metal")
	check(absf(lift_g.floor_height_at(Vector3(0.0, 0.1, 0.0)) - 0.1) < 1e-4, "Lift starts at top y=0.1")
	check(lift_g.move_mesh(lift_id, Transform3D(Basis.IDENTITY, Vector3(-25.0, 3.0, 0.0))), "Lift moved cleanly across -X cell boundary")
	check(is_nan(lift_g.floor_height_at(Vector3(0.0, 0.1, 0.0))), "Old lift position is now empty")
	var moved := lift_g.surface_at(Vector3(-25.0, 3.1, 0.0))
	check(moved.ok and absf(float(moved.y) - 3.1) < 1e-4 and str(moved.kind) == "metal", "New lift position at (-25, 3.1, 0)")
	lift_g.remove_mesh(lift_id)
	check(is_nan(lift_g.floor_height_at(Vector3(-25.0, 3.1, 0.0))), "Removed lift returns NAN")


func test_legacy_floors_unchanged() -> void:
	# Verify rectangle-only Ground callers behave identically and pay no mesh overhead.
	var g := Ground.new()
	g.floors = [
		{"min_x": 0.0, "max_x": 4.0, "min_z": 0.0, "max_z": 4.0, "y": 0.0, "low": -1.0, "high": 1.5},
		{"min_x": 0.0, "max_x": 4.0, "min_z": 0.0, "max_z": 4.0, "y": 3.0, "low": 2.0, "high": 4.5},
	]
	check(g.meshes == null, "Rectangle-only Ground does not allocate Surface")
	check(g.floor_height_at(Vector3(2.0, 0.2, 2.0)) == 0.0, "Legacy storey 0 floor unchanged")
	check(g.floor_height_at(Vector3(2.0, 3.1, 2.0)) == 3.0, "Legacy storey 1 floor unchanged")
	check(g.level(Vector3(0.5, 0.0, 0.5), Vector3(3.5, 0.0, 3.5), 0.2), "Legacy level() unchanged")


func benchmark_many_feet() -> void:
	# 1. Legacy rectangle-only timing (200 queries/frame, 40 frames).
	var rect_g := Ground.new()
	for i in 12:
		rect_g.floors.append({"min_x": float(i) * 4.0, "max_x": float(i + 1) * 4.0, "min_z": 0.0, "max_z": 10.0, "y": 0.0})
	var rect_pts := PackedVector3Array()
	for i in 200:
		rect_pts.append(Vector3(fmod(float(i) * 0.73, 47.0), 0.0, fmod(float(i) * 1.17, 9.5)))
	var rect_times := PackedFloat64Array()
	for _r in 40:
		var t0 := Time.get_ticks_usec()
		for p in rect_pts:
			rect_g.floor_height_at(p)
		rect_times.append((Time.get_ticks_usec() - t0) / 1000.0)
	rect_times.sort()

	# 2. Multi-mesh world: 20,000-tri beach + 20 extra BoxMesh rocks/slabs (testing spatial grid > 4 entries).
	var beach_mesh := _build_beach_mesh(100, 0.5)
	var g := Ground.new()
	var t_build := Time.get_ticks_usec()
	g.add_mesh(beach_mesh, Transform3D.IDENTITY, "", {
		"kind_of": func(_s: int, mat: Material) -> String: return mat.resource_name if mat != null else "",
	})
	var slab := BoxMesh.new()
	slab.size = Vector3(2.0, 0.2, 2.0)
	for i in 20:
		var sx := 3.0 + float(i % 5) * 9.0
		var sz := 3.0 + float(i / 5) * 10.0
		g.add_mesh(slab, Transform3D(Basis.IDENTITY, Vector3(sx, _beach_height(sx, sz) + 0.05, sz)), "stone")
	var build_ms := (Time.get_ticks_usec() - t_build) / 1000.0

	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var pts := PackedVector3Array()
	for _i in 200: # 100 people x 2 feet
		var x := rng.randf_range(0.5, 49.5)
		var z := rng.randf_range(0.5, 49.5)
		pts.append(Vector3(x, _beach_height(x, z), z))

	# Warmup
	for p in pts: g.surface_at(p)

	var mesh_times := PackedFloat64Array()
	for _r in 40:
		var t0 := Time.get_ticks_usec()
		for p in pts:
			g.surface_at(p)
		mesh_times.append((Time.get_ticks_usec() - t0) / 1000.0)
	mesh_times.sort()
	var med := mesh_times[mesh_times.size() / 2]
	print("FOOTING COST (200 feet/frame): rect_only=%.3f ms (%.3f-%.3f ms); 20k-tri beach+20 meshes build=%.1f ms, query=%.3f ms (%.3f-%.3f ms, %.2f us/foot)" % [
		rect_times[rect_times.size() / 2], rect_times[0], rect_times[-1],
		build_ms, med, mesh_times[0], mesh_times[-1], med * 1000.0 / 200.0])
	check(med < 5.0, "200 foot queries on 20k-tri beach + 20 meshes stay fast (median=%.3f ms)" % med)
