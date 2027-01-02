extends SceneTree
# Data-driven multi-mode camera (`camera/view.gd`) and opt-in night face light (`camera/face_light.gd`).
# Two unlike settings:
#   1) Narrow old street with walls, corner, stairs, bystanders, a 3-opponent swordfight, and a cinema talk.
#   2) Open coast with hills, a rider, a car, a moving ferry deck, a cliff wall, and a custom game mode.
# Checks projection framing, max per-frame pos/angle/FOV steps, mid-transition interruption,
# wall/ground/crowd clearance, aim near-wall clearance, 20/60/144 Hz consistency, input devices + Keys,
# comfort zeroing, night face light isolation, and per-frame CPU cost.

const View := preload("res://addons/anka_world/camera/view.gd")
const FaceLight := preload("res://addons/anka_world/camera/face_light.gd")
const Boom := preload("res://addons/anka_world/camera/boom.gd")
const Shoulder := preload("res://addons/anka_world/camera/shoulder.gd")
const Sight := preload("res://addons/anka_world/camera/sight.gd")
const Ground := preload("res://addons/anka_world/walking/ground.gd")
const Walker := preload("res://addons/anka_world/walking/walker.gd")
const Keys := preload("res://addons/anka_world/interface/keys.gd")
const Cinema := preload("res://addons/anka_world/staging/cinema.gd")
const FightEye := preload("res://addons/anka_world/fighting/eye.gd")

var failed := 0
var checks := 0


class _Actor extends Node3D:
	var eye_height := 1.62
	func eyes() -> Vector3:
		return (global_position if is_inside_tree() else position) + Vector3.UP * eye_height


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failed += 1
	push_error("FAIL: " + label)


func near(a: float, b: float, tol: float, label: String) -> void:
	check(absf(a - b) <= tol, "%s: %.5f != %.5f (tol %.5f)" % [label, a, b, tol])


static func _project(xf: Transform3D, fov_deg: float, aspect: float, point: Vector3) -> Vector3:
	var local := xf.affine_inverse() * point
	if local.z >= -0.05: return Vector3(INF, INF, local.z)
	var depth := -local.z
	var ty := tan(deg_to_rad(fov_deg * 0.5))
	var tx := ty * aspect
	return Vector3(local.x / (depth * tx), local.y / (depth * ty), depth)


static func _in_frame(xf: Transform3D, fov_deg: float, aspect: float, point: Vector3, margin := 1.0) -> bool:
	var p := _project(xf, fov_deg, aspect, point)
	return is_finite(p.x) and p.z > 0.05 and absf(p.x) <= margin and absf(p.y) <= margin


static func _angle_between(a: Basis, b: Basis) -> float:
	return a.orthonormalized().get_rotation_quaternion().angle_to(b.orthonormalized().get_rotation_quaternion())


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	seed(18)
	test_modes_and_interruptions()
	test_narrow_street_swordfight()
	test_aim_shoulders_and_near_wall()
	test_cinema_handoff_and_return()
	test_scene_first_and_scene_that_moves_the_player()
	test_open_coast_ride_drive_and_deck()
	test_hitch_at_speed()
	test_stairs_and_moving_deck()
	test_walls_ground_and_crowds()
	test_framerate_independence()
	test_input_devices_keys_and_manual_priority()
	test_comfort_zeroing()
	test_night_face_light()
	test_upright_picture()
	test_outdoor_and_indoor_ceilings()
	test_cost()
	if failed == 0:
		print("ANKA CAMERA OK (%d checks)" % checks)
	quit(mini(failed, 1))


func _make_narrow_street() -> Ground:
	var g := Ground.new()
	g.floors = [{"min_x": -2.4, "max_x": 2.4, "min_z": -30.0, "max_z": 30.0, "y": 0.0}]
	# Left & right narrow street walls, plus a corner buttress jutting in on the right at z = -1.2.
	g.blocks = {
		"left_wall": {"at": Vector3(-2.6, 2.5, 0.0), "size": Vector3(0.4, 5.0, 60.0)},
		"right_wall": {"at": Vector3(2.6, 2.5, 0.0), "size": Vector3(0.4, 5.0, 60.0)},
		"corner": {"at": Vector3(1.15, 1.8, -1.2), "size": Vector3(1.8, 3.6, 0.3)},
	}
	return g


func test_modes_and_interruptions() -> void:
	var v := View.new()
	check(v.has_mode("walk") and v.has_mode("fight") and v.has_mode("ride")
		and v.has_mode("drive") and v.has_mode("aim") and v.has_mode("talk"),
		"all six built-in modes registered")
	check(not v.set_mode("nonexistent"), "unknown mode rejected")
	check(v.add_mode("lookout", {"distance": 7.2, "height": 2.1, "side": 0.0, "fov": 70.0, "follow": 4.5, "tilt": [-0.9, 0.7]}),
		"custom mode added from plain data")
	check(v.has_mode("lookout") and absf(v.mode_spec("lookout").distance - 7.2) < 1e-4, "custom mode readable as data")

	# Walk -> aim -> interrupted halfway -> fight -> interrupted halfway -> lookout -> walk.
	var actor := _Actor.new()
	actor.position = Vector3(0, 0, 0)
	actor.eye_height = 1.64
	var state := {"subject": actor, "velocity": Vector3(0, 0, -1.2), "ground_y": 0.0}
	v.yaw = 0.0
	v.pitch = 0.85 # High pitch in walk, above fight's tilt.y (0.35), to verify smooth tilt clamping.
	v.cut()
	v.step(0.0, state)
	var prev_xf := v.transform
	var prev_fov := v.fov
	var max_dp := 0.0
	var max_da := 0.0
	var max_dfov := 0.0
	var min_person_dist := INF
	var dt := 1.0 / 60.0
	for i in 240:
		if i == 15: v.set_mode("aim")
		elif i == 24: v.swap_shoulder() # Break shoulder mid-aim.
		elif i == 32: v.set_mode("fight") # Break aiming halfway into fight (also narrows pitch limit).
		elif i == 46: v.set_mode("lookout") # Break fighting halfway into custom mode.
		elif i == 80: v.set_mode("walk")
		actor.position.z -= 1.2 * dt
		v.step(dt, state)
		max_dp = maxf(max_dp, v.transform.origin.distance_to(prev_xf.origin))
		max_da = maxf(max_da, _angle_between(prev_xf.basis, v.transform.basis))
		max_dfov = maxf(max_dfov, absf(v.fov - prev_fov))
		var torso := actor.position + Vector3(0, 1.25, 0)
		min_person_dist = minf(min_person_dist, v.transform.origin.distance_to(torso))
		prev_xf = v.transform
		prev_fov = v.fov
	check(max_dp < 0.25, "interrupted mode chain max position step %.4f m < 0.25" % max_dp)
	check(max_da < 0.09, "interrupted mode chain max angle step %.4f rad < 0.09" % max_da)
	check(max_dfov < 2.0, "interrupted mode chain max FOV step %.3f deg < 2.0" % max_dfov)
	check(min_person_dist > 0.75, "never swings through person during transitions (min %.3f m)" % min_person_dist)
	# Pitch should have smoothly respected fight's clamp when settling in fight.
	v.set_mode("fight")
	v.pitch = 0.9
	for _k in 60: v.step(dt, state)
	check(v.pitch <= 0.36, "fight tilt limit respected: %.3f" % v.pitch)
	state.position = Vector3(127, 0, 0)
	actor.free()
	v.step(dt, state)
	check(v.transform.origin.distance_to(state.position) < 10.0, "A freed subject does not block the supplied camera position")
	state.erase("subject")
	var scene := _Scene.new()
	scene.camera.free()
	state.cinema = scene
	state.position.x += 100.0
	v.step(dt, state)
	check(v.transform.origin.distance_to(state.position) < 10.0, "A removed cinema camera gives play back immediately")
	scene.free()


