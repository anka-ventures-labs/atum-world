extends SceneTree
## Forward+ contact sheet. --script tests/anka_player_views.gd -- /path/sheet.jpg pf
const Player := preload("res://addons/anka_world/people/player.gd")
const Car := preload("res://addons/anka_world/vehicles/car.gd")
var you := Player.new()
var eye := Camera3D.new()
var car := Car.new()
var sheet := Image.create(1920, 800, false, Image.FORMAT_RGB8)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(640, 400)
	root.msaa_3d = Viewport.MSAA_4X
	root.add_child(eye)
	eye.near = 0.04
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	world.environment = env
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 37, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 14.0
	sun.light_energy = 2.1
	root.add_child(sun)
	var floor_ := MeshInstance3D.new()
	var ground := PlaneMesh.new()
	ground.size = Vector2(80, 80)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("b7af9d")
	ground.material = stone
	floor_.mesh = ground
	root.add_child(floor_)
	eye.look_at_from_position(Vector3(0.5, 1.58, 3.3),Vector3.UP * 0.9)
	for i in 12: await RenderingServer.frame_post_draw
	var base := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) + Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	root.add_child(you)
	for who in [args[1], "pm" if args[1] == "pf" else "pf"]:
		var path := args[0] if who == args[1] else args[0].get_basename() + "-other.jpg"
		await six(who, path, base, draws, sun)
	car.free()
	quit()


func six(who: String, path: String, base: float, draws: float, sun: DirectionalLight3D) -> void:
	print(who)
	if not you.open("res://assets/people/players/" + who):
		quit(1)
		return
	var at := Transform3D.IDENTITY
	eye.fov = 40
	for i in 4:
		var speed := [1.5, 3.8, 0.0, 0.0][i] as float
		for j in [44, 53, 60, 60][i]:
			at.origin.z -= speed / 60.0
			you.step(1.0 / 60, {"how":"foot", "at":at, "speed":speed, "running":speed > 2})
		var offset := Vector3(0.5, 1.58, 3.3) if i < 3 else Vector3(1.6, 1.58, -2.7)
		eye.look_at_from_position(at.origin + offset, at.origin + Vector3.UP * 0.9)
		await take(i)
	if who == OS.get_cmdline_user_args()[1]: print("figure texture + buffer delta ", Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) + Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) - base)
	print("figure draws incl depth and shadows ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME) - draws)
	root.add_child(car)
	car.open("res://assets/cars/model_y", {"inside":true, "probe":false})
	car.move(0.0, 0, 0.09)
	car.cabin.daylight(Vector3.ONE * 0.65, Vector3.ONE * sun.light_energy, sun.global_basis.z, true)
	for i in [4,5]:
		you.step(0.016, {"at":car.global_transform,"how":"car","wheel":Car.rim_angle(car.wheel_angle),"car":car,"seen":"headless" if i==5 else "all"})
		if i == 4:
			eye.fov = 25
			eye.look_at_from_position(Vector3(-0.5,2.35,7.6),Vector3(0,1,0))
		else:
			eye.fov = 74
			eye.global_transform = car.view(0, -0.22)
		car.show_at(0.016, eye, {"daylight":1.0, "inside":i==5})
		await take(i)
	if sheet.save_jpg(path, 0.96) != OK:
		quit(1)
		return
	eye.fov = 48
	eye.look_at_from_position(Vector3(-4,1.8,1.3),Vector3(-0.95,0.9,0))
	car.show_at(0, eye, {"daylight":1.0, "inside":false})
	var feet := Transform3D(Basis(Vector3.UP,-1.1),Vector3(-1.38,0,0.52))
	you.step(0.016, {"how":"foot","at":feet})
	for i in 6:
		you.step(0.26, {"how":"in" if i < 3 else "out","at":car.global_transform,"car":car,"wheel":Car.rim_angle(car.wheel_angle)})
		await take(i)
		if i == 2: you.cut()
	you.cut()
	if sheet.save_jpg(path.get_basename() + "-door.jpg", 0.96) != OK: quit(1)
	car.free()
	car = Car.new()


func take(index: int) -> void:
	for i in 6: await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.convert(Image.FORMAT_RGB8)
	frame.resize(640, 400)
	sheet.blit_rect(frame, Rect2i(0,0,640,400), Vector2i(index%3 * 640, index/3 * 400))
	print(index, " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " memory ", Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
