extends SceneTree
## Angular seat motion, deployment direction and a spent bag after a second strike.
const Response:=preload("res://tools/impact/response5.gd")
const Shell:=preload("res://addons/anka_world/vehicles/free_chassis.gd")
const DT:=1./60.
var failed:=false

func _initialize() -> void: run.call_deferred()

func check(ok:bool,why:String) -> void:
	if ok: return
	failed=true
	push_error(why)

func pulse(state,rate:int) -> void:
	var load:=0.
	var pressure:=0.
	var max_travel:=0.
	for i in rate:
		var dv:=Vector3(.9,0.,3.55)*60./rate if i<rate/15 else Vector3.ZERO
		state.advance(dv,1./rate)
		load=maxf(load,state.bag_load)
		pressure=maxf(pressure,state.pressure)
		max_travel=maxf(max_travel,state.skull.x)
	print("Rate ",rate," load N ", load," pressure ",pressure," travel m ",max_travel)
	check(state.deployed and state.pretensioned and pressure>.91,"No deployment")
	check(load>300. and load<=2950. and max_travel<.23,"Bag load missed or excessive")
	check(state.pressure==0. and state.skull.length()<.001,"Bag or head failed to settle")
	var spent:float=state.age
	state.advance(Vector3.BACK*12.,1./rate)
	check(state.pressure==0. and state.age>spent,"Second deployment")

func vehicle(model:String,actor:String,yaw:float):
	var car:=Shell.Car.new()
	root.add_child(car)
	car.open("res://assets/cars/"+model,{"driver":"res://assets/people/rocketbox/"+actor,"throws":false,"probe":false})
	var shell:=Shell.new()
	root.add_child(shell)
	shell.car=car
	shell.dynamics6=true
	shell.rotation.y=yaw
	shell.linear_velocity=-shell.global_basis.z*20.
	return shell

func run() -> void:
	var response:=Response.new()
	if not "advanced" in response:
		check(false,"No front airbags")
		quit(1)
		return
	for rate in [60,120,240]:
		var s:=Response.Restraint.new()
		s.frontal=true
		pulse(s,rate)
	for axis in [Vector3.RIGHT,Vector3.FORWARD,Vector3.UP,Vector3.BACK*.025]:
		var s:=Response.Restraint.new()
		s.frontal=true
		for i in 60: s.advance(axis*4.,DT)
		check(not s.deployed,"Rear, vertical, lateral or braking fired front bag")
	var a=vehicle("defender_110","m08",.93)
	var b=vehicle("volvo_s90","m09",-.43)
	var trial:={"player":a,"crowd":[]}
	response.advanced=true
	response.attach(a)
	response.attach_other(b)
	response.tick(trial,DT)
	check(response.travel==0. and response.occupants().size()==3,"Missing occupant or startup pulse")
	var camera:=Camera3D.new()
	root.add_child(camera)
	response.cabin(camera,a)
	var rider=response.passenger._pose.get_parent().mesh.surface_get_arrays(0)
	var ring:=false
	for i in rider[Mesh.ARRAY_INDEX]:
		if rider[Mesh.ARRAY_TEX_UV][i].y>.97: ring=true
	check(not ring,"Passenger still has wheel")
	var gap:=0.
	for i in 7:
		if i<4:
			a.linear_velocity+=a.global_basis*Vector3(-1.,0.,3.)
			a.angular_velocity+=Vector3.UP*.87
			b.linear_velocity+=b.global_basis*Vector3(3.,0.,0.)
		response.tick(trial,DT)
		gap=maxf(gap,response.restraint.skull.distance_to(response.passenger.restraint.skull))
	print("Seats ",response.occupants()," gap ",gap)
	check(gap>.01 and response.max_belt>1000. and response.travel>.09,"Missing independent inertia or tension")
	check(response.deployed and response.passenger.deployed and not response.other.deployed,"Wrong seat activation")
	check(response.bag.visible and response.passenger.bag.visible and not response.other.bag.visible,"Missing fabric")
	var saved:=response.occupants()
	for shell in [a,b]:
		shell.linear_velocity=Vector3.ZERO
		shell.angular_velocity=Vector3.ZERO
	response.restore_bags(saved)
	response.tick(trial,DT)
	var after:=response.occupants()
	for i in 3:
		check(after[i].deployed==saved[i].deployed and after[i].peak_belt==saved[i].peak_belt,"Lost bag on reload")
		check(after[i].head==0. and after[i].pressure==0. and after[i].belt==0.,"Load replayed an impulse")
	check(response.bag.visible and response.passenger.bag.visible and not response.other.bag.visible,"Missing spent bag")
	for item in [a,b]:
		item.car.free()
		item.free()
	camera.free()
	if not failed: print("ANKA RESTRAINTS8 OK")
	quit(int(failed))
