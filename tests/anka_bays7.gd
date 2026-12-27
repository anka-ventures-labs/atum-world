extends SceneTree
## Three linked spans in a rotated local frame. Check real shape removal
## and persistent rubble. Width, overpressure and duration are test inputs.
const Shop:=preload("res://tools/impact/store.gd")
var failed:=false
var losses:=[]

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool, why:String) -> void:
	if ok: return
	failed=true
	push_error(why)

func build():
	var shop:=Shop.new()
	shop.urban=true
	shop.rotate_y(.41)
	shop.position=Vector3(-3.,0.,2.)
	root.add_child(shop)
	return shop

func tick(n:int) -> void:
	for i in n: await physics_frame

func blocked(shop:Shop, x:float) -> bool:
	var ray:=PhysicsRayQueryParameters3D.create(shop.to_global(Vector3(x,1.44,1.)),
		shop.to_global(Vector3(x,1.44,-.8)),8)
	return not shop.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func passage(shop:Shop,open:bool) -> void:
	var heat:=preload("res://tools/impact/heat.gd").new()
	var listener:=Camera3D.new()
	var impacts:=preload("res://addons/anka_world/audio/impact_kit/impacts.gd").new()
	var cover:=preload("res://tools/impact/street_cover.gd").new(heat)
	root.add_child(heat)
	root.add_child(listener)
	root.add_child(impacts)
	listener.make_current()
	impacts.transmission=cover.transmission
	var origin:=shop.to_global(Vector3(-3.1,0.,.95))
	var goal:=shop.to_global(Vector3(-3.1,0.,-.9))
	var straight:=origin.direction_to(goal)*3.85
	var way:=cover.route(origin,straight,goal)
	listener.global_position=goal+Vector3.UP*1.4
	impacts.sound("contact",origin+Vector3.UP*1.4)
	var gain:=db_to_linear(impacts._voices[0].volume_db-impacts.gain_db)
	print("Open ",open," straight ",way.is_equal_approx(straight)," gain ",gain)
	check(open==way.is_equal_approx(straight) and way.length()>3.8,"Escape did not follow the opening")
	check((gain>.99 if open else gain<.9),"Impact level did not follow the opening")
	impacts.stop()
	impacts.free()
	listener.free()
	heat.free()

func check_layers(shop:Shop) -> void:
	var loose:=0
	for course in shop.wall.chunks:
		if not is_instance_valid(course) or course.is_queued_for_deletion(): continue
		if not course.held: loose+=1
		check(course.collision_layer & 4 != 0,"Bumper probe lost a course")
		check(course.held==bool(course.collision_layer & 8),"Loose bricks retained cover or a held course lost it")
		check(course.held!=bool(course.collision_layer & 16),"Walker collision disagrees with fallen masonry")
	check(loose>0,"No fallen masonry to test")

func window_path(shop:Shop,heat:Node3D,open:bool) -> void:
	var cover:=preload("res://tools/impact/street_cover.gd").new(heat)
	var start:=shop.to_global(Vector3(-.9,0.,.9))
	var goal:=shop.to_global(Vector3(-.9,0.,-.9))
	var straight:=start.direction_to(goal)*3.85
	var way:=cover.route(start,straight,goal)
	check(way.is_equal_approx(straight)==open,"Walker path through glass disagrees with fracture")
	check(not blocked(shop,-.9),"Transparent glass shields sight")
	for shard in shop.panes[0].chunks:
		if not is_instance_valid(shard) or shard.is_queued_for_deletion(): continue
		check(shard.held==bool(shard.collision_layer & 64),"Walker collided with loose glass or missed the frame")

