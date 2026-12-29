extends SceneTree
## A rotated shop to test local strike coordinates, jagged edges retained
## through a round trip, load-bearing piers and actual vehicle impact.
const Shop:=preload("res://tools/impact/store.gd")
const Chassis:=preload("res://addons/anka_world/vehicles/free_chassis.gd")
const MODEL:="res://assets/cars/model_y"
var failed:=false

func _initialize() -> void: run.call_deferred()

func check(ok:bool,reason:String) -> void:
	if ok: return
	failed=true
	push_error(reason)

func build() -> Shop:
	var shop:=Shop.new()
	shop.rotate_y(.24)
	shop.progressive=true
	shop.urban=true
	root.add_child(shop)
	return shop

func car(shop:Shop,x:float,speed:float) -> Chassis:
	var view:=Chassis.Car.new()
	root.add_child(view)
	view.open(MODEL,{"throws":false,"probe":false})
	view.wear(Chassis.Car.Wreck.new(MODEL))
	view.transform=shop.transform.translated_local(Vector3(x,0.,8.))
	var shell:=Chassis.new()
	shell.adaptive=true
	shell.breakable_mask=4
	shell.collision_layer=2
	shell.collision_mask=31
	root.add_child(shell)
	shell.take(view,-shop.global_basis.z*speed,1980.)
	return shell

func run() -> void:
	var ground:=StaticBody3D.new()
	var slab:=CollisionShape3D.new()
	slab.shape=BoxShape3D.new()
	slab.shape.size=Vector3(80.,.2,80.)
	slab.position.y=-.1
	ground.add_child(slab)
	root.add_child(ground)
	var shop:=build()
	for i in 3: await physics_frame
	var glass:=shop.panes[0] as Shop.Pane
	var point:=glass.to_global(Vector3(-1.3,.58,0.))
	glass.strike(point,-shop.global_basis.z,54.)
	for i in 3: await physics_frame
	check(glass.cracked and not glass.shattered and glass.standing()>1,"First blow should crack the held sheet")
	var snapshot:Dictionary=bytes_to_var(var_to_bytes(shop.state()))
	shop.free()
	shop=build()
	shop.restore(snapshot)
	glass=shop.panes[0]
	glass.strike(point,-shop.global_basis.z,45.)
	for i in 3: await physics_frame
	check(glass.shattered and glass.standing()>1 and glass.standing()<10,"Broken opening needs residual edge pieces")
	for box in glass.stands():
		check(box.position.y>1.8 or box.position.x>-.21,"Retained glass blocked the car aperture")
	var left:=glass.standing()
	snapshot=bytes_to_var(var_to_bytes(shop.state()))
	shop.free()
	shop=build()
	shop.restore(snapshot)
	glass=shop.panes[0]
	for i in 3: await physics_frame
	check(glass.standing()==left and glass.shattered and glass.chunks.size()==left,"Lost edge or duplicated debris on reload")
	if left>1:
		var shard=glass.chunks[0]
		var hit:Vector3=shard.middle()
		glass.strike(hit,-shop.global_basis.z,17.,0.,shard)
		await physics_frame
		check(glass.standing()==left,"A light tap tore out a retained fragment")
		glass.strike(hit,-shop.global_basis.z,78.,0.,shard)
		for i in 3: await physics_frame
		check(not shard.held and glass.standing()>0 and glass.standing()<left,"Second hit failed to release a local piece")
	print("Retained cells ",left,", after second hit ",glass.standing())
	# A slow wheel can press against the back of a remaining shard below
	# the bumper sweep. Test the contact itself, with no direct strike.
	for edge in glass.chunks:
		if not edge.held: continue
		var wheel:=RigidBody3D.new()
		wheel.gravity_scale=0.
		wheel.mass=460.
		wheel.collision_layer=2
		wheel.collision_mask=4
		wheel.max_contacts_reported=8
		var hub:=CollisionShape3D.new()
		hub.shape=SphereShape3D.new()
		hub.shape.radius=.08
		wheel.add_child(hub)
		root.add_child(wheel)
		wheel.position=edge.middle()-shop.global_basis.z*.27
		wheel.linear_velocity=shop.global_basis.z*.87
		for i in 31:
			await physics_frame
			glass.press(wheel,1./60.)
		check(not edge.held,"Low-speed contact failed to tear a remaining edge")
		print("Low contact released ",not edge.held)
		wheel.free()
		break
	shop.free()
	shop=build()
	var shell:=car(shop,-1.30,22.)
	for i in 95: await physics_frame
	print("Through opening ",shop.to_local(shell.position)," standing glass ",shop.panes[0].standing()," fatigue ",shop.stress)
	check(shop.to_local(shell.position).z<0. and shop.panes[0].shattered and shop.panes[0].standing()>0,"Car stopped at the window")
	check(not shop.collapsed and shop.stress==Vector2.ZERO,"An opening hit triggered pier failure")
	shell.car.free()
	shell.free()
	shop.free()
	shop=build()
	# Reproduce a specific case velocity. The car above can spin past
	# either case or pin it with too little closing speed to bend it.
	shop._displays[0].linear_velocity=-shop.global_basis.z*8.
	for i in 30: await physics_frame
	check(shop._buckle.x>0. and shop._doors[0].rotation.x<-.1 and shop._buckle.y==0.,"Case impact needs local buckling")
	snapshot=bytes_to_var(var_to_bytes(shop.state()))
	shop.free()
	shop=build()
	shop.restore(snapshot)
	check(shop._doors[0].rotation.x<-.1,"Damaged case repaired on reload")
	shop.free()
	shop=build()
	shell=car(shop,-2.55,10.)
	for i in 65: await physics_frame
	print("First impact at pier ",shop.stress," collapsed ",shop.collapsed)
	check(shop.stress.x>.36 and shop.stress.x<.7 and shop.stress.y==0. and not shop.collapsed,"First impact should damage only one pier")
	snapshot=bytes_to_var(var_to_bytes(shop.state()))
	shell.car.free()
	shell.free()
	shop.free()
	shop=build()
	shop.restore(snapshot)
	shell=car(shop,-2.55,11.)
	for i in 175: await physics_frame
	print("Second impact at pier ",shop.stress," collapsed ",shop.collapsed)
	check(shop.collapsed and shop.stress.x==1. and shop.stress.y==0.,"Repeated impacts failed to sever the pier after reload")
	check(shop.panes[0].standing()==0,"Header fell but glass stayed suspended")
	shell.car.free()
	shell.free()
	shop.free()
	shop=build()
	point=shop.to_global(Vector3(-1.8,.575,1.25))
	shop.blast(point,10.,8.6e6)
	for i in 130: await physics_frame
	check(shop.collapsed and shop.panes[0].standing()==0 and shop.panes[0].shattered,"Blast left a floating sash")
	snapshot=bytes_to_var(var_to_bytes(shop.state()))
	shop.free()
	shop=build()
	shop.restore(snapshot)
	check(shop.collapsed and shop.panes[0].standing()==0 and not shop._sign.freeze,"Collapsed span returned after reload")
	shop.free()
	if not failed: print("ANKA SHOP6 OK")
	quit(int(failed))
