extends SceneTree
# Real feet.gd and wrists.gd on the made-up two-size body under a raised, turned parent.
# Every check reads the skeleton's bones and skinned shoe vertices, never feet.sole() or wrists.angles().
const Fixture := preload("person_fixture.gd")
const Feet := preload("res://addons/anka_world/people/feet.gd")
const Wrists := preload("res://addons/anka_world/people/wrists.gd")

var failed := false


func check(ok: bool, what: String) -> void:
	if ok: return
	failed = true
	push_error(what)


func _initialize() -> void:
	run.call_deferred()


class BoneMeasure extends RefCounted:
	var rig: Skeleton3D
	var shoes := [{}, {}]
	var low := -INF
	var deep := -INF
	var slid := 0.0
	var steps := 0
	var lift := [0.0, 0.0]
	var _was := [{}, {}]
	var _drift := [Vector3.ZERO, Vector3.ZERO]
	var _touching := [false, false]

	func _init(of: Skeleton3D) -> void:
		rig = of
		for who: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
			if not who.mesh or not who.skin: continue
			for s in who.mesh.get_surface_count():
				var arrays := who.mesh.surface_get_arrays(s)
				var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
				var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
				@warning_ignore("integer_division")
				var each := bones.size() / places.size()
				for v in places.size():
					var best := v * each
					for k in range(v * each + 1, v * each + each):
						if weights[k] > weights[best]: best = k
					var bone := who.skin.get_bind_bone(bones[best])
					if bone < 0: bone = rig.find_bone(who.skin.get_bind_name(bones[best]))
					var bname := rig.get_bone_name(bone)
					var local_pt := who.skin.get_bind_pose(bones[best]) * places[v]
					var rest := rig.get_bone_global_rest(bone) * local_pt
					if not (bname.ends_with("Foot") or bname.ends_with("Toes")) or rest.y > 0.03: continue
					shoes[0 if bname.begins_with("Left") else 1].get_or_add(bone, []).append(local_pt)

	func begin() -> void:
		low = -INF
		deep = -INF
		slid = 0.0
		steps = 0
		lift = [0.0, 0.0]
		_touching = [false, false]
		_was = [{}, {}]
		_drift = [Vector3.ZERO, Vector3.ZERO]

	func frame(floor_at: Callable) -> void:
		var lows: Array[float] = [INF, INF]
		for i in 2:
			var now := {}
			for bone in shoes[i]:
				var at := rig.global_transform * rig.get_bone_global_pose(bone)
				var n := 0
				for p in shoes[i][bone]:
					var there: Vector3 = at * p
					var high: float = there.y - floor_at.call(there)
					lows[i] = minf(lows[i], high)
					if high < 0.0065: now[[bone, n]] = there
					n += 1
			deep = maxf(deep, -lows[i])
			lift[i] = maxf(lift[i], lows[i])
			var touches: bool = lows[i] < 0.0065
			if touches and not _touching[i]:
				_drift[i] = Vector3.ZERO
				steps += 1
			if touches and _touching[i]:
				var least := Vector3.INF
				for key in now:
					if not _was[i].has(key): continue
					var went: Vector3 = (now[key] - _was[i][key]) * Vector3(1, 0, 1)
					if went.length_squared() < least.length_squared(): least = went
				if least.is_finite() and not _pivots(_was[i], now): _drift[i] += least
				slid = maxf(slid, _drift[i].length())
			_touching[i] = touches
			_was[i] = now
		low = maxf(low, minf(lows[0], lows[1]))

	static func _pivots(was: Dictionary, now: Dictionary) -> bool:
		var both := now.keys().filter(func(key): return was.has(key))
		if both.size() < 2: return false
		var a = both[0]
		var b = a
		for key in both:
			if now[key].distance_squared_to(now[a]) > now[b].distance_squared_to(now[a]): b = key
		var flat := func(v: Vector3) -> Vector2: return Vector2(v.x, v.z)
		var before: Vector2 = flat.call(was[b] - was[a])
		var by: float = before.angle_to(flat.call(now[b] - now[a]))
		if before.length() < 0.02 or absf(by) < 0.004: return false
		var from: Vector2 = flat.call(was[a])
		var went: Vector2 = flat.call(now[a]) - from
		var centre := from + went * 0.5 + went.orthogonal() * -0.5 / tan(by * 0.5)
		for key in both:
			if centre.distance_to(flat.call(now[key])) < 0.03: return true
		return false

	# Wrist flex, side and twist in degrees from bone poses and rest poses alone.
	func wrist_angles(side: String) -> Dictionary:
		var cap := side.capitalize()
		var s := 1.0 if side == "left" else -1.0
		var b_low := rig.find_bone(cap + "LowerArm")
		var b_hand := rig.find_bone(cap + "Hand")
		var p_low := rig.get_bone_global_pose(b_low).origin
		var p_hand := rig.get_bone_global_pose(b_hand).origin
		var p_idx := rig.get_bone_global_pose(rig.find_bone(cap + "IndexProximal")).origin
		var p_mid := rig.get_bone_global_pose(rig.find_bone(cap + "MiddleProximal")).origin
		var p_lit := rig.get_bone_global_pose(rig.find_bone(cap + "LittleProximal")).origin
		var fore := (p_hand - p_low).normalized()
		var ahead := (p_mid - p_hand).normalized()
		var across := (p_idx - p_lit).slide(ahead).normalized()
		var palm := ahead.cross(across) * s
		var leans := fore.angle_to(ahead)
		var v := Vector2(fore.dot(palm), fore.dot(across))
		var towards := v.normalized() * leans if v.length() > 1e-6 else Vector2.ZERO
		var r_low := rig.get_bone_global_rest(b_low)
		var r_hand := rig.get_bone_global_rest(b_hand)
		var axis := (r_hand.origin - r_low.origin).normalized()
		var t_low := rig.get_bone_global_pose(b_low).basis.orthonormalized() * r_low.basis.orthonormalized().inverse()
		var t_hand := rig.get_bone_global_pose(b_hand).basis.orthonormalized() * r_hand.basis.orthonormalized().inverse()
		var q := (t_low.inverse() * t_hand).get_rotation_quaternion()
		var twist := wrapf(2.0 * atan2(Vector3(q.x, q.y, q.z).dot(axis), q.w), -PI, PI)
		return {"flex": absf(rad_to_deg(towards.x)), "side": absf(rad_to_deg(towards.y)), "twist": absf(rad_to_deg(twist))}

	# Palm center in skeleton space from Hand and proximal knuckle bones alone.
	func palm_at(side: String) -> Vector3:
		var cap := side.capitalize()
		var s := 1.0 if side == "left" else -1.0
		var p_hand := rig.get_bone_global_pose(rig.find_bone(cap + "Hand")).origin
		var p_idx := rig.get_bone_global_pose(rig.find_bone(cap + "IndexProximal")).origin
		var p_mid := rig.get_bone_global_pose(rig.find_bone(cap + "MiddleProximal")).origin
		var p_lit := rig.get_bone_global_pose(rig.find_bone(cap + "LittleProximal")).origin
		var ahead := (p_mid - p_hand).normalized()
		var across := (p_idx - p_lit).slide(ahead).normalized()
		var palm := ahead.cross(across) * s
		return p_hand + (p_mid - p_hand) * 0.92 + palm * 0.034


