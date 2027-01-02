extends SceneTree
## Verifies self-filming talk(), reading time + beat remap, hurry(), wall ray
## clearance, deterministic drift, returning moving inserts, and end-of-scene
## actor positions across two unlike invented settings:
##   (A) Two people of unlike height at a narrow kitchen table with a wall behind
##       one of them, in two invented languages.
##   (B) Three people on an open hillside, one on horseback, hurried then skipped.
##
## Headless check:
##   godot --headless --path . --quit-after 120 --script tests/anka_scenes.gd
## Draw six PNG frames of each setting (requires graphics device, no --headless):
##   godot --path . --quit-after 300 --script tests/anka_scenes.gd -- --draw /tmp/anka_scenes

const Cinema := preload("res://addons/anka_world/staging/cinema.gd")
const Capture := preload("res://addons/anka_world/lab/capture.gd")

const KITCHEN_FRAME := Transform3D(Basis(Vector3(0.913097, 0, 0.407742), Vector3(0, 1, 0), Vector3(-0.407742, 0, 0.913097)), Vector3(14.0, 2.0, -7.0))
const HILL_FRAME := Transform3D(Basis(Vector3(0.659983, 0, -0.751280), Vector3(0, 1, 0), Vector3(0.751280, 0, 0.659983)), Vector3(-22.0, 5.5, 11.0))
const WALL_X := 0.78

var cinema := Cinema.new()
var view := Camera3D.new()
var controls := Node.new()
var language := 0
var failed := false
var checks := 0
var draw_dir := ""
var capture_vp: SubViewport
var prop_root: Node3D


class PlaneSight extends RefCounted:
	var frame: Transform3D
	var wall_x: float

	func _init(f: Transform3D, x: float) -> void:
		frame = f
		wall_x = x

	func reach(from: Vector3, ray: Vector3, most: float) -> float:
		var a := frame.affine_inverse() * from
		var d := frame.basis.inverse() * ray
		if absf(d.x) < 1e-6: return most
		var t := (wall_x - a.x) / d.x
		if t > 0.0 and t < most: return t
		return most


func _initialize() -> void: run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failed = true
	push_error("FAIL: " + label)


static func project(cam: Camera3D, p: Vector3, aspect := 16.0 / 9.0) -> Vector3:
	var local := cam.global_transform.affine_inverse() * p
	var depth := -local.z
	if depth <= 0.01: return Vector3(-1.0, -1.0, depth)
	var half_y := depth * tan(deg_to_rad(cam.fov * 0.5))
	var half_x := half_y * aspect
	return Vector3(0.5 + local.x / (2.0 * half_x), 0.5 - local.y / (2.0 * half_y), depth)


func frame_of(place: String) -> Transform3D:
	return KITCHEN_FRAME if place == "galley" else HILL_FRAME


func resolve(token: Variant) -> String:
	if token is Array: return str(token[language])
	return str(token)


func make_actor(tag: String, data: Dictionary) -> Node3D:
	var actor := Node3D.new()
	actor.name = tag
	if draw_dir.is_empty(): return actor
	var eye_h := float(data.get("eye", 1.5))
	var seated := str(data.get("pose", "")) == "sit"
	var mounted := str(data.get("pose", "")) == "mount"
	var shirt: Color = data.get("color", Color(0.25, 0.45, 0.72))
	var skin := Color(0.86, 0.71, 0.58)
	var hair := Color(0.16, 0.12, 0.10)
	if mounted:
		# Simple horse beneath the rider so horseback height is obvious in PNGs.
		var horse := _box(Vector3(0.52, 0.62, 1.45), Color(0.42, 0.25, 0.14))
		horse.position = Vector3(0, 1.10, 0.05)
		actor.add_child(horse)
		var neck := _box(Vector3(0.24, 0.65, 0.28), Color(0.38, 0.22, 0.12))
		neck.position = Vector3(0, 1.58, -0.62)
		neck.rotation_degrees.x = 24.0
		actor.add_child(neck)
		var muzzle := _box(Vector3(0.20, 0.22, 0.42), Color(0.34, 0.19, 0.10))
		muzzle.position = Vector3(0, 1.82, -0.86)
		muzzle.rotation_degrees.x = -18.0
		actor.add_child(muzzle)
		for lx in [-0.18, 0.18]:
			for lz in [-0.52, 0.56]:
				var leg := _box(Vector3(0.11, 0.84, 0.11), Color(0.34, 0.20, 0.11))
				leg.position = Vector3(lx, 0.42, lz)
				actor.add_child(leg)
	var hip_y := 1.42 if mounted else (0.50 if seated else 0.86)
	var head_y := eye_h
	var neck_y := head_y - 0.17
	var torso_h := maxf(0.38, neck_y - hip_y)
	if not mounted and not seated:
		for sx in [-0.11, 0.11]:
			var leg := _cyl(0.075, hip_y, Color(0.20, 0.22, 0.28))
			leg.position = Vector3(sx, hip_y * 0.5, 0)
			actor.add_child(leg)
	elif seated:
		var thighs := _box(Vector3(0.36, 0.14, 0.42), Color(0.20, 0.22, 0.28))
		thighs.position = Vector3(0, hip_y, -0.14)
		actor.add_child(thighs)
		for sx in [-0.11, 0.11]:
			var shin := _cyl(0.065, hip_y, Color(0.20, 0.22, 0.28))
			shin.position = Vector3(sx, hip_y * 0.5, -0.32)
			actor.add_child(shin)
	var torso := _cyl(0.19, torso_h, shirt)
	torso.position = Vector3(0, hip_y + torso_h * 0.5, 0)
	actor.add_child(torso)
	var head := _sphere(0.125, skin)
	head.position = Vector3(0, head_y, 0)
	actor.add_child(head)
	var cap := _sphere(0.128, hair)
	cap.position = Vector3(0, head_y + 0.045, 0.025)
	cap.scale = Vector3(1.0, 0.78, 1.0)
	actor.add_child(cap)
	# Two dark eyes on the -Z face so gaze direction and eye line are unmistakable.
	for ex in [-0.044, 0.044]:
		var eye := _sphere(0.019, Color(0.05, 0.05, 0.06))
		eye.position = Vector3(ex, head_y + 0.005, -0.115)
		actor.add_child(eye)
	return actor


