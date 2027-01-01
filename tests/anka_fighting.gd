extends SceneTree
const Flow := preload("res://addons/anka_world/fighting/freeflow.gd")
const Turns := preload("res://addons/anka_world/fighting/turns.gd")
const Eye := preload("res://addons/anka_world/fighting/eye.gd")
const Shock := preload("res://addons/anka_world/fighting/shock.gdshader")
const Book := preload("res://addons/anka_world/fighting/book.gd")
const Motions := preload("res://addons/anka_world/fighting/motions.gd")
var failed := false


func check(ok: bool, label: String) -> void:
	if ok: return
	failed = true
	push_error(label)


func _initialize() -> void: run.call_deferred()


# Use the tucked thumb and the actual curl of the middle finger as independent
# witnesses. The wrist frame alone cannot tell a fist from a backwards curl.
func aligned(sk: Skeleton3D, names: Dictionary, side: String, roll := 0.0) -> bool:
	var points := {}
	for bone in ["UpperArm", "Forearm", "Hand", "Finger0", "Finger1", "Finger2", "Finger21", "Finger4"]:
		points[bone] = sk.get_bone_global_pose(sk.find_bone(names[side + " " + bone])).origin
	var fore: Vector3 = (points.Hand - points.Forearm).normalized()
	var knuckle: Vector3 = (points.Finger2 - points.Hand).normalized()
	var palm: Vector3 = (points.Finger1 - points.Hand).cross(points.Finger4 - points.Hand).normalized()
	if palm.dot(points.Finger0 - points.Hand) < 0: palm = -palm
	var curl: Vector3 = (points.Finger21 - points.Finger2).normalized()
	var hinge: Vector3 = (points.Forearm - points.UpperArm).cross(fore).normalized()
	var sign_ := 1.0 if side == "L" else -1.0
	var expected := (hinge * sign_).rotated(fore, -sign_ * roll)
	return knuckle.dot(fore) > 0.98 and palm.dot(expected) > 0.95 and curl.dot(palm) > 0.8


func rig(file: String, names: Dictionary, book, fighter = null) -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	check(doc.append_from_buffer(FileAccess.get_file_as_bytes("res://assets/" + file + ".glb.bin"), "", state) == OK, file)
	var actor := doc.generate_scene(state)
	if fighter:
		fighter.add_child(actor)
	else:
		root.add_child(actor)
	var sk := actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var library := AnimationLibrary.new()
	book.moves.roll_probe = [0.24, false, [0.0, {}], [0.13, {"lr": PI / 2, "rr": -0.6}], [0.24, {}]]
	book.contact.roll_probe = 0.13
	book.blend_s.roll_probe = 0.05
	var start := Time.get_ticks_usec()
	check(Motions.teach(library, sk, {}, names, book, actor), "bind " + file)
	book.moves.erase("roll_probe")
	book.contact.erase("roll_probe")
	book.blend_s.erase("roll_probe")
	print(file, " ", library.get_animation_list().size() - 1, " clips in ", (Time.get_ticks_usec() - start) / 1000.0, " ms")
	check(library.has_animation("jab") and library.has_animation("tipped"), "both books")
	var player := AnimationPlayer.new()
	actor.add_child(player)
	player.add_animation_library("", library)
	for id in library.get_animation_list():
		var clip := library.get_animation(id)
		check(is_equal_approx(clip.step, STEP) and clip.track_get_key_count(0) >= roundi(clip.length / STEP) + 1, "60 Hz " + id)
	player.play("roll_probe")
	player.seek(0.13, true)
	var probe := library.get_animation("roll_probe")
	check(probe.get_meta("blend_s") == 0.05 and probe.track_find_key(0, 0.13, Animation.FIND_MODE_EXACT) >= 0, "short blend and exact contact")
	check(aligned(sk, names, "L", -0.6 if book.mirrored else PI / 2) and aligned(sk, names, "R", PI / 2 if book.mirrored else -0.6), "mirrored roll " + file)
	player.play("jab")
	player.seek(book.contact.jab, true)
	var lead: String = names[book.hits.jab.feel[2]]
	var tip: Vector3 = actor.global_transform.affine_inverse() * sk.global_transform * sk.get_bone_global_pose(sk.find_bone(lead)).origin
	print("jab ", lead, " ", tip)
	check(tip.z > 0.6 and absf(tip.x) < 0.22 and tip.y > 1.15, "jab extends to centre " + file)
	for id in book.hits:
		var clip := library.get_animation(id)
		check(clip.track_find_key(0, book.contact[id], Animation.FIND_MODE_EXACT) >= 0, "missing extension " + id)
	for id in ["fists", "block", "jab", "cross", "hook"]:
		player.play(id)
		player.seek(book.contact.get(id, 0.0), true)
		for side in ["L", "R"]:
			check(aligned(sk, names, side), file + " inverted wrist or curl " + side + " " + id)
	var wrist := sk.find_bone(names["L Hand"])
	var saved := sk.get_bone_pose_rotation(wrist)
	var axis := sk.get_bone_rest(sk.find_bone(names["L Finger2"])).origin.normalized()
	sk.set_bone_pose_rotation(wrist, saved * Quaternion(axis, PI))
	check(not aligned(sk, names, "L"), "inverted wrist escapes check " + file)
	sk.set_bone_pose_rotation(wrist, saved)
	if fighter:
		fighter.player = player
		player.stop()
	else:
		actor.free()


