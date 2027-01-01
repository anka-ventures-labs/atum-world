extends SceneTree
# Somebody made up, in a pack as people/performer.gd reads it, by themselves and in the place of the figure of people/player.gd:
# godot --headless --script tests/anka_performer.gd -- WORK [PLAYERS], a folder with figures of people/player.gd
const Performer := preload("res://addons/anka_world/people/performer.gd")
const PlayerClose := preload("res://addons/anka_world/people/player_close.gd")
const MadeUp := preload("res://tools/people/made_up.gd")
const PLAN := {"who": "p000", "wears": "m_any", "moves": "any", "stuffs": {"top": "denim", "legs": "cord"}}

var failed := 0
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	failed += 1
	print("FAIL ", what)


func _initialize() -> void:
	run.call_deferred(OS.get_cmdline_user_args()[0].path_join("performer"))


func told(one: Node3D, part: String, key: String) -> Variant: return one.get(part).material_override.get_shader_parameter(key)


func run(work: String) -> void:
	check(not Performer.there(work, PLAN), "nobody is there yet")
	var nobody := Performer.new()
	root.add_child(nobody)
	check(not nobody.open(work, PLAN), "and cannot be opened")
	nobody.step(0.1)
	nobody.free()
	check(MadeUp.write(work, PLAN), "the pack is written")
	check(MadeUp.bones().size() == 52, "52 bones")
	check(Performer.there(work, PLAN) and Performer.folders(work, PLAN).size() == 4, "a head, clothes, a motion and weaves")
	for at: String in Performer.folders(work, PLAN): check(FileAccess.file_exists(at.path_join(Performer.folders(work, PLAN)[at])), at + " has its proof")
	var held: Array = await Performer.prepare(work, PLAN)
	check(held.size() >= 6, "what is large is read before")

	var one := Performer.new()
	root.add_child(one)
	check(one.open(work, PLAN, 3), "somebody opens")
	check(one.head.mesh.get_surface_count() == 1 and one.hair != null and one.brows != null and one.body != null, "with all their parts")
	check(one.eye_point().distance_to(Vector3(0, 1.68, -0.1)) < 0.03, "eyes where the head has them: %s" % one.eye_point())
	# Time and motions.
	one.habits = {"talk": 1}
	for i in 300: one.step(1.0 / 60.0)
	check(one.doing == "talk", "a habit")
	check(float(told(one, "body", "row")) >= 25.0 and float(told(one, "body", "row")) <= 49.0, "its rows alone: %s" % told(one, "body", "row"))
	# The gaze finds what is in front and leaves what is behind.
	one.look(Vector3(-1.0, 1.7, -1.2))
	for i in 90: one.step(1.0 / 60.0)
	check(told(one, "head", "gaze").x > 0.3, "they turn to their left: %s" % told(one, "head", "gaze"))
	check(one.sees(Vector3(0, 1.7, -2)) and not one.sees(Vector3(0, 1.7, 2)), "nobody sees behind them")
	one.look(Vector3(0.1, 1.7, 2.0))
	for i in 90: one.step(1.0 / 60.0)
	check(absf(told(one, "head", "gaze").x) < 0.05, "nor turns there")
	# A face that speaks, smiles and blinks uses eight shapes at most.
	one.speaking = 1.0
	one.mood = "smile"
	var mouths := {}
	var blinks := 0
	for i in 600:
		one.step(1.0 / 60.0)
		var now: PackedVector2Array = told(one, "head", "doing")
		check(now.size() == 8, "eight places")
		for v in now:
			if v.y > 0.05 and v != Vector2.ONE: mouths[one.sheet.acts[int(v.x)]] = true
			if v.y > 0.5 and one.sheet.acts[int(v.x)] == "lid": blinks += 1
	check(mouths.has("open") and mouths.has("smile_l") and blinks > 0, "a mouth that moves, a smile, a blink: %s" % [mouths.keys()])
	# Colours.
	one.dye({"top": Color.RED, "shoes": Color.BLACK, "hair": Color.WHITE})
	check(told(one, "body", "top") == Vector3(1, 0, 0) and told(one, "body", "shoes") == Vector3.ZERO and told(one, "hair", "dyed").x > 10.0, "dyed")
	check(told(one, "body", "trim") != null, "what is sewn on goes with it")
	one.hair_as(null)
	check(told(one, "hair", "dyed").is_equal_approx(Vector3.ONE), "their own hair again")
	one.tint(Color(0.3, 0.2, 0.15))
	check(told(one, "head", "tint").x < 0.6 and told(one, "body", "tint") == told(one, "head", "tint"), "another skin, on face and hands")
	one.tint(null)
	check(told(one, "head", "tint") == Vector3.ONE, "and their own")
	one.shadows(false)
	check(one.head.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and one.body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no shadows")
	one.shadows(true, false)
	check(one.head.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and one.hair.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "shadows without locks")
	# Light that was reckoned beforehand.
	one.stands_in([Vector3.ONE, Vector3.ZERO, Vector3.ONE, Vector3.ZERO, Vector3.ONE, Vector3.ONE], [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	one.lit(Vector3.ONE, Vector3.ZERO)
	check(told(one, "head", "baked") == 1.0 and told(one, "head", "key").x > 0.5 and absf(told(one, "head", "key").z) < 0.01, "the side that most light comes from")
	# Two who are alike share what was read, and it goes with the last of them.
	var twin := Performer.new()
	root.add_child(twin)
	twin.open(work, PLAN, 4)
	check(twin.head.mesh == one.head.mesh and twin.head.material_override != one.head.material_override, "one mesh, two looks")
	held.clear()
	var mesh: WeakRef = weakref(one.head.mesh)
	one.free()
	twin.free()
	await process_frame
	check(mesh.get_ref() == null, "nothing is kept")

	# In the place of the one who is played.
	var figures: Array = OS.get_cmdline_user_args().slice(1)
	for who in DirAccess.get_directories_at(figures[0]) if figures else []:
		var folder: String = figures[0].path_join(who)
		var you := PlayerClose.new()
		root.add_child(you)
		check(you.open(folder) and you.close == null, who + " is plain")
		check(not you.become(work, {"who": "p001"}) and you.close == null, "stays so if the other is not there")
		check(you.become(work, PLAN), "becomes somebody")
		for i in 30: you.step(1.0 / 60.0, {"how": "foot", "at": Transform3D(Basis(Vector3.UP, 1.0), Vector3(3, 1, 7)), "floor": Callable()})
		await process_frame
		var eyes: Vector3 = you.close.to_global(you.close.eye_point())
		check(absf(eyes.x - 3.0) < 0.35 and absf(eyes.z - 7.0) < 0.35 and eyes.y > 2.4 and eyes.y < 2.95, "%s stands where the figure stands: %s" % [who, eyes])
		check(you.close.moves.is_empty(), "and moves as the figure does")
		you.be_plain()
		check(you.close == null and you._parts.all(func(part): return part.visible), "and is plain again")
		you.free()
	if failed == 0: print("ANKA PERFORMER OK (%d checks)" % checks)
	quit(mini(failed, 1))
