extends SceneTree
## Headless verification of addons/anka_world/people/astride.gd, seat.gd and boarding.gd:
## - Two unlike invented two-wheelers at 20, 60 and 144 Hz:
##   1) Electric scooter on the right-hand side (low step-through, left foot down, hip-cupping pillion,
##      whole vehicles/car.gd with springs+fork AND light street copy with sheet only)
##   2) Tall motorcycle on the left-hand side (high saddle, rear pegs, right foot down on sloped real
##      ground, grab-rail pillion)
## - Measured contacts: palm to grip, sole to board/peg, sole to ground (never sinking), hip to saddle.
## - Largest jump of hand, foot and hip per step during mount, ride, stop, dismount and every interruption:
##   mid-mount cancel, mid-dismount reversal, boxed-in dismount, bike freed, person freed, thrown off (fell).
## - Helmet attachment (procedural and game-supplied) and hair shader `covered`/`shell` updates.
## - Bare Actor borrowing + give_back restoration.

const Astride := preload("res://addons/anka_world/people/astride.gd")
const Seat := preload("res://addons/anka_world/people/seat.gd")
const Car := preload("res://addons/anka_world/vehicles/car.gd")
const Ride := preload("res://addons/anka_world/streets/ride.gd")
const Feet := preload("res://addons/anka_world/people/feet.gd")
const PersonShader := preload("res://addons/anka_world/people/person.gd")
const Fixture := preload("res://tests/person_fixture.gd")
const Person := Fixture.Controller
const Measure := preload("res://tests/anka_person_contacts.gd").BoneMeasure

const SCOOTER_SHEET := {
	"id": "inv_scooter",
	"size": [1.80, 0.68, 1.12],
	"ends": [0.87, 0.93],
	"parts": {
		"bar": {"role": "fork", "pivot": [0.0, 0.87, -0.29], "axis": [0.0, 0.905, 0.425], "lock": 0.72},
		"fork": {"role": "fork", "pivot": [0.0, 0.87, -0.29], "axis": [0.0, 0.905, 0.425], "lock": 0.72, "planted": true},
		"wheel-f": {"role": "wheel", "pivot": [0.0, 0.23, -0.64], "radius": 0.23, "on": "fork"},
		"wheel-r": {"role": "wheel", "pivot": [0.0, 0.23, 0.64], "radius": 0.23},
		"arm": {"role": "arm"},
	},
	"finishes": {"paint": {"kind": "paint", "pigment": "#d9b024"}, "rubber": {"kind": "trim"}},
	"rider": {
		"hip": [0.0, 0.80, 0.16],
		"feet": [0.14, 0.40, -0.14],
		"hands": [0.30, 1.04, -0.19],
		"grips": [0.27, 1.03, -0.19],
		"bar": [0.98, -0.01, 0.19],
		"knees": 0.14,
		"lean": 5.0,
		"step_through": true,
		"stand": {"side": -1.0, "out": [0.30, -0.02], "speed": 0.7, "lift": 0.05},
	},
	"pillion": {
		"hip": [0.0, 0.88, 0.48],
		"hands": [0.17, 0.96, 0.29],
		"feet": [0.24, 0.48, 0.24],
		"knees": 0.52,
		"lean": 4.0,
	},
}

const MOTO_SHEET := {
	"id": "inv_moto",
	"size": [2.12, 0.80, 1.24],
	"ends": [1.04, 1.08],
	"parts": {
		"bar": {"role": "fork", "pivot": [0.0, 0.92, -0.40], "axis": [0.0, 0.88, 0.475], "lock": 0.62},
		"fork": {"role": "fork", "pivot": [0.0, 0.92, -0.40], "axis": [0.0, 0.88, 0.475], "lock": 0.62, "planted": true},
		"wheel-f": {"role": "wheel", "pivot": [0.0, 0.31, -0.74], "radius": 0.31, "on": "fork"},
		"wheel-r": {"role": "wheel", "pivot": [0.0, 0.31, 0.74], "radius": 0.31},
		"arm": {"role": "arm"},
	},
	"finishes": {"paint": {"kind": "paint", "pigment": "#224a78"}, "rubber": {"kind": "trim"}},
	"rider": {
		"hip": [0.0, 0.88, 0.16],
		"feet": [0.22, 0.44, 0.08],
		"hands": [0.35, 1.05, -0.25],
		"grips": [0.33, 1.04, -0.26],
		"bar": [0.95, -0.05, 0.30],
		"knees": 0.28,
		"lean": 15.0,
		"step_through": false,
		"stand": {"side": 1.0, "out": [0.36, 0.04], "speed": 0.85, "lift": 0.06},
	},
	"pillion": {
		"hip": [0.0, 0.96, 0.50],
		"hands": [0.18, 1.02, 0.30],
		"rail": {"at": [0.20, 0.90, 0.56], "bar": [0.0, 0.0, 1.0]},
		"feet": [0.24, 0.52, 0.30],
		"knees": 0.46,
		"lean": 8.0,
	},
}

