extends SceneTree
## Headless verification of addons/anka_world/walking/climb.gd and rope.gd:
## - Two unlike contexts:
##   A) Stone house courtyard (ground.blocks only): ledges, low headroom, overhangs,
##      leaning ladder (multiple rung spacings), drainpipe, occupancy/cooldown, climb-down.
##   B) High cliff & deep gorge (-400 m and +2000 m, Godot 3D physics only + player body
##      collision exception): physics ledge, grappling-hook rope up & down, catenary sag,
##      free-hanging rope swing, mid-span obstacle rejection.
## - Independent Skeleton3D bone measurements on Fixture.SIZES [0.8, 1.1] (never asking
##   climb.pose() for its own targets): hands & feet on ladder rungs, ledge edges, live rope.
## - Full-speed (6 m/s) start & mid-action cancel/drop at 20, 60 and 144 Hz.
## - Between-ends wall checks (rope through beam, shimmy into side wall, limbs vs wall).
## - 4,000-wall ground.blocks cost check.

const Ground := preload("res://addons/anka_world/walking/ground.gd")
const Climb := preload("res://addons/anka_world/walking/climb.gd")
const Rope := preload("res://addons/anka_world/walking/rope.gd")
const Fixture := preload("res://tests/person_fixture.gd")
const Person := Fixture.Controller

var failed := false
var checks := 0
var worst_rung_hand := 0.0
var worst_rung_foot := 0.0
var worst_ledge_hand := 0.0
var worst_rope_hand := 0.0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failed = true
	push_error("FAIL: " + what)


func bone_world(rig: Skeleton3D, id: String) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(id)).origin


func make_person(parent: Node, scale_f: float, floor_cb: Callable) -> Person:
	var book := Fixture.new(scale_f)
	var p := Person.new()
	parent.add_child(p)
	p.setup(book.figure({"like": "guest"}), book.body.clips, floor_cb)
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
	test_stone_house_ledges_and_refusals()
	test_ladders_any_rung_spacing_and_sizes()
	test_ladder_occupancy_and_pipe()
	test_climb_down_and_mid_cancel()
	for hz: int in [20, 60, 144]:
		test_full_speed_and_rates(hz)
	await test_physics_cliff_and_elevations(-400.0)
	await test_physics_cliff_and_elevations(2000.0)
	await test_rope_throw_sag_swing_and_between_ends()
	test_low_walls()
	test_one_clock_and_moved_walls()
	test_many_walls_cost()
	if not failed:
		print("ANKA CLIMBING OK: %d checks, 20/60/144 Hz, worst rung hand/foot %.2f/%.2f mm, ledge hand %.2f mm, rope hand %.2f mm" % [
			checks, worst_rung_hand * 1000.0, worst_rung_foot * 1000.0,
			worst_ledge_hand * 1000.0, worst_rope_hand * 1000.0])
	quit(int(failed))


# ------------------------------------------------ Context A: Stone house (ground.blocks only)

