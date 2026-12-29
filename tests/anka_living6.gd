extends SceneTree
## Continuous Jolt drive, real save slot round trip, then a control run
## stopped on the approach. 60 Hz, no camera cuts and no pose resets.
const Street:=preload("res://tools/impact/living_run.gd")
const Rig:=preload("res://tools/impact/living_camera.gd")
const Save:=preload("res://tools/impact/aftermath.gd")
const DT:=1./60.
var failed:=false
var path:="user://test-mercado-six-%s.save"%OS.get_process_id()
var camera:=Rig.new()

func _initialize() -> void: test.call_deferred()

func check(value:bool,issue:String) -> void:
	if value: return
	failed=true
	push_error(issue)

func build(auto:=true,speed:=120.) -> Street:
	var run:=Street.new()
	run.driving=auto
	run.sounds.enabled=false
	run.launch_kmh=speed if auto else 0.
	root.add_child(run)
	camera.fresh=true
	camera.track(run,DT)
	return run

func test() -> void:
	root.add_child(camera)
	var scene:=build()
	var held:=0
	var lowest:=100.
	var forward:=false
	for i in 1020:
		await physics_frame
		scene.step(DT,camera)
		camera.track(scene,DT)
		if scene.shorted and not scene.spent:
			held=maxi(held,scene.shop.panes[0].standing())
		if scene.phase==Street.BACK_OUT: lowest=minf(lowest,scene.player.mechanics.power)
		if scene.phase==Street.RETURN and scene.player.linear_velocity.z< -3.: forward=true
	var names:=scene.events.map(func(e):return e.id)
	check(scene.impacted.has(scene.lead) and scene.impacted.has(scene.player),"No initial glancing collision")
	check(scene.blocked>=2 and scene.reactions.avoided>0,"Bystanders or cross traffic did not react")
	check(scene.reached< -2. and held>0,"No storefront penetration or remaining sash")
	check(lowest>0. and lowest<.96 and scene.withdrew>34. and forward,"Powered retreat and return on a damaged drivetrain")
	check(scene.phase==Street.PARK and scene.player.position.z<17.,"Failed to return")
	check(scene.shorted and scene.first_heat>1.9 and names.count("blast")==2,"Cold case did not start chain")
	check(names.find("glass")<names.find("concrete") and names.find("reverse")<names.find("blast") and names.find("blast")<names.find("park"),"Incorrect failure order")
	check(scene.shop.collapsed and scene.spent and scene.secondary,"Missing aftermath")
	check(Save.save(scene,"living",path) and not Save.save(scene,"fuel",path),"Save mode collision")
	var data:=Save.read(path)
	var where:=scene.player.position
	var power:=scene.player.mechanics.power
	var glass:Array=scene.shop.state().glass
	var marks:=scene.residue.used
	var tyres:=scene.player.car.wreck.flat.duplicate()
	print("Street ",scene.reached," m, retreat ",scene.withdrew," m, remaining drive ",power," held ",held," flat ",tyres)
	scene.free()
	await process_frame
	scene=build(false)
	check(Save.restore(scene,data),"Unusable save")
	check(not scene.driving and scene.shorted and scene.closed,"Lost incident or player control")
	check(scene.shop.collapsed and scene.shop.state().glass==glass and scene.residue.used==marks,"Reset shop or tracks")
	check(not is_instance_valid(scene.drum) and not is_instance_valid(scene.second),"Regenerated fuel")
	check(absf(power-scene.player.mechanics.power)<.001 and scene.player.car.wreck.flat==tyres and scene.player.skin.active,"Lost drive or tyre damage")
	for i in 10:
		await physics_frame
		scene.step(DT,camera)
	check(scene.player.position.distance_to(where)<.25 and not scene.events.any(func(e):return e.id=="blast"),"Relaunch on restore")
	scene.free()
	await process_frame
	# Full braking at the same launch speed still clips the pane. Starting
	# slower stops clear. Neither case should reach the cold case or light fuel.
	for speed in [120.,100.]:
		scene=build(true,speed)
		scene.driving=false
		var key:=InputEventKey.new()
		key.physical_keycode=KEY_SPACE
		key.pressed=true
		Input.parse_input_event(key)
		Input.flush_buffered_events()
		for i in 312:
			await physics_frame
			scene.step(DT,camera)
		key.pressed=false
		Input.parse_input_event(key)
		Input.flush_buffered_events()
		print("Control ",speed," km/h stop ",scene.player.position," shop ",scene.shop.state().glass)
		check(scene.player.linear_velocity.length()<.5 and scene.player.position.z>0.,"Brake failed to stop car")
		check(not scene.shorted and not scene.spent and not scene.shop.collapsed,"Early braking still triggered fire or collapse")
		check(scene.shop.panes[0].shattered==(speed>100.),"Unexpected glass damage under braking")
		scene.free()
		await process_frame
	DirAccess.remove_absolute(path)
	if not failed: print("ANKA LIVING6 OK")
	quit(int(failed))
