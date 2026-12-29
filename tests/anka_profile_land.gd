extends SceneTree
## At walking and wheel height across a winding mountain climb and a bridge over open water.
const Profile := preload("../addons/anka_world/landscape/profile.gd")
const Land := preload("../addons/anka_world/landscape/profile_land.gd")
const Underfoot := preload("../addons/anka_world/underfoot.gd")
var failed := false
var checks := 0


func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok and not failed:
		failed = true
		push_error(message)


func check(folder: String, wet: bool) -> void:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("index.json")))
	var previous := Land.new()
	var last := Profile.new()
	var count := 0
	var lots := 0
	var trees := 0
	var host := Node3D.new()
	for entry: Dictionary in index.segments:
		var profile := Profile.new()
		if not profile.open(folder.path_join(entry.file)):
			expect(false, "missing source")
			return
		var bytes := FileAccess.get_file_as_bytes(folder.path_join(entry.land))
		var land := Land.new()
		expect(not land.begin(profile, {"land": bytes.slice(0, -1)}), "short packet")
		if count: expect(not land.begin(last, {"land": bytes}), "wrong road")
		var options := {"land": bytes, "side":"left" if wet else "right", "plants": {"T": 8.0}, "paint": {"line_centre": {"width": .14, "apart": .1}}}
		if count == 0:
			expect(land.begin(profile, options), "incremental build")
			var steps := 0
			while not land.advance(20):
				steps += 1
				if steps > 100000:
					expect(false, "terrain build stalled")
					return
			expect(steps > 0, "budget ignored")
		else:
			expect(land.build(profile, options), "direct build")
		expect(Underfoot.missing(land, Underfoot.COUNTRY).is_empty(), "unknown terrain contract")
		expect(Underfoot.missing(land, Underfoot.FEET).is_empty(), "unknown walking contract")
		expect(Underfoot.missing(land, Underfoot.WHEELS).is_empty(), "unknown driving contract")
		var shown := land.draw(host)
		expect(shown != null and shown.get_parent() == host and shown.get_child_count() >= 2, "missing scenery")
		expect(land.has_sea() == wet, "wrong water")
		if not count:
			expect(not land.walls.is_empty(), "missing bridge or tunnel walls")
			for wall: Array in land.walls:
				expect(wall.size() == 6 and wall[4] > wall[5], "wall without vertical bounds")
			var road: MeshInstance3D = shown.get_node("Road")
			var paint: PackedVector2Array = road.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
			for row in [20,26,30]:
				var left := paint[row*3].y
				var right := paint[row*3+2].y
				expect(left+right == profile.lanes[row], "paint changed the total lane count")
				expect(paint[row*3+1].y == .5 * profile.lanes[row], "inconsistent lane transition")
				if row == 26:
					expect(left-right == (1 if wet else -1), "unassigned lane on wrong side")
				else: expect(left == right, "unbalanced lane paint")
			var facade: MeshInstance3D = shown.get_node("Walls")
			expect(facade.material_override is ShaderMaterial and facade.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2].size() == 16, "missing facade layout")
		expect(not land.inside(1e6, 1e6) and is_nan(land.floor_at(1e6, 1e6)), "outside ground")
		expect(is_finite(land.height_at(1e6, 1e6)), "no fallback for plants")
		for i in profile.s.size() - 1:
			for t in [0.0, .37, .82]:
				var station := lerpf(profile.s[i], profile.s[i + 1], t)
				for off in [-2.4, 0.0, 2.4]:
					var here := land.deck(station, off)
					if off == 0:
						expect(here.distance_to(profile.points[i].lerp(profile.points[i + 1], t)) < .003, "centreline changed")
					expect(land.inside(here.x, here.z), "hole in pavement")
					expect(absf(land.base(here.x, here.z) - here.y) < .003, "wheel above road")
					expect(absf(land.floor_height_at(here) - here.y) < .003, "shoe above road")
					expect(land.kind_at(here.x, here.z) == "road", "wrong surface")
		if count == 0:
			var where := land.deck(profile.s[15], 20.0)
			expect(not land.body_clear(Transform3D(Basis.IDENTITY, where), Vector2(1, 1)), "house without walls")
			var a := land.deck(profile.s[29])
			var b := land.deck(profile.s[30])
			expect(land.opens(a, b, .25, .35), "blocked path on road")
			expect(land.body_clear(Transform3D(Basis.IDENTITY, a), Vector2(.9, 2.1)), "clear road blocked")
			if wet:
				var bridge := land.deck(profile.s[52])
				var beneath := land.height_at(bridge.x, bridge.z)
				expect(bridge.y - beneath > 8, "bridge filled to deck")
				expect(is_nan(land.floor_height_at(Vector3(bridge.x, beneath, bridge.z))), "walking on the sea")
		else:
			var shift := Vector3(last.base_x - profile.base_x, 0.0, last.base_z - profile.base_z)
			for d in [-2.5, 0., 2.5]:
				var along := profile.s[0]
				expect((previous.deck(along, d) + shift).distance_to(land.deck(along, d)) < .001, "open deck seam")
		lots += land.blocks.size()
		trees += land.foliage.get("T", PackedVector3Array()).size()
		count += 1
		previous = land
		last = profile
	expect(count == 2 and lots == 1, "missing house or section")
	expect(trees > 0, "vegetation not placed")
	host.free()


func crossing() -> void:
	var surface := preload("../addons/anka_world/landscape/profile_surface.gd").new()
	for y in [13.0, 5.0]:
		var i := surface.points.size()
		surface.points.append_array(PackedVector3Array([Vector3(-8,y,-8),Vector3(8,y,-8),Vector3(0,y,8)]))
		expect(surface.add(i, i + 1, i + 2), "bad crossing")
	expect(surface.sample(0,0,13.2).x == 13 and surface.sample(0,0,5.6).x == 5, "wrong road at underpass")


func _initialize() -> void:
	crossing()
	var folder := OS.get_cmdline_user_args()[0]
	check(folder.path_join("hairpin"), false)
	check(folder.path_join("estuary"), true)
	expect(checks > 9000, "both roads were not checked")
	if not failed: print("ANKA PROFILE LAND OK ", checks)
	quit(1 if failed else 0)