func test_narrow_street_swordfight() -> void:
	var street := _make_narrow_street()
	var player := _Actor.new()
	player.position = Vector3(0.0, 0.0, 2.0)
	player.eye_height = 1.65
	var sight = Sight.about(street, player.position + Vector3.UP * 1.3, 9.0)

	# 1) Single opponent straight ahead in narrow street (without fight framing, player eclipses opponent).
	var foe1 := Vector3(0.0, 0.0, 0.0)
	var v := View.new()
	v.yaw = 0.0
	v.set_mode("walk")
	v.cut()
	var dt := 1.0 / 60.0
	var state := {"subject": player, "clear": sight, "ground_y": 0.0, "opponents": [foe1], "aspect": 16.0 / 9.0}
	v.step(0.0, state)
	v.set_mode("fight")
	var prev_xf := v.transform
	var prev_fov := v.fov
	var max_dp := 0.0
	var max_da := 0.0
	var max_dfov := 0.0
	var wall_hits := 0
	for _i in 90:
		v.step(dt, state)
		max_dp = maxf(max_dp, v.transform.origin.distance_to(prev_xf.origin))
		max_da = maxf(max_da, _angle_between(prev_xf.basis, v.transform.basis))
		max_dfov = maxf(max_dfov, absf(v.fov - prev_fov))
		if not sight.fits(v.transform.origin): wall_hits += 1
		prev_xf = v.transform
		prev_fov = v.fov
	check(wall_hits == 0, "1v1 narrow-street fight never inside a wall (%d)" % wall_hits)
	check(max_dp < 0.25 and max_da < 0.1 and max_dfov < 1.8,
		"1v1 fight transition smooth (dp=%.3f da=%.3f dfov=%.2f)" % [max_dp, max_da, max_dfov])
	check(_in_frame(v.transform, v.fov, 16.0 / 9.0, player.eyes(), 0.95), "1v1 player head in frame")
	check(_in_frame(v.transform, v.fov, 16.0 / 9.0, foe1 + Vector3.UP * 1.58, 0.95), "1v1 opponent head in frame")
	# Player does not eclipse opponent (oblique separation on screen).
	var pp := _project(v.transform, v.fov, 16.0 / 9.0, player.eyes())
	var fp := _project(v.transform, v.fov, 16.0 / 9.0, foe1 + Vector3.UP * 1.58)
	check(absf(pp.x - fp.x) > 0.16, "1v1 oblique separation between player and opponent (dx=%.3f)" % absf(pp.x - fp.x))

	# 2) Swordfight against three wide-flanking opponents in the narrow street.
	var foes := [
		{"at": Vector3(0.2, 0.0, -0.6), "eye": Vector3(0.2, 1.60, -0.6)},
		{"at": Vector3(-1.8, 0.0, -0.4), "eye": Vector3(-1.8, 1.62, -0.4), "threat": true},
		{"at": Vector3(1.7, 0.0, 0.2), "eye": Vector3(1.7, 1.55, 0.2)},
	]
	state["opponents"] = foes
	for _i in 120:
		v.step(dt, state)
		if not sight.fits(v.transform.origin): wall_hits += 1
	check(wall_hits == 0, "1v3 narrow-street fight never inside a wall (%d)" % wall_hits)
	check(_in_frame(v.transform, v.fov, 16.0 / 9.0, player.eyes(), 0.98), "1v3 player eyes in frame")
	check(_in_frame(v.transform, v.fov, 16.0 / 9.0, player.position + Vector3.UP * 0.2, 1.0), "1v3 player body in frame")
	for k in foes.size():
		var ok := _in_frame(v.transform, v.fov, 16.0 / 9.0, foes[k].eye, 0.98)
		check(ok, "1v3 opponent %d in frame (proj=%s)" % [k, _project(v.transform, v.fov, 16.0 / 9.0, foes[k].eye)])
	player.free()


func test_aim_shoulders_and_near_wall() -> void:
	var street := _make_narrow_street()
	# Stand at x = 0.0, z = 0.0 facing -Z; corner wall juts out across x = [0.25..2.05] at z = -1.2.
	# Center line (x=0) is clear to z=-30, while full right shoulder (x=+0.52) is blocked by the corner wall at z=-1.2!
	var pos := Vector3(0.0, 0.0, 0.0)
	var sight = Sight.about(street, pos + Vector3.UP * 1.5, 10.0)
	var v := View.new()
	v.yaw = 0.0
	v.pitch = 0.0
	v.set_shoulder(1.0)
	v.set_mode("aim")
	v.cut()
	var dt := 1.0 / 60.0
	var state := {"position": pos, "clear": sight, "ground_y": 0.0}
	v.step(0.0, state)
	for _i in 45:
		v.step(dt, state)
	check(sight.fits(v.transform.origin), "aim right beside corner wall is not inside wall")
	# Aim ray must NOT hit the near corner wall (~2.5 m away); it must pass cleanly past the corner (> 10 m).
	var wall_along_aim: float = sight.reach(v.aim_origin, v.aim_direction, 20.0)
	check(wall_along_aim > 10.0, "right-shoulder aim ray clears near corner wall (reach=%.2f m)" % wall_along_aim)

	# Swap smoothly to left shoulder (open side) and measure max step.
	v.swap_shoulder()
	var prev_xf := v.transform
	var max_dp := 0.0
	var max_da := 0.0
	for _i in 60:
		v.step(dt, state)
		max_dp = maxf(max_dp, v.transform.origin.distance_to(prev_xf.origin))
		max_da = maxf(max_da, _angle_between(prev_xf.basis, v.transform.basis))
		prev_xf = v.transform
	check(max_dp < 0.12 and max_da < 0.05, "shoulder swap smooth (dp=%.4f da=%.4f)" % [max_dp, max_da])
	check(v.transform.origin.x < -0.25, "left shoulder sits on left side (x=%.3f)" % v.transform.origin.x)
	check(sight.reach(v.aim_origin, v.aim_direction, 20.0) > 10.0, "left-shoulder aim ray clear")