var failed := false
var checks := 0
var worst_hip := 0.0
var worst_palm := 0.0
var worst_board := 0.0
var worst_ground := 0.0
var worst_sink := 0.0
var worst_jump_hip := 0.0
var worst_jump_hand := 0.0
var worst_jump_foot := 0.0


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failed = true
	push_error("FAIL: " + what)


func _initialize() -> void:
	run.call_deferred()


func _make_bike_folder(work: String, sheet: Dictionary) -> String:
	var folder := work.path_join(String(sheet.id))
	DirAccess.make_dir_recursive_absolute(folder)
	var top := Node3D.new()
	for row: Array in [
		["body_paint", Vector3(0, 0.62, 0.15), Vector3(0.32, 0.42, 1.15)],
		["bar_rubber", Vector3(0, 1.02, -0.22), Vector3(0.68, 0.03, 0.03)],
		["fork_paint", Vector3(0, 0.55, -0.50), Vector3(0.10, 0.12, 0.45)],
		["wheel-f_rubber", Vector3(0, 0.25, -0.68), Vector3(0.10, 0.46, 0.46)],
		["wheel-r_rubber", Vector3(0, 0.25, 0.68), Vector3(0.10, 0.46, 0.46)],
		["arm_rubber", Vector3(0.10, 0.25, 0.45), Vector3(0.04, 0.06, 0.42)],
	]:
		var part := MeshInstance3D.new()
		part.name = row[0]
		var box := BoxMesh.new()
		box.size = row[2]
		var arrays := box.get_mesh_arrays()
		for i in arrays[Mesh.ARRAY_VERTEX].size(): arrays[Mesh.ARRAY_VERTEX][i] += row[1]
		part.mesh = ArrayMesh.new()
		part.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		top.add_child(part)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_scene(top, state)
	FileAccess.open(folder.path_join("body.glb.bin"), FileAccess.WRITE).store_buffer(doc.generate_buffer(state))
	top.free()
	FileAccess.open(folder.path_join("sheet.json"), FileAccess.WRITE).store_string(JSON.stringify(sheet))
	return folder


func _make_person(parent: Node, scale_f: float, floor_cb: Callable) -> Person:
	var book := Fixture.new(scale_f)
	var p := Person.new()
	parent.add_child(p)
	p.setup(book.figure({"like": "guest"}), book.body.clips, floor_cb)
	return p


func _bone(rig: Skeleton3D, id: String) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(id)).origin


## Minimum vertical clearance (metres) of every shoe sole point above the real ground directly underneath it.
func _sole_clearance(p: Person, side_idx: int, floor_cb: Callable) -> float:
	var rig := p.skeleton
	var leg: Feet.Leg = p.feet.legs[side_idx]
	var foot_pose := rig.global_transform * rig.get_bone_global_pose(leg.foot)
	var toe_pose := rig.global_transform * rig.get_bone_global_pose(leg.toe)
	var foot_basis: Basis = foot_pose.basis.orthonormalized() * (leg.rests[2] as Basis)
	var toe_basis: Basis = toe_pose.basis.orthonormalized() * (leg.rests[3] as Basis)
	var low := INF
	for pt: Vector3 in leg.sole_foot:
		var w := foot_pose.origin + foot_basis * pt
		low = minf(low, w.y - float(floor_cb.call(w)))
	for pt: Vector3 in leg.sole_toes:
		var w := toe_pose.origin + toe_basis * pt
		low = minf(low, w.y - float(floor_cb.call(w)))
	return low


func _sole_drop(p: Person, side_idx: int) -> float:
	var leg: Feet.Leg = p.feet.legs[side_idx]
	var low := 0.0
	for pt: Vector3 in leg.sole_foot: low = minf(low, pt.y)
	for pt: Vector3 in leg.sole_toes: low = minf(low, leg.joint.y + pt.y)
	return -low


func _points_snapshot(p: Person, m: Measure) -> Array[Vector3]:
	var rig := p.skeleton
	return [
		_bone(rig, "Hips"),
		rig.global_transform * m.palm_at("left"),
		rig.global_transform * m.palm_at("right"),
		_bone(rig, "LeftFoot"),
		_bone(rig, "RightFoot"),
	]


