extends "anka_junction8.gd"
## Full controller, structural measurements, comparison, save and older drives.
func play()->void:
	if not ResourceLoader.exists("res://tools/impact/frame.tscn"):
		check(false,"Missing structural street")
		quit(1)
		return
	var game=load("res://tools/impact/frame.tscn").instantiate()
	game.frame_path="user://frame-test-%d.save"%OS.get_process_id()
	root.add_child(game)
	await tick(5)
	var run=game.run
	check(run.reactions.deform_cabin,"Head-on wheel and bag must follow column intrusion")
	# The trial fixes its crush samples, while current pane data stays shared.
	var base := preload("res://addons/anka_world/vehicles/wreck.gd").shape_of(run.MODEL)
	var trial:Dictionary=run.player.car.wreck.form
	check(not is_same(trial,base) and is_same(trial.panes,base.panes),"Lab replaced the shared glass or modified the stock car")
	check(is_same(trial.near,run.CrushGrid.for_car(run.MODEL).near) and not is_same(trial.near,base.near),"Calibration leaked into the shared grid")
	var a:Vector3=run.player.position
	var b:Vector3=run.traffic.position
	check(run.mode=="frame" and run.structural and run.trial==6,"Wrong 12.0 opener")
	check(absf(run.player.linear_velocity.z+16.)<.12 and absf(run.traffic.linear_velocity.z-14.)<.12,"Wrong launch speeds")
	await tick(106)
	var section=run.player.car.wreck.sections
	print("Head-on front ",section.front," cell ",section.cabin," work ",section.work)
	check(section.front>.06 and section.cabin<section.front and section.rear<.001 and section.work>1e4,"Missing or nonlocal beam crush")
	var dash:ShaderMaterial=run.player.car.body.finishes["in-dash"]
	check(run.intrusion.dash.x>.001 and dash.get_shader_parameter("bulkhead")==run.intrusion.dash,"Cabin shader missed the deformed bulkhead")
	var driver=run.player.car.driver
	driver.look(.21)
	check(driver.material_override==run.reactions._shirt,"Head turn lost the moving neck material")
	check(run.player.power_mounts.failed>0 and run.traffic.power_mounts.failed>0,"Missing powertrain damage")
	tap(KEY_X)
	tap(KEY_V)
	await tick(5)
	run=game.run
	check(run.modern and not run.structural and run.player.car.wreck.sections==null and not run.player.wheel_load,"Baseline leaked 12.0")
	check(game.cam.view==game.Rig.NOSE and run.player.position.distance_to(a)<.6 and run.traffic.position.distance_to(b)<.6,"Mismatched starts")
	tap(KEY_F6)
	check(not game.run.structural and game.run.trial==7,"Lost comparison mode")
	tap(KEY_V)
	await tick(115)
	run=game.run
	section=run.player.car.wreck.sections
	check(run.reactions.deform_cabin,"Offset wheel and bag must follow column intrusion")
	var twist:float=section.twist
	var stroke:float=section.front
	var broken:int=run.player.power_mounts.failed
	check(absf(twist)>.00035 and section.cabin>.001 and stroke>.07,"Offset impact failed to twist the frame")
	check(run.player.skid_plate.work>0. and broken>0,"No skid or mount damage")
	tap(KEY_F5)
	check(game.snapshot_path()==game.frame_path and game.dash.text=="Street saved","Missing 12.0 save")
	tap(KEY_E)
	tap(KEY_F9)
	await tick(3)
	run=game.run
	section=run.player.car.wreck.sections
	check(run.aftermath and run.trial==7 and run.structural,"Wrong restored scene")
	check(is_equal_approx(section.twist,twist) and is_equal_approx(section.front,stroke),"Section geometry lost on reload")
	check(run.player.power_mounts.failed==broken and run.player.skid_plate.loaded>0,"Lost mechanical damage")
	tap(KEY_F7)
	await tick(104)
	run=game.run
	section=run.player.car.wreck.sections
	check(section.front<.001 and section.rear>.016 and run.traffic.car.wreck.sections.front>.035,"Rear impact loaded wrong sections")
	tap(KEY_F8)
	await tick(97)
	run=game.run
	check(run.kerb_time>0. and run.player.car.wreck.whole() and run.player.power_mounts.failed==0,"Kerb test tore undamaged car apart")
	tap(KEY_X)
	tap(KEY_F10)
	await tick(165)
	run=game.run
	print("Ramp peak ",rad_to_deg(run.max_tilt)," height ",run.apex)
	check(run.trial==10 and run.max_tilt>1.6 and run.apex>1.45 and run.player.shell_load.hits>0,"Ramp missed the rollover")
	tap(KEY_P)
	for i in 4:
		await tick(1)
		check(game.run.traffic.power_mounts.offset.length()<.01,"Launch slip displaced the engine")
	await tick(126)
	check(game.run.cars.size()==5 and game.run.impacted.size()>=4 and game.run.trial==0,"Missing motorway collision")
	tap(KEY_Q)
	check(game.run.mode=="weight" and game.run.modern and not game.run.player.structural,"Unable to return to 11.0")
	tap(KEY_E)
	check(game.run.mode=="frame" and game.run.structural,"Unable to return to 12.0")
	if FileAccess.file_exists(game.frame_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(game.frame_path))
	game.free()
	if not failed: print("ANKA FRAME12 OK")
	quit(int(failed))
