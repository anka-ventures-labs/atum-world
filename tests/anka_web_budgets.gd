extends SceneTree
## Headless proof for browser performance budgets (Novino wishes 12 & 13):
## - surroundings.gd: min_frames, light_change, include_paint
## - vehicles/mirrors.gd + car.gd + streets/ride.gd: mirror budget options & player shadow_proxy
## - roadside/courts.gd: spatial court batching & shadow-only pass
## - fronts/fronts.gd: far_tile_merge, far_body_merge, far_shadows, move_step hysteresis, shade==0 gate, _wid skip
## - fronts/boards.gd: by_hand_scale, by_hand_strip_rows, GPU-merged strip path & empty-rows guard

const Surroundings := preload("res://addons/anka_world/surroundings.gd")
const Mirrors := preload("res://addons/anka_world/vehicles/mirrors.gd")
const Car := preload("res://addons/anka_world/vehicles/car.gd")
const Ride := preload("res://addons/anka_world/streets/ride.gd")
const Courts := preload("res://addons/anka_world/roadside/courts.gd")
const Fronts := preload("res://addons/anka_world/fronts/fronts.gd")
const Boards := preload("res://addons/anka_world/fronts/boards.gd")

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	ok = false
	push_error("ANKA WEB BUDGETS FAIL: " + what)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_surroundings()
	_test_mirrors_and_car_proxy()
	_test_courts_batching()
	_test_fronts_budgets()
	await _test_boards_merged()
	if ok:
		print("ANKA WEB BUDGETS OK, %d checks" % checks)
	quit(0 if ok else 1)


func _test_surroundings() -> void:
	var s_def := Surroundings.new()
	root.add_child(s_def)
	s_def.setup(Vector3(10, 4, 10), Vector3.ZERO)
	check(s_def.min_frames == 9 and is_equal_approx(s_def.light_change, 0.02) and s_def.include_paint,
		"Surroundings: defaults unchanged")
	check((s_def.cull_mask & Surroundings.PAINT) != 0, "Surroundings: default cull_mask includes PAINT")
	s_def.include_paint = false
	check((s_def.cull_mask & Surroundings.PAINT) == 0, "Surroundings: live include_paint=false strips PAINT from cull_mask")
	s_def.free()

	var s_bud := Surroundings.new()
	s_bud.min_frames = 30
	s_bud.light_change = 0.25
	s_bud.include_paint = false
	root.add_child(s_bud)
	s_bud.setup(Vector3(10, 4, 10), Vector3.ZERO)
	check((s_bud.cull_mask & Surroundings.PAINT) == 0, "Surroundings: setup respects include_paint=false")
	# Initial capture via cut=true sets _rest = 30.
	s_bud.position = Vector3.ZERO
	s_bud.sync(1.0, true)
	check(s_bud._rest == 30, "Surroundings: _rest uses min_frames (got %d)" % s_bud._rest)
	# Moving every frame for 29 frames must NOT trigger a new capture while _rest > 0.
	var prev_at := s_bud._at
	for i in 29:
		s_bud.position = Vector3(float(i + 1) * 5.0, 0.0, 0.0)
		s_bud.sync(1.0, false)
	check(s_bud._at == prev_at, "Surroundings: min_frames throttles mid-ride probe captures")
	# On frame 30 _rest reaches 0; a 10% light change (< 0.25) with no move must NOT refresh.
	s_bud.position = prev_at
	s_bud.sync(1.1, false)
	check(is_equal_approx(s_bud._light, 1.0), "Surroundings: light_change=0.25 ignores 10%% change")
	# A 40% light change (> 0.25) DOES refresh and resets _rest to 30.
	s_bud.sync(1.4, false)
	check(is_equal_approx(s_bud._light, 1.4) and s_bud._rest == 30, "Surroundings: light_change=0.25 triggers on 40%% change")
	while not s_bud.whole(): s_bud._went_on()
	s_bud.share()
	for i in Surroundings.WHOLE: s_bud._went_on()
	check(s_bud.reflection_mask == Surroundings.LAYER, "Surroundings: sharing a previously complete probe makes its new capture usable")
	s_bud.cull_mask &= ~1
	s_bud.include_paint = true
	check(s_bud.cull_mask & Surroundings.PAINT and not s_bud.cull_mask & 1, "Surroundings: toggling paint preserves a shared probe's other exclusions")
	s_bud.about(Vector3.ZERO, INF, true)
	s_bud.about(Vector3.ZERO, NAN, true)
	for i in 30: s_bud.about(Vector3.ZERO, 3.0)
	check(s_bud._light == 3.0, "Surroundings: non-finite samples cannot poison subsequent light refreshes")
	s_bud.free()


