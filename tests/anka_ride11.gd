extends "anka_junction8.gd"
## Unit checks, including a compact invented vehicle and the stock Defender.
const RIDE:="res://addons/anka_world/vehicles/ride_load.gd"

func play()->void:
	if not ResourceLoader.exists(RIDE):
		check(false,"Missing ride and inertia model")
		quit(1)
		return
	var model=load(RIDE)
	var rig=model.new()
	var inertia:Vector3=model.tensor(2350.,2.803,1.5932,1.962)
	check(inertia.distance_to(Vector3(4566.,4582.,1068.))<2.,"Wrong units or pitch/yaw/roll order")
	var small:=RigidBody3D.new()
	small.mass=1080.
	var wheel:={"previous":null,"opposite":"right","at":Vector3(-.72,.3,-1.13),"failed":false}
	var tyres:={"left":wheel,"right":{"at":Vector3(.72,.3,-1.13),"previous":null}}
	rig.setup(small,tyres,2.26,1.37)
	var initial:=small.inertia
	check(initial.z>180. and initial.z<initial.x and initial.x<inertia.x,"Small car got the SUV's inertia")
	small.mass=1026.
	rig.refresh(small)
	check(small.inertia.is_equal_approx(initial*.95),"Inertia ignored detached mass")
	small.mass=1080.
	rig.refresh(small)
	check(small.inertia.is_equal_approx(initial),"Repair left stale inertia")
	var corner:=small.mass/4.
	check(is_equal_approx(model.support(wheel,tyres,corner,0.,0.,0.),9.81*corner),"Wrong static load")
	check(model.support(wheel,tyres,corner,-.135,-6.,0.)==0.,"Damper caught the very tip of a spring ray")
	check(model.support(wheel,tyres,corner,.07,4.,0.)==0.,"Rebound pulled a tyre through the road")
	var firm:float=model.support(wheel,tyres,corner,.125,-5.,0.)
	var soft:float=model.support(wheel,tyres,corner,.01,-5.,0.)
	check(firm>soft and firm<=corner*96.,"Missing bump stop or unbounded force")
	check(model.support(wheel,tyres,corner,.03,-1.,.8)<model.support(wheel,tyres,corner,.03,-1.,0.),"Damage ignored by damper")
	wheel.previous=.04
	tyres.right.previous=-.04
	check(model.support(wheel,tyres,corner,0.,0.,0.)>9.81*corner,"Anti-roll bar working in reverse")
	small.free()
	if not failed: print("ANKA RIDE11 OK")
	quit(int(failed))
