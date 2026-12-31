extends SceneTree
## Scene entry, all three tests, keyboard takeover and versioned save.
const Game:=preload("res://tools/impact/living.tscn")
var failed:=false

func _initialize() -> void: play.call_deferred()

func check(ok:bool,message:String) -> void:
	if ok: return
	failed=true
	push_error(message)

func tap(code:int) -> void:
	for pressed in [true,false]:
		var key:=InputEventKey.new()
		key.physical_keycode=code
		key.pressed=pressed
		Input.parse_input_event(key)
		Input.flush_buffered_events()

func play() -> void:
	var game=Game.instantiate()
	game.save_path="user://impact7-check-%s.save"%OS.get_process_id()
	root.add_child(game)
	for i in 4: await process_frame
	if not "barrier_mode" in game.run:
		check(false,"No interactive barrier tests")
		quit(1)
		return
	check(game.run.barrier_mode==0,"Wrong opening scene")
	for mode in [1,2,3]:
		tap(KEY_3+mode-1)
		check(game.run.barrier_mode==mode and game.run.barrier!=null,"Key did not load test")
		for i in 62: await physics_frame
		var shell=game.run.player
		check(shell.pulse.applied>0. and shell.car.wreck.depth[0]>.27,"Missing strike")
		check(game.run.impacted.has(shell),"Missing response")
		if mode==1:
			tap(KEY_B)
			check(game.cam.view==game.Rig.BELT,"No seat camera")
			tap(KEY_L)
			check(not game.run.detail,"Reduced effects")
			tap(KEY_F5)
			check(game.dash.text=="Street saved","Save failed")
			var depth:float=shell.car.wreck.depth[0]
			tap(KEY_R)
			check(game.run.barrier_mode==0 and not game.run.driving,"Barrier survived restart")
			tap(KEY_F9)
			check(game.run.barrier_mode==1 and is_instance_valid(game.run.barrier),"Restore lost fixture")
			check(is_equal_approx(depth,game.run.player.car.wreck.depth[0]),"Restore lost crush")
		tap(KEY_A)
		check(not game.run.driving,"Manual override failed")
	tap(KEY_0)
	check(game.run.driving and game.run.barrier_mode==0,"Failed to return to market")
	if FileAccess.file_exists(game.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	game.free()
	if not failed: print("ANKA CONTROLS7 OK")
	quit(int(failed))