func _advance_clip(rig: Skeleton3D, player: AnimationPlayer, clip: String, phase: float, dt: float) -> void:
	if player.current_animation != clip:
		player.play(clip, 0.0)
	if phase >= 0.0:
		var long := player.current_animation_length
		player.seek(fposmod(phase * long - dt, long))
	rig.reset_bone_poses()
	player.advance(dt)


# A heel as thin as a finger counts with its whole rim, a flat shoe and a broad heel do not.
func heels() -> void:
	var block := func(size: Vector3, at: Vector3) -> PackedVector3Array:
		var mesh := BoxMesh.new()
		mesh.size = size
		var out := PackedVector3Array()
		for p: Vector3 in mesh.get_faces(): out.append(p + at)
		return out
	var upper: PackedVector3Array = block.call(Vector3(0.07, 0.04, 0.16), Vector3(0, 0.07, 0))
	var thin: PackedVector3Array = Feet._thin_heel(upper + block.call(Vector3(0.012, 0.06, 0.012), Vector3(0, 0.03, -0.07)))
	check(thin.size() == 4, "A thin heel has %d points in place of 4" % thin.size())
	for p in thin: check(absf(p.y) < 0.0001 and absf(absf(p.z + 0.07) - 0.006) < 0.0001, "A point of a thin heel is off its rim: %s" % p)
	check(Feet._thin_heel(upper + block.call(Vector3(0.05, 0.06, 0.045), Vector3(0, 0.03, -0.055))).is_empty(), "A broad heel counts as a thin one")
	check(Feet._thin_heel(upper).is_empty(), "A flat shoe has a thin heel")
	check(Feet._thin_heel(PackedVector3Array()).is_empty(), "No shoe has a heel")