func test_stone_house_ledges_and_refusals() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var g := Ground.new()
	g.floors = [{"min_x": -30.0, "max_x": 30.0, "min_z": -30.0, "max_z": 30.0, "y": 0.0}]
	# Main courtyard garden wall: top at y = 2.0, front face at z = -1.5, x in [-3, +3].
	g.blocks["garden_wall"] = {"at": Vector3(0.0, 1.0, -2.0), "size": Vector3(6.0, 2.0, 1.0)}
	# Side pillar sticking out at x = +1.8 to stop shimmying before clipping into it.
	g.blocks["side_pillar"] = {"at": Vector3(2.2, 1.5, -1.0), "size": Vector3(0.8, 3.0, 1.2)}
	# Too-tall wall at x = -12: height 4.2 m.
	g.blocks["tall_wall"] = {"at": Vector3(-12.0, 2.1, -2.0), "size": Vector3(4.0, 4.2, 1.0)}
	# Too-low kerb at x = -18: height 0.25 m.
	g.blocks["low_kerb"] = {"at": Vector3(-18.0, 0.125, -2.0), "size": Vector3(4.0, 0.25, 1.0)}
	# Overhanging beam wall at x = +10: wall height 2.0 m, ceiling beam at y = 2.6..3.0 directly over front face.
	g.blocks["beam_wall"] = {"at": Vector3(10.0, 1.0, -2.0), "size": Vector3(4.0, 2.0, 1.0)}
	g.blocks["overhead_beam"] = {"at": Vector3(10.0, 2.75, -1.4), "size": Vector3(4.0, 0.35, 1.6)}
	# Low-headroom crouch ledge at x = +18: wall height 1.8 m, roof slab above landing leaving 1.45 m room.
	g.blocks["low_ledge"] = {"at": Vector3(18.0, 0.9, -2.0), "size": Vector3(4.0, 1.8, 1.0)}
	g.blocks["low_roof"] = {"at": Vector3(18.0, 3.45, -2.2), "size": Vector3(4.0, 0.4, 1.4)}
	# Impossible tight slot at x = +24: wall height 1.8 m, thick roof slab from y=2.5 to y=4.1 leaving 0.7 m slot.
	g.blocks["tight_ledge"] = {"at": Vector3(24.0, 0.9, -2.0), "size": Vector3(4.0, 1.8, 1.0)}
	g.blocks["tight_roof"] = {"at": Vector3(24.0, 3.3, -2.2), "size": Vector3(4.0, 1.6, 1.4)}
	# Scramble wall (2.6 m > REACH_UP 2.25 m) at x = -6.
	g.blocks["scramble_wall"] = {"at": Vector3(-6.0, 1.3, -2.0), "size": Vector3(4.0, 2.6, 1.0)}

	var p := make_person(stage, 1.0, func(at: Vector3) -> float: return g.floor_height_at(at))
	var climb := Climb.new(p, g)
	climb.use_physics = false

	# Refusals must name the real reason.
	var r_tall := climb.find_hold(Vector3(-12.0, 0.0, -1.0), Vector3.FORWARD)
	check(not r_tall.ok and r_tall.reason == "too_high", "tall wall refusal: got %s" % [r_tall])
	var r_low := climb.find_hold(Vector3(-18.0, 0.0, -1.0), Vector3.FORWARD)
	check(not r_low.ok and r_low.reason == "too_low", "low kerb refusal: got %s" % [r_low])
	var r_beam := climb.find_hold(Vector3(10.0, 0.0, -1.0), Vector3.FORWARD)
	check(not r_beam.ok and r_beam.reason in ["blocked_overhead", "no_room"], "overhead beam refusal: got %s" % [r_beam])
	var r_tight := climb.find_hold(Vector3(24.0, 0.0, -1.0), Vector3.FORWARD)
	check(not r_tight.ok and r_tight.reason in ["no_room", "blocked_overhead"], "tight slot refusal: got %s" % [r_tight])

	# Stamina refusal on scramble wall (Veil precondition: rise > REACH_UP requires stamina).
	climb.tires = true
	climb.stamina = 0.10
	var r_stam := climb.find_hold(Vector3(-6.0, 0.0, -1.0), Vector3.FORWARD)
	check(not r_stam.ok and r_stam.reason == "low_stamina", "low stamina refusal: got %s" % [r_stam])
	climb.stamina = 1.0
	var r_stam_ok := climb.find_hold(Vector3(-6.0, 0.0, -1.0), Vector3.FORWARD)
	check(r_stam_ok.ok, "scramble wall with stamina should succeed: got %s" % [r_stam_ok])
	climb.tires = false

	# Precondition can_climb (Veil carrying/holding check) and allow_hold (Veil only_by_ladder).
	climb.can_climb = func() -> String: return "carrying"
	var r_carry := climb.find_hold(Vector3(0.0, 0.0, -1.0), Vector3.FORWARD)
	check(not r_carry.ok and r_carry.reason == "carrying", "can_climb refusal: got %s" % [r_carry])
	climb.can_climb = Callable()
	climb.allow_hold = func(_h: Dictionary) -> bool: return false
	var r_forbid := climb.find_hold(Vector3(0.0, 0.0, -1.0), Vector3.FORWARD)
	check(not r_forbid.ok and r_forbid.reason == "forbidden", "allow_hold refusal: got %s" % [r_forbid])
	climb.allow_hold = Callable()

	# Low headroom crouch mantle (Veil _mantle.low -> ended_crouched = true).
	var r_crouch := climb.find_hold(Vector3(18.0, 0.0, -1.0), Vector3.FORWARD, {"auto_pull_up": true})
	check(r_crouch.ok and bool(r_crouch.hold.low), "low headroom ledge should require crouch: %s" % [r_crouch])
	check(climb.start(r_crouch.hold, Vector3(18.0, 0.0, -1.0), 0.0), "start crouch ledge")
	for _i in 120:
		climb.step(1.0 / 60.0, 0.0, 0.0)
	check(not climb.active() and climb.ended_crouched and absf(climb.position.y - 1.83) < 0.08,
		"crouch mantle did not finish crouched on top: active=%s crouched=%s at=%s" % [climb.active(), climb.ended_crouched, climb.position])

	# Hang -> shimmy -> pillar stop -> independent bone check -> pull up on garden wall.
	var start_at := Vector3(0.0, 0.0, -0.9)
	p.global_position = start_at
	var found := climb.find_hold(start_at, Vector3.FORWARD)
	check(found.ok and found.hold.kind == "ledge", "garden wall ledge not found: %s" % [found])
	check(climb.start(found.hold, start_at, 0.0), "start garden wall")
	var dt := 1.0 / 60.0
	for _i in 50: climb.step(dt, 0.0, 0.0)
	check(climb.state == Climb.HANG, "expected HANG state, got %d" % climb.state)

	# Measure hands independently against real wall top edge (y = 2.0, z = -1.5).
	var lp := p.palm("left")
	var rp := p.palm("right")
	var err_l := Vector2(lp.y - 2.0, lp.z - (-1.5)).length()
	var err_r := Vector2(rp.y - 2.0, rp.z - (-1.5)).length()
	worst_ledge_hand = maxf(worst_ledge_hand, maxf(err_l, err_r))
	check(err_l < 0.015 and err_r < 0.015, "ledge palms missed edge (y=2.0, z=-1.5): L=%s R=%s" % [lp, rp])

	# Between-ends check: shoulders, elbows, hips, knees must stay outside wall (z > -1.5).
	for bname: String in ["Hips", "LeftUpperArm", "LeftLowerArm", "RightUpperArm", "RightLowerArm", "LeftLowerLeg", "RightLowerLeg"]:
		var bp := bone_world(p.skeleton, bname)
		check(bp.z > -1.5 - 0.01, "limb %s penetrated wall z=-1.5: %s" % [bname, bp])

	# Shimmy right toward side pillar (pillar starts at x = 1.8): must stop before penetrating pillar!
	for _i in 210:
		climb.step(dt, 0.0, 1.0)
		check(Ground.inside(g.blocks["side_pillar"], climb.position, 0.18) <= 0.005,
			"shimmy entered side_pillar at %s" % climb.position)
	check(climb.position.x > 0.6 and climb.position.x < 1.65, "shimmy right did not move & stop cleanly: x=%.3f" % climb.position.x)
	# Shimmy left back to x = -1.0.
	for _i in 180:
		climb.step(dt, 0.0, -1.0)
	check(climb.position.x < 0.2, "shimmy left failed: x=%.3f" % climb.position.x)
	# Pull up onto wall top.
	check(climb.pull_up(), "pull_up from hang failed")
	for _i in 90:
		climb.step(dt, 0.0, 0.0)
	check(not climb.active() and absf(climb.position.y - 2.03) < 0.08 and climb.position.z < -1.8,
		"pull_up did not land on top of garden wall: active=%s at=%s" % [climb.active(), climb.position])
	stage.free()