func test_cinema_handoff_and_return() -> void:
	var street := _make_narrow_street()
	var stage_root := Node3D.new()
	root.add_child(stage_root)
	var cinema := Cinema.new()
	stage_root.add_child(cinema)
	var game_cam := Camera3D.new()
	stage_root.add_child(game_cam)
	game_cam.make_current()

	var player_pos := Vector3(-0.5, 0.0, 4.0)
	var sight = Sight.about(street, player_pos + Vector3.UP * 1.4, 12.0)
	cinema.clear = sight

	var scene := Cinema.talk(
		{"p": {"at": [-0.5, 0.0, 4.0], "eye": 1.62, "name": "Player"},
		 "s": {"at": [0.5, 0.0, 2.8], "eye": 1.56, "name": "Speaker"}},
		[["p", "hello", 1.2], ["s", "reply", 1.2]],
		{"place": "lane", "fov_wide": 40.0, "fov_close": 34.0})
	var factory := func(_tag: String, _desc: Dictionary) -> Node3D:
		return Node3D.new()
	var frame := func(_place: String) -> Transform3D:
		return Transform3D.IDENTITY
	var resolve := func(tok: String) -> String:
		return tok

	var v := View.new()
	v.yaw = 0.0
	v.pitch = 0.0
	v.set_mode("walk")
	v.cut()
	var dt := 1.0 / 60.0
	var state := {"position": player_pos, "clear": sight, "ground_y": 0.0, "cinema": cinema}
	v.step(0.0, state)
	v.apply(game_cam)

	# Walk a bit, then launch Cinema.talk() and verify smooth handover without jump or wall/person clip.
	for _i in 15:
		v.step(dt, state)
		v.apply(game_cam)
	var before_talk_xf := v.transform
	var before_talk_fov := v.fov
	check(cinema.play(scene, factory, frame, resolve), "cinema.play started")
	v.set_mode("talk")
	# First frame of handover must have ZERO jump from gameplay!
	cinema.tick(dt)
	v.step(dt, state)
	var first_dp := v.transform.origin.distance_to(before_talk_xf.origin)
	var first_da := _angle_between(before_talk_xf.basis, v.transform.basis)
	var first_dfov := absf(v.fov - before_talk_fov)
	check(v.in_cinema(), "view reports in_cinema during talk")
	check(first_dp < 0.12, "cinema handover entry has no position jump (%.4f m)" % first_dp)
	check(first_da < 0.08, "cinema handover entry has no angle jump (%.4f rad)" % first_da)
	check(first_dfov < 1.5, "cinema handover entry has no FOV jump (%.3f deg)" % first_dfov)

	# Run through handoff completion and let cinema finish naturally.
	var handoff_min_person := INF
	var handoff_wall_bad := 0
	var pivot := player_pos + Vector3(0, 1.44, 0)
	for i in 40:
		cinema.tick(dt)
		v.step(dt, state)
		if i < 28:
			handoff_min_person = minf(handoff_min_person, v.transform.origin.distance_to(pivot))
			if not sight.fits(v.transform.origin): handoff_wall_bad += 1
	check(handoff_min_person > 0.5, "cinema handoff never swings through player (min %.3f m)" % handoff_min_person)
	check(handoff_wall_bad == 0, "cinema handoff never inside narrow street wall (%d)" % handoff_wall_bad)

	# Tick until cinema finishes, then verify seamless take-back to walk without jump or swinging through player.
	var guard_ticks := 0
	while cinema.playing() and guard_ticks < 300:
		cinema.tick(dt)
		v.step(dt, state)
		guard_ticks += 1
	check(not cinema.playing(), "cinema finished cleanly")
	var last_cinema_xf := v.transform
	var last_cinema_fov := v.fov
	v.set_mode("walk")
	var prev_xf := last_cinema_xf
	var prev_fov := last_cinema_fov
	var ret_max_dp := 0.0
	var ret_max_da := 0.0
	var ret_max_dfov := 0.0
	var ret_min_person := INF
	var ret_wall_bad := 0
	for _i in 60:
		v.step(dt, state)
		v.apply(game_cam)
		ret_max_dp = maxf(ret_max_dp, v.transform.origin.distance_to(prev_xf.origin))
		ret_max_da = maxf(ret_max_da, _angle_between(prev_xf.basis, v.transform.basis))
		ret_max_dfov = maxf(ret_max_dfov, absf(v.fov - prev_fov))
		ret_min_person = minf(ret_min_person, v.transform.origin.distance_to(pivot))
		if not sight.fits(v.transform.origin): ret_wall_bad += 1
		prev_xf = v.transform
		prev_fov = v.fov
	check(not v.in_cinema(), "view exited cinema cleanly")
	check(ret_max_dp < 0.28, "cinema take-back max pos step %.4f m < 0.28" % ret_max_dp)
	check(ret_max_da < 0.14, "cinema take-back max angle step %.4f rad < 0.14" % ret_max_da)
	check(ret_max_dfov < 2.0, "cinema take-back max FOV step %.3f deg < 2.0" % ret_max_dfov)
	check(ret_min_person > 0.5, "cinema take-back never swings through player (min %.3f m)" % ret_min_person)
	check(ret_wall_bad == 0, "cinema take-back never inside wall (%d)" % ret_wall_bad)

	# Also test aborting cinema halfway through blend-in: still zero jump!
	check(cinema.play(scene, factory, frame, resolve), "second cinema.play started")
	v.set_mode("talk")
	for _i in 8:
		cinema.tick(dt)
		v.step(dt, state)
	var mid_xf := v.transform
	var mid_fov := v.fov
	cinema.skip()
	v.set_mode("walk")
	v.step(dt, state)
	check(v.transform.origin.distance_to(mid_xf.origin) < 0.2,
		"mid-handoff cinema skip has no pos jump (%.4f)" % v.transform.origin.distance_to(mid_xf.origin))
	check(absf(v.fov - mid_fov) < 1.8, "mid-handoff cinema skip has no FOV jump (%.3f)" % absf(v.fov - mid_fov))

	# Direct front-facing shot returning to back-facing walk MUST orbit around the player, never through them.
	var front_scene := {
		"place": "lane",
		"cast": {"p": {"eye": 1.62}},
		"shots": [{"time": 0.6, "put": [["p", [0.0, 0.0, 4.0], 180.0]],
			"cam": {"from": [0.0, 1.55, 2.2], "look": [0.0, 1.55, 4.0], "fov": 38.0}}],
	}
	var front_player := Vector3(0.0, 0.0, 4.0)
	var front_state := {"position": front_player, "clear": sight, "ground_y": 0.0, "cinema": cinema}
	v.set_mode("walk")
	v.yaw = 0.0
	v.cut()
	v.step(0.0, front_state)
	check(cinema.play(front_scene, factory, frame, resolve), "front-facing cinema.play started")
	v.set_mode("talk")
	for _i in 45:
		cinema.tick(dt)
		v.step(dt, front_state)
	var front_pivot := front_player + Vector3(0.0, 1.44, 0.0)
	var front_min_dist := INF
	v.set_mode("walk")
	for _i in 50:
		v.step(dt, front_state)
		front_min_dist = minf(front_min_dist, v.transform.origin.distance_to(front_pivot))
	check(front_min_dist > 0.52, "front-to-back cinema return orbits around player (min %.3f m)" % front_min_dist)

	# Also test standalone talk without cinema (speaker framing with bystander avoidance).
	var v_talk := View.new()
	v_talk.set_mode("talk")
	v_talk.cut()
	var spk := _Actor.new()
	spk.position = Vector3(0.5, 0.0, 2.2)
	spk.eye_height = 1.68
	var talk_state := {
		"position": player_pos,
		"speaker": spk,
		"clear": sight,
		"ground_y": 0.0,
		"bystanders": [{"at": Vector3(0.2, 0.0, 3.6), "eye": Vector3(0.2, 1.6, 3.6)}],
	}
	v_talk.step(0.0, talk_state)
	for _i in 60: v_talk.step(dt, talk_state)
	check(_in_frame(v_talk.transform, v_talk.fov, 16.0 / 9.0, spk.eyes(), 0.9), "standalone talk frames speaker eyes")
	check(sight.fits(v_talk.transform.origin), "standalone talk stays clear of walls")
	spk.free()

	# Clean up cinema & stage nodes.
	stage_root.queue_free()
	root.remove_child(stage_root)
	stage_root.free()


