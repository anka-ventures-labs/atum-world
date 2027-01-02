extends SceneTree
# Two-person gestures (gestures/pair.gd) and shared one-person gesture rows (people/gestures.gd).
# Every check reads live skeleton bones via BoneMeasure, never trusting module internals.
const Fixture := preload("person_fixture.gd")
const Person := Fixture.Controller
const Measure := preload("anka_person_contacts.gd").BoneMeasure
const Gestures := preload("res://addons/anka_world/gestures/play.gd")
const Pair := preload("res://addons/anka_world/gestures/pair.gd")
const Wrists := preload("res://addons/anka_world/people/wrists.gd")
const LOOK := {"like": "guest"}
const DT := 1.0 / 60.0

var failed := false
var worst_palm_err := 0.0
var worst_jump := 0.0
var worst_wrist := Vector3.ZERO
var chest_hits := 0
var ownership_errors := 0
var interruptions_checked := 0


func check(ok: bool, what: String) -> void:
	if ok: return
	failed = true
	push_error(what)


func _initialize() -> void:
	run.call_deferred()


func _make_person(parent: Node3D, book: Fixture, ground: Callable, pos: Vector3, yaw: float) -> Person:
	var p := Person.new()
	parent.add_child(p)
	p.position = pos
	p.rotation.y = yaw
	p.setup(book.figure(LOOK), book.body.clips, ground)
	p.step(DT)
	return p


func _bone_world(rig: Skeleton3D, id: String) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(id)).origin