func _record_jumps(prev: Array[Vector3], now: Array[Vector3], dt: float, ref_vel: float, label: String) -> Vector3:
	var j_hip := prev[0].distance_to(now[0])
	var j_hand := maxf(prev[1].distance_to(now[1]), prev[2].distance_to(now[2]))
	var j_foot := maxf(prev[3].distance_to(now[3]), prev[4].distance_to(now[4]))
	var net_hip := maxf(0.0, j_hip - ref_vel * dt)
	var net_hand := maxf(0.0, j_hand - ref_vel * dt)
	var net_foot := maxf(0.0, j_foot - ref_vel * dt)
	worst_jump_hip = maxf(worst_jump_hip, net_hip)
	worst_jump_hand = maxf(worst_jump_hand, net_hand)
	worst_jump_foot = maxf(worst_jump_foot, net_foot)
	var lim_hip := maxf(0.055, 3.6 * dt)
	var lim_hand := maxf(0.11, 7.5 * dt)
	var lim_foot := maxf(0.12, 8.5 * dt)
	check(net_hip < lim_hip, "%s: hip jumped %.1f mm (lim %.1f mm)" % [label, net_hip * 1000, lim_hip * 1000])
	check(net_hand < lim_hand, "%s: hand jumped %.1f mm (lim %.1f mm)" % [label, net_hand * 1000, lim_hand * 1000])
	check(net_foot < lim_foot, "%s: foot jumped %.1f mm (lim %.1f mm)" % [label, net_foot * 1000, lim_foot * 1000])
	return Vector3(net_hip, net_hand, net_foot)


func run() -> void:
	var work := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else OS.get_user_data_dir().path_join("two_wheels_test")
	DirAccess.make_dir_recursive_absolute(work)
	var scooter_dir := _make_bike_folder(work, SCOOTER_SHEET)
	var moto_dir := _make_bike_folder(work, MOTO_SHEET)

	for hz: int in [20, 60, 144]:
		test_context("scooter", scooter_dir, SCOOTER_SHEET, hz, false, 1.0)
		test_context("moto", moto_dir, MOTO_SHEET, hz, true, 1.05)

	test_light_street_copy()
	test_passengers(scooter_dir, moto_dir)
	test_short_rider_tiptoe(scooter_dir, moto_dir)
	test_interruptions_and_upper_hand(scooter_dir)
	test_helmet_and_hair_shader(scooter_dir)
	test_bare_actor_borrow(scooter_dir)
	test_real_stock_bike()

	check(checks > 50, "too few checks executed")
	if not failed:
		print("ANKA TWO WHEELS OK: %d checks, 20/60/144 Hz, worst hip %.2f mm, palm %.2f mm, board %.2f mm, ground %.2f mm (sink %.2f mm), jumps hip/hand/foot %.1f/%.1f/%.1f mm" % [
			checks,
			worst_hip * 1000.0, worst_palm * 1000.0, worst_board * 1000.0,
			worst_ground * 1000.0, worst_sink * 1000.0,
			worst_jump_hip * 1000.0, worst_jump_hand * 1000.0, worst_jump_foot * 1000.0,
		])
	quit(int(failed))


