extends SceneTree
## What hands do beside the wheel: the window, the arm on its sill and in the wind, measured on the drawn skin against the drawn door.
const Player := preload("res://addons/anka_world/people/player.gd")
const Car := preload("res://addons/anka_world/vehicles/car.gd")
const Window_ := preload("res://addons/anka_world/gestures/window.gd")
const Serving := preload("res://addons/anka_world/gestures/serving.gd")
const DT := 1.0 / 60.0

var you := Player.new()
var car := Car.new()
var failed := 0
var _skin := {}
var _door: TriangleMesh


func _initialize() -> void: run.call_deferred()


func check(ok: bool, what: String) -> void:
	if ok: return
	failed += 1
	printerr("FAIL ", what)


func run() -> void:
	root.add_child(you)
	root.add_child(car)
	car.open("res://assets/cars/model_y", {"inside": true, "probe": false})
	check(Window_.pane(car.sheet) == "pane-l", "the glass beside the driver")
	var right := car.sheet.duplicate(true)
	right.cabin.eye[0] *= -1
	check(Window_.pane(right) == "pane-r" and Window_.pane({}) == "", "the other side, and none")
	_door = _solid("door-fl", ["in-dash", "in-low", "in-leather", "in-strip"])
	check(_door != null, "a door to lean on")
	bare()
	for id in ["pf", "pm"]:
		check(you.open("res://assets/people/players/" + id), id)
		_take_skin()
		rests(id)
		moves(id)
		keys(id)
		meal(id)
	if failed == 0: print("ANKA GESTURES OK")
	quit(1 if failed else 0)


# Without clips the window still works, and nobody's arm moves.
func bare() -> void:
	var plate := Serving.new()
	check(not plate.open("res://assets/people/players/absent") and plate.pose(null, "car", "sip", 0.5, Transform3D.IDENTITY) == Transform3D.IDENTITY, "absent grips leave a cup where it is")
	var window := Window_.new()
	check(not window.open("res://assets/people/players/absent"), "no clips")
	window.arm(true)
	for i in 60: window.step(DT)
	check(window.down == 0.0 and window.reach == 0.0, "no arm, no window for it")
	window.press()
	for i in 240: window.step(DT)
	check(window.down == 1.0, "the window alone")