func test_ladders_any_rung_spacing_and_sizes() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var g := Ground.new()
	g.floors = [{"min_x": -20.0, "max_x": 20.0, "min_z": -20.0, "max_z": 20.0, "y": 0.0}]
	# Stone house wall behind ladder: front face at z = -2.0, top at y = 3.8.
	g.blocks["house"] = {"at": Vector3(0.0, 1.9, -4.0), "size": Vector3(8.0, 3.8, 4.0)}
	var dt := 1.0 / 60.0

	for scale_f: float in Fixture.SIZES:
		for spacing: float in [0.22, 0.29, 0.38]:
			var p := make_person(stage, scale_f, func(at: Vector3) -> float: return g.floor_height_at(at))
			var climb := Climb.new(p, g)
			climb.use_physics = false
			var lean_val := 0.10
			var ladder_base := Vector3(0.0, 0.0, -1.55)
			var lad := climb.add_climb({
				"kind": "ladder", "id": "house_lad_%.2f" % spacing,
				"at": ladder_base, "height": 3.8, "normal": Vector3.BACK,
				"width": 0.46, "rung_spacing": spacing, "lean": lean_val,
				"land": Vector3(0.0, 3.83, -2.75),
			})
			# Enter from bottom.
			var found := climb.find_hold(Vector3(0.0, 0.0, -0.7), Vector3.FORWARD)
			check(found.ok and found.hold.kind == "ladder" and not found.hold.from_top,
				"ladder bottom not found (scale=%.1f sp=%.2f): %s" % [scale_f, spacing, found])
			check(climb.start(found.hold, Vector3(0.0, 0.0, -0.7), 0.0), "start ladder bottom")
			for _i in 45: climb.step(dt, 0.0, 0.0)
			check(climb.state == Climb.CLIMB, "expected CLIMB on ladder, got %d" % climb.state)

			# Climb partway up, pause so all 4 limbs settle squarely on rungs, and measure real bones!
			for _i in 55: climb.step(dt, 1.0, 0.0)
			for _i in 35: climb.step(dt, 0.0, 0.0)
			var rig := p.skeleton
			var ankle_rest_y := rig.get_bone_global_rest(rig.find_bone("LeftFoot")).origin.y
			for side: String in ["left", "right"]:
				var palm := p.palm(side)
				# Independently find nearest actual rung height: k * spacing, and ladder rail z = base.z - lean * y.
				var k_h := clampi(roundi((palm.y - ladder_base.y) / spacing), 0, int(floor(3.8 / spacing)))
				var exp_y := ladder_base.y + float(k_h) * spacing
				var exp_z := ladder_base.z - lean_val * (exp_y - ladder_base.y)
				var err := Vector2(palm.y - exp_y, palm.z - exp_z).length()
				worst_rung_hand = maxf(worst_rung_hand, err)
				check(err < 0.018, "ladder palm missed rung (scale=%.1f sp=%.2f %s): err=%.1f mm palm=%s exp=(%.3f,%.3f)" % [
					scale_f, spacing, side, err * 1000.0, palm, exp_y, exp_z])
			for bname: String in ["LeftFoot", "RightFoot"]:
				var foot := bone_world(rig, bname)
				var sole_y := foot.y - ankle_rest_y
				var k_f := clampi(roundi((sole_y - ladder_base.y) / spacing), 0, int(floor(3.8 / spacing)))
				var exp_y := ladder_base.y + float(k_f) * spacing
				var exp_z := ladder_base.z - lean_val * (exp_y - ladder_base.y) + 0.03
				var err := Vector2(sole_y - exp_y, foot.z - exp_z).length()
				worst_rung_foot = maxf(worst_rung_foot, err)
				check(err < 0.022, "ladder foot missed rung (scale=%.1f sp=%.2f %s): err=%.1f mm sole_y=%.3f exp_y=%.3f" % [
					scale_f, spacing, bname, err * 1000.0, sole_y, exp_y])

			# Continue climbing to top -> automatic pull-up onto roof landing!
			for _i in 240:
				climb.step(dt, 1.0, 0.0)
				if not climb.active(): break
			check(not climb.active() and climb.position.distance_to(lad.land) < 0.15,
				"ladder top pull-up missed landing (scale=%.1f sp=%.2f): active=%s at=%s" % [scale_f, spacing, climb.active(), climb.position])

			# Enter from top and climb all the way down to the courtyard floor!
			var top_found := climb.find_hold(climb.position, Vector3.BACK)
			check(top_found.ok and top_found.hold.from_top, "ladder top entry not found: %s" % [top_found])
			check(climb.start(top_found.hold, climb.position, PI), "start ladder from top")
			for _i in 90: climb.step(dt, 0.0, 0.0)
			check(climb.state == Climb.CLIMB, "expected CLIMB after top entry, got %d" % climb.state)
			for _i in 240:
				climb.step(dt, -1.0, 0.0, 1.0)
				if not climb.active(): break
			check(not climb.active() and absf(climb.position.y) < 0.08,
				"ladder descent did not land on floor: active=%s at=%s" % [climb.active(), climb.position])
			p.free()
	stage.free()


