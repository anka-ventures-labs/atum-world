extends "anka_junction8.gd"
## Live 9 / V comparisons on one block. Use a private slot to protect saves.

func play()->void:
	if not ResourceLoader.exists("res://tools/impact/pileup.tscn"):
		push_error("Missing motorway drive")
		quit(1)
		return
	var game=load("res://tools/impact/pileup.tscn").instantiate()
	game.pile_path="user://pileup-test-%d.save"%OS.get_process_id()
	root.add_child(game)
	await tick(4)
	var run=game.run
	var a=run.player
	var b=run.traffic
	check(run.mode=="pileup" and run.latest and run.cars.size()==5,"Wrong motorway opening")
	check(absf(a.linear_velocity.length()*3.6-120.)<1.,"Wrong speed")
	var launch:Vector3=a.position
	var aims:Array=run.cars.map(func(car):return car.linear_velocity)
	tap(KEY_N)
	await tick(206)
	var rows:Array=run.reactions.occupants()
	var ids:Array=run.events.map(func(e):return e.id)
	print("Cars ",run.impacted.size()," tilt ",rad_to_deg(run.max_tilt)," panes ",run.broken_panes()," masonry ",run.shop.stress)
	check(launch.z>34. and a.pair.hits>0 and a.pair.total_work>1000.,"No progressive contact")
	check(run.impacted.size()==5 and run.blocked>=2 and run.swerves>0,"Missing collision or evasive input")
	check(run.tilt_id==1 and run.max_tilt>PI*.58,"SUV failed to turn over")
	check(run.broken_panes()>0 and run.shop.stress.y>0. and ids.has("brick"),"Missing shop damage")
	check(ids.find("impact")>=0 and ids.find("impact")<ids.find("sign") and ids.find("sign")<ids.find("glass"),"Wrong event order")
	check(rows.size()==3 and rows[0].peak_brace>.1 and rows[0].side_deployed,"Missing brace or curtain")
	check(game.cam.view==game.Rig.DASH,"Lost dashboard")
	for car in run.cars:
		check(not car.pair.active and car.position.is_finite(),"Invalid motorway vehicle state")
		for peer in run.cars:
			check(not car.get_collision_exceptions().has(peer),"Lingering pair exclusion")
	var damage:float=a.car.wreck.depth[0]
	var support:Vector2=run.shop.stress
	tap(KEY_F5)
	check(game.dash.text=="Street saved","Could not save")
	tap(KEY_V)
	await tick(4)
	check(not game.run.latest and game.run.mode=="pileup" and game.cam.view==game.Rig.DASH,"Lost comparison angle")
	for i in aims.size():
		var error:float=game.run.cars[i].linear_velocity.distance_to(aims[i])
		check(error<.45,"Unmatched launch speed")
	await tick(115)
	check(game.run.first>0. and not game.run.player.multi_crush and not game.run.reactions.lateral,"Comparison enabled 9.0")
	tap(KEY_F9)
	await tick(3)
	check(game.run.latest and not game.run.driving and game.run.aftermath,"Wrong save mode")
	check(game.run.reactions.occupants()[0].side_deployed,"Rearmed side airbag")
	check(game.run.shop.stress.is_equal_approx(support) and is_equal_approx(game.run.player.car.wreck.depth[0],damage),"Missing saved damage")
	tap(KEY_6)
	await tick(3)
	check(game.run.mode=="junction" and game.run.revised,"Lost older crossing")
	tap(KEY_L)
	tap(KEY_9)
	await tick(95)
	check(game.run.latest and game.run.first>0. and not game.run.detail,"Reduced mode lost impact")
	tap(KEY_W)
	check(not game.run.driving,"Driver cannot take over")
	tap(KEY_9)
	var lane=game.run
	var follower=lane.commuters[1]
	lane._avoid(follower,1./60.)
	check(lane.near.has(follower),"Failed to notice slower vehicle")
	lane.lead.position.x=10.
	lane._avoid(follower,1./60.)
	check(not lane.near.has(follower) and follower.brake==0.,"Stale swerve after lane cleared")
	tap(KEY_M)
	await tick(27)
	var centre=game.run.player
	print("Double impact ",centre.pair.peak," pairs, ",centre.pair.total_work," J")
	check(game.run.squeeze and game.run.cars.size()==3 and centre.pair.peak==2 and centre.pair.total_work>10000.,"Missed simultaneous contacts")
	check(not centre.pair.active and not centre.get_collision_exceptions().has(game.run.traffic) and not centre.get_collision_exceptions().has(game.run.lead),"Stuck double impact")
	tap(KEY_V)
	await tick(27)
	check(game.run.squeeze and not game.run.latest and game.run.first>0.,"Missing double impact comparison")
	tap(KEY_0)
	check(game.run.mode=="fuel","Lost street demo")
	if FileAccess.file_exists(game.pile_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(game.pile_path))
	game.free()
	if not failed: print("ANKA PILEUP9 OK")
	quit(int(failed))
