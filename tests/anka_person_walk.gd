extends SceneTree
# One host tick, read from the skinned shoes, bones and a real hand attachment.
const Fixture := preload("person_fixture.gd")
const Person := Fixture.Controller
const Measure := preload("anka_person_contacts.gd").BoneMeasure
const Gestures := preload("res://addons/anka_world/gestures/play.gd")
const Face := preload("res://addons/anka_world/people/face.gd")
const Words := preload("res://addons/anka_world/people/words.gd")
const SPEED := 1.2
const LOOK := {"like": "guest"}

var failed := false
var slide := 0.0
var jump := 0.0
var settling := 0.0
var error := 0.0


func check(ok: bool, what: String) -> void:
	if ok: return
	failed = true
	push_error(what)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	Gestures.add({"test_bow": {"keys": [[0.0, {}], [0.3, {"lean": 0.25}], [0.7, {}]]}})
	var room := Node3D.new()
	room.position = Vector3(1, 1.4, -2)
	room.rotation.y = 0.7
	root.add_child(room)
	for size: float in Fixture.SIZES:
		var book := Fixture.new(size)
		check(book.figure({"body": "missing"}) == null, "Missing body produced a figure")
		for hz: int in [20, 60, 144]:
			for grade: float in [0.0, 0.04]:
				walk(room, book, hz, grade)
			handoff(room, book, hz)
			await acting(room, book, hz)
	room.free()
	if not failed:
		print("ANKA PERSON WALK OK: both sizes, 20/60/144 Hz, flat and slope. Max slide %.3f mm (%.3f mm while joining), handoff %.3f mm, palm %.3f mm" % [slide * 1000, settling * 1000, jump * 1000, error * 1000])
	quit(int(failed))


func bone(rig: Skeleton3D, id: String) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(id)).origin


func walk(room: Node3D, book: Fixture, hz: int, grade: float) -> void:
	var p := Person.new()
	room.add_child(p)
	var ground := func(at: Vector3) -> float: return room.position.y - room.to_local(at).z * grade
	p.setup(book.figure(LOOK), book.body.clips, ground)
	var dt := 1.0 / hz
	var rig := p.skeleton
	var m := Measure.new(rig)
	p.step(dt)
	check(p.player.current_animation == "Idle", "Standing did not idle")
	var went := 0.0
	var last := 0.0
	var bend := 0.0
	var facing := 1.0
	var ahead := -p.global_basis.z
	var start := p.global_position
	var from := bone(rig, "LeftFoot")
	for tick in 10 * hz:
		p.position = Vector3(0, grade, -1) * (SPEED * dt * (tick + 1))
		p.step(dt)
		if tick == 0: check(p.player.current_animation == "Walk", "First move missed at %d Hz" % hz)
		var phase := p.player.current_animation_position / p.player.current_animation_length
		if tick: went += wrapf(phase - last, -0.5, 0.5)
		last = phase
		m.frame(ground)
		bend = maxf(bend, rig.get_bone_global_pose(rig.find_bone("UpperChest")).basis.z.angle_to(Vector3.BACK))
		for side in ["Left", "Right"]:
			var toe := bone(rig, side + "Toes") - bone(rig, side + "Foot")
			facing = minf(facing, toe.normalized().dot(ahead))
	var distance := (p.global_position - start).dot(ahead)
	var stride: float = book.body.about.clips.Walk.stride
	check(absf(distance - 12.0) < 0.001 and absf(went * stride - distance) < 0.05 * distance,
		"%d Hz walked %.3f m in %.3f strides" % [hz, distance, went])
	check(facing > 0.9 and (bone(rig, "LeftFoot") - from).dot(ahead) > 11.0, "Wrong foot direction %.4f" % facing)
	check(bend > 0.005 and bend < 0.011, "Breath bent the back %.5f rad" % bend)
	check(m.steps >= 19 and m.steps <= 22 and m.lift.min() > 0.04, "Missing strides %d or lift %s" % [m.steps, m.lift])
	check(m.deep <= 0.001 and m.slid < 0.005, "Bearing sole sank %.5f or slid %.5f m" % [m.deep, m.slid])
	slide = maxf(slide, m.slid)
	p.position.x += 3.0
	p.step(dt)
	check(p.player.current_animation == "Idle", "Walked through a jump")
	p.position.z += 0.45
	p.reset()
	p.step(dt)
	check(p.player.current_animation == "Idle", "Walked through a short cut")
	for tick in hz:
		p.position.z += SPEED * dt
		p.step(dt)
		var now := p.player.current_animation_position
		if tick: check(wrapf(now - last, -0.5, 0.5) < 0.0, "Backward clip went forward")
		last = now
	check(p.player.current_animation == "Walk", "Did not walk backwards")
	p.free()