class _Scene extends Node:
	var camera := Camera3D.new()
	var on := true
	func playing() -> bool: return on


# A game may open with a scene before the camera ever followed anybody, and a scene may end with the player elsewhere.
func test_scene_first_and_scene_that_moves_the_player() -> void:
	for moved: float in [0.0, 30.0]:
		for first: bool in [true, false]:
			var of := "scene %s, player moved %d m" % ["first" if first else "later", moved]
			var v := View.new()
			var scene := _Scene.new()
			var at := Vector3(2.0, 0.0, 3.0)
			var state := {"position": at, "heading": 0.0, "ground_y": 0.0, "cinema": scene}
			if not first:
				scene.on = false
				for _i in 30: v.step(1.0 / 60.0, state)
				scene.on = true
			state.position = at + Vector3(moved, 0.0, 0.0)
			scene.camera.position = state.position + Vector3(1.2, 1.7, -2.0)
			for _i in 60: v.step(1.0 / 60.0, state)
			scene.on = false
			var before := v.transform
			var most := 0.0
			var lost := 0
			for _i in 90:
				v.step(1.0 / 60.0, state)
				if not v.transform.is_finite() or not is_finite(v.fov) or not is_finite(v._focus_y): lost += 1
				most = maxf(most, v.transform.origin.distance_to(before.origin))
				before = v.transform
			check(lost == 0, of + ": the camera has a place in every picture, %d without" % lost)
			check(most < 0.35, of + ": it comes back without a cut, largest step %.2f m" % most)
			check(v.transform.origin.distance_to(state.position + Vector3.UP * 1.6) < 4.0, of + ": it ends behind the player")
			scene.camera.free()
			scene.free()


func test_hitch_at_speed() -> void:
	var v := View.new()
	v.set_mode("drive")
	var state := {"position": Vector3.ZERO, "velocity": Vector3(0.0, 0.0, -38.0), "heading": 0.0, "ground_y": 0.0}
	for _i in 240:
		state.position += state.velocity / 60.0
		v.step(1.0 / 60.0, state)
	var behind: Vector3 = v.transform.origin - state.position
	var lens := v.fov
	state.position += state.velocity * 0.15
	v.step(0.15, state)
	near((v.transform.origin - state.position).distance_to(behind), 0.0, 0.05, "one slow picture at 137 km/h does not move the camera on the car")
	near(v.fov, lens, 0.5, "nor its lens")
	# A real jump to another place is still a cut.
	state.position += Vector3(300.0, 0.0, 0.0)
	v.step(1.0 / 60.0, state)
	check(v.transform.origin.distance_to(state.position) < 9.0, "a player put elsewhere has the camera at once")