const STEP := 1.0 / 60.0
const Travel := preload("res://addons/anka_world/fighting/knockback.gd")


class Figure:
	extends Node3D
	var acts := []
	var player: AnimationPlayer
	var forward := Vector3.FORWARD

	func act(clip: String) -> float:
		acts.append(clip)
		if player:
			player.play(clip)
			return player.current_animation_length
		return 0.0

	func pose(clip: String) -> void: act(clip)
	func look_at_point(at: Vector3) -> void: forward = ((at - global_position) * Vector3(1, 0, 1)).normalized()


class Yard:
	extends Node3D
	var cast := []
	var pilot: Figure
	var aim := Vector3.ZERO
	var clock := 0.0
	var blows := []
	var falls := []
	var prompts := []
	var grade := 0.0
	var wall := INF
	var top := 2.0
	var learned := ["kick", "knee", "elbow", "sweep_low"]
	var pulses := 0
	var moved := {}
	var duplicate_move := false

	func add(at: Vector3) -> Figure:
		var g := Figure.new()
		add_child(g)
		g.position = ground(at)
		cast.append(g)
		return g

	func me(): return pilot
	func figure(who): return who
	func around(at, r): return cast.filter(func(g): return g.global_position.distance_to(at) <= r)
	func hostile(who): return who != pilot
	func eligible(who): return who in cast
	func clear(at, _r): return at.x < wall
	func now(): return clock
	func facing(who): return who.forward
	func steer(): return aim
	func knows(id): return id in learned
	func setting(_key): return true
	func cue(_id, _at = Vector3.INF): pass
	func noise(_at, _loud): pass
	func kick(_at, _impulse, _weight, _finish): pass
	func pulse(_weight, _last): pulses += 1
	func prompt(kind, _who): prompts.append(kind)
	func knocked(who, push, finish): falls.append([who, push, finish])
	func landed(blow, id, who): blows.append([id, who, blow])
	func ground(at: Vector3) -> Vector3: return Vector3(at.x, -at.z * grade, at.z)

	func move_fighter(who, v, dt):
		if moved.has(who): duplicate_move = true
		moved[who] = true
		who.global_position = ground(who.global_position + v * dt)

	func ray(a, b, _mask := 1) -> Dictionary:
		if a.x < wall and b.x >= wall and a.y < top:
			return {"position": a.lerp(b, (wall - a.x) / (b.x - a.x)), "normal": Vector3.LEFT}
		if a.y > ground(a).y and b.y < ground(b).y:
			return {"position": ground(b), "normal": Vector3(0, 1, grade).normalized()}
		return {}

	func step(flow, seconds: float, edge := "", held := {}):
		for frame in maxi(1, roundi(seconds / STEP)):
			moved.clear()
			var pressed := {}
			if frame == 0 and edge != "": pressed[edge] = true
			for g in cast:
				if g.player: g.player.advance(STEP)
			flow.tick(STEP, pressed, held)
			clock += STEP

	func ids() -> Array: return blows.map(func(row): return row[0])


