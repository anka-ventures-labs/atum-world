extends SceneTree
## Headless verification of addons/anka_world/horses/:
## - Two unlike contexts (narrow stony pass with steps, walls, fence & cliff drop;
##   open sloping beach at a gallop with deep water) at 20, 60 and 144 Hz.
## - Bone-level measurements: planted hoof slide, rider hips/hands/feet within 1 cm
##   of saddle/reins/stirrups, live reins from palms to bit, zero wall/cliff breaches.
## - Two-sided mount/dismount with w 0..1, mid-mount cancellation without a jump,
##   and guaranteed dismount when boxed in by walls.
## - Hoof sounds via audio/bank.gd callable, hitched cart, and 3-rider road troop.

const Horse := preload("res://addons/anka_world/horses/horse.gd")
const Stride := preload("res://addons/anka_world/horses/stride.gd")
const Mount := preload("res://addons/anka_world/horses/mount.gd")
const Rider := preload("res://addons/anka_world/horses/rider.gd")
const StandIn := preload("res://addons/anka_world/people/standin.gd")
const Reins := preload("res://addons/anka_world/horses/reins.gd")
const Cart := preload("res://addons/anka_world/horses/cart.gd")
const Troop := preload("res://addons/anka_world/horses/troop.gd")
const Ground := preload("res://addons/anka_world/walking/ground.gd")
const Bank := preload("res://addons/anka_world/audio/bank.gd")
const Fixture := preload("res://tests/person_fixture.gd")
const Person := Fixture.Controller

var failed := false
var checks := 0
var worst_rider := Vector3.ZERO
var worst_hoof_slide := 0.0
var worst_rein_err := 0.0
var worst_terret_gap := 0.0
var worst_rein_bend := 0.0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failed = true
	push_error("FAIL: " + what)


func bone_world(rig: Skeleton3D, id: String) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(id)).origin


## Independent bone contact check against horse.saddle(), horse.rein() and horse.stirrup()
## (never asks rider.pose() for its own targets).
func rider_bone_errors(m: Mount, p: Person) -> Vector3:
	var rig := p.skeleton
	var h_seat: Transform3D = m.body.saddle()
	var h_yaw := h_seat.basis.orthonormalized().get_euler(EULER_ORDER_YXZ).y
	var h_flat := Basis(Vector3.UP, h_yaw)
	var fast := smoothstep(7.5, 12.0, m.speed)
	var exp_hip := h_seat.origin + h_flat * Vector3(0.0, 0.055 * fast, 0.045 - 0.09 * fast)
	var exp_l: Vector3 = m.body.rein(-1) + h_flat * Vector3(-0.012, 0.03, Rider.FIST)
	var exp_r: Vector3 = m.body.rein(1) + h_flat * Vector3(0.012, 0.03, Rider.FIST)
	var exp_lf: Vector3 = m.body.stirrup(-1) + h_flat * Rider.ANKLE
	var exp_rf: Vector3 = m.body.stirrup(1) + h_flat * Rider.ANKLE
	return Vector3(
		bone_world(rig, "Hips").distance_to(exp_hip),
		maxf(bone_world(rig, "LeftHand").distance_to(exp_l), bone_world(rig, "RightHand").distance_to(exp_r)),
		maxf(bone_world(rig, "LeftFoot").distance_to(exp_lf), bone_world(rig, "RightFoot").distance_to(exp_rf))
	)


func snapshot(rig: Skeleton3D) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in rig.get_bone_count():
		out.append(rig.global_transform * rig.get_bone_global_pose(i).origin)
	return out


func hoof_bone_sole(horse: Node3D, foot: int) -> Vector3:
	var rig: Skeleton3D = horse.skeleton()
	var bname: String = Horse.FEET[foot] + "Hoof"
	var idx := rig.find_bone(bname)
	var rest_origin := rig.get_bone_global_rest(idx).origin
	var local_sole: Vector3 = horse._legs[foot].sole - rest_origin
	return rig.global_transform * (rig.get_bone_global_pose(idx) * local_sole)


func make_person(parent: Node, scale_f: float, floor_cb: Callable) -> Person:
	var book := Fixture.new(scale_f)
	var p := Person.new()
	parent.add_child(p)
	p.setup(book.figure({"like": "guest"}), book.body.clips, floor_cb)
	return p


func run() -> void:
	test_kinds_and_facing()
	test_gait_order()
	await test_physics_slope_and_wall()
	for hz: int in [20, 60, 144]:
		test_stony_pass(hz)
		test_beach_gallop(hz)
		test_mount_dismount_and_cancel(hz)
		test_off_at_a_gallop(hz)
	await test_boxed_by_physics()
	test_one_pair_of_reins()
	test_reins_round_the_neck()
	test_low_country()
	test_many_walls()
	test_boxed_dismount_and_free(false)
	test_boxed_dismount_and_free(true)
	test_audio_hoof_callback()
	test_cart()
	test_driving_harness()
	for hz: int in [20, 60, 144]:
		test_long_reins("pony", "cart", hz)
		test_long_reins("ox", "carriage", hz)
	test_long_reins_team()
	test_reins_camera_culling()
	test_reins_of_a_strange_animal()
	test_spawned_driver()
	test_road_troop()
	check(worst_rein_err < 0.002, "reins endpoint missed bit or palm by %.3f mm" % (worst_rein_err * 1000.0))
	if not failed:
		print("ANKA HORSES OK: %d checks, 20/60/144 Hz, worst rider hip/hand/foot %.2f/%.2f/%.2f mm, worst hoof slide %.2f mm, worst rein %.3f mm, terret foot %.2f mm, rein bend %.2f deg" % [
			checks, worst_rider.x * 1000.0, worst_rider.y * 1000.0, worst_rider.z * 1000.0,
			worst_hoof_slide * 1000.0, worst_rein_err * 1000.0, worst_terret_gap * 1000.0, worst_rein_bend])
	quit(int(failed))


func test_kinds_and_facing() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	for kind in Horse.KINDS:
		var h := Horse.create(kind, 7)
		h.set_process(false)
		stage.add_child(h)
		for _i in 20: h.step(1.0 / 60.0)
		check(h.size.nose < -0.75 and h.size.rump > 0.65, "%s does not face -Z: nose=%.2f rump=%.2f" % [kind, h.size.nose, h.size.rump])
		check(h.mouth().z < h.saddle().origin.z - 0.6, "%s mouth not ahead of saddle" % kind)
		for f in 4:
			var s := hoof_bone_sole(h, f)
			check(absf(s.y) < 0.015, "%s hoof %d bone sole at y=%.3f" % [kind, f, s.y])
		h.tack(false)
		check(not h.tacked(), "%s tack off failed" % kind)
		h.tack(true)
		h.wear("grey")
		check(h.coat == "grey", "%s coat change failed" % kind)
		h.look_at_point(Vector3(4.0, 1.2, -1.0))
		for _i in 60: h.step(1.0 / 60.0)
		check(h.mouth().x > 0.25, "%s did not look right" % kind)
		h.look_at_point(null)
		h.pose("graze")
		for _i in 120: h.step(1.0 / 60.0)
		check(h.mouth().y < 0.14, "%s graze mouth at %.2f" % [kind, h.mouth().y])
		h.pose("stand")
		for _i in 120: h.step(1.0 / 60.0)
		check(h.mouth().y > 0.5, "%s did not raise head from graze" % kind)
		h.act("fall")
		for _i in 150: h.step(1.0 / 60.0)
		check(h.fallen() and h.saddle().basis.y.y < 0.35, "%s fall failed" % kind)
		h.free()
	stage.free()


