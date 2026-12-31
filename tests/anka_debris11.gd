extends "anka_fragments9.gd"
## Independent releases under Jolt. Prescribe travel only at the launch
## plane, after a stock joint or hub has already released the real mesh.
const Y := "res://assets/cars/model_y"
const ROVER := "res://assets/cars/defender_110"
const STEP := 1./60.


func donor(folder: String, x: float, weighted := false) -> Car:
	var view := Car.Car.new()
	lot.add_child(view)
	view.open(folder,{"throws":false,"probe":false})
	view.wear(Car.Car.Wreck.new(folder))
	view.position = Vector3(x,0.,0.)
	var shell := Car.new()
	shell.gravity_scale = 0.
	shell.collision_layer = 2
	shell.collision_mask = 31
	shell.adaptive = true
	shell.dynamics6 = true
	shell.multi_crush = true
	shell.pair_crush = true
	shell.assemblies = true
	shell.set("weighted",weighted)
	lot.add_child(shell)
	shell.take(view,Vector3.ZERO,2350.)
	lot.cars.append(shell)
	return shell


func taps(y: Car, rover: Car) -> void:
	var nose := Vector3(.5,.7,-2.)
	var door := Vector3(-.9,.75,-.1)
	var tail := Vector3(-.58,.4,2.)
	y.load_panels(y.to_global(nose),Vector3.BACK*7.*y.mass)
	rover.load_panels(rover.to_global(tail),Vector3.FORWARD*6.*rover.mass)
	for i in 20: await physics_frame
	y.load_panels(y.to_global(nose),Vector3.BACK*13.*y.mass)
	rover.load_panels(rover.to_global(tail),Vector3.FORWARD*7.*rover.mass)
	for i in 24: await physics_frame
	y.load_panels(y.to_global(door),Vector3.RIGHT*3.*y.mass)
	for i in 16: await physics_frame
	for j in 3:
		y.load_panels(y.to_global(door),Vector3.RIGHT*3.7*y.mass)
		for i in 14: await physics_frame
	y.mechanics.impact(y,y.wheels["wheel-fr"].at,Vector3.BACK,550000.)
	for i in 4: await physics_frame


func upward_hits(wheel: RigidBody3D, bin: Prop) -> void:
	var victim := donor(Y,44.,true)
	victim.max_contacts_reported = 0
	var guard := Guard.new()
	guard.heavy = true
	wheel.global_transform = Transform3D(Basis.IDENTITY,Vector3(43.62,-4.,-.40))
	wheel.angular_velocity = Vector3.ZERO
	wheel.linear_velocity = Vector3.UP*24.
	wheel.sleeping = false
	guard.track(wheel)
	for i in 30:
		await physics_frame
		lot.clock += STEP
		guard.tick(lot,STEP)
	var loads = victim.get("shell_load")
	print("Hub work ",guard.work," J floor ",loads.floor_crush," roof ",loads.roof)
	check(loads.hits==1 and loads.floor_crush>0. and loads.roof==0.,"Upward hub strike missed the rails")
	# Reuse the loose bin body to exercise the missed fixture fallback.
	bin.body.global_transform = victim.global_transform * Transform3D(Basis.IDENTITY,Vector3(.32,-5.,.68))
	bin.body.angular_velocity = Vector3.ZERO
	bin.body.linear_velocity = victim.global_basis.y*30.
	bin.body.sleeping = false
	for i in 22:
		await physics_frame
		lot.clock += STEP
		guard.tick(lot,STEP)
	print("Fixture hits ",loads.hits," floor ",loads.floor_crush," roof ",loads.roof)
	check(loads.hits==2 and loads.roof==0.,"Loose fixture damaged the wrong face")


# Exercise the damage budget with a separate wave of identical proxy
# fragments. Jolt must still knock over all twelve bins on the same tick.
func overload(y: Car) -> void:
	var guard := Guard.new()
	guard.heavy = true
	var bins := []
	for i in 12:
		var prop := Prop.new("bin")
		prop.position=Vector3(60.+4.*i,0.,0.)
		lot.add_child(prop)
		bins.append(prop)
		lot.fixtures.append(prop)
		var part := RigidBody3D.new()
		part.mass = 12.
		part.collision_layer = 2
		part.collision_mask = 31
		part.gravity_scale = 0.
		part.position = prop.position + Vector3(0.,.52,3.)
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		part.add_child(shape)
		lot.add_child(part)
		part.linear_velocity = Vector3.FORWARD*14.
		y.mounts.loose["test-"+str(i)] = part
		guard.track(part)
	for i in 16:
		await physics_frame
		lot.clock += STEP
		guard.tick(lot,STEP)
	check(guard.secondary==8 and guard.skipped==4,"Per-tick damage cap failed")
	for prop in bins: check(prop.broken,"Damage cap blocked physical response")


