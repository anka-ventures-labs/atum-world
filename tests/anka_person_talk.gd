extends SceneTree
# Speech (words.gd), facial expressions & lids (face.gd), and keyed gestures (gestures/play.gd)
# tested with two invented languages and both made-up body sizes.
const Fixture := preload("person_fixture.gd")
const Words := preload("res://addons/anka_world/people/words.gd")
const Face := preload("res://addons/anka_world/people/face.gd")
const Wrists := preload("res://addons/anka_world/people/wrists.gd")
const Gestures := preload("res://addons/anka_world/gestures/play.gd")

const ALL_SHAPES := ["open", "oh", "eh", "ff", "shut", "teeth", "smile_l", "smile_r", "grin", "squint", "inner", "outer_l", "outer_r", "frown", "sneer", "press", "sad"]
const STUDIO_SHAPES := ["open", "oh", "eh", "ff", "shut", "teeth", "smile_l", "smile_r", "grin", "squint", "inner", "outer_l", "outer_r", "frown", "sneer", "press", "sad", "lid_half", "lid", "wide"]

var failed := false


class WarnCatcher extends Logger:
	var warnings: Array[String] = []

	func _log_error(_fn: String, _file: String, _line: int, code: String, rationale: String, _notify: bool, error_type: int, _bt: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			warnings.append(rationale if rationale else code)


func check(ok: bool, what: String) -> void:
	if ok: return
	failed = true
	push_error(what)


func _initialize() -> void:
	run.call_deferred()


# Invented language A: Kora (open vowels + labial/dental/velar stops, 4.6 syl/s)
static func read_kora(text: String) -> Array:
	const MAP := {"k": "K", "b": "M", "p": "M", "m": "M", "f": "F", "v": "F", "t": "T", "n": "T", "l": "T", "r": "R", "a": "a", "o": "o", "u": "u", "e": "E", "i": "i"}
	var out := []
	for raw in text.split(" ", false):
		var mark := ""
		var word := raw
		while word.length() > 0 and word[-1] in ",.!?":
			mark = word[-1]
			word = word.left(-1)
		var syls := []
		var cur := ""
		for ch in word.to_lower():
			var s: String = MAP.get(ch, "")
			if not s: continue
			cur += s
			if s in Words.VOWELS:
				syls.append({"of": cur, "long": 1.0})
				cur = ""
		if cur:
			if syls.is_empty(): syls.append({"of": cur, "long": 0.9})
			else: syls[-1].of += cur
		if syls.is_empty(): continue
		out.append({"word": word, "sounds": syls, "pause": Words.MARKS.get(mark, 0.0), "mark": mark, "loud": 1.0, "shouts": false, "weight": 1.0})
	return out


# Invented language B: Veln (clipped syllables, spread/rounded contrasts, 5.4 syl/s)
static func read_veln(text: String) -> Array:
	const MAP := {"f": "F", "m": "M", "p": "M", "d": "T", "s": "T", "n": "T", "l": "T", "v": "F", "r": "R", "a": "A", "e": "e", "o": "O", "u": "u", "i": "i"}
	var out := []
	for raw in text.split(" ", false):
		var mark := ""
		var word := raw
		while word.length() > 0 and word[-1] in ",.!?":
			mark = word[-1]
			word = word.left(-1)
		var syls := []
		var cur := ""
		for ch in word.to_lower():
			var s: String = MAP.get(ch, "")
			if not s: continue
			cur += s
			if s in Words.VOWELS:
				syls.append({"of": cur, "long": 0.95})
				cur = ""
		if cur:
			if syls.is_empty(): syls.append({"of": cur, "long": 0.85})
			else: syls[-1].of += cur
		if syls.is_empty(): continue
		out.append({"word": word, "sounds": syls, "pause": Words.MARKS.get(mark, 0.0), "mark": mark, "loud": 1.05 if mark == "!" else 1.0, "shouts": false, "weight": 1.0})
	return out


func _make_face_mesh(shape_names: Array) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for sname: String in shape_names:
		mesh.add_blend_shape(sname)
	var verts := PackedVector3Array([Vector3(0, 0, 0), Vector3(0.1, 0, 0), Vector3(0, 0.1, 0)])
	var norms := PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	var blends := []
	for i in shape_names.size():
		var b := []
		b.resize(Mesh.ARRAY_MAX)
		b[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0.01, 0), Vector3(0.1, 0.01, 0), Vector3(0, 0.11, 0)])
		b[Mesh.ARRAY_NORMAL] = norms
		blends.append(b)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, blends)
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	return inst


