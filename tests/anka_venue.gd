extends SceneTree
## Synthetic stops written by tests/venue.py. Run with -- WORK.

const Venue := preload("res://addons/anka_world/streets/venue.gd")
const Underfoot := preload("res://addons/anka_world/underfoot.gd")
var errors := 0


class SampleScans:
	extends RefCounted
	var folder := "sample"
	var rows := {"stone": {"metres": [1., 1.]}}
	func has(key: String) -> bool: return rows.has(key)
	func image(_key: String, _channel: String) -> Image:
		var out := Image.create(8, 8, false, Image.FORMAT_RGB8)
		out.fill(Color(.5, .5, .5))
		return out


func check(ok: bool, what: String) -> void:
	if ok: return
	errors += 1
	printerr(what)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var work := OS.get_cmdline_user_args()[0]
	for key: String in ["pier", "garden"]:
		var venue := Venue.new()
		root.add_child(venue)
		var folder := work.path_join(key)
		check(not venue.open(folder, {"id": "different"}), "A stop took the wrong survey")
		var blob := FileAccess.get_file_as_bytes(folder.path_join("venue.bin"))
		var manifest := FileAccess.get_file_as_string(folder.path_join("venue.json"))
		var broken := blob.duplicate()
		broken[-1] ^= 1
		check(not venue.open_from_bytes(manifest, broken, {"id": key}), "The venue accepted corrupt geometry")
		var bad: Dictionary = JSON.parse_string(manifest)
		bad.tone[0] = 0
		var invalid := Venue.new()
		root.add_child(invalid)
		check(not invalid.open_from_bytes(JSON.stringify(bad), blob, {"id": key}), "The tone range overlaps the land")
		bad = JSON.parse_string(manifest)
		for field in ["first", "x", "z", "cell", "columns", "rows", "unit"]:
			var missing := bad.duplicate(true)
			missing.land.erase(field)
			check(not invalid.open_from_bytes(JSON.stringify(missing), blob, {"id": key}), "Missing height header field " + field)
		for pair in [["cell",0], ["rows",1], ["columns",3.5], ["rows",1e8], ["unit",-1]]:
			var wrong := bad.duplicate(true)
			wrong.land[pair[0]] = pair[1]
			check(not invalid.open_from_bytes(JSON.stringify(wrong), blob, {"id": key}), "Invalid height header " + str(pair))
		invalid.free()
		var look := {"water": false, "scans": SampleScans.new(),
			"ground": {"plants": "stone", "soil": "stone", "rock": "stone", "cliff": "stone"}}
		var loaded := venue.open(folder, {"id": key}, look) if key == "pier" else venue.open_from_bytes(manifest, blob, {"id": key})
		if not loaded:
			check(false, "Could not open " + key)
			venue.free()
			continue
		venue.follow(Vector3(1, 2, 1))
		var bench := venue.get_node("Bench") as MeshInstance3D
		check(bench.mesh.surface_get_material(0) != null and bench.mesh.surface_get_material(1) != null, "The slats lost their paint")
		var ground = venue.ground
		for needs in [Underfoot.HEIGHT, Underfoot.COUNTRY, Underfoot.FEET, Underfoot.WHEELS]:
			check(Underfoot.missing(ground, needs).is_empty(), "The venue lacks part of the ground contract")
		check(not ground.knows(-22, 0) and is_nan(ground.floor_at(-22, 0)), "The ground continues outside the stop")
		check(not ground.opens(Vector3(-14, 2, -10), Vector3(-3, 2, -10), .21, .20), "A body crossed a house")
		check(ground.opens(Vector3(-14, 2, -3), Vector3(15, 2, -3), .21, .20), "A body cannot cross a clear aisle")
		check(ground.body_clear(Transform3D(Basis.IDENTITY, Vector3(9, 2, -4)), Vector2(1.0, 2.25)), "The parking lot is obstructed")
		var seat: Dictionary = venue.seats.one
		var frame: Transform3D = seat.seat
		check(frame.basis.z.dot(Vector3.LEFT) > .999, "The bench faces away from its table")
		check(is_equal_approx(seat.cup.y, seat.food.y) and seat.cup.y > frame.origin.y, "Cup and plate need the same table top")
		check(frame.origin.distance_to(seat.food) > .55 and frame.origin.distance_to(seat.food) < 1.1, "The table is out of reach")
		var cup: Transform3D = frame.affine_inverse()*seat.cup_rest
		check(cup.origin.distance_to(Vector3(.2, .39, -.47)) < .001, "The cup moved relative to a seated person")
		var level := 2.21 if key == "pier" else 2.26
		var corner := Vector2(9.25, -12.3) if key == "pier" else Vector2(6.4, -12)
		check(absf(ground.floor_at(corner.x, corner.y) - level) < .005, "Feet lost the level edge")
		check(absf(ground.base(corner.x, corner.y) - level) < .005, "Wheels disagree with the floor")
		if key == "pier":
			check(venue.land.material.get_shader_parameter("water") == 0.5, "The beach shader lacks the local water level")
			if venue.has_method("_ground_picture"):
				var tones := PackedByteArray([134,116,76, 195,172,129, 82,107,72, 97,113,119])
				var photo: Image = venue.call("_ground_picture", 2, 2, tones)
				check(photo != null and photo.has_mipmaps(), "The ground lacks filtered colour")
				if photo != null:
					check(photo.get_pixel(0, 0).a8 == 0 and photo.get_pixel(1, 0).a8 == 0, "Soil or sand has grass grain")
					check(photo.get_pixel(0, 1).a8 > 200 and photo.get_pixel(1, 1).a8 == 0, "The green mask mixes leaves and water")
					check(photo.get_pixel(1, 0).r8 == 195, "The green mask changed the palette")
			else:
				check(false, "No coverage channel on RGB ground")
			check(absf(ground.floor_at(1, 13) - 2) < .001 and is_nan(ground.floor_at(7, 13)), "Walking over open water or falling off the deck")
			check(not ground.opens(Vector3(3, 2, 14), Vector3(5, 2, 14), .2, .2), "A body went through a rail")
			check(ground.opens(Vector3(2, 2, -3), Vector3(2, 2, 10), .2, .2), "The head of the pier is closed")
		else:
			check(ground.room(Vector3(-15, 2, -14), .21), "An invisible trunk blocks the path")
			var door: Transform3D = venue.doors.a
			check(ground.opens(door*Vector3(0,0,-1),door*Vector3(0,0,1),.21,.20), "The door still has a wall")
			check(absf(ground.floor_at(6, 3.5) - 2.7) < .01, "The stair differs from the visual run")
			check(ground.opens(Vector3(6, 3.3, 1.5), Vector3(6, 2.1, 5.5), .2, .2), "A body cannot descend the steps")
		venue.free()
	if errors == 0: print("ANKA VENUE OK")
	quit(int(errors > 0))
