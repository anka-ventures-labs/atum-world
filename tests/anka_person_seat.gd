extends SceneTree
# Both invented bodies, a sprung machine and a high saddle, on a raised and turned parent.
const Fixture := preload("person_fixture.gd")
const Person := Fixture.Controller
const Seat := preload("res://addons/anka_world/people/seat.gd")
const Measure := preload("anka_person_contacts.gd").BoneMeasure
const HALF := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
const SHEET := {"hip": [0, 0.78, 0.10], "feet": [0.14, 0.39, -0.12], "hands": [0.24, 1.06, -0.2],
	"grips": [0.23, 1.06, -0.25], "bar": [1, 0, 0.15], "knees": 0.26, "lean": 8}
const PIVOT := Vector3(0, 1.04, -0.28)

var failed := false
var worst := Vector3.ZERO
var calls := 0


class Machine extends Node3D:
	var springs := Transform3D.IDENTITY
	var bars := Transform3D.IDENTITY
	var tall := false
	var asked := 0
	var w := 1.0
	var empty := false

	func pose() -> Dictionary:
		asked += 1
		if empty: return {}
		var at := global_transform * springs
		var r: Dictionary
		if tall:
			# A different host supplies wrist joints directly. The poles stay in the figure.
			r = {"hip": at * Vector3(0, 1.26, 0), "ahead": at.basis.get_euler().y,
				"slope": Basis(Vector3.UP, -at.basis.get_euler().y) * at.basis,
				"turn": 0.13, "lean": 0.17, "twist": 0.12, "nod": -0.1,
				"L": at * Vector3(-0.16, 1.54, -0.28), "R": at * Vector3(0.16, 1.54, -0.28),
				"lf": at * Vector3(-0.21, 0.74, -0.06), "rf": at * Vector3(0.21, 0.74, -0.06),
				"le": Vector3(0.55, -1, -0.55), "re": Vector3(-0.55, -1, -0.55),
				"lk": Vector3(0.62, 0.2, 1), "rk": Vector3(-0.62, 0.2, 1)}
		else: r = Seat.pose(SHEET, at, bars)
		r.w = w
		return r


func check(ok: bool, what: String) -> void:
	if ok: return
	failed = true
	push_error(what)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var room := Node3D.new()
	room.transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(2, 1.4, -3))
	root.add_child(room)
	for size: float in Fixture.SIZES:
		var book := Fixture.new(size)
		for tall: bool in [false, true]: await ride(room, book, tall)
		for hz: int in [20, 60, 144]: blend(room, book, hz)
	room.free()
	if not failed: print("ANKA PERSON SEAT OK: both sizes, 20/60/144 Hz. Worst hip, hand and ankle (mm) ", worst * 1000)
	quit(int(failed))


func ground(_at: Vector3) -> float:
	calls += 1
	return 1.4


func bone(rig: Skeleton3D, id: String) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(id)).origin


