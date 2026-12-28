extends SceneTree
## Hedges as they were measured, on what tests/planting.py made in the folder that follows `--`: a clipped one along a bend, a round bush, and one far from the origin that climbs.

const Hedges := preload("res://addons/anka_world/planting/hedges.gd")
var failed := 0


func expect(ok: bool, what: String) -> void:
	if ok: return
	failed += 1
	push_error(what)


func _initialize() -> void:
	var folder: String = OS.get_cmdline_user_args()[0].path_join("planting/plants")
	var bend := PackedVector3Array()
	for i in 41: bend.append(Vector3(i * 0.5, 0, 0.004 * i * i))
	var climb := PackedVector3Array()
	for i in 25: climb.append(Vector3(-4200 + i * 0.5, 30 + i * 0.1, 900 - i * 0.2))
	var bush := PackedVector3Array([Vector3(40, 0, 3), Vector3(40.8, 0, 3), Vector3(41.6, 0, 3)])
	for one in [[bend, 1.6, 3.0, {}], [climb, 0.9, 1.4, {"near": 15.0, "piece": 5.0}], [bush, 1.5, 1.2, {}]]: shape(folder, one[0], one[1], one[2], one[3])
	refuses(folder)
	# Only then is anything in the tree.
	await process_frame
	for at in [Vector3.ZERO, Vector3(-3000, 40, 8000)]: await comes(folder, at)
	if failed == 0: print("ANKA HEDGES OK")
	quit(1 if failed else 0)


