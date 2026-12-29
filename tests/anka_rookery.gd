extends SceneTree
## Exercise opposite tides against two invented, bounded beaches.

const Rookery := preload("res://addons/anka_world/shore/rookery.gd")
const Seal := preload("res://addons/anka_world/shore/elephant_seal.gd")
const CALLS := "res://assets/sounds/elephant_seals"
var errors := 0

class Bank:
	var slope := Vector2(0.04, -0.09)
	var base := 1.1

	func knows(x: float, z: float) -> bool:
		return absf(x) < 12 and absf(z) < 7

	func height_at(x: float, z: float) -> float:
		assert(knows(x, z))
		return base + slope.dot(Vector2(x, z))


func check(ok: bool, what: String) -> void:
	if ok: return
	errors += 1
	printerr(what)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var shore := Bank.new()
	var first := _beach(shore, Vector3.ZERO, .1, CALLS)
	var same := _beach(shore, Vector3.ZERO, .1, "")
	check(first == same, "Optional audio changed the distribution")
	shore.slope = Vector2(-.16, 0)
	shore.base = -2.0
	var reverse := _beach(shore, Vector3(-2, 9, 1), -2.25, CALLS)
	check(reverse != first, "Placement ignored the reversed slope")
	for tide in [4.0, -2.25]:
		var colony := Rookery.new()
		root.add_child(colony)
		if tide < 0: shore.slope = Vector2(.4, .5)
		check(colony.setup(shore, Vector3.ZERO, tide) == 0, "Flooded or steep beach accepted")
		check(colony.get_child_count() == 0 and not colony.is_processing(), "Empty colony cost")
		colony.free()
	for bull in [false, true]:
		_anatomy(bull)
	if not errors: print("ANKA ROOKERY OK")
	quit(1 if errors else 0)


func _beach(shore: Bank, centre: Vector3, tide: float, calls: String) -> Array:
	var colony := Rookery.new()
	root.add_child(colony)
	var count := colony.setup(shore, centre, tide, calls)
	check(count > 8 and count <= 40 and colony.seals.size() == count, "Population %d" % count)
	var heads := []
	var males := 0
	for a: Dictionary in colony.seals:
		if a.bull: males += 1
		var pose: Transform3D = a.pose
		var unit := pose.basis.x.length()
		check(unit > .43 and unit <= 1.001, "Unexpected size")
		for i in 9:
			var p: Vector3 = pose * Vector3(-2.5 + i * .625, 0, 0)
			check(shore.knows(p.x, p.z), "Outside shore")
			var y := shore.height_at(p.x, p.z)
			check(absf(y - p.y) < .005 and y > tide, "Did not follow dry sand")
		for other: Array in heads:
			var closest := Geometry2D.get_closest_points_between_segments(a.a, a.b, other[0], other[1])
			check(closest[0].distance_to(closest[1]) >= a.radius + other[2], "Seals overlap")
		heads.append([a.a, a.b, a.radius, pose])
	check(males > 0 and males < count / 2.0, "Unexpected mix")
	check(colony.setup(shore, centre, tide, calls) == 0, "Loaded twice")
	var bodies := colony.find_children("*", "MultiMeshInstance3D", false, false)
	check(bodies.size() == 2, "One batch per body type")
	var shade := colony.get_node_or_null("Contact") as MeshInstance3D
	check(shade != null, "Missing diffuse ground contact")
	if shade:
		check(shade.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Shade casts a second shadow")
		var data := shade.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		check(vertices.size() >= count*15 and vertices.size() <= count*100, "Contact mesh budget")
		for v: Vector3 in vertices:
			var gap := v.y - shore.height_at(v.x,v.z)
			check(gap > .003 and gap < .025, "Floating ground contact")
		var index: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		for n in range(0,index.size(),3):
			var start := vertices[index[n]]
			var up := (vertices[index[n+2]] - start).cross(vertices[index[n+1]] - start)
			check(up.y > 0., "Contact triangle invisible from above")
	var speakers := colony.find_children("*", "AudioStreamPlayer3D", false, false)
	check(speakers.size() == int(not calls.is_empty()), "Optional sound")
	colony._process(7.0)
	if not speakers.is_empty():
		var player: AudioStreamPlayer3D = speakers[0]
		check(player.stream != null and player.stream.get_length() > .5, "No field recording")
		colony._process(.8)
		check(player.playing, "Head lifted without the recorded call")
		var before := player.volume_db
		colony.loss = 18
		colony._process(.1)
		check(player.volume_db < before, "Window loss ignored")
	colony.free()
	return heads


func _anatomy(bull: bool) -> void:
	var mesh := Seal.build(bull)
	var data := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	check(indices.size() < 9000 and verts.size() > 500, "Shape budget")
	var abdomen := 0.0
	var neck := 0.0
	for i in Seal.SIDES:
		var j := (i + 1) % Seal.SIDES
		var gut := Seal.GUT * Seal.SIDES
		var fold := Seal.NECK * Seal.SIDES
		abdomen += verts[gut + i].distance_to(verts[gut + j])
		neck += verts[fold + i].distance_to(verts[fold + j])
	check(absf(abdomen - 2.96) < .03 and absf(neck - 1.67) < .03, "Measured girths")
	var bounds := mesh.get_aabb()
	check(absf(bounds.end.x - 2.54) < .04 and absf(bounds.position.x + 2.54) < .04, "Length")
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		var n := (verts[c] - verts[a]).cross(verts[b] - verts[a])
		check(n.length_squared() > 1e-17 and n.dot(data[Mesh.ARRAY_NORMAL][a]) > 0, "Winding")