func meal(id: String) -> void:
	var plate := Serving.new()
	if not plate.open("res://assets/people/players/" + id):
		check(false, id + " lacks fitted grips")
		return
	for how in ["car", "seat", "foot"]:
		for kind in ["sip", "eat"]:
			var sip: bool = kind == "sip"
			var place := Serving.CUP if sip else Serving.FOOD
			if how == "seat": place = Vector3(0.19, 0.386, -0.40) if sip else Vector3(0.030, 0.356, -0.42)
			var miss := 0.0
			var slip := 0.0
			var peak := 0.0
			var elbow_speed := 0.0
			var elbow_last := Vector3.INF
			var bend := 0.0
			var grip := Transform3D.IDENTITY
			var last := Vector3.INF
			for i in 101:
				var t := i * 0.01
				var at := Transform3D(Basis(Vector3.UP, 1.15), Vector3(8.0, 2.0, -4.0))
				if how == "foot": at = at.translated_local(Vector3.FORWARD * 3.0 * t)
				you.step(Serving.SECONDS * 0.01, {"how": how, "at": at, "wheel": 0.75 * sin(TAU * t), "speed": 1.0})
				var left := _point("L_Finger21")
				var right := _point("R_Finger21")
				var rest := at.translated_local(place)
				var prop := plate.pose(you.rig, how, kind, t, rest)
				check(left.distance_to(_point("L_Finger21")) < 0.0001, "the other arm stays live")
				if how != "foot":
					if i == 0 or i == 100: check(right.distance_to(_point("R_Finger21")) < 0.0001, "return to the live pose")
					if i <= 20 or i >= 80: check(prop.is_equal_approx(rest), "a prop moved while the hand was open")
					if i == 25:
						var up := rest.affine_inverse() * prop.origin
						check(up.y > 0.04 and Vector2(up.x, up.z).length() < 0.003, "lift out of the holder %s" % up)
				if i == 50:
					var lips := _point("MUpperLip").lerp(_point("MBottomLip"), 0.5)
					miss = lips.distance_to(prop * (Serving.LIP if sip else Serving.BITE))
					check(prop.basis.y.dot(at.basis.z) > (0.75 if sip else 0.1), "tip towards the mouth")
				var wrist := _point("R_Hand")
				var elbow := _point("R_Forearm")
				if last.is_finite(): peak = maxf(peak, last.distance_to(wrist) / (Serving.SECONDS * 0.01))
				if elbow_last.is_finite(): elbow_speed = maxf(elbow_speed, elbow_last.distance_to(elbow) / (Serving.SECONDS * 0.01))
				last = wrist
				elbow_last = elbow
				if how != "foot" and (i < 20 or i > 80): continue
				var hand := (you.rig.global_transform * you.rig.get_bone_global_pose(you.rig.find_bone("Bip01_R_Hand"))).orthonormalized()
				if i == 0 or (i == 20 and how != "foot"): grip = hand.inverse() * prop
				slip = maxf(slip, (hand * grip).origin.distance_to(prop.origin))
				check((hand * grip).basis.y.distance_to(prop.basis.y) < 0.001, "object twisted free of the hand")
				bend = maxf(bend, (wrist - elbow).angle_to(_point("R_Finger2") - wrist))
				if i in [20, 50, 80]: _pads(prop, sip)
			print("%s %s %s: lip %.1f mm, slip %.1f mm, peak %.2f m/s, elbow %.2f m/s, wrist bend %.1f deg" % [id, how, kind, miss * 1000.0, slip * 1000.0, peak, elbow_speed, rad_to_deg(bend)])
			check(miss < 0.002 and slip < 0.002, "continuous hand contact and a clean sip or bite")
			check(peak < 3.5 and elbow_speed < 3.5 and rad_to_deg(bend) < 72.0, "no arm jump or overbent wrist")


# The last finger bone has no child. The grip solver estimates the pad
# 85 percent of one joint further on, about 8.5 mm thick on each side.
func _pads(prop: Transform3D, sip: bool) -> void:
	for i in 5:
		var last := you.rig.find_bone("Bip01_R_Finger%d2" % i)
		var tip := you.rig.get_bone_global_pose(last) * (you.rig.get_bone_pose_position(last) * 0.85)
		var p := prop.inverse() * you.rig.to_global(tip)
		var gap := Vector2(p.x, p.z).length() - (0.039 if sip else 0.060)
		check(absf(gap - 0.0085) < 0.0045 and absf(p.y) < (0.070 if sip else 0.051), "finger %d missed the grip at %s" % [i, p])


func _solid(part: String, finishes: Array) -> TriangleMesh:
	var faces := PackedVector3Array()
	for node: MeshInstance3D in car.body.parts.get(part, []):
		for i in node.mesh.get_surface_count():
			var mat := node.material_override if node.material_override else node.get_surface_override_material(i) if node.get_surface_override_material(i) else node.mesh.surface_get_material(i)
			if not finishes.any(func(f): return car.body.finishes.get(f) == mat): continue
			var arrays := node.mesh.surface_get_arrays(i)
			for k in arrays[Mesh.ARRAY_INDEX]: faces.append(arrays[Mesh.ARRAY_VERTEX][k])
	if faces.is_empty(): return null
	var out := TriangleMesh.new()
	out.create_from_faces(faces)
	return out


