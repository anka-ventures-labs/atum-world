extends SceneTree
## Two opted-in cars in free space, with gravity and damping off. These
## launch poses and masses are invented fixtures, not vehicle test ratings.
const Shell:=preload("res://addons/anka_world/vehicles/free_chassis.gd")
const Wreck:=preload("res://addons/anka_world/vehicles/wreck.gd")
var failed:=false
var stage:Node3D
var events:=[]

func _initialize() -> void: run.call_deferred()

func check(ok:bool,message:String) -> void:
	if ok: return
	failed=true
	push_error(message)

func spawn(model:String,kg:float,p:Vector3,yaw:float,speed:float,enabled:=true):
	var view:=Shell.Car.new()
	stage.add_child(view)
	var path:="res://assets/cars/"+model
	view.open(path,{"throws":false,"probe":false})
	view.wear(Wreck.new(path))
	view.wreck.mortal=false
	view.rotation.y=yaw
	view.position=p
	var body=Shell.new()
	body.collision_layer=2
	body.collision_mask=2
	body.adaptive=true
	body.dynamics6=true
	body.pair_crush=enabled
	body.gravity_scale=0.
	stage.add_child(body)
	body.take(view,-view.basis.z*speed,kg)
	body.linear_damp=0.
	body.angular_damp=0.
	body.collision.connect(func(at,_speed,energy): events.append([at,energy]))
	return body

func momentum(body:RigidBody3D) -> Vector3:
	return body.linear_velocity*body.mass

func kinetic(body:RigidBody3D) -> float:
	var w:=body.angular_velocity
	var turn:=0.
	if w.length_squared()>.000001:
		turn=w.dot(body.get_inverse_inertia_tensor().inverse()*w)
	return .5*(body.mass*body.linear_velocity.length_squared()+turn)

func strike(kind:String,side:=1.,reverse_order:=false) -> Array:
	stage=Node3D.new()
	root.add_child(stage)
	events.clear()
	var a
	var b
	if not reverse_order:
		a=spawn("defender_110",2350.,Vector3(0,0,10.),0.,18.)
	if kind=="cross":
		b=spawn("volvo_s90",2040.,Vector3(-4.82*side,0.,0.),-side*PI*.5,9.)
	elif kind=="front":
		b=spawn("volvo_s90",2040.,Vector3(0.,0.,-5.),PI,11.)
	else:
		b=spawn("volvo_s90",2040.,Vector3.ZERO,0.,4.)
	if reverse_order:
		a=spawn("defender_110",2350.,Vector3(0,0,10.),0.,18.)
	var before:=momentum(a)+momentum(b)
	var start:=kinetic(a)+kinetic(b)
	var last:=0.
	var advances:=0
	for i in 58:
		await physics_frame
		if a.pair.work>last+10.: advances+=1
		last=a.pair.work
		if a.pair.hits>0 and not a.pair.active: break
	var delta:float=(momentum(a)+momentum(b)-before).length()
	var used:float=a.pair.work+b.pair.work
	var after:=kinetic(a)+kinetic(b)
	print("Pair ",kind," mirror ",side," reverse ",reverse_order," work ",a.pair.work," / ",b.pair.work," steps ",advances," momentum error ",delta," kinetic ",start," -> ",after)
	check(a.pair.hits==1 and b.pair.hits==1 and events.size()==2,"Expected a single impact and one report per chassis")
	check(not a.pair.active and not b.pair.active and a.get_collision_exceptions().is_empty() and b.get_collision_exceptions().is_empty(),"A pair leaked its collision exception")
	check(a.pair.ticks>=2 and advances>=2 and a.pair.elapsed>.025 and a.pair.elapsed<.14,"No progressive strike")
	check(a.pair.impulse.is_equal_approx(-b.pair.impulse) and delta<1.,"Unbalanced impulse")
	check(after+used<=start*1.01 and used>10000.,"Work and residual energy exceed input")
	check(a.pair.work==b.pair.other_work and b.pair.work==a.pair.other_work,"Loss duplicated between shells")
	check(a.pair.face==Wreck.FRONT and a.car.wreck.depth[0]>.04 and b.car.wreck.depth[b.pair.face]>.05,"Missing crush or wrong face")
	if kind=="cross":
		check(b.pair.face==(Wreck.RIGHT if side>0. else Wreck.LEFT) and b.pair.work>a.pair.work*1.5,"Missed the softer side panel")
		check(absf(b.angular_velocity.y)>.6,"No off-centre rotation")
	else:
		check(b.pair.face==(Wreck.REAR if kind=="rear" else Wreck.FRONT),"Incorrect end response")
		check(absf(a.linear_velocity.z+18.)<absf(b.linear_velocity.z-(11. if kind=="front" else -4.)),"Heavier car took a greater speed change")
		if kind=="rear": check(a.pair.work>b.pair.work*1.5,"Rear stiffness ignored")
		else: check(absf(a.pair.work-b.pair.work)<500.,"Same law should share work equally")
	var result:=[a.pair.work,b.pair.work,b.angular_velocity.y]
	if kind=="rear":
		var prior:float=a.car.wreck.depth[0]
		for i in 21: await physics_frame
		a.global_transform=Transform3D(Basis.IDENTITY,Vector3(0,0,10))
		b.global_transform=Transform3D.IDENTITY
		a.linear_velocity=Vector3.FORWARD*21.
		b.linear_velocity=Vector3.FORWARD*4.
		a.angular_velocity=Vector3.ZERO
		b.angular_velocity=Vector3.ZERO
		for i in 34: await physics_frame
		print("Second strike ",prior," -> ",a.car.wreck.depth[0])
		check(events.size()==4 and a.pair.hits==2 and a.car.wreck.depth[0]>prior+.01,"Lost a real second hit or prior damage")
	stage.free()
	await process_frame
	return result