# Context 1: Narrow stony pass on walking/ground.gd with steps uphill, flanking walls,
# a 0.85 m jumpable wall, a 2.2 m unjumpable wall, and a 4 m cliff drop.
func test_stony_pass(hz: int) -> void:
	var dt := 1.0 / float(hz)
	var stage := Node3D.new()
	stage.transform = Transform3D(Basis(Vector3.UP, 0.35), Vector3(4.0, 0.5, -2.0))
	root.add_child(stage)

	var g := Ground.new()
	# Stepped narrow pass along -Z (from z = +4 to z = -42), 2.8 m wide between walls.
	# Each step rises 0.25 m (within RISES = 0.6 m). Past z = -42 is a 4 m cliff drop!
	g.floors = [
		{"min_x": -3.0, "max_x": 3.0, "min_z": -6.0, "max_z": 6.0, "y": 0.0},
		{"min_x": -3.0, "max_x": 3.0, "min_z": -12.0, "max_z": -6.0, "y": 0.25},
		{"min_x": -3.0, "max_x": 3.0, "min_z": -18.0, "max_z": -12.0, "y": 0.50},
		{"min_x": -3.0, "max_x": 3.0, "min_z": -42.0, "max_z": -18.0, "y": 0.75},
		{"min_x": -3.0, "max_x": 3.0, "min_z": -56.0, "max_z": -42.0, "y": -3.5}, # sheer 4.25 m cliff drop
	]
	g.blocks = {
		"left_wall": {"at": Vector3(-2.2, 1.5, -20.0), "size": Vector3(1.0, 4.0, 52.0)},  # inner face x = -1.7
		"right_wall": {"at": Vector3(2.2, 1.5, -20.0), "size": Vector3(1.0, 4.0, 52.0)},  # inner face x = +1.7
		"low_fence": {"at": Vector3(0.0, 0.75 + 0.425, -26.0), "size": Vector3(3.4, 0.85, 0.35)}, # jumpable 0.85 m wall
		"tall_wall": {"at": Vector3(0.0, 0.75 + 1.1, -38.0), "size": Vector3(3.4, 2.2, 0.4)},    # unjumpable 2.2 m wall
	}

	var m := Mount.new()
	m.use_physics = false
	stage.add_child(m)
	# Work in local-pass coordinates by putting mount directly on root so ground coords match world.
	stage.remove_child(m)
	root.add_child(m)
	m.setup("pony", 5, g)
	m.put(Vector3(0.0, 0.0, 2.0), 0.0)

	var p := make_person(root, 1.0, func(at: Vector3) -> float: return g.floor_height_at(at))
	var rider := Rider.new(m, p)
	var reins := Reins.new(m.body, p)
	root.add_child(reins)
	rider.mount(-1.0)
	for _i in roundi(1.6 * hz):
		m.step(dt)
		rider.step(dt)
		reins.update()
	check(rider.seated(), "stony %dHz: rider did not finish mounting" % hz)

	# 1) Ride uphill over the three 0.25 m steps while pushing angled toward right wall to verify wall sliding.
	var prev_planted := [false, false, false, false]
	var prev_sole := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var planted_frames := 0
	var max_slide := 0.0
	var max_err := Vector3.ZERO
	var wall_breach := false
	var climbed := false

	for tick in roundi(12.0 * hz):
		# Gently brush right wall early, then steer straight up the stepped pass toward the low fence.
		var steer := -0.22 if m.global_position.z > 0.0 else clampf(m.global_position.x * 0.45 - m.yaw * 1.5, -1.0, 1.0)
		m.drive(dt, 0.85, steer, 0.0, false)
		rider.step(dt)
		reins.update()
		# Check walls: pillars must stay inside x in [-1.7 + THICK - eps, +1.7 - THICK + eps].
		var fwd := m.forward()
		for sgn: float in [-1.0, 1.0]:
			var pil := m.global_position + fwd * (m.half_length() * sgn)
			if absf(pil.x) > 1.7 - Mount.THICK + 0.015:
				wall_breach = true
		if m.global_position.y > 0.65: climbed = true
		# Check rider bone contacts when on ground & seated.
		max_err = max_err.max(rider_bone_errors(m, p))
		for sgn: float in [-1.0, 1.0]:
			var ep := reins.endpoints(sgn)
			var sname := "left" if sgn < 0.0 else "right"
			worst_rein_err = maxf(worst_rein_err, maxf((ep[0] as Vector3).distance_to(m.body.bit(sgn)), (ep[1] as Vector3).distance_to(p.palm(sname))))
		# Measure bearing hoof bone slide once the whole horse is past the step edge (z < -19.5).
		if m.global_position.z < -19.5 and m.global_position.z > -23.5 and not m.flying:
			for f in 4:
				var is_down: bool = m.body.planted(f)
				var along: float = m.body._along(f) / maxf(m.body._share, 0.01)
				var sole_pos := hoof_bone_sole(m.body, f)
				if is_down and along > 0.08 and along < 0.65:
					if prev_planted[f]:
						var dxz := Vector2(sole_pos.x - prev_sole[f].x, sole_pos.z - prev_sole[f].z).length()
						max_slide = maxf(max_slide, dxz)
						planted_frames += 1
					prev_planted[f] = true
					prev_sole[f] = sole_pos
				else:
					prev_planted[f] = false
		if m.global_position.z < -22.5: break

	check(not wall_breach, "stony %dHz: pillar penetrated narrow pass wall" % hz)
	check(climbed, "stony %dHz: did not climb steps (y=%.2f, z=%.2f)" % [hz, m.global_position.y, m.global_position.z])
	check(planted_frames > 0, "stony %dHz: never observed bearing hooves" % hz)
	check(max_slide < 0.008, "stony %dHz: bearing hoof bone slid %.2f mm" % [hz, max_slide * 1000.0])
	check(max_err.x < 0.01 and max_err.y < 0.01 and max_err.z < 0.01, "stony %dHz: rider hip/hand/foot error %.2f/%.2f/%.2f mm" % [hz, max_err.x * 1000, max_err.y * 1000, max_err.z * 1000])
	worst_rider = worst_rider.max(max_err)
	worst_hoof_slide = maxf(worst_hoof_slide, max_slide)

	# 2) Jump over the 0.85 m low fence at z = -26.
	var jumped := false
	for tick in roundi(4.5 * hz):
		var steer := clampf(m.global_position.x * 0.5 - m.yaw * 1.5, -1.0, 1.0)
		m.drive(dt, 1.0, steer, 0.0, false)
		rider.step(dt)
		if m.global_position.z < -21.5 and m.global_position.z > -25.2 and not m.flying and not jumped:
			if m.jump(): jumped = true
		if m.global_position.z < -28.0 and not m.flying: break
	check(jumped and m.global_position.z < -27.0 and absf(m.global_position.y - 0.75) < 0.15, "stony %dHz: failed to jump 0.85 m fence (z=%.2f y=%.2f)" % [hz, m.global_position.z, m.global_position.y])

	# 3) Approach the 2.2 m tall wall at z = -38 and try to jump -> must refuse and not pass through.
	var refused_tall := false
	for tick in roundi(4.5 * hz):
		var steer := clampf(m.global_position.x * 0.5 - m.yaw * 1.5, -1.0, 1.0)
		m.drive(dt, 1.0, steer, 1.0, false)
		rider.step(dt)
		if m.refuses in ["too_high", "wall"]: refused_tall = true
		if m.global_position.z < -35.5 and tick % maxi(1, int(hz / 4)) == 0:
			if not m.jump() and m.refuses in ["too_high", "wall"]:
				refused_tall = true
	check(m.global_position.z > -37.8 + Mount.THICK, "stony %dHz: passed through 2.2 m wall (z=%.2f)" % [hz, m.global_position.z])
	check(refused_tall, "stony %dHz: did not refuse 2.2 m wall (refuses=%s)" % [hz, m.refuses])

	# 4) Remove tall wall and gallop straight at the 4.25 m cliff drop at z = -42 -> must stop before cliff!
	g.blocks.erase("tall_wall")
	m.put(Vector3(0.0, 0.75, -31.0), 0.0)
	var refused_edge := false
	for tick in roundi(4.0 * hz):
		m.drive(dt, 1.0, 0.0, 1.0, false)
		rider.step(dt)
		if m.refuses == "edge": refused_edge = true
		if m.global_position.z < -39.0 and tick % maxi(1, int(hz / 3)) == 0:
			# Even trying to jump off the cliff must refuse (no safe landing)!
			m.jump()
			if m.refuses == "no_landing": refused_edge = true
	check(m.global_position.z >= -42.0 and m.global_position.y > 0.4, "stony %dHz: went off cliff! pos=%s" % [hz, m.global_position])
	check(refused_edge, "stony %dHz: never reported edge/no_landing refusal" % hz)

	reins.free()
	p.free()
	m.free()
	stage.free()


# Context 2: Open sloping beach at a gallop, with surf / deep water boundary,
# tiring on/off, wide turns and bone-measured hoof slide and rider contacts.
func test_beach_gallop(hz: int) -> void:
	var dt := 1.0 / float(hz)
	# Beach slopes gently down toward +X (water at x > 18 where y < -0.55) and rises inland (-X).
	var beach_floor := func(at: Vector3) -> float:
		return 1.2 - at.x * 0.08 + 0.06 * sin(at.z * 0.08)
	var deep_water := func(at: Vector3) -> bool:
		return at.y < -0.55

	var m := Mount.new()
	m.use_physics = false
	m.floor_at = beach_floor
	m.water_at = deep_water
	m.tires = true
	m.stamina_seconds = 3.0 # short for test speed
	root.add_child(m)
	m.setup("courier", 7)
	m.put(Vector3(0.0, beach_floor.call(Vector3.ZERO), 0.0), 0.0)

	var p := make_person(root, 1.1, beach_floor)
	var rider := Rider.new(m, p)
	var reins := Reins.new(m.body, p)
	root.add_child(reins)
	rider.mount(1.0)
	for _i in roundi(1.6 * hz):
		m.step(dt)
		rider.step(dt)
	check(rider.seated(), "beach %dHz: tall rider did not seat" % hz)

	var peak_speed := 0.0
	var saw_gallop := false
	var saw_blown := false
	var max_err := Vector3.ZERO
	var max_slide := 0.0
	var planted_frames := 0
	var prev_planted := [false, false, false, false]
	var prev_sole := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]

	# Gallop along the open beach with gentle sweeping turns for 7.5 seconds so stamina blows and caps to canter.
	for tick in roundi(7.5 * hz):
		var t := tick * dt
		var turn := 0.35 * sin(t * 0.8)
		m.drive(dt, 1.0, turn, 1.0, false)
		rider.step(dt)
		reins.update()
		peak_speed = maxf(peak_speed, m.speed)
		if m.body.gait == "gallop": saw_gallop = true
		if m.blown: saw_blown = true
		max_err = max_err.max(rider_bone_errors(m, p))
		for sgn: float in [-1.0, 1.0]:
			var ep := reins.endpoints(sgn)
			var sname := "left" if sgn < 0.0 else "right"
			worst_rein_err = maxf(worst_rein_err, maxf((ep[0] as Vector3).distance_to(m.body.bit(sgn)), (ep[1] as Vector3).distance_to(p.palm(sname))))
		# Check planted hoof bone slide during steady gallop (t in 2.0..4.5s, gentle turn).
		if t > 2.0 and t < 4.5 and absf(turn) < 0.25:
			for f in 4:
				var is_down: bool = m.body.planted(f)
				var along: float = m.body._along(f) / maxf(m.body._share, 0.01)
				var sole_pos := hoof_bone_sole(m.body, f)
				if is_down and along > 0.08 and along < 0.65:
					if prev_planted[f]:
						var dxz := Vector2(sole_pos.x - prev_sole[f].x, sole_pos.z - prev_sole[f].z).length()
						max_slide = maxf(max_slide, dxz)
						planted_frames += 1
					prev_planted[f] = true
					prev_sole[f] = sole_pos
				else:
					prev_planted[f] = false

	check(peak_speed > 11.5 and saw_gallop, "beach %dHz: did not reach gallop (peak=%.2f)" % [hz, peak_speed])
	check(saw_blown and m.speed <= Mount.CANTER + 0.5, "beach %dHz: stamina did not blow/cap (blown=%s speed=%.2f)" % [hz, saw_blown, m.speed])
	check(planted_frames > 0, "beach %dHz: no planted hoof frames measured" % hz)
	check(max_slide < 0.010, "beach %dHz: bearing hoof slid %.2f mm at gallop" % [hz, max_slide * 1000.0])
	check(max_err.x < 0.01 and max_err.y < 0.01 and max_err.z < 0.01, "beach %dHz: rider hip/hand/foot error %.2f/%.2f/%.2f mm" % [hz, max_err.x * 1000, max_err.y * 1000, max_err.z * 1000])
	worst_rider = worst_rider.max(max_err)
	worst_hoof_slide = maxf(worst_hoof_slide, max_slide)

	# With tires = false, galloping never drains wind.
	m.tires = false
	for _i in roundi(3.5 * hz):
		m.drive(dt, 1.0, 0.0, 1.0, false)
		rider.step(dt)
	check(m.wind == 1.0 and not m.blown and m.speed > 11.5, "beach %dHz: tires=false still tired" % hz)

	# Turn straight into the sea (+X) -> must stop before deep water (y < -0.55).
	m.put(Vector3(12.0, beach_floor.call(Vector3(12.0, 0.0, 0.0)), 0.0), -PI * 0.5)
	for _i in roundi(4.0 * hz):
		m.drive(dt, 1.0, 0.0, 1.0, false)
		rider.step(dt)
	check(m.global_position.y >= -0.55, "beach %dHz: rode into deep water y=%.2f x=%.2f" % [hz, m.global_position.y, m.global_position.x])

	reins.free()
	p.free()
	m.free()