func run() -> void:
	var road:=StaticBody3D.new()
	var ground:=CollisionShape3D.new()
	ground.shape=WorldBoundaryShape3D.new()
	road.add_child(ground)
	root.add_child(road)
	var shop=build()
	if not "wings" in shop:
		check(false,"Side bays are still fixed")
		quit(1)
		return
	shop.bay_failed.connect(func(i,_p): losses.append(i))
	await tick(5)
	passage(shop,false)
	check(shop.wings.size()==2 and blocked(shop,-3.1) and blocked(shop,3.1),"Missing side supports")
	check(blocked(shop,-2.55) and blocked(shop,2.55),"Centre piers did not shield the street")
	var at:Vector3=shop.to_global(Vector3(-3.10,1.25,.60))
	shop.blast(at,1.,100000.,func(_x):return 0.)
	await tick(3)
	check(shop.wings[0].damage==0.,"Occluded wave damaged a side support")
	shop.blast(at,1.,100000.)
	await tick(25)
	check(shop.wings[0].damage>0. and not shop.wings[0].failed and shop.wings[1].damage==0.,"Isolated impulse escaped the bay or did not weaken it")
	var saved:Dictionary=bytes_to_var(var_to_bytes(shop.state()))
	var damage:float=shop.wings[0].damage
	shop.free()
	shop=build()
	shop.restore(saved)
	shop.bay_failed.connect(func(i,_p): losses.append(i))
	check(is_equal_approx(shop.wings[0].damage,damage),"Partial fatigue repaired on reload")
	await tick(2)
	# The centre pier alone goes. Its portion of the deck transfers load
	# to the neighbouring, already weakened column.
	shop._bearing_hit(0,shop.to_global(Vector3(-2.55,.60,0.)),Shop.CAR_LIMIT)
	check(losses.is_empty(),"Neighbour vanished in the same instant")
	await tick(165)
	passage(shop,true)
	check(shop.collapsed and losses==[0],"Wrong collapse sequence or surviving supports")
	check(not blocked(shop,-3.1) and blocked(shop,3.1),"Occluder did not follow support")
	check_layers(shop)
	check(shop.panes[1].shattered and shop.panes[2].shattered and not shop.panes[4].shattered,"Glazing did not follow local frame loss")
	check(shop.wings[0].stage==3 and shop.wings[1].stage==0,"Roof failure crossed the surviving pier")
	var cap:RigidBody3D=shop.wings[0].decks.back()
	check(not cap.freeze and cap.position.y<6.6 and cap.collision_layer==16,"Upper deck stayed in place")
	var pose:=cap.transform
	saved=bytes_to_var(var_to_bytes(shop.state()))
	shop.free()
	shop=build()
	shop.restore(saved)
	check(shop.wings[0].failed and shop.wings[0].decks.back().transform.is_equal_approx(pose),"Rubble moved during restore")
	shop.bay_failed.connect(func(i,_p): losses.append(i))
	await tick(6)
	passage(shop,true)
	check_layers(shop)
	check(not blocked(shop,-3.1) and blocked(shop,3.1) and losses==[0],"Restore replayed failure or rebuilt a support")
	shop.blast(shop.to_global(Vector3(3.1,1.25,.6)),1.,500000.)
	await tick(100)
	check(losses==[0,1] and not blocked(shop,3.1),"Could not lose the second bay independently")
	shop.free()
	# A real three-ray visibility test sees the pier, yet its own face
	# remains exposed to a nearby blast.
	shop=build()
	var heat:=preload("res://tools/impact/heat.gd").new()
	root.add_child(heat)
	await tick(3)
	window_path(shop,heat,false)
	shop.panes[0].strike(shop.to_global(Vector3(-.9,1.4,-.053)),-shop.global_basis.z,800.)
	await tick(8)
	window_path(shop,heat,true)
	at=shop.to_global(Vector3(2.55,1.25,1.))
	check(heat.exposure(at,shop.to_global(Vector3(2.55,1.25,-1.)))==0.,"Heat crossed an intact pier")
	shop.blast(at,2.,4.e5,func(p): return heat.exposure(at,p))
	check(shop.stress.y>0. and shop.stress.x==0.,"Incident face shielded its own pressure")
	shop.free()
	heat.free()
	if not failed: print("ANKA BAYS7 OK")
	quit(int(failed))
