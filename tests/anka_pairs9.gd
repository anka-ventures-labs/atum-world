extends "anka_pairs8.gd"
## Two striking cars reach opposite, offset stations on the same third
## vehicle. Fixture geometry is synthetic. Gravity and damping are off.
var multi:=true
var benchmark:=false
var trials:=0
var both:=0
var worst_drift:=0.
var worst_ratio:=0.
var min_work:=INF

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
	body.multi_crush=multi
	body.gravity_scale=0.
	stage.add_child(body)
	body.take(view,-view.basis.z*speed,kg)
	# Keep the three-body system closed during the energy measurement.
	# Wheel breakaway has a separate driving test.
	body.mechanics=null
	body.tyres=null
	body.linear_damp=0.
	body.angular_damp=0.
	body.collision.connect(func(at,_speed,energy): events.append([at,energy]))
	return body

func striker(centre,side:float,mirror:float,angle:float,speed:float):
	var yaw:float=-mirror*deg_to_rad(angle)+(PI if side<0. else 0.)
	var body=spawn("volvo_s90",2040.,Vector3.ZERO,yaw,speed)
	var h:Vector3=body.pair._half
	var corner:Vector3=body.pair._mid+Vector3(mirror*h.x,0.,-h.z)
	var target:Vector3=centre.pair._mid+Vector3(-side*mirror*centre.pair._half.x,0.,-.65*side)
	body.position=target-body.basis*corner-body.linear_velocity*.121
	body.position.y=0.
	return body

func sandwich(angle:float,speed:float,mirror:=1.,reverse:=false,interrupt:=false) -> Array:
	stage=Node3D.new()
	root.add_child(stage)
	events.clear()
	var c=spawn("defender_110",2350.,Vector3.ZERO,0.,0.)
	var a=striker(c,-1. if reverse else 1.,mirror,angle,speed)
	var b=striker(c,1. if reverse else -1.,mirror,angle,speed)
	var launch:=momentum(a)+momentum(b)+momentum(c)
	var start:=kinetic(a)+kinetic(b)+kinetic(c)
	var changed:=false
	var loaded_spin:=0.
	var times:=[]
	var previous:=Time.get_ticks_usec()
	for i in 24:
		await physics_frame
		var now:=Time.get_ticks_usec()
		times.append(.001*(now-previous))
		previous=now
		if c.pair.count==2: loaded_spin=c.angular_velocity.y
		if c.pair.count==2 and interrupt and not changed:
			a.retire_mechanics()
			changed=true
			check(c.pair.count==1 and c.pair.active and b.pair.active,"Aborted the surviving link")
		if not benchmark and c.pair.peak>0 and not c.pair.active: break
	var drift:=launch.distance_to(momentum(a)+momentum(b)+momentum(c))
	var finish:=kinetic(a)+kinetic(b)+kinetic(c)
	var work:float=c.pair.total_work+b.pair.total_work+(a.pair.total_work if a.pair else 0.)
	var ratio:float=(finish+work)/start
	if benchmark:
		var window:=times.slice(6,16)
		var total:=0.
		for sample in window: total+=sample
		window.sort()
		print("TIMING ",9 if multi else 8," across ten ",total," peak ",window[-1]," events ",events.size())
	elif interrupt:
		check(changed and events.size()==2 and c.pair.count==0 and not b.pair.active,"Surviving link did not finish")
	else:
		trials+=1
		if c.pair.peak==2 and a.pair.ticks>=2 and b.pair.ticks>=2: both+=1
		worst_drift=maxf(worst_drift,drift)
		worst_ratio=maxf(worst_ratio,ratio)
		min_work=minf(min_work,work)
		check(c.pair.peak==2 and c.pair.hits==2 and events.size()==4,"Expected two concurrent contacts at %f degrees"%angle)
		check(a.pair.ticks>=2 and b.pair.ticks>=2 and c.pair.total_work>0. and a.pair.total_work>0. and b.pair.total_work>0.,"Missing progressive strike at %f degrees"%angle)
		check(ratio<=1.01 and drift<1.,"Unbalanced impact at %f degrees, energy %.5f momentum %.5f"%[angle,ratio,drift])
		var reported:=0.
		for event in events: reported+=event[1]
		check(absf(reported-work)<.1,"Incorrect cumulative work")
		check(c.car.wreck.depth[Wreck.LEFT]>.001 and c.car.wreck.depth[Wreck.RIGHT]>.001,"Missing either side of the centre car")
		if trials<=4 or failed:
			times.sort()
			print("CONTACT ",angle," speed ",speed," ticks ",a.pair.ticks," ",b.pair.ticks," peak ",c.pair.peak," energy ",ratio," work ",work," spin ",c.angular_velocity.y," time ",times[times.size()/2]," peak ",times[-1])
	for car in [a,b,c]:
		check(car.get_collision_exceptions().is_empty(),"A collision exemption leaked")
	var result:=[work,c.angular_velocity.y,loaded_spin]
	stage.free()
	await process_frame
	return result