func yard() -> void:
	var h := Yard.new()
	root.add_child(h)
	h.pilot = h.add(Vector3.ZERO)
	var front := h.add(Vector3.FORWARD)
	var right := h.add(Vector3.RIGHT * 1.25)
	var back := h.add(Vector3.BACK * 1.2)
	var second := h.add(Vector3(1.9, 0, -1.0))
	var fight := Flow.new(h)
	rig("people/players/pm/rig", Motions.rocketbox(), fight.book, h.pilot)
	var turns := Turns.new()
	var crowd := [fight.record(front), fight.record(right), fight.record(back), fight.record(second)]
	var lead = turns.begin(crowd, Vector3.ZERO, h, 0.20)
	check(lead.actor == front and turns.begin(crowd, Vector3.ZERO, h) == null, "one shared turn")
	check(turns.lane(crowd[2], crowd, Vector3.ZERO, lead, h).length() > 2.0, "retreat")
	check(turns.lane(lead, crowd, Vector3.ZERO, lead, h).length() < 1.4, "approach")
	h.step(fight, 0.25)
	check(turns.advance(crowd, Vector3.ZERO, h) == lead and turns.advance(crowd, Vector3.ZERO, h) == null, "one delivery")
	h.step(fight, 0.30, "strike")
	h.step(fight, 0.38, "strike")
	h.aim = Vector3.RIGHT
	h.step(fight, 0.45, "strike")
	check(h.ids() == ["jab", "cross", "hook"] and h.blows[2][1] == right, "directed string " + str(h.ids()))
	check(fight.flow == 5 and fight.combo.score == 5, "on-beat doubles")
	h.aim = Vector3.ZERO
	fight.warn(right, "jab", 0.19)
	h.step(fight, 0.20, "counter")
	check(fight.takes(right) == 0 and h.ids().back() == "parry" and "opened" in right.acts, "paired counter")
	h.step(fight, 0.2, "", {"counter": true})
	check(fight.takes(right) == 0.2 and fight.takes(right, true) == 1.0, "held guard and red")
	fight.warn(front, "drive", 0.25, true)
	h.step(fight, 0.25, "dodge")
	check(fight.takes(front, true) == 0 and "riposte" in h.prompts, "evade")
	h.step(fight, 0.20)
	h.step(fight, 0.5, "strike")
	check(h.ids().back() == "rising" and h.blows.back()[1] == front, "riposte")
	h.pilot.position = Vector3.ZERO
	h.aim = Vector3.FORWARD
	h.step(fight, 0.4, "grab")
	h.step(fight, 0.5, "heavy")
	check(h.ids().slice(-2) == ["clinch", "knee"], "clinch knee")
	h.step(fight, 0.4, "grab")
	h.aim = Vector3.RIGHT
	h.step(fight, 1.0, "grab")
	check(h.ids().slice(-2) == ["hip_throw", "collision"] and h.blows.back()[1] == second, "aimed collision " + str(h.ids()))
	check(absf(front.position.x - 1.26) < 0.01 and h.falls.size() == 1 and h.falls[0][0] == front, "stop at nearest person")
	check(not h.duplicate_move, "single move per tick")
	h.step(fight, 3.1)
	h.step(fight, 0.4, "finish")
	check(h.falls.size() == 1, "cold bar cannot finish")
	h.step(fight, 0.32, "strike")
	h.step(fight, 0.5, "heavy")
	check(h.ids().back() == "elbow" and fight.record(right).staggered > 0, "taught elbow")
	h.step(fight, 0.6, "finish")
	check(h.falls.size() == 2 and h.falls.back()[2], "stagger finish")
	h.step(fight, 1.0)
	for i in 5: h.step(fight, 0.45, "strike")
	check(fight.flow == Flow.FULL and fight.record(right).staggered == 0, "full on unhurt opponent")
	h.step(fight, 0.6, "finish")
	check(h.falls.size() == 3 and h.blows.back()[2].finish and fight.flow == 0, "spend once")
	for row in h.blows:
		var blow: Dictionary = row[2]
		check(blow.kind == "blunt" and blow.on == row[1] and blow.by != null and blow.way.is_normalized() and blow.energy > 0, "Blow")
	h.wall = h.pilot.position.x + 0.5
	for high in [0.6, 2.0]:
		h.top = high
		var lane := Travel.lane(h, h.pilot, Vector3.RIGHT, 2)
		check(lane.low == (high < 1) and is_equal_approx(lane.distance, 0.5 - Travel.RADIUS), "bench or wall before second fighter")
	var count := h.blows.size()
	h.step(fight, 0.5, "strike")
	check(count == h.blows.size(), "no strike through wall")
	print("flat 1 v 4 ", h.ids())
	h.free()


