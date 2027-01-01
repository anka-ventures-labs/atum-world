extends SceneTree
## Headless verification of addons/anka_world/weapons/bow.gd and sheets/recurve_bow.json:
## - Two unlike contexts:
##   A) Sea-level archery range (recurve_bow.json): nock, draw, hold sway & tiring,
##      let down, loose via weapons/flight.gd (published drop/drag), stick into static
##      and moving physics targets, retrieve/pick up, draw hand/string/arrow bone meeting
##      on Fixture.SIZES [0.8, 1.1], between-ends torso & wall penetration checks.
##   B) Mountain ridge (+2000 m) & deep canyon (-400 m) with thin air, ground.blocks-only
##      walls, player collision exception, and crossbow draw/wind (sheets/crossbow.json).
## - Started/cancelled at full running speed (6 m/s) at 20, 60 and 144 Hz.
## - 4,000-wall ground.blocks cost check.

const Bow := preload("res://addons/anka_world/weapons/bow.gd")
const Flight := preload("res://addons/anka_world/weapons/flight.gd")
const Ground := preload("res://addons/anka_world/walking/ground.gd")
const Fixture := preload("res://tests/person_fixture.gd")
const Person := Fixture.Controller

var failed := false
var checks := 0
var bow_sheet: Dictionary
var xbow_sheet: Dictionary
var worst_grip_err := 0.0
var worst_nock_err := 0.0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failed = true
	push_error("FAIL: " + what)


func bone_world(rig: Skeleton3D, id: String) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(id)).origin


func make_person(parent: Node, scale_f: float, floor_y: float) -> Person:
	var book := Fixture.new(scale_f)
	var p := Person.new()
	parent.add_child(p)
	p.setup(book.figure({"like": "guest"}), book.body.clips, func(_at: Vector3) -> float: return floor_y)
	return p