func play() -> void:
	var watch = Guard.new()
	if not "heavy" in watch:
		check(false,"No heavy debris option")
		quit(1)
		return
	check(not watch.heavy, "Changed default contact mode")
	watch.heavy = not "baseline" in OS.get_cmdline_user_args()
	root.add_child(lot)
	var y := donor(Y,-30.)
	var rover := donor(ROVER,-54.)
	await taps(y,rover)
	if not y.mounts.loose.has_all(["door-fl","bonnet","bumper"]) or not rover.mounts.loose.has("exhaust-l"):
		check(false,"Missing detached body "+str([y.mounts.loose.keys(),rover.mounts.loose.keys()]))
		lot.free()
		quit(1)
		return
	var target := rig(0.)
	var spare := rig(32.)
	spare.max_contacts_reported = 0
	var pane := Pane.new(Vector2(4.,2.),248)
	pane.position = Vector3(8.,0.,0.)
	pane.layer = 4
	pane.mask = 31
	pane.threaded = false
	pane.most = 15
	lot.add_child(pane)
	var bin := Prop.new("bin")
	bin.position = Vector3(16.,0.,0.)
	lot.add_child(bin)
	lot.fixtures.append(bin)
	var sign := Prop.new("sign")
	sign.position = Vector3(24.,0.,0.)
	lot.add_child(sign)
	lot.fixtures.append(sign)
	var parts := [y.mounts.loose["door-fl"],y.mounts.loose.bonnet,y.mounts.loose.bumper,
		rover.mounts.loose["exhaust-l"],y.mechanics.loose["wheel-fr"]]
	var kinetic := 0.
	for i in parts.size():
		var part: RigidBody3D = parts[i]
		var way := Vector3.RIGHT if i in [0,4] else Vector3.FORWARD
		part.global_transform = Transform3D(Basis.IDENTITY,Vector3(i*8.,.69,0.)-way*4.)
		part.gravity_scale = 0.
		part.linear_velocity = way*17.
		part.angular_velocity = Vector3.ZERO
		part.sleeping = false
		kinetic += .5*part.mass*part.linear_velocity.length_squared()
		if watch.heavy or i==4: watch.track(part)
		check(part.get_collision_exceptions().has(rover if i==3 else y),"Missing donor exclusion")
	var times := []
	for i in 55:
		await physics_frame
		lot.clock += STEP
		var t := Time.get_ticks_usec()
		watch.tick(lot,STEP)
		times.append(Time.get_ticks_usec()-t)
		var old: int = watch.secondary
		watch.tick(lot,STEP)
		check(old==watch.secondary,"Applied same tick twice")
	times.sort()
	print("Secondary ",watch.secondary," work ",watch.work," J peak ",watch.peak," fixture ",bin.broken," ",sign.broken," pane ",pane.shattered)
	print("Marks ",lot.marks," crush ",target.car.wreck.depth," ",spare.car.wreck.depth)
	print("Debris us median/p95/max ",times[27],"/",times[52],"/",times[-1])
	if not watch.heavy:
		print("ANKA DEBRIS11 BASELINE")
		lot.free()
		quit(int(failed))
		return
	check(watch.secondary==5 and watch.skipped==0,"Missing hit or double-spent manifold")
	var lanes := {}
	for mark in lot.marks: lanes[roundi(mark[1].x/8.)] = true
	check(lanes.has_all([0,1,2,3,4]),"Missing impact location")
	check(pane.shattered and bin.broken and not sign.broken,"Unexpected glass or bolt response")
	check(watch.dents==2 and not target.car.wreck.whole() and not spare.car.wreck.whole(),"Panel or hub missed a shell")
	check(watch.work>0. and watch.work<=kinetic and watch.peak<=.5*32.*17.*17.,"Impossible impact work")
	check(target.linear_velocity.length()<.48 and spare.linear_velocity.length()<.48,"Second impulse on target")
	await upward_hits(parts[4], bin)
	await overload(y)
	lot.free()
	if not failed: print("ANKA DEBRIS11 OK")
	quit(int(failed))