func snapshot(rig: Skeleton3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in rig.get_bone_count(): out.append(rig.global_transform * rig.get_bone_global_pose(i))
	return out


func ride(room: Node3D, book: Fixture, tall: bool) -> void:
	var p := Person.new()
	var machine := Machine.new()
	room.add_child(p)
	room.add_child(machine)
	machine.tall = tall
	p.setup(book.figure({"like": "guest"}), book.body.clips, ground)
	var rig := p.skeleton
	var m := Measure.new(rig)
	var dt := 1.0 / 60.0
	p.step(dt)
	p.seat = machine.pose
	calls = 0
	var miss := Vector3.ZERO
	var bank := 1.0
	for tick in 121:
		var t := tick / 120.0
		machine.transform = Transform3D(Basis(Vector3.UP, t) * Basis(Vector3.BACK, 0.3), Vector3(0, 0, -5 * t))
		machine.springs = Transform3D(Basis(Vector3.RIGHT, 0.04 * cos(t * TAU)), Vector3.UP * (0.03 + 0.02 * sin(t * TAU)))
		var fork := Basis(Vector3(0, 1, 0.22).normalized(), lerpf(-0.7, 0.7, t))
		machine.bars = Transform3D(fork, PIVOT - fork * PIVOT)
		p.position = machine.position
		p.rotation.y = t
		var host := p.global_transform
		p.step(dt)
		check(host == p.global_transform and machine.asked == tick + 1, "Moved host or wrong number of seat calls")
		var at := machine.global_transform * machine.springs
		var hip := at * (Vector3(0, 1.26, 0) if tall else Vector3(0, 0.8, 0.1))
		bank = minf(bank, rig.global_basis.y.dot(at.basis.y))
		miss.x = maxf(miss.x, hip.distance_to(bone(rig, "Hips")))
		for sign_: float in [-1.0, 1.0]:
			var side := "Left" if sign_ < 0 else "Right"
			var ankle := at * (Vector3(sign_ * 0.21, 0.74, -0.06) if tall else Vector3(sign_ * 0.14, 0.39, -0.12))
			var hand := at * (Vector3(sign_ * 0.16, 1.54, -0.28) if tall else PIVOT + fork * (Vector3(sign_ * 0.23, 1.06, -0.25) - PIVOT))
			var got := bone(rig, side + "Hand") if tall else rig.global_transform * m.palm_at(side.to_lower())
			miss.y = maxf(miss.y, hand.distance_to(got))
			miss.z = maxf(miss.z, ankle.distance_to(bone(rig, side + "Foot")))
	check(miss.x < 0.005 and miss.y < 0.01 and miss.z < 0.01, "Tall %s hip, hand and ankle errors (mm) %s" % [tall, miss * 1000])
	check(bank > 0.9999, "Body lost the bank, dot %.6f" % bank)
	worst = worst.max(miss)
	check(calls == 0, "Planted on the road %d times while seated" % calls)
	var final := snapshot(rig)
	await rig.skeleton_updated
	check(snapshot(rig) == final, "Bones changed after step")
	await process_frame
	# A performance can take over a posed hand, but cannot defeat wrist limits.
	var performed := [0]
	p.perform = func(elapsed: float):
		performed[0] += 1
		check(elapsed == dt and bone(rig, "Hips").y > 2.0, "Performance before the seat")
		rig.set_bone_pose_rotation(rig.find_bone("RightHand"), Quaternion(Vector3.RIGHT, 1.9))
	p.step(dt)
	var angles := m.wrist_angles("right")
	check(performed[0] == 1 and angles.flex < 69 and angles.side < 31 and angles.twist < 43, "Performance or wrist limit failed %s" % angles)
	p.perform = Callable()
	machine.empty = true
	p.step(dt)
	standing(p)
	machine.empty = false
	p.step(dt)
	machine.free()
	p.step(dt)
	standing(p)
	p.seat = Callable()
	m.begin()
	for tick in 120:
		p.position -= p.basis.z * dt * 1.2
		p.step(dt)
		m.frame(ground)
	check(m.steps >= 3 and m.lift.min() > 0.04 and m.slid < 0.005, "After loan %d steps, %.3f mm slide" % [m.steps, m.slid * 1000])
	p.free()


func standing(p: Person) -> void:
	var m := Measure.new(p.skeleton)
	m.frame(ground)
	check(m.steps == 2 and m.deep < 0.001 and p.figure.transform.is_equal_approx(HALF), "Did not return to both feet at H")


func blend(room: Node3D, book: Fixture, hz: int) -> void:
	var p := Person.new()
	var machine := Machine.new()
	room.add_child(p)
	room.add_child(machine)
	p.setup(book.figure({"like": "guest"}), book.body.clips, ground)
	machine.rotation.z = 0.3
	var dt := 1.0 / hz
	p.step(dt)
	var start := bone(p.skeleton, "Hips")
	var end := machine.global_transform * Vector3(0, 0.8, 0.1)
	p.seat = machine.pose
	var jump := 0.0
	var hip_error := 0.0
	var before := snapshot(p.skeleton)
	for top: float in [0.5, 1.0]:
		for tick in roundi(2 * top * hz) + 1:
			machine.w = top - absf(top - tick * dt)
			p.step(dt)
			var now := snapshot(p.skeleton)
			for i in now.size(): jump = maxf(jump, before[i].origin.distance_to(now[i].origin))
			before = now
			var hip := bone(p.skeleton, "Hips")
			hip_error = maxf(hip_error, hip.distance_to(start.lerp(end, machine.w)))
		standing(p)
	check(hip_error < 0.001, "Hip blend missed by %.3f mm" % (hip_error * 1000))
	check(jump < 3.0 * dt, "Seat jumped %.4f m at %d Hz" % [jump, hz])
	# A sheet without bars puts cupped hands on the person in front.
	var passenger := SHEET.duplicate()
	passenger.erase("grips")
	p.seat = Seat.pose.bind(passenger, machine.global_transform)
	p.step(dt)
	var m := Measure.new(p.skeleton)
	for side in ["left", "right"]:
		var palm := p.skeleton.global_transform * m.palm_at(side)
		var want := machine.global_transform * Vector3(-0.24 if side == "left" else 0.24, 1.06, -0.2)
		check(palm.distance_to(want) < 0.01, "Passenger palm missed %.3f mm" % (palm.distance_to(want) * 1000))
	p.seat = Callable()
	p.step(dt)
	standing(p)
	machine.free()
	p.free()