# The corners of the body that hang on the left arm.
func _take_skin() -> void:
	var skin: Skin = you._body.skin
	var arrays := you._body.mesh.surface_get_arrays(0)
	var own := {}
	var bone_of := PackedInt32Array()
	for i in skin.get_bind_count():
		var b := skin.get_bind_bone(i)
		if b < 0: b = you.rig.find_bone(skin.get_bind_name(i))
		bone_of.append(b)
		var name := you.rig.get_bone_name(b)
		own[i] = 2 if "_L_Hand" in name or "_L_Finger" in name else 1 if "_L_Forearm" in name else 0
	_skin = {"skin": skin, "bones": bone_of, "at": PackedVector3Array(), "by": [], "w": [], "part": PackedInt32Array()}
	for v in arrays[Mesh.ARRAY_VERTEX].size():
		var part := 0
		var heavy := 0.0
		for k in 4:
			var w: float = arrays[Mesh.ARRAY_WEIGHTS][v * 4 + k]
			if w > heavy:
				heavy = w
				part = own[arrays[Mesh.ARRAY_BONES][v * 4 + k]]
		if part == 0: continue
		_skin.at.append(arrays[Mesh.ARRAY_VERTEX][v])
		_skin.by.append(arrays[Mesh.ARRAY_BONES].slice(v * 4, v * 4 + 4))
		_skin.w.append(arrays[Mesh.ARRAY_WEIGHTS].slice(v * 4, v * 4 + 4))
		_skin.part.append(part)


func _points() -> PackedVector3Array:
	var frame := car.global_transform.affine_inverse() * you.rig.global_transform
	var binds := []
	for i in _skin.bones.size(): binds.append(frame * you.rig.get_bone_global_pose(_skin.bones[i]) * _skin.skin.get_bind_pose(i))
	var out := PackedVector3Array()
	for v in _skin.at.size():
		var p := Vector3.ZERO
		for k in 4:
			if _skin.w[v][k] > 0.0: p += (binds[_skin.by[v][k]] * _skin.at[v]) * _skin.w[v][k]
		out.append(p)
	return out


# How deep forearm and hand stand in the top of the door, and how high the hand is over it, in metres.
func _over(points: PackedVector3Array) -> Dictionary:
	var deep := 0.0
	var gap := INF
	for v in points.size():
		var p := points[v]
		if p.x < -0.93 or p.x > -0.72 or absf(p.z + 0.1) > 0.42: continue
		var top := _door.intersect_ray(Vector3(p.x, 1.4, p.z), Vector3.DOWN)
		if top.is_empty(): continue
		deep = maxf(deep, top.position.y - p.y)
		if _skin.part[v] == 2: gap = minf(gap, p.y - top.position.y)
	return {"deep": deep, "gap": gap}


func _drive(window: Window_, rim: float) -> void:
	car.move(0.0, 0.0, _wheels(rim))
	you.step(DT, {"how": "car", "at": car.global_transform, "car": car, "wheel": rim})
	window.pose(you.rig, rim)


# Whichever front wheels turn the rim so far.
func _wheels(rim: float) -> float:
	var lo := -0.54
	var hi := 0.54
	for i in 24:
		var mid := (lo + hi) * 0.5
		if Car.rim_angle(mid) < rim: lo = mid
		else: hi = mid
	return lo


func _point(bone: String) -> Vector3: return car.to_local(you.rig.to_global(you.rig.get_bone_global_pose(you.rig.find_bone("Bip01_" + bone)).origin))


func rests(id: String) -> void:
	var window := Window_.new()
	check(window.open("res://assets/people/players/" + id), "clips")
	window.restore({"window": true, "arm": 1})
	for rim in [-0.75, -0.6, 0.0, 0.4, 0.6, 0.75]:
		for i in range(10, 36, 2):
			window.reach = i * 0.01
			_drive(window, rim)
			check(_over(_points()).deep < 0.012, "%s sleeve caught in the door at turn %.2f and reach %.2f" % [id, rim, window.reach])
		if absf(rim) == 0.75: continue
		window.reach = 0.0
		_drive(window, rim)
		if OS.get_cmdline_user_args().has("--trace"):
			for r in 21:
				window.reach = r * 0.05
				_drive(window, rim)
				var ps := _points()
				var left := 9.0
				for p in ps:
					if p.y > 1.09: left = minf(left, p.x)
				print("   at %.2f elbow %s wrist %s deep %.0f mm, leftmost %.3f" % [window.reach, _point("L_Forearm"), _point("L_Hand"), _over(ps).deep * 1000, left])
			window.reach = 0.0
			_drive(window, rim)
		var other := _point("R_Finger21")
		window.reach = 1.0
		_drive(window, rim)
		var there := _over(_points())
		print("%s sill, wheel %5.2f: hand %.1f mm over the door, sleeve %.1f mm in it" % [id, rim, there.gap * 1000, there.deep * 1000])
		check(absf(there.gap) < 0.009 and there.deep < 0.028, "the arm lies on the sill")
		check(_point("R_Finger21").distance_to(other) < 0.0005, "the other hand stays where it was")
		for wind in [0.05, 0.5, 0.95]:
			window.reach = 2.0
			window._wind = wind
			_drive(window, rim)
			there = _over(_points())
			var hand := _point("L_Hand")
			print("   wind %.2f: wrist %s, sleeve %.1f mm in the door" % [wind, hand, there.deep * 1000])
			check(hand.x < -0.95 and there.deep < 0.028, "the arm is out, and over the door")
	you.rig.reset_bone_poses()