func _snapshot(rig: Skeleton3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(rig.get_bone_count())
	for i in rig.get_bone_count():
		out[i] = rig.global_transform * rig.get_bone_global_pose(i).origin
	return out


func _max_jump(before: PackedVector3Array, after: PackedVector3Array) -> float:
	var m := 0.0
	for i in mini(before.size(), after.size()):
		m = maxf(m, before[i].distance_to(after[i]))
	return m


# Checks whether a world point penetrates a person's real torso box (from person_fixture.gd:
# BoxMesh 0.34 x 0.62 x 0.20 around (0, 1.09, 0) * size, shrunk by 0.005 m tolerance).
func _inside_real_chest(point_world: Vector3, who: Person, size: float) -> bool:
	var rig := who.skeleton
	var hips := rig.global_transform * rig.get_bone_global_pose(rig.find_bone("Hips"))
	var local := hips.affine_inverse() * point_world
	# In Hips local space, torso box centre is at (0, (1.09 - 0.87) * size, 0) = (0, 0.22 * size, 0).
	var rel := local - Vector3(0.0, 0.22 * size, 0.0)
	var hx := 0.17 * size - 0.005
	var hy := 0.31 * size - 0.005
	var hz := 0.10 * size - 0.005
	return absf(rel.x) < hx and absf(rel.y) < hy and absf(rel.z) < hz


func _check_wrists(m: Measure, who_label: String) -> void:
	for side in ["left", "right"]:
		var ang := m.wrist_angles(side)
		worst_wrist.x = maxf(worst_wrist.x, absf(ang.flex))
		worst_wrist.y = maxf(worst_wrist.y, absf(ang.side))
		worst_wrist.z = maxf(worst_wrist.z, absf(ang.twist))
		check(absf(ang.flex) < 69.5 and absf(ang.side) < 31.5 and absf(ang.twist) < 43.5,
			"%s %s wrist over limit: %s" % [who_label, side, ang])


func _check_arm_not_stretched(who: Person, hand: String, label: String) -> void:
	var h: Wrists.Hand = who.wrists.hands[hand]
	var rig := who.skeleton
	var sh := rig.get_bone_global_pose(h.upper).origin
	var wr := rig.get_bone_global_pose(h.hand).origin
	var lim := (h.to_elbow.length() + h.to_wrist.length()) * 0.999
	check(sh.distance_to(wr) <= lim, "%s %s arm overstretched: %.4f > %.4f" % [label, hand, sh.distance_to(wr), lim])


func _count_holders(thing: Node3D, a: Person, b: Person) -> int:
	var c := 0
	for s in ["left", "right"]:
		if is_instance_valid(a) and a.holding(s) == thing: c += 1
		if is_instance_valid(b) and b.holding(s) == thing: c += 1
	return c


func run() -> void:
	# Register custom one-person carrying gesture, table gesture, and two-person "toast" via add()
	Gestures.add({
		"test_carry_left": {"carries": true, "hold": [0.35, 0.35], "lasts": INF,
			"keys": [[0.0, {}], [0.35, {"L": Vector3(0.24, 1.12, 0.28), "Lp": Vector3(0.0, 1.0, 0.0), "Lh": "flat"}], [0.7, {}]]},
		"test_carry_both": {"carries": true, "hold": [0.35, 0.35], "lasts": INF,
			"keys": [[0.0, {}], [0.35, {"L": Vector3(0.18, 1.12, 0.30), "Lp": Vector3(0.0, 1.0, 0.0), "Lh": "flat",
				"R": Vector3(-0.18, 1.12, 0.30), "Rp": Vector3(0.0, 1.0, 0.0), "Rh": "flat"}], [0.7, {}]]},
		"test_table_reach": {"to": "table", "seat": 0.405, "table": 0.74, "hold": [0.4, 2.0], "lasts": 3.0,
			"keys": [[0.0, {}], [0.4, {"R": Vector3(-0.12, 0.80, 0.36), "Rp": Vector3(0.8, 0.0, 0.2), "Rh": "wide"}],
				[1.2, {"R": Vector3(-0.06, 1.18, 0.26), "Rp": Vector3(0.8, 0.1, -0.5), "Rh": "wide"}], [2.0, {"R": Vector3(-0.12, 0.80, 0.36), "Rp": Vector3(0.8, 0.0, 0.2), "Rh": "wide"}], [2.5, {}]]},
		"test_toast": {"to": "root",
			"pair": {"mode": "contact", "partner": "test_toast", "duration": 1.3, "meet": 0.45, "hold": 0.75, "drop": 0.10, "shape_a": "grip", "shape_b": "grip", "palm": "clasp"},
			"keys": [[0.0, {}], [0.45, {"R": Vector3(-0.05, 1.28, 0.48), "Rp": Vector3(1, 0, 0), "Rh": "grip"}], [1.3, {}]]}
	})

	_test_one_person_rows()
	_test_setting_a_courtyard_slope_heights()
	_test_setting_b_terrace_seated_carried_handedness()
	_test_interruptions_every_tenth()
	_test_refusals_and_approach()
	_test_framerates()
	_test_manners()

	if not failed:
		print("ANKA GESTURES TWO OK: max palm %.3f mm, max jump %.4f m, max wrist (%.1f/%.1f/%.1f deg), chest hits %d, ownership errs %d, interruptions %d" % [
			worst_palm_err * 1000.0, worst_jump, worst_wrist.x, worst_wrist.y, worst_wrist.z, chest_hits, ownership_errors, interruptions_checked])
	quit(int(failed))


# 1. One-person rows copied from Novino + clap + caller-supplied seat/table/wall heights + carries
func _test_one_person_rows() -> void:
	var room := Node3D.new()
	room.transform = Transform3D(Basis(Vector3.UP, 0.6), Vector3(1.5, 0.5, -1.0))
	root.add_child(room)
	var ground := func(_at: Vector3) -> float: return room.position.y

	for size: float in Fixture.SIZES:
		var book := Fixture.new(size)
		var p := _make_person(room, book, ground, Vector3.ZERO, 0.0)
		var m := Measure.new(p.skeleton)
		var idle_r := p.palm("right")
		var idle_l := p.palm("left")
		var idle_hips := _bone_world(p.skeleton, "Hips").y

		# Every required row exists, moves the body, and keeps wrists inside limits
		for id in ["arms_crossed", "laugh", "hold_phone", "phone_call", "stool", "chair", "lean", "clap", "tray", "handshake", "fist_bump", "give", "take", "toss", "catch"]:
			p.reset()
			p.sits_at = NAN
			p.table_at = NAN
			p.wall_at = NAN
			p.wall_gap = NAN
			for _k in 20: p.step(DT)
			check(p.act(id), "Built-in gesture '%s' failed to start" % id)
			var moved := 0.0
			var min_clap := INF
			var max_clap := 0.0
			for tick in 90:
				p.step(DT)
				_check_wrists(m, "one/%s/%.1f" % [id, size])
				moved = maxf(moved, p.palm("right").distance_to(idle_r))
				moved = maxf(moved, p.palm("left").distance_to(idle_l))
				moved = maxf(moved, absf(_bone_world(p.skeleton, "Hips").y - idle_hips))
				if id == "clap" and tick >= 22 and tick <= 75:
					var gap := (p.skeleton.global_transform * m.palm_at("left")).distance_to(p.skeleton.global_transform * m.palm_at("right"))
					min_clap = minf(min_clap, gap)
					max_clap = maxf(max_clap, gap)
					check(not _inside_real_chest(p.skeleton.global_transform * m.palm_at("left"), p, size), "clap left inside chest")
					check(not _inside_real_chest(p.skeleton.global_transform * m.palm_at("right"), p, size), "clap right inside chest")
			check(moved > 0.08 * size, "Gesture '%s' barely moved body (%.4f m)" % [id, moved])
			if id == "clap":
				check(min_clap < 0.025 and max_clap > 0.11 * size, "clap did not open & meet cleanly: min=%.3f max=%.3f" % [min_clap, max_clap])

		# Caller-supplied seat height (sits_at) overrides stool/chair height
		p.reset()
		p.sits_at = 0.24
		p.sits("stool", 0.5)
		p.step(DT)
		var hip_low := _bone_world(p.skeleton, "Hips").y
		p.sits_at = 0.48
		p.step(DT)
		var hip_high := _bone_world(p.skeleton, "Hips").y
		check(absf((hip_high - hip_low) - 0.24) < 0.015, "Caller sits_at did not shift hip by 0.24 m: got %.4f" % (hip_high - hip_low))
		p.sits_at = NAN

		# Caller-supplied table height (table_at) shifts table-level hand without breaking mouth level
		p.reset()
		p.table_at = NAN
		p.act("test_table_reach", 3.0)
		for _k in 24: p.step(DT)
		var y_default := p.palm("right").y
		p.reset()
		p.table_at = 0.90 # +0.16 m higher than authored 0.74
		p.act("test_table_reach", 3.0)
		for _k in 24: p.step(DT)
		var y_raised := p.palm("right").y
		check(y_raised - y_default > 0.12 and y_raised - y_default < 0.20, "Caller table_at did not raise hand at table: dy=%.4f" % (y_raised - y_default))
		p.table_at = NAN

		# Caller-supplied wall height (wall_at) and wall_gap adapt lean
		p.reset()
		p.wall_at = NAN
		p.wall_gap = NAN
		p.act("lean", 3.0)
		for _k in 50: p.step(DT)
		var hand_tall := p.palm("right")
		p.reset()
		p.wall_at = 0.85 * size
		p.wall_gap = 0.22 * size
		p.act("lean", 3.0)
		for _k in 50: p.step(DT)
		var hand_low := p.palm("right")
		_check_wrists(m, "low_wall/%.1f" % size)
		check(hand_low.distance_to(hand_tall) > 0.15 * size, "Caller low wall_at did not adapt lean pose")
		p.wall_at = NAN
		p.wall_gap = NAN

		# `carries: true` persists while walking even with INF duration; normal held gesture ends
		p.reset()
		p.act("arms_crossed", INF)
		for _k in 30: p.step(DT)
		check(p.doing() == "arms_crossed", "arms_crossed did not hold")
		for _k in 25:
			p.position.z -= 1.2 * DT
			p.step(DT)
		check(p.doing() == "", "Normal held gesture did not end when walking")

		p.reset()
		p.act("test_carry_left", INF)
		for _k in 25: p.step(DT)
		for _k in 30:
			p.position.z -= 1.2 * DT
			p.step(DT)
		check(p.doing() == "test_carry_left", "carries:true gesture ended while walking")

		# A tray lies level on both palms, standing and walking, and comes back into the hand without a jump
		p.reset()
		p.rest()
		for _k in 40: p.step(DT)
		var tray := Node3D.new()
		p.serve(tray)
		for tick in 120:
			if tick >= 60: p.position.z -= 1.2 * DT
			p.step(DT)
			_check_wrists(m, "tray/%.1f" % size)
			if tick < 20: continue
			var middle := (p.skeleton.global_transform * m.palm_at("left") + p.skeleton.global_transform * m.palm_at("right")) * 0.5
			var off := tray.global_position - middle
			check(absf(off.y) < 0.004 and Vector2(off.x, off.z).length() < 0.035, "Tray lies %.1f mm off the palms" % (off.length() * 1000.0))
			check(tray.global_basis.y.angle_to(Vector3.UP) < 0.001, "Tray tilts by %.3f rad" % tray.global_basis.y.angle_to(Vector3.UP))
			for side in ["left", "right"]:
				var flat_on: float = (p.skeleton.global_transform * m.palm_at(side)).y - tray.global_position.y
				check(absf(flat_on) < 0.02, "The %s palm is %.1f mm from the tray" % [side, flat_on * 1000.0])
		check(p.doing() == "tray", "The tray went down by itself while walking")
		p.rest()
		for _k in 60:
			var before_tray := tray.global_position
			p.step(DT)
			check(tray.global_position.distance_to(before_tray) < 0.06, "The tray jumps by %.3f m when it is let go" % tray.global_position.distance_to(before_tray))
		check(not tray.top_level and p.release() == tray, "The tray is not in the hand after it was let go")
		tray.free()
		p.free()

	room.free()


# 2. Setting A: raised & turned courtyard with 10% slope + 0.16 m step, 3 height differences
func _test_setting_a_courtyard_slope_heights() -> void:
	var yard := Node3D.new()
	yard.transform = Transform3D(Basis(Vector3.UP, 0.85), Vector3(4.0, 2.0, -3.0))
	root.add_child(yard)
	# 10% slope along local -Z plus a 0.16 m kerb step at local z < -0.45
	var slope_step := func(world: Vector3) -> float:
		var loc := yard.to_local(world)
		return yard.position.y - loc.z * 0.10 + (0.16 if loc.z < -0.45 else 0.0)
	var flat_yard := func(_world: Vector3) -> float: return yard.position.y

	var book_s := Fixture.new(0.8)
	var book_t := Fixture.new(1.1)

	# Three differences of height:
	# 1) Equal height (1.1 vs 1.1) on flat
	# 2) Different height (0.8 vs 1.1) on flat (0.405 m shoulder diff)
	# 3) Different height (0.8 low vs 1.1 high) on 10% slope + 0.16 m step (~0.62 m shoulder diff!)
	var cases := [
		["equal_flat", book_t, 1.1, book_t, 1.1, flat_yard, 0.90],
		["short_tall_flat", book_s, 0.8, book_t, 1.1, flat_yard, 0.86],
		["slope_and_step", book_s, 0.8, book_t, 1.1, slope_step, 0.72],
	]

	for c: Array in cases:
		var cname: String = c[0]
		var ba: Fixture = c[1]
		var sa: float = c[2]
		var bb: Fixture = c[3]
		var sb: float = c[4]
		var gfn: Callable = c[5]
		var dist: float = c[6]

		for kind: String in ["handshake", "fist_bump", "give", "toss"]:
			var d_use := 2.4 if kind == "toss" else dist
			var pos_a := Vector3(0.0, 0.0, 0.0)
			pos_a.y = gfn.call(yard.to_global(pos_a)) - yard.position.y
			var pos_b := Vector3(0.0, 0.0, -d_use)
			pos_b.y = gfn.call(yard.to_global(pos_b)) - yard.position.y
			var a := _make_person(yard, ba, gfn, pos_a, 0.0)
			var b := _make_person(yard, bb, gfn, pos_b, PI)
			var ma := Measure.new(a.skeleton)
			var mb := Measure.new(b.skeleton)

			var obj: Node3D = null
			if kind in ["give", "toss"]:
				obj = Node3D.new()
				obj.name = "Prop_" + kind
			var pair := Pair.new()
			var ok := pair.start(kind, a, b, {"thing": obj, "distance": d_use, "world": yard, "ground": gfn})
			check(ok, "Setting A %s/%s refused: %s" % [cname, kind, pair.reason])
			if not ok:
				if is_instance_valid(obj): obj.free()
				a.free(); b.free()
				continue

			var prev_a := _snapshot(a.skeleton)
			var prev_b := _snapshot(b.skeleton)
			var min_palm_dist := INF
			var saw_meeting := false
			var saw_flight := false
			var flight_samples: Array[Vector3] = []
			var head_y_samples: PackedFloat32Array = PackedFloat32Array()
			var head_best_dot := -1.0
			var prev_transferred := false
			var transfers := 0

			for tick in 260:
				pair.prepare(DT)
				a.step(DT)
				b.step(DT)
				pair.step(DT)

				var now_a := _snapshot(a.skeleton)
				var now_b := _snapshot(b.skeleton)
				var ja := _max_jump(prev_a, now_a)
				var jb := _max_jump(prev_b, now_b)
				worst_jump = maxf(worst_jump, maxf(ja, jb))
				check(ja < 0.09 and jb < 0.09, "Bone jump in %s/%s tick %d: a=%.4f b=%.4f" % [cname, kind, tick, ja, jb])
				prev_a = now_a
				prev_b = now_b

				_check_wrists(ma, "%s/%s/a" % [cname, kind])
				_check_wrists(mb, "%s/%s/b" % [cname, kind])
				_check_arm_not_stretched(a, pair.a_hand, "%s/%s/a" % [cname, kind])
				_check_arm_not_stretched(b, pair.b_hand, "%s/%s/b" % [cname, kind])

				# Chest non-penetration for BOTH hands against BOTH chests
				for hside in ["left", "right"]:
					var pa_w := a.skeleton.global_transform * ma.palm_at(hside)
					var pb_w := b.skeleton.global_transform * mb.palm_at(hside)
					if _inside_real_chest(pa_w, a, sa) or _inside_real_chest(pa_w, b, sb):
						chest_hits += 1
						check(false, "A %s hand inside chest in %s/%s tick %d" % [hside, cname, kind, tick])
					if _inside_real_chest(pb_w, a, sa) or _inside_real_chest(pb_w, b, sb):
						chest_hits += 1
						check(false, "B %s hand inside chest in %s/%s tick %d" % [hside, cname, kind, tick])

				if pair.state == "active" and kind != "toss":
					var meet_t := float(Gestures.table()[kind].pair.get("meet", 0.5))
					var hold_t := float(Gestures.table()[kind].pair.get("hold", 0.66))
					if pair.t >= meet_t + DT and pair.t <= hold_t - DT:
						var pa_real := a.skeleton.global_transform * ma.palm_at(pair.a_hand)
						var pb_real := b.skeleton.global_transform * mb.palm_at(pair.b_hand)
						var err := pa_real.distance_to(pb_real)
						min_palm_dist = minf(min_palm_dist, err)
						worst_palm_err = maxf(worst_palm_err, err)
						saw_meeting = true
						check(err < 0.010, "Palms missed in %s/%s t=%.2f: %.3f mm" % [cname, kind, pair.t, err * 1000.0])

				if kind == "give":
					var holders := _count_holders(obj, a, b)
					if holders != 1:
						ownership_errors += 1
						check(false, "give ownership invariant broken in %s tick %d: holders=%d" % [cname, tick, holders])
					if pair.transferred and not prev_transferred:
						transfers += 1
						check(b.holding(pair.b_hand) == obj and a.holding(pair.a_hand) == null, "give did not switch owner atomically")
					prev_transferred = pair.transferred

				if kind == "toss":
					var holders := _count_holders(obj, a, b)
					if pair.flying:
						saw_flight = true
						check(holders == 0, "Flying object still in a hand")
						flight_samples.append(obj.global_position)
						# Catcher head tracks the flying object along its parabolic arc (rise then drop to hands)
						var head_xf := b.skeleton.global_transform * b.skeleton.get_bone_global_pose(b.skeleton.find_bone("Head"))
						var head_fwd := head_xf.basis.z.normalized()
						var to_obj := (obj.global_position - head_xf.origin).normalized()
						head_y_samples.append(head_fwd.y)
						head_best_dot = maxf(head_best_dot, head_fwd.dot(to_obj))
					else:
						if holders != 1:
							ownership_errors += 1
							check(false, "toss non-flight ownership broken tick %d: holders=%d" % [tick, holders])
						if pair.transferred and not prev_transferred:
							transfers += 1
							var catch_err := obj.global_position.distance_to(b.skeleton.global_transform * mb.palm_at(pair.b_hand))
							worst_palm_err = maxf(worst_palm_err, catch_err)
							check(catch_err < 0.010, "Catch palm error %.3f mm" % (catch_err * 1000.0))
					prev_transferred = pair.transferred

				if not pair.active():
					break

			check(not pair.active(), "%s/%s did not finish" % [cname, kind])
			if kind != "toss":
				check(saw_meeting and min_palm_dist < 0.010, "%s/%s never met within 1 cm (min=%.3f mm)" % [cname, kind, min_palm_dist * 1000.0])
			if kind == "give":
				check(transfers == 1 and b.holding(pair.b_hand) == obj and a.holding(pair.a_hand) == null, "%s/give final owner wrong" % cname)
			if kind == "toss":
				check(saw_flight and flight_samples.size() >= 10, "%s/toss never flew" % cname)
				var end_y := head_y_samples[-1] if not head_y_samples.is_empty() else 0.0
				check(head_best_dot > 0.98 and end_y < -0.12,
					"%s/toss catcher did not track flying arc to catch (dot=%.3f end_y=%.3f)" % [cname, head_best_dot, end_y])
				check(transfers == 1 and b.holding(pair.b_hand) == obj, "%s/toss not caught" % cname)
				# Verify real gravity parabolic acceleration on flight samples: p[k+1] - 2*p[k] + p[k-1] == (0, -g, 0) * dt^2
				if flight_samples.size() >= 5:
					var expected_dd := Vector3(0.0, -Pair.GRAVITY * DT * DT, 0.0)
					var peak_y := -INF
					for p_s in flight_samples: peak_y = maxf(peak_y, p_s.y)
					check(peak_y > maxf(flight_samples[0].y, flight_samples[-1].y) + 0.15, "%s/toss lacked parabolic arc" % cname)
					for k in range(1, flight_samples.size() - 1):
						var dd := flight_samples[k + 1] - 2.0 * flight_samples[k] + flight_samples[k - 1]
						check(dd.distance_to(expected_dd) < 0.002, "%s/toss flight violated gravity at sample %d: %s vs %s" % [cname, k, dd, expected_dd])

			if is_instance_valid(obj) and obj.get_parent() == null: obj.free()
			a.free()
			b.free()

	yard.free()


# 3. Setting B: different turned terrace — left/right handed, seated partner, carrying partner, custom pair via add()
func _test_setting_b_terrace_seated_carried_handedness() -> void:
	var terrace := Node3D.new()
	terrace.transform = Transform3D(Basis(Vector3.UP, -1.2), Vector3(-6.0, 0.4, 5.0))
	root.add_child(terrace)
	var ground := func(_at: Vector3) -> float: return terrace.position.y
	var book_s := Fixture.new(0.8)
	var book_t := Fixture.new(1.1)

	# 3a. All 4 handedness combinations (R+R, L+L, L+R, R+L)
	for combo: Array in [["right", "right"], ["left", "left"], ["left", "right"], ["right", "left"]]:
		var a := _make_person(terrace, book_s, ground, Vector3.ZERO, 0.0)
		var b := _make_person(terrace, book_t, ground, Vector3(0, 0, -0.82), PI)
		var ma := Measure.new(a.skeleton)
		var mb := Measure.new(b.skeleton)
		var pair := Pair.new()
		check(pair.start("handshake", a, b, {"a_hand": combo[0], "b_hand": combo[1]}), "Handedness %s refused: %s" % [combo, pair.reason])
		var met := false
		for _tick in 160:
			pair.prepare(DT); a.step(DT); b.step(DT); pair.step(DT)
			_check_wrists(ma, "hand_%s_%s/a" % combo)
			_check_wrists(mb, "hand_%s_%s/b" % combo)
			if pair.state == "active" and pair.t >= 0.55 and pair.t <= 1.50:
				var err := (a.skeleton.global_transform * ma.palm_at(combo[0])).distance_to(b.skeleton.global_transform * mb.palm_at(combo[1]))
				worst_palm_err = maxf(worst_palm_err, err)
				check(err < 0.010, "Handedness %s palm miss %.3f mm" % [combo, err * 1000.0])
				met = true
			if not pair.active(): break
		check(met, "Handedness %s never met" % [combo])
		a.free(); b.free()

	# 3b. One seated on a chair (sits_at = 0.42), standing partner walks closer to shake hands
	var a_stand := _make_person(terrace, book_t, ground, Vector3(0, 0, 0.4), 0.0)
	var b_seat := _make_person(terrace, book_s, ground, Vector3(0, 0, -0.95), PI)
	b_seat.sits_at = 0.42
	b_seat.sits("chair", 0.5)
	for _k in 10: a_stand.step(DT); b_seat.step(DT)
	var seat_origin := b_seat.global_position
	var ma_s := Measure.new(a_stand.skeleton)
	var mb_s := Measure.new(b_seat.skeleton)
	var pair_s := Pair.new()
	check(pair_s.start("handshake", a_stand, b_seat, {"step_closer": true}), "Seated handshake refused: %s" % pair_s.reason)
	check(pair_s.state == "approach", "Standing partner should approach seated partner from 1.35 m")
	var seat_met := false
	for _tick in 280:
		pair_s.prepare(DT); a_stand.step(DT); b_seat.step(DT); pair_s.step(DT)
		check(b_seat.global_position.distance_to(seat_origin) < 0.001, "Seated partner moved during approach!")
		_check_wrists(ma_s, "seated/a")
		_check_wrists(mb_s, "seated/b")
		if pair_s.state == "active" and pair_s.t >= 0.55 and pair_s.t <= 1.50:
			var err := (a_stand.skeleton.global_transform * ma_s.palm_at(pair_s.a_hand)).distance_to(b_seat.skeleton.global_transform * mb_s.palm_at(pair_s.b_hand))
			worst_palm_err = maxf(worst_palm_err, err)
			check(err < 0.010, "Seated handshake palm miss %.3f mm" % (err * 1000.0))
			seat_met = true
		if not pair_s.active(): break
	check(seat_met and b_seat.is_seated(), "Seated handshake failed or stood up seated partner")
	a_stand.free(); b_seat.free()

	# 3c. One carrying something: right hand carries a bag -> auto-picks left hand, bag stays held;
	#     two-handed tray carry -> cleanly refuses with "hands_busy"
	var a_carry := _make_person(terrace, book_t, ground, Vector3.ZERO, 0.0)
	var b_free := _make_person(terrace, book_t, ground, Vector3(0, 0, -0.88), PI)
	var bag := Node3D.new()
	a_carry.hold(bag, "right")
	a_carry.step(DT); b_free.step(DT)
	var pair_c := Pair.new()
	check(pair_c.start("fist_bump", a_carry, b_free), "Carry auto-hand refused: %s" % pair_c.reason)
	check(pair_c.a_hand == "left" and a_carry.holding("right") == bag, "Did not auto-pick free left hand while carrying in right")
	var ma_c := Measure.new(a_carry.skeleton)
	var mb_c := Measure.new(b_free.skeleton)
	var carry_met := false
	for _tick in 120:
		pair_c.prepare(DT); a_carry.step(DT); b_free.step(DT); pair_c.step(DT)
		check(a_carry.holding("right") == bag, "Carried bag dropped during left-hand fist bump")
		if pair_c.state == "active" and pair_c.t >= 0.54 and pair_c.t <= 0.64:
			var err := (a_carry.skeleton.global_transform * ma_c.palm_at(pair_c.a_hand)).distance_to(b_free.skeleton.global_transform * mb_c.palm_at(pair_c.b_hand))
			worst_palm_err = maxf(worst_palm_err, err)
			check(err < 0.010, "Carrying fist_bump palm miss %.3f mm" % (err * 1000.0))
			carry_met = true
		if not pair_c.active(): break
	check(carry_met, "Carrying fist_bump never met")

	# Two-handed carry gesture must refuse with hands_busy
	a_carry.hold(null, "right")
	a_carry.act("test_carry_both", INF)
	for _k in 20: a_carry.step(DT)
	var pair_busy := Pair.new()
	check(not pair_busy.start("handshake", a_carry, b_free) and pair_busy.reason == "hands_busy",
		"Two-handed carry did not refuse with hands_busy: %s" % pair_busy.reason)

	# Custom pair gesture registered via add() ("test_toast") works in Setting B
	a_carry.reset()
	for _k in 10: a_carry.step(DT); b_free.step(DT)
	var pair_custom := Pair.new()
	check(pair_custom.start("test_toast", a_carry, b_free), "Custom added pair gesture refused: %s" % pair_custom.reason)
	var custom_met := false
	for _tick in 120:
		pair_custom.prepare(DT); a_carry.step(DT); b_free.step(DT); pair_custom.step(DT)
		if pair_custom.state == "active" and pair_custom.t >= 0.48 and pair_custom.t <= 0.72:
			var err := (a_carry.skeleton.global_transform * ma_c.palm_at("right")).distance_to(b_free.skeleton.global_transform * mb_c.palm_at("right"))
			check(err < 0.010, "Custom toast palm miss %.3f mm" % (err * 1000.0))
			custom_met = true
		if not pair_custom.active(): break
	check(custom_met, "Custom toast gesture never met")

	a_carry.free(); b_free.free()
	terrace.free()


# 4. Interrupted at EVERY tenth of the way (0.1 .. 0.9): walk off, hit, scene takes over
func _test_interruptions_every_tenth() -> void:
	var room := Node3D.new()
	room.transform = Transform3D(Basis(Vector3.UP, 0.3), Vector3(-2.0, 1.0, 2.0))
	root.add_child(room)
	var ground := func(_at: Vector3) -> float: return room.position.y
	var book := Fixture.new(1.0)
	var modes := ["walk", "hit", "scene"]

	for kind: String in ["handshake", "give", "toss"]:
		for tenth in range(1, 10):
			var frac := tenth * 0.1
			var imode: String = modes[(tenth - 1) % 3]
			var who_idx := tenth % 2 # alternate interrupting A or B
			var d := 2.2 if kind == "toss" else 0.90
			var a := _make_person(room, book, ground, Vector3.ZERO, 0.0)
			var b := _make_person(room, book, ground, Vector3(0, 0, -d), PI)
			var obj: Node3D = Node3D.new() if kind in ["give", "toss"] else null
			var pair := Pair.new()
			check(pair.start(kind, a, b, {"thing": obj, "distance": d, "world": room, "ground": ground}),
				"Interrupt setup %s %.1f failed: %s" % [kind, frac, pair.reason])
			var prev_a := _snapshot(a.skeleton)
			var prev_b := _snapshot(b.skeleton)
			var did_interrupt := false
			var was_flying_at_interrupt := false

			for tick in 240:
				pair.prepare(DT)
				if not did_interrupt and pair.state == "active" and pair.progress() >= frac:
					did_interrupt = true
					was_flying_at_interrupt = pair.flying
					var target_p := a if who_idx == 0 else b
					match imode:
						"walk":
							target_p.position.x += 0.55 # sudden walk-off
						"hit":
							pair.interrupt(target_p, "hit")
						"scene":
							target_p.act("wave") # competing scene gesture takes over
				a.step(DT)
				b.step(DT)
				pair.step(DT)

				var now_a := _snapshot(a.skeleton)
				var now_b := _snapshot(b.skeleton)
				# Check the non-interrupted partner NEVER jumps
				if not (did_interrupt and imode == "walk"):
					var other_jump := _max_jump(prev_b, now_b) if who_idx == 0 else _max_jump(prev_a, now_a)
					worst_jump = maxf(worst_jump, other_jump)
					check(other_jump < 0.09, "Gentle end jumped %.4f m on %s %.1f (%s)" % [other_jump, kind, frac, imode])
				prev_a = now_a
				prev_b = now_b

				# Ownership invariant on every tick
				if kind == "give":
					var holders := _count_holders(obj, a, b)
					if holders != 1:
						ownership_errors += 1
						check(false, "Interrupted give (%.1f %s) holders=%d" % [frac, imode, holders])
				elif kind == "toss":
					var holders := _count_holders(obj, a, b)
					check(holders <= 1, "Interrupted toss in two hands!")
					if not pair.flying and not pair.dropped:
						if holders != 1:
							ownership_errors += 1
							check(false, "Interrupted toss lost object without dropping (%.1f %s)" % [frac, imode])

				if did_interrupt and not pair.active():
					break

			check(did_interrupt and not pair.active(), "Interrupt %s %.1f (%s) did not complete cleanly" % [kind, frac, imode])
			if kind == "toss" and was_flying_at_interrupt:
				check(pair.dropped and absf(obj.global_position.y - (room.position.y + 0.03)) < 0.015,
					"Mid-flight interrupted object hung in air at y=%.3f (floor %.3f)" % [obj.global_position.y, room.position.y])
			interruptions_checked += 1
			if is_instance_valid(obj) and obj.get_parent() == null: obj.free()
			a.free(); b.free()

	room.free()


# 5. Refusals with reasons and step-closer approach
func _test_refusals_and_approach() -> void:
	var room := Node3D.new()
	root.add_child(room)
	var flat := func(_at: Vector3) -> float: return 0.0
	var book := Fixture.new(1.0)
	var a := _make_person(room, book, flat, Vector3.ZERO, 0.0)
	var b := _make_person(room, book, flat, Vector3(0, 0, -1.55), PI)
	var p := Pair.new()

	# Unknown gesture
	check(not p.start("no_such_pair", a, b) and p.reason == "unknown_gesture", "Unknown gesture wrong reason: %s" % p.reason)
	# Same person
	check(not p.start("handshake", a, a) and p.reason == "same_person", "Same person wrong reason: %s" % p.reason)
	# Out of reach with step_closer = false -> refused, bones untouched
	var snap_a := _snapshot(a.skeleton)
	check(not p.start("handshake", a, b, {"step_closer": false}) and p.reason in ["too_far", "out_of_reach"], "Far without approach wrong reason: %s" % p.reason)
	check(_max_jump(snap_a, _snapshot(a.skeleton)) == 0.0, "Refused gesture modified bones")
	# Impossible vertical gap (1.5 m balcony) even with step_closer = true -> refused with out_of_reach
	b.position = Vector3(0, 1.5, -0.85)
	b.reset(); b.step(DT)
	check(not p.start("handshake", a, b, {"step_closer": true}) and p.reason == "out_of_reach", "Balcony height diff not refused: %s" % p.reason)
	# Too far past max_approach -> refused with too_far
	b.position = Vector3(0, 0, -4.0)
	b.reset(); b.step(DT)
	check(not p.start("handshake", a, b, {"step_closer": true}) and p.reason == "too_far", "4 m handshake not refused: %s" % p.reason)
	# Step closer from 1.55 m -> approaches and meets within 1 cm
	b.position = Vector3(0, 0, -1.55)
	b.reset(); b.step(DT)
	check(p.start("handshake", a, b, {"step_closer": true}) and p.state == "approach", "1.55 m handshake did not enter approach")
	var ma := Measure.new(a.skeleton)
	var mb := Measure.new(b.skeleton)
	var met := false
	for _tick in 260:
		p.prepare(DT); a.step(DT); b.step(DT); p.step(DT)
		if p.state == "active" and p.t >= 0.55 and p.t <= 1.50:
			var err := (a.skeleton.global_transform * ma.palm_at("right")).distance_to(b.skeleton.global_transform * mb.palm_at("right"))
			check(err < 0.010, "Approached handshake palm miss %.3f mm" % (err * 1000.0))
			met = true
		if not p.active(): break
	check(met and not p.active(), "Approached handshake did not meet and finish")

	a.free(); b.free()
	room.free()


# 6. Frame-rate consistency (20, 60, 144 Hz)
func _test_framerates() -> void:
	var room := Node3D.new()
	root.add_child(room)
	var flat := func(_at: Vector3) -> float: return 0.0
	var book := Fixture.new(1.0)
	for hz: int in [20, 60, 144]:
		var dt := 1.0 / float(hz)
		var a := _make_person(room, book, flat, Vector3.ZERO, 0.0)
		var b := _make_person(room, book, flat, Vector3(0, 0, -0.92), PI)
		var ma := Measure.new(a.skeleton)
		var mb := Measure.new(b.skeleton)
		var p := Pair.new()
		check(p.start("fist_bump", a, b), "fist_bump %d Hz failed" % hz)
		var met := false
		for _tick in ceili(1.8 * hz):
			p.prepare(dt); a.step(dt); b.step(dt); p.step(dt)
			if p.state == "active" and p.t >= 0.53 and p.t <= 0.65:
				var err := (a.skeleton.global_transform * ma.palm_at("right")).distance_to(b.skeleton.global_transform * mb.palm_at("right"))
				check(err < 0.010, "fist_bump %d Hz palm miss %.3f mm" % [hz, err * 1000.0])
				met = true
			if not p.active(): break
		check(met and not p.active(), "fist_bump %d Hz did not meet and finish" % hz)
		a.free(); b.free()
	room.free()


# Where a thing is drawn: with the hand that has it, which Godot moves only when it draws, or in the world.
func _thing_at(thing: Node3D, people: Array) -> Transform3D:
	for who: Person in people:
		for side in ["left", "right"]:
			if who.holding(side) == thing and not thing.top_level:
				return who.skeleton.global_transform * who.skeleton.get_bone_global_pose(who.wrists.hands[side].hand) * who.wrists.grip(side) * thing.transform
	return thing.global_transform


# 7. What a game sees that the poses alone do not show: whose legs they are, the thing itself, and what was in a hand before
func _test_manners() -> void:
	var room := Node3D.new()
	root.add_child(room)
	var flat := func(_at: Vector3) -> float: return 0.0
	var book := Fixture.new(1.0)

	# A thing that a game gives to a hand keeps how it lies in it.
	var own := _make_person(room, book, flat, Vector3(5, 0, 0), 0.0)
	var cup := Node3D.new()
	cup.transform = Transform3D(Basis(Vector3.RIGHT, 0.4).scaled(Vector3.ONE * 0.5), Vector3(0, 0.03, 0.01))
	var lay := cup.transform
	own.hold(cup)
	check(cup.transform.is_equal_approx(lay), "hold() forgot how a thing lies in the hand: %s" % cup.transform)
	# From one hand to the other: the first is empty then.
	own.hold(cup, "left")
	check(own.holding("left") == cup and own.holding("right") == null and not own.held.has("right"), "The hand that gave it away still grips")
	own.free()

	# Whoever walks away is let go, and not pulled back.
	for away: Vector3 in [Vector3(0, 0, 1.4), Vector3(1.4, 0, 0)]:
		var a := _make_person(room, book, flat, Vector3.ZERO, 0.0)
		var b := _make_person(room, book, flat, Vector3(0, 0, -2.2), PI)
		var p := Pair.new()
		check(p.start("handshake", a, b), "The walk to a handshake did not begin")
		for _tick in 6: p.prepare(DT); a.step(DT); b.step(DT); p.step(DT)
		var from := a.position
		var let_go := INF
		for tick in 60:
			a.position += away * DT
			p.prepare(DT); a.step(DT); b.step(DT); p.step(DT)
			if not p.active() and let_go == INF: let_go = tick * DT
		check(let_go <= 0.3 and p.reason == "interrupted_walk", "Somebody who walks away was let go after %.2f s (%s)" % [let_go, p.reason])
		check((a.position - from).dot(away.normalized()) > 1.4 * 0.75, "Somebody who walks away at 1.4 m/s got %.2f m in a second" % (a.position - from).dot(away.normalized()))
		check(a._look == null and b._look == null, "They still look at each other after it was broken off")
		a.free(); b.free()

	# Nobody comes closer: it ends, and they look away.
	var far_a := _make_person(room, book, flat, Vector3.ZERO, 0.0)
	var far_b := _make_person(room, book, flat, Vector3(0, 0, -2.2), PI)
	var slow := Pair.new()
	check(slow.start("handshake", far_a, far_b, {"approach_speed": 0.01}), "The slow walk did not begin")
	for _tick in 300: slow.prepare(DT); far_a.step(DT); far_b.step(DT); slow.step(DT)
	check(not slow.active() and slow.reason == "too_far" and far_a._look == null and far_b._look == null, "They stare after nobody came: %s" % slow.reason)
	far_a.free(); far_b.free()

	var alone := _make_person(room, book, flat, Vector3.ZERO, 0.0)
	var leaving := _make_person(room, book, flat, Vector3(0, 0, -0.9), PI)
	var interrupted := Pair.new()
	check(interrupted.start("handshake", alone, leaving), "The handshake began before the partner left")
	for tick in 30: interrupted.prepare(DT); alone.step(DT); leaving.step(DT); interrupted.step(DT)
	leaving.free()
	for tick in 24: interrupted.step(DT)
	check(not interrupted.active() and alone._look == null, "A freed partner must release the other person")
	alone.free()

	# The thing itself: it neither turns nor moves at once when it changes hands or is caught.
	for kind in ["give", "toss"]:
		for hz: int in [30, 60, 144]:
			var dt := 1.0 / hz
			var a := _make_person(room, book, flat, Vector3.ZERO, 0.0)
			var b := _make_person(room, book, flat, Vector3(0, 0, -0.9 if kind == "give" else -2.6), PI)
			var thing := Node3D.new()
			thing.scale = Vector3.ONE * 0.5
			a.hold(thing)
			var p := Pair.new()
			check(p.start(kind, a, b), "%s did not start: %s" % [kind, p.reason])
			var before := _thing_at(thing, [a, b])
			var turned := 0.0
			var moved := 0.0
			for _tick in hz * 4:
				p.prepare(dt); a.step(dt); b.step(dt); p.step(dt)
				var now := _thing_at(thing, [a, b])
				turned = maxf(turned, before.basis.get_rotation_quaternion().angle_to(now.basis.get_rotation_quaternion()) / dt)
				moved = maxf(moved, before.origin.distance_to(now.origin) / dt)
				before = now
				if not p.active(): break
			check(turned < 25.0, "%s at %d Hz: the thing turns by %.0f rad/s" % [kind, hz, turned])
			check(moved < 9.0, "%s at %d Hz: the thing moves at %.1f m/s" % [kind, hz, moved])
			check(b.holding(p.b_hand) == thing and absf(thing.scale.x - 0.5) < 0.001, "%s: the thing came over as %s" % [kind, thing.scale])
			a.free(); b.free()

	# Two who stand right under the root, where a window is their parent.
	var top_a := _make_person(room, book, flat, Vector3.ZERO, 0.0)
	var top_b := _make_person(room, book, flat, Vector3(0, 0, -0.9), PI)
	top_a.reparent(root)
	top_b.reparent(root)
	check(Pair.new().start("handshake", top_a, top_b), "Nobody under the root shakes hands")
	top_a.free(); top_b.free()

	# A second one while something flies: refused, and it lands.
	var a := _make_person(room, book, flat, Vector3.ZERO, 0.0)
	var b := _make_person(room, book, flat, Vector3(0, 0, -2.6), PI)
	var ball := Node3D.new()
	a.hold(ball)
	var p := Pair.new()
	p.start("toss", a, b)
	while not p.flying: a.step(DT); b.step(DT); p.step(DT)
	check(not p.start("handshake", a, b) and p.reason == "busy" and p.flying, "A second gesture began under a thing in flight")
	# The hand that was to catch it has something by then. Nothing is lost.
	var lamp := Node3D.new()
	b.hold(lamp, p.b_hand)
	for _tick in 240: a.step(DT); b.step(DT); p.step(DT)
	check(is_instance_valid(lamp) and not lamp.is_queued_for_deletion() and b.holding("right") == lamp, "The catch threw away what was in the hand")
	check(is_instance_valid(ball) and ball.global_position.y < 0.05 and not p.active(), "The ball hangs at %.2f m" % ball.global_position.y)
	a.free(); b.free()
	room.free()