func test_context(tag: String, bike_dir: String, sheet: Dictionary, hz: int, sloped: bool, scale_f: float) -> void:
	var dt := 1.0 / float(hz)
	var floor_cb := func(at: Vector3) -> float:
		if not sloped: return 0.0
		return 0.35 + at.x * 0.05 - at.z * 0.04

	var bike := Car.new()
	root.add_child(bike)
	bike.open(bike_dir, {"probe": false})
	var start_pos := Vector3(1.5 if sloped else 0.0, floor_cb.call(Vector3(1.5 if sloped else 0.0, 0, 0)), -1.0)
	var yaw := -0.4 if sloped else 0.35
	bike.global_transform = Transform3D(Basis(Vector3.UP, yaw), start_pos)
	bike.put(0.0)

	var p := _make_person(root, scale_f, floor_cb)
	var m := Measure.new(p.skeleton)
	var astride := Astride.new(bike, p)
	astride.use_physics = false
	astride.floor_at = floor_cb

	var foot_side: float = float(sheet.rider.stand.side)
	var foot_idx := 0 if foot_side < 0.0 else 1
	var other_idx := 1 - foot_idx
	var mount_side := -1.0 if not sloped else 1.0

	# 1) Mount from standing beside the bike.
	check(astride.mount(mount_side), "%s %dHz: mount refused" % [tag, hz])
	p.step(dt)
	var prev := _points_snapshot(p, m)
	var guard := 0
	while not astride.seated() and guard < hz * 3:
		bike.move(dt, 0.0, 0.0)
		astride.step(dt)
		var now := _points_snapshot(p, m)
		_record_jumps(prev, now, dt, 0.0, "%s %dHz mount" % [tag, hz])
		prev = now
		guard += 1
	check(astride.seated(), "%s %dHz: did not finish mounting" % [tag, hz])

	# 2) Standing on the bike: chosen foot must be on the real ground without sinking!
	for _i in roundi(0.6 * hz):
		bike.move(dt, 0.0, 0.15 * foot_side)
		astride.step(dt)
		var now := _points_snapshot(p, m)
		_record_jumps(prev, now, dt, 0.0, "%s %dHz stand" % [tag, hz])
		prev = now
	check(astride.foot_down_share() > 0.99, "%s %dHz: foot did not lower when stopped (%.2f)" % [tag, hz, astride.foot_down_share()])
	var gap := _sole_clearance(p, foot_idx, floor_cb)
	worst_ground = maxf(worst_ground, absf(gap))
	worst_sink = maxf(worst_sink, maxf(0.0, -gap))
	check(gap >= -0.0005 and gap < 0.012, "%s %dHz: standing sole clearance %.2f mm" % [tag, hz, gap * 1000])
	# Other foot remains on the board/peg while stopped!
	var at_body := bike.global_transform * bike.springs.body()
	var other_side := -foot_side
	var other_peg := at_body * Vector3(other_side * float(sheet.rider.feet[0]), float(sheet.rider.feet[1]), float(sheet.rider.feet[2]))
	var other_foot := _bone(p.skeleton, "LeftFoot" if other_idx == 0 else "RightFoot")
	check(other_foot.distance_to(other_peg) < 0.012, "%s %dHz: peg foot off by %.2f mm" % [tag, hz, other_foot.distance_to(other_peg) * 1000])

	# 3) Accelerate, ride with leaning and steered fork -> foot lifts smoothly onto board/peg; hands follow grips!
	var pos := start_pos
	var spd := 0.0
	var cur_lean := 0.0
	var cur_steer := 0.0
	for tick in roundi(2.2 * hz):
		var t := float(tick) * dt
		spd = move_toward(spd, 6.0, dt * 4.5)
		cur_steer = 0.42 * sin(t * 2.2)
		cur_lean = 0.18 * sin(t * 2.2)
		yaw += cur_steer * dt * 0.6
		pos += Basis(Vector3.UP, yaw) * Vector3.FORWARD * spd * dt
		pos.y = floor_cb.call(pos)
		bike.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, cur_lean), pos)
		bike.move(dt, spd, cur_steer)
		astride.step(dt)
		var now := _points_snapshot(p, m)
		_record_jumps(prev, now, dt, spd + 1.5, "%s %dHz ride" % [tag, hz])
		prev = now
		# Check contacts once riding at speed with foot fully up.
		if t > 1.0:
			check(astride.foot_down_share() < 0.01, "%s %dHz: foot stayed down at %.1f m/s" % [tag, hz, spd])
			var body_x := bike.global_transform * bike.springs.body()
			var fork: Dictionary = bike._fork()
			var bars := Car.about(Vector3(fork.pivot[0], fork.pivot[1], fork.pivot[2]), Vector3(fork.axis[0], fork.axis[1], fork.axis[2]), bike.bar_angle(fork))
			var exp_hip := body_x * Vector3(sheet.rider.hip[0], float(sheet.rider.hip[1]) + 0.02, sheet.rider.hip[2])
			var hip_err := _bone(p.skeleton, "Hips").distance_to(exp_hip)
			worst_hip = maxf(worst_hip, hip_err)
			check(hip_err < 0.005, "%s %dHz: hip error %.2f mm" % [tag, hz, hip_err * 1000])
			for s: float in [-1.0, 1.0]:
				var sname := "left" if s < 0.0 else "right"
				var bname := "LeftFoot" if s < 0.0 else "RightFoot"
				var grip_w := body_x * (bars * Vector3(s * float(sheet.rider.grips[0]), float(sheet.rider.grips[1]), float(sheet.rider.grips[2])))
				var palm_w := p.skeleton.global_transform * m.palm_at(sname)
				var p_err := palm_w.distance_to(grip_w)
				worst_palm = maxf(worst_palm, p_err)
				check(p_err < 0.012, "%s %dHz %s palm missed grip by %.2f mm" % [tag, hz, sname, p_err * 1000])
				# Board/peg contact: sole sits on the board surface (sheet.feet - sole_drop).
				var ankle_w := body_x * Vector3(s * float(sheet.rider.feet[0]), float(sheet.rider.feet[1]), float(sheet.rider.feet[2]))
				var b_err := _bone(p.skeleton, bname).distance_to(ankle_w)
				worst_board = maxf(worst_board, b_err)
				check(b_err < 0.012, "%s %dHz %s foot missed board by %.2f mm" % [tag, hz, sname, b_err * 1000])

	# 4) Decelerate to a stop -> bike rights itself smoothly and foot comes back down to real ground!
	for tick in roundi(1.8 * hz):
		spd = move_toward(spd, 0.0, dt * 6.0)
		cur_lean = move_toward(cur_lean, 0.0, dt * 0.8)
		cur_steer = move_toward(cur_steer, 0.0, dt * 1.5)
		pos += Basis(Vector3.UP, yaw) * Vector3.FORWARD * spd * dt
		pos.y = floor_cb.call(pos)
		bike.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, cur_lean), pos)
		bike.move(dt, spd, cur_steer)
		astride.step(dt)
		var now := _points_snapshot(p, m)
		_record_jumps(prev, now, dt, spd + 0.5, "%s %dHz stop" % [tag, hz])
		prev = now
	check(astride.foot_down_share() > 0.99, "%s %dHz: foot did not return to road on stop" % [tag, hz])
	var stop_gap := _sole_clearance(p, foot_idx, floor_cb)
	worst_ground = maxf(worst_ground, absf(stop_gap))
	worst_sink = maxf(worst_sink, maxf(0.0, -stop_gap))
	check(stop_gap >= -0.0005 and stop_gap < 0.012, "%s %dHz: stopped sole clearance %.2f mm" % [tag, hz, stop_gap * 1000])

	# 5) Dismount smoothly to standing beside the bike.
	check(astride.dismount(mount_side), "%s %dHz: dismount refused" % [tag, hz])
	guard = 0
	while astride.active() and guard < hz * 3:
		bike.move(dt, 0.0, 0.0)
		astride.step(dt)
		var now := _points_snapshot(p, m)
		_record_jumps(prev, now, dt, 0.0, "%s %dHz dismount" % [tag, hz])
		prev = now
		guard += 1
	check(not astride.active() and not p.seat.is_valid(), "%s %dHz: still seated after dismount" % [tag, hz])
	var land_gy: float = floor_cb.call(p.global_position)
	check(absf(p.global_position.y - land_gy) < 0.015, "%s %dHz: did not land on real ground (y=%.3f vs %.3f)" % [tag, hz, p.global_position.y, land_gy])

	p.free()
	bike.free()


