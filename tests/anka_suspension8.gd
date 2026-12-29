extends SceneTree
## Two measured wheel layouts on level ground with equivalent local strikes.
## The applied corner work is synthetic and independent of body crush.
const Body := preload("res://addons/anka_world/vehicles/free_chassis.gd")
const SALOON := "res://assets/cars/volvo_s90"
const UTILITY := "res://assets/cars/defender_110"
var failed := false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	if ok: return
	failed = true
	push_error(label)

func rig(x: float, folder: String, active := true) -> Body:
	var car := Body.Car.new()
	root.add_child(car)
	car.open(folder, {"throws":false,"probe":false})
	car.wear(Body.Car.Wreck.new(folder))
	car.wreck.mortal = false
	car.position = Vector3(x,0.,0.)
	var shell := Body.new()
	shell.adaptive = true
	shell.dynamics6 = true
	shell.pair_crush = active
	shell.collision_layer = 2
	shell.collision_mask = 1
	root.add_child(shell)
	shell.take(car, Vector3.FORWARD * 14., 2040. if folder == SALOON else 2350.)
	return shell

func corner(shell: Body, key: String) -> Vector3:
	var w: Dictionary = shell.wheels[key]
	var mesh: MeshInstance3D = shell.car.body.parts[key][0]
	return (mesh.transform * w.at - w.at).slide(Vector3.UP)

func run() -> void:
	var road := StaticBody3D.new()
	var floor_ := CollisionShape3D.new()
	floor_.shape = WorldBoundaryShape3D.new()
	road.add_child(floor_)
	root.add_child(road)
	var left := rig(-12.,SALOON)
	var right := rig(12.,UTILITY)
	var reference := rig(32.,SALOON,false)
	for i in 12: await physics_frame
	for car in [left, right, reference]:
		var key := "wheel-fr" if car == right else "wheel-fl"
		car.mechanics.impact(car,car.wheels[key].at,Vector3.BACK,175000.)
	for i in 14: await physics_frame
	check(not reference.mechanical_state().has("bend") and corner(reference,"wheel-fl").length()<.001,"Older chassis acquired link deformation")
	for car in [left,right]:
		var key := "wheel-fr" if car == right else "wheel-fl"
		var opposite := "wheel-fl" if car == right else "wheel-fr"
		var arm: Dictionary = car.wheels[key]
		var shift: Vector3 = car.mechanics.offset(key,car.car.wreck.wheel(key))
		var seen := corner(car,key)
		print(key, " hub shift ", shift, " seen ", seen, " drop ", car.mechanics.drop[key], " yaw ", car.rotation.y)
		check(shift.z>.12 and seen.distance_to(shift)<.001,"Wheel or hub drift")
		check(car.mechanics.drop[key]>.02 and arm.stop.position.z-arm.center.z>.12,"Spring or stop didn't follow hub")
		check(corner(car,opposite).length()<.001,"Hit crossed axle")
		check(not arm.failed and arm.load>0.,"Partial strike disabled support")
		check(car.mechanics.offset(key,Vector3.BACK*.24).is_equal_approx(Vector3.BACK*.24),"Crush and arm travel counted twice")
	check(left.rotation.y*right.rotation.y<0. and absf(left.rotation.y-reference.rotation.y)>.001,"Alignment didn't change handling")
	var motor := left.mechanics
	var wheel: Dictionary = left.wheels["wheel-fl"]
	var original: Vector3 = motor.bend["wheel-fl"]
	var saved := bytes_to_var(var_to_bytes(left.mechanical_state())) as Dictionary
	motor.impact(left,wheel.at,Vector3.BACK,130000.)
	for i in 4: await physics_frame
	check(wheel.failed and motor.connected("wheel-fl")==0. and corner(left,"wheel-fl").z>original.z+.07,"Second strike didn't buckle link")
	left.restore_mechanical(saved)
	for i in 4: await physics_frame
	check(not wheel.failed and corner(left,"wheel-fl").is_equal_approx(original),"Restore changed residual setback")
	var rim: MeshInstance3D = left.car.body.parts["wheel-fl"][0]
	var final_pose := Transform3D(rim.basis,rim.transform * wheel.at)
	var released := []
	var after := []
	left.panel_lost.connect(func(key,part):
		if key=="wheel-fl":
			released.append(left.global_transform.affine_inverse()*part.global_transform)
			after.append(left.mechanical_state()))
	motor.impact(left,wheel.at,Vector3.RIGHT,275000.)
	left.restore_mechanical(bytes_to_var(var_to_bytes(left.mechanical_state())))
	for i in 3: await physics_frame
	check(motor.loose.has("wheel-fl") and wheel.stop.disabled,"Hub stayed attached after accumulated failure")
	check(released.size()==1 and final_pose.is_equal_approx(released[0]),"Release jumped away from the damaged hub")
	if after:
		var reduced_mass := left.mass
		left.restore_mechanical(after[0])
		for i in 2: await physics_frame
		check(left.mass==reduced_mass and released.size()==1,"Restoring a released wheel detached it twice")
	left.car.wreck.heal()
	for i in 3: await physics_frame
	check(corner(left,"wheel-fl").length()<.001 and not wheel.stop.disabled and motor.drop["wheel-fl"]==0.,"Repair left deformation")
	if not failed: print("ANKA SUSPENSION8 OK")
	quit(int(failed))