static func _mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.85
	return m


static func _box(sz: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	mi.mesh = b
	mi.material_override = _mat(col)
	return mi


static func _cyl(r: float, h: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	mi.mesh = c
	mi.material_override = _mat(col)
	return mi


static func _sphere(r: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	mi.mesh = s
	mi.material_override = _mat(col)
	return mi


func _kitchen_scene() -> Dictionary:
	var cast := {
		"tomas": {"at": [-0.52, 0.0, 0.0], "eye": 1.10, "name": "Tomas", "pose": "sit", "color": Color(0.24, 0.48, 0.76)},
		"mira": {"at": [0.52, 0.0, 0.0], "eye": 1.74, "name": "Mira", "color": Color(0.76, 0.30, 0.24)},
	}
	var lines := [
		["tomas", ["Tea?", "Would you like another cup of bitter mountain tea before the evening train leaves?"], 1.5],
		["mira", ["Yes.", "Yes, pour it slowly; we still have to check the ledger and lock the shutters before rain."], 1.5],
		["mira", ["Wait.", "Wait a moment, I left the brass keys on the windowsill right beside the tin kettle."], 1.5],
		["tomas", ["Here.", "Here they are, right next to your elbow on the narrow kitchen table."], 1.5],
	]
	var scene := Cinema.talk(cast, lines, {
		"place": "galley",
		"fit_reading": true,
		"drift": 0.015,
	})
	# Attach a timed beat and a returning moving insert to Mira's two-line shot (shot 1).
	scene.shots[1]["act"] = [[1.4, "mira", "reach"]]
	scene.shots[1]["insert"] = {
		"at": 1.6,
		"to": 2.4,
		"cam": {
			"from": [0.0, 1.48, 0.92],
			"to": [0.0, 1.24, 0.62],
			"look": [0.0, 0.84, 0.0],
			"fov": 32.0,
			"fov_to": 28.0,
			"drift": 0.0,
		},
	}
	return scene


func _hill_scene() -> Dictionary:
	var cast := {
		"guide": {"at": [-1.75, -0.20, 0.55], "eye": 1.56, "name": "Guide", "color": Color(0.20, 0.52, 0.34)},
		"rider": {"at": [0.20, 0.35, -1.60], "eye": 2.35, "name": "Rider", "pose": "mount", "color": Color(0.74, 0.42, 0.16)},
		"scout": {"at": [1.85, 0.12, 0.35], "eye": 1.66, "name": "Scout", "color": Color(0.26, 0.36, 0.68)},
	}
	var lines := [
		{"who": "guide", "text": ["Trail splits.", "The ridge trail splits below the cairn."], "time": 2.0},
		{"who": "rider", "text": ["Pass is clear.", "From up here the pass is clear beyond the pine line."], "time": 2.2},
		{"who": "scout", "text": ["Wind rises.", "Wind picks up fast once we cross the crest."], "time": 2.0},
		{"who": "guide", "to": "scout", "text": ["Keep right.", "Keep right of the scree and follow my pace."], "time": 2.0},
		{"who": "rider", "to": "guide", "text": ["Lead on.", "Lead on then, I will hold the rear."], "time": 2.2},
	]
	var scene := Cinema.talk(cast, lines, {"place": "ridge"})
	scene.shots[1]["act"] = [[0.8, "rider", "point"]]
	# Departure wide shot so actors walk forward to separated end spots on camera.
	var wide_cam: Dictionary = scene.shots[0].cam.duplicate(true)
	scene.shots.append({
		"time": 1.8,
		"go": [
			["guide", [-1.10, -0.10, -0.75], 1.2],
			["scout", [1.30, 0.15, -0.60], 1.2],
			["rider", [0.20, 0.35, -0.45], 1.0],
		],
		"cam": wide_cam,
	})
	return scene


# The same two talks in six shapes of window, from a wide television to a phone that stands and a window of 195 by 422 points. Whoever speaks is in the picture at every moment, between the bars
# if there are any, and a shot of several people shows all of them unless it was framed again to show the one who speaks alone. At 16 by 9 nothing is framed again.
func _test_shapes() -> void:
	var was := root.size
	for shape: Vector2i in [Vector2i(1280, 720), Vector2i(2560, 1080), Vector2i(844, 390), Vector2i(390, 844), Vector2i(768, 1024), Vector2i(195, 422)]:
		if capture_vp: capture_vp.size = shape
		else: root.size = shape
		var aspect := float(shape.x) / shape.y
		for which in ["kitchen", "hill"]:
			var scene := _kitchen_scene() if which == "kitchen" else _hill_scene()
			# A cutaway to the table shows nobody, as it should.
			for shot in scene.shots: shot.erase("insert")
			language = 1
			cinema.clear = PlaneSight.new(KITCHEN_FRAME, WALL_X) if which == "kitchen" else null
			var label := "%s %dx%d" % [which, shape.x, shape.y]
			check(cinema.play(scene, make_actor, frame_of, resolve, controls), label + ": plays")
			var seen := 0
			var alone := 0
			while cinema.playing():
				cinema.tick(0.1)
				if not cinema.playing() or cinema.speaker_tag == "": continue
				seen += 1
				if aspect >= Cinema.FRAMED: check(cinema._fitted.get("how", "") == "", label + ": a wide picture is framed as it was made")
				var bar := Cinema.BAR if aspect >= Cinema.FRAMED else 0.0
				var faces: Array = [cinema.speaker_tag]
				if cinema._fitted.get("how", "") != "alone": faces = cinema._shot.cam.get("faces", faces)
				else: alone += 1
				for tag in faces:
					var p := project(cinema.camera, cinema._face(tag), aspect)
					var top := project(cinema.camera, cinema._face(tag) + Vector3.UP * 0.14, aspect)
					check(p.z > 0.15 and p.x > 0.02 and p.x < 0.98 and top.y > bar and p.y < 1.0 - bar, "%s, shot %d: %s is out of the picture at %s" % [label, cinema._index, tag, p])
			check(seen > 5, label + ": every line was looked at")
			if aspect < 0.6: check(alone > 0, label + ": a phone that stands shows one speaker at a time")
	if capture_vp: capture_vp.size = Vector2i(640, 360)
	else: root.size = was
	cinema.clear = null
	language = 0


func _check_framing(tag: String, cam: Camera3D, eye_world: Vector3, label: String) -> void:
	var p := project(cam, eye_world)
	var top := project(cam, eye_world + Vector3.UP * 0.14)
	check(p.z > 0.15, "%s: %s in front of camera (z=%.2f)" % [label, tag, p.z])
	check(p.x > 0.08 and p.x < 0.92, "%s: %s inside width (u=%.3f)" % [label, tag, p.x])
	check(p.y > Cinema.BAR + 0.03 and p.y < 0.50, "%s: %s eyes in upper part (v=%.3f)" % [label, tag, p.y])
	check(top.y > Cinema.BAR, "%s: %s head top below top bar (v=%.3f)" % [label, tag, top.y])


func _build_kitchen_props(parent: Node3D) -> void:
	var f := KITCHEN_FRAME
	var floor_m := _box(Vector3(6.0, 0.1, 6.0), Color(0.56, 0.48, 0.38))
	floor_m.transform = f * Transform3D(Basis.IDENTITY, Vector3(0, -0.05, 0))
	parent.add_child(floor_m)
	var table := _box(Vector3(0.68, 0.74, 0.96), Color(0.45, 0.30, 0.18))
	table.transform = f * Transform3D(Basis.IDENTITY, Vector3(0, 0.37, 0))
	parent.add_child(table)
	var teapot := _cyl(0.10, 0.16, Color(0.76, 0.62, 0.20))
	teapot.transform = f * Transform3D(Basis.IDENTITY, Vector3(0, 0.82, 0))
	parent.add_child(teapot)
	var wall := _box(Vector3(0.12, 2.8, 4.4), Color(0.76, 0.72, 0.64))
	wall.transform = f * Transform3D(Basis.IDENTITY, Vector3(WALL_X + 0.06, 1.4, 0))
	parent.add_child(wall)
	var back_wall := _box(Vector3(4.6, 2.8, 0.12), Color(0.68, 0.66, 0.60))
	back_wall.transform = f * Transform3D(Basis.IDENTITY, Vector3(-1.4, 1.4, -1.6))
	parent.add_child(back_wall)
	var chair := _box(Vector3(0.42, 0.48, 0.42), Color(0.36, 0.24, 0.14))
	chair.transform = f * Transform3D(Basis.IDENTITY, Vector3(-0.58, 0.24, 0))
	parent.add_child(chair)


func _build_hill_props(parent: Node3D) -> void:
	var f := HILL_FRAME
	var ground := _box(Vector3(24.0, 0.2, 24.0), Color(0.34, 0.48, 0.26))
	ground.transform = f * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(6.0)) * Basis(Vector3.FORWARD, deg_to_rad(-4.0)), Vector3(0, -0.18, -0.5))
	parent.add_child(ground)
	for rock in [Vector3(-3.2, -0.1, -2.5), Vector3(3.1, 0.2, -2.8), Vector3(0.0, 0.4, -4.5)]:
		var boulder := _sphere(0.65, Color(0.46, 0.45, 0.42))
		boulder.scale = Vector3(1.3, 0.7, 1.1)
		boulder.transform = f * Transform3D(Basis.IDENTITY, rock)
		parent.add_child(boulder)


func _snap(filename: String) -> void:
	if draw_dir.is_empty(): return
	for _i in 3: await Capture.draw(self)
	var img := capture_vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var err := img.save_png(draw_dir.path_join(filename))
	check(err == OK, "save png " + filename)


func _clear_props() -> void:
	if not prop_root: return
	for child in prop_root.get_children():
		prop_root.remove_child(child)
		child.free()


func _test_setting_a() -> void:
	var scene := _kitchen_scene()
	check(scene.shots.size() == 3, "A: two-shot + held 2-line Mira shot + Tomas reverse (3 shots, got %d)" % scene.shots.size())
	check(scene.shots[1].says.size() == 2, "A: consecutive Mira lines held on one shot")

	# 1) Verify without wall ray, Tomas's reverse shot DOES fall behind the wall (proving the wall is active).
	language = 0
	cinema.clear = null
	check(cinema.play(scene, make_actor, frame_of, resolve, controls), "A: start without clear")
	while cinema.playing() and cinema._index < 2: cinema.tick(0.1)
	var raw_local := KITCHEN_FRAME.affine_inverse() * cinema.camera.global_position
	check(raw_local.x > WALL_X, "A: raw camera without clear goes behind wall (x=%.3f > %.2f)" % [raw_local.x, WALL_X])
	cinema.abort()

	# 2) Run Setting A WITH PlaneSight wall ray in Language 0 (short) and inspect framing + moving returning insert.
	var sight := PlaneSight.new(KITCHEN_FRAME, WALL_X)
	cinema.clear = sight
	var marks_l0 := []
	var on_mark := func(kind: String, row: Array) -> void:
		if kind == "act": marks_l0.append([cinema._index, cinema._time, row[2]])
	cinema.mark.connect(on_mark)
	if not draw_dir.is_empty(): _build_kitchen_props(prop_root)
	check(cinema.play(scene, make_actor, frame_of, resolve, controls), "A: play short language")

	# Shot 0: Two-shot framing both seated Tomas and standing Mira.
	cinema.tick(0.5)
	var cam0_local := KITCHEN_FRAME.affine_inverse() * cinema.camera.global_position
	check(cam0_local.z > 0.1, "A shot 0: camera on +Z side of line (z=%.3f)" % cam0_local.z)
	check(cam0_local.x < WALL_X - 0.05, "A shot 0: camera clear of wall (x=%.3f)" % cam0_local.x)
	_check_framing("tomas", cinema.camera, KITCHEN_FRAME * Vector3(-0.52, 1.10, 0.0), "A shot 0")
	_check_framing("mira", cinema.camera, KITCHEN_FRAME * Vector3(0.52, 1.74, 0.0), "A shot 0")
	await _snap("A_01_wide.png")

	# Advance to Shot 1 (Mira's reverse shot, holding 2 lines + act at 1.4 + moving insert [1.6, 2.4)).
	while cinema.playing() and cinema._index < 1: cinema.tick(0.05)
	cinema.tick(0.4)
	var cam1_main := cinema.camera.global_position
	var cam1_local := KITCHEN_FRAME.affine_inverse() * cam1_main
	check(cam1_local.z > 0.1, "A shot 1: camera on +Z side of line (z=%.3f)" % cam1_local.z)
	check(cam1_local.x < WALL_X - 0.05, "A shot 1: camera clear of wall (x=%.3f)" % cam1_local.x)
	_check_framing("mira", cinema.camera, KITCHEN_FRAME * Vector3(0.52, 1.74, 0.0), "A shot 1")
	check(cinema.words == "Yes.", "A shot 1: first Mira line")
	await _snap("A_02_mira_close.png")

	# Move into the moving insert [1.6, 2.4) and verify insert moves and returns to Mira's shot.
	cinema.tick(1.3) # t = 1.7 (inside insert)
	check(marks_l0.size() == 1 and absf(marks_l0[0][1] - 1.4) < 0.35, "A L0: act fired near authored 1.4 s")
	var ins_pos_a := cinema.camera.global_position
	var ins_fov_a := cinema.camera.fov
	check(ins_pos_a.distance_to(cam1_main) > 0.4, "A L0: cut to insert camera")
	await _snap("A_03_insert_start.png")
	cinema.tick(0.55) # t = 2.25 (near end of insert)
	var ins_pos_b := cinema.camera.global_position
	var ins_fov_b := cinema.camera.fov
	check(ins_pos_b.distance_to(ins_pos_a) > 0.12, "A L0: moving insert translates (moved %.3f m)" % ins_pos_b.distance_to(ins_pos_a))
	check(ins_fov_b < ins_fov_a - 0.5, "A L0: moving insert zooms fov (%.2f -> %.2f)" % [ins_fov_a, ins_fov_b])
	await _snap("A_04_insert_end.png")
	cinema.tick(0.35) # t = 2.60 (returned from insert back to Mira!)
	var cam1_ret := cinema.camera.global_position
	check(cam1_ret.distance_to(cam1_main) < 0.35, "A L0: returned from insert to Mira shot (dist=%.3f)" % cam1_ret.distance_to(cam1_main))
	check(cinema.words == "Wait.", "A shot 1: second Mira line held on same shot")
	await _snap("A_05_mira_return.png")

	# Advance to Shot 2 (Tomas's reverse shot — wall behind Mira must NOT be between camera and Tomas!).
	while cinema.playing() and cinema._index < 2: cinema.tick(0.05)
	cinema.tick(0.4)
	var cam2_local := KITCHEN_FRAME.affine_inverse() * cinema.camera.global_position
	check(cam2_local.z > 0.1, "A shot 2: camera on +Z side of line (z=%.3f)" % cam2_local.z)
	check(cam2_local.x < WALL_X - 0.10, "A shot 2: wall ray keeps camera inside kitchen (x=%.3f < %.2f)" % [cam2_local.x, WALL_X - 0.10])
	var tomas_eye := KITCHEN_FRAME * Vector3(-0.52, 1.10, 0.0)
	var ray_dir := (cinema.camera.global_position - tomas_eye).normalized()
	var ray_dist := tomas_eye.distance_to(cinema.camera.global_position)
	check(sight.reach(tomas_eye, ray_dir, ray_dist) >= ray_dist - 1e-3, "A shot 2: no wall between camera and Tomas")
	_check_framing("tomas", cinema.camera, tomas_eye, "A shot 2")
	await _snap("A_06_tomas_wall_safe.png")
	while cinema.playing(): cinema.tick(0.2)
	cinema.mark.disconnect(on_mark)
	_clear_props()

	# 3) Also verify Boom-style 1-arg clear(point) -> bool callable keeps camera clear of wall.
	cinema.clear = func(pt: Vector3) -> bool: return (KITCHEN_FRAME.affine_inverse() * pt).x < WALL_X
	check(cinema.play(scene, make_actor, frame_of, resolve, controls), "A: play with 1-arg Boom callable")
	while cinema.playing() and cinema._index < 2: cinema.tick(0.1)
	cinema.tick(0.3)
	var boom_local := KITCHEN_FRAME.affine_inverse() * cinema.camera.global_position
	check(boom_local.x < WALL_X - 0.10, "A: 1-arg Boom callable keeps camera clear of wall (x=%.3f)" % boom_local.x)
	cinema.abort()

	# 4) Run Setting A in Language 1 (long) and verify reading time + beat remapping!
	language = 1
	cinema.clear = sight
	var marks_l1 := []
	var on_mark_l1 := func(kind: String, row: Array) -> void:
		if kind == "act": marks_l1.append([cinema._index, cinema._time, row[2]])
	cinema.mark.connect(on_mark_l1)
	check(cinema.play(scene, make_actor, frame_of, resolve, controls), "A: play long language")
	var expected_l0 := Cinema.reading(resolve(scene.shots[0].says[0][1]))
	check(cinema._length >= expected_l0 + 0.34, "A L1: shot 0 stretched for long language (%.2f >= %.2f)" % [cinema._length, expected_l0 + 0.35])
	# Advance into shot 1.
	while cinema.playing() and cinema._index < 1: cinema.tick(0.1)
	var m1_need := Cinema.reading(resolve(scene.shots[1].says[0][1]))
	var m2_need := Cinema.reading(resolve(scene.shots[1].says[1][1]))
	check(cinema._length >= 0.12 + m1_need + m2_need - 0.02, "A L1: shot 1 stretched for both long lines")
	# At t = 1.8 s (past authored 1.4 act and 1.6 insert), neither act nor insert should have fired yet!
	cinema.tick(1.8)
	var cam1_l1_main := cinema.camera.global_position
	check(marks_l1.is_empty(), "A L1: act beat moved past authored 1.4 s (did not fire at 1.8 s)")
	var ins_at_l1 := cinema._when(1.6)
	var ins_to_l1 := cinema._when(2.4)
	check(ins_at_l1 > 4.0 and ins_to_l1 > ins_at_l1 + 1.5, "A L1: insert window moved with long language (%.2f..%.2f)" % [ins_at_l1, ins_to_l1])
	# Step to just after remapped insert start; act should now have fired and camera should be on insert!
	cinema.tick((ins_at_l1 + 0.2) - cinema._time)
	check(marks_l1.size() == 1 and marks_l1[0][1] > 3.5, "A L1: act beat fired at remapped time (%.2f s)" % (marks_l1[0][1] if marks_l1 else -1.0))
	check(cinema.camera.global_position.distance_to(cam1_l1_main) > 0.4, "A L1: insert active at remapped time")
	cinema.tick((ins_to_l1 + 0.2) - cinema._time)
	check(cinema.camera.global_position.distance_to(cam1_l1_main) < 0.35, "A L1: returned from insert after remapped end")
	cinema.mark.disconnect(on_mark_l1)
	cinema.abort()

	# 5) Live language switch mid-shot via refresh() extends remaining time without restarting clock.
	language = 0
	check(cinema.play(scene, make_actor, frame_of, resolve, controls), "A: live refresh setup")
	cinema.tick(0.8)
	var len_short := cinema._length
	language = 1
	cinema.refresh()
	check(absf(cinema._time - 0.8) < 1e-4, "A live refresh: clock not restarted")
	check(cinema._length > len_short + 2.0, "A live refresh: shot length extended for longer language (%.2f -> %.2f)" % [len_short, cinema._length])
	cinema.abort()

	# 6) Drift determinism and frame-rate independence.
	language = 0
	cinema.clear = null
	var no_drift := scene.duplicate(true)
	no_drift["drift"] = 0.0
	cinema.play(no_drift, make_actor, frame_of, resolve, controls)
	cinema.tick(1.0)
	var pos_zero := cinema.camera.global_position
	cinema.abort()

	cinema.play(scene, make_actor, frame_of, resolve, controls)
	cinema.tick(1.0)
	var pos_one_step := cinema.camera.global_position
	cinema.abort()

	cinema.play(scene, make_actor, frame_of, resolve, controls)
	for _i in 60: cinema.tick(1.0 / 60.0)
	var pos_60fps := cinema.camera.global_position
	cinema.abort()

	cinema.play(scene, make_actor, frame_of, resolve, controls)
	for _i in 120: cinema.tick(1.0 / 120.0)
	var pos_120fps := cinema.camera.global_position
	cinema.abort()

	check(pos_one_step.distance_to(pos_zero) > 0.005, "A drift: active drift offsets camera (%.4f m)" % pos_one_step.distance_to(pos_zero))
	check(pos_one_step.distance_to(pos_60fps) < 1e-4, "A drift: 60 fps matches single step (err=%.6f)" % pos_one_step.distance_to(pos_60fps))
	check(pos_60fps.distance_to(pos_120fps) < 1e-4, "A drift: 120 fps matches 60 fps (err=%.6f)" % pos_60fps.distance_to(pos_120fps))


func _test_setting_b() -> void:
	language = 0
	cinema.clear = null
	var scene := _hill_scene()
	check(scene.shots.size() == 6, "B: 1 wide + 4 speaker shots + 1 departure shot (got %d)" % scene.shots.size())

	# Compute hillside group baseline normal (guide <-> scout is widest pair, +Z side).
	var p_guide := Vector3(-1.75, -0.20, 0.55)
	var p_rider := Vector3(0.20, 0.35, -1.60)
	var p_scout := Vector3(1.85, 0.12, 0.35)
	var u_hill := (p_scout - p_guide).slide(Vector3.UP).normalized()
	var n_hill := Vector3.UP.cross(u_hill).normalized()
	if n_hill.z < 0.0: n_hill = -n_hill
	var mid_hill := (p_guide + p_rider + p_scout) / 3.0

	# 1) Full natural playback: verify framing, 180-degree line, and capture 6 PNGs + natural final poses.
	var placed_natural := {}
	var finish_natural := []
	var on_placed := func(d: Dictionary) -> void: placed_natural.merge(d, true)
	var on_finished := func(s: bool) -> void: finish_natural.append(s)
	cinema.placed.connect(on_placed)
	cinema.finished.connect(on_finished)
	if not draw_dir.is_empty(): _build_hill_props(prop_root)
	check(cinema.play(scene, make_actor, frame_of, resolve, controls), "B: play hillside natural")

	var shot_specs := [
		["B_01_wide_three.png", ["guide", "rider", "scout"]],
		["B_02_rider_horseback.png", ["rider"]],
		["B_03_scout_close.png", ["scout"]],
		["B_04_guide_close.png", ["guide"]],
		["B_05_rider_return.png", ["rider"]],
	]
	var eye_map := {
		"guide": HILL_FRAME * (p_guide + Vector3(0, 1.56, 0)),
		"rider": HILL_FRAME * (p_rider + Vector3(0, 2.35, 0)),
		"scout": HILL_FRAME * (p_scout + Vector3(0, 1.66, 0)),
	}
	for idx in shot_specs.size():
		while cinema.playing() and cinema._index < idx: cinema.tick(0.05)
		cinema.tick(0.35)
		var cam_local := HILL_FRAME.affine_inverse() * cinema.camera.global_position
		check((cam_local - mid_hill).dot(n_hill) > 0.2, "B shot %d: camera on +n side of hillside line (dot=%.3f)" % [idx, (cam_local - mid_hill).dot(n_hill)])
		for tag in shot_specs[idx][1]:
			var w_eye: Vector3 = eye_map[tag]
			if idx == 4:
				w_eye = cinema.cast[tag].global_position + Vector3(0, float(scene.cast[tag].eye), 0)
			_check_framing(tag, cinema.camera, w_eye, "B shot %d" % idx)
		await _snap(shot_specs[idx][0])
	# Advance into shot 5 (departure wide shot) so actors walk to their separated end spots, then capture 6th frame.
	while cinema.playing() and cinema._index < 5: cinema.tick(0.05)
	cinema.tick(1.5)
	var cam5_local := HILL_FRAME.affine_inverse() * cinema.camera.global_position
	check((cam5_local - mid_hill).dot(n_hill) > 0.2, "B shot 5: departure wide on +n side")
	for tag in ["guide", "rider", "scout"]:
		_check_framing(tag, cinema.camera, cinema.cast[tag].global_position + Vector3(0, float(scene.cast[tag].eye), 0), "B shot 5")
	await _snap("B_06_after_hurry_walk.png")
	while cinema.playing(): cinema.tick(0.1)
	check(finish_natural == [false], "B natural: finished(false)")
	check(placed_natural.size() == 3 and cinema.left.size() == 3, "B natural: all 3 cast poses reported")
	cinema.placed.disconnect(on_placed)
	cinema.finished.disconnect(on_finished)
	_clear_props()

	# 2) Hurry through Setting B: verify guard, shot progression, intermediate act mark, and natural finish.
	var hurried_marks := []
	var hurried_end := []
	var hurried_left := {}
	var on_h_mark := func(kind: String, row: Array) -> void:
		if kind == "act": hurried_marks.append(row[2])
	var on_h_end := func(s: bool) -> void: hurried_end.append(s)
	var on_h_left := func(d: Dictionary) -> void: hurried_left.merge(d, true)
	cinema.mark.connect(on_h_mark)
	cinema.finished.connect(on_h_end)
	cinema.placed.connect(on_h_left)
	check(cinema.play(scene, make_actor, frame_of, resolve, controls), "B: play for hurry")
	cinema.tick(0.15)
	check(not cinema.hurry(), "B hurry: ignored within hurry_guard (0.15 s)")
	check(cinema._index == 0, "B hurry: stayed on shot 0 while guarded")
	cinema.tick(0.35) # t = 0.50 > 0.40
	check(cinema.hurry(), "B hurry: accepted after guard")
	check(cinema._index == 1, "B hurry: advanced to shot 1 (rider)")
	check(not cinema.hurry(), "B hurry: immediate second hurry guarded")
	# Hurry through shots 1..5 (shot 1 has act 'point' at 0.8 s, must still fire!).
	for expected in [2, 3, 4, 5]:
		cinema.tick(0.45)
		check(cinema.hurry(), "B hurry: step to shot %d" % expected)
		check(cinema._index == expected, "B hurry: reached shot %d" % expected)
	check("point" in hurried_marks, "B hurry: intermediate act mark still fired")
	cinema.tick(0.45)
	check(cinema.hurry(), "B hurry: final shot finishes scene")
	check(not cinema.playing() and hurried_end == [false], "B hurry: finishes with skipped=false")
	for tag in ["guide", "rider", "scout"]:
		var got_h: Transform3D = hurried_left[tag]
		var want_h: Transform3D = placed_natural[tag]
		check(got_h.origin.distance_to(want_h.origin) < 1e-3, "B hurry: %s matches natural end position" % tag)
	cinema.mark.disconnect(on_h_mark)
	cinema.finished.disconnect(on_h_end)
	cinema.placed.disconnect(on_h_left)

	# 3) Skip Setting B on shot 0 (via double request_skip): verify left matches natural end, no jump-back, no overlap!
	var skipped_end := []
	var skipped_left := {}
	var on_s_end := func(s: bool) -> void: skipped_end.append(s)
	var on_s_left := func(d: Dictionary) -> void: skipped_left.merge(d, true)
	cinema.finished.connect(on_s_end)
	cinema.placed.connect(on_s_left)
	check(cinema.play(scene, make_actor, frame_of, resolve, controls), "B: play for skip")
	cinema.tick(0.2)
	cinema.request_skip()
	check(cinema.asks() and cinema.playing(), "B skip: first request_skip asks confirmation")
	cinema.request_skip()
	check(not cinema.playing() and skipped_end == [true], "B skip: second request_skip skips scene")
	check(skipped_left.size() == 3, "B skip: placed reports all 3 actors after skip")
	var start_guide := HILL_FRAME * p_guide
	check(skipped_left["guide"].origin.distance_to(start_guide) > 1.0, "B skip: guide moved to final walk spot (did not jump back)")
	for tag in ["guide", "rider", "scout"]:
		var got: Transform3D = skipped_left[tag]
		var want: Transform3D = placed_natural[tag]
		check(got.origin.distance_to(want.origin) < 1e-3, "B skip: %s end origin matches natural (err=%.4f)" % [tag, got.origin.distance_to(want.origin)])
		check(got.basis.z.dot(want.basis.z) > 0.999, "B skip: %s end facing matches natural" % tag)
	# Nobody stands inside another at the end.
	var end_tags := ["guide", "rider", "scout"]
	for i in end_tags.size():
		var ta: Transform3D = skipped_left[end_tags[i]]
		for j in range(i + 1, end_tags.size()):
			var tb: Transform3D = skipped_left[end_tags[j]]
			var gap := (ta.origin - tb.origin).slide(Vector3.UP).length()
			check(gap > 0.8, "B skip: %s and %s separated (%.2f m)" % [end_tags[i], end_tags[j], gap])
	cinema.finished.disconnect(on_s_end)
	cinema.placed.disconnect(on_s_left)

	# 4) Host eye_of callback overrides look-at height dynamically for custom/animated rigs.
	var eye_scene := {"place": "ridge", "cast": {"rider": {}}, "shots": [
		{"put": [["rider", [0, 0, 0], 0]], "time": 1.0, "cam": {"from": [0, 2.5, 3.0], "look": "rider"}}]}
	cinema.eye_of = func(_tag: String, _actor: Node3D) -> float: return 2.5
	check(cinema.play(eye_scene, make_actor, frame_of, resolve, controls), "B: eye_of callback play")
	check(absf(cinema.camera.global_basis.z.y) < 0.01, "B: eye_of callback aimed level at 2.5 m eye height")
	cinema.abort()
	cinema.eye_of = Callable()
	check(cinema.left.is_empty(), "B: abort clears left")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var draw_idx := args.find("--draw")
	if draw_idx >= 0 and draw_idx + 1 < args.size():
		draw_dir = args[draw_idx + 1]
		DirAccess.make_dir_recursive_absolute(draw_dir)
		capture_vp = Capture.attach(root)
		capture_vp.size = Vector2i(640, 360)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color(0.70, 0.78, 0.86)
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.95, 0.95, 0.98)
		env.environment.ambient_light_energy = 0.6
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
		sun.light_energy = 1.1
		prop_root = Node3D.new()
		capture_vp.add_child(env)
		capture_vp.add_child(sun)
		capture_vp.add_child(prop_root)
		capture_vp.add_child(view)
		capture_vp.add_child(controls)
		capture_vp.add_child(cinema)
	else:
		root.add_child(view)
		root.add_child(controls)
		root.add_child(cinema)
	controls.process_mode = Node.PROCESS_MODE_ALWAYS

	await _test_setting_a()
	await _test_setting_b()
	_test_shapes()

	# Clean up all nodes so Godot exits with zero leaked instances or RIDs.
	cinema.abort()
	if capture_vp:
		root.remove_child(capture_vp)
		capture_vp.free()
	else:
		root.remove_child(cinema)
		root.remove_child(controls)
		root.remove_child(view)
		cinema.free()
		controls.free()
		view.free()
	if not failed: print("ANKA SCENES OK (%d checks)" % checks)
	quit(int(failed))