func test_light_street_copy() -> void:
	var dt := 1.0 / 60.0
	var floor_cb := func(_at: Vector3) -> float: return 0.5
	var p := _make_person(root, 1.0, floor_cb)
	var m := Measure.new(p.skeleton)
	var astride := Astride.new(null, p, false, SCOOTER_SHEET)
	astride.use_physics = false
	astride.floor_at = floor_cb
	var at := Transform3D(Basis(Vector3.UP, 1.1), Vector3(3.0, 0.5, -2.0))
	astride.set_frame(at, 5.0)
	check(astride.sit_now(false), "light copy: sit_now failed")
	for _i in 20:
		at.origin += Basis(Vector3.UP, 1.1) * Vector3.FORWARD * 5.0 * dt
		astride.set_frame(at, 5.0)
		astride.step(dt)
	for s: float in [-1.0, 1.0]:
		var sname := "left" if s < 0.0 else "right"
		var grip := at * Vector3(s * float(SCOOTER_SHEET.rider.grips[0]), float(SCOOTER_SHEET.rider.grips[1]), float(SCOOTER_SHEET.rider.grips[2]))
		var palm := p.skeleton.global_transform * m.palm_at(sname)
		check(palm.distance_to(grip) < 0.012, "light copy %s palm err %.2f mm" % [sname, palm.distance_to(grip) * 1000])
	# Slow light copy puts left foot down on ground.
	astride.set_frame(at, 0.0)
	for _i in 40: astride.step(dt)
	var gap := _sole_clearance(p, 0, floor_cb)
	check(astride.foot_down_share() > 0.99 and gap >= -0.0005 and gap < 0.012, "light copy foot down gap %.2f mm" % (gap * 1000))
	astride.give_back()
	check(not astride.active() and not p.seat.is_valid(), "light copy give_back did not release")
	p.free()


func test_passengers(scooter_dir: String, moto_dir: String) -> void:
	var dt := 1.0 / 60.0
	var floor_cb := func(_at: Vector3) -> float: return 0.0
	# 1) Scooter pillion: hands cupped at rider's hips, neither foot drops when stopped.
	var sc := Car.new()
	root.add_child(sc)
	sc.open(scooter_dir, {"probe": false})
	sc.put(0.0)
	var p1 := _make_person(root, 1.0, floor_cb)
	var m1 := Measure.new(p1.skeleton)
	var pass1 := Astride.new(sc, p1, true)
	pass1.use_physics = false
	check(pass1.sit_now(true), "scooter pillion sit_now")
	for _i in 20:
		sc.move(dt, 0.0, 0.4)
		pass1.step(dt)
	check(pass1.foot_down_share() == 0.0, "pillion lowered foot on road")
	for s: float in [-1.0, 1.0]:
		var sname := "left" if s < 0.0 else "right"
		var want := sc.global_transform * sc.springs.body() * Vector3(s * float(SCOOTER_SHEET.pillion.hands[0]), float(SCOOTER_SHEET.pillion.hands[1]), float(SCOOTER_SHEET.pillion.hands[2]))
		var palm := p1.skeleton.global_transform * m1.palm_at(sname)
		check(palm.distance_to(want) < 0.012, "scooter pillion %s palm %.2f mm" % [sname, palm.distance_to(want) * 1000])
	check(pass1.pose().hand_shape == "cup", "scooter pillion hand shape not cup")
	p1.free()
	sc.free()

	# 2) Tall motorcycle pillion with grab rail: refuses mount while moving, mounts when stopped, hands close round grab rail.
	var mo := Car.new()
	root.add_child(mo)
	mo.open(moto_dir, {"probe": false})
	mo.put(4.0)
	var p2 := _make_person(root, 1.0, floor_cb)
	var m2 := Measure.new(p2.skeleton)
	var pass2 := Astride.new(mo, p2, true)
	pass2.use_physics = false
	check(not pass2.mount(1.0), "moto pillion should refuse mounting at 4 m/s")
	mo.put(0.0)
	check(pass2.mount(1.0), "moto pillion mount")
	for _i in 80:
		mo.move(dt, 0.0, 0.5)
		pass2.step(dt)
	check(pass2.seated(), "moto pillion did not seat")
	mo.move(dt, 5.0, 0.5)
	pass2.step(dt)
	var pose2 := pass2.pose()
	check(pose2.hand_shape == "grip", "grab-rail pillion hand shape not grip")
	for s: float in [-1.0, 1.0]:
		var sname := "left" if s < 0.0 else "right"
		var rail_at: Array = MOTO_SHEET.pillion.rail.at
		var want := mo.global_transform * mo.springs.body() * Vector3(s * float(rail_at[0]), float(rail_at[1]), float(rail_at[2]))
		var palm := p2.skeleton.global_transform * m2.palm_at(sname)
		check(palm.distance_to(want) < 0.012, "moto pillion %s grab rail %.2f mm" % [sname, palm.distance_to(want) * 1000])
	p2.free()
	mo.free()