func test_ladder_occupancy_and_pipe() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var g := Ground.new()
	g.floors = [{"min_x": -20.0, "max_x": 20.0, "min_z": -20.0, "max_z": 20.0, "y": 0.0}]
	var shared_reg := {}
	var p1 := make_person(stage, 1.0, func(_at: Vector3) -> float: return 0.0)
	var p2 := make_person(stage, 1.0, func(_at: Vector3) -> float: return 0.0)
	var c1 := Climb.new(p1, g)
	var c2 := Climb.new(p2, g)
	c1.use_physics = false
	c2.use_physics = false
	c1.registry = shared_reg
	c2.registry = shared_reg
	var lad := {"kind": "ladder", "id": "tower_ladder", "at": Vector3(0, 0, -2), "height": 4.0, "normal": Vector3.BACK}
	var pipe := {"kind": "pipe", "id": "drainpipe", "at": Vector3(4, 0, -2), "height": 3.5, "normal": Vector3.BACK, "radius": 0.05}
	c1.add_climb(lad)
	c2.add_climb(lad)
	c1.add_climb(pipe)

	var f1 := c1.find_hold(Vector3(0, 0, -1.2), Vector3.FORWARD)
	check(f1.ok and c1.start(f1.hold, Vector3(0, 0, -1.2), 0.0), "first climber starts ladder")
	var f2 := c2.find_hold(Vector3(0, 0, -1.2), Vector3.FORWARD)
	check(not f2.ok and f2.reason == "occupied", "second climber should be refused occupied: %s" % [f2])
	c1.drop()
	for _i in 30: c1.step(1.0 / 60.0)
	c1.set_cooldown("tower_ladder", 3.0)
	var f2_cd := c2.find_hold(Vector3(0, 0, -1.2), Vector3.FORWARD)
	check(not f2_cd.ok and f2_cd.reason == "cooldown", "ladder cooldown should refuse: %s" % [f2_cd])

	# Pipe climb up & palm distance check.
	var fp := c1.find_hold(Vector3(4, 0, -1.2), Vector3.FORWARD)
	check(fp.ok and fp.hold.kind == "pipe", "pipe not found: %s" % [fp])
	check(c1.start(fp.hold, Vector3(4, 0, -1.2), 0.0), "start pipe")
	for _i in 90: c1.step(1.0 / 60.0, 1.0, 0.0)
	var pipe_xz := Vector2(4.0, -2.0)
	var pl := p1.palm("left")
	var pr := p1.palm("right")
	var dl := Vector2(pl.x, pl.z).distance_to(pipe_xz)
	var dr := Vector2(pr.x, pr.z).distance_to(pipe_xz)
	check(dl < 0.085 and dr < 0.085, "pipe palms missed pipe axis: L=%.3f R=%.3f" % [dl, dr])
	p1.free()
	check(c2.start(fp.hold, Vector3(4, 0, -1.2), 0.0) and not c1.active(),
		"A climber removed from the world leaves the pipe free for the next person")
	stage.free()


func test_climb_down_and_mid_cancel() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var g := Ground.new()
	g.floors = [{"min_x": -20.0, "max_x": 20.0, "min_z": -20.0, "max_z": 20.0, "y": 0.0}]
	g.blocks["wall"] = {"at": Vector3(0.0, 1.1, -2.0), "size": Vector3(6.0, 2.2, 2.0)}
	var p := make_person(stage, 1.0, func(at: Vector3) -> float: return g.floor_height_at(at))
	var climb := Climb.new(p, g)
	climb.use_physics = false
	var dt := 1.0 / 60.0

	# Stand on top of wall (y=2.2, z=-1.35) looking out (+Z) and climb down over edge (z=-1.0).
	var top_pos := Vector3(0.0, 2.2, -1.35)
	var dn := climb.find_climb_down(top_pos, Vector3.BACK)
	check(dn.ok and dn.hold.from_top, "climb_down edge not found: %s" % [dn])
	check(climb.start(dn.hold, top_pos, PI), "start climb_down")
	# Cancel halfway through CLIMB_DOWN -> must reverse smoothly back onto top without a jump!
	var prev_hip := Vector3.INF
	var worst_jump := 0.0
	for i in 80:
		if i == 14: climb.cancel()
		climb.step(dt)
		var hip := bone_world(p.skeleton, "Hips")
		if prev_hip.is_finite(): worst_jump = maxf(worst_jump, hip.distance_to(prev_hip))
		prev_hip = hip
		if not climb.active(): break
	check(not climb.active() and absf(climb.position.y - 2.2) < 0.08,
		"cancelled climb_down did not return cleanly to top: at=%s" % climb.position)
	check(worst_jump < 0.14, "cancelled climb_down jumped %.3f m in one frame" % worst_jump)
	check(not p.seat.is_valid(), "person.seat leaked after climb_down cancel")

	# Full climb_down -> HANG -> start PULL_UP -> cancel halfway -> reverses back to HANG -> drop to floor!
	dn = climb.find_climb_down(top_pos, Vector3.BACK)
	check(climb.start(dn.hold, top_pos, PI), "restart climb_down")
	for _i in 80: climb.step(dt)
	check(climb.state == Climb.HANG, "climb_down did not reach HANG: state=%d" % climb.state)
	check(climb.pull_up(), "pull_up from climb_down hang")
	prev_hip = bone_world(p.skeleton, "Hips")
	worst_jump = 0.0
	for i in 60:
		if i == 18: climb.cancel()
		climb.step(dt)
		var hip := bone_world(p.skeleton, "Hips")
		worst_jump = maxf(worst_jump, hip.distance_to(prev_hip))
		prev_hip = hip
		if climb.state == Climb.HANG: break
	check(climb.state == Climb.HANG, "cancelled pull_up did not reverse to HANG: state=%d" % climb.state)
	check(worst_jump < 0.14, "cancelled pull_up jumped %.3f m in one frame" % worst_jump)

	# Drop from HANG -> lands cleanly on floor outside wall, never stuck in air or inside wall!
	check(climb.drop(), "drop from hang failed")
	for _i in 90:
		climb.step(dt)
		check(Ground.inside(g.blocks["wall"], climb.position, 0.15) <= 0.005,
			"dropped inside wall at %s" % climb.position)
		if not climb.active(): break
	check(not climb.active() and absf(climb.position.y) < 0.04, "drop did not reach floor: active=%s at=%s" % [climb.active(), climb.position])
	check(not p.seat.is_valid(), "person.seat leaked after drop")
	stage.free()