func make_phys_box(parent: Node, at: Vector3, size: Vector3, layer := 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	parent.add_child(body)
	body.global_position = at
	return body


func run() -> void:
	bow_sheet = JSON.parse_string(FileAccess.get_file_as_string("res://addons/anka_world/weapons/sheets/recurve_bow.json"))
	xbow_sheet = JSON.parse_string(FileAccess.get_file_as_string("res://addons/anka_world/weapons/sheets/crossbow.json"))
	test_published_arrow_ballistics()
	test_draw_sway_tiring_and_preconditions()
	test_draw_hand_string_arrow_meet_and_torso_clear()
	await test_stick_moving_target_pickup_and_wall_between()
	await test_crossbow_and_high_low_blocks(2000.0)
	await test_crossbow_and_high_low_blocks(-400.0)
	await test_full_speed_and_rates()
	test_ground_without_physics()
	test_volley_and_moved_walls()
	test_many_walls_cost()
	if not failed:
		print("ANKA BOW OK: %d checks, 20/60/144 Hz, worst bow-hand %.2f mm, draw-hand/string/arrow %.2f mm" % [
			checks, worst_grip_err * 1000.0, worst_nock_err * 1000.0])
	quit(int(failed))


# ----------------------------------------- Published arrow ballistics via weapons/flight.gd

func test_published_arrow_ballistics() -> void:
	var f := Flight.new()
	# Standard sea-level air (15 C, 1013.25 hPa): 45 lb recurve, 450 gr arrow @ 58 m/s, Cd*A = 1.6e-4 m2.
	# Published velocity retention (Park 2011 / Easton): ~15-16% loss at 50 m, ~20-22% loss at 70 m.
	var r50 := f.solve(bow_sheet.load, 50.0, 0.0, 4.0)
	check(not r50.is_empty(), "arrow did not reach 50 m")
	check(r50.speed > 47.0 and r50.speed < 51.0, "arrow 50 m speed out of published band: %.2f m/s" % r50.speed)
	check(r50.time > 0.88 and r50.time < 0.99, "arrow 50 m flight time: %.3f s" % r50.time)
	check(r50.height < -3.9 and r50.height > -4.7, "arrow 50 m drop: %.3f m" % r50.height)
	check(r50.drift > 0.15 and r50.drift < 0.65, "arrow 50 m crosswind drift in 4 m/s wind: %.3f m" % r50.drift)

	var r70 := f.solve(bow_sheet.load, 70.0)
	check(not r70.is_empty() and r70.speed > 44.0 and r70.speed < 48.0,
		"arrow 70 m speed out of published band: %.2f m/s" % float(r70.get("speed", 0.0)))

	# Thin high-altitude air (+2000 m, ~795 hPa) has less drag -> retains more speed at 50 m!
	f.air = Flight.air_at(5.0, 795.0)
	var r50_high := f.solve(bow_sheet.load, 50.0)
	check(r50_high.speed > r50.speed + 1.0, "thin mountain air should slow arrow less: %.2f vs %.2f" % [r50_high.speed, r50.speed])

	# Partial draw launches slower than full draw via elastic force-draw curve.
	var bow := Bow.new()
	root.add_child(bow)
	bow.setup(bow_sheet)
	var v_half := bow.launch_speed(0.5)
	var v_full := bow.launch_speed(1.0)
	check(v_half > v_full * 0.68 and v_half < v_full * 0.82,
		"half draw speed %.2f vs full %.2f" % [v_half, v_full])
	bow.free()


# ----------------------------------------- Draw, hold sway, tiring, let down & preconditions

func test_draw_sway_tiring_and_preconditions() -> void:
	var bow := Bow.new()
	root.add_child(bow)
	bow.setup(bow_sheet)
	bow.ammo = 0
	var dt := 1.0 / 60.0

	# Precondition: no ammo refuses nock/draw.
	check(not bow.nock() and bow.last_refusal == "no_ammo", "empty quiver refusal: %s" % bow.last_refusal)
	bow.ammo = 5

	# Precondition: can_shoot gate refuses draw while climbing/busy.
	bow.can_shoot = func() -> String: return "climbing"
	check(not bow.begin_draw() and bow.last_refusal == "climbing", "can_shoot refusal: %s" % bow.last_refusal)
	bow.can_shoot = Callable()

	# Under-drawn loose (< min_draw) refuses and lets down safely without wasting ammo!
	check(bow.nock(), "nock failed")
	for _i in 40: bow.step(dt, 0.0)
	check(bow.state == Bow.NOCKED, "expected NOCKED, got %d" % bow.state)
	check(bow.begin_draw(), "begin_draw failed")
	for _i in 6: bow.step(dt, 1.0) # ~0.12 draw < 0.25 min_draw
	var bad_shot := bow.loose(Vector3.FORWARD)
	check(bad_shot.is_empty() and bow.last_refusal == "under_drawn", "under-drawn loose should refuse: %s" % bow.last_refusal)
	check(bow.ammo == 5, "under-drawn loose wasted ammo (%d)" % bow.ammo)
	for _i in 40: bow.step(dt, 0.0)
	check(bow.state == Bow.NOCKED and bow.draw == 0.0, "under-drawn did not let down to NOCKED")

	# Full draw -> hold -> measure sway early (calm) vs late (tired) -> let down cleanly!
	check(bow.begin_draw(), "second draw failed")
	for _i in 65: bow.step(dt, 1.0)
	check(bow.state == Bow.HOLDING and bow.draw >= 0.99, "did not reach full HOLDING draw: state=%d draw=%.2f" % [bow.state, bow.draw])
	var calm_sway := 0.0
	for _i in 35:
		bow.step(dt, 1.0)
		calm_sway = maxf(calm_sway, bow.sway.length())
	var tired_sway := 0.0
	for _i in 220:
		bow.step(dt, 1.0)
		if bow.hold_stamina < 0.35:
			tired_sway = maxf(tired_sway, bow.sway.length())
	check(bow.hold_stamina < 0.35, "holding full draw did not tire: stamina=%.2f" % bow.hold_stamina)
	check(tired_sway > calm_sway * 2.2, "tired sway did not grow: tired=%.4f calm=%.4f" % [tired_sway, calm_sway])

	# Explicit let_down mid-hold returns to NOCKED with ammo intact!
	check(bow.let_down(), "let_down failed")
	for _i in 40: bow.step(dt, 0.0)
	check(bow.state == Bow.NOCKED and bow.draw == 0.0 and bow.ammo == 5,
		"let_down did not settle cleanly: state=%d draw=%.2f ammo=%d" % [bow.state, bow.draw, bow.ammo])

	# Exhaustion auto-let-down never locks up!
	bow.hold_stamina = 0.08
	check(bow.begin_draw(), "exhaustion draw")
	for _i in 120: bow.step(dt, 1.0)
	check(bow.state in [Bow.LETTING_DOWN, Bow.NOCKED], "exhaustion should auto let_down, got state=%d" % bow.state)
	for _i in 45: bow.step(dt, 0.0)
	check(bow.state == Bow.NOCKED, "exhaustion did not finish letting down: state=%d" % bow.state)
	bow.free()


# ---------------------------- Draw hand, string, arrow meet & zero torso clipping

func test_draw_hand_string_arrow_meet_and_torso_clear() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var dt := 1.0 / 60.0

	for scale_f: float in Fixture.SIZES:
		var p := make_person(stage, scale_f, 0.0)
		var bow := Bow.new()
		stage.add_child(bow)
		bow.setup(bow_sheet)
		bow.state = Bow.HOLDING
		var feet := Vector3(0.0, 0.0, 0.0)
		var aim := Vector3(0.0, 0.04, -1.0).normalized()
		p.seat = func() -> Dictionary: return bow.archer_pose(p, feet, aim, 1.0)

		for d_val: float in [0.0, 0.5, 1.0]:
			bow.draw = d_val
			p.global_position = feet
			p.global_rotation = Vector3.ZERO
			p.step(dt)
			# Independent measurements from Skeleton3D bones + bow rig geometry!
			var l_palm := p.palm("left")
			var r_palm := p.palm("right")
			var grip := bow.grip_world()
			var nock := bow.nock_world()
			var a_nock := bow.arrow_nock_world()
			var s_pts := bow.string_points_world()
			var g_err := l_palm.distance_to(grip)
			var n_err := r_palm.distance_to(nock)
			var an_err := a_nock.distance_to(nock)
			var sn_err := s_pts[1].distance_to(nock)
			worst_grip_err = maxf(worst_grip_err, g_err)
			worst_nock_err = maxf(worst_nock_err, maxf(n_err, maxf(an_err, sn_err)))
			check(g_err < 0.012, "bow palm missed grip (scale=%.1f draw=%.1f): %.1f mm" % [scale_f, d_val, g_err * 1000.0])
			check(n_err < 0.012, "draw palm missed string nock (scale=%.1f draw=%.1f): %.1f mm" % [scale_f, d_val, n_err * 1000.0])
			check(an_err < 0.0005 and sn_err < 0.0005, "arrow/string nock mismatch: %.3f / %.3f mm" % [an_err * 1000.0, sn_err * 1000.0])

			# Between-ends check: neither string segment nor arrow shaft may pass through the archer's chest/head!
			var chest_pt := bone_world(p.skeleton, "Chest")
			var head_pt := bone_world(p.skeleton, "Head")
			for pair: Array in [[s_pts[0], s_pts[1]], [s_pts[1], s_pts[2]], [a_nock, bow.arrow_tip_world()]]:
				var d_chest := _pt_seg_dist(chest_pt, pair[0], pair[1])
				var d_head := _pt_seg_dist(head_pt, pair[0], pair[1])
				check(d_chest > 0.055 * scale_f, "bow string/arrow clipped chest (scale=%.1f draw=%.1f): %.1f mm" % [scale_f, d_val, d_chest * 1000.0])
				check(d_head > 0.045 * scale_f, "bow string/arrow clipped head (scale=%.1f draw=%.1f): %.1f mm" % [scale_f, d_val, d_head * 1000.0])
		p.seat = Callable()
		bow.free()
		p.free()
	stage.free()


static func _pt_seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-10: return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


# -------------------------- Stick in moving target, pickup, wall-between & player exclusion

func test_stick_moving_target_pickup_and_wall_between() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	# Moving target at z = -14 m.
	var target := AnimatableBody3D.new()
	target.sync_to_physics = false
	target.collision_layer = 1
	var tcs := CollisionShape3D.new()
	var tbox := BoxShape3D.new()
	tbox.size = Vector3(2.0, 2.0, 0.3)
	tcs.shape = tbox
	target.add_child(tcs)
	stage.add_child(target)
	target.global_position = Vector3(0.0, 1.4, -14.0)

	# Archer's own body standing at origin (excluded via RID so arrow never hits self!).
	var archer_body := CharacterBody3D.new()
	archer_body.collision_layer = 1
	var acs := CollisionShape3D.new()
	var acap := CapsuleShape3D.new()
	acap.radius = 0.32
	acap.height = 1.78
	acs.shape = acap
	acs.position.y = 0.89
	archer_body.add_child(acs)
	stage.add_child(archer_body)
	archer_body.global_position = Vector3(0.0, 0.0, 0.0)
	for _i in 3: await physics_frame

	var sp := root.world_3d.direct_space_state
	var bow := Bow.new()
	stage.add_child(bow)
	bow.setup(bow_sheet)
	bow.ammo = 3
	bow.update_rig(Vector3(0.0, 1.45, -0.55), Vector3.FORWARD)
	var dt := 1.0 / 60.0
	var excl: Array[RID] = [archer_body.get_rid()]

	# Draw fully and loose straight at moving target!
	check(bow.begin_draw(), "range draw")
	for _i in 85: bow.step(dt, 1.0, Vector3.FORWARD, sp, 1, excl)
	check(bow.state == Bow.HOLDING, "range did not reach HOLDING")
	var aim := Vector3(0.0, 0.025, -1.0).normalized()
	bow.sway = Vector2.ZERO
	var shot := bow.loose(aim, sp, 1, excl, Vector3.ZERO, Vector3(0.0, 1.45, 0.0))
	check(not shot.is_empty() and bow.ammo == 2, "range loose failed: ammo=%d" % bow.ammo)
	check(bow.flight.shots.size() == 1, "arrow did not enter weapons/flight.gd!")

	for _i in 60:
		bow.step(dt, 0.0, aim, sp, 1, excl)
		if not bow.stuck_arrows.is_empty(): break
	check(bow.stuck_arrows.size() == 1, "arrow did not stick into target (stuck=%d)" % bow.stuck_arrows.size())
	var arr: Dictionary = bow.stuck_arrows[0]
	check(arr.collider == target, "arrow hit wrong body: %s" % [arr.collider])
	var pos_before: Vector3 = arr.position

	# Move & turn the target -> stuck arrow must ride rigidly with it!
	target.global_position = Vector3(3.5, 1.4, -14.0)
	target.global_rotation = Vector3(0.0, 0.4, 0.0)
	bow.step(dt, 0.0, aim, sp, 1, excl)
	check(arr.position.distance_to(pos_before) > 3.0 and arr.position.x > 3.0,
		"stuck arrow did not ride moving target: %s -> %s" % [pos_before, arr.position])
	# Nearby pickup at target's new location recovers ammo to 3!
	var near := bow.nearby_arrows(Vector3(3.5, 1.4, -13.5), 2.5)
	check(near.size() == 1, "nearby_arrows did not find moved arrow")
	check(bow.pick_up(near[0]) and bow.ammo == 3 and bow.stuck_arrows.is_empty(),
		"pick_up failed: ammo=%d stuck=%d" % [bow.ammo, bow.stuck_arrows.size()])

	# Between-ends wall guard: place thin wall right between archer's eye (z=0) and bow rest (z=-0.65)!
	var thin_wall := make_phys_box(stage, Vector3(0.0, 1.4, -0.35), Vector3(4.0, 3.0, 0.12))
	for _i in 2: await physics_frame
	# Put the bow away and take it back without replacing its flight or ammunition.
	stage.remove_child(bow)
	stage.add_child(bow)
	bow.state = Bow.HOLDING
	bow.draw = 1.0
	bow.sway = Vector2.ZERO
	bow.update_rig(Vector3(0.0, 1.45, -0.65), Vector3.FORWARD)
	check(not bow.verify_rig_clear(sp, 1, excl), "verify_rig_clear missed wall intersecting bow/arrow!")
	var w_shot := bow.loose(Vector3.FORWARD, sp, 1, excl, Vector3.ZERO, Vector3(0.0, 1.45, 0.0))
	check(not w_shot.is_empty(), "wall-backed loose failed")
	for _i in 15:
		bow.step(dt, 0.0, Vector3.FORWARD, sp, 1, excl)
		if not bow.stuck_arrows.is_empty(): break
	check(bow.stuck_arrows.size() == 1 and bow.stuck_arrows[0].collider == thin_wall,
		"arrow passed through wall between eye and bow rest! hit=%s" % [bow.stuck_arrows])
	check(bow.flying_arrows.is_empty() and bow.flight.shots.is_empty(), "A re-equipped bow retires its arrow on impact")
	stage.free()
	await process_frame


# ------------------------- Context B: Crossbow + ground.blocks-only walls at +2000 m & -400 m

func test_crossbow_and_high_low_blocks(base_y: float) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var g := Ground.new()
	g.floors = [{"min_x": -50.0, "max_x": 50.0, "min_z": -50.0, "max_z": 50.0, "y": base_y}]
	# Target wall exists ONLY in ground.blocks (zero physics colliders!).
	g.blocks["stone_target"] = {"at": Vector3(0.0, base_y + 1.5, -18.0), "size": Vector3(6.0, 3.0, 0.6)}

	var bow := Bow.new()
	stage.add_child(bow)
	bow.setup(xbow_sheet, null, g)
	check(bow.is_crossbow, "crossbow.json not detected as crossbow")
	bow.ammo = 2
	bow.update_rig(Vector3(0.0, base_y + 1.45, -0.5), Vector3.FORWARD)
	var dt := 1.0 / 60.0

	# Precondition: unwound crossbow refuses loose.
	check(bow.loose(Vector3.FORWARD).is_empty() and bow.last_refusal == "not_wound",
		"unwound crossbow should refuse: %s" % bow.last_refusal)

	# Start winding -> cancel halfway -> must NOT leave crossbow wound!
	check(bow.wind(), "crossbow wind failed")
	for _i in 30: bow.step(dt, 0.0)
	check(bow.state == Bow.WINDING and bow.draw > 0.05, "crossbow not winding")
	bow.cancel()
	check(bow.state == Bow.IDLE and not bow.wound and bow.draw == 0.0,
		"cancelled crossbow wind left dirty state: state=%d wound=%s draw=%.2f" % [bow.state, bow.wound, bow.draw])

	# Wind completely -> latched with zero arm tiring!
	check(bow.wind(), "crossbow full wind")
	for _i in 340: bow.step(dt, 0.0)
	check(bow.wound and bow.state == Bow.WOUND and bow.draw == 1.0,
		"crossbow did not finish winding: state=%d wound=%s" % [bow.state, bow.wound])
	# Precondition (Veil bow.gd): raising to shoulder blocks loose until raised >= 0.9!
	bow.raise(true)
	bow.step(dt, 1.0) # raised ~0.06
	check(bow.loose(Vector3.FORWARD).is_empty() and bow.last_refusal == "not_raised",
		"partially raised crossbow should refuse: %s" % bow.last_refusal)
	for _i in 60: bow.step(dt, 1.0)
	check(bow.raised >= 0.99 and bow.hold_stamina == 1.0, "wound crossbow should stay untired at full raise")

	# Loose bolt into ground.blocks-only wall at base_y (+2000 m or -400 m)!
	bow.sway = Vector2.ZERO
	var shot := bow.loose(Vector3(0.0, 0.02, -1.0).normalized(), null, 1, [], Vector3.ZERO, Vector3(0.0, base_y + 1.45, 0.0))
	check(not shot.is_empty(), "crossbow loose failed at y=%.0f" % base_y)
	for _i in 60:
		bow.step(dt, 0.0)
		if not bow.stuck_arrows.is_empty(): break
	check(bow.stuck_arrows.size() == 1 and str(bow.stuck_arrows[0].hit.get("block_id", "")) == "stone_target",
		"crossbow bolt missed ground.blocks wall at y=%.0f: %s" % [base_y, bow.stuck_arrows])
	check(bow.pick_up(bow.stuck_arrows[0]) and bow.ammo == 2, "crossbow bolt pickup failed at y=%.0f" % base_y)
	stage.free()
	await process_frame


# ----------------------------------------- Full speed (6 m/s) at 20, 60 and 144 Hz

func test_full_speed_and_rates() -> void:
	var hits := []
	for hz: int in [20, 60, 144]:
		var stage := Node3D.new()
		root.add_child(stage)
		make_phys_box(stage, Vector3(0.0, 1.5, -24.0), Vector3(12.0, 8.0, 0.5))
		for _i in 2: await physics_frame
		var sp := root.world_3d.direct_space_state
		var bow := Bow.new()
		stage.add_child(bow)
		bow.setup(bow_sheet)
		var dt := 1.0 / float(hz)
		bow.update_rig(Vector3(0.0, 1.5, 0.0), Vector3.FORWARD)
		# Draw while sprinting at 6 m/s sideways (carried velocity).
		var run_vel := Vector3(6.0, 0.0, 0.0)
		check(bow.begin_draw(), "rate %d Hz draw" % hz)
		var elapsed := 0.0
		while elapsed < 1.35:
			bow.step(dt, 1.0, Vector3.FORWARD, sp, 1, [], run_vel)
			elapsed += dt
		check(bow.state == Bow.HOLDING and bow.draw >= 0.99, "rate %d Hz did not reach full draw" % hz)
		bow.sway = Vector2.ZERO
		var shot := bow.loose(Vector3(0.0, 0.04, -1.0).normalized(), sp, 1, [], run_vel)
		check(not shot.is_empty(), "rate %d Hz loose failed" % hz)
		var sim_t := 0.0
		while sim_t < 1.5 and bow.stuck_arrows.is_empty():
			bow.step(dt, 0.0, Vector3.FORWARD, sp, 1, [], run_vel)
			sim_t += dt
		check(bow.stuck_arrows.size() == 1, "rate %d Hz arrow did not hit wall" % hz)
		hits.append(bow.stuck_arrows[0].position)
		stage.free()
		await process_frame
	# All three rates (20, 60, 144 Hz) must hit the same spot within 2 cm (and show real sideways lead from 6 m/s)!
	var spread := maxf((hits[0] as Vector3).distance_to(hits[1]), (hits[1] as Vector3).distance_to(hits[2]))
	check((hits[1] as Vector3).x > 2.0, "arrow ignored archer's 6 m/s carried velocity: %s" % hits[1])
	check(spread < 0.02, "20/60/144 Hz arrow hit spread %.4f m: %s" % [spread, hits])


# ----------------------------------------- 4,000-wall ground.blocks cost check

func test_many_walls_cost() -> void:
	var took := []
	for many: int in [0, 4000]:
		var stage := Node3D.new()
		root.add_child(stage)
		var g := Ground.new()
		g.floors = [{"min_x": -900.0, "max_x": 900.0, "min_z": -900.0, "max_z": 900.0, "y": 0.0}]
		for i in many:
			g.blocks["w%d" % i] = {"at": Vector3(60.0 + (i % 80) * 9.0, 1.5, (int(i / 80) - 25) * 9.0), "size": Vector3(4.0, 3.0, 4.0)}
		var bow := Bow.new()
		stage.add_child(bow)
		bow.setup(bow_sheet, null, g)
		bow.update_rig(Vector3(0.0, 1.5, 0.0), Vector3.FORWARD)
		bow.state = Bow.HOLDING
		bow.draw = 1.0
		bow.sway = Vector2.ZERO
		bow.loose(Vector3(0.0, 0.15, -1.0).normalized())
		bow.step(1.0 / 60.0) # warm near-cache
		var t0 := Time.get_ticks_usec()
		for _i in 60:
			bow.step(1.0 / 60.0)
		took.append(float(Time.get_ticks_usec() - t0) / 60.0)
		stage.free()
	print("  bow + flying arrow step: %.1f us (0 walls), %.1f us (4000 walls)" % took)
	check(took[1] < took[0] * 4.0 + 120.0, "bow many walls too slow: %.1f us vs %.1f us" % [took[1], took[0]])


func loose_at(bow: Bow, from: Vector3, dir: Vector3) -> void:
	bow.update_rig(from, dir)
	bow.state = Bow.HOLDING
	bow.draw = 1.0
	bow.sway = Vector2.ZERO
	bow.loose(dir)


# An arrow comes down somewhere, also in a place whose ground is not in the physics.
func test_ground_without_physics() -> void:
	for base: float in [0.0, -430.0]:
		for kind in ["floors", "mesh"]:
			for hz: int in [20, 60]:
				var stage := Node3D.new()
				root.add_child(stage)
				var g := Ground.new()
				# A flat floor, or a hillside that falls by one in five towards -Z.
				var fall := 0.0 if kind == "floors" else 0.2
				if kind == "floors": g.floors = [{"min_x": -200.0, "max_x": 200.0, "min_z": -200.0, "max_z": 200.0, "y": base}]
				else:
					var y := func(z: float) -> float: return base + z * fall
					var a := Vector3(-150, y.call(-150.0), -150); var b := Vector3(150, y.call(-150.0), -150)
					var c := Vector3(150, y.call(150.0), 150); var d := Vector3(-150, y.call(150.0), 150)
					g.add_faces(PackedVector3Array([a, b, c, a, c, d]))
				var bow := Bow.new()
				stage.add_child(bow)
				bow.setup(bow_sheet, null, g)
				for dir: Vector3 in [Vector3(0, -0.3, -1).normalized(), Vector3(0, 0.1, -1).normalized(), Vector3(0.2, -1, -0.2).normalized()]:
					loose_at(bow, Vector3(0, base + 1.5, 0), dir)
				for _i in hz * 6: bow.step(1.0 / hz)
				var who := "%s at %.0f m, %d Hz" % [kind, base, hz]
				check(bow.stuck_arrows.size() == 3 and bow.flying_arrows.is_empty(), "%s: %d of 3 arrows came down" % [who, bow.stuck_arrows.size()])
				for a: Dictionary in bow.stuck_arrows:
					check(absf(a.position.y - (base + a.position.z * fall)) < 0.03, "%s: sticks %.2f m off the ground" % [who, a.position.y - base - a.position.z * fall])
				stage.free()
	# Under a bridge and off a roof: what it does not meet does not stop it.
	var stage := Node3D.new()
	root.add_child(stage)
	var g := Ground.new()
	g.floors = [{"min_x": -5.0, "max_x": 5.0, "min_z": -14.0, "max_z": -8.0, "y": 2.0, "low": 1.2, "high": 4.0}, {"min_x": -200.0, "max_x": 200.0, "min_z": -200.0, "max_z": 200.0, "y": 0.0}]
	var bow := Bow.new()
	stage.add_child(bow)
	bow.setup(bow_sheet, null, g)
	loose_at(bow, Vector3(0, 1.4, 0), Vector3(0, 0.0, -1))
	for _i in 300: bow.step(1.0 / 60.0)
	check(bow.stuck_arrows.size() == 1 and absf(bow.stuck_arrows[0].position.y) < 0.03 and bow.stuck_arrows[0].position.z < -15.0,
		"an arrow under a bridge: %s" % [bow.stuck_arrows.map(func(a: Dictionary) -> Vector3: return a.position)])
	stage.free()


# Many in the air at once over a big place: what each costs, and that a wall that is another by now is seen.
func test_volley_and_moved_walls() -> void:
	var took := []
	for many: int in [0, 4000]:
		var stage := Node3D.new()
		root.add_child(stage)
		var g := Ground.new()
		g.floors = [{"min_x": -900.0, "max_x": 900.0, "min_z": -900.0, "max_z": 900.0, "y": 0.0}]
		for i in many:
			g.blocks["w%d" % i] = {"at": Vector3(60.0 + (i % 80) * 9.0, 1.5, (int(i / 80) - 25) * 9.0), "size": Vector3(4.0, 3.0, 4.0)}
		var bow := Bow.new()
		stage.add_child(bow)
		bow.setup(bow_sheet, null, g)
		for i in 12: loose_at(bow, Vector3(0, 1.5, 0), Vector3(-sin(i * 0.5), 0.5, -cos(i * 0.5)).normalized())
		bow.step(1.0 / 60.0)
		var t0 := Time.get_ticks_usec()
		for _i in 60: bow.step(1.0 / 60.0)
		took.append(float(Time.get_ticks_usec() - t0) / 60.0)
		check(bow.flying_arrows.size() == 12, "%d of 12 arrows fly after a second" % bow.flying_arrows.size())
		stage.free()
	print("  twelve arrows in the air: %.0f us a step (0 walls), %.0f us (4000 walls)" % took)
	check(took[1] < took[0] * 1.6 + 500.0, "twelve arrows over 4,000 walls take %.0f us a step, %.0f us without walls" % [took[1], took[0]])

	var stage := Node3D.new()
	root.add_child(stage)
	var g := Ground.new()
	g.floors = [{"min_x": -200.0, "max_x": 200.0, "min_z": -200.0, "max_z": 200.0, "y": 0.0}]
	g.blocks = {"gate": {"at": Vector3(20, 1.5, -12), "size": Vector3(4, 3, 0.4)}}
	var bow := Bow.new()
	stage.add_child(bow)
	bow.setup(bow_sheet, null, g)
	bow.step(1.0 / 60.0)
	check(bow.verify_rig_clear(), "a wall 20 m away is in the bow")
	g.blocks = {"gate": {"at": Vector3(0, 1.5, -12), "size": Vector3(4, 3, 0.4)}}
	loose_at(bow, Vector3(0, 1.5, 0), Vector3.FORWARD)
	for _i in 60: bow.step(1.0 / 60.0)
	check(bow.stuck_arrows.size() == 1 and absf(bow.stuck_arrows[0].position.z + 11.8) < 0.05, "the arrow flew through the gate that was put there")
	stage.free()