func _make_eye_rig(with_lid_bones: bool) -> Skeleton3D:
	var rig := Skeleton3D.new()
	var head := rig.add_bone("Head")
	rig.set_bone_rest(head, Transform3D(Basis.IDENTITY, Vector3(0, 1.55, 0)))
	for side: Array in [["L", 0.032], ["R", -0.032]]:
		var eye := rig.add_bone(side[0] + "Eye")
		rig.set_bone_parent(eye, head)
		rig.set_bone_rest(eye, Transform3D(Basis.IDENTITY, Vector3(side[1], 0.08, 0.08)))
		if with_lid_bones:
			var lid := rig.add_bone(side[0] + "EyeBlinkTop")
			rig.set_bone_parent(lid, head)
			rig.set_bone_rest(lid, Transform3D(Basis.IDENTITY, Vector3(side[1], 0.095, 0.09)))
	rig.reset_bone_poses()
	return rig


func _shape_value(mesh: MeshInstance3D, sname: String) -> float:
	var idx: int = mesh.find_blend_shape_by_name(sname)
	return mesh.get_blend_shape_value(idx) if idx >= 0 else -1.0


func _test_words() -> void:
	var langs := [
		["Kora", Callable(self, "read_kora"), 4.6, "Kaba tola, mona fupa! Tala kora bama."],
		["Veln", Callable(self, "read_veln"), 5.4, "Fema dori, sela puro? Mefa veln dara!"],
	]
	for lang: Array in langs:
		var lname: String = lang[0]
		var reader: Callable = lang[1]
		var pace: float = lang[2]
		var text: String = lang[3]
		var line := Words.line(text, reader, 4.0, pace)
		check(line.syllables >= 6 and line.ends > 1.3 and line.ends <= 4.0,
			"%s line invalid: syl=%d ends=%.3f" % [lname, line.syllables, line.ends])

		# Step through the whole line at 60 Hz; mouth opens > 0.3 while said and shuts at end
		var peak_open := 0.0
		var dt := 1.0 / 60.0
		var at_1_2_step := PackedFloat32Array()
		var steps := ceili((line.ends + 0.1) / dt)
		for tick in steps:
			var elapsed := (tick + 1) * dt
			line.at(line.t + dt)
			peak_open = maxf(peak_open, line.mouth[0])
			if absf(elapsed - 1.2) < dt * 0.5:
				at_1_2_step = line.mouth.duplicate()
		check(peak_open > 0.3, "%s mouth never opened past 0.3 (peak=%.4f)" % [lname, peak_open])
		check(line.over(), "%s line did not finish at t=%.3f (ends=%.3f)" % [lname, line.t, line.ends])
		for k in 6:
			check(absf(line.mouth[k]) < 1e-4, "%s mouth[%d] not shut at end: %.5f" % [lname, k, line.mouth[k]])

		# Jump straight forward to 1.2 s on a fresh line, then jump back from end to 1.2 s
		var fresh := Words.line(text, reader, 4.0, pace)
		fresh.at(1.2)
		var at_1_2_fwd := fresh.mouth.duplicate()
		fresh.at(fresh.ends)
		for k in 6:
			check(absf(fresh.mouth[k]) < 1e-4, "%s fresh line not shut at ends: %.5f" % [lname, fresh.mouth[k]])
		fresh.at(1.2)
		var at_1_2_back := fresh.mouth.duplicate()

		check(at_1_2_step.size() == 6, "%s missed 1.2 s sample" % lname)
		for k in 6:
			var diff_step := absf(at_1_2_step[k] - at_1_2_fwd[k])
			var diff_back := absf(at_1_2_back[k] - at_1_2_fwd[k])
			check(diff_step < 1e-4, "%s mouth[%d] at 1.2 s differs step vs jump: %.6f vs %.6f" % [lname, k, at_1_2_step[k], at_1_2_fwd[k]])
			check(diff_back < 1e-6, "%s mouth[%d] at 1.2 s differs back vs fwd: %.6f vs %.6f" % [lname, k, at_1_2_back[k], at_1_2_fwd[k]])