func edge_cases() -> void:
	for kind in ["ignored","excluded","retired","disabled","legacy"]:
		stage=Node3D.new()
		root.add_child(stage)
		events.clear()
		var a=spawn("model_y",2100.,Vector3(0.,0.,8.),0.,15.)
		var b=spawn("volvo_s90",2040.,Vector3.ZERO,0.,0.,kind!="legacy")
		if kind=="ignored":
			a.collision_mask=0
			b.collision_mask=0
		if kind=="excluded": b.add_collision_exception_with(a)
		for i in 35:
			await physics_frame
			if kind=="disabled" and a.pair.active:
				b.collision_mask=0
				a.collision_mask=0
				await physics_frame
				break
			if kind=="retired" and a.pair.active:
				b.retire_mechanics()
				break
		if kind in ["retired","disabled"]:
			check(a.pair.hits==1 and not a.pair.active and a.get_collision_exceptions().is_empty(),"Disabling a pair left an exception")
		else:
			check(a.pair.hits==0,"Collision mask, external exception or opt-out bypassed")
			if kind=="legacy": check(events.size()>=2,"Legacy Jolt contact lost")
			else: check(not events,"Bypassed pre-existing exclusion")
		stage.free()
		await process_frame

# The middle body must be released to accept the second impact.
func queue_impact() -> void:
	stage=Node3D.new()
	root.add_child(stage)
	events.clear()
	var a=spawn("defender_110",2350.,Vector3(0.,0.,12.),0.,23.)
	var b=spawn("volvo_s90",2040.,Vector3(0.,0.,5.),0.,1.)
	var c=spawn("volvo_s90",2040.,Vector3(0.,0.,-3.),0.,0.)
	var launch:=momentum(a)+momentum(b)+momentum(c)
	var energy:=kinetic(a)+kinetic(b)+kinetic(c)
	for i in 102: await physics_frame
	var loss:=energy-kinetic(a)-kinetic(b)-kinetic(c)
	var error:=launch.distance_to(momentum(a)+momentum(b)+momentum(c))
	print("Queue ",a.pair.hits," / ",b.pair.hits," / ",c.pair.hits," energy lost ",loss," drift ",error)
	check(a.pair.hits>0 and b.pair.hits>=2 and c.pair.hits>0 and c.linear_velocity.z< -1.,"Missed queue impact")
	check(loss>0. and error<launch.length()*.001,"Energy or momentum error in queue")
	for car in [a,b,c]:
		check(not car.pair.active and car.get_collision_exceptions().is_empty(),"Lingering queue exemption")
	stage.free()
	await process_frame

# Optional, since callback intervals also measure any concurrent work.
func timing() -> void:
	for enabled in [false,true,true,false,false,true,true,false]:
		stage=Node3D.new()
		root.add_child(stage)
		events.clear()
		spawn("defender_110",2350.,Vector3(0,0,10.),0.,18.,enabled)
		spawn("volvo_s90",2040.,Vector3(-4.82,0.,0.),-PI*.5,9.,enabled)
		var samples:=[]
		var last:=Time.get_ticks_usec()
		for i in 44:
			await physics_frame
			var now:=Time.get_ticks_usec()
			if i>4: samples.append((now-last)/1000.)
			last=now
		var pulse:=samples.slice(15,23)
		var total:=0.
		for dt in pulse: total+=dt
		samples.sort()
		print("TIMING ",enabled," peak ",samples[-1]," p95 ",samples[-3]," contact8 ",total," frames ",pulse," events ",events.size())
		stage.free()
		await process_frame

func run() -> void:
	var probe:=Shell.new()
	var ok:bool="pair_crush" in probe
	probe.free()
	if not ok:
		push_error("Missing moving contact integration")
		quit(1)
		return
	if OS.get_cmdline_user_args().has("timing"): await timing()
	var cross:=await strike("cross")
	var mirror:=await strike("cross",-1.)
	var reverse:=await strike("cross",1.,true)
	for i in 2:
		check(absf(cross[i]-mirror[i])<50. and absf(cross[i]-reverse[i])<50.,"Order or symmetry changed the work split")
	check(absf(cross[2]+mirror[2])<.08,"Mirroring did not reverse spin")
	await strike("front")
	await strike("rear")
	await edge_cases()
	await queue_impact()
	if not failed: print("ANKA PAIRS8 OK")
	quit(int(failed))
