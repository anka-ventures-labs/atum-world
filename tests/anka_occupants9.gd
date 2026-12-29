extends "res://tests/anka_restraints8.gd"
## Synthetic lateral pulse, matched seat velocity and central deployment
## signal. Plus two oriented chassis with a closing and receding approach.

func side_pulse(rate:int,side:float,protect:bool,ready:bool) -> Vector2:
	var state=Response.Restraint.new()
	state.frontal=true
	state.window=side if protect else -side
	state.threat=ready
	for i in rate/2: state.advance(Vector3.ZERO,1./rate)
	check(state.brace==(1. if ready else 0.),"Wrong brace before side pulse")
	state.threat=false
	var high:=0.
	var load_n:=0.
	for i in rate:
		var dv:=side*Vector3.RIGHT*1.75*60./rate if i<rate/15 else Vector3.ZERO
		state.advance(dv,1./rate)
		high=maxf(high,state.skull.y*side)
		load_n=maxf(load_n,state.side_load)
	check(not state.deployed and state.side_deployed==protect,"Wrong cartridge for struck side")
	check(state.brace==0. and state.skull.length()<.001,"Brace or head failed to settle")
	if protect:
		check(state.side_pressure>.97 and load_n>50. and load_n<=2650.,"Curtain pressure or head contact missing")
	else: check(load_n==0.,"Far window applied a force")
	print("Rate ",rate," side ",side," protected ",protect," ready ",ready," travel ",high," force ",load_n)
	return Vector2(high,load_n)

func timing() -> void:
	for enabled in [false,true,true,false]:
		var a=vehicle("defender_110","m08",.43)
		var b=vehicle("volvo_s90","m09",-.93)
		var run_data:={"player":a,"crowd":[],"cars":[a,b]}
		var r=Response.new()
		r.advanced=true
		r.lateral=enabled
		r.attach(a)
		r.attach_other(b)
		var start:=Time.get_ticks_usec()
		for i in 4000:
			if i%60==0:
				a.linear_velocity+=a.global_basis*Vector3.RIGHT*5.
				b.linear_velocity+=b.global_basis*Vector3.BACK*5.
			r.tick(run_data,DT)
		print("Lateral ",enabled," us/tick ",(Time.get_ticks_usec()-start)/4000.)
		for item in [a,b]:
			item.car.free()
			item.free()

func run() -> void:
	var r=Response.new()
	if not "lateral" in r:
		check(false,"Side curtain missing")
		quit(1)
		return
	var one:=side_pulse(60,1.,true,false)
	var bare:=side_pulse(60,1.,false,false)
	var braced:=side_pulse(60,1.,true,true)
	check(one.x<bare.x-.005 and braced.x<=one.x,"Curtain or brace did not cushion lean")
	for rate in [60,120,240]:
		var mirror:=side_pulse(rate,-1.,true,false)
		# At 60 Hz the sampled maximum can miss a substep peak by <1 mm.
		check(absf(mirror.x-one.x)<.001 and is_equal_approx(mirror.y,one.y),"Mirror or tick-rate dependence")
	var a=vehicle("defender_110","m08",.68)
	var b=vehicle("volvo_s90","m09",-.43)
	var trial:={"player":a,"cars":[a,b],"crowd":[]}
	b.linear_velocity=a.linear_velocity*.3
	b.position=a.global_basis.z*10.
	r.advanced=true
	r.lateral=true
	r.attach(a)
	r.attach_other(b)
	for i in 26: r.tick(trial,DT)
	check(r.peak_brace==0. and not r.restraint.side_deployed,"Rear approach caused false alarm")
	var old_pose:Transform3D=b.global_transform
	b.global_transform=Transform3D(a.global_basis,a.to_global(Vector3(3.5,0.,-6.)))
	check(not r._warning(a,[a,b]),"Parallel overtake caused a false brace")
	b.global_transform=old_pose
	var hands:Transform3D=r.passenger._pose.get_bone_pose(4)
	b.position=-a.global_basis.z*9.
	for i in 5: r.tick(trial,DT)
	check(r.peak_brace==0.,"Instantaneous anticipation")
	for i in 22: r.tick(trial,DT)
	var lifted:Transform3D=r.passenger._pose.get_bone_pose(4)
	check(r.peak_brace==1. and r.passenger.peak_brace==1. and not hands.is_equal_approx(lifted),"Missing anticipatory movement")
	for i in 4:
		a.linear_velocity+=a.global_basis*Vector3.LEFT*1.75
		b.linear_velocity+=b.global_basis*Vector3.RIGHT*1.75
		r.tick(trial,DT)
	var before:Array=r.occupants()
	check(not r.curtain.visible and r.passenger.curtain.visible and r.other.curtain.visible,"Curtain opened on wrong side")
	check(r.passenger.peak_side_load>0. and r.other.peak_side_load>0.,"No force on near-side heads")
	check(before[0].lateral<-.05 and before[2].lateral>.05,"Head lean in wrong direction")
	for car in [a,b]: car.linear_velocity=Vector3.ZERO
	r.restore_bags(before)
	r.tick(trial,DT)
	var after:Array=r.occupants()
	for i in 3:
		check(before[i].side_deployed==after[i].side_deployed and before[i].peak_side_load==after[i].peak_side_load,"Missing spent curtain")
		check(after[i].side_pressure==0. and after[i].lateral==0. and after[i].brace==0.,"Transient replayed after load")
	b.linear_velocity=b.global_basis.x*7.
	r.tick(trial,DT)
	check(r.other.curtain.visible and r.other.restraint.side_pressure==0.,"Spent curtain fired twice")
	for item in [a,b]:
		item.car.free()
		item.free()
	if OS.get_cmdline_user_args().has("timing"): timing()
	if not failed: print("ANKA OCCUPANTS9 OK")
	quit(int(failed))
