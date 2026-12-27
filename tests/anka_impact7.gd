extends SceneTree
## Regressions for quarter-width contact, repeated hits, and normal velocity.
const Shell:=preload("res://addons/anka_world/vehicles/free_chassis.gd")
const Wreck:=preload("res://addons/anka_world/vehicles/wreck.gd")
const Barrier:=preload("res://tools/impact/barrier7.gd")
const POST:=4
const GLANCE:=5
const MODEL:="res://assets/cars/model_y"
const OTHER:="res://assets/cars/volvo_s90"
var failed:=false
var events:=0
var energy:=0.

func _initialize() -> void: run.call_deferred()

func check(ok:bool,why:String) -> void:
	if ok: return
	failed=true
	push_error(why)

func profile(w:Wreck) -> Array:
	var out:=[]
	for x in [-.695,-.417,-.139,.139,.417,.695]:
		var i:=clampi(roundi((x-w.form.from.x)/w.form.step.x),0,w.form.many.x-1)
		var deep:=INF
		for j in range(1,4): deep=minf(deep,w.form.near[0][i+j*w.form.many.x])
		out.append(1000.*w.at(Vector3(x,.5,w.form.from.z+deep)).z)
	return out

func sweep() -> void:
	for side in [-1,1]:
		var worst:=0.
		var prior:=[]
		var flat:=[]
		for mm in range(363,379):
			var w:=Wreck.new(MODEL)
			w.continuous_front=true
			w.press(Vector3(side*.6375,.5,-2.36),Vector3.BACK,270498.,{"wide":mm*.001})
			var current:=profile(w)
			if prior:
				for i in 6: worst=maxf(worst,absf(current[i]-prior[i]))
				check(flat==w.flat.keys(),"Tyre flipped at %d mm"%mm)
			prior=current
			flat=w.flat.keys()
		print("Side ",side," max mm per 1 mm ",worst," flat ",flat)
		check(worst<8.,"Column discontinuity")
		var restored:=Wreck.new(MODEL)
		restored.continuous_front=true
		var w:=Wreck.new(MODEL)
		w.continuous_front=true
		w.press(Vector3(side*.6375,.50,-2.36),Vector3.BACK,270498.,{"wide":.378})
		restored.restore(w.state())
		check(profile(restored)==prior,"Reload shifted local crush")

func hit(_p:Vector3,_speed:float,joules:float) -> void:
	events+=1
	energy+=joules