# Mount & dismount from both sides, checking w 0..1 and mid-mount cancellation without jumps.
func test_mount_dismount_and_cancel(hz: int) -> void:
	var dt := 1.0 / float(hz)
	var flat_floor := func(_at: Vector3) -> float: return 0.0
	var m := Mount.new()
	m.use_physics = false
	m.floor_at = flat_floor
	root.add_child(m)
	m.setup("pony", 3)
	m.put(Vector3(3.0, 0.0, -5.0), 0.7)

	var p := make_person(root, 1.0, flat_floor)
	var rider := Rider.new(m, p)

	for sgn: float in [-1.0, 1.0]:
		# Test cancelling halfway at both k=0.12 (mid w-blend) and k=0.50 (mid swing-over).
		for stop_k: float in [0.12, 0.50, 1.0]:
			rider.mount(sgn)
			p.step(dt)
			var prev := snapshot(p.skeleton)
			var prev_hip := bone_world(p.skeleton, "Hips")
			var max_jump := 0.0
			var max_hip_jump := 0.0
			var rev_hip_jump := 0.0
			var min_w := 1.0
			var max_w := 0.0
			# Ascend until stop_k
			while rider.progress < stop_k and rider.state == Rider.MOUNTING:
				m.step(dt)
				rider.step(dt)
				var pose := rider.pose()
				if not pose.is_empty():
					min_w = minf(min_w, float(pose.w))
					max_w = maxf(max_w, float(pose.w))
				var now := snapshot(p.skeleton)
				for i in now.size(): max_jump = maxf(max_jump, prev[i].distance_to(now[i]))
				var now_hip := bone_world(p.skeleton, "Hips")
				max_hip_jump = maxf(max_hip_jump, prev_hip.distance_to(now_hip))
				prev = now
				prev_hip = now_hip
			if stop_k < 1.0:
				check(rider.dismount(), "cancel %dHz side %.0f k=%.2f: dismount refused" % [hz, sgn, stop_k])
			else:
				check(rider.seated(), "mount %dHz side %.0f: not seated" % [hz, sgn])
				check(rider.dismount(sgn), "dismount %dHz side %.0f: failed" % [hz, sgn])
			# Descend back to standing
			var guard := 0
			while rider.active() and guard < hz * 4:
				m.step(dt)
				rider.step(dt)
				var now := snapshot(p.skeleton)
				for i in now.size(): max_jump = maxf(max_jump, prev[i].distance_to(now[i]))
				var now_hip := bone_world(p.skeleton, "Hips")
				var hj := prev_hip.distance_to(now_hip)
				if guard == 0: rev_hip_jump = hj
				max_hip_jump = maxf(max_hip_jump, hj)
				prev = now
				prev_hip = now_hip
				guard += 1
			check(not rider.active() and not p.seat.is_valid(), "end %dHz side %.0f k=%.2f: still active" % [hz, sgn, stop_k])
			check(min_w < 0.35 and (max_w > 0.35 if stop_k > 0.1 else true), "w did not ramp %dHz side %.0f k=%.2f (%.2f..%.2f)" % [hz, sgn, stop_k, min_w, max_w])
			# Hip and limb continuity scale with dt (no snap on start, reversal or landing).
			check(max_hip_jump < maxf(0.05, 3.2 * dt) and rev_hip_jump < maxf(0.04, 2.5 * dt), "hip jumped %.3f m (rev %.3f) at %dHz side %.0f k=%.2f" % [max_hip_jump, rev_hip_jump, hz, sgn, stop_k])
			check(max_jump < maxf(0.10, 10.5 * dt), "limb jumped %.3f m at %dHz side %.0f k=%.2f" % [max_jump, hz, sgn, stop_k])
			# Back on both feet on the ground.
			check(absf(p.global_position.y) < 0.02, "did not land on ground y=%.3f" % p.global_position.y)

	p.free()
	m.free()


# Player always has the upper hand: getting off works even boxed in on both sides,
# and freeing the mount returns the rider cleanly to standing.
func test_boxed_dismount_and_free(immediate: bool) -> void:
	var dt := 1.0 / 60.0
	var g := Ground.new()
	g.floors = [{"min_x": -10.0, "max_x": 10.0, "min_z": -10.0, "max_z": 10.0, "y": 0.0}]
	g.blocks = {
		"left": {"at": Vector3(-0.95, 1.0, 0.0), "size": Vector3(0.8, 3.0, 6.0)},  # x = -0.55
		"right": {"at": Vector3(0.95, 1.0, 0.0), "size": Vector3(0.8, 3.0, 6.0)},  # x = +0.55
	}
	var m := Mount.new()
	m.use_physics = false
	root.add_child(m)
	m.setup("pony", 2, g)
	m.put(Vector3(0.0, 0.0, 0.0), 0.0)
	var p := make_person(root, 1.0, func(at: Vector3) -> float: return g.floor_height_at(at))
	var rider := Rider.new(m, p)
	rider.mount(-1.0)
	for _i in 90:
		m.step(dt)
		rider.step(dt)
	check(rider.seated(), "boxed: did not mount")
	check(rider.dismount(-1.0), "boxed: dismount refused")
	for _i in 80:
		m.step(dt)
		rider.step(dt)
	check(not rider.active() and not p.seat.is_valid(), "boxed: rider stuck on horse")
	# Should have dismounted behind/in front of horse (clear of both side walls).
	check(absf(p.global_position.z) > 1.0 or absf(p.global_position.x) < 0.4, "boxed: dismounted into wall %s" % p.global_position)

	# Mount again, then free the horse mid-ride: rider must return cleanly to feet with no error.
	rider.mount(-1.0)
	var boarded_at := p.global_position
	for _i in 90:
		m.step(dt)
		rider.step(dt)
	check(rider.seated(), "free test: did not mount")
	m.free()
	if immediate:
		rider.dismount_now()
		check(not rider.active() and not p.seat.is_valid() and p.global_position.is_equal_approx(boarded_at),
			"Immediate dismount after the horse disappears returns to the boarding spot")
	rider.step(dt)
	check(not rider.active() and not p.seat.is_valid(), "free test: rider did not recover after mount freed")
	p.free()


func test_audio_hoof_callback() -> void:
	var bank := Bank.open("res://assets/sounds/everyday/sounds.json", "res://assets/sounds/everyday/sounds.bin")
	check(bank != null, "audio: could not open everyday sound bank")
	var m := Mount.new()
	m.use_physics = false
	m.floor_at = func(_at: Vector3) -> float: return 0.0
	root.add_child(m)
	m.setup("courier", 4)
	m.put(Vector3.ZERO, 0.0)
	var events := []
	m.on_hoof = func(foot: int, at: Vector3, hard: float) -> void:
		var clip_name := "step_stone" if bank.clips.has("step_stone") else String(bank.clips.keys()[0])
		events.append([foot, at, hard, bank.gain(55.0 + hard * 20.0), clip_name])
	for _i in 180:
		m.drive(1.0 / 60.0, 1.0, 0.0, 0.0, false)
	check(events.size() >= 6, "audio: expected >= 6 hoof callbacks, got %d" % events.size())
	m.free()