func test_full_speed_and_rates(hz: int) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var g := Ground.new()
	g.floors = [{"min_x": -20.0, "max_x": 20.0, "min_z": -20.0, "max_z": 20.0, "y": 0.0}]
	g.blocks["wall"] = {"at": Vector3(0.0, 1.0, -2.0), "size": Vector3(6.0, 2.0, 1.2)}
	var p := make_person(stage, 1.0, func(at: Vector3) -> float: return g.floor_height_at(at))
	var climb := Climb.new(p, g)
	climb.use_physics = false
	var dt := 1.0 / float(hz)
	var run_vel := Vector3(0.0, 0.0, -6.0) # full 6 m/s sprint!
	var start_at := Vector3(0.0, 0.0, -0.35)
	p.global_position = start_at
	p.step(dt)
	var found := climb.find_hold(start_at, Vector3.FORWARD, {"auto_pull_up": true})
	check(found.ok, "full-speed %d Hz hold not found" % hz)
	check(climb.start(found.hold, start_at, 0.0, run_vel), "full-speed %d Hz start" % hz)
	var prev_pos := start_at
	var max_step := 0.0
	var first_step := 0.0
	var elapsed := 0.0
	var steps := int(ceil(2.5 * float(hz)))
	for i in steps:
		climb.step(dt)
		elapsed += dt
		var d := climb.position.distance_to(prev_pos)
		if i == 0: first_step = d
		max_step = maxf(max_step, d)
		prev_pos = climb.position
		if not climb.active(): break
	check(not climb.active() and absf(climb.position.y - 2.03) < 0.08,
		"full-speed %d Hz did not land on wall: active=%s at=%s" % [hz, climb.active(), climb.position])
	# No teleport snap on first frame even at 20 Hz from 6 m/s.
	var step_cap := maxf(0.10, 7.5 * dt)
	check(first_step < step_cap and max_step < step_cap,
		"full-speed %d Hz jumped %.3f m (first %.3f m, cap %.3f m)" % [hz, max_step, first_step, step_cap])
	check(elapsed > 0.7 and elapsed < 1.9, "full-speed %d Hz timing drifted: %.3f s" % [hz, elapsed])

	# Mid-approach cancel at full speed must stop smoothly without jumping to the wall or leaking seat.
	p.global_position = start_at
	var f2 := climb.find_hold(start_at, Vector3.FORWARD)
	check(f2.ok and climb.start(f2.hold, start_at, 0.0, run_vel), "full-speed %d Hz cancel start" % hz)
	var cancel_frames := maxi(1, int(round(0.08 * float(hz))))
	for _i in cancel_frames: climb.step(dt)
	var before_cancel := climb.position
	check(climb.cancel(), "full-speed %d Hz mid-approach cancel" % hz)
	var worst_c := 0.0
	var prev_c := before_cancel
	for _i in int(ceil(0.8 * float(hz))):
		climb.step(dt)
		worst_c = maxf(worst_c, climb.position.distance_to(prev_c))
		prev_c = climb.position
		if not climb.active(): break
	check(not climb.active() and not p.seat.is_valid(), "full-speed %d Hz cancel did not settle" % hz)
	check(worst_c < step_cap, "full-speed %d Hz cancel jumped %.3f m" % [hz, worst_c])
	check(Ground.inside(g.blocks["wall"], climb.position, 0.15) <= 0.005, "full-speed %d Hz cancel entered wall" % hz)
	stage.free()


# ----------------------------------------- Context B: Physics-only cliff at -400 m & +2000 m

func test_physics_cliff_and_elevations(base_y: float) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	# Floor & cliff exist ONLY in Godot 3D physics (ground == null!).
	make_phys_box(stage, Vector3(0.0, base_y - 0.5, 0.0), Vector3(30.0, 1.0, 30.0))
	make_phys_box(stage, Vector3(0.0, base_y + 1.05, -2.5), Vector3(8.0, 2.1, 2.0))
	# Player's own CharacterBody3D stands right at the start spot on layer 1 to test exclusion!
	var player_body := CharacterBody3D.new()
	player_body.collision_layer = 1
	var pcs := CollisionShape3D.new()
	var pcap := CapsuleShape3D.new()
	pcap.radius = 0.3
	pcap.height = 1.78
	pcs.shape = pcap
	pcs.position.y = 0.89
	player_body.add_child(pcs)
	stage.add_child(player_body)
	player_body.global_position = Vector3(0.0, base_y, -0.85)
	for _i in 3: await physics_frame

	var p := make_person(stage, 1.0, func(_at: Vector3) -> float: return base_y)
	p.global_position = Vector3(0.0, base_y, -0.85)
	var climb := Climb.new(p, null) # NO ground.blocks at all!
	climb.use_physics = true
	climb.add_collision_exception_with(player_body)

	var found := climb.find_hold(Vector3(0.0, base_y, -0.85), Vector3.FORWARD)
	check(found.ok and found.hold.kind == "ledge", "physics cliff at y=%.0f not found: %s" % [base_y, found])
	check(climb.start(found.hold, Vector3(0.0, base_y, -0.85), 0.0), "start physics cliff at y=%.0f" % base_y)
	var dt := 1.0 / 60.0
	for _i in 50: climb.step(dt)
	check(climb.state == Climb.HANG, "physics cliff y=%.0f not HANG" % base_y)
	# Palms on physics ledge edge (y = base_y + 2.1, z = -1.5).
	var lp := p.palm("left")
	var rp := p.palm("right")
	var err := maxf(Vector2(lp.y - (base_y + 2.1), lp.z - (-1.5)).length(), Vector2(rp.y - (base_y + 2.1), rp.z - (-1.5)).length())
	worst_ledge_hand = maxf(worst_ledge_hand, err)
	check(err < 0.015, "physics cliff y=%.0f palms missed edge by %.1f mm" % [base_y, err * 1000.0])

	check(climb.pull_up(), "pull_up on physics cliff y=%.0f" % base_y)
	for _i in 90: climb.step(dt)
	check(not climb.active() and absf(climb.position.y - (base_y + 2.13)) < 0.08,
		"physics cliff y=%.0f pull_up missed top: at=%s" % [base_y, climb.position])

	# Drop test back to base_y (verifies no absolute height like Veil's -8 m resets it!).
	var dn := climb.find_climb_down(climb.position, Vector3.BACK)
	check(dn.ok and climb.start(dn.hold, climb.position, PI), "climb_down physics cliff y=%.0f" % base_y)
	for _i in 70: climb.step(dt)
	check(climb.drop(), "drop physics cliff y=%.0f" % base_y)
	for _i in 120:
		climb.step(dt)
		if not climb.active(): break
	check(not climb.active() and absf(climb.position.y - base_y) < 0.08,
		"physics cliff y=%.0f drop missed ground: at=%s" % [base_y, climb.position])
	stage.free()
	await process_frame