func spar() -> void:
	var h := Yard.new()
	root.add_child(h)
	h.grade = tan(deg_to_rad(6))
	var a := h.add(Vector3.ZERO)
	var b := h.add(Vector3.FORWARD * 1.8)
	var south = Book.new(true)
	rig("walkers/rocketbox/m01", Motions.humanoid(), south, a)
	rig("walkers/rocketbox/f01", Motions.humanoid(), south, b)
	var drivers := [Flow.new(h, south), Flow.new(h, south)]
	for i in 2:
		h.pilot = [a, b][i]
		h.pilot.look_at_point([b, a][i].position)
		h.step(drivers[i], 0.5, "strike")
	check(h.ids() == ["jab", "jab"] and h.blows[0][1] == b and h.blows[1][1] == a, "scripted spar")
	check(h.blows[0][2].limb == "R Hand" and a.position.y > 0.05 and a.position == h.ground(a.position), "mirrored uphill")
	check(b.position == h.ground(b.position) and b.position.y > a.position.y, "downhill")
	print("6 degree NPC spar ", h.ids())
	h.free()


func boundaries() -> void:
	var h := Yard.new()
	root.add_child(h)
	h.pilot = h.add(Vector3.ZERO)
	var g := h.add(Vector3.RIGHT)
	var fight := Flow.new(h)
	h.step(fight, 0.1, "strike")
	h.wall = 0.5
	h.step(fight, 0.3)
	check(h.blows.is_empty(), "obstruction inserted during wind-up")
	h.wall = INF
	h.step(fight, 0.7, "heavy")
	h.step(fight, 0.85, "heavy")
	check(h.ids() == ["kick", "sweep_low"], "heavy and taught sweep")
	h.step(fight, 3.2)
	h.learned.clear()
	h.step(fight, 0.6, "heavy")
	check(h.ids().back() == "smash", "unknown technique falls back to boxing")
	h.step(fight, 1.0)
	h.aim = Vector3.RIGHT
	g.position = h.pilot.position + Vector3.RIGHT * 3.95
	h.step(fight, 0.6, "strike")
	check(h.ids().back() == "drive" and absf(h.pilot.position.distance_to(g.position) - 1.16) < 0.01, "long crossing")
	h.step(fight, 1.0)
	h.aim = Vector3.ZERO
	fight.book.rules.push_front({"when": {"clip": "heavy", "distance": [0.8, 1.2]}, "use": ["jab", "cross"]})
	var before := h.pulses
	h.step(fight, 0.75, "heavy")
	check(h.ids().slice(-2) == ["jab", "cross"] and h.pulses == before + 1, "extension sequence with one accent")
	h.step(fight, 0.05, "strike")
	h.cast.erase(g)
	g.free()
	h.step(fight, 0.5)
	check(h.pulses == before + 1, "departing target cancels contact")
	h.free()


func run() -> void:
	boundaries()
	yard()
	spar()
	var eye := Eye.new()
	eye.contact(Vector3.ZERO, Vector3.RIGHT, 0.75)
	check(eye.tick(0.034).shock.y == 0, "clean jab")
	eye.contact(Vector3.ZERO, Vector3.RIGHT, 1.8)
	var first := eye.tick(0.034)
	check(first.turn.z < 0 and first.zoom > 0 and first.shock.y > 0, "kick")
	check(eye.tick(0.084).turn.z > 0 and eye.tick(0.2).turn.is_zero_approx(), "recoil settles")
	check(Shock != null, "shader loaded")
	if not failed: print("ANKA FIGHTING OK")
	quit(int(failed))