func test_open_coast_ride_drive_and_deck() -> void:
	# Open coast with gentle coastal hill height function: y(x, z) = 0.5 * sin(z * 0.04).
	var coast_ground := func(_x: float, z: float) -> float: return 0.5 * sin(z * 0.04)
	var dt := 1.0 / 60.0

	# 1) Rider turning left, then right, on open coast.
	var v := View.new()
	v.set_mode("ride")
	var heading := 0.0
	var pos := Vector3(0.0, 0.0, 0.0)
	v.yaw = 0.0
	v.cut()
	var state := {"position": pos, "velocity": Vector3(0, 0, -9.0), "heading": heading, "turn_rate": 0.0, "ground_at": coast_ground, "aspect": 16.0 / 9.0}
	v.step(0.0, state)
	# Ride into a steady left turn (turn_rate = +0.55 rad/s).
	var turn_rate := 0.55
	var under_ground := 0
	var in_frame_count := 0
	for i in 120:
		heading = wrapf(heading + turn_rate * dt, -PI, PI)
		var fwd := Vector3(-sin(heading), 0.0, -cos(heading))
		pos += fwd * 9.0 * dt
		pos.y = coast_ground.call(pos.x, pos.z)
		state.position = pos
		state.velocity = fwd * 9.0
		state.heading = heading
		state.turn_rate = turn_rate
		v.step(dt, state)
		if v.transform.origin.y < coast_ground.call(v.transform.origin.x, v.transform.origin.z) + 0.18:
			under_ground += 1
		if i > 20 and _in_frame(v.transform, v.fov, 16.0 / 9.0, pos + Vector3.UP * 1.4, 0.95):
			in_frame_count += 1
	var left_lead := angle_difference(heading, v.yaw)
	check(left_lead > 0.05, "ride looks INTO left turn (yaw leads heading by +%.3f rad)" % left_lead)
	check(under_ground == 0, "ride camera never goes under coastal terrain (%d)" % under_ground)
	check(in_frame_count >= 95, "rider stays in frame throughout left turn (%d/99)" % in_frame_count)
	var fast_ride_fov := v.fov

	# Now switch smoothly to right turn in drive mode (car on coastal road).
	v.set_mode("drive")
	turn_rate = -0.45
	var max_dp := 0.0
	var max_dfov := 0.0
	var prev_xf := v.transform
	var prev_fov := v.fov
	for _i in 120:
		heading = wrapf(heading + turn_rate * dt, -PI, PI)
		var fwd := Vector3(-sin(heading), 0.0, -cos(heading))
		pos += fwd * 18.0 * dt
		pos.y = coast_ground.call(pos.x, pos.z)
		state.position = pos
		state.velocity = fwd * 18.0
		state.heading = heading
		state.turn_rate = turn_rate
		v.step(dt, state)
		max_dp = maxf(max_dp, (v.transform.origin - prev_xf.origin - fwd * 18.0 * dt).length())
		max_dfov = maxf(max_dfov, absf(v.fov - prev_fov))
		prev_xf = v.transform
		prev_fov = v.fov
	var right_lead := angle_difference(heading, v.yaw)
	check(right_lead < -0.04, "drive looks INTO right turn (yaw leads heading by %.3f rad)" % right_lead)
	check(_in_frame(v.transform, v.fov, 16.0 / 9.0, pos + Vector3.UP * 1.1, 0.95), "car stays in frame during right turn")
	check(max_dp < 0.35 and max_dfov < 1.5, "ride->drive transition smooth (rel_dp=%.3f dfov=%.2f)" % [max_dp, max_dfov])
	check(fast_ride_fov > v.base_fov + 3.0, "riding at speed widens FOV (%.2f > %.2f)" % [fast_ride_fov, v.base_fov + 3.0])


func test_stairs_and_moving_deck() -> void:
	var dt := 1.0 / 60.0
	# 1) Walking up 8 discrete stair risers (+0.18 m each): vertical camera step must be smooth, no riser kick.
	var v := View.new()
	v.set_mode("walk")
	v.sway_scale = 0.0
	v.cut()
	var pos := Vector3.ZERO
	v.step(0.0, {"position": pos, "velocity": Vector3(0, 0, -1.4)})
	var prev_y := v.transform.origin.y
	var max_dy := 0.0
	for i in 160:
		pos.z -= 1.4 * dt
		var step_idx := mini(8, int(i / 18))
		pos.y = float(step_idx) * 0.18
		v.step(dt, {"position": pos, "velocity": Vector3(0, 0, -1.4)})
		max_dy = maxf(max_dy, absf(v.transform.origin.y - prev_y))
		prev_y = v.transform.origin.y
	check(max_dy < 0.045, "stairs smoothed without riser jitter (max dy=%.4f m vs 0.18 m riser)" % max_dy)
	check(absf(v.transform.origin.y - (pos.y + 1.56)) < 0.5, "camera climbed with player up the stairs")

	# 2) Standing on a moving ferry deck (12 m/s horizontal + vertical swell): zero jitter/lag relative to deck!
	var vd := View.new()
	vd.set_mode("walk")
	vd.sway_scale = 0.0
	vd.cut()
	var deck_pos := Vector3.ZERO
	var deck_vel := Vector3(12.0, 0.0, -4.0)
	vd.step(0.0, {"position": deck_pos, "velocity": deck_vel, "platform_velocity": deck_vel})
	var base_rel := vd.transform.origin - deck_pos
	var max_rel_err := 0.0
	for i in 120:
		var t := float(i + 1) * dt
		var vy := 0.6 * cos(t * 2.0)
		deck_vel = Vector3(12.0, vy, -4.0)
		deck_pos += deck_vel * dt
		vd.step(dt, {"position": deck_pos, "velocity": deck_vel, "platform_velocity": deck_vel})
		max_rel_err = maxf(max_rel_err, (vd.transform.origin - deck_pos).distance_to(base_rel))
	check(max_rel_err < 0.025, "moving deck has no lag or jitter (max drift %.4f m)" % max_rel_err)


