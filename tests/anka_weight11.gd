extends "anka_junction8.gd"
## Play the shipped controller, both releases, the matched drops and settled saves.
func play()->void:
	if not ResourceLoader.exists("res://tools/impact/weight.tscn"):
		check(false,"Missing weight tests")
		quit(1)
		return
	var game=load("res://tools/impact/weight.tscn").instantiate()
	game.weight_path="user://weight-test-%d.save"%OS.get_process_id()
	root.add_child(game)
	await tick(5)
	var run=game.run
	var launch:Vector3=run.player.position
	check(run.mode=="weight" and run.modern and run.enabled and run.trial==0,"Wrong opening trial")
	check(absf(run.player.linear_velocity.length()*3.6-120.)<1. and run.cars.size()==5,"Wrong starting traffic")
	check(run.traffic.inertia.z>1000. and run.traffic.inertia.z<1120.,"Missing Defender inertia")
	await tick(213)
	var height:float=run.apex
	print("11.0 peak ",height," tilt ",run.post_tilt," released hits ",run.loose_hits.secondary)
	check(run.post_car==1 and run.post_tilt>92. and run.impacted.size()>=4,"Missed the rollover")
	check(height<2.55 and height>1.5 and run.traffic.car.wreck.depth[4]<.672,"Excessive launch or roof travel")
	check(run.traffic.car.glazing.broken_count>0,"Glass survived the rollover")
	tap(KEY_X)
	tap(KEY_V)
	await tick(5)
	run=game.run
	check(run.enabled and not run.modern and game.cam.view==game.Rig.NOSE,"Wrong baseline or camera")
	check(not run.traffic.shell_load and run.traffic.inertia==Vector3.ZERO,"11.0 leaked into 10.0")
	check(run.player.position.distance_to(launch)<.65,"Launch positions differ")
	await tick(213)
	print("10.0 peak ",run.apex," tilt ",run.post_tilt)
	check(run.apex>height+.32 and run.post_tilt>120.,"Comparison did not show the high 10.0 rebound")
	tap(KEY_U)
	check(not game.run.modern and game.run.trial==3,"Switched version during scene change")
	tap(KEY_V)
	await tick(95)
	run=game.run
	check(run.first_touch>.41 and run.first_touch<.50 and run.touch_speed>4.,"Wrong drop velocity")
	check(run.player.grounded==4 and absf(run.player.linear_velocity.y)<.14,"Suspension did not settle")
	check(run.player.shell_load.hits==0,"Wheel landing pierced the floor")
	tap(KEY_Y)
	await tick(88)
	var roof:float=game.run.player.shell_load.roof
	check(roof>.12 and roof<.4 and game.run.player.shell_load.floor_crush==0.,"Roof did not compress on its own")
	tap(KEY_F)
	await tick(89)
	var shell=game.run.player.shell_load
	check(shell.floor_crush>.024 and shell.twist<-.005 and shell.roof==0.,"Strike on the left rail went missing")
	var stroke:float=shell.floor_crush
	tap(KEY_F5)
	check(game.dash.text=="Street saved" and game.snapshot_path()==game.weight_path,"Missing dedicated save")
	tap(KEY_P)
	tap(KEY_F9)
	await tick(2)
	run=game.run
	check(run.aftermath and run.trial==5 and is_equal_approx(run.player.shell_load.floor_crush,stroke),"Lost bent rail on restore")
	tap(KEY_K)
	await tick(68)
	check(game.run.post_car==0 and game.run.trial==2 and not game.run.intrusion,"Lost diesel post")
	tap(KEY_O)
	await tick(90)
	check(game.run.post_car==0 and game.run.trial==1 and game.run.reactions.deployed,"Lost EV airbag")
	tap(KEY_9)
	check(game.run.mode=="pileup","Lost old suite")
	tap(KEY_Q)
	check(game.run.mode=="weight" and game.run.modern and game.run.trial==0,"Missing 11.0 shortcut")
	if FileAccess.file_exists(game.weight_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(game.weight_path))
	game.free()
	if not failed: print("ANKA WEIGHT11 OK")
	quit(int(failed))
