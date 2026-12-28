extends SceneTree
const Player := preload("res://addons/anka_world/people/player.gd")
const Car := preload("res://addons/anka_world/vehicles/car.gd")
const DT := 1.0 / 60.0
var you := Player.new()
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
		printerr("FAIL ", what)


func point(name: String) -> Vector3:
	return you.rig.to_global(you.rig.get_bone_global_pose(you.rig.find_bone("Bip01_" + name)).origin)


func run() -> void:
	root.add_child(you)
	var car := Car.new()
	root.add_child(car)
	car.open("res://assets/cars/model_y", {"inside":true, "probe":false})
	for id in ["pf", "pm"]:
		if not you.open("res://assets/people/players/" + id):
			quit(1)
			return
		check(not you.open("res://assets/people/players/absent"), "absent")
		print(id)
		walk()
		uneven()
		drive(car)
		boarding(car)
		rates()
	if failed == 0: print("ANKA PLAYER OK")
	quit(1 if failed else 0)


func walk() -> void:
	var at := Transform3D(Basis(Vector3.UP, 0.63), Vector3(6,2,-4))
	var prior := {}
	var anchors := [Vector3.INF, Vector3.INF]
	var slip := 0.0
	var count := 0
	var jumps := {}
	var cost := 0
	for i in 1200:
		var speed := clampf(minf((i-60)/120.0, (1080-i)/120.0), 0.0, 4.0)
		at.origin -= at.basis.z * speed * DT
		var before := Time.get_ticks_usec()
		you.step(DT, {"at":at, "how":"foot", "running":speed > 2.45, "speed":speed, "floor":func(_p): return 2.0})
		cost += Time.get_ticks_usec() - before
		for name in ["Head","L_Hand","R_Hand","L_Toe0","R_Toe0","L_Calf","R_Calf"]:
			var p := point(name)
			if name in prior:
				var d := p.distance_to(prior[name])
				if d > jumps.get(name, [0])[0]: jumps[name] = [d,i]
			prior[name] = p
		for j in 2:
			var toe: Vector3 = prior[["L_Toe0","R_Toe0"][j]]
			var phase := fposmod(you._phase + j * 0.5, 1.0)
			var down := speed == 0 or (phase > 0.36 and phase < (0.53 if speed > 2.45 else 0.75))
			if down and toe.y < 2.012:
				if anchors[j] == Vector3.INF: anchors[j] = toe
				var d: float = ((toe - anchors[j]) * Vector3(1,0,1)).length()
				if d > slip:
					slip = d
				count += 1
			else: anchors[j] = Vector3.INF
	print("contact frames ",count," slip ",slip," jumps ",jumps," us ",cost / 1200.0)
	check(count > 750 and slip < 0.003, "foot slide")
	check(jumps.Head[0] < 0.10 and jumps.L_Hand[0] < 0.16 and jumps.R_Hand[0] < 0.16, "pose cut")
	check(jumps.L_Toe0[0] < 0.24 and jumps.R_Toe0[0] < 0.24, "foot cut")


func drive(car: Car) -> void:
	var wheel: Dictionary = car.sheet.parts.steer
	var center := Car.Cabin.vector(wheel.pivot)
	var axis := Car.Cabin.vector(wheel.axis).normalized()
	var error := 0.0
	var thumb := INF
	var far := 0.0
	var anchors := {}
	car.global_transform = Transform3D(Basis(Vector3.UP, 1.0), Vector3(21,0,-9))
	for i in 101:
		var rad := lerpf(-0.54, 0.54, i / 100.0)
		car.move(DT, 5.0, rad)
		var turn := Car.rim_angle(rad)
		var frame := car.global_transform * car.springs.body()
		you.step(DT, {"how":"car","at":car.global_transform, "car":car, "wheel":turn, "seen":"headless" if i < 50 else "all"})
		if i == 0 or i == 50:
			for part in you._parts:
				var expected := Player.ONLY if i == 0 and part != you._body else Player.ON
				check(part.cast_shadow == expected, "headless restores all parts")
		for side in ["L_", "R_"]:
			var knuckle := frame.affine_inverse() * point(side+"Finger21") - center
			# The finger curls around the tube. Measure movement along the rim,
			# with a separate distance check across its section.
			var fixed: Vector3 = knuckle.slide(axis).normalized().rotated(axis, -turn) * wheel.radius
			far = maxf(far, Vector2(knuckle.slide(axis).length() - wheel.radius, knuckle.dot(axis)).length())
			if not anchors.has(side): anchors[side] = fixed
			error = maxf(error,fixed.distance_to(anchors[side]))
			var end := frame.affine_inverse() * point(side+"Finger02") - center
			thumb = minf(thumb, Vector2(end.slide(axis).length() - wheel.radius, end.dot(axis)).length())
	print("along rim ", error, " thumb distance ", thumb, " finger distance ", far)
	check(error < 0.009 and far < 0.042 and thumb > wheel.section, "wheel grip")


