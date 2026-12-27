extends SceneTree
## Synthetic work at a single measured hub. All rigs run at 60 Hz.
const Body := preload("res://addons/anka_world/vehicles/free_chassis.gd")
const SALOON := "res://assets/cars/volvo_s90"
const UTILITY := "res://assets/cars/defender_110"
const MODEL := "res://assets/cars/model_y"
const LEFT := "wheel-fl"
const RIGHT := "wheel-fr"
var failed := false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	if ok: return
	failed = true
	push_error(label)

func rig(x: float, folder: String, enabled := true) -> Body:
	var car := Body.Car.new()
	root.add_child(car)
	car.open(folder, {"throws":false, "probe":false})
	car.wear(Body.Car.Wreck.new(folder))
	car.wreck.mortal = false
	car.position = Vector3(x,0.,0.)
	var shell := Body.new()
	shell.adaptive = true
	shell.dynamics6 = true
	shell.pair_crush = true
	shell.multi_crush = enabled
	shell.latch_failure = folder == MODEL
	shell.collision_layer = 2
	shell.collision_mask = 1
	root.add_child(shell)
	shell.take(car, Vector3.FORWARD * 14., 2040. if folder == SALOON else 2350.)
	return shell

func face(car: Body, key: String) -> Vector3:
	return car.car.body.parts[key][0].basis.x

func run() -> void:
	var road := StaticBody3D.new()
	var floor_ := CollisionShape3D.new()
	floor_.shape = WorldBoundaryShape3D.new()
	road.add_child(floor_)
	root.add_child(road)
	if "timing" in OS.get_cmdline_user_args():
		await timing()
		quit()
		return
	var left := rig(-12.,SALOON)
	var right := rig(12.,UTILITY)
	var legacy := rig(32.,SALOON,false)
	var cover := rig(50.,MODEL)
	var free := rig(68.,MODEL,false)
	for i in 12: await physics_frame
	for car in [left, right, legacy]:
		var key := RIGHT if car == right else LEFT
		car.mechanics.impact(car,car.wheels[key].at,Vector3.BACK,175000.)
		if car != legacy:
			check(car.mechanics.broken.has(key) and not car.mechanics.locked.has(key),"Did not isolate tie rod failure")
	check(legacy.mechanics.broken.is_empty() and not legacy.mechanical_state().has("locked"),"Changed 8.0")
	for i in 4: await physics_frame
	var a := face(left, LEFT)
	var b := face(left, RIGHT)
	left.steering = .26
	right.steering = -.26
	for i in 6: await physics_frame
	check(a.distance_to(face(left,LEFT)) < .001 and b.distance_to(face(left,RIGHT)) > .15,"Frozen steering followed the healthy side")
	for car in [left, right]:
		var key := RIGHT if car == right else LEFT
		car.mechanics.impact(car,car.wheels[key].at,Vector3.BACK,76000.)
		check(car.mechanics.locked.has(key) and car.mechanics.connected(key)==0.,"Seized bearing still connected")
		car.steering = 0.
	for i in 10: await physics_frame
	var w: Dictionary = left.wheels[LEFT]
	print("Left corner ", w.load, " N, tread ", w.tread, " m/s, slip ", w.slip, " force ", w.force)
	check(is_zero_approx(w.tread) and left.wheels[RIGHT].tread>5.,"Seized wheel rolled or neighbour seized")
	var snapshot := bytes_to_var(var_to_bytes(left.mechanical_state())) as Dictionary
	left.car.wreck.heal()
	check(left.mechanics.locked.is_empty() and left.mechanics.broken.is_empty(),"Repair left failures")
	left.restore_mechanical(snapshot)
	check(left.mechanics.locked.has(LEFT) and left.mechanics.broken.has(LEFT),"Lost failures on reload")
	for v in [Vector2(9.,-7.), Vector2(-5.,0.), Vector2.ZERO, Vector2(0.,.002)]:
		var force := left.mechanics.skid({}, v, 3000., 500., 1./60.)
		check(force.dot(v) <= 0. and force.length() <= 3000. and (force/30000.).length() <= v.length(),"Locked tread supplied energy")
	left.mechanics.impact(left,w.at,Vector3.RIGHT,235000.)
	for i in 3: await physics_frame
	check(left.mechanics.loose.has(LEFT) and left.mechanics.locked.is_empty() and left.mechanics.broken.is_empty(),"Detached corner retained a seizure")
	for car in [cover, free]: car.restore_panels(["bumper-fl"])
	var touches := 0
	for i in 80:
		await physics_frame
		if cover.mechanics.drag > 0.: touches += 1
		check((cover.mechanics.drag > 0.) == cover.dragging,"Drag separated from the scrape point")
	print("Scraping frames ", touches, " free ", free.linear_velocity.length(), " dragging ", cover.linear_velocity.length())
	check(touches > 12 and cover.linear_velocity.length() < free.linear_velocity.length() - .02,"Torn fascia had no road load")
	cover.restore_panels(["bumper-free"])
	for i in 3: await physics_frame
	check(cover.mechanics.drag == 0.,"Missing fascia continued dragging")
	folds(left,legacy)
	if not failed: print("ANKA MECHANICS9 OK")
	quit(int(failed))

