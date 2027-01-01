extends SceneTree
## Tests addons/anka_world/streets/furniture.gd on the two contrasting invented towns built by tests/street_furniture.py:
##   - VN dense old quarter (right-hand traffic)
##   - GB wide boulevard with driveways (left-hand traffic)
## Checks: MultiMesh per block, near + far LOD handoff & triangle savings, sign atlas UVs,
## solid == drawn in town.footing (upright solid, flush non-blocking, no phantom solids),
## car knock-over breakaway via roadside/furniture.gd + Blow.land, night lighting, and draw/memory cost before & after.

const Town := preload("res://addons/anka_world/streets/town.gd")
const StreetFurniture := preload("res://addons/anka_world/streets/furniture.gd")
const Blow := preload("res://addons/anka_world/blow.gd")

var failed := false


func check(ok: bool, msg: String) -> void:
	if not ok:
		failed = true
		push_error("FAIL: " + msg)


func _initialize() -> void:
	_run.call_deferred()


func _tri_count(mesh: Mesh) -> int:
	if mesh == null: return 0
	var total := 0
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		if arrays[Mesh.ARRAY_INDEX]:
			total += arrays[Mesh.ARRAY_INDEX].size() / 3
		elif arrays[Mesh.ARRAY_VERTEX]:
			total += arrays[Mesh.ARRAY_VERTEX].size() / 3
	return total


func _verify_town(work: String, tag: String) -> Dictionary:
	var town := Town.new()
	root.add_child(town)
	town.open(work.path_join("town_" + tag))
	town.fill(Vector3.ZERO)

	var mem_before := Performance.get_monitor(Performance.MEMORY_STATIC)
	var objs_before := Performance.get_monitor(Performance.OBJECT_COUNT)
	var nodes_before := town.get_child_count()

	var furn := StreetFurniture.new()
	root.add_child(furn)
	var ok := furn.open(work.path_join("furn_" + tag), town.footing)
	check(ok, tag + ": furniture.open() returned false")
	if not ok:
		furn.free()
		town.free()
		return {}

	var mem_after := Performance.get_monitor(Performance.MEMORY_STATIC)
	var objs_after := Performance.get_monitor(Performance.OBJECT_COUNT)

	check(furn.draw_nodes > 0, tag + ": no draw nodes created")
	check(furn.near_nodes > 0, tag + ": no near MultiMesh nodes created")
	check(furn.far_nodes > 0, tag + ": no far LOD MultiMesh nodes created")
	check(furn.sign_nodes > 0, tag + ": no sign atlas MultiMesh nodes created")
	check(furn.plates.get_shader_parameter("map") != null, tag + ": sign atlas texture not bound")

	# Verify MultiMesh per block & far LOD mesh has strictly fewer triangles than near mesh for every upright kind.
	var near_tris := {}
	var far_tris := {}
	var near_end := {}
	var far_begin := {}
	for child in furn.get_children():
		if not child is MultiMeshInstance3D: continue
		var n: String = child.name
		if n.ends_with(" shade") or n == "signs" or n == "shelter glass" or n == "signal lights": continue
		var tris := _tri_count(child.multimesh.mesh)
		if n.ends_with(" far"):
			var base := n.trim_suffix(" far")
			far_tris[base] = tris
			far_begin[base] = child.visibility_range_begin
		else:
			near_tris[n] = tris
			near_end[n] = child.visibility_range_end
	for kind in far_tris:
		check(far_tris[kind] < near_tris.get(kind, 999999), "%s: far mesh for %s (%d tris) is not lighter than near (%d tris)" % [tag, kind, far_tris[kind], near_tris.get(kind, 0)])
		check(is_equal_approx(far_begin[kind], near_end[kind]), "%s: LOD handoff gap for %s (near_end=%.2f, far_begin=%.2f)" % [tag, kind, near_end[kind], far_begin[kind]])

	# Verify solid == drawn in town.footing: every upright item is found by footing.furniture_near() at its exact XZ.
	var set_data: Dictionary = furn.plan.set
	var styles: Dictionary = furn.plan.styles
	var upright_checked := 0
	var flush_checked := 0
	for kind in set_data:
		var flat := bool(styles[kind].get("flat", false))
		for row in set_data[kind]:
			var p := Vector2(float(row.at[0]), float(row.at[2]))
			var nearby := town.footing.furniture_near(p, 0.35)
			var exact := false
			for obs in nearby:
				if (obs[0] as Vector2).distance_to(p) < 0.05:
					exact = true
					break
			if flat:
				check(not exact, "%s: flat %s at %s should NOT be a solid obstacle" % [tag, kind, str(p)])
				flush_checked += 1
			else:
				check(exact, "%s: drawn %s at %s is missing from footing solids" % [tag, kind, str(p)])
				upright_checked += 1
	check(upright_checked >= 15, "%s: too few upright solids checked (%d)" % [tag, upright_checked])
	check(flush_checked >= 1, "%s: no flush drainage items checked (%d)" % [tag, flush_checked])

	# Verify night lighting activates lamp pools & sign retroreflection.
	furn.lit(-0.2)
	check(float(furn.ware.get_shader_parameter("lit")) > 1.0, tag + ": night lamp emission not lit")
	check(float(furn.plates.get_shader_parameter("glow")) > 0.01, tag + ": night sign retroreflection not enabled")
	furn.step(0.016, Vector3.ZERO)
	furn.lit(0.5)
	check(float(furn.ware.get_shader_parameter("lit")) < 0.01, tag + ": daytime lamp emission still on")

	var stats := {
		"tag": tag,
		"draw_nodes": furn.draw_nodes,
		"near_nodes": furn.near_nodes,
		"far_nodes": furn.far_nodes,
		"sign_nodes": furn.sign_nodes,
		"mem_kb": roundi((mem_after - mem_before) / 1024.0),
		"objs_delta": int(objs_after - objs_before),
		"town_nodes": nodes_before,
		"upright": upright_checked,
	}

	furn.free()
	town.free()
	return stats