func test_rope_throw_sag_swing_and_between_ends() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var base_y := 2000.0
	make_phys_box(stage, Vector3(0.0, base_y - 0.5, 0.0), Vector3(40.0, 1.0, 40.0))
	# High cliff wall: height 6.0 m (top y = 2006.0), front face at z = -2.0.
	make_phys_box(stage, Vector3(0.0, base_y + 3.0, -4.0), Vector3(8.0, 6.0, 4.0))
	# Obstructed wall at x = 12: protruding stone eave mid-way up at y = 2003.2 blocking the rope span!
	make_phys_box(stage, Vector3(12.0, base_y + 3.0, -4.0), Vector3(6.0, 6.0, 4.0))
	make_phys_box(stage, Vector3(12.0, base_y + 3.2, -1.6), Vector3(6.0, 0.4, 1.2))
	# Low ceiling room at x = -12: ceiling at y = 2002.6 directly over the climber.
	make_phys_box(stage, Vector3(-12.0, base_y + 3.0, -4.0), Vector3(6.0, 6.0, 4.0))
	make_phys_box(stage, Vector3(-12.0, base_y + 2.6, 0.0), Vector3(6.0, 0.4, 5.0))
	for _i in 3: await physics_frame

	var sp := root.world_3d.direct_space_state
	# 1. Refusal under low ceiling (no room to whirl grappling hook).
	var low_res := Rope.find_anchor(Vector3(-12.0, base_y, -0.8), Vector3.FORWARD, null, sp)
	check(not low_res.ok and low_res.reason == "no_ceiling_room", "rope low ceiling refusal: %s" % [low_res])

	# 2. Between-ends obstacle check: protruding eave at x=12 must reject straight vertical line!
	var obs_rope := Rope.new()
	stage.add_child(obs_rope)
	obs_rope.attach(Vector3(12.0, base_y + 6.0, -1.85), Vector3(12.0, base_y + 0.1, -1.85), 6.0, Vector3.BACK)
	check(not obs_rope.verify_clear({}, sp, 1), "rope verify_clear missed eave cutting through mid-span!")
	obs_rope.free()

	# 3. Clean cliff anchor at x=0 -> whirl -> fly -> bite -> climb rope with hands ON rope!
	var found := Rope.find_anchor(Vector3(0.0, base_y, -0.8), Vector3.FORWARD, null, sp)
	check(found.ok and found.anchor.up, "cliff rope anchor not found: %s" % [found])
	var rope := Rope.new()
	stage.add_child(rope)
	var bitten_count := [0]
	rope.bitten.connect(func(_top: Vector3) -> void: bitten_count[0] += 1)
	check(rope.throw(found.anchor, Vector3(0.0, base_y + 1.3, -0.8)), "rope throw failed")
	check(rope.state == Rope.WHIRLING, "rope should start WHIRLING")
	var dt := 1.0 / 60.0
	for _i in 100: rope.step(dt)
	check(rope.anchored() and bitten_count[0] == 1, "rope did not anchor cleanly: state=%d bites=%d" % [rope.state, bitten_count[0]])
	check(rope.verify_clear({}, sp, 1), "clean cliff rope failed verify_clear")

	# Climb the anchored rope and verify palms sit directly on the live rope curve!
	var p := make_person(stage, 1.0, func(_at: Vector3) -> float: return base_y)
	p.global_position = Vector3(0.0, base_y, -1.1)
	var climb := Climb.new(p, null)
	climb.add_climb({"kind": "rope", "id": "cliff_rope", "rope": rope})
	var rf := climb.find_hold(p.global_position, Vector3.FORWARD, {"kind": "rope"})
	check(rf.ok and rf.hold.kind == "rope", "climb did not find anchored rope: %s" % [rf])
	check(climb.start(rf.hold, p.global_position, 0.0), "start climbing rope")
	for _i in 140: climb.step(dt, 1.0, 0.0)
	check(climb.state == Climb.CLIMB, "expected CLIMB on rope, got %d" % climb.state)
	for side: String in ["left", "right"]:
		var palm := p.palm(side)
		var on_rope := rope.point_at_height(palm.y)
		var err := palm.distance_to(on_rope)
		worst_rope_hand = maxf(worst_rope_hand, err)
		check(err < 0.015, "rope palm %s missed live rope by %.1f mm (palm=%s rope=%s)" % [side, err * 1000.0, palm, on_rope])

	# Finish climbing to cliff top (+2006.0 m) and then find downward rappel anchor!
	for _i in 360:
		climb.step(dt, 1.0, 0.0)
		if not climb.active(): break
	check(not climb.active() and absf(climb.position.y - (base_y + 6.0)) < 0.25,
		"rope climb did not reach cliff top: active=%s at=%s" % [climb.active(), climb.position])

	var dn_anchor := Rope.find_anchor(Vector3(0.0, base_y + 6.0, -2.5), Vector3.BACK, null, sp)
	check(dn_anchor.ok and not dn_anchor.anchor.up, "downward rope anchor not found at +2006 m: %s" % [dn_anchor])

	# 4. Physical catenary sag from length (sloped span with excess length).
	var sag_rope := Rope.new()
	stage.add_child(sag_rope)
	var a := Vector3(-6.0, base_y + 5.0, 4.0)
	var b := Vector3(2.0, base_y + 3.0, 4.0)
	var chord := a.distance_to(b)
	var len_m := chord * 1.08
	sag_rope.attach(a, b, len_m, Vector3.BACK)
	var exp_sag := sqrt(0.375 * (len_m * len_m - chord * chord))
	var got_sag := sag_rope.sag_depth()
	check(absf(got_sag - exp_sag) < 0.08, "catenary sag mismatch: got %.3f m expected %.3f m" % [got_sag, exp_sag])
	# Tight rope (length == chord) has ~0 sag.
	sag_rope.attach(a, b, chord, Vector3.BACK)
	check(sag_rope.sag_depth() < 0.01, "taut rope still sagged %.3f m" % sag_rope.sag_depth())

	# 5. Free-hanging rope pendulum swing with climber hands tracking the swinging rope!
	var swing_rope := Rope.new()
	stage.add_child(swing_rope)
	swing_rope.attach(Vector3(-4.0, base_y + 7.0, 6.0), Vector3(-4.0, base_y + 1.5, 6.0), 5.5, Vector3.BACK, Vector3.INF, true)
	var p_sw := make_person(stage, 1.0, func(_at: Vector3) -> float: return base_y)
	p_sw.global_position = Vector3(-4.0, base_y + 2.0, 6.3)
	var c_sw := Climb.new(p_sw, null)
	c_sw.use_physics = false
	c_sw.add_climb({"kind": "rope", "id": "swing", "rope": swing_rope})
	var sf := c_sw.find_hold(p_sw.global_position, Vector3.FORWARD, {"kind": "rope"})
	check(sf.ok and c_sw.start(sf.hold, p_sw.global_position, 0.0), "start swinging rope")
	var max_ang := 0.0
	for _i in 120:
		c_sw.step(dt, 0.0, 1.0)
		max_ang = maxf(max_ang, absf(swing_rope.swing_angle))
	check(max_ang > 0.15, "free-hanging rope did not swing under pump: max_ang=%.3f" % max_ang)
	var sp_l := p_sw.palm("left")
	var sp_r := p_sw.palm("right")
	# Check hands stay near the swung rope line!
	var min_d_l := 99.0
	var min_d_r := 99.0
	var rpts := swing_rope.points()
	for i in rpts.size() - 1:
		min_d_l = minf(min_d_l, _pt_seg_dist(sp_l, rpts[i], rpts[i + 1]))
		min_d_r = minf(min_d_r, _pt_seg_dist(sp_r, rpts[i], rpts[i + 1]))
	worst_rope_hand = maxf(worst_rope_hand, maxf(min_d_l, min_d_r))
	check(min_d_l < 0.02 and min_d_r < 0.02, "swinging rope palms detached: L=%.1f mm R=%.1f mm" % [min_d_l * 1000.0, min_d_r * 1000.0])
	c_sw.floor_at = func(_at: Vector3) -> float: return base_y
	swing_rope.detach()
	for _i in 90: c_sw.step(dt)
	check(not c_sw.active() and not p_sw.seat.is_valid() and is_equal_approx(c_sw.position.y, base_y),
		"Detaching the rope releases the climber to the ground")
	swing_rope.free()
	var another := Climb.new()
	check(not another.start(sf.hold, p_sw.global_position, 0.0), "A previously found rope cannot be grabbed after removal")

	stage.free()
	await process_frame