func folds(active: Body, previous: Body) -> void:
	var a := active.car.wreck
	var b := previous.car.wreck
	var origin: Vector3 = a.form.from
	var patch := {"wide":.52,"low":.2,"high":.82,"plastic":true}
	var mark := Vector3(origin.x+.21,.5,origin.z+.34)
	for wreck in [a,b]: wreck.press(mark,Vector3.BACK,110000.,patch)
	check(a._field.to_byte_array()==b._field.to_byte_array(),"Single-face energy law changed")
	for wreck in [a,b]: wreck.press(mark,Vector3.RIGHT,92000.,patch)
	var ridge := Vector3(origin.x+.17,.87,origin.z+.48)
	var crease := a.at(ridge)-b.at(ridge)
	print("Folds ",crease)
	check(crease.y>.025 and crease.y<.125 and crease.slide(Vector3.UP).is_zero_approx(),"Corner lacked a local vertical fold")
	var far:=Vector3(-ridge.x,ridge.y,ridge.z)
	check(a.at(far).is_equal_approx(b.at(far)) and a.depth==b.depth,"Fold bled across the bonnet or changed crush")
	var saved := a.state()
	var before := a._field.to_byte_array()
	a.heal()
	a.restore(saved)
	check(before == a._field.to_byte_array(),"Fold was not restored")
	a.heal()
	var refreshed := []
	var record := func(): refreshed.append(a.loading_front)
	a.changed.connect(record)
	patch.batch = true
	a.press(mark,Vector3.BACK,110000.,patch)
	a.press(mark,Vector3.RIGHT,92000.,patch)
	check(refreshed.is_empty() and a.depth[0]>0. and a.depth[2]>0.,"Batch rebuilt the first surface or lost work")
	a.flush_batch()
	a.flush_batch()
	a.changed.disconnect(record)
	check(refreshed==[true] and before==a._field.to_byte_array(),"Batch did not build the final surface exactly once")

# Time loaded corners and one dragging cover on the same flat road.
# Excludes the initial collision. Wall time includes scheduler delays.
func timing() -> void:
	for modern in [false,true,true,false]:
		var saloon:=rig(-12.,SALOON,modern)
		var utility:=rig(12.,UTILITY,modern)
		var cover:=rig(32.,MODEL,modern)
		saloon.mechanics.impact(saloon,saloon.wheels[LEFT].at,Vector3.BACK,175000.)
		utility.mechanics.impact(utility,utility.wheels[RIGHT].at,Vector3.BACK,250000.)
		cover.restore_panels(["bumper-fl"])
		for i in 20: await physics_frame
		var elapsed:=[]
		var before:=Time.get_ticks_usec()
		for i in 120:
			await physics_frame
			var now:=Time.get_ticks_usec()
			elapsed.append(now-before)
			before=now
		elapsed.sort()
		print("TIMING failures ",modern," median us ",elapsed[60]," p90 ",elapsed[108])
		for car in [saloon,utility,cover]:
			car.car.queue_free()
			car.queue_free()
		await process_frame
