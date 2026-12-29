extends "anka_junction8.gd"
## Hold the same load in two integrations, with no fixed failure times.
const Car:=preload("res://addons/anka_world/vehicles/car.gd")
const DIESEL:="res://assets/cars/defender_110"
const EV:="res://assets/cars/model_y"

func play()->void:
	var path:="res://addons/anka_world/vehicles/cooling.gd"
	if not ResourceLoader.exists(path):
		check(false,"No cooling model")
		quit(1)
		return
	var loop=load(path)
	for folder in [DIESEL,EV]:
		var front:=Car.ends(Car.sheet_of(folder)).x
		var dents:=Car.Wreck.new(folder)
		var engine=loop.new(dents,front,folder==EV)
		for j in 7200: engine.step(1./60.,24.,.85)
		check(engine.coolant==engine.capacity and engine.factor==1. and not engine.failed,"Undamaged motor failed")
		dents.press(Vector3(.1,.48,2.3),Vector3.FORWARD,380e3)
		check(engine.flow==0. and engine.puncture==0.,"Rear strike reached radiator")
		dents.heal()
		dents.press(Vector3(.1,.56,-front),Vector3.BACK,145e3)
		print("Loop ",folder," crush ",dents.depth[0]," leak ",engine.puncture," oil ",engine.sump)
		check(engine.flow>0. and engine.sump==0.,"Radiator and pan were not separated")
		var other=loop.new(dents,front,folder==EV)
		other.restore(engine.state())
		var derate:=false
		for k in 12000:
			engine.step(1./60.,9.,.85)
			for n in 2: other.step(1./120.,9.,.85)
			if engine.factor>0. and engine.factor<.95: derate=true
			if engine.failed and other.failed: break
		check(derate and engine.failed=="overheat" and engine.factor==0.,"Did not derate and fail")
		check(absf(engine.temperature-other.temperature)<.12 and other.failed==engine.failed,"Frame-sensitive heating")
		var saved:Dictionary=engine.state()
		engine.step(55.,1.,-.8)
		check(engine.factor==0.,"Failure was not latched")
		engine.reset()
		engine.restore(saved)
		check(engine.state()==saved,"Lost thermal state")
		dents.heal()
		check(engine.factor==1. and engine.flow==0. and engine.coolant==engine.capacity,"Repair left an active leak")
		dents.press(Vector3(0.,.54,-front),Vector3.BACK,830e3)
		for n in 700: engine.step(1./60.,0.,0.)
		if folder==EV: check(not engine.failed and engine.sump==0. and engine.oil==0.,"Electric car acquired an oil pan")
		else: check(engine.failed=="oil pressure" and engine.factor==0.,"Lost oil without loss of drive")
	if not failed: print("ANKA COOLING10 OK")
	quit(int(failed))