# Two parallel cars glide past each other with 9 m/s tangential slip.
# Only the positive approach closes a gap. A parallel near miss must
# retain the original velocity and never spend any crush work.
func sideswipe(closing:float) -> void:
	stage=Node3D.new()
	root.add_child(stage)
	events.clear()
	var c=spawn("defender_110",2350.,Vector3.ZERO,0.,6.)
	var a=spawn("volvo_s90",2040.,Vector3.LEFT*5.,0.,15.)
	a.position=Vector3(-c.pair._half.x-a.pair._half.x-.26,0.,1.15)
	a.linear_velocity.x=closing
	var before:=momentum(a)+momentum(c)
	var energy:=kinetic(a)+kinetic(c)
	var station:=0.
	for i in 20:
		await physics_frame
		if a.pair.ticks==1: station=a.pair.local_point.z
		if a.pair.hits>0 and not a.pair.active: break
	var work:float=a.pair.total_work+c.pair.total_work
	if closing>0.:
		print("Sideswipe ",closing," m/s work ",work," impulse ",a.pair.impulse," station shift ",absf(station-a.pair.local_point.z))
		check(events.size()==2 and work>200. and a.pair.face==Wreck.RIGHT and c.pair.face==Wreck.LEFT,"Sideswipe missed or struck wrong face")
		check(a.pair.ticks>1 and absf(station-a.pair.local_point.z)>.01,"Stale contact station")
		check(a.pair.impulse.z>100. and a.pair.impulse.z< -a.pair.impulse.x*.281,"Missing or excessive drag")
		check(kinetic(a)+kinetic(c)+work<=energy*1.01,"Glancing blow created energy")
	else:
		check(events.is_empty() and work==0. and a.pair.hits==0,"False sideswipe on a near miss")
	check(before.distance_to(momentum(a)+momentum(c))<1.,"Sideswipe momentum drift")
	stage.free()
	await process_frame

# Alternating order removes most warm-up drift. Timings include bending
# and panel checks. Simulation, mesh uploads and engine callbacks are out.
func batch_times() -> void:
	for model in ["defender_110","volvo_s90","model_y"]:
		var samples:=[[],[]]
		var bodies:=[]
		for i in 2:
			var wreck:=Wreck.new("res://assets/cars/"+model)
			wreck.continuous_front=true
			wreck.fold_corners=true
			bodies.append(wreck)
		for k in 42:
			for j in 2:
				var mode:=(j+k)%2
				var wreck:Wreck=bodies[mode]
				wreck.heal()
				var origin:Vector3=wreck.form.from
				var mark:=Vector3(origin.x+.15+.02*(k%8),.5,origin.z+.28+.04*(k%9))
				var patch:={"wide":.52,"low":.2,"high":.82,"plastic":true,"batch":bool(mode)}
				var start:=Time.get_ticks_usec()
				wreck.press(mark,Vector3.BACK,110000.,patch)
				wreck.press(mark,Vector3.RIGHT,92000.,patch)
				if mode: wreck.flush_batch()
				if k>1: samples[mode].append((Time.get_ticks_usec()-start)*.001)
			check(bodies[0]._field.to_byte_array()==bodies[1]._field.to_byte_array(),"Batched geometry differs")
		for mode in 2:
			samples[mode].sort()
			print("PRESS ",model," batch ",mode," median ",samples[mode][20]," p90 ",samples[mode][36])

func run() -> void:
	if OS.get_cmdline_user_args().has("batch"):
		batch_times()
	if OS.get_cmdline_user_args().has("timing"):
		benchmark=true
		for enabled in [false,true,true,false,false,true]:
			multi=enabled
			await sandwich(45.,16.)
		benchmark=false
	await sideswipe(2.)
	await sideswipe(0.)
	await edge_cases()
	var first:=await sandwich(45.,16.)
	var flipped:=await sandwich(45.,16.,-1.)
	var reverse:=await sandwich(45.,16.,1.,true)
	check(first[1]*flipped[1]<-.1 and absf(first[2]+flipped[2])<.08 and absf(first[2])>.3,"Mirror changed the contact stations or failed to reverse spin")
	for trial in [flipped,reverse]:
		check(absf(trial[0]-first[0])<first[0]*.01,"Creation order or mirroring changed the shared work")
	await sandwich(45.,16.,1.,false,true)
	var count:=100 if OS.get_cmdline_user_args().has("sweep") else 3
	for i in count:
		await sandwich(25.+40.*i/(count-1),13.+(i*7)%9)
	print("Concurrent ",both,"/",trials," min work ",min_work," peak KE plus work ratio ",worst_ratio," max drift ",worst_drift)
	if not failed: print("ANKA PAIRS9 OK")
	quit(int(failed))