# A distant walker has only the baked clip. Sample it independently, including
# the next frame's travel, and compare all joint positions after changing over.
func handoff(room: Node3D, book: Fixture, hz: int) -> void:
	var far := book.figure(LOOK)
	room.add_child(far)
	far.rotation.y = PI
	far.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	far.player.play("Walk")
	var dt := 1.0 / hz
	var p := Person.new()
	room.add_child(p)
	var ground := func(_at: Vector3) -> float: return room.position.y
	p.setup(book.figure(LOOK), book.body.clips, ground)
	var m := Measure.new(p.skeleton)
	var worst := 0.0
	for frame in Fixture.FPS:
		m.begin()
		var phase := float(frame) / Fixture.FPS
		p.position = Vector3.ZERO
		p.goes_on(-p.global_basis.z * SPEED, phase)
		p.position.z -= SPEED * dt
		p.step(dt)
		far.position = p.position
		far.player.seek(fposmod(phase + dt, 1.0), true)
		for i in far.rig.get_bone_count():
			var id := far.rig.get_bone_name(i)
			worst = maxf(worst, bone(far.rig, id).distance_to(bone(p.skeleton, id)))
		# Blending whole poses here would drag a bearing foot off its anchor.
		m.frame(ground)
		for tick in ceili(0.2 * hz):
			p.position.z -= SPEED * dt
			p.step(dt)
			m.frame(ground)
		settling = maxf(settling, m.slid)
		check(m.slid < 0.005 and m.deep < 0.001, "Handoff at %.3f slid %.5f m or sank %.5f m" % [phase, m.slid, m.deep])
	check(worst < 0.02, "Crowd handoff at %d Hz jumped %.5f m" % [hz, worst])
	jump = maxf(jump, worst)
	# The handoff must end. With the raw clip alone these shoes skate.
	m.begin()
	for tick in 2 * hz:
		p.position.z -= SPEED * dt
		p.step(dt)
		m.frame(ground)
	check(m.steps >= 2 and m.slid < 0.005, "Did not plant again after the handoff (%.5f m)" % m.slid)
	far.free()
	p.free()


class Floor extends Node:
	var calls := 0
	func height(_at: Vector3) -> float:
		calls += 1
		return 1.4


func snapshot(rig: Skeleton3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in rig.get_bone_count(): out.append(rig.get_bone_global_pose(i))
	return out


func acting(room: Node3D, book: Fixture, hz: int) -> void:
	var dt := 1.0 / hz
	var ground := Floor.new()
	var other := Node3D.new()
	var p := Person.new()
	if hz == 60: room.add_child(p)
	room.add_child(ground)
	room.add_child(other)
	var figure := book.figure(LOOK)
	var face := Face.new()
	face.setup(figure.rig, [], Vector3.ZERO, [], 17)
	figure.add_child(face)
	p.setup(figure, book.body.clips, ground.height)
	if hz != 60: room.add_child(p)
	var rig := figure.rig
	check(not figure.is_processing() and not figure.player.is_playing() and not rig.get_node("Contacts").active, "Figure kept its clock or contacts")
	p.air = true
	p.step(dt)
	check(ground.calls == 0, "Planted feet in the air")
	p.air = false
	p.step(dt)
	var rest := p.palm()
	other.position = Vector3(1.5, 1.6, -2)
	p.look(other.global_position)
	var thing := Node3D.new()
	p.hold(thing)
	p.mood("smile", 0.9)
	p.says = Words.Line.new()
	p.says.at(0.2)
	check(p.act("wave") and not p.act("unknown") and p.doing() == "wave", "Lost the wave")
	for tick in ceili(0.6 * hz): p.step(dt)
	var at := p.palm("right")
	var final := snapshot(rig)
	check(at.y > rest.y + 0.45, "No wave")
	check(rig.get_bone_global_pose(rig.find_bone("Head")).basis.z.x < -0.3, "No turn to the other person")
	check(p.eyes().distance_to((bone(rig, "LeftEye") + bone(rig, "RightEye")) * 0.5) < 0.001, "Wrong eyes")
	check(face.feels() == "smile" and face.says == p.says and p.says.t == 0.2 and not face.is_processing(), "Wrong mood or clock")
	check(ground.calls > 0, "Never asked for ground")
	# Inside this signal we see even a modifier that Godot undoes after drawing.
	await rig.skeleton_updated
	var drawn := rig.global_transform * Measure.new(rig).palm_at("right")
	error = maxf(error, drawn.distance_to(at))
	check(error < 0.001 and snapshot(rig) == final, "Late bone change, palm error %.6f m" % error)
	await process_frame
	check(thing.global_position.distance_to(at) < 0.001, "Attachment missed the palm")
	var place := Transform3D(Basis.IDENTITY, Vector3(0.2, 1, 0.4))
	p.lays(place, 1.0)
	check(thing.global_transform.is_equal_approx(figure.global_transform * place), "Wrong laid position")
	other.free()
	thing.free()
	ground.free()
	p.lays(place, 0.5)
	p.rest()
	p.step(dt)
	check(not p.doing() and not p.held.has("right"), "Kept a gesture or freed object")
	p.look(null)
	p.sits_at = 0.32
	p.sits("sit_kerb", 0.5)
	p.step(dt)
	check(bone(rig, "Hips").y - p.global_position.y < 0.55, "Did not sit")
	p.rest()
	for tick in ceili(0.5 * hz): p.step(dt)
	check(bone(rig, "Hips").y - p.global_position.y > 0.62, "Frozen seat never let go")
	check(p.act("test_bow"), "The gesture library and person do not share added rows")
	for tick in roundi(0.3 * hz): p.step(dt)
	var lean := rig.get_bone_global_pose(rig.find_bone("UpperChest")).basis.z.angle_to(Vector3.BACK)
	check(lean > 0.22 and lean < 0.27, "Gesture at 0.3 s bent %.4f rad" % lean)
	p.reset()
	p.poses = false
	var frozen := snapshot(rig)
	var clip := p.player.current_animation_position
	check(p.act("nod"), "Missing nod")
	for tick in hz:
		p.step(dt)
		if tick == floori(hz * 0.6): check(p.doing() == "nod", "Short nod at %d Hz" % hz)
	check(not p.doing() and snapshot(rig) == frozen and p.player.current_animation_position == clip, "Wrong clock without poses")
	p.free()