func uneven() -> void:
	# A second use. Stand across a slope, turn both ways, jump, then
	# sit on a raised platform, all away from the world origin.
	var at := Transform3D(Basis.IDENTITY, Vector3(31, 4, -12))
	var height := func(p: Vector3): return 4.0 + 0.17 * (p.x - 31.0)
	var high := [0.0, 0.0]
	for i in 140:
		at.basis = Basis(Vector3.UP, sin(i * 0.04))
		you.step(DT, {"how":"foot","at":at,"floor":height,"seen":"shadow"})
		for j in 2:
			var p := point(["L_Toe0", "R_Toe0"][j])
			high[j] = maxf(high[j], p.y - height.call(p))
	check(minf(high[0],high[1]) > 0.05, "both feet step in a turn")
	for part in you._parts: check(part.cast_shadow == Player.ONLY, "shadow")
	for i in 60: you.step(DT, {"how":"foot", "at":at, "floor":height})
	for side in ["L_", "R_"]:
		var p := point(side+"Toe0")
		check(absf(p.y - height.call(p)) < 0.012, "slope")
	var up := point("Pelvis").y
	you.step(DT, {"how":"foot","at":at,"load":1.0})
	check(point("Pelvis").y < up - 0.04, "load")
	you.step(DT, {"how":"foot","at":at,"lift":0.45})
	check(point("Pelvis").y > up + 0.4, "lift")
	you.step(DT, {"how":"seat","at":at})
	var seated := at.affine_inverse() * point("Pelvis")
	check(absf(seated.y - 0.156) < 0.025 and seated.length() < 0.2, "seat")
	check(you.warm().size() == 4, "all variants to draw")


func boarding(car: Car) -> void:
	var spot := car.global_transform.affine_inverse() * you.beside(car.global_transform)
	check(spot.x < -1.0 and spot.x > -2.0 and absf(spot.z) < 1.5 and spot.y == 0.0, "beside the driver's door, %s" % spot)
	var events := []
	var done := func(how: String): events.append(how)
	you.finished.connect(done)
	car.put(0)
	car.move(0.0, 0, 0.21)
	var at := car.global_transform
	var feet := at * Transform3D(Basis(Vector3.UP, -1.1), Vector3(-1.38, 0, 0.52))
	var landing := at * Transform3D(Basis(Vector3.UP, -0.25), Vector3(-1.48,0,0.25))
	var now := {"how":"foot","at":feet,"car":car,"wheel":Car.rim_angle(car.wheel_angle)}
	you.step(DT, now)
	var worst := 0.0
	var joint := ""
	for action in ["in", "out"]:
		var start := events.size()
		var opened := 0.0
		now.how = action
		now.at = at
		now.landing = landing
		var prior := {}
		for i in 98:
			if i == 96:
				now.how = "car" if action == "in" else "foot"
				now.at = at if action == "in" else landing
			for name in ["Head","L_Hand","R_Hand","Pelvis","L_Toe0","R_Toe0"]:
				prior[name] = point(name)
			you.step(DT, now)
			for name in prior:
				var jump := point(name).distance_to(prior[name])
				if jump > worst:
					joint = str(action, " ",name, " ", i)
					worst = jump
			opened = maxf(opened, car.doors.get("door-fl",0))
		check(events.size() == start + 1 and events[-1] == action, "finish once in 1.6s")
		check(opened > 0.99 and car.doors.get("door-fl",1) == 0, "opened then closed")
	print("largest boarding step ", joint, " ", worst)
	check(worst < 0.19, "boarding jump")
	for action in ["in","out"]:
		now.how = action
		now.at = at
		you.step(0.66, now)
		check(car.doors["door-fl"] > 0.6, "door before cut")
		you.cut()
		you.cut()
		check(car.doors["door-fl"] == 0, "door after cut")
	check(events == ["in","out","in","out"], "cut ends once")
	you.finished.disconnect(done)


# A fast stop while crossing from run to walk used to release the pelvis
# correction in one frame. A slower frame rate hid it.
func rates() -> void:
	var slip := 0.0
	var head_speed := 0.0
	for hz in [30,60,120]:
		var dt: float = 1.0 / hz
		for speed in [0.2,0.6,1.0,1.7,2.0,2.5,3.0,3.8,4.0]:
			var at := Transform3D.IDENTITY
			var previous := Vector3.INF
			var contact := [Vector3.INF, Vector3.INF]
			for frame in range(4 * hz):
				var v := minf(speed, minf(frame * dt, 4.0 - frame * dt) * 6.0)
				at.origin.z -= v * dt
				you.step(dt, {"how":"foot", "at":at, "speed":v, "running":v > 2.4})
				var head := point("Head")
				if previous.is_finite(): head_speed = maxf(head_speed, head.distance_to(previous) / dt)
				previous = head
				for i in 2:
					var p := point(["L_Toe0","R_Toe0"][i])
					if not you._legs[i].anchor.is_finite(): contact[i] = Vector3.INF
					elif contact[i].is_finite(): slip = maxf(slip, p.distance_to(contact[i]))
					else: contact[i] = p
	print("30/60/120 Hz slip ", slip, " head m/s ", head_speed)
	check(slip < 0.003 and head_speed < 6.0, "foot or pelvis jumps")