func _test_mirrors_and_car_proxy() -> void:
	var ride := Ride.new()
	check(not ride.light_shadows, "Ride: light_shadows defaults to false")
	ride.free()

	var fake_body := _FakeMirrorBody.new()
	var rows := [{"part": "left", "center": [-0.9, 1.0, -0.3], "span": [0.18, 0.11], "yaw": 0.0, "tilt": 0.0, "fov": 45.0, "toe": -0.1}]
	var m_def := Mirrors.new()
	root.add_child(m_def)
	m_def.setup(fake_body, rows)
	check(m_def.views.size() == 1 and m_def.views[0].viewport.size.x == 320, "Mirrors: default across=320")
	var cam_def: Camera3D = m_def.views[0].camera
	check(is_equal_approx(cam_def.far, 650.0) and (cam_def.cull_mask & Surroundings.SMALL) != 0,
		"Mirrors: default reach=650 and includes SMALL")
	m_def.free()

	var m_bud := Mirrors.new()
	m_bud.every = 4
	root.add_child(m_bud)
	m_bud.setup(fake_body, rows, 160, 220.0, false)
	check(m_bud.every == 4 and m_bud.views.size() == 1 and m_bud.views[0].viewport.size.x == 160, "Mirrors: budget across=160 and every=4")
	var cam_bud: Camera3D = m_bud.views[0].camera
	check(is_equal_approx(cam_bud.far, 220.0) and (cam_bud.cull_mask & Surroundings.SMALL) == 0,
		"Mirrors: budget reach=220 and excludes SMALL")
	m_bud.free()
	var small := Mirrors.new()
	root.add_child(small)
	small.setup(fake_body, [rows[0].merged({"span": [0.0, 0.1]}, true), rows[0]], 0, INF)
	check(small.views.size() == 1 and small.views[0].viewport.size.x >= 16 and is_finite(small.views[0].camera.far),
		"Mirrors: omit a degenerate pane and keep the next camera usable")
	small.free()
	fake_body.dispose()

	# The first car opens with its own fleet, before a take or restore.
	var town := Ride.Town.new()
	town.footing = Ride.Town.Footing.new()
	town.footing.places = [{"at": Rect2(-50, -50, 100, 100), "height": func(_x, _z): return 0.0}]
	root.add_child(town)
	var traffic := Ride.Traffic.new()
	traffic.net = Ride.Traffic.Network.new()
	traffic.net.setup({"side": "right", "lanes": [{"points": [0, 0, 0, 0, 0, -60], "speed": 10.0, "width": 4.0, "clear": 4.0, "next": []}]})
	var own := Ride.new()
	own.light_shadows = true
	own.fleet.near = 35.0
	root.add_child(own)
	var folder := "res://assets/cars/model_y"
	var options := {"throws": false, "probe": false, "mirror_every": 4, "mirror_across": 160, "mirror_reach": 220.0, "mirror_small": false,
		"plate": Image.create_empty(32, 16, false, Image.FORMAT_RGB8)}
	own.setup(town, {"own": folder, "models": [{"folder": folder}], "drivers": [], "traffic": traffic,
		"with": options.merged({"throws": true, "beam_shadows": false}, true)})
	var car := own.car
	var shade: MultiMeshInstance3D = own.fleet.distant.models[folder].shade
	check(car._shadow_proxy != null and car._shadow_proxy.mesh == shade.multimesh.mesh and car._shadow_proxy.material_override == shade.material_override,
		"Ride: first car borrows the fleet proxy before any swap")
	own.set_down(Transform3D.IDENTITY)
	var saved := own.state()
	_check_beam(car, "setup")
	var donor := {"id": "other", "folder": folder, "axles": Transform3D(Basis.IDENTITY, Vector3(0, 0, -20)), "remove": func(): return true}
	var first := car.lights
	check(own.take(donor) and car.lights != first, "Ride: take opens the donor car")
	_check_beam(car, "take")
	var second := car.lights
	own.restore(saved)
	check(car.lights != second, "Ride: restore reopens the saved car")
	_check_beam(car, "restore")
	options.shadow_mesh = shade.multimesh.mesh
	car.open(folder, options.merged({"inside": true}))
	check(car.lights.beam == null and car.mirrors.every == 4 and not car.mirrors.views.is_empty() and car.mirrors.views.all(func(v): return v.viewport.size.x == 160 and v.camera.far == 220.0 and not v.camera.cull_mask & Surroundings.SMALL),
		"Car: lamp suppression and cabin camera options pass through open")
	var proxy := car._shadow_proxy
	car.shadows(false)
	car.wear(Car.Wreck.new())
	check(not proxy.visible, "Car: wearing damage keeps proxy disabled")
	car.shadows(true)
	car.wear(null)
	check(proxy.visible and proxy.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and car._model.find_children("*", "MeshInstance3D", true, false).all(func(n): return n == proxy or n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
		"Car: only the proxy casts, including when there are plates")
	car.open(folder, {"throws": false})
	check(car._shadow_proxy == null and car._shades and not proxy.is_inside_tree(), "Car: reopen restores detailed shadows and detaches old proxy")
	car.open(folder, {"throws": true, "probe": false})
	check(car.lights.beam != null and car.lights.beam.shadow_enabled, "Car: low-beam headlight shadow_enabled defaults to true")
	car.open(folder, {"throws": true, "probe": false, "beam_shadows": false})
	check(car.lights.beam != null and not car.lights.beam.shadow_enabled, "Car: beam_shadows=false keeps headlight lit without shadow maps")
	own.free()
	town.free()


func _check_beam(car: Car, stage: String) -> void:
	car.lights.sync(car.body, 0.016, true, false, 0, 0.0, 0.0)
	var beam := car.lights.beam
	check(beam != null and beam.visible and beam.light_energy > 0.0 and not beam.shadow_enabled,
		"Ride: shadowless beam still lights the road after " + stage)


func _test_courts_batching() -> void:
	var ware := StandardMaterial3D.new()
	var rows := [
		{"sport": "tennis", "at": [0.0, 0.0, 0.0], "turn": 0.0, "size": [34.0, 16.0]},
		{"sport": "basketball", "at": [40.0, 0.0, 0.0], "turn": 0.3, "size": [28.0, 16.0]},
		{"sport": "pickleball", "at": [0.0, 0.0, 30.0], "turn": 0.0, "size": [18.0, 10.0]},
		{"sport": "badminton", "at": [30.0, 0.0, 30.0], "turn": 0.0, "size": [16.0, 9.0]},
		{"sport": "volleyball", "at": [60.0, 0.0, 30.0], "turn": 0.0, "size": [22.0, 13.0]},
		{"sport": "playground", "id": "pg1", "at": [15.0, 0.0, 60.0], "turn": 0.0, "size": [18.0, 14.0], "ring": [[6.0, 53.0], [24.0, 53.0], [24.0, 67.0], [6.0, 67.0]]},
		# Second distant cluster at x = 500 m
		{"sport": "tennis", "at": [500.0, 0.0, 0.0], "turn": 0.0, "size": [34.0, 16.0]},
		{"sport": "basketball", "at": [540.0, 0.0, 0.0], "turn": 0.0, "size": [28.0, 16.0]},
	]
	var raw := Courts.new()
	root.add_child(raw)
	raw.setup(rows, ware)
	var raw_meshes := 0
	for c in raw.get_children():
		for m in c.get_children():
			if m is MeshInstance3D: raw_meshes += 1
	check(raw.get_child_count() == rows.size() and raw_meshes >= 25,
		"Courts: unbatched creates per-court nodes (%d courts, %d meshes)" % [raw.get_child_count(), raw_meshes])
	raw.free()

	var batched := Courts.new()
	root.add_child(batched)
	batched.setup(rows, ware, {"batch_cell": 160.0, "surface_cell": 240.0, "shadow_cell": 80.0, "shadow_reach": 60.0})
	var vis_count := 0
	var sh_count := 0
	var non_mesh := 0
	for n in batched.get_children():
		if not n is MeshInstance3D:
			non_mesh += 1
			continue
		if n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			sh_count += 1
			check(is_equal_approx(n.visibility_range_end, 60.0 + 80.0 * 0.7),
				"Courts: batched shadow range = shadow_reach + shadow_cell * 0.7 (got %.2f)" % n.visibility_range_end)
		else:
			vis_count += 1
			check(n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"Courts: batched visible mesh casts no shadow directly")
	check(non_mesh == 0, "Courts: old per-court container nodes removed immediately (%d left)" % non_mesh)
	check(vis_count > 0 and sh_count > 0 and (vis_count + sh_count) < raw_meshes,
		"Courts: spatial batching cuts draw nodes (%d vis + %d sh < %d raw)" % [vis_count, sh_count, raw_meshes])
	batched.free()

	var nosh := Courts.new()
	root.add_child(nosh)
	nosh.setup(rows, ware, {"batch_cell": 160.0, "shadow_reach": 0.0})
	var nosh_sh := nosh.get_children().filter(func(n): return n is MeshInstance3D and n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	check(nosh_sh.is_empty(), "Courts: shadow_reach=0 produces zero SHADOWS_ONLY nodes")
	var first := nosh.get_child(0)
	var other := Node3D.new()
	nosh.add_child(other)
	var start := nosh.get_child_count()
	nosh.setup(rows.slice(0, 1), ware, {"batch_cell": 160.0, "surface_cell": INF, "surface_reach": 0.0, "wire_reach": 0.0, "net_reach": 0.0, "seen": 0.0, "shadow_reach": 0.0})
	check(is_instance_valid(first) and is_instance_valid(other), "Courts: appending a batch preserves earlier meshes and caller children")
	var appended := nosh.get_children().slice(start)
	check(not appended.is_empty() and appended.all(func(n): return n.visibility_range_end == 0.0), "Courts: zero visual reach stays unlimited without cell padding")
	nosh.free()


func _test_fronts_budgets() -> void:
	var f_def := Fronts.new()
	check(f_def.far_tile_merge == 1 and f_def.far_body_merge == 1 and f_def.far_shadows,
		"Fronts: far budget defaults unchanged")
	check(is_equal_approx(f_def.move_step, Fronts._STEP) and is_equal_approx(f_def.turn_dot, Fronts._TURN) and is_equal_approx(f_def.cull_spare, Fronts._SPARE),
		"Fronts: hysteresis defaults unchanged")
	# Hysteresis check on _moved() with synthetic index and raised move_step.
	f_def.index = {"sections": []}
	f_def._stood = Vector3.ZERO
	f_def.move_step = 8.0
	check(not f_def._moved(Vector3(4.0, 0.0, 0.0)), "Fronts: move_step=8 ignores 4 m movement")
	check(f_def._moved(Vector3(9.0, 0.0, 0.0)), "Fronts: move_step=8 triggers at 9 m movement")
	f_def.free()

	# Synthetic 2x2 tile far-merge + far_shadows + sparing hysteresis check via setup_from_bytes().
	var rec := PackedFloat32Array()
	var flat_arr := PackedFloat32Array()
	var sections := []
	for tx in 2:
		for tz in 2:
			var x0 := float(tx) * 100.0
			var z0 := float(tz) * 100.0
			var s_start := rec.size() / Fronts.FIELDS
			# 1 strip (20 floats): basis (12), kind=0, palette=0, storeys=2, seed=0.25, wide=6, high=3, ..., ...
			rec.append_array(PackedFloat32Array([
				1.0, 0.0, 0.0, x0,
				0.0, 1.0, 0.0, 0.0,
				0.0, 0.0, 1.0, z0,
				0.0, 0.0, 2.0, 0.25,
				6.0, 3.0, 0.0, 0.0,
			]))
			var b_start := rec.size() / Fronts.FIELDS
			# 1 rooftop body (kind=1)
			rec.append_array(PackedFloat32Array([
				1.0, 0.0, 0.0, x0 + 2.0,
				0.0, 1.0, 0.0, 6.0,
				0.0, 0.0, 1.0, z0 + 2.0,
				1.0, 0.0, 1.0, 0.5,
				4.0, 2.0, 4.0, 0.0,
			]))
			var f_start := flat_arr.size() / 4
			flat_arr.append_array(PackedFloat32Array([
				x0, 6.0, z0, 0.0,
				x0 + 6.0, 6.0, z0, 0.0,
				x0 + 6.0, 6.0, z0 + 6.0, 0.0,
			]))
			sections.append({
				"id": "t_%d_%d" % [tx, tz],
				"tile": [tx - 2, tz - 2],
				"low": [x0, 0.0, z0],
				"high": [x0 + 10.0, 10.0, z0 + 10.0],
				"strips": [s_start, 1],
				"blocks": [b_start, 1],
				"flats": [f_start, 3],
			})
	var styles := {
		"skins": {"plain": {"metres": 2.0, "rough": 0.85, "metal": 0.0}},
		"palettes": {"p0": {"wall": ["#c8c4bc", "plain"], "roof": ["#7c746c", "plain"], "accent": ["#9c948c", "plain"], "trim": ["#d8d4cc", "plain"], "frame": ["#444444", "plain"], "rail": ["#666666", "plain"], "base": ["#88847c", "plain"], "sign": ["#a8a49c", "plain"], "door": ["#605040", "plain"], "louvre": ["#707070", "plain"], "glass": ["#203040", 0.15], "clear": ["#ffffff", 0.1], "deck": ["#807870", "plain"], "plant": ["#445544", "plain"], "steel": ["#686c70", "plain"], "light": ["#ffddaa", 1.0], "led": ["#ffffff", 1.0], "led b": ["#ffeecc", 1.0], "lived": 0.5, "curtains": 0.5, "age": 0.1, "flood": 0.0}},
		"kinds": {
			"k0": {"left": 0.15, "right": 0.15, "sill": 0.3, "head": 0.15, "deep": 0.2, "out": 0.0, "rail": "solid", "back": "glass"},
			"k1": {"body": "box"},
		},
	}
	var idx_text := JSON.stringify({"version": 1, "fields": Fronts.FIELDS, "kinds": ["k0", "k1"], "palettes": ["p0"], "sections": sections})
	var rec_bytes := rec.to_byte_array()
	var flat_bytes := flat_arr.to_byte_array()

	var f1 := Fronts.new()
	root.add_child(f1)
	check(f1.setup_from_bytes(styles, idx_text, rec_bytes, flat_bytes, PackedByteArray()), "Fronts: f1 setup_from_bytes succeeds")
	check(f1.counted.tiles == 4, "Fronts: default far_tile_merge=1 builds 4 tiles (got %d)" % f1.counted.tiles)
	var f1_tris: int = f1.counted.far_triangles
	var f1_casters := f1.get_children().filter(func(n): return n is GeometryInstance3D and not (n is MultiMeshInstance3D and f1._strips.has(n)) and n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON).size()
	check(f1_casters == 8, "Fronts: default far_shadows=true casts shadows on all 4 bodies + 4 decks (%d)" % f1_casters)
	f1.free()

	# Asymmetric merge: far_tile_merge=0 clamps to 1, far_body_merge=2 exercises the strip_div != body_div branch.
	var f_asym := Fronts.new()
	f_asym.far_tile_merge = 0
	f_asym.far_body_merge = 2
	root.add_child(f_asym)
	check(f_asym.setup_from_bytes(styles, idx_text, rec_bytes, flat_bytes, PackedByteArray()), "Fronts: f_asym setup_from_bytes succeeds")
	check(f_asym.counted.tiles == 4 and f_asym.counted.far_triangles == f1_tris, "Fronts: asymmetric merge keeps 4 strip tiles and exact far triangles")
	var f_asym_nonstrip := f_asym.get_children().filter(func(n): return n is GeometryInstance3D and not (n is MultiMeshInstance3D and f_asym._strips.has(n))).size()
	check(f_asym_nonstrip == 2, "Fronts: far_body_merge=2 collapses 4 bodies + 4 decks into 1 body + 1 deck (got %d)" % f_asym_nonstrip)
	f_asym.free()

	var f2 := Fronts.new()
	f2.far_tile_merge = 2
	f2.far_body_merge = 2
	f2.far_shadows = false
	f2.sparing = true
	f2.move_step = 4.0
	f2.turn_dot = 0.992
	f2.cull_spare = 0.25
	f2.shade = 0.0
	root.add_child(f2)
	check(f2.setup_from_bytes(styles, idx_text, rec_bytes, flat_bytes, PackedByteArray()), "Fronts: f2 setup_from_bytes succeeds")
	check(f2.counted.tiles == 1, "Fronts: far_tile_merge=2 collapses 2x2 tiles into 1 (got %d)" % f2.counted.tiles)
	check(f2.counted.far_triangles == f1_tris, "Fronts: merged far triangles preserved (%d == %d)" % [f2.counted.far_triangles, f1_tris])
	var f2_deck_body_casters := f2.get_children().filter(func(n): return n is GeometryInstance3D and not (n is MultiMeshInstance3D and f2._strips.has(n)) and n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON).size()
	check(f2_deck_body_casters == 0, "Fronts: far_shadows=false disables shadow casting on far bodies & decks (%d left)" % f2_deck_body_casters)
	# Exercise sparing=true, move_step hysteresis, _wid signature caching, and shade=0 gating.
	f2.fill(Vector3.ZERO)
	check(not f2._moved(Vector3(3.0, 0.0, 0.0)), "Fronts: move_step=4 ignores 3 m shift")
	check(f2._moved(Vector3(5.0, 0.0, 0.0)), "Fronts: move_step=4 triggers on 5 m shift")
	var shade_vis0 := f2._shade_nodes.values().filter(func(n): return n.visible).size()
	check(shade_vis0 == 0, "Fronts: shade=0 leaves zero visible _shade_nodes (got %d)" % shade_vis0)
	check(f2._seen_nodes.size() > 0 and f2._mesh_sigs.size() > 0, "Fronts: _lay_spared caches per-node _wid signatures")
	f2.shade = 100.0
	f2.follow(Vector3.ZERO)
	var shade_vis1 := f2._shade_nodes.values().filter(func(n): return n.visible).size()
	check(shade_vis1 > 0, "Fronts: shade=100 enables _shade_nodes (got %d)" % shade_vis1)
	f2.shade = 0.0
	f2.follow(Vector3.ZERO)
	check(not f2._shade_nodes.is_empty() and f2._shade_nodes.values().all(func(n): return not n.visible), "Fronts: disabling shadows refreshes a stationary camera")
	f2.shade = 1e9
	f2.fill(Vector3(100, 0, 100))
	check(f2._stood == Vector3(100, 0, 100), "Fronts: without a lens use the actual observer even at unlimited shade")
	var lens := Camera3D.new()
	root.add_child(lens)
	lens.position = Vector3(0, 0, -15)
	lens.fov = 40.0
	f2.watched = lens
	f2.fill(lens.position)
	var first := f2._flat_sig
	check(not first.is_empty() and f2._flats.visible, "Fronts: walls behind the eye get a flat fallback")
	f2.sparing = false
	f2.follow(lens.position)
	check(f2._flat_sig.is_empty() and not f2._flats.visible, "Fronts: no stale fallback after toggling off")
	f2.sparing = true
	f2.follow(lens.position)
	check(f2._flat_sig == first and f2._flats.visible, "Fronts: same fallback can reappear")
	lens.position.x += 500.0
	f2.fill(lens.position)
	lens.position.x -= 500.0
	f2.fill(lens.position)
	check(not f2._flat_sig.is_empty() and Array(f2._flat_sig).all(func(id): return not first.has(id)), "Fronts: streamed walls have new signatures")
	f2.free()
	lens.free()


func _test_boards_merged() -> void:
	var b := Boards.new()
	check(is_equal_approx(b.by_hand_scale, 1.0) and b.by_hand_strip_rows == 30, "Boards: by_hand defaults unchanged")
	b.by_hand = true
	b.by_hand_scale = 0.625
	b.by_hand_strip_rows = 2
	root.add_child(b)
	var empty_tex := await b.draw([], {})
	check(empty_tex == null and not b._drawing, "Boards: empty rows returns null cleanly")
	var sh := Shader.new()
	sh.code = Boards._MERGE_SHADER
	check(sh.code.contains("uniform sampler2D looks") and sh.code.contains("uniform sampler2D shines"),
		"Boards: merge shader declares looks & shines samplers")
	# Interrupt after setup, before either readback. No renderer needed.
	b.draw(["A", "B", "C"], {})
	b.let_go()
	root.remove_child(b)
	await process_frame
	await process_frame
	check(not b._drawing and b._shines == null and b.get_child_count() == 0 and b._faces.is_empty(), "Boards: interrupted strip releases both viewports and all lettering")
	if DisplayServer.get_name() != "headless":
		root.add_child(b)
		var rows := []
		for i in 21: rows.append({"say": "", "look": "box", "tones": ["ff0000", "ffffff"]})
		for factor in [0.625, 0.6]:
			b.by_hand_scale = factor
			var picture := await b.draw(rows, {})
			var img := picture.get_image()
			var high := roundi(Boards.HIGH * factor)
			var end := rows.size() * high - 1
			check(img.get_height() == end + 1 and img.get_pixel(5, end).r > 0.4 and img.get_pixel(5, end).a > 0.08,
				"Boards: fractional scale preserves the bottom stripe of the partial last strip at %s" % factor)
			check(not b._drawing and b.get_child_count() == 0, "Boards: successful repeated draw leaves no scratch nodes")
	b.free()


class _FakeMirrorBody extends RefCounted:
	var pane: MeshInstance3D
	func _init() -> void:
		pane = MeshInstance3D.new()
		pane.mesh = QuadMesh.new()
	func node(part: String, role: String) -> MeshInstance3D:
		return pane if part == "left" and role == "mirror" else null
	func dispose() -> void:
		if is_instance_valid(pane): pane.free()