# Every frame of going out, into the wind and back to the wheel.
func moves(id: String) -> void:
	var window := Window_.new()
	window.open("res://assets/people/players/" + id)
	var last := {}
	var speed := {}
	var worst := {"step": 0.0, "jerk": 0.0, "deep": 0.0, "glass": 0.0}
	var seconds := {}
	for i in 900:
		window.arm(i >= 30 and i < 480)
		if i == 600: window.press()
		window.step(DT, 20.0)
		if window.reach > 0.99: seconds.get_or_add("sill", (i - 30) * DT)
		if window.reach > 1.95: seconds.get_or_add("wind", (i - 30) * DT)
		if i > 600 and window.clear(): seconds.get_or_add("back", (i - 600) * DT)
		if i > 600 and window.down == 0.0: seconds.get_or_add("shut", (i - 600) * DT)
		_drive(window, 0.25 * sin(i * 0.02))
		for bone in ["L_Hand", "L_Forearm", "L_Finger21"]:
			var p := _point(bone)
			if last.has(bone):
				var v: Vector3 = (p - last[bone]) / DT
				worst.step = maxf(worst.step, v.length())
				if speed.has(bone):
					var hard: float = (v - speed[bone]).length() / DT
					if hard > worst.jerk:
						worst.jerk = hard
						worst.when = [bone, i, snappedf(window.reach, 0.01)]
				speed[bone] = v
			last[bone] = p
		if i % 4: continue
		var points := _points()
		worst.deep = maxf(worst.deep, _over(points).deep)
		# Anything through the pane while it is not all the way down.
		if window.down < 0.98:
			for p in points:
				if p.y > 1.09: worst.glass = maxf(worst.glass, -0.79 - p.x - 0.12 * (p.y - 1.09) / 0.4)
	print("%s moving: %.2f m/s, %.0f m/s2, %.0f mm into the door, %.0f mm through glass, %s, hardest %s" % [id, worst.step, worst.jerk, worst.deep * 1000, worst.glass * 1000, seconds, worst.get("when")])
	check(worst.step < 1.9 and worst.jerk < 32.0, "no jerk")
	check(worst.deep < 0.035 and worst.glass < 0.01, "neither through the door nor through the glass")
	check(seconds.size() == 4, "all the way out, back, and shut")


func keys(id: String) -> void:
	var window := Window_.new()
	window.open("res://assets/people/players/" + id)
	var pass_ := func(seconds: float, held := false):
		for i in roundi(seconds / DT):
			window.arm(held)
			window.step(DT)
	window.press()
	pass_.call(3.5)
	check(window.down == 1.0 and window.clear(), "only the window")
	pass_.call(0.1, true)
	pass_.call(2.0)
	check(window.out() and window.reach == 1.0, "a tap lays the arm on the sill")
	pass_.call(2.0, true)
	check(window.reach > 1.95, "held it goes out")
	pass_.call(2.0)
	check(window.reach == 1.0, "and comes back to the sill")
	var kept := window.state()
	pass_.call(0.1, true)
	pass_.call(2.0)
	check(window.clear() and window.down == 1.0, "a second tap takes it in")
	window.restore(kept)
	check(window.reach == 1.0 and window.down == 1.0, "a saved arm")
	window.take_in()
	pass_.call(1.5)
	check(window.clear() and window.down == 1.0, "in, for the door")
	window.restore({})
	check(window.reach == 0.0 and window.down == 0.0, "from before there were windows")
