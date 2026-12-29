extends "anka_reacting.gd"
## Godot 4.7, Jolt 60 Hz. A fixed column, a clear lane and a loaded driver.
const Block := preload("res://tools/impact/block_run.gd")
const Response := preload("res://tools/impact/response5.gd")

class Lot extends Block:
	func _ready() -> void:
		drum.free()
		sounds.free()
		living = true
		shop = Shop.new()
		shop.urban = true
		add_child(shop)
		var floor_body := StaticBody3D.new()
		var slab := CollisionShape3D.new()
		slab.shape = BoxShape3D.new()
		slab.shape.size = Vector3(60, 1, 60)
		floor_body.position.y = -.5
		floor_body.add_child(slab)
		add_child(floor_body)

func run() -> void:
	var lot := Lot.new()
	root.add_child(lot)
	physics_frame.connect(func(): for b in bodies: b.go(Vector3.ZERO,STEP))
	for col in [true,false]:
		for impulse in [70.,120.]:
			lot.person("m01",Vector3(3.1 if col else 10.,0.,.65))
			var b:Body = lot.crowd.pop_back()
			b.who.rotation.y = PI
			bodies.append(b)
			var sk := b.skeleton
			sk.skeleton_updated.connect(func(): for i in sk.get_bone_count(): drawn[sk.get_instance_id() * 1000 + i] = sk.global_transform * sk.get_bone_global_pose(i))
			await wait(.4)
			b.hit(bone(b,"Chest")+Vector3.BACK*.3+Vector3.UP*.1,Vector3.FORWARD,impulse)
			var bracing := 0
			var head := INF
			var hand := INF
			for tick in 90:
				await physics_frame
				if b.ragdoll.wall_bracing(): bracing += 1
				head = minf(head,limb(b,"Head").z)
				for which in ["LeftHand","RightHand"]: hand = minf(hand,bone(b,which).z)
			print("Column ",col," impulse ",impulse," bracing ticks ",bracing," hand z ",hand," head z ",head)
			check((bracing>0)==col,"Incorrect fixed support detection")
			check(not col or (head>.08 and absf(hand)<.1),"Missed column or clipped through it")
			check(b.ragdoll.wall_mask==9 and b.ragdoll.collision_mask==9,"Loose fixtures should not support bracing")
			gone(b)
	carrier(lot)
	pulses()
	lot.free()
	await process_frame
	if not failed: print("ANKA OCCUPANTS7 OK")
	quit(int(failed))

func pulses() -> void:
	# The same four test impulses at 60 Hz and eight at 120 Hz. Compare
	# once per pair of frames including the return to rest.
	var slow := Response.Restraint.new()
	var fast := Response.Restraint.new()
	var load_max := 0.
	var error := 0.
	var highest := 0.
	var deepest := 0.
	for i in 90:
		var change := Vector3.BACK*(4.25 if i<4 else 0.)
		slow.advance(change,STEP)
		fast.advance(change*.5,STEP*.5)
		fast.advance(change*.5,STEP*.5)
		load_max = maxf(load_max,slow.tension)
		highest = maxf(highest,slow.chest.x)
		deepest = maxf(deepest,slow.skull.x)
		error = maxf(error,slow.skull.distance_to(fast.skull))
		if i==0: check(slow.head.x<0.,"Head should lag until belt loads up")
		if i==2: check(slow.head.x>.2,"Head did not continue as shoulders stopped")
	check(error<.0001,"Rate dependent restraint response")
	check(load_max>4000. and load_max<=slow.limit,"Belt limiter missed")
	check(highest<=.109 and deepest<.24 and deepest>.16,"Shoulder or head outside limits")
	check(slow.tension==0. and slow.skull.length()<.001,"Driver failed to settle")
	var loose := Response.Restraint.new()
	loose.slack=.07
	for i in 4:
		slow.advance(Vector3.BACK,STEP)
		loose.advance(Vector3.BACK,STEP)
	check(loose.chest.x>slow.chest.x+.01,"Belt slack had no effect")
	# Rear loading against the cushion, with no webbing load.
	var rear := Response.Restraint.new()
	rear.advance(Vector3.FORWARD*12.,STEP)
	check(rear.tension==0. and rear.chest.x>=-.0191 and rear.skull.x>=-.0401,"Seat/head restraint failed")
	print("Peak webbing N ",load_max," shoulder m ",highest," head m ",deepest," 60/120 Hz deviation m ",error)

func carrier(lot:Lot) -> void:
	var shell:=Block.Chassis.new()
	shell.dynamics6=true
	lot.add_child(shell)
	var view:=Block.Chassis.Car.new()
	lot.add_child(view)
	view.open(Block.MODEL,{"driver":"res://assets/people/rocketbox/m08","throws":false,"probe":false})
	shell.car=view
	shell.rotation.y=PI*.5
	shell.linear_velocity=shell.global_basis*Vector3.FORWARD*15.
	var response:=Response.new()
	response.attach(shell)
	check(response._pose.get_bone_count()==7,"Steering arm bindings missing")
	if response.restraint==null:
		check(false,"Unrestrained driver")
		return
	var mesh:=view.driver.mesh.surface_get_arrays(0)
	var sleeves:={}
	var fixed:=true
	for i in mesh[Mesh.ARRAY_VERTEX].size():
		var v:Vector3=mesh[Mesh.ARRAY_VERTEX][i]
		if mesh[Mesh.ARRAY_TEX_UV][i].y>.97 or v.z<-.42:
			fixed=fixed and mesh[Mesh.ARRAY_WEIGHTS][i*4]>.99
		for n in 4:
			var index:int=mesh[Mesh.ARRAY_BONES][i*4+n]
			if index>=3 and mesh[Mesh.ARRAY_WEIGHTS][i*4+n]>.3: sleeves[index]=true
	check(fixed and sleeves.size()==4,"Missing arm weights or drifting wheel")
	lot.player=shell
	response.tick(lot,STEP)
	check(response.peak==0.,"Constant-speed launch kicked the head")
	var worst := 0.
	var excursion := 0.
	var arms := 0.
	for i in 110:
		if i<4: shell.linear_velocity+=shell.global_basis*Vector3(1.2,0.,3.75)
		if i==40: shell.linear_velocity+=shell.global_basis*Vector3(-10.,0.,-9.)
		response.tick(lot,STEP)
		var rig:=response._pose
		if i==3: check(response.torso.y>0. and response.torso.x>0.,"Deceleration used street axes")
		excursion=maxf(excursion,-rig.get_bone_pose(2).origin.z)
		for index in [3,5]:
			var mirror := Vector3(-1. if index==3 else 1.,1.,1.)
			var shoulder := Response.SHOULDER*mirror
			var elbow := Response.ELBOW*mirror
			var grip := Response.WRIST*mirror
			var a:=rig.get_bone_pose(index)
			var b:=rig.get_bone_pose(index+1)
			worst=maxf(worst,(a*elbow).distance_to(b*elbow))
			worst=maxf(worst,(a*shoulder).distance_to(rig.get_bone_pose(1)*shoulder))
			worst=maxf(worst,(b*grip).distance_to(grip))
			arms=maxf(arms,elbow.distance_to(a*elbow))
	check(worst<.001 and arms>.025,"Broken elbow, shoulder or grip")
	check(excursion>.12 and excursion<.28,"Head stopped outside cabin envelope")
	check(response.torso.length()<.01 and response.head.length()<.01,"Did not recover after second strike")
	print("Eye travel m ",excursion," elbow travel m ",arms," endpoint error m ",worst)