func test_cart() -> void:
	var dt := 1.0 / 60.0
	var g := Ground.new()
	g.floors = [{"min_x": -30.0, "max_x": 30.0, "min_z": -40.0, "max_z": 10.0, "y": 0.0}]
	g.blocks = {"pillar": {"at": Vector3(1.1, 1.0, -24.0), "size": Vector3(0.8, 3.0, 0.8)}}
	var m := Mount.new()
	m.use_physics = false
	root.add_child(m)
	m.setup("mule", 6, g)
	m.put(Vector3(0.0, 0.0, 0.0), 0.0)

	var cart := Cart.new()
	root.add_child(cart)
	cart.setup("cart")
	cart.hitch(m)

	var creaks := [0]
	cart.on_creak = func(_at: Vector3, _spd: float) -> void: creaks[0] += 1

	var p := make_person(root, 1.0, func(at: Vector3) -> float: return g.floor_height_at(at))
	var rider := Rider.new(m, p)
	rider.mount(-1.0)
	for _i in 90:
		m.step(dt)
		rider.step(dt)
	check(rider.seated(), "cart: driver did not mount bench")

	var max_bend := 0.0
	var max_bench_err := 0.0
	for tick in 240:
		var steer := 0.35 if tick > 60 and tick < 140 else 0.0
		m.drive(dt, 1.0, steer, 1.0, false)
		rider.step(dt)
		var bend := absf(wrapf(cart.yaw - m.yaw, -PI, PI))
		max_bend = maxf(max_bend, bend)
		var want := rider.pose()
		max_bench_err = maxf(max_bench_err, bone_world(p.skeleton, "Hips").distance_to(want.hip))
		check(m.speed <= cart.top() + 0.25, "cart: horse exceeded cart top speed %.2f" % m.speed)
	check(max_bend <= Cart.BENDS + 0.05, "cart: shaft bend %.2f > %.2f" % [max_bend, Cart.BENDS])
	check(cart.wheels_rolled() > 8.0, "cart: wheels barely rolled %.2f" % cart.wheels_rolled())
	check(creaks[0] >= 3, "cart: creak callback fired %d times" % creaks[0])
	check(max_bench_err < 0.01, "cart: driver hip error %.2f mm" % (max_bench_err * 1000.0))

	rider.dismount()
	p.free()
	check(not rider.active() and not m.halt and m._rider_cap.disabled, "A disappearing driver must release the stopped horse and rider collision")
	cart.free()
	m.free()


func test_road_troop() -> void:
	var dt := 1.0 / 60.0
	var g := Ground.new()
	g.floors = [{"min_x": -20.0, "max_x": 20.0, "min_z": -60.0, "max_z": 10.0, "y": 0.0}]
	# A narrow 3.2 m stone gate halfway along the road forces the abreast troop into single file!
	g.blocks = {
		"gate_l": {"at": Vector3(-2.6, 1.0, -25.0), "size": Vector3(2.0, 3.0, 3.0)}, # inner x = -1.6
		"gate_r": {"at": Vector3(2.6, 1.0, -25.0), "size": Vector3(2.0, 3.0, 3.0)},  # inner x = +1.6
	}
	var road := PackedVector3Array([
		Vector3(0, 0, 0), Vector3(0, 0, -15), Vector3(0, 0, -25), Vector3(1.5, 0, -38), Vector3(0, 0, -50)
	])
	var troop := Troop.new(road, 4.5)
	var mounts: Array[Node3D] = []
	var starts := [Vector3(0, 0, 0), Vector3(-2.4, 0, 2.5), Vector3(2.4, 0, 2.5)]
	for i in 3:
		var m := Mount.new()
		m.use_physics = false
		root.add_child(m)
		m.setup(["courier", "pony", "war"][i], 10 + i, g)
		m.put(starts[i], 0.0)
		mounts.append(m)
		troop.add(m, false, -1.0 if i == 1 else (1.0 if i == 2 else 0.0))

	var min_sep := INF
	for _tick in 60 * 16:
		troop.step(dt)
		for i in 3:
			for j in range(i + 1, 3):
				var d := Vector2(mounts[i].global_position.x - mounts[j].global_position.x, mounts[i].global_position.z - mounts[j].global_position.z).length()
				min_sep = minf(min_sep, d)
		if troop.arrived(): break

	check(mounts[0].global_position.z < -45.0, "troop: leader did not reach end (z=%.2f)" % mounts[0].global_position.z)
	for i in [1, 2]:
		check(mounts[i].global_position.z < -38.0, "troop: companion %d fell behind (z=%.2f)" % [i, mounts[i].global_position.z])
	check(min_sep > 1.1, "troop: horses collided (min_sep=%.2f m)" % min_sep)
	for m in mounts: m.free()


func test_gait_order() -> void:
	var dt := 1.0 / 120.0
	for speed: float in [1.5, 3.6, 6.5, 12.0]:
		var h := Horse.create("courier", 3)
		h.set_process(false)
		root.add_child(h)
		var beats := []
		var now := [0.0]
		h.hoof.connect(func(f: int, _at: Vector3, _hard: float) -> void: beats.append([f, now[0]]))
		var v := 0.0
		for _i in 700:
			v = minf(speed, v + 4.0 * dt)
			now[0] += dt
			var way := -h.global_basis.z * v
			h.position += way * dt
			h.move(way, 0.0)
			h.step(dt)
		var stride := 1.0 / Stride.rate(speed, h.size.withers)
		var first: int = 3 if h._lead > 0 else 2
		var from := -1
		for i in beats.size() - 5:
			if beats[i][0] == first: from = i
		var feet := beats.slice(from, from + 4).map(func(b: Array) -> int: return b[0])
		var gaps := beats.slice(from, from + 5).map(func(b: Array) -> float: return (b[1] - beats[from][1]) / stride)
		var trail: int = 0 if h._lead < 0 else 1
		var lead := trail ^ 1
		check(from >= 0 and absf(gaps[4] - 1.0) < 0.04, "gait %s stride cycle %.2f" % [h.gait, gaps[4] if gaps.size() > 4 else -1.0])
		match h.gait:
			"walk":
				check(feet == [3, 1, 2, 0] or feet == [2, 0, 3, 1], "walk order %s" % [feet])
			"trot":
				var at := {}
				for i in 4: at[feet[i]] = gaps[i]
				check(at.size() == 4 and absf(wrapf(at[3] - at[0], -0.5, 0.5)) < 0.04 and absf(wrapf(at[1] - at[2], -0.5, 0.5)) < 0.04, "trot pairs %s" % [at])
			"canter":
				check([feet[1], feet[2]].has(first ^ 1) and [feet[1], feet[2]].has(trail) and feet[3] == lead and absf(gaps[2] - gaps[1]) < 0.06, "canter 3-beat %s" % [feet])
			"gallop":
				check(feet == [first, first ^ 1, trail, lead], "gallop order %s" % [feet])
		h.free()


func test_physics_slope_and_wall() -> void:
	var ramp := StaticBody3D.new()
	var rs := CollisionShape3D.new()
	var rb := BoxShape3D.new()
	rb.size = Vector3(12.0, 1.0, 40.0)
	rs.shape = rb
	rs.position = Vector3(0.0, -0.5, -15.0)
	ramp.add_child(rs)
	ramp.rotation.x = deg_to_rad(10.0)
	root.add_child(ramp)
	var wall := StaticBody3D.new()
	var ws := CollisionShape3D.new()
	var wb := BoxShape3D.new()
	wb.size = Vector3(12.0, 4.0, 0.8)
	ws.shape = wb
	ws.position = Vector3(0.0, 4.0, -18.0)
	wall.add_child(ws)
	root.add_child(wall)
	for _i in 3: await physics_frame
	var m := Mount.new()
	m.use_physics = true
	root.add_child(m)
	m.setup("war", 9)
	m.put(Vector3(0.0, 0.5, 0.0), 0.0)
	for _i in 300:
		m.drive(1.0 / 60.0, 1.0, 0.0, 0.0, false)
	check(m.global_position.y > 1.5 and m.pitch > 0.10, "physics ramp: did not climb uphill (y=%.2f pitch=%.2f)" % [m.global_position.y, m.pitch])
	check(m.global_position.z > -17.8, "physics wall: passed through wall (z=%.2f)" % m.global_position.z)
	m.free()
	wall.free()
	ramp.free()
	await process_frame


# Getting off at a gallop: the horse is pulled up first, also when the game goes on
# spurring it, and nobody is dragged through the air to where the horse was.
func test_off_at_a_gallop(hz: int) -> void:
	var dt := 1.0 / float(hz)
	var flat_floor := func(_at: Vector3) -> float: return 0.0
	var m := Mount.new()
	m.use_physics = false
	m.floor_at = flat_floor
	root.add_child(m)
	m.setup("courier", 3)
	m.put(Vector3.ZERO, 0.0)
	var p := make_person(root, 1.0, flat_floor)
	var rider := Rider.new(m, p)
	rider.mount(-1.0)
	for _i in int(1.6 * hz):
		m.step(dt)
		rider.step(dt)
	check(rider.seated(), "gallop off %dHz: did not mount" % hz)
	for _i in 6 * hz:
		m.drive(dt, 1.0, 0.0, 1.0)
		rider.step(dt)
	check(m.speed > 11.0, "gallop off %dHz: not galloping (%.1f)" % [hz, m.speed])
	rider.dismount()
	var was := bone_world(p.skeleton, "Hips")
	var worst := 0.0
	var far := 0.0
	var took := 0
	while rider.active() and took < 8 * hz:
		var ran := absf(m.speed)
		m.drive(dt, 1.0, 0.0, 1.0)
		rider.step(dt)
		var now := bone_world(p.skeleton, "Hips")
		worst = maxf(worst, was.distance_to(now) / dt - maxf(ran, absf(m.speed)))
		far = maxf(far, now.distance_to(m.body.saddle().origin))
		was = now
		took += 1
	check(not rider.active(), "gallop off %dHz: still on after 8 s" % hz)
	check(worst < 4.5, "gallop off %dHz: hips moved %.1f m/s faster than the horse" % [hz, worst])
	check(far < 1.4, "gallop off %dHz: %.2f m from the saddle while getting off" % [hz, far])
	m.drive(dt, 1.0, 0.0)
	check(m.speed > 0.0, "gallop off %dHz: the horse stayed held" % hz)
	# Changing one's mind while it is being pulled up: on it stays, and it runs again.
	rider.mount(-1.0)
	check(not rider.active() or bool(m.get("halt")), "gallop off %dHz: horse not held while somebody gets on" % hz)
	p.free()
	m.free()