func fire(mode:int,model:String,kmh:float,angle:=0.,compound:=false) -> void:
	var stage:=Node3D.new()
	root.add_child(stage)
	var car:=Shell.Car.new()
	stage.add_child(car)
	car.open(model,{"throws":false,"probe":false})
	car.wear(Wreck.new(model))
	car.wreck.mortal=false
	car.rotation.y=angle
	car.position=car.basis.z*10.
	var stop:=Barrier.new()
	stop.rotation.y=angle
	if mode==POST:
		# Synthetic 260 mm post with the front face on the wall plane.
		stop.collision_layer=8
		var holder:=CollisionShape3D.new()
		var post:=BoxShape3D.new()
		post.size=Vector3(.26,1.6,.26)
		holder.shape=post
		holder.position=Vector3(0.,.8,-.13)
		stop.add_child(holder)
		car.position.z=6.
	else:
		stop.build(Barrier.WALL if mode==GLANCE else mode,car.sheet.size[1],false)
		if mode==GLANCE:
			car.rotation.y=.87
			car.position=car.basis.z*8.-Vector3.RIGHT*1.4
	if compound:
		var extra:=CollisionShape3D.new()
		extra.shape=SphereShape3D.new()
		extra.position=Vector3(0.,5.,0.)
		stop.add_child(extra)
	stage.add_child(stop)
	var shell:=Shell.new()
	shell.collision_layer=2
	shell.collision_mask=31
	shell.adaptive=true
	shell.dynamics6=true
	shell.yield_mask=8
	stage.add_child(shell)
	shell.take(car,-car.basis.z*kmh/3.6,2163.5)
	events=0
	energy=0.
	shell.collision.connect(hit)
	var retained:=0.
	if mode==POST:
		for i in 52:
			await physics_frame
			check(shell.position.z>0.,"Crossed the post on first hit")
		retained=car.wreck.depth[0]
		check(events==1 and retained>.05 and shell.pulse.applied>0.,"First post strike")
		check(absf(shell.pulse.half_width-.13)<.01,"Post width estimate")
		check(shell.get_collision_exceptions().is_empty(),"First post contact never released")
		# Relaunch the same shell after rebound without resetting the damage.
		shell.global_transform=Transform3D(Basis.IDENTITY,Vector3(0.,0.,6.))
		shell.angular_velocity=Vector3.ZERO
		shell.linear_velocity=Vector3.FORWARD*kmh/3.6
		events=0
		energy=0.
	var steps:=0
	var delta:=0.
	var previous:=retained
	var speeds:=[]
	var through:=0.
	for i in 73:
		await physics_frame
		var speed:float=-shell.linear_velocity.dot(stop.basis.z)*3.6
		var depth:float=car.wreck.depth[0]
		if mode==POST: check(depth>=retained,"Nose healed on second approach")
		if depth>previous+.0001:
			steps+=1
			speeds.append(roundi(speed*10.)*.1)
			delta=maxf(delta,depth-previous)
		previous=depth
		through=minf(through,shell.position.dot(stop.basis.z))
		if i==37 and mode==Barrier.WALL and not compound and model==MODEL:
			check(speed< -7. and speed> -17.,"Excessive or missing rebound")
	var c:=profile(car.wreck)
	print(model," mode ",mode," updates ",steps," v ",speeds," profile ",c," events ",events," total ",energy)
	check(events==1 and energy>5000. and energy<=.501*2163.5*pow(kmh/3.6,2.),"Spent contact twice")
	check(shell.get_collision_exceptions().is_empty(),"Temporary exception survived release")
	check(shell.linear_velocity.is_finite() and car.wreck.depth[3 if mode==GLANCE else 0]>0.,"No physical damage")
	if mode==GLANCE or compound:
		check(shell.pulse.applied==0. and through>=0.,"Rigid fallback bypassed")
	else:
		if mode==POST:
			check(through>=0. and previous>retained+.05 and steps>=2,"Second post strike")
		else: check(steps>=3 and shell.pulse.applied>0.,"Instant reversal")
		check(shell.pulse.elapsed>.03 and shell.pulse.elapsed<.14,"Unbounded compression")
		if mode==Barrier.WALL and model==MODEL:
			var average:float=(.5*c[0]+c[1]+c[2]+c[3]+c[4]+.5*c[5])/5.
			check(absf(average-408.7)<24. and delta<.34,"Lost full-width calibration")
		elif mode in [Barrier.LEFT,Barrier.RIGHT]:
			var far:=5 if mode==Barrier.LEFT else 0
			check(c[far]<75. and c[5-far]>360.,"Quarter overlap reached opposite corner")
		if mode==Barrier.WALL: check(through>=0.,"Ran through the wall")
	stage.free()
	await process_frame

func run() -> void:
	var sample:=Wreck.new(MODEL)
	if not "continuous_front" in sample:
		check(false,"Missing continuous contact")
		quit(1)
		return
	var road:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	shape.shape=WorldBoundaryShape3D.new()
	road.add_child(shape)
	root.add_child(road)
	sweep()
	await fire(Barrier.WALL,MODEL,57.394)
	await fire(Barrier.LEFT,MODEL,65.06)
	await fire(Barrier.RIGHT,MODEL,65.06)
	await fire(Barrier.WALL,OTHER,53.,.63)
	await fire(Barrier.WALL,MODEL,56.,0.,true)
	await fire(POST,MODEL,36.)
	await fire(GLANCE,MODEL,53.)
	if not failed: print("ANKA IMPACT7 OK")
	quit(int(failed))