func test_short_rider_tiptoe(scooter_dir: String, moto_dir: String) -> void:
	var dt := 1.0 / 60.0
	var floor_cb := func(_at: Vector3) -> float: return 0.0
	for row: Array in [[scooter_dir, 0.90, 0, "short_on_scooter"], [moto_dir, 0.98, 1, "rider_on_tall_moto"]]:
		var bike := Car.new()
		root.add_child(bike)
		bike.open(String(row[0]), {"probe": false})
		bike.put(0.0)
		var p := _make_person(root, float(row[1]), floor_cb)
		var astride := Astride.new(bike, p)
		astride.use_physics = false
		astride.floor_at = floor_cb
		check(astride.sit_now(true), "%s: sit_now failed" % row[3])
		for _i in 20:
			bike.move(dt, 0.0, 0.0)
			astride.step(dt)
		var idx: int = int(row[2])
		var leg: Feet.Leg = p.feet.legs[idx]
		var sole_pts := p.feet.sole(idx)
		var heel_y := sole_pts[0].y
		var ball_y := sole_pts[1].y
		var tip_y := sole_pts[2].y
		var toe_clear := _sole_clearance(p, idx, floor_cb)
		var hip_w := _bone(p.skeleton, "LeftUpperLeg" if idx == 0 else "RightUpperLeg")
		var ankle_w := _bone(p.skeleton, "LeftFoot" if idx == 0 else "RightFoot")
		var reach_ratio := hip_w.distance_to(ankle_w) / (leg.upper + leg.lower)
		check(toe_clear >= -0.001 and toe_clear <= 0.005, "%s: toes missed road (clear=%.2f mm, ball=%.2f tip=%.2f)" % [row[3], toe_clear * 1000.0, ball_y * 1000.0, tip_y * 1000.0])
		check(reach_ratio < 0.9965, "%s: leg stretched (ratio=%.5f)" % [row[3], reach_ratio])
		check(heel_y > minf(ball_y, tip_y) + 0.020, "%s: heel not raised (heel=%.1f mm vs ball=%.1f mm)" % [row[3], heel_y * 1000.0, ball_y * 1000.0])
		astride.give_back()
		p.free()
		bike.free()


