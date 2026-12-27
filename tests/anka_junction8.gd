extends SceneTree
## Real controller, normal physics loop and a unique temporary snapshot.
var failed:=false

func _initialize() -> void: play.call_deferred()

func check(ok:bool,reason:String) -> void:
	if ok: return
	failed=true
	push_error(reason)

func tap(code:int) -> void:
	for pressed in [true,false]:
		var key:=InputEventKey.new()
		key.physical_keycode=code
		key.pressed=pressed
		Input.parse_input_event(key)
		Input.flush_buffered_events()

func tick(n:int) -> void:
	for i in n: await physics_frame

func play() -> void:
	if not ResourceLoader.exists("res://tools/impact/junction.tscn"):
		push_error("No crossing scene")
		quit(1)
		return
	var game=load("res://tools/impact/junction.tscn").instantiate()
	game.cross_path="user://junction-test-%d.save"%OS.get_process_id()
	root.add_child(game)
	await tick(5)
	var scene=game.run
	check(scene.revised and scene.mode=="junction","Wrong opening test")
	var a=scene.player
	var b=scene.traffic
	var start:Vector3=a.position
	var blocked_save:=false
	for i in 64:
		await physics_frame
		if a.pair.active and not blocked_save:
			tap(KEY_F5)
			blocked_save=game.dash.text=="Wait for contact to end" and not FileAccess.file_exists(game.cross_path)
	check(blocked_save,"Allowed a partial save during contact")
	print("First event ",scene.first," work ",a.pair.work," and ",b.pair.work," J")
	check(a.pair.hits==1 and a.pair.ticks>1 and b.pair.work>a.pair.work and a.pair.work>10000.,"Missing two-sided load")
	check(a.pair.impulse.is_equal_approx(-b.pair.impulse) and not a.pair.active,"Impulse mismatch or stuck pair")
	var initial:float=a.car.wreck.depth[0]
	var people:Array=scene.reactions.occupants()
	check(people.size()==3 and people[0].deployed and people[1].deployed,"Front restraints did not deploy")
	check(not people[2].deployed,"Side impact fired frontal bag")
	await tick(125)
	print("Street ",a.position," ",b.position," pier ",scene.shop.stress," loose ",b.mechanics.loose.keys())
	var chain:Array=scene.events.map(func(e):return e.id)
	check(chain.find("impact")>=0 and chain.find("glass")>chain.find("impact"),"Glass failure order")
	check(scene.shop.panes[0].shattered and scene.shop.stress.y>.1 and scene.shop.stress.x==0.,"Wrong support or missing window breach")
	check(initial>.05 and a.car.wreck.depth[0]>initial+.025 and b.position.z<0.,"Missed secondary strike")
	check(not b.mechanics.loose.is_empty() and a.mechanics.power<.95,"Missing mechanical damage")
	check(scene.blocked>=2 and scene.reactions.avoided>0,"Traffic or bystander failed to react")
	for follower in scene.commuters:
		print("Follower brake ",follower.brake," speed ",follower.linear_velocity.length())
		check(follower.brake>.1 and follower.linear_velocity.length()<7.,"Following car failed to slow")
	check(not a.get_collision_exceptions().has(b),"Pair exemption leaked")
	var crush:float=a.car.wreck.depth[0]
	var before:int=a.skin.writes
	var reused:int=a.skin.reused
	a.skin.mark()
	a.skin.update()
	print("Hull writes ",before," unchanged ",reused)
	check(before>0 and a.skin.writes==before and a.skin.reused>reused,"Rebuilt unchanged contact hulls")
	var post:Vector2=scene.shop.stress
	tap(KEY_F5)
	check(game.dash.text=="Street saved","Could not save")
	tap(KEY_N)
	check(game.cam.view==game.Rig.DASH,"Missing second seat")
	tap(KEY_V)
	await tick(66)
	check(not game.run.revised and not game.run.player.pair and not game.run.reactions.deployed,"Lost 7.0 comparison")
	check(game.cam.view==game.Rig.DASH and game.run.first>0.,"Camera or collision missing after switch")
	tap(KEY_F9)
	await tick(3)
	check(game.run.revised and game.run.aftermath and not game.run.driving,"Restore launched another crash")
	check(game.run.reactions.deployed and game.run.reactions.occupants()[1].deployed,"Restored restraints rearmed")
	check(is_equal_approx(game.run.player.car.wreck.depth[0],crush) and game.run.shop.stress.is_equal_approx(post),"Restore changed impact damage")
	# Restoring a snapshot parks the traffic. It must not suppress new
	# hazards. Present a fresh fast fragment to the last standing walker.
	var piece:=preload("res://addons/anka_world/breaking/chunk.gd").new()
	piece.mass=3.
	piece.position=game.run.crowd.back().who.global_position+Vector3(0.,1.,.12)
	game.run.add_child(piece)
	preload("res://addons/anka_world/breaking/chunk.gd").loose.append(piece)
	piece.linear_velocity=Vector3.FORWARD*12.
	var blows:int=game.run.debris_watch.blows
	game.run.respond(1./60.)
	check(game.run.debris_watch.blows>blows,"Restored street ignored new debris")
	piece.free()
	tap(KEY_L)
	for code in [KEY_7,KEY_8]:
		tap(code)
		await tick(75)
		var other=game.run
		print("Trial ",code," work ",other.player.pair.work," / ",other.traffic.pair.work)
		check(other.player.pair.hits>=1 and not other.detail and other.first>0.,"Missing low detail contact")
		check(other.traffic.mass>other.player.mass if code==KEY_8 else other.mirror,"Mirror or mass swap failed")
		check(other.traffic.linear_velocity.is_finite(),"Non-finite exit velocity")
	tap(KEY_6)
	await tick(5)
	tap(KEY_A)
	check(not game.run.driving and game.run.player.position.distance_to(start)<1.,"Manual takeover failed")
	tap(KEY_0)
	check(game.run.mode=="fuel" and game.run.driving,"Lost market drive")
	if FileAccess.file_exists(game.cross_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(game.cross_path))
	game.free()
	if not failed: print("ANKA JUNCTION8 OK")
	quit(int(failed))
