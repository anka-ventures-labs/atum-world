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
	for id in ["pf"]:
		if not you.open("res://assets/people/players/" + id):
			quit(1)
			return
		check(not you.open("res://assets/people/players/absent"), "absent")
		print(id)
		walk()
		uneven()
		drive(car)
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
		for side in ["L_", "R_"]:
			var knuckle := frame.affine_inverse() * point(side+"Finger21") - center
			var fixed := knuckle.rotated(axis,-turn)
			far = maxf(far, Vector2(knuckle.slide(axis).length() - wheel.radius, knuckle.dot(axis)).length())
			if not anchors.has(side): anchors[side] = fixed
			error = maxf(error,fixed.distance_to(anchors[side]))
			var end := frame.affine_inverse() * point(side+"Finger02") - center
			thumb = minf(thumb, Vector2(end.slide(axis).length() - wheel.radius, end.dot(axis)).length())
	print("rim drift ", error, " thumb distance ", thumb, " finger distance ", far)
	check(error < 0.015 and far < 0.042 and thumb > wheel.section, "wheel grip")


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