func run() -> void:
	heels()
	for size: float in Fixture.SIZES:
		var room := Node3D.new()
		room.position = Vector3(2.3, 1.4, -1.7)
		room.rotation.y = 0.85
		root.add_child(room)

		var book := Fixture.new(size)
		var person := book.spawn({"like": "guest"})
		room.add_child(person)
		var actor: Fixture.Actor = person.figure
		actor.player.stop()
		actor.set_process(false)
		var holds: Node = actor.rig.get_node_or_null("Contacts")
		if holds: holds.active = false
		actor.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

		var rig: Skeleton3D = actor.rig
		var feet := Feet.new(rig)
		var wrists := Wrists.new(rig)
		var walk_clip: Animation = actor.player.get_animation("Walk")
		var gait := Feet.gait(walk_clip, rig)
		var m := BoneMeasure.new(rig)

		# 1. Walk on flat ground
		var ground_y := room.position.y
		var flat := func(_p: Vector3) -> float: return ground_y
		var dt := 1.0 / 60.0
		var speed: float = gait.speed
		var phase := 0.0
		person.position = Vector3.ZERO
		person.rotation.y = 0.35
		feet.reset()
		m.begin()
		for tick in 150:
			var forward := -person.global_basis.z
			var vel := forward * speed
			person.global_position += vel * dt
			person.global_position.y = ground_y
			phase = fposmod(phase + speed * dt / gait.stride, 1.0)
			_advance_clip(rig, actor.player, "Walk", phase, dt)
			feet.step(dt, actor.global_transform.orthonormalized(), flat, vel, {"gait": gait, "phase": phase, "stretch": 1.0})
			if tick >= 10: m.frame(flat)
		check(m.steps >= 2, "Flat walk size %s did not bear weight (%d steps)" % [size, m.steps])
		check(m.lift[0] > 0.02 * size and m.lift[1] > 0.02 * size,
			"Flat walk size %s did not lift both feet: L=%.4f R=%.4f" % [size, m.lift[0], m.lift[1]])
		check(m.slid < 0.005, "Flat walk size %s bearing foot slid %.4f m (>= 5 mm)" % [size, m.slid])
		check(m.deep <= 0.001, "Flat walk size %s sole sank %.4f m under ground" % [size, m.deep])

		# 2. Walk across a 0.15 m kerb
		var start_world := room.to_global(Vector3(0, 0, 0))
		person.global_position = start_world
		person.rotation.y = 0.35
		var travel_dir := -person.global_basis.z
		var kerb_dist := 0.9
		var kerb_h := 0.15
		var kerb := func(p: Vector3) -> float:
			return ground_y + kerb_h if (p - start_world).dot(travel_dir) >= kerb_dist else ground_y
		phase = 0.0
		feet.reset()
		m.begin()
		for tick in 180:
			var vel := travel_dir * speed
			person.global_position += vel * dt
			person.global_position.y = kerb.call(person.global_position)
			phase = fposmod(phase + speed * dt / gait.stride, 1.0)
			_advance_clip(rig, actor.player, "Walk", phase, dt)
			feet.step(dt, actor.global_transform.orthonormalized(), kerb, vel, {"gait": gait, "phase": phase, "stretch": 1.0})
			if tick >= 10: m.frame(kerb)
		check(m.steps >= 2, "Kerb walk size %s did not bear weight (%d steps)" % [size, m.steps])
		check(m.lift[0] > 0.02 * size and m.lift[1] > 0.02 * size,
			"Kerb walk size %s did not lift both feet: L=%.4f R=%.4f" % [size, m.lift[0], m.lift[1]])
		check(m.slid < 0.005, "Kerb walk size %s bearing foot slid %.4f m (>= 5 mm)" % [size, m.slid])
		check(m.deep <= 0.002, "Kerb walk size %s sole penetrated kerb by %.4f m" % [size, m.deep])
		var left_y := (rig.global_transform * rig.get_bone_global_pose(rig.find_bone("LeftFoot"))).origin.y
		var right_y := (rig.global_transform * rig.get_bone_global_pose(rig.find_bone("RightFoot"))).origin.y
		check(left_y > ground_y + kerb_h and right_y > ground_y + kerb_h,
			"Kerb walk size %s did not climb onto kerb: L=%.3f R=%.3f vs %.3f" % [size, left_y, right_y, ground_y + kerb_h])

		# 3. Stand still, then turn on the spot
		person.position = Vector3(0.5, 0.0, -0.5)
		person.rotation.y = 0.2
		feet.reset()
		m.begin()
		for tick in 50:
			_advance_clip(rig, actor.player, "Idle", -1.0, dt)
			feet.step(dt, actor.global_transform.orthonormalized(), flat, Vector3.ZERO)
			if tick >= 5: m.frame(flat)
		check(m.steps >= 2, "Standing size %s did not bear weight" % size)
		check(m.slid < 0.005, "Standing size %s slid %.4f m" % [size, m.slid])
		check(m.deep <= 0.001, "Standing size %s sank %.4f m" % [size, m.deep])

		# Turn on the spot by 1.8 rad
		m.begin()
		for tick in 150:
			if tick < 75:
				person.rotation.y += 1.8 / 75.0
			_advance_clip(rig, actor.player, "Idle", -1.0, dt)
			feet.step(dt, actor.global_transform.orthonormalized(), flat, Vector3.ZERO)
			m.frame(flat)
		check(m.steps >= 1, "Turn on spot size %s never stepped" % size)
		check(maxf(m.lift[0], m.lift[1]) > 0.015, "Turn on spot size %s never lifted a foot: L=%.4f R=%.4f" % [size, m.lift[0], m.lift[1]])
		check(m.slid < 0.005, "Turn on spot size %s bearing foot slid %.4f m" % [size, m.slid])
		check(m.deep <= 0.001, "Turn on spot size %s sank %.4f m" % [size, m.deep])
		var wanted_fwd := -person.global_basis.z
		for side in ["Left", "Right"]:
			var f_pose := rig.global_transform * rig.get_bone_global_pose(rig.find_bone(side + "Foot"))
			var t_pose := rig.global_transform * rig.get_bone_global_pose(rig.find_bone(side + "Toes"))
			var dir := ((t_pose.origin - f_pose.origin) * Vector3(1, 0, 1)).normalized()
			check(dir.dot(wanted_fwd) > 0.80, "Turn on spot size %s %s foot did not follow turn (dot=%.3f)" % [size, side, dir.dot(wanted_fwd)])

		# 3b. Stand right at the kerb edge: at.basis.z (forward) decides which way the shoes step clear
		var edge_world := room.to_global(Vector3(0, 0, 0))
		person.global_position = edge_world
		person.rotation.y = 0.35
		var edge_fwd := -person.global_basis.z
		var edge_mid := 0.107 * size + 0.009
		var kerb_edge := func(p: Vector3) -> float:
			return ground_y + kerb_h if (p - edge_world).dot(edge_fwd) >= edge_mid else ground_y
		feet.reset()
		_advance_clip(rig, actor.player, "Idle", -1.0, dt)
		feet.step(dt, actor.global_transform.orthonormalized(), kerb_edge, Vector3.ZERO)
		for side: String in ["Left", "Right"]:
			var f_w := (rig.global_transform * rig.get_bone_global_pose(rig.find_bone(side + "Foot"))).origin
			var fwd_shift := (f_w - edge_world).dot(edge_fwd)
			check(fwd_shift > 0.01 and f_w.y > ground_y + kerb_h,
				"Kerb edge stand size %s %s foot stepped wrong way: shift=%.4f y=%.4f" % [size, side, fwd_shift, f_w.y])

		# 4. Jump to another place: both a short cut (< 0.8 m, needs reset()) and a far jump
		var high_y := ground_y + 0.35
		var high_floor := func(_p: Vector3) -> float: return high_y
		person.global_position += (-person.global_basis.z) * 0.55 + Vector3.UP * 0.35
		feet.reset()
		_advance_clip(rig, actor.player, "Idle", -1.0, dt)
		feet.step(dt, actor.global_transform.orthonormalized(), high_floor, Vector3.ZERO)
		var hips_now := (rig.global_transform * rig.get_bone_global_pose(rig.find_bone("Hips"))).origin
		var expected_hips_y := high_y + rig.get_bone_global_rest(rig.find_bone("Hips")).origin.y
		check(absf(hips_now.y - expected_hips_y) < 0.05,
			"Jump size %s hips lagged after reset: y=%.4f vs %.4f" % [size, hips_now.y, expected_hips_y])
		for side in ["Left", "Right"]:
			var foot_w := (rig.global_transform * rig.get_bone_global_pose(rig.find_bone(side + "Foot"))).origin
			var rest_w := rig.global_transform * rig.get_bone_global_rest(rig.find_bone(side + "Foot")).origin
			var err := ((foot_w - rest_w) * Vector3(1, 0, 1)).length()
			check(err < 0.05, "Jump size %s %s foot stayed %.4f m from new spot" % [size, side, err])

		# Far jump (6 m away, higher ground)
		var far_y := ground_y + 1.25
		var far_floor := func(_p: Vector3) -> float: return far_y
		person.global_position = room.to_global(Vector3(-4.5, 1.25, 3.8))
		feet.reset()
		m.begin()
		for tick in 30:
			_advance_clip(rig, actor.player, "Idle", -1.0, dt)
			feet.step(dt, actor.global_transform.orthonormalized(), far_floor, Vector3.ZERO)
			m.frame(far_floor)
		check(m.deep <= 0.001, "Far jump size %s sole sank %.4f m" % [size, m.deep])
		check(m.slid < 0.005, "Far jump size %s slid %.4f m" % [size, m.slid])

		# 5. Wrists: reachable target, elbow side, unreachable target, and wrist limits
		_advance_clip(rig, actor.player, "Idle", -1.0, dt)
		for side: String in ["left", "right"]:
			var s := 1.0 if side == "left" else -1.0
			var cap := side.capitalize()
			var b_up := rig.find_bone(cap + "UpperArm")
			var b_low := rig.find_bone(cap + "LowerArm")
			var b_hand := rig.find_bone(cap + "Hand")
			var shoulder := rig.get_bone_global_pose(b_up).origin
			var upper_len := rig.get_bone_global_rest(b_up).origin.distance_to(rig.get_bone_global_rest(b_low).origin)
			var lower_len := rig.get_bone_global_rest(b_low).origin.distance_to(rig.get_bone_global_rest(b_hand).origin)
			var reach := upper_len + lower_len

			# Reachable target in skeleton space
			var target := shoulder + Vector3(-0.08 * s * size, -0.10 * size, 0.55 * reach)
			var elbow_dir := Vector3(1.0 * s, -0.5, -0.25)
			var palm_dir := Vector3(-0.6 * s, 0.5, 0.3).normalized()
			wrists.place(side, target, elbow_dir, palm_dir)
			var actual_palm := m.palm_at(side)
			var palm_err := actual_palm.distance_to(target)
			check(palm_err < 0.01, "Reachable %s palm size %s off by %.4f m (>= 1 cm)" % [side, size, palm_err])

			# Elbow sits on the anatomical side of the body (+X for left, -X for right)
			var p_low := rig.get_bone_global_pose(b_low).origin
			var p_hand := rig.get_bone_global_pose(b_hand).origin
			var arm_dir := (p_hand - shoulder).normalized()
			var elbow_actual := (p_low - shoulder).slide(arm_dir).normalized()
			check(elbow_actual.x * s > 0.5,
				"Elbow on wrong side for %s size %s (elbow_actual=%s)" % [side, size, elbow_actual])

			# Unreachable target: arm is straight and no NaN/Inf
			var far_target := shoulder + Vector3(0.05 * s, 0.15, reach * 3.0)
			wrists.place(side, far_target, elbow_dir, palm_dir)
			p_low = rig.get_bone_global_pose(b_low).origin
			p_hand = rig.get_bone_global_pose(b_hand).origin
			var all_finite := p_low.is_finite() and p_hand.is_finite() and rig.get_bone_global_pose(b_up).basis.is_finite() and rig.get_bone_global_pose(b_low).basis.is_finite() and rig.get_bone_global_pose(b_hand).basis.is_finite()
			check(all_finite, "Unreachable %s arm size %s produced non-finite values" % [side, size])
			var span := shoulder.distance_to(p_hand)
			var cos_elbow := (shoulder - p_low).normalized().dot((p_hand - p_low).normalized())
			check(span > 0.98 * reach and cos_elbow < -0.95,
				"Unreachable %s arm size %s not straight: span=%.4f/%.4f cos=%.3f" % [side, size, span, reach, cos_elbow])

		# Wrist limits: bend past limits first, verify from bones, call limit(), verify back in range
		_advance_clip(rig, actor.player, "Idle", -1.0, dt)
		var any_over_before := false
		for side: String in ["left", "right"]:
			var cap := side.capitalize()
			var b_hand := rig.find_bone(cap + "Hand")
			var extreme := Quaternion(Vector3.RIGHT, deg_to_rad(105.0)) * Quaternion(Vector3.BACK, deg_to_rad(45.0)) * Quaternion(Vector3.UP, deg_to_rad(75.0))
			rig.set_bone_pose_rotation(b_hand, extreme)
			var before := m.wrist_angles(side)
			if before.flex > Wrists.FLEX.y or before.side > Wrists.SIDE.y or before.twist > Wrists.TWIST.y:
				any_over_before = true
		check(any_over_before, "Test setup size %s did not put any wrist over its limit before limit()" % size)

		wrists.limit()
		for side in ["left", "right"]:
			var after := m.wrist_angles(side)
			check(after.flex <= Wrists.FLEX.y + 0.5, "Limited %s flex size %s over limit: %.2f > %.1f" % [side, size, after.flex, Wrists.FLEX.y])
			check(after.side <= Wrists.SIDE.y + 0.5, "Limited %s side size %s over limit: %.2f > %.1f" % [side, size, after.side, Wrists.SIDE.y])
			check(after.twist <= Wrists.TWIST.y + 0.5, "Limited %s twist size %s over limit: %.2f > %.1f" % [side, size, after.twist, Wrists.TWIST.y])

		room.free()
	if not failed:
		print("ANKA PERSON CONTACTS OK: both sizes pass flat, kerb, stand, turn, jump, reach, and wrist limits")
	quit(1 if failed else 0)