# Walls that only the physics world knows are walls for the one who gets off as well.
func test_boxed_by_physics() -> void:
	var dt := 1.0 / 60.0
	var walls: Array[StaticBody3D] = []
	for row: Array in [[Vector3(0, -0.5, 0), Vector3(30, 1, 30)], [Vector3(-0.95, 1.5, 0), Vector3(0.8, 3, 3.2)]]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = row[1]
		shape.shape = box
		body.add_child(shape)
		body.position = row[0]
		root.add_child(body)
		walls.append(body)
	# A player with a body of his own, on the layer of the walls.
	var me := CharacterBody3D.new()
	var mine := CollisionShape3D.new()
	mine.shape = CapsuleShape3D.new()
	mine.position.y = 1.0
	me.add_child(mine)
	root.add_child(me)
	for _i in 3: await physics_frame
	var m := Mount.new()
	root.add_child(m)
	m.setup("pony", 2)
	m.add_collision_exception_with(me)
	m.put(Vector3.ZERO, 0.0)
	var at := m.global_position
	check(Vector2(at.x, at.z).length() < 0.01, "physics box: horse moved to %s" % at)
	var p := make_person(root, 1.0, func(_at: Vector3) -> float: return 0.0)
	var rider := Rider.new(m, p)
	rider.mount(1.0)
	for _i in 90:
		m.step(dt)
		rider.step(dt)
	check(rider.seated(), "physics box: did not mount")
	rider.dismount(-1.0)
	for _i in 80:
		m.step(dt)
		rider.step(dt)
	check(not rider.active(), "physics box: still on")
	check(p.global_position.x > 0.3, "physics box: got off into the wall at %s" % p.global_position)
	p.free()
	m.free()
	me.free()
	for w in walls: w.free()
	await process_frame


# A country may lie anywhere: a fence is jumped 400 m below zero as well, and a horse that
# falls out of the world comes back to where it last stood, not to the place before.
func test_low_country() -> void:
	var dt := 1.0 / 60.0
	var g := Ground.new()
	g.floors = [{"min_x": -10.0, "max_x": 10.0, "min_z": -60.0, "max_z": 10.0, "y": -400.0}]
	g.blocks = {"fence": {"at": Vector3(0, -399.6, -20), "size": Vector3(20, 0.8, 0.2)}}
	var m := Mount.new()
	m.use_physics = false
	root.add_child(m)
	m.setup("courier", 4, g)
	m.put(Vector3(5, -400, 5), 0.0)
	for _i in 60: m.step(dt)
	m.put(Vector3(0, -400, 0), 0.0)
	var flew := false
	for i in 420:
		m.drive(dt, 1.0, 0.0, 0.3)
		if m._fence > 0.0 and not m.flying and not flew: m.jump()
		flew = flew or m.flying
		if m.global_position.z < -24.0: break
	check(flew and m.global_position.z < -22.0, "low country: did not clear the fence (flew=%s at %s)" % [flew, m.global_position])
	m.put(Vector3(-5, -400, 0), 0.0)
	g.floors = []
	for _i in 60: m.step(dt)
	check(m.flying, "low country: stood on nothing")
	g.floors = [{"min_x": -10.0, "max_x": 10.0, "min_z": -60.0, "max_z": 10.0, "y": -400.0}]
	m.global_position.y -= 100.0
	for _i in 30: m.step(dt)
	check(m.global_position.distance_to(Vector3(-5, -400, 0)) < 1.0, "low country: came back to %s" % m.global_position)
	m.free()


# A whole district of walls costs hardly more than an empty field.
func test_many_walls() -> void:
	var took := []
	for many: int in [0, 4000]:
		var g := Ground.new()
		g.floors = [{"min_x": -900.0, "max_x": 900.0, "min_z": -900.0, "max_z": 900.0, "y": 0.0}]
		for i in many:
			g.blocks["w%d" % i] = {"at": Vector3(60.0 + (i % 80) * 9.0, 1.0, (int(i / 80) - 25) * 9.0), "size": Vector3(4, 3, 4)}
		# One right in front, put there while it runs, must still stop it.
		var m := Mount.new()
		m.use_physics = false
		root.add_child(m)
		m.setup("pony", 2, g)
		m.put(Vector3.ZERO, 0.0)
		m.drive(1.0 / 60.0, 1.0, 0.0, 1.0)
		var t := Time.get_ticks_usec()
		for _i in 180: m.drive(1.0 / 60.0, 1.0, 0.0, 1.0)
		took.append((Time.get_ticks_usec() - t) / 180.0)
		var z := m.global_position.z
		g.blocks["new"] = {"at": Vector3(0, 1.5, z - 14.0), "size": Vector3(40, 3, 1)}
		for _i in 240: m.drive(1.0 / 60.0, 1.0, 0.0, 1.0)
		check(m.global_position.z > z - 13.5, "many walls: ran through a wall that came later")
		m.free()
	print("  a step of the mount: %.0f us in a field, %.0f us in a district of 4000 walls" % took)
	check(took[1] < took[0] * 4.0 + 100.0, "many walls: %.0f us against %.0f us" % [took[1], took[0]])


# Live reins take the place of the ones that lie on the neck in the model: never two pairs.
func test_one_pair_of_reins() -> void:
	for kind: String in ["pony", "courier", "war", "mule", "ox"]:
		var h: Node3D = Horse.create(kind, 1, "", Horse.DEFAULT_ASSETS)
		root.add_child(h)
		var tack: MeshInstance3D = h._meshes.tack
		var all := tack_near_hands(tack, h)
		var whole := tack.mesh.get_faces().size()
		var reins := Reins.new(h, null)
		root.add_child(reins)
		reins.update()
		# The ox has a yoke and no reins: nothing of it may go.
		check(tack_near_hands(tack, h) == (all if kind == "ox" else 0), "%s: %d corners of the model's own reins are still drawn beside the live ones" % [kind, tack_near_hands(tack, h)])
		var gone := (whole - tack.mesh.get_faces().size()) / 3
		check(gone == (0 if kind == "ox" else 180), "%s: %d triangles went with the reins" % [kind, gone])
		reins.free()
		check(tack_near_hands(tack, h) == all and tack.mesh.get_faces().size() == whole, "%s: the model's reins did not come back" % kind)
		h.free()


func tack_near_hands(tack: MeshInstance3D, h: Node3D) -> int:
	var near := 0
	for v: Vector3 in tack.mesh.get_faces():
		for s: float in [-1.0, 1.0]:
			if v.distance_to(h._sided(h._me.rein, s)) < 0.02: near += 1
	return near


# The reins lie along the neck and do not cut through it, in every gait.
func test_reins_round_the_neck() -> void:
	var flat_floor := func(_at: Vector3) -> float: return 0.0
	for kind: String in ["pony", "courier", "war", "mule"]:
		var m := Mount.new()
		m.use_physics = false
		m.floor_at = flat_floor
		root.add_child(m)
		m.setup(kind, 3)
		m.put(Vector3.ZERO, 0.0)
		var p := make_person(root, 1.0, flat_floor)
		var rider := Rider.new(m, p)
		var reins := Reins.new(m.body, p)
		root.add_child(reins)
		rider.mount(-1.0)
		var cuts := 0
		var where := {}
		var looked := 0
		for i in 400:
			m.drive(1.0 / 60.0, 1.0 if i > 100 else 0.0, 0.3 if i > 300 else 0.0, 1.0 if i > 200 else 0.0)
			rider.step(1.0 / 60.0)
			if i < 90 or i % 23 != 0: continue
			reins.update()
			var hide: MeshInstance3D = m.body._meshes.hide
			var skin := skinned(hide, m.body.skeleton())
			var back: Transform3D = m.body.skeleton().global_transform.affine_inverse()
			for s: float in [-1.0, 1.0]:
				var line: PackedVector3Array = reins.line(s)
				for k in range(1, line.size() - 2):
					looked += 1
					if not skin.intersect_segment(back * line[k], back * line[k + 1]).is_empty():
						cuts += 1
						where[k] = where.get(k, 0) + 1
		check(looked > 200, "%s: only %d pieces of rein looked at" % [kind, looked])
		check(cuts == 0, "%s: the reins go through the hide in %d of %d pieces %s" % [kind, cuts, looked, where])
		reins.free()
		p.free()
		m.free()