static func _pt_seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-10: return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


# ----------------------------------------- 4,000-wall ground.blocks cost check

func test_many_walls_cost() -> void:
	var took := []
	for many: int in [0, 4000]:
		var stage := Node3D.new()
		root.add_child(stage)
		var g := Ground.new()
		g.floors = [{"min_x": -900.0, "max_x": 900.0, "min_z": -900.0, "max_z": 900.0, "y": 0.0}]
		g.blocks["target_wall"] = {"at": Vector3(0.0, 1.0, -2.0), "size": Vector3(16.0, 2.0, 1.0)}
		for i in many:
			g.blocks["w%d" % i] = {"at": Vector3(45.0 + (i % 80) * 9.0, 1.0, (int(i / 80) - 25) * 9.0), "size": Vector3(4.0, 3.0, 4.0)}
		var p := make_person(stage, 1.0, func(_at: Vector3) -> float: return 0.0)
		var climb := Climb.new(p, g)
		climb.use_physics = false
		climb.auto_step_person = false # isolate Climb cost without skeleton skinning noise
		var found := climb.find_hold(Vector3(0.0, 0.0, -0.9), Vector3.FORWARD)
		check(found.ok, "many walls (%d): failed to find target_wall" % many)
		climb.start(found.hold, Vector3(0.0, 0.0, -0.9), 0.0)
		for _i in 45: climb.step(1.0 / 60.0) # warm up cache & enter HANG
		var t0 := Time.get_ticks_usec()
		for i in 180:
			climb.step(1.0 / 60.0, 0.0, 1.0 if i < 90 else -1.0)
		took.append(float(Time.get_ticks_usec() - t0) / 180.0)
		# Dynamically added wall right beside climber must stop shimmying (cache count invalidation).
		var cx := climb.position.x
		g.blocks["late_pillar"] = {"at": Vector3(cx + 0.9, 1.0, -1.0), "size": Vector3(0.5, 3.0, 1.5)}
		for _i in 120:
			climb.step(1.0 / 60.0, 0.0, 1.0)
		check(climb.position.x < cx + 0.72, "many walls (%d): shimmied through late_pillar (x=%.2f from %.2f)" % [many, climb.position.x, cx])
		stage.free()
	print("  climb shimmy step: %.1f us (1 wall), %.1f us (4001 walls)" % took)
	check(took[1] < took[0] * 4.0 + 120.0, "many walls too slow: %.1f us vs %.1f us" % [took[1], took[0]])


# ----------------------------------------- walls lower than somebody who hangs

