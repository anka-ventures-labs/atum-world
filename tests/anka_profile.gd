extends SceneTree
# Reads the two surveys of tests/land_profile.py exactly as an app or the page does.
const Profile := preload("res://addons/anka_world/landscape/profile.gd")
var failed := false
var checks := 0


func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed = true
		push_error(message)


func check(folder: String, dry: bool) -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("index.json")))
	var count := 0
	var first := Profile.new()
	for entry: Dictionary in catalog.segments:
		var part := Profile.new()
		var path := folder.path_join(entry.file)
		var buffer := FileAccess.get_file_as_bytes(path)
		var read := part.open(path) if count == 0 else part.decode(buffer)
		expect(read, "did not read " + path)
		if not read: return
		expect(part.id == entry.id and part.points.size() == 3, "wrong part or point count")
		expect(part.base_x == entry.base_x and part.base_z == entry.base_z, "origin does not match")
		expect(part.offsets.size() == (5 if dry else 3), "wrong cross section")
		expect(part.interval(part.s[0] - 1) == 0 and part.interval(part.s[-1] + 1) == 1, "end spans")
		expect(part.interval(part.s[1]) == 1 and part.interval(part.s[1] - .01) == 0, "span search")
		expect(part.forward(1).is_equal_approx(Vector3.BACK if dry else Vector3.RIGHT), "bearing reversed")
		expect(part.lon[1] == 22.25 if dry else absf(part.lon[1]) > 179.99, "geographic coordinates")
		expect(absf(part.lat[2] + (.01 * (count + 1) if dry else 0.0)) < .00000001, "latitude")
		expect(part.flags[1] == 9 + count * 2 and part.lanes[1] == (4 if dry else 2), "lane facts")
		expect(absf(part.width[0] - (12.2 if dry else 7.0)) < .001, "road width")
		expect(absf(part.shoulder[0] - (0.0 if dry else 1.2)) < .001, "shoulder")
		expect(is_nan(part.shore[0]) if dry else part.shore[0] == -8.25, "shore position")
		var at := part.offsets.size()
		expect(absf(part.heights[at] - (2311.0 if dry else -2.3)) < .0001, "terrain height")
		expect(part.colors[at + 1] == 0x112234, "terrain colour")
		expect(part.cover[at] == ("R" if dry else "O").unicode_at(0), "land cover")
		expect(part.points[1].y == (2305.0 if dry else 4.0) + 0.25 * (1 + 2 * count), "deck height")
		if dry:
			expect(part.buildings.is_empty() and part.building_lonlat.is_empty(), "extra house")
		else:
			expect(part.buildings.size() == 6 and part.building_lonlat.size() == 2, "missing house")
			expect(absf(part.buildings[0] - part.points[1].x) < .002 and absf(part.buildings[1] + part.base_z - 11.0574) < .001, "house footprint misplaced")
			expect(part.buildings[2] == 14.0 and part.buildings[3] == 7.0 and part.buildings[4] == 32.5 and part.buildings[5] == 5.0, "house dimensions")
		if count == 0: first = part
		else:
			var shift := Vector3(first.base_x - part.base_x, 0.0, first.base_z - part.base_z)
			expect(first.points[-1] + shift == part.points[0] and first.s[-1] == part.s[0], "seam drift")
			expect(first.heights.slice(-at) == part.heights.slice(0, at), "terrain differs across seam")
			expect(first.colors.slice(-at) == part.colors.slice(0, at), "colour differs across seam")
		# A bad download must not invalidate a part still in use.
		var last := part.points[-1]
		expect(not part.open(path + ".missing") and not part.decode(buffer.slice(0, 39)), "empty part accepted")
		expect(not part.decode(buffer.slice(0, -1)), "short part accepted")
		buffer[buffer.size() - 1] ^= 1
		expect(not part.decode(buffer) and part.points[-1] == last and part.id == entry.id, "changed after a damaged part")
		count += 1
	expect(count == 2, "both parts must run")


func _initialize() -> void:
	var root := OS.get_cmdline_user_args()[0]
	check(root.path_join("dry/packed"), true)
	check(root.path_join("wet/packed"), false)
	if not failed: print("ANKA PROFILE OK ", checks)
	quit(1 if failed else 0)