func _test_face() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 2.0)
	holder.add_child(cam)
	cam.make_current()

	# 1. Bone-lid face with full shape set
	var rig_b := _make_eye_rig(true)
	holder.add_child(rig_b)
	var mesh_b := _make_face_mesh(ALL_SHAPES)
	rig_b.add_child(mesh_b)
	var face_b := Face.new()
	face_b.setup(rig_b, [[0.032, 1.63, 0.08], [-0.032, 1.63, 0.08]], Vector3.ZERO, [mesh_b], 17)
	face_b.set_process(false)
	holder.add_child(face_b)

	# Timed mood returns to prior mood across 20, 60, and 144 Hz
	for hz: int in [20, 60, 144]:
		var dt := 1.0 / float(hz)
		face_b.mood("smile")
		face_b.at_once = true
		face_b._process(dt)
		check(face_b.feels() == "smile", "Base mood not smile at %d Hz" % hz)
		var smile_before := _shape_value(mesh_b, "smile_l")
		check(smile_before > 0.7, "Smile shape did not engage at %d Hz: %.4f" % [hz, smile_before])

		face_b.mood("angry", 0.45)
		check(face_b.feels() == "angry", "Timed mood did not become angry at %d Hz" % hz)
		for _i in ceili(0.25 / dt): face_b._process(dt)
		check(face_b.feels() == "angry", "Timed mood ended too early at %d Hz" % hz)
		check(_shape_value(mesh_b, "frown") > 0.5, "Angry frown did not rise at %d Hz: %.4f" % [hz, _shape_value(mesh_b, "frown")])

		# Advance past 0.45 s and let smile ease back in
		for _i in ceili(0.90 / dt): face_b._process(dt)
		check(face_b.feels() == "smile", "Timed mood did not return to smile at %d Hz: %s" % [hz, face_b.feels()])
		check(_shape_value(mesh_b, "smile_l") > 0.7 and _shape_value(mesh_b, "frown") < 0.05,
			"Face did not return to smile shapes at %d Hz: smile=%.3f frown=%.3f" % [hz, _shape_value(mesh_b, "smile_l"), _shape_value(mesh_b, "frown")])

	# Plain fields: says drives mouth shapes, talking drives unscripted speech
	face_b.mood("neutral")
	face_b.at_once = true
	face_b._process(1.0 / 60.0)
	var line := Words.line("Kaba tola, mona fupa! Tala kora.", Callable(self, "read_kora"), 3.2, 4.6)
	face_b.says = line
	var peak_face_open := 0.0
	var t := 0.0
	for _i in 220:
		t += 1.0 / 60.0
		line.at(t)
		face_b._process(1.0 / 60.0)
		peak_face_open = maxf(peak_face_open, _shape_value(mesh_b, "open"))
	check(peak_face_open > 0.3, "Face mouth never opened > 0.3 on says line (peak=%.4f)" % peak_face_open)
	check(line.over() and _shape_value(mesh_b, "open") < 0.02,
		"Face mouth stayed open after says ended: %.4f" % _shape_value(mesh_b, "open"))
	face_b.says = null

	face_b.talking = true
	var talk_peak := 0.0
	for _i in 90:
		face_b._process(1.0 / 60.0)
		talk_peak = maxf(talk_peak, _shape_value(mesh_b, "open") + _shape_value(mesh_b, "oh") + _shape_value(mesh_b, "eh"))
	check(talk_peak > 0.2, "Face talking=true produced no mouth motion (peak=%.4f)" % talk_peak)
	face_b.talking = false

	# Bone lids: pose(1.0, ...) rotates LEyeBlinkTop / REyeBlinkTop bones
	face_b.pose(1.0, Vector2.ZERO, 0.0)
	var lid_rot := rig_b.get_bone_pose_rotation(rig_b.find_bone("LEyeBlinkTop")).get_angle()
	check(absf(lid_rot - Face.SHUT) < 0.02, "Bone lid did not rotate by SHUT: %.4f vs %.4f" % [lid_rot, Face.SHUT])
	face_b.pose(0.0, Vector2.ZERO, 0.0)
	var lid_open := rig_b.get_bone_pose_rotation(rig_b.find_bone("LEyeBlinkTop")).get_angle()
	check(lid_open < 0.01, "Bone lid did not reopen: %.4f" % lid_open)

	# 2. Shape-lid face (like studio_life.gd)
	var rig_s := _make_eye_rig(false)
	holder.add_child(rig_s)
	var mesh_s := _make_face_mesh(STUDIO_SHAPES)
	rig_s.add_child(mesh_s)
	var face_s := Face.new()
	face_s.setup(rig_s, [[0.032, 1.63, 0.08], [-0.032, 1.63, 0.08]], Vector3.ZERO, [mesh_s], 23)
	face_s.set_process(false)
	holder.add_child(face_s)

	face_s.pose(1.0, Vector2.ZERO, 0.0)
	check(absf(_shape_value(mesh_s, "lid") - 1.0) < 0.01 and _shape_value(mesh_s, "lid_half") < 0.01,
		"Shape lid shut wrong: lid=%.3f half=%.3f" % [_shape_value(mesh_s, "lid"), _shape_value(mesh_s, "lid_half")])
	face_s.pose(0.5, Vector2.ZERO, 0.0)
	check(absf(_shape_value(mesh_s, "lid_half") - 1.0) < 0.01 and _shape_value(mesh_s, "lid") < 0.01,
		"Shape lid half wrong: half=%.3f lid=%.3f" % [_shape_value(mesh_s, "lid_half"), _shape_value(mesh_s, "lid")])
	face_s.pose(-0.28, Vector2.ZERO, 0.0, "surprised")
	check(absf(_shape_value(mesh_s, "wide") - 0.28 / 0.30) < 0.02,
		"Shape lid wide wrong: wide=%.3f" % _shape_value(mesh_s, "wide"))

	# 3. Partial-shape body + skin shader: missing shapes are left out without error
	var rig_p := _make_eye_rig(false)
	holder.add_child(rig_p)
	var mesh_p := _make_face_mesh(["open", "smile_l"])
	rig_p.add_child(mesh_p)
	var shader := Shader.new()
	shader.code = "shader_type spatial; uniform vec4 brows; uniform vec4 folds; void fragment() { ALBEDO = vec3(brows.x + folds.x); }"
	var skin_mat := ShaderMaterial.new()
	skin_mat.shader = shader
	var face_p := Face.new()
	face_p.setup(rig_p, [], Vector3.ZERO, [mesh_p], 31, skin_mat)
	face_p.set_process(false)
	holder.add_child(face_p)
	face_p.mood("smile")
	face_p.at_once = true
	face_p._process(1.0 / 60.0)
	check(_shape_value(mesh_p, "smile_l") > 0.7, "Partial-shape face did not set existing shape smile_l")

	# 4. Distance settings (near and seen): beyond `seen`, no blend shape is written
	face_s.near = 4.0
	face_s.seen = 9.0
	face_s.mood("neutral")
	face_s.at_once = true
	face_s._process(1.0 / 60.0)
	cam.position = Vector3(0, 1.6, 12.0) # beyond seen (9 m)
	face_s.mood("angry")
	face_s.at_once = true
	for _i in 20: face_s._process(1.0 / 60.0)
	check(_shape_value(mesh_s, "frown") < 0.001,
		"Face beyond seen wrote frown=%.4f" % _shape_value(mesh_s, "frown"))
	cam.position = Vector3(0, 1.6, 6.0) # between near (4 m) and seen (9 m)
	for _i in 30: face_s._process(1.0 / 60.0)
	check(_shape_value(mesh_s, "frown") > 0.5,
		"Face between near and seen did not express angry: frown=%.4f" % _shape_value(mesh_s, "frown"))

	holder.free()