func same(n: int, v: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	out.fill(v)
	return out


func shape(folder: String, line: PackedVector3Array, wide: float, high: float, more: Dictionary) -> void:
	var hedges := Hedges.new()
	root.add_child(hedges)
	expect(hedges.open(folder, more), "The book does not open")
	expect(hedges.plant("row", line, same(line.size(), wide), same(line.size(), high), Color(0.25, 0.3, 0.2)), "The hedge is refused")
	var long := 0.0
	for i in range(1, line.size()): long += line[i].distance_to(line[i - 1])
	var got := hedges.counts()
	expect(got.hedges == 1 and absf(got.metres - long) < 0.01 and got.twigs > 8.0 * long * high, "Too thin: %s" % got)
	var forms := {"body": 0, "leaves": 0, "shade": 0}
	for node: MeshInstance3D in hedges.get_children():
		var data := node.mesh.surface_get_arrays(0)
		var at: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var facing: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
		var cards: bool = uv[0].y > 0.5
		forms["leaves" if cards else "shade" if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY else "body"] += 1
		# Twigs reach out of it by half their length, and no more.
		var loose := 0.45 if cards else 0.14
		var top := -INF
		for i in at.size():
			var p := node.position + at[i]
			expect(p.is_finite() and facing[i].is_normalized(), "A corner that is nowhere")
			expect(uv[i].x >= 0.0 and uv[i].x <= 1.0 and (uv[i].y > 0.5 if cards else uv[i].y < 0.5), "A corner wears the wrong half of the page")
			var near := INF
			var foot := 0.0
			for k in line.size() - 1:
				var q := Geometry3D.get_closest_point_to_segment(Vector3(p.x, line[k].y, p.z), line[k], line[k + 1])
				var d := Vector2(p.x - q.x, p.z - q.z).length()
				if d < near: near = d; foot = q.y
			expect(near < wide * 0.5 + loose, "It is broader than it was measured: %.2f" % near)
			expect(p.y - foot < high + loose and p.y - foot > -0.45 - (0.3 if cards else 0.0), "It is higher than it was measured, or hangs: %.2f" % (p.y - foot))
			top = maxf(top, p.y - foot)
		expect(top > high * 0.75, "It is lower than it was measured: %.2f of %.2f" % [top, high])
		# Whatever is hidden at once is short.
		expect(node.mesh.get_aabb().get_longest_axis_size() < maxf(high, hedges.profile.piece * 1.5) + 1.5, "A piece as long as a street")
	expect(forms.body == 2 * forms.leaves and forms.shade == forms.leaves and forms.leaves <= ceili(long / hedges.profile.piece) and forms.leaves >= maxi(1, floori(long / hedges.profile.piece)), "A form is missing: %s" % forms)
	# No hole between two pieces: bodies of one form touch.
	hedges.update(line[0])
	hedges.light(Vector3.ONE)
	for mat in hedges.materials(): expect(mat.get_shader_parameter("eye") == line[0] and mat.get_shader_parameter("whole").w == 1.0, "It does not know where the eye is")
	# Dark and light photographs give dark and light leaves.
	var one: Vector4 = hedges.materials()[0].get_shader_parameter("whole")
	hedges.plant("row", line, same(line.size(), wide), same(line.size(), high), Color(0.12, 0.15, 0.1))
	var two: Vector4 = hedges.materials()[-1].get_shader_parameter("whole")
	expect(two.y < one.y and two.y > 0.3, "Its colour is not that of the photograph: %s, %s" % [one, two])
	hedges.clear()
	expect(hedges.get_child_count() == 0 and hedges.counts().hedges == 0, "Something is left")
	# The same hedge twice is the same hedge.
	hedges.plant("row", line, same(line.size(), wide), same(line.size(), high))
	expect(hedges.counts().twigs == got.twigs, "It grows otherwise each time")
	hedges.free()


func refuses(folder: String) -> void:
	var hedges := Hedges.new()
	root.add_child(hedges)
	hedges.open(folder)
	expect(hedges.book.plants.row.has("twig") and hedges.book.plants.row.form == "hedge", "The book does not say how long a twig is")
	hedges.free()
	# A hedge is asked for its own place, a tree for its root.
	var code: String = load("res://addons/anka_world/planting/leaf.gdshader").code
	expect(code.contains("whole.a > 0.0 ? VERTEX : MODEL_MATRIX[3].xyz"), "A long hedge changes its form all at once")


## A street of forty hedges, of which those near the eye stand, one more in each frame, and none is left behind.
func comes(folder: String, at: Vector3) -> void:
	var hedges := Hedges.new()
	root.add_child(hedges)
	hedges.open(folder, {"far": 50.0})
	for i in 40: expect(hedges.note("row", PackedVector3Array([at + Vector3(i * 20.0, 0, 5), at + Vector3(i * 20.0 + 4.0, 0, 5)]), same(2, 0.8), same(2, 1.2)), "It is not noted")
	expect(hedges.get_child_count() == 0, "A hedge that is only noted stands already")
	hedges.light(Vector3(1, 2, 3))
	hedges.rehearse(at)
	expect(hedges.get_child_count() > 0, "Nothing is rehearsed")
	for i in 5: await process_frame
	expect(hedges.get_child_count() == 0 and hedges.materials().is_empty() and hedges.counts() == {"hedges": 0, "metres": 0.0, "panes": 0, "twigs": 0}, "A rehearsal leaves a hedge behind")
	var made := 0
	while hedges.follow(at): made += 1
	# Three steps at least for each of the three, which are one piece long. A step ends after 3 ms: a slow machine takes more of them.
	expect(made >= 9 and hedges.counts().hedges == 3, "Near the eye stand %d after %d steps" % [hedges.counts().hedges, made])
	for mat in hedges.materials(): expect(mat.get_shader_parameter("daylight") == Vector3(1, 2, 3), "One that came later is dark")
	hedges.fill(at + Vector3(400, 0, 0))
	expect(hedges.counts().hedges == 5 and hedges.materials().size() == 15, "Halfway stand %s" % hedges.counts())
	for node: Node3D in hedges.get_children(): expect(absf(node.position.x - at.x - 400.0) < 60.0, "One was left behind")
	hedges.clear()
	expect(not hedges.follow(at) and hedges.get_child_count() == 0, "Cleared, it still grows")
	# One as long as a street grows a little in each frame, and is let go when somebody drives on before it is done.
	var long := PackedVector3Array([at + Vector3(0, 0, 5), at + Vector3(60, 0, 5)])
	hedges.note("row", long, same(2, 0.8), same(2, 1.2))
	var most := 0
	for i in 7:
		var before := hedges.get_child_count()
		hedges.follow(at)
		most = maxi(most, hedges.get_child_count() - before)
	expect(most == 2 and hedges.get_child_count() < 12, "%d meshes in one frame" % most)
	hedges.follow(at + Vector3(900, 0, 0))
	expect(hedges.get_child_count() == 0 and hedges.materials().is_empty() and hedges.counts().hedges == 0 and not hedges.follow(at + Vector3(900, 0, 0)), "Half a hedge is left behind")
	hedges.fill(at)
	expect(hedges.counts().hedges == 1 and hedges.get_child_count() >= 24, "It does not come back whole")
	# Incremental leaf building under a tight budget produces bit-for-bit identical meshes to fill().
	var full_h := Hedges.new()
	var inc_h := Hedges.new()
	root.add_child(full_h)
	root.add_child(inc_h)
	full_h.open(folder, {"far": 50.0, "twigs": 16.0})
	inc_h.open(folder, {"far": 50.0, "twigs": 16.0})
	var seg := PackedVector3Array([at + Vector3(0, 0, 5), at + Vector3(12, 0, 5)])
	full_h.note("row", seg, same(2, 1.2), same(2, 2.0))
	inc_h.note("row", seg, same(2, 1.2), same(2, 2.0))
	full_h.fill(at)
	var inc_steps := 0
	while inc_h._follow(at, 1): inc_steps += 1
	expect(inc_steps > 10 and inc_h.counts() == full_h.counts() and inc_h.get_child_count() == full_h.get_child_count(),
		"Incremental hedge did not match fill (steps=%d, %s vs %s)" % [inc_steps, inc_h.counts(), full_h.counts()])
	for ci in full_h.get_child_count():
		var a0: Array = (full_h.get_child(ci).mesh as ArrayMesh).surface_get_arrays(0)
		var a1: Array = (inc_h.get_child(ci).mesh as ArrayMesh).surface_get_arrays(0)
		expect(a0[Mesh.ARRAY_VERTEX] == a1[Mesh.ARRAY_VERTEX] and a0[Mesh.ARRAY_INDEX] == a1[Mesh.ARRAY_INDEX],
			"Incremental hedge mesh differs on child %d" % ci)
	full_h.free()
	inc_h.free()
	hedges.free()