func test_walls_ground_and_crowds() -> void:
	var dt := 1.0 / 60.0
	# Sudden wall behind player + bystander walking straight through camera position.
	var wall_z := [10.0]
	var wall_clear := func(p: Vector3) -> bool: return p.z < wall_z[0]
	var v := View.new()
	v.set_mode("walk")
	v.yaw = 0.0
	v.cut()
	var pos := Vector3.ZERO
	v.step(0.0, {"position": pos, "clear": wall_clear, "ground_y": 0.0})

	# Bring a wall abruptly between camera and player at z = 1.1 m; measure blocked duration and penetration.
	wall_z[0] = 1.1
	var blocked_seconds := 0.0
	var inside_wall_frames := 0
	var under_ground_frames := 0
	for _i in 60:
		v.step(dt, {"position": pos, "clear": wall_clear, "ground_y": 0.0})
		if v.transform.origin.z >= wall_z[0]:
			inside_wall_frames += 1
			blocked_seconds += dt
		elif Boom.reach(wall_clear, pos + Vector3.UP * 1.48, (v.transform.origin - (pos + Vector3.UP * 1.48)).normalized(), v.transform.origin.distance_to(pos + Vector3.UP * 1.48)) < v.transform.origin.distance_to(pos + Vector3.UP * 1.48) - 0.05:
			blocked_seconds += dt
		if v.transform.origin.y < 0.2: under_ground_frames += 1
	check(inside_wall_frames == 0, "camera is never inside a wall (%d frames)" % inside_wall_frames)
	check(blocked_seconds <= v.wall_grace + dt * 2.0, "wall between camera and player lasts at most a moment (%.3f s)" % blocked_seconds)
	check(under_ground_frames == 0, "camera never under ground (%d)" % under_ground_frames)

	# Remove wall -> camera returns gently (no single-frame snap back to full arm).
	wall_z[0] = 20.0
	var before_let := v.boom.length
	var prev_len := before_let
	var max_let_step := 0.0
	for _i in 90:
		v.step(dt, {"position": pos, "clear": wall_clear, "ground_y": 0.0})
		max_let_step = maxf(max_let_step, v.boom.length - prev_len)
		prev_len = v.boom.length
	check(v.boom.length > 2.9, "boom returns to full arm once wall clears (%.2f m)" % v.boom.length)
	check(max_let_step < 0.14, "boom lets out gently (max step %.4f m)" % max_let_step)

	# Crowds: a bystander walks right into the camera eye and head.
	var min_head_dist := INF
	var inside_person := 0
	for i in 120:
		var bx := -1.8 + float(i) * 0.03
		var bys := {"at": Vector3(bx, 0.0, 2.8), "eye": Vector3(bx, 1.60, 2.8)}
		v.step(dt, {"position": pos, "clear": wall_clear, "ground_y": 0.0, "bystanders": [bys]})
		var hd := v.transform.origin.distance_to(bys.eye)
		min_head_dist = minf(min_head_dist, hd)
		if Vector2(v.transform.origin.x - bx, v.transform.origin.z - 2.8).length() < v.bystander_radius - 0.02 and v.transform.origin.y < 1.8:
			inside_person += 1
	check(inside_person == 0, "camera never inside a bystander (%d frames)" % inside_person)
	check(min_head_dist >= v.head_clearance - 0.05, "no bystander's head fills the lens (min head dist %.3f m)" % min_head_dist)

	# Backed tight against a wall -> close() triggers so caller can hide/shadow-only the figure.
	wall_z[0] = 0.45
	for _i in 30: v.step(dt, {"position": pos, "clear": wall_clear, "ground_y": 0.0})
	check(v.close(), "close() reports true when wall pins camera near player back")

	# Asking again with dt=0 does not move the camera; teleporting > teleport_distance resets cleanly.
	var held_xf := v.transform
	v.step(0.0, {"position": pos, "clear": wall_clear, "ground_y": 0.0})
	check(v.transform.is_equal_approx(held_xf), "dt=0 query does not advance camera state")
	wall_z[0] = 100.0
	var far_pos := Vector3(50.0, 0.0, 0.0)
	v.step(dt, {"position": far_pos, "clear": wall_clear, "ground_y": 0.0})
	check(v.transform.origin.distance_to(far_pos) < 4.5, "teleport resets smoothing without dragging from old spot")

	# Subject Node3D facing -Z supplies heading and eyes() automatically (docs/plans/one-person.md).
	var rider := _Actor.new()
	rider.position = Vector3(0.0, 0.0, 0.0)
	rider.rotation.y = 0.6 # -Z turned +0.6 rad left
	rider.eye_height = 1.78
	var vr := View.new()
	vr.set_mode("ride")
	vr.yaw = 0.0
	vr.cut()
	vr.step(0.0, {"subject": rider, "velocity": Vector3(-sin(0.6), 0.0, -cos(0.6)) * 8.0})
	for _i in 90:
		vr.step(dt, {"subject": rider, "velocity": Vector3(-sin(0.6), 0.0, -cos(0.6)) * 8.0})
	check(absf(angle_difference(vr.yaw, 0.6)) < 0.08, "ride aligns to subject -Z heading from Node3D (yaw=%.3f)" % vr.yaw)
	rider.free()


func test_framerate_independence() -> void:
	# Compare 20, 60 and 144 Hz across identical walk -> fight -> ride motion with a wall nearby.
	var wall_clear := func(p: Vector3) -> bool: return absf(p.x) < 2.6
	var results := []
	for hz in [20, 60, 144]:
		var v := View.new()
		v.set_mode("walk")
		v.yaw = 0.0
		v.cut()
		var dt := 1.0 / float(hz)
		var total_time := 2.4
		var steps := roundi(total_time * float(hz))
		var foe := Vector3(0.4, 0.0, -2.5)
		v.step(0.0, {"position": Vector3.ZERO, "velocity": Vector3(0, 0, -1.2), "clear": wall_clear, "ground_y": 0.0})
		for s in range(1, steps + 1):
			var t := float(s) * dt
			if t >= 0.4 and t < 1.2: v.set_mode("fight")
			elif t >= 1.2: v.set_mode("ride")
			var pos := Vector3(sin(t * 0.5) * 0.8, 0.0, -1.2 * t)
			var vel := Vector3(0.4 * cos(t * 0.5), 0.0, -1.2)
			var heading := atan2(-vel.x, -vel.z)
			v.step(dt, {"position": pos, "velocity": vel, "heading": heading, "clear": wall_clear, "ground_y": 0.0, "opponents": [foe + Vector3(0, 0, -1.2 * t)]})
		results.append({"pos": v.transform.origin, "basis": v.transform.basis, "fov": v.fov})
	for idx in [0, 2]:
		var dp: float = results[idx].pos.distance_to(results[1].pos)
		var da: float = _angle_between(results[idx].basis, results[1].basis)
		var df: float = absf(results[idx].fov - results[1].fov)
		var label := "20 vs 60 Hz" if idx == 0 else "144 vs 60 Hz"
		check(dp < 0.05, "%s position agrees (dp=%.4f m)" % [label, dp])
		check(da < 0.03, "%s angle agrees (da=%.4f rad)" % [label, da])
		check(df < 0.35, "%s FOV agrees (df=%.3f deg)" % [label, df])