func _test_gestures() -> void:
	# 1. Unknown gesture returns null and leaves active gesture untouched
	var active := Gestures.play("wave")
	check(active != null, "Built-in gesture 'wave' did not play")
	var missing := Gestures.play("does_not_exist_xyz")
	check(missing == null, "Unknown gesture did not return null")
	var active_before := active.id
	var ok_unknown := missing != null
	check(not ok_unknown and active.id == active_before, "Unknown gesture changed active state")

	# 2. add(rows): new gesture works; duplicate id warns and keeps existing row
	var custom_id := "invented_salute_check"
	var salute_pose := {"R": Vector3(-0.14, 1.60, 0.14), "Rp": Vector3(0.4, -0.8, 0.3), "Rh": "flat", "nod": -0.05}
	var catcher := WarnCatcher.new()
	OS.add_logger(catcher)
	Gestures.add({custom_id: {"walk": true, "keys": [[0.0, {}], [0.35, salute_pose], [0.9, {}]]}})
	var warns_after_new := catcher.warnings.size()
	check(warns_after_new == 0, "Adding a new gesture emitted unexpected warning: %s" % [catcher.warnings])
	var custom_play := Gestures.play(custom_id)
	check(custom_play != null and is_equal_approx(Gestures.length(custom_id), 0.9), "Added custom gesture did not register cleanly")

	var orig_nod_len := Gestures.length("nod")
	Gestures.add({"nod": {"keys": [[0.0, {}], [3.5, {"nod": 0.5}], [4.0, {}]]}})
	var dup_warned := catcher.warnings.size() > warns_after_new
	OS.remove_logger(catcher)
	check(dup_warned, "add() with an existing id ('nod') did not emit a warning")
	check(is_equal_approx(Gestures.length("nod"), orig_nod_len),
		"add() with existing id overwrote 'nod': %.3f vs %.3f" % [Gestures.length("nod"), orig_nod_len])

	# 3. Broken-off two-arm gesture lets go of both arms within 0.5 s across sizes & framerates
	for size: float in Fixture.SIZES:
		var book := Fixture.new(size)
		var person := book.spawn({"like": "guest"})
		root.add_child(person)
		var actor: Fixture.Actor = person.figure
		actor.player.stop()
		actor.set_process(false)
		var holds: Node = actor.rig.get_node_or_null("Contacts")
		if holds: holds.active = false
		actor.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var rig: Skeleton3D = actor.rig
		var wrists := Wrists.new(rig)
		var chest_rest := (rig.get_bone_global_rest(wrists.hands.left.upper).origin + rig.get_bone_global_rest(wrists.hands.right.upper).origin) * 0.5
		var arm_scale: float = (wrists.hands.right.to_elbow.length() + wrists.hands.right.to_wrist.length()) / float(Gestures.WROTE.arm)

		actor.player.play("Idle", 0.0)
		rig.reset_bone_poses()
		actor.player.advance(1.0 / 60.0)
		var idle_l := rig.get_bone_global_pose(rig.find_bone("LeftHand")).origin
		var idle_r := rig.get_bone_global_pose(rig.find_bone("RightHand")).origin

		for hz: int in [20, 60, 144]:
			var dt := 1.0 / float(hz)
			var g := Gestures.play("hands_up", 5.0)
			check(g != null, "Built-in hands_up failed to play")

			# Run 0.6 s so both hands are clearly raised
			for _i in ceili(0.6 / dt):
				g.step(dt)
			rig.reset_bone_poses()
			actor.player.advance(dt)
			var p_up := Gestures.pose(g.one, g.t)
			for side: String in ["left", "right"]:
				var s := "L" if side == "left" else "R"
				var share: float = clampf(p_up[s + "w"], 0.0, 1.0) * g.share()
				var at: Vector3 = chest_rest + (p_up[s] - Gestures.WROTE.chest) * arm_scale
				wrists.place(side, at, p_up[s + "e"], p_up[s + "p"], Vector3.ZERO, p_up[s + "b"], share)
			var up_l := rig.get_bone_global_pose(rig.find_bone("LeftHand")).origin
			var up_r := rig.get_bone_global_pose(rig.find_bone("RightHand")).origin
			check(up_l.y - idle_l.y > 0.3 * size and up_r.y - idle_r.y > 0.3 * size,
				"hands_up size %s %d Hz did not raise both hands: dL=%.3f dR=%.3f" % [size, hz, up_l.y - idle_l.y, up_r.y - idle_r.y])

			# Break off the gesture and step for 0.5 s: both arms must be let go
			g.ends = true
			for _i in ceili(0.5 / dt):
				g.step(dt)
			check(g.share() <= 1e-4, "Broken gesture kept weight %.4f after 0.5 s (size %s, %d Hz)" % [g.share(), size, hz])

			rig.reset_bone_poses()
			actor.player.advance(dt)
			var p_end := Gestures.pose(g.one, g.t)
			for side: String in ["left", "right"]:
				var s := "L" if side == "left" else "R"
				var share: float = clampf(p_end[s + "w"], 0.0, 1.0) * g.share()
				var at: Vector3 = chest_rest + (p_end[s] - Gestures.WROTE.chest) * arm_scale
				wrists.place(side, at, p_end[s + "e"], p_end[s + "p"], Vector3.ZERO, p_end[s + "b"], share)
			var end_l := rig.get_bone_global_pose(rig.find_bone("LeftHand")).origin
			var end_r := rig.get_bone_global_pose(rig.find_bone("RightHand")).origin
			check(end_l.distance_to(idle_l) < 0.002 and end_r.distance_to(idle_r) < 0.002,
				"Broken gesture held arms after 0.5 s (size %s, %d Hz): errL=%.4f errR=%.4f" % [size, hz, end_l.distance_to(idle_l), end_r.distance_to(idle_r)])
		person.free()


func run() -> void:
	_test_words()
	_test_face()
	_test_gestures()
	if not failed:
		print("ANKA PERSON TALK OK: two invented languages, face moods/lids/distances, and gestures")
	quit(1 if failed else 0)