func test_low_walls() -> void:
	for size: float in Fixture.SIZES:
		for wall: float in [0.5, 0.8, 1.1, 1.4, 1.7, 2.0]:
			for from_top: bool in [false, true]:
				var stage := Node3D.new()
				root.add_child(stage)
				var g := Ground.new()
				g.floors = [{"min_x": -20.0, "max_x": 20.0, "min_z": -20.0, "max_z": 20.0, "y": 50.0}]
				g.blocks = {"wall": {"at": Vector3(0, 50.0 + wall * 0.5, -3.0), "size": Vector3(8.0, wall, 3.0)}}
				var top := 50.0 + wall
				var p := make_person(stage, size, func(at: Vector3) -> float: return top if at.z < -1.5 and at.y > top - 0.3 else 50.0)
				var c := Climb.new(p, g)
				c.use_physics = false
				var who := "%.1f m wall, size %.1f, %s" % [wall, size, "down" if from_top else "up"]
				var at := Vector3(0, top, -1.9) if from_top else Vector3(0, 50.0, -0.9)
				var found := c.find_climb_down(at, Vector3.BACK) if from_top else c.find_hold(at, Vector3.FORWARD)
				if from_top and wall < 0.9:
					check(not found.ok, who + ": nobody climbs down a step")
					stage.free()
					continue
				check(found.ok and c.start(found.hold, at, PI if from_top else 0.0), who + ": " + str(found.reason))
				var feet := INF
				var body := INF
				var hips := INF
				var through := 0.0
				var what := ""
				var misses := 0.0
				for i in 260:
					c.step(1.0 / 60.0, 1.0 if i > 150 else 0.0)
					if not c.active(): break
					body = minf(body, c.position.y - 50.0)
					for id in ["LeftFoot", "RightFoot", "LeftToes", "RightToes"]:
						if p.skeleton.find_bone(id) < 0: continue
						feet = minf(feet, bone_world(p.skeleton, id).y - 50.0)
					for id in ["Hips", "LeftLowerLeg", "RightLowerLeg", "Chest", "Head"]:
						var b := bone_world(p.skeleton, id)
						hips = minf(hips, b.y - 50.0)
						if b.y < top - 0.02 and -1.5 - b.z > through:
							through = -1.5 - b.z
							what = "%s %.2f m under the edge, state %d at %.2f" % [id, top - b.y, c.state, c._phase]
					if c.state == Climb.HANG:
						for side in ["left", "right"]:
							misses = maxf(misses, Vector2(p.palm(side).y - top, p.palm(side).z + 1.5).length())
				check(body > -0.02, who + ": the body sinks %.2f m into the floor" % -body)
				check(feet > -0.02, who + ": a foot goes %.2f m into the floor" % -feet)
				check(hips > 0.12, who + ": hips or knees at %.2f m" % hips)
				check(through < 0.06, who + ": %.2f m into the wall, %s" % [through, what])
				check(misses < 0.06, who + ": a palm %.3f m from the edge" % misses)
				check(not c.active() and absf(c.position.y - top) < 0.08, who + ": ended at %.2f m" % (c.position.y - 50.0))
				stage.free()


# ----------------------------------------- whose clock, and walls that are others by now

func test_one_clock_and_moved_walls() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var flat := func(_at: Vector3) -> float: return 0.0
	var g := Ground.new()
	g.floors = [{"min_x": -20.0, "max_x": 20.0, "min_z": -20.0, "max_z": 20.0, "y": 0.0}]
	var ladder := {"kind": "ladder", "id": "one", "at": Vector3(0, 0, -2), "height": 4.0, "normal": Vector3.BACK}
	var both := {}
	var old_hand := Climb.new(make_person(stage, 1.0, flat), g)
	var new_hand := Climb.new(make_person(stage, 1.0, flat), g)
	var at := Vector3(0, 0, -1.2)
	for c in [old_hand, new_hand]:
		c.use_physics = false
		c.registry = both
		c.add_climb(ladder)
	for _i in 1200: old_hand.step(1.0 / 60.0) # has been about for 20 s when the other one comes
	old_hand.set_cooldown("one", 0.05)
	check(new_hand.find_hold(at, Vector3.FORWARD).reason == "cooldown", "nobody waits for a ladder")
	OS.delay_msec(80)
	check(new_hand.find_hold(at, Vector3.FORWARD).ok, "a newcomer waits by somebody else's clock")
	# A game that stops or hurries its time says what time it is.
	var hour := [5.0]
	for c in [old_hand, new_hand]:
		if "now" in c: c.now = func() -> float: return hour[0]
	old_hand.set_cooldown("one", 3.0)
	hour[0] = 7.9
	check(not new_hand.find_hold(at, Vector3.FORWARD).ok, "the ladder is free too early")
	hour[0] = 8.1
	check(new_hand.find_hold(at, Vector3.FORWARD).ok, "the ladder is not free in time")

	# Another district: as many walls, in another place. Nobody has climbed meanwhile.
	var c := Climb.new(make_person(stage, 1.0, flat), g)
	c.use_physics = false
	g.blocks = {"a": {"at": Vector3(8, 1.0, -2.0), "size": Vector3(2, 2, 1)}}
	check(c.find_hold(Vector3(8, 0, -0.9), Vector3.FORWARD).ok, "no wall at first")
	g.blocks = {"b": {"at": Vector3(-8, 1.0, -2.0), "size": Vector3(2, 2, 1)}}
	check(not c.find_hold(Vector3(8, 0, -0.9), Vector3.FORWARD).ok, "climbs a wall that is gone")
	# The same wall moved, by a game that never steps somebody idle.
	check(c.find_hold(Vector3(-8, 0, -0.9), Vector3.FORWARD).ok, "no wall in the other place")
	g.blocks.b.at = Vector3(30, 1.0, -2.0)
	g.blocks["c"] = g.blocks.b
	g.blocks.erase("b")
	OS.delay_msec(300)
	check(c.find_hold(Vector3(30, 0, -0.9), Vector3.FORWARD).ok, "a wall that moved here is not seen")
	stage.free()
