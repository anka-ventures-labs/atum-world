extends SceneTree
const Fixture := preload("person_fixture.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for size in Fixture.SIZES:
		var actor := Fixture.new(size).person({"like": "guest"})
		root.add_child(actor)
		actor.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		actor.play("Walk", 0.0)
		actor.player.advance(0.25)
		await process_frame
		var rig := actor.rig
		var left := rig.get_bone_global_pose(rig.find_bone("LeftFoot")).origin
		var right := rig.get_bone_global_pose(rig.find_bone("RightFoot")).origin
		actor.free()
		if right.y - left.y < 0.03 * size:
			push_error("The walking actor did not lift its right foot at size %s" % size)
			quit(1)
			return
	print("ANKA PERSON OK: both sizes walk")
	quit()