func test_input_devices_keys_and_manual_priority() -> void:
	var dt := 1.0 / 60.0
	var v := View.new()
	v.apply_settings({
		"sensitivity": 1.0,
		"mouse_sensitivity": 2.0,
		"stick_sensitivity": 1.5,
		"touch_sensitivity": 1.25,
		"invert_y": false,
		"fov": 64.0,
	})
	v.cut()
	v.step(0.0, {"position": Vector3.ZERO})

	# Mouse turn & per-device rate.
	v.turn_mouse(Vector2(100.0, 50.0))
	var expected_mouse_yaw := -100.0 * v.mouse_rate * 2.0
	var expected_mouse_pitch := -50.0 * v.mouse_rate * 2.0
	near(v.yaw, expected_mouse_yaw, 1e-3, "mouse yaw rate")
	near(v.pitch, expected_mouse_pitch, 1e-3, "mouse pitch rate")

	# Invert Y flips pitch direction.
	v.apply_settings({"invert_y": true})
	var p_before := v.pitch
	v.turn_mouse(Vector2(0.0, 50.0))
	check(v.pitch > p_before, "invert_y flips vertical mouse look")
	v.apply_settings({"invert_y": false})

	# Touch turn via handle_input(InputEventScreenDrag).
	var y_before := v.yaw
	var drag := InputEventScreenDrag.new()
	drag.relative = Vector2(-80.0, 0.0)
	check(v.handle_input(drag), "handle_input consumes screen drag")
	check(v.yaw > y_before, "touch drag turns yaw")

	# Stick turn through real interface/keys.gd (`Keys.way()` + `stick_deadzone`).
	var keys := Keys.new([
		{"id": "look", "stick": "right", "says": "Look", "in": ["foot"]},
	], {"stick_deadzone": 0.25})
	keys.joy_changed(0, true, "Xbox Wireless Controller", "")
	# Small drift inside deadzone must NOT turn camera.
	var drift_ev := InputEventJoypadMotion.new()
	drift_ev.device = 0
	drift_ev.axis = JOY_AXIS_RIGHT_X
	drift_ev.axis_value = 0.15
	keys.notice(drift_ev)
	var yaw_pre_drift := v.yaw
	v.turn_from_keys(keys, "look", "foot", dt)
	near(v.yaw, yaw_pre_drift, 1e-6, "stick inside Keys.stick_deadzone ignored")
	# Full deflection turns camera.
	var push_ev := InputEventJoypadMotion.new()
	push_ev.device = 0
	push_ev.axis = JOY_AXIS_RIGHT_X
	push_ev.axis_value = 1.0
	keys.notice(push_ev)
	v.turn_from_keys(keys, "look", "foot", dt)
	check(v.yaw < yaw_pre_drift - 0.03, "stick via Keys turns camera right")

	# Player's hand ALWAYS wins over automatic turn (in ride and fight!).
	v.set_mode("ride")
	v.yaw = 0.0
	v.cut()
	var ride_state := {"position": Vector3.ZERO, "velocity": Vector3(0, 0, -12.0), "heading": 0.0, "turn_rate": 0.8}
	v.step(0.0, ride_state)
	# Auto-turn wants yaw > 0 (left), player steers right (mouse +x -> yaw < 0).
	for _i in 20:
		v.turn_mouse(Vector2(25.0, 0.0))
		v.step(dt, ride_state)
	check(v.yaw < -0.5, "player hand wins over ride auto-turn (yaw=%.3f)" % v.yaw)
	# Even immediately after stopping mouse input, auto-turn stays suppressed for manual_hold.
	var held_yaw := v.yaw
	for _i in 20: # 0.33 s < manual_hold (0.85 s)
		v.step(dt, ride_state)
	near(v.yaw, held_yaw, 1e-4, "auto-turn stays silent during manual_hold")

	# Same test in fight mode: opponent at +X wants auto-yaw, player turns opposite.
	v.set_mode("fight")
	v.yaw = 0.0
	var fight_state := {"position": Vector3.ZERO, "opponents": [Vector3(2.2, 0.0, 0.0)]}
	v.step(0.0, fight_state)
	v.turn_mouse(Vector2(-30.0, 0.0))
	var fight_manual_yaw := v.yaw
	for _i in 20:
		v.step(dt, fight_state)
	near(v.yaw, fight_manual_yaw, 1e-4, "player hand wins over fight auto-turn")


func test_comfort_zeroing() -> void:
	var dt := 1.0 / 60.0
	var v := View.new()
	v.apply_settings({"fov": 64.0, "shake": 0.0, "sway": 0.0, "fov_motion": 0.0})
	v.set_mode("walk")
	v.cut()
	var f_eye := FightEye.new()
	f_eye.contact(Vector3(0, 1.2, -1), Vector3(1, 0.5, 0), 2.0, true, Basis.IDENTITY)
	f_eye.jolt(1.0)
	v.step(0.0, {"position": Vector3.ZERO, "velocity": Vector3(0, 0, -4.5), "sprinting": true})
	var ref_basis := v.transform.basis
	var ref_y := v.transform.origin.y
	var max_fov_diff := 0.0
	var max_basis_diff := 0.0
	var max_y_diff := 0.0
	for i in 90:
		if i == 10:
			v.jolt(1.0)
			v.knock(Vector3(1.0, 1.0, 0.0), 1.0)
			v.punch(1.0)
		if i == 30: v.set_mode("aim")
		if i == 50: v.set_mode("fight")
		if i == 70: v.set_mode("ride")
		var fx := f_eye.tick(dt, 1.0, true)
		var state := {
			"position": Vector3.ZERO,
			"velocity": Vector3(0, 0, -4.5) if i < 70 else Vector3(0, 0, -14.0),
			"sprinting": true,
			"turn_rate": 0.6 if i >= 70 else 0.0,
			"eye_fx": fx,
			"jolt_xform": Transform3D(Basis.from_euler(Vector3(0.08, -0.05, 0.09)), Vector3(0.05, 0.04, 0.0)),
		}
		v.step(dt, state)
		max_fov_diff = maxf(max_fov_diff, absf(v.fov - 64.0))
		if i < 30: # Still in walk with fixed yaw/pitch: bob + shake + eye_fx + jolt must all be zero!
			max_basis_diff = maxf(max_basis_diff, _angle_between(ref_basis, v.transform.basis))
			max_y_diff = maxf(max_y_diff, absf(v.transform.origin.y - ref_y))
	check(max_fov_diff < 1e-4, "fov_scale=0 locks FOV to base_fov across all modes and impacts (diff=%.5f)" % max_fov_diff)
	check(max_basis_diff < 1e-4, "shake_scale=0 & sway_scale=0 remove all shake/jolt/roll (diff=%.5f)" % max_basis_diff)
	check(max_y_diff < 1e-4, "sway_scale=0 removes walk bob (diff=%.5f)" % max_y_diff)


func test_night_face_light() -> void:
	var fl := FaceLight.new()
	root.add_child(fl)
	var speaker_mesh := MeshInstance3D.new()
	var wall_mesh := MeshInstance3D.new()
	root.add_child(speaker_mesh)
	root.add_child(wall_mesh)

	# Off by default.
	var cam_xf := Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 2.0))
	var face := Vector3(0, 1.6, 0.0)
	fl.update(cam_xf, face, 1.0, 1.0 / 60.0)
	check(not fl.enabled and not fl.lamp.visible and fl.lamp.light_energy == 0.0, "face light off by default")

	# Mark only the speaker, enable at night -> lights speaker's isolated layer, never wall layer.
	fl.mark(speaker_mesh, true)
	check((speaker_mesh.layers & fl.layer) != 0, "speaker mesh marked on face light layer")
	check((wall_mesh.layers & fl.layer) == 0, "wall mesh NOT on face light layer")
	check(fl.lamp.light_cull_mask == fl.layer and not fl.lamp.shadow_enabled, "shadowless isolated light mask")
	check(fl.lamp.omni_range <= 4.0, "short throw reaches speaker face only (%.2f m)" % fl.lamp.omni_range)

	fl.enabled = true
	# Daylight stays off.
	for _i in 30: fl.update(cam_xf, face, 0.0, 1.0 / 60.0)
	check(not fl.lamp.visible and fl.lamp.light_energy == 0.0, "face light off in daylight")

	# Night eases on smoothly and sits on camera side of face.
	for _i in 60: fl.update(cam_xf, face, 0.9, 1.0 / 60.0)
	check(fl.lamp.visible and fl.lamp.light_energy > 0.35 and fl.lamp.light_energy <= fl.max_energy + 1e-4,
		"face light reaches gentle night energy (%.3f)" % fl.lamp.light_energy)
	var dist_to_face := fl.lamp.global_position.distance_to(face)
	check(dist_to_face > 0.8 and dist_to_face < 2.0 and fl.lamp.global_position.z > face.z,
		"face light placed near speaker on camera side (dist=%.2f)" % dist_to_face)

	# Inactive (e.g. during staged cinema) fades back off cleanly.
	for _i in 120: fl.update(cam_xf, face, 0.9, 1.0 / 60.0, false)
	check(not fl.lamp.visible and fl.lamp.light_energy == 0.0, "face light fades off when inactive")

	# Cleanup.
	root.remove_child(fl)
	root.remove_child(speaker_mesh)
	root.remove_child(wall_mesh)
	fl.free()
	speaker_mesh.free()
	wall_mesh.free()