func test_interruptions_and_upper_hand(scooter_dir: String) -> void:
	var dt := 1.0 / 60.0
	var floor_cb := func(_at: Vector3) -> float: return 0.2
	var bike := Car.new()
	root.add_child(bike)
	bike.open(scooter_dir, {"probe": false})
	bike.global_transform = Transform3D(Basis(Vector3.UP, 0.25), Vector3(0.0, 0.2, 0.0))
	bike.put(0.0)
	var p := _make_person(root, 1.0, floor_cb)
	var m := Measure.new(p.skeleton)
	var astride := Astride.new(bike, p)
	astride.use_physics = false
	astride.floor_at = floor_cb

	# 1) Mid-mount cancel at k = 0.20 and k = 0.55 without jump.
	for stop_k: float in [0.20, 0.55]:
		check(astride.mount(-1.0), "cancel k=%.2f mount" % stop_k)
		p.step(dt)
		var prev := _points_snapshot(p, m)
		while astride.progress < stop_k and astride.state == Astride.MOUNTING:
			astride.step(dt)
			var now := _points_snapshot(p, m)
			_record_jumps(prev, now, dt, 0.0, "cancel up k=%.2f" % stop_k)
			prev = now
		check(astride.dismount(), "cancel k=%.2f dismount" % stop_k)
		var guard := 0
		while astride.active() and guard < 240:
			astride.step(dt)
			var now := _points_snapshot(p, m)
			_record_jumps(prev, now, dt, 0.0, "cancel down k=%.2f" % stop_k)
			prev = now
			guard += 1
		check(not astride.active() and not p.seat.is_valid(), "cancel k=%.2f stuck" % stop_k)

	# 2) Mid-dismount reversal back onto the bike without jump.
	astride.mount(-1.0)
	for _i in 80: astride.step(dt)
	check(astride.seated(), "reverse test: not seated")
	astride.dismount(-1.0)
	var prev := _points_snapshot(p, m)
	for _i in 20:
		astride.step(dt)
		var now := _points_snapshot(p, m)
		_record_jumps(prev, now, dt, 0.0, "reverse off")
		prev = now
	check(astride.mount(-1.0), "reverse back onto bike refused")
	var guard := 0
	while not astride.seated() and guard < 180:
		astride.step(dt)
		var now := _points_snapshot(p, m)
		_record_jumps(prev, now, dt, 0.0, "reverse on")
		prev = now
		guard += 1
	check(astride.seated(), "reverse back onto bike did not finish")

	# 3) Boxed-in dismount: preferred left side blocked -> picks right side; both sides blocked -> picks behind/fallback.
	var blocked_left := func(at: Vector3) -> bool:
		var loc := bike.global_transform.affine_inverse() * at
		return loc.x > -0.2
	astride.spot_clear = blocked_left
	astride.dismount(-1.0)
	for _i in 90: astride.step(dt)
	check(not astride.active(), "boxed left: stuck")
	var landed_loc := bike.global_transform.affine_inverse() * p.global_position
	check(landed_loc.x > 0.2, "boxed left: stepped into blocked side %s" % landed_loc)

	# Both sides blocked -> steps clear behind/ahead.
	astride.spot_clear = func(at: Vector3) -> bool:
		var loc := bike.global_transform.affine_inverse() * at
		return absf(loc.x) < 0.25 and absf(loc.z) > 1.0
	astride.mount(1.0)
	for _i in 80: astride.step(dt)
	astride.dismount(1.0)
	for _i in 90: astride.step(dt)
	check(not astride.active() and absf((bike.global_transform.affine_inverse() * p.global_position).z) > 1.0, "boxed both: did not use end fallback")
	astride.spot_clear = Callable()

	# 4) Thrown off via real streets/ride.gd `fell(at, kick)` signal AND direct `eject(at, kick)`.
	var ride := Ride.new()
	root.add_child(ride)
	var orig_car: Variant = ride.car
	ride.car = bike
	ride.folder = scooter_dir
	ride.bike = true
	ride.seated = true
	var astride_ride := Astride.new(ride, p)
	astride_ride.use_physics = false
	astride_ride.floor_at = floor_cb
	check(astride_ride.sit_now(false), "ride.fell: sit_now failed")
	astride_ride.step(dt)
	var thrown_log := []
	astride_ride.thrown.connect(func(at: Vector3, kick: Vector3): thrown_log.append([at, kick]))
	ride.seated = false
	ride.fell.emit(Vector3(1.0, 1.4, -2.0), Vector3(0.0, 2.0, -8.0))
	p.step(dt)
	check(not astride_ride.active() and not p.seat.is_valid(), "ride.fell: person still bound")
	check(thrown_log.size() == 1 and absf(p.global_position.y - 0.2) < 0.015, "ride.fell: not on ground (y=%.3f)" % p.global_position.y)
	ride.car = orig_car
	ride.free()

	astride.sit_now(false)
	astride.step(dt)
	var direct_log := []
	astride.thrown.connect(func(at: Vector3, kick: Vector3): direct_log.append([at, kick]))
	astride.eject(Vector3(1.0, 1.4, -2.0), Vector3(0.0, 2.0, -8.0))
	p.step(dt)
	check(not astride.active() and not p.seat.is_valid(), "eject: person still bound")
	check(direct_log.size() == 1 and absf(p.global_position.y - 0.2) < 0.015, "eject: not on ground (y=%.3f)" % p.global_position.y)

	# 5) Bike freed mid-ride -> person freed on ground without error.
	astride.sit_now(false)
	astride.step(dt)
	bike.free()
	astride.step(dt)
	check(not astride.active() and not p.seat.is_valid(), "bike freed: person stuck")

	# 6) Person freed mid-ride -> astride releases cleanly.
	var bike2 := Car.new()
	root.add_child(bike2)
	bike2.open(scooter_dir, {"probe": false})
	var astride2 := Astride.new(bike2, p)
	astride2.use_physics = false
	astride2.sit_now(false)
	astride2.step(dt)
	p.free()
	check(not astride2.active(), "person freed: astride stayed active")
	bike2.free()