func _verify_breakaway(work: String) -> void:
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)

	var town := Town.new()
	root.add_child(town)
	town.open(work.path_join("town_vn"))
	town.fill(Vector3.ZERO)

	var furn := StreetFurniture.new()
	furn.breakaway = true
	root.add_child(furn)
	check(furn.open(work.path_join("furn_vn"), town.footing), "breakaway: open failed")

	# Find the first sign post trigger body.
	var target_body: StaticBody3D = null
	var target_key := ""
	for k in furn._slots:
		if k.begins_with("post:") and is_instance_valid(furn._slots[k].body):
			target_key = k
			target_body = furn._slots[k].body
			break
	check(target_body != null, "breakaway: no sign post trigger body created")
	if target_body != null:
		var block_key: String = furn._slots[target_key].block_key
		check(town.footing.blocks.has(block_key), "breakaway: sign post missing from footing.blocks")
		# Weak tap must NOT knock it over.
		var tap := Blow.of(target_body.global_position + Vector3(0, 0.7, 0), Vector3.FORWARD, 2.0, 4.0, "car", {"on": target_body})
		var tap_res := Blow.land(tap)
		check(tap_res.is_empty() and furn.broken_fixtures.is_empty(), "breakaway: weak tap should not knock over sign post")
		check(town.footing.blocks.has(block_key), "breakaway: weak tap removed footing block")

		# Strong car blow MUST knock it over, spawn roadside/furniture.gd fixture, hide MultiMesh instance, and free footing block.
		var hit := Blow.of(target_body.global_position + Vector3(0, 0.7, 0), Vector3.FORWARD, 6000.0, 500.0, "car", {"on": target_body})
		var hit_res := Blow.land(hit)
		check(hit_res.get("broke", false), "breakaway: car blow did not break sign post")
		check(furn.broken_fixtures.size() == 1, "breakaway: expected 1 spawned roadside/furniture.gd fixture")
		check(not town.footing.blocks.has(block_key), "breakaway: broken post still blocking footing.blocks")
		check(furn._slots[target_key].broken, "breakaway: slot not marked broken")
		check(furn.hidden_count >= 2, "breakaway: expected post and attached sign plate(s) hidden, got %d" % furn.hidden_count)
		if DisplayServer.get_name() != "headless":
			var pair: Array = furn._slots[target_key].near
			var hidden_t: Transform3D = (pair[0] as MultiMesh).get_instance_transform(int(pair[1]))
			check(hidden_t.origin.y < -9000.0, "breakaway: MultiMesh instance not hidden after knock-over")

		# Step physics and verify the spawned roadside/furniture.gd fixture breaks and moves.
		for _i in 20:
			await physics_frame
		var spawned := furn.broken_fixtures[0]
		check(spawned.broken, "breakaway: spawned roadside/furniture.gd did not release under Jolt")
		check(spawned.body.global_position.distance_to(spawned.global_position) > 0.1, "breakaway: knocked-over post did not travel")

	furn.free()
	town.free()
	floor_body.free()
	await physics_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Pass work folder built by tests/street_furniture.py")
		quit(1)
		return
	var work := args[0]
	var vn := _verify_town(work, "vn")
	var gb := _verify_town(work, "gb")
	await _verify_breakaway(work)
	if not failed:
		print("ANKA STREET FURNITURE OK | VN nodes=%d (near=%d far=%d signs=%d) mem=+%dKB upright=%d | GB nodes=%d (near=%d far=%d signs=%d) mem=+%dKB upright=%d" % [
			vn.draw_nodes, vn.near_nodes, vn.far_nodes, vn.sign_nodes, vn.mem_kb, vn.upright,
			gb.draw_nodes, gb.near_nodes, gb.far_nodes, gb.sign_nodes, gb.mem_kb, gb.upright,
		])
	quit(int(failed))