## The hide as it stands now, in the room of its skeleton, without asking the renderer.
func skinned(of: MeshInstance3D, rig: Skeleton3D) -> TriangleMesh:
	var poses: Array[Transform3D] = []
	for i in of.skin.get_bind_count():
		var bone := of.skin.get_bind_bone(i)
		if bone < 0: bone = rig.find_bone(of.skin.get_bind_name(i))
		poses.append(rig.get_bone_global_pose(bone) * of.skin.get_bind_pose(i))
	var rows := of.mesh.surface_get_arrays(0)
	var at: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = rows[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = rows[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / at.size()
	var now := PackedVector3Array()
	now.resize(at.size())
	for i in at.size():
		var p := Vector3.ZERO
		for k in per:
			var w := weights[i * per + k]
			if w > 0.0: p += poses[bones[i * per + k]] * at[i] * w
		now[i] = p
	var faces := PackedVector3Array()
	for i in rows[Mesh.ARRAY_INDEX]: faces.append(now[i])
	var out := TriangleMesh.new()
	out.create_from_faces(faces)
	return out


## Skinned world-space vertices + vertex colours of a MeshInstance3D on `rig`.
func skinned_verts(of: MeshInstance3D, rig: Skeleton3D) -> Dictionary:
	var poses: Array[Transform3D] = []
	for i in of.skin.get_bind_count():
		var bone := of.skin.get_bind_bone(i)
		if bone < 0: bone = rig.find_bone(of.skin.get_bind_name(i))
		poses.append(rig.get_bone_global_pose(bone) * of.skin.get_bind_pose(i))
	var rows := of.mesh.surface_get_arrays(0)
	var at: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = rows[Mesh.ARRAY_COLOR]
	var bones: PackedInt32Array = rows[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = rows[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / maxi(1, at.size())
	var xf := rig.global_transform
	var world := PackedVector3Array()
	world.resize(at.size())
	var local := PackedVector3Array()
	local.resize(at.size())
	for i in at.size():
		var p := Vector3.ZERO
		for k in per:
			var w := weights[i * per + k]
			if w > 0.0: p += poses[bones[i * per + k]] * at[i] * w
		local[i] = p
		world[i] = xf * p
	return {"world": world, "local": local, "cols": cols, "bones": bones, "weights": weights, "per": per}


## Nearest distance from `foot_w` to any drawn non-metal pad/yoke surface vertex in `tack`.
func terret_foot_gap(h: Node3D, side: float) -> float:
	var sv := skinned_verts(h._meshes.tack, h.skeleton())
	var verts: PackedVector3Array = sv.world
	var cols: PackedColorArray = sv.cols
	var foot_w: Vector3 = h.terret_foot(side)
	var best := INF
	for i in verts.size():
		# Exclude metal ring/pedestal vertices (COLOR.a ~ 1.0) so we measure strictly against pad/yoke surface.
		if cols[i].a > 0.85: continue
		if h.kind == "ox" and absf(cols[i].a - 0.66) > 0.14: continue
		var d := verts[i].distance_to(foot_w)
		if d < best: best = d
	return best


## Measures maximum depth and fraction of non-head tack vertices buried inside the skinned hide mesh.
func hide_penetration(h: Node3D) -> Dictionary:
	var rig: Skeleton3D = h.skeleton()
	var hide_tri := skinned(h._meshes.hide, rig)
	var sv := skinned_verts(h._meshes.tack, rig)
	var local: PackedVector3Array = sv.local
	var cols: PackedColorArray = sv.cols
	var bones: PackedInt32Array = sv.bones
	var weights: PackedFloat32Array = sv.weights
	var per: int = sv.per
	var skin: Skin = h._meshes.tack.skin
	var head_bind := -1
	var head_id := rig.find_bone("Head")
	for bi in skin.get_bind_count():
		if skin.get_bind_bone(bi) == head_id or skin.get_bind_name(bi) == "Head":
			head_bind = bi
	var body_y: float = rig.get_bone_global_pose(rig.find_bone("Body")).origin.y - 0.04 * float(h._tall)
	var max_depth := 0.0
	var inside := 0
	var total := 0
	for i in local.size():
		# Skip bridle/head components and metal hardware.
		if cols[i].a > 0.85: continue
		var hw := 0.0
		for k in per:
			if bones[i * per + k] == head_bind: hw += weights[i * per + k]
		if hw > 0.5: continue
		var p := local[i]
		var center := Vector3(0.0, body_y, clampf(p.z, float(h._me.nose) * 0.45, float(h._me.rump) * 0.78))
		var v := p - center
		var dist := v.length()
		if dist < 0.08: continue
		total += 1
		var dir := v / dist
		var hit := hide_tri.intersect_segment(center + dir * (dist + 0.35), center)
		if hit.is_empty(): continue
		var hide_r := ((hit.position as Vector3) - center).dot(dir)
		var depth := hide_r - dist
		if depth > 0.008:
			inside += 1
			max_depth = maxf(max_depth, depth)
	return {"max_depth": max_depth, "frac": float(inside) / float(maxi(1, total)), "inside": inside, "total": total}


func _max_back_bend_deg(pts: PackedVector3Array, ring: Vector3) -> float:
	var ring_i := 0
	var best_d := INF
	for i in pts.size():
		var d := pts[i].distance_to(ring)
		if d < best_d:
			best_d = d
			ring_i = i
	var worst := 0.0
	for k in range(ring_i + 1, pts.size() - 1):
		var a := (pts[k] - pts[k - 1]).normalized()
		var b := (pts[k + 1] - pts[k]).normalized()
		worst = maxf(worst, rad_to_deg(a.angle_to(b)))
	return worst


func _count_near_stirrup_and_wood(h: Node3D) -> Vector2i:
	var sv := skinned_verts(h._meshes.tack, h.skeleton())
	var world: PackedVector3Array = sv.world
	var cols: PackedColorArray = sv.cols
	var st_r: Vector3 = h.stirrup(1)
	var st_l: Vector3 = h.stirrup(-1)
	var near_st := 0
	var wood := 0
	for i in world.size():
		if absf(cols[i].a - 0.66) < 0.12: wood += 1
		if world[i].distance_to(st_r) < 0.12 or world[i].distance_to(st_l) < 0.12:
			near_st += 1
	return Vector2i(near_st, wood)


# Driving harness worn when hitched (riding saddle/stirrups away, ox keeps yoke), removed when unhitched;
# terret ring foot within 5 mm of drawn pad/yoke across every gait for pony, mule, courier, war and ox;
# and no harness through the hide beyond what the present tack does.
func test_driving_harness() -> void:
	var dt := 1.0 / 60.0
	var flat_floor := func(_at: Vector3) -> float: return 0.0
	for kind: String in ["pony", "mule", "courier", "war", "ox"]:
		var m := Mount.new()
		m.use_physics = false
		m.floor_at = flat_floor
		root.add_child(m)
		m.setup(kind, 5)
		m.put(Vector3.ZERO, 0.0)
		m.step(dt)
		var cart := Cart.new()
		root.add_child(cart)
		cart.setup("carriage" if kind == "ox" else "cart")

		# Before hitching: riding tack on, harness off.
		check(not m.body.harnessed(), "harness %s: harnessed before hitching" % kind)
		var before_sw := _count_near_stirrup_and_wood(m.body)
		var riding_pen := hide_penetration(m.body)
		if kind != "ox":
			check(before_sw.x > 20 and before_sw.y > 50, "harness %s: riding saddle/stirrups missing before hitch (%s)" % [kind, before_sw])
		else:
			check(before_sw.y > 50, "harness ox: wooden yoke missing before hitch (%s)" % [before_sw])

		# Hitch -> driving harness on, riding saddle/stirrups off (ox keeps wooden yoke).
		cart.hitch(m)
		m.step(dt)
		check(m.body.harnessed(), "harness %s: not harnessed after cart.hitch" % kind)
		var hitched_sw := _count_near_stirrup_and_wood(m.body)
		if kind != "ox":
			check(hitched_sw.x == 0 and hitched_sw.y == 0, "harness %s: riding saddle/stirrups still present when hitched (%s)" % [kind, hitched_sw])
		else:
			check(hitched_sw.y > 50, "harness ox: wooden yoke disappeared when hitched (%s)" % [hitched_sw])
		# Colour settings work cleanly on the driving harness.
		m.body.set_harness_colors({"leather": Color("3a2214"), "cloth": Color("5a2e22"), "metal": Color("b8963c")})
		m.body.set_harness_colors({"leather": null, "cloth": null, "metal": null})

		# Hide penetration of driving harness must not exceed the present riding tack
		# (and for the hide-fitted horse/pony/mule harness, at most 5% of vertices).
		var driving_pen := hide_penetration(m.body)
		check(driving_pen.max_depth <= maxf(0.015, float(riding_pen.max_depth) + 0.005),
			"harness %s: buried %.1f mm inside hide (riding tack %.1f mm)" % [kind, float(driving_pen.max_depth) * 1000.0, float(riding_pen.max_depth) * 1000.0])
		var max_frac := float(riding_pen.frac) + 0.04 if kind == "ox" else minf(0.05, float(riding_pen.frac))
		check(float(driving_pen.frac) <= max_frac,
			"harness %s: %.1f%% inside hide (limit %.1f%%, riding tack %.1f%%)" % [kind, float(driving_pen.frac) * 100.0, max_frac * 100.0, float(riding_pen.frac) * 100.0])

		# Terret ring foot must touch the drawn pad (or yoke) within 5 mm across every gait.
		var speeds: Array = [0.0, 1.5] if kind == "ox" else [0.0, 1.5, 3.8, 6.8, 11.5]
		for spd: float in speeds:
			var way := -m.body.global_basis.z * spd
			for _step in 25:
				m.body.move(way, 0.35 if spd > 0.5 else 0.0)
				m.body.step(dt)
			for sd: float in [-1.0, 1.0]:
				var gap := terret_foot_gap(m.body, sd)
				worst_terret_gap = maxf(worst_terret_gap, gap)
				check(gap <= 0.005, "harness %s v=%.1f side=%.0f: terret foot %.2f mm from pad/yoke surface" % [kind, spd, sd, gap * 1000.0])
				var span := (m.body.terret(sd) as Vector3).distance_to(m.body.terret_foot(sd))
				check(span > 0.025 and span < 0.065, "harness %s: ring centre %.1f mm above foot" % [kind, span * 1000.0])

		# Unhitch -> driving harness off, riding saddle & stirrups restored.
		cart.unhitch(m)
		m.step(dt)
		check(not m.body.harnessed(), "harness %s: still harnessed after unhitch" % kind)
		var after_sw := _count_near_stirrup_and_wood(m.body)
		check(after_sw == before_sw, "harness %s: riding tack not restored after unhitch (%s vs %s)" % [kind, after_sw, before_sw])

		cart.free()
		m.free()


## Checks whether segment [a, b] intersects a cart's front board box in cart local space.
func hits_front_board(a: Vector3, b: Vector3, cart: Cart) -> bool:
	var fb: Dictionary = cart.front_board()
	if fb.is_empty(): return false
	var inv := cart.global_transform.orthonormalized().affine_inverse()
	var la := inv * a
	var lb := inv * b
	var bz := float(fb.z)
	var half_x := float(fb.half_x)
	var top_y := float(fb.top)
	var box := AABB(Vector3(-half_x, top_y - 0.35, bz - 0.03), Vector3(half_x * 2.0, 0.35, 0.06))
	return box.intersects_segment(la, lb) != null


# Long driving reins for two unlike animals/vehicles (pony cart & ox carriage) at 20/60/144 Hz:
# bit -> harness terrets -> driver palms, sagging, moving with gait & shaft steering, never cutting
# the animal's body or the cart's front board, and put away when nobody drives.
func test_long_reins(kind: String, cart_kind: String, hz: int) -> void:
	var dt := 1.0 / float(hz)
	var flat_floor := func(_at: Vector3) -> float: return 0.0
	var m := Mount.new()
	m.use_physics = false
	m.floor_at = flat_floor
	root.add_child(m)
	m.setup(kind, 5)
	m.put(Vector3.ZERO, 0.0)

	var cart := Cart.new()
	root.add_child(cart)
	cart.setup(cart_kind)
	cart.hitch(m)

	var p := make_person(root, 1.0, flat_floor)
	var rider := Rider.new(m, p)
	var reins := Reins.new(m.body, p, cart)
	root.add_child(reins)

	# Before anyone mounts the bench: long reins must be put away!
	p.step(dt)
	reins.update()
	check(not reins.active() and reins.team_lines().is_empty(), "long reins %s %dHz: visible with no driver" % [kind, hz])

	# Mount the cart bench.
	rider.mount(-1.0)
	for _i in roundi(1.5 * hz):
		m.step(dt)
		rider.step(dt)
		reins.update()
	check(rider.seated() and reins.active(), "long reins %s %dHz: not active once driver seated" % [kind, hz])

	var hide_cuts := 0
	var board_cuts := 0
	var looked := 0
	var max_terret_err := 0.0
	var max_seg_bend := 0.0
	var max_sag := 0.0
	var min_y := INF
	var max_y := -INF
	var min_bend := INF
	var max_bend := -INF
	var mid_shift := 0.0
	var prev_mid := Vector3.INF
	var steer_lat_min := INF
	var steer_lat_max := -INF

	# Drive straight (gait), turn hard left, then turn hard right so shafts bend both ways.
	var total := roundi(4.5 * hz)
	var check_every := maxi(1, int(hz / 4))
	for tick in total:
		var t := float(tick) * dt
		var steer := 0.0 if t < 1.2 else (0.95 if t < 2.8 else -0.95)
		m.drive(dt, 0.9, steer, 0.0, false)
		rider.step(dt)
		reins.update()

		var bend := wrapf(cart.yaw - m.yaw, -PI, PI)
		min_bend = minf(min_bend, bend)
		max_bend = maxf(max_bend, bend)

		for s: float in [-1.0, 1.0]:
			var ep := reins.endpoints(s)
			var sname := "left" if s < 0.0 else "right"
			var err_bit := (ep[0] as Vector3).distance_to(m.body.bit(s))
			var err_palm := (ep[1] as Vector3).distance_to(p.palm(sname))
			worst_rein_err = maxf(worst_rein_err, maxf(err_bit, err_palm))
			var pts := reins.line(s)
			check(pts.size() >= 15, "long reins %s %dHz: too few points (%d)" % [kind, hz, pts.size()])
			# Verify the rein passes directly through the harness terret ring!
			var ring: Vector3 = m.body.terret(s)
			var best_ring := INF
			var ring_i := 0
			for k in pts.size():
				var d := pts[k].distance_to(ring)
				if d < best_ring:
					best_ring = d
					ring_i = k
			max_terret_err = maxf(max_terret_err, best_ring)
			var seg_bend := _max_back_bend_deg(pts, ring)
			max_seg_bend = maxf(max_seg_bend, seg_bend)
			worst_rein_bend = maxf(worst_rein_bend, seg_bend)
			# Measure sag in the back span (between terret and palm).
			if ring_i > 0 and ring_i < pts.size() - 2:
				var mid_i := (ring_i + pts.size() - 1) >> 1
				var chord_y := lerpf(ring.y, p.palm(sname).y, float(mid_i - ring_i) / float(pts.size() - 1 - ring_i))
				max_sag = maxf(max_sag, chord_y - pts[mid_i].y)
				if s < 0.0:
					min_y = minf(min_y, pts[mid_i].y)
					max_y = maxf(max_y, pts[mid_i].y)
					var loc_mid := cart.global_transform.affine_inverse() * pts[mid_i]
					steer_lat_min = minf(steer_lat_min, loc_mid.x)
					steer_lat_max = maxf(steer_lat_max, loc_mid.x)
					if prev_mid.is_finite(): mid_shift = maxf(mid_shift, prev_mid.distance_to(pts[mid_i]))
					prev_mid = pts[mid_i]

		if tick % check_every == 0:
			var hide: MeshInstance3D = m.body._meshes.hide
			var skin := skinned(hide, m.body.skeleton())
			var back: Transform3D = m.body.skeleton().global_transform.affine_inverse()
			for s: float in [-1.0, 1.0]:
				var pts := reins.line(s)
				for k in range(1, pts.size() - 2):
					looked += 1
					if not skin.intersect_segment(back * pts[k], back * pts[k + 1]).is_empty():
						hide_cuts += 1
					if hits_front_board(pts[k], pts[k + 1], cart):
						board_cuts += 1

	check(looked > 80, "long reins %s %dHz: too few segments checked (%d)" % [kind, hz, looked])
	check(hide_cuts == 0, "long reins %s %dHz: cut through animal hide in %d/%d segments" % [kind, hz, hide_cuts, looked])
	check(board_cuts == 0, "long reins %s %dHz: cut through cart front board in %d/%d segments" % [kind, hz, board_cuts, looked])
	check(max_terret_err < 0.002, "long reins %s %dHz: missed terret ring by %.2f mm" % [kind, hz, max_terret_err * 1000.0])
	check(max_seg_bend < 12.0, "long reins %s %dHz: hard corner %.2f deg in ring-to-hand span" % [kind, hz, max_seg_bend])
	check(max_sag > 0.025, "long reins %s %dHz: back span did not sag (%.3f m)" % [kind, hz, max_sag])
	check(max_y - min_y > 0.004, "long reins %s %dHz: did not move with gait (dy=%.4f)" % [kind, hz, max_y - min_y])
	check(steer_lat_max - steer_lat_min > 0.08 and max_bend - min_bend > 0.15, "long reins %s %dHz: did not move with shaft steering (dx=%.3f bend=%.2f..%.2f)" % [kind, hz, steer_lat_max - steer_lat_min, min_bend, max_bend])

	# Low-hand / slack-rein check: even when the driver holds hands low, reins must drape over the back/croup, not cut hide.
	reins.hand_at = func(s: float) -> Vector3:
		return cart.global_transform * Vector3(s * 0.16, 0.78, -0.78)
	reins.update()
	var low_hide_cuts := 0
	var low_skin := skinned(m.body._meshes.hide, m.body.skeleton())
	var low_back: Transform3D = m.body.skeleton().global_transform.affine_inverse()
	for s: float in [-1.0, 1.0]:
		var pts := reins.line(s)
		for k in range(1, pts.size() - 2):
			if not low_skin.intersect_segment(low_back * pts[k], low_back * pts[k + 1]).is_empty():
				low_hide_cuts += 1
	check(low_hide_cuts == 0, "long reins %s %dHz: cut animal hide with low hands in %d segments" % [kind, hz, low_hide_cuts])
	reins.hand_at = Callable()

	# High splashboard check: a tall front board right under the driver's hands must still be cleared!
	var high_top := 1.36 if cart_kind == "cart" else 1.54
	cart.board = {"z": float(cart.front_board().z), "top": high_top, "half_x": float(cart.front_board().half_x)}
	reins.update()
	var high_cuts := 0
	for s: float in [-1.0, 1.0]:
		var pts := reins.line(s)
		for k in range(1, pts.size() - 1):
			if hits_front_board(pts[k], pts[k + 1], cart): high_cuts += 1
	check(high_cuts == 0, "long reins %s %dHz: cut through high front board (top=%.2f) in %d segments" % [kind, hz, high_top, high_cuts])
	cart.board = {}

	# Dismount -> long reins must be put away!
	rider.dismount_now()
	p.step(dt)
	reins.update()
	check(not reins.active() and reins.team_lines().is_empty(), "long reins %s %dHz: not put away after dismount" % [kind, hz])

	reins.free()
	p.free()
	cart.free()
	m.free()


# Team of two horses hitched abreast to a cart with four driving straps (two outer + two coupling reins).
func test_long_reins_team() -> void:
	var dt := 1.0 / 60.0
	var flat_floor := func(_at: Vector3) -> float: return 0.0
	var left_m := Mount.new()
	var right_m := Mount.new()
	for m in [left_m, right_m]:
		m.use_physics = false
		m.floor_at = flat_floor
		root.add_child(m)
	left_m.setup("pony", 2)
	right_m.setup("pony", 4)
	left_m.put(Vector3(-0.5, 0.0, 0.0), 0.0)
	right_m.put(Vector3(0.5, 0.0, 0.0), 0.0)

	var cart := Cart.new()
	root.add_child(cart)
	cart.setup("cart")
	cart.hitch(left_m, right_m)
	check(cart.mounts.size() == 2, "team: cart did not hitch two mounts")
	check(left_m.body.harnessed() and right_m.body.harnessed(), "team: both animals must wear driving harness when hitched")
	for mm in [left_m, right_m]:
		for sd: float in [-1.0, 1.0]:
			var gap := terret_foot_gap(mm.body, sd)
			worst_terret_gap = maxf(worst_terret_gap, gap)
			check(gap <= 0.005, "team: terret foot %.2f mm from pad" % (gap * 1000.0))

	var p := make_person(root, 1.0, flat_floor)
	var rider := Rider.new(left_m, p)
	var reins := Reins.new(left_m.body, p, cart)
	root.add_child(reins)
	rider.mount(-1.0)
	for _i in 90:
		left_m.step(dt)
		rider.step(dt)
		reins.update()
	check(rider.seated() and reins.active() and reins.team_lines().size() == 4, "team: expected 4 driving straps, got %d" % reins.team_lines().size())
	check(reins.terret_points().size() == 4, "team: expected 4 terret rings, got %d" % reins.terret_points().size())

	var hide_cuts := 0
	var board_cuts := 0
	for tick in 180:
		var steer := 0.7 if tick > 45 and tick < 115 else (-0.7 if tick >= 115 else 0.0)
		left_m.drive(dt, 0.85, steer, 0.0, false)
		rider.step(dt)
		reins.update()
		if tick % 20 == 0:
			var skins := [skinned(left_m.body._meshes.hide, left_m.body.skeleton()), skinned(right_m.body._meshes.hide, right_m.body.skeleton())]
			var invs := [left_m.body.skeleton().global_transform.affine_inverse(), right_m.body.skeleton().global_transform.affine_inverse()]
			for pts: PackedVector3Array in reins.team_lines():
				for k in range(1, pts.size() - 2):
					for hi in 2:
						if not skins[hi].intersect_segment((invs[hi] as Transform3D) * pts[k], (invs[hi] as Transform3D) * pts[k + 1]).is_empty():
							hide_cuts += 1
					if hits_front_board(pts[k], pts[k + 1], cart):
						board_cuts += 1
	check(hide_cuts == 0, "team: long reins cut through horse hide in %d segments" % hide_cuts)
	check(board_cuts == 0, "team: long reins cut through cart front board in %d segments" % board_cuts)
	# Verify both horses' outer bits connect to driver's palms.
	check((reins.endpoints(-1)[0] as Vector3).distance_to(left_m.body.bit(-1)) < 0.002, "team: left bit missed")
	check((reins.endpoints(1)[0] as Vector3).distance_to(right_m.body.bit(1)) < 0.002, "team: right bit missed")
	check((reins.endpoints(-1)[1] as Vector3).distance_to(p.palm("left")) < 0.002, "team: left palm missed")
	check((reins.endpoints(1)[1] as Vector3).distance_to(p.palm("right")) < 0.002, "team: right palm missed")

	rider.dismount_now()
	p.step(dt)
	reins.update()
	check(not reins.active(), "team: not put away when nobody drives")
	cart.unhitch(left_m)
	check(cart.mounts.is_empty() and left_m.cart == null and right_m.cart == null, "team: unhitch left mounts attached")
	check(not left_m.body.harnessed() and not right_m.body.harnessed(), "team: unhitch left driving harness on")
	cart.hitch(left_m, right_m)
	var next := Cart.new()
	root.add_child(next)
	next.setup()
	next.hitch(right_m)
	check(cart.mounts.is_empty() and left_m.cart == null and not left_m.body.harnessed(), "changing carts must release the old team")
	next.free()
	check(not right_m.body.harnessed() and right_m.cart == null, "removing a cart must restore riding tack")
	cart.hitch(left_m, right_m)
	root.remove_child(left_m)
	check(cart.mounts.is_empty() and right_m.cart == null and not right_m.body.harnessed(), "losing the leader must free its mate")

	reins.free()
	p.free()
	cart.free()
	left_m.free()
	right_m.free()


# Camera culling hides straps when behind the active camera or past `cull_distance`,
# and restores them cleanly as soon as the camera looks back or moves closer.
func test_reins_camera_culling() -> void:
	var dt := 1.0 / 60.0
	var flat_floor := func(_at: Vector3) -> float: return 0.0
	var m := Mount.new()
	m.use_physics = false
	m.floor_at = flat_floor
	root.add_child(m)
	m.setup("pony", 5)
	m.put(Vector3.ZERO, 0.0)
	var cart := Cart.new()
	root.add_child(cart)
	cart.setup("cart")
	cart.hitch(m)
	var p := make_person(root, 1.0, flat_floor)
	var rider := Rider.new(m, p)
	var reins := Reins.new(m.body, p, cart)
	root.add_child(reins)
	rider.mount(-1.0)
	for _i in 90:
		m.step(dt)
		rider.step(dt)
		reins.update()
	check(reins.active(), "cull: expected active reins before adding camera")

	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	# Looking directly at the cart at 10 m -> active.
	cam.global_position = Vector3(0.0, 2.0, 10.0)
	cam.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
	reins.update()
	check(reins.active(), "cull: reins should stay visible when in front of camera")
	# Looking directly away (behind camera) -> culled.
	cam.look_at(Vector3(0.0, 2.0, 30.0), Vector3.UP)
	reins.update()
	check(not reins.active(), "cull: reins behind camera should be culled")
	# Looking back -> restored.
	cam.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
	reins.update()
	check(reins.active(), "cull: reins should recover when back in view")
	# Far beyond cull_distance (50 m) -> culled.
	cam.global_position = Vector3(0.0, 2.0, 80.0)
	cam.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
	reins.update()
	check(not reins.active(), "cull: reins beyond cull_distance should be culled")
	# Back within range -> restored.
	cam.global_position = Vector3(0.0, 2.0, 10.0)
	cam.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
	reins.update()
	check(reins.active(), "cull: reins should recover when moving back within cull_distance")

	cam.free()
	reins.free()
	p.free()
	cart.free()
	m.free()


# An animal that is none of ours and only says where its bits are: a box that the reins go over.
class Strange extends Node3D:
	var size := {"withers": 1.5, "height": 1.5, "width": 0.6, "nose": -1.0, "rump": 1.0}
	func tacked() -> bool: return true
	func bit(side: float) -> Vector3: return to_global(Vector3(side * 0.08, 1.4, -1.4))
	func rein(side: float) -> Vector3: return to_global(Vector3(side * 0.2, 1.5, -0.3))


func test_reins_of_a_strange_animal() -> void:
	var animal := Strange.new()
	root.add_child(animal)
	var reins := Reins.new(animal)
	root.add_child(reins)
	reins.hand_at = func(side: float) -> Vector3: return animal.to_global(Vector3(side * 0.12, 1.2, 2.2))
	reins.update()
	check(reins.active() and reins.team_lines().size() == 2, "strange animal: no riding reins")
	reins.long_reins = true
	reins.update()
	check(reins.active() and reins.terret_points().size() == 2, "strange animal: no driving reins")
	var over := 0
	for line: PackedVector3Array in reins.team_lines():
		for p in line:
			if p.z < -0.2 or p.z > 1.0: continue
			over += 1
			check(p.y >= 1.5, "strange animal: a rein goes through its back at %s" % p)
	check(over >= 8, "strange animal: only %d points over the back" % over)
	reins.free()
	animal.free()


# Somebody from spawn() has no rig of their own yet. In the saddle and on the bench they must sit, not stand in the animal.
func test_spawned_driver() -> void:
	for on_cart: bool in [false, true]:
		var what := "spawned driver" if on_cart else "spawned rider"
		var m := Mount.new()
		m.use_physics = false
		m.floor_at = func(_at: Vector3) -> float: return 0.0
		root.add_child(m)
		m.setup("pony", 5)
		m.put(Vector3.ZERO, 0.0)
		var cart: Cart
		if on_cart:
			cart = Cart.new()
			root.add_child(cart)
			cart.setup("cart")
			cart.hitch(m)
		var p: Person = StandIn.new().spawn({"like": "default"})
		root.add_child(p)
		var rider := Rider.new(m, p)
		check(rider.mount(-1.0), what + ": could not get on")
		for _i in 90:
			m.step(1.0 / 60.0)
			rider.step(1.0 / 60.0)
		check(rider.seated(), what + ": not seated")
		check(p.skeleton != null, what + ": still without a rig")
		if p.skeleton != null:
			var off := bone_world(p.skeleton, "Hips").distance_to(rider.pose().hip)
			check(off < 0.01, "%s: hips %.0f mm from the seat" % [what, off * 1000.0])
		p.free()
		if cart: cart.free()
		m.free()