func test_helmet_and_hair_shader(scooter_dir: String) -> void:
	var dt := 1.0 / 60.0
	var bike := Car.new()
	root.add_child(bike)
	bike.open(scooter_dir, {"probe": false})
	var p := _make_person(root, 1.0, func(_at: Vector3) -> float: return 0.0)
	# Attach a hair mesh using person.gd's card hair shader so we verify `covered` & `shell` uniforms.
	var hair_mat := PersonShader.material(true, {}, Vector4.ZERO)
	hair_mat.set_shader_parameter("grown", true)
	var hair_mesh := MeshInstance3D.new()
	hair_mesh.name = "HairCards"
	hair_mesh.mesh = BoxMesh.new()
	hair_mesh.material_override = hair_mat
	p.skeleton.add_child(hair_mesh)

	var astride := Astride.new(bike, p)
	astride.use_physics = false
	astride.sit_now(true)
	astride.set_helmet(Color("e0b93c"))
	astride.step(dt)
	check(astride.helmet_node() != null and astride.helmet_node().is_inside_tree(), "procedural helmet not attached")
	var cov: Variant = hair_mat.get_shader_parameter("covered")
	check(cov != null and is_equal_approx(float(cov), 1.0), "hair shader covered != 1.0 (got %s)" % [cov])
	var sh: Variant = hair_mat.get_shader_parameter("shell")
	check(sh is Transform3D and sh != Transform3D.IDENTITY and (sh as Transform3D).basis.determinant() > 1.0, "hair shader shell not set properly")

	# Remove helmet -> covered resets to 0.
	astride.set_helmet(null)
	check(astride.helmet_node() == null, "helmet not removed")
	var cov_off: Variant = hair_mat.get_shader_parameter("covered")
	check(cov_off != null and is_equal_approx(float(cov_off), 0.0), "hair shader covered not cleared (got %s)" % [cov_off])

	# Game-supplied custom Node3D helmet: attached without taking ownership, detached cleanly on removal.
	var custom := Node3D.new()
	custom.name = "GameHelmet"
	astride.set_helmet(custom)
	astride.step(dt)
	check(astride.helmet_node() == custom and custom.is_inside_tree(), "custom helmet not attached")
	astride.set_helmet(null)
	check(is_instance_valid(custom) and custom.get_parent() == null, "custom helmet freed instead of detached")
	custom.free()
	astride.give_back()
	p.free()
	bike.free()


func test_bare_actor_borrow(scooter_dir: String) -> void:
	var dt := 1.0 / 60.0
	var bike := Car.new()
	root.add_child(bike)
	bike.open(scooter_dir, {"probe": false})
	var book := Fixture.new(1.0)
	var actor := book.person({"like": "guest"})
	root.add_child(actor)
	var astride := Astride.new(bike, actor)
	astride.use_physics = false
	astride.floor_at = func(_at: Vector3) -> float: return 0.0
	check(astride.sit_now(true), "bare actor sit_now failed")
	for _i in 15:
		bike.move(dt, 0.0, 0.2)
		astride.step(dt)
	check(astride.seated(), "bare actor not seated")
	astride.give_back()
	check(is_instance_valid(actor) and actor.get_parent() == root, "bare actor not restored to parent")
	actor.free()
	bike.free()


func test_real_stock_bike() -> void:
	if not FileAccess.file_exists("res://assets/bikes/vinfast_evo200/sheet.json"):
		check(false, "missing stock vinfast_evo200 sheet for the fork and grip test")
		return
	var dt := 1.0 / 60.0
	var bike := Car.new()
	root.add_child(bike)
	bike.open("res://assets/bikes/vinfast_evo200", {"probe": false})
	var p := _make_person(root, 1.0, func(_at: Vector3) -> float: return 0.0)
	var m := Measure.new(p.skeleton)
	var astride := Astride.new(bike, p)
	astride.use_physics = false
	astride.sit_now(false)
	for tick in 30:
		bike.move(dt, 5.0, 0.35 * sin(tick * 0.2))
		astride.step(dt)
	var body_x := bike.global_transform * bike.springs.body()
	var fork: Dictionary = bike._fork()
	var bars := Car.about(Vector3(fork.pivot[0], fork.pivot[1], fork.pivot[2]), Vector3(fork.axis[0], fork.axis[1], fork.axis[2]), bike.bar_angle(fork))
	for s: float in [-1.0, 1.0]:
		var sname := "left" if s < 0.0 else "right"
		var grip := body_x * (bars * Vector3(s * float(bike.sheet.rider.grips[0]), float(bike.sheet.rider.grips[1]), float(bike.sheet.rider.grips[2])))
		var palm := p.skeleton.global_transform * m.palm_at(sname)
		check(palm.distance_to(grip) < 0.012, "vinfast_evo200 %s palm %.2f mm" % [sname, palm.distance_to(grip) * 1000])
	astride.give_back()
	p.free()
	bike.free()