# On a phone that stands the person is nowhere near the edge of the picture, and at 16 by 9 exactly where somebody stands who says nothing about the shape.
func test_upright_picture() -> void:
	var across := {}
	for aspect in [0.46, 0.75, 16.0 / 9.0, 0.0]:
		var v := View.new()
		var actor := _Actor.new()
		var state := {"subject": actor, "velocity": Vector3.ZERO, "ground_y": 0.0}
		if aspect > 0.0: state.aspect = aspect
		v.cut()
		for i in 120: v.step(1.0 / 60.0, state)
		across[aspect] = _project(v.transform, v.fov, aspect if aspect > 0.0 else 16.0 / 9.0, Vector3(0, 1.64, 0)).x
		actor.free()
	check(absf(across[0.46]) < 0.25 and absf(across[0.75]) < 0.3, "upright: the person stands near the middle, %s" % across)
	near(across[16.0 / 9.0], across[0.0], 1e-5, "a wide picture is framed as before")


func test_outdoor_and_indoor_ceilings() -> void:
	# Outdoor floor without ceiling: camera looking up or climbing above 2.35 m is never pushed in.
	var outdoor := Ground.new()
	outdoor.floors = [{"min_x": -10.0, "max_x": 10.0, "min_z": -10.0, "max_z": 10.0, "y": 0.0}]
	var s_out = Sight.about(outdoor, Vector3(0, 1.4, 0), 6.0)
	near(s_out.reach(Vector3(0, 1.4, 0), Vector3.UP, 5.0), 5.0, 1e-4, "outdoor floor has no phantom 2.35 m ceiling")
	check(s_out.fits(Vector3(0, 2.6, 0)), "outdoor floor fits camera above 2.35 m")
	# Indoor floor without explicit ceiling gets CEILING (2.35 m); outdoor courtyard in indoor place overrides with indoor=false.
	var mixed := Ground.new()
	mixed.indoor = true
	mixed.floors = [
		{"min_x": -6.0, "max_x": 0.0, "min_z": -6.0, "max_z": 6.0, "y": 0.0},
		{"min_x": 0.0, "max_x": 6.0, "min_z": -6.0, "max_z": 6.0, "y": 0.0, "indoor": false},
		{"min_x": -6.0, "max_x": 0.0, "min_z": 6.0, "max_z": 12.0, "y": 0.0, "ceiling": 3.4},
	]
	var s_in = Sight.about(mixed, Vector3(0, 1.2, 0), 12.0)
	near(s_in.reach(Vector3(-3, 1.2, 0), Vector3.UP, 5.0), 1.15, 1e-4, "indoor floor keeps 2.35 m ceiling")
	check(not s_in.fits(Vector3(-3, 2.6, 0)), "indoor floor blocks camera above 2.35 m")
	near(s_in.reach(Vector3(3, 1.2, 0), Vector3.UP, 5.0), 5.0, 1e-4, "courtyard with indoor=false has open sky")
	near(s_in.reach(Vector3(-3, 1.2, 9), Vector3.UP, 5.0), 2.2, 1e-4, "explicit ceiling height honored")


func test_cost() -> void:
	# Measure existing Shoulder.eye() vs new View.step() (walk and 1v3 crowded narrow-street fight) in alternating turns.
	var street := _make_narrow_street()
	var walker := Walker.new()
	walker.setup(street)
	walker.place(Vector3(0, 0, 2.0))
	var shoulder := Shoulder.new()
	var view_walk := View.new()
	var view_fight := View.new()
	view_fight.set_mode("fight")
	var sight = Sight.about(street, Vector3(0, 1.4, 2.0), 10.0)
	var dt := 1.0 / 60.0
	var walk_state := {"position": Vector3(0, 0, 2.0), "velocity": Vector3(0, 0, -1.4), "clear": sight, "ground_y": 0.0}
	var fight_state := {
		"position": Vector3(0, 0, 2.0),
		"velocity": Vector3(0, 0, -0.5),
		"clear": sight,
		"ground_y": 0.0,
		"opponents": [Vector3(0.4, 0, -0.5), Vector3(-1.2, 0, -1.6), Vector3(1.1, 0, -2.0)],
		"bystanders": [Vector3(-1.5, 0, 4.0), Vector3(1.4, 0, 3.5), Vector3(-1.6, 0, 1.0), Vector3(1.5, 0, 0.8)],
	}
	# Warm up.
	for _i in 30:
		shoulder.eye(walker, 0.1, -0.1, dt)
		view_walk.step(dt, walk_state)
		view_fight.step(dt, fight_state)
	var n := 600
	var sh_us := []
	var vw_us := []
	var vf_us := []
	for turn in 4:
		var order := [0, 1, 2] if turn % 2 == 0 else [2, 1, 0]
		for which in order:
			var t0 := Time.get_ticks_usec()
			if which == 0:
				for i in n: shoulder.eye(walker, sin(i * 0.01) * 0.3, -0.1, dt)
				sh_us.append(float(Time.get_ticks_usec() - t0) / float(n))
			elif which == 1:
				for i in n: view_walk.step(dt, walk_state)
				vw_us.append(float(Time.get_ticks_usec() - t0) / float(n))
			else:
				for i in n: view_fight.step(dt, fight_state)
				vf_us.append(float(Time.get_ticks_usec() - t0) / float(n))
	sh_us.sort()
	vw_us.sort()
	vf_us.sort()
	print("COST (us/frame, 4 turns x %d): shoulder %.1f..%.1f | view walk %.1f..%.1f | view fight(3+4) %.1f..%.1f" % [
		n, sh_us[0], sh_us[-1], vw_us[0], vw_us[-1], vf_us[0], vf_us[-1]])
	check(vw_us[-1] < 2000.0 and vf_us[-1] < 4000.0, "per-frame CPU cost well within frame budget")
