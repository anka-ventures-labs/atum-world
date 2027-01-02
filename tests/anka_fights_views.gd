extends SceneTree
## Renders 4-frame visual strips of a blow, a block, a fall, a grab, a disarm, and
## the end of a fight — each from BOTH a side camera and the player's camera —
## using StandIn + Rocketbox figures in the two invented settings (alley 1v4 and open yard).
##
## Run via tools/play/draw.py:
##   GODOT=~/tools/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64 python3 tools/play/draw.py \
##     --draw-pictures /tmp/fights_pics --path . --fixed-fps 60 --quit-after 3000 \
##     --script tests/anka_fights_views.gd -- --pictures /tmp/fights_pics

const Host := preload("res://addons/anka_world/fighting/host.gd")
const Motions := preload("res://addons/anka_world/fighting/motions.gd")
const Props := preload("res://addons/anka_world/fighting/props.gd")
const StandIn := preload("res://addons/anka_world/people/standin.gd")
const Controller := preload("res://addons/anka_world/people/controller.gd")

const DT := 1.0 / 60.0
const FRAME_W := 480
const FRAME_H := 300

var out_dir := "/tmp/fights_pics"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var pi := args.find("--pictures")
	if pi >= 0 and pi + 1 < args.size():
		out_dir = args[pi + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	run.call_deferred()


func _make_stage() -> Dictionary:
	var stage := Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("cfdceb")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("dce4ee")
	e.ambient_light_energy = 0.72
	env.environment = e
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.45
	sun.light_color = Color("fff3de")
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-42.0, -32.0, 0.0)
	stage.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.45
	fill.light_color = Color("b7d2f0")
	fill.rotation_degrees = Vector3(-25.0, 140.0, 0.0)
	stage.add_child(fill)
	var cam := Camera3D.new()
	cam.fov = 52.0
	cam.near = 0.05
	cam.far = 120.0
	stage.add_child(cam)
	cam.make_current()
	return {"stage": stage, "cam": cam}


func _add_solid_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, layer := 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.88
	bm.material = mat
	mi.mesh = bm
	body.add_child(mi)
	body.position = pos
	parent.add_child(body)
	return body


func _add_floor_grid(parent: Node3D, size: Vector3, color_a: Color, color_b: Color) -> void:
	_add_solid_box(parent, size, Vector3(0.0, -size.y * 0.5, 0.0), color_a, Host.SCENERY_LAYER)
	# Subtle metre-scale floor stripes so foot contact & non-sliding are immediately visible.
	for i in range(-6, 7):
		var stripe := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(size.x * 0.96, 0.004, 0.04)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color_b
		mat.roughness = 0.92
		bm.material = mat
		stripe.mesh = bm
		stripe.position = Vector3(0.0, 0.002, float(i))
		parent.add_child(stripe)


func _snap_view(cam: Camera3D, eye: Vector3, target: Vector3) -> Image:
	cam.look_at_from_position(eye, target, Vector3.UP)
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.resize(FRAME_W, FRAME_H, Image.INTERPOLATE_LANCZOS)
	return img


func _save_strip(name: String, frames: Array[Image]) -> void:
	var n := frames.size()
	var pad := 6
	var w := n * FRAME_W + (n - 1) * pad
	var out := Image.create(w, FRAME_H, false, Image.FORMAT_RGB8)
	out.fill(Color(0.14, 0.15, 0.17))
	for i in n:
		var src := frames[i]
		src.convert(Image.FORMAT_RGB8)
		out.blit_rect(src, Rect2i(0, 0, FRAME_W, FRAME_H), Vector2i(i * (FRAME_W + pad), 0))
	var path := out_dir.path_join(name + ".png")
	out.save_png(path)
	print("SAVED ", path)


func _capture_pair(cam: Camera3D, side_eye: Vector3, side_look: Vector3, player_eye: Vector3, player_look: Vector3, side_frames: Array[Image], player_frames: Array[Image]) -> void:
	side_frames.append(await _snap_view(cam, side_eye, side_look))
	player_frames.append(await _snap_view(cam, player_eye, player_look))


func _player_cam_for(hero: Host.Fighter, foe: Host.Fighter) -> Array:
	var mid := hero.global_position.lerp(foe.global_position, 0.55) + Vector3.UP * 1.12
	var fwd := hero.heading()
	var right := fwd.cross(Vector3.UP).normalized()
	var eye := hero.global_position - fwd * 2.55 + right * 1.18 + Vector3.UP * 1.72
	return [eye, mid]


func _load_plain(file: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(FileAccess.get_file_as_bytes("res://assets/" + file + ".glb.bin"), "", state) != OK:
		return null
	return doc.generate_scene(state)


func run() -> void:
	await _strip_blow_and_block()
	await _strip_fall_and_end()
	await _strip_grab_and_disarm()
	Motions.clear_cache()
	Props.clear_cache()
	print("ANKA FIGHTS VIEWS OK")
	quit(0)


# 1 & 2. Blow (height-matched tall vs short in alley) and Block strips
func _strip_blow_and_block() -> void:
	var setup := _make_stage()
	var stage: Node3D = setup.stage
	var cam: Camera3D = setup.cam
	_add_floor_grid(stage, Vector3(12.0, 0.4, 18.0), Color("8e8c87"), Color("6f6d68"))
	_add_solid_box(stage, Vector3(0.4, 3.2, 16.0), Vector3(-2.5, 1.6, 0.0), Color("a89888"), Host.SCENERY_LAYER)
	_add_solid_box(stage, Vector3(0.4, 3.2, 16.0), Vector3(2.5, 1.6, 0.0), Color("9d8d7e"), Host.SCENERY_LAYER)

	var cast := StandIn.new({
		"hero": {"height": 1.84, "top": "#2b5b76", "legs": "#232a34", "hair": "#231c18"},
		"short_foe": {"height": 1.54, "top": "#b34d39", "legs": "#2c2828", "hair": "#3b2a20"},
		"mid_foe": {"height": 1.72, "top": "#c28538", "legs": "#2b3036"},
	})
	var host := Host.new()
	host.bounds = Rect2(Vector2(-2.2, -7.0), Vector2(4.4, 14.0))
	host.ai = false
	host.use_ragdoll = false
	stage.add_child(host)
	var hero := host.add_fighter({"id": "hero", "person": cast.spawn({"like": "hero"}), "side": 0, "at": Vector3(0.0, 0.0, 1.0), "yaw": 0.0, "wind": 140.0})
	var foe := host.add_fighter({"id": "short", "person": cast.spawn({"like": "short_foe"}), "side": 1, "at": Vector3(0.0, 0.0, 0.0), "yaw": PI, "wind": 120.0})
	var bg_foe := host.add_fighter({"id": "mid", "person": cast.spawn({"like": "mid_foe"}), "side": 1, "at": Vector3(-1.3, 0.0, -1.7), "yaw": PI, "wind": 100.0})
	host.set_style("boxing")
	await physics_frame

	# --- BLOW strip (4 frames: stance, windup, height-matched contact on short foe, follow-through)
	var blow_side: Array[Image] = []
	var blow_play: Array[Image] = []
	for _k in 5: host.step(DT, {})
	var side_eye := Vector3(2.15, 1.18, 0.50)
	var side_look := Vector3(0.0, 1.02, 0.50)
	var pc := _player_cam_for(hero, foe)
	await _capture_pair(cam, side_eye, side_look, pc[0], pc[1], blow_side, blow_play)
	host.step(DT, {"pressed": {"strike": true}})
	for k in range(1, 20):
		host.step(DT, {})
		if k in [5, 10, 16]:
			var mid_z := (hero.global_position.z + foe.global_position.z) * 0.5
			side_eye = Vector3(2.15, 1.18, mid_z)
			side_look = Vector3(0.0, 1.02, mid_z)
			pc = _player_cam_for(hero, foe)
			await _capture_pair(cam, side_eye, side_look, pc[0], pc[1], blow_side, blow_play)
	_save_strip("blow_side", blow_side)
	_save_strip("blow_player", blow_play)

	# --- BLOCK strip (4 frames: guard raised, rival windup, blocked contact, recovery)
	for _k in 35: host.step(DT, {})
	hero.global_position = Vector3(0.0, 0.0, 1.05)
	foe.global_position = Vector3(0.0, 0.0, 0.0)
	hero.rotation.y = 0.0
	foe.rotation.y = PI
	bg_foe.global_position = Vector3(-1.3, 0.0, -2.0)
	var block_side: Array[Image] = []
	var block_play: Array[Image] = []
	for _k in 12: host.step(DT, {"held": {"counter": true}})
	side_eye = Vector3(2.15, 1.18, 0.52)
	side_look = Vector3(0.0, 1.05, 0.52)
	pc = _player_cam_for(hero, foe)
	await _capture_pair(cam, side_eye, side_look, pc[0], pc[1], block_side, block_play)
	foe.act("cross")
	for k in range(1, 24):
		host.step(DT, {"held": {"counter": true}})
		if k == 13:
			host._deliver_rival_hit(foe, 10.0, false)
		if k in [7, 13, 21]:
			pc = _player_cam_for(hero, foe)
			await _capture_pair(cam, side_eye, side_look, pc[0], pc[1], block_side, block_play)
	_save_strip("block_side", block_side)
	_save_strip("block_player", block_play)

	host.end_fight()
	stage.free()
	await process_frame


# 3 & 6. Fall (real Jolt fall inside alley walls) and End-of-fight (surrender, sit/flee, restored person) strips
func _strip_fall_and_end() -> void:
	var setup := _make_stage()
	var stage: Node3D = setup.stage
	var cam: Camera3D = setup.cam
	_add_floor_grid(stage, Vector3(12.0, 0.4, 18.0), Color("8a8a86"), Color("6c6c68"))
	_add_solid_box(stage, Vector3(0.4, 3.2, 16.0), Vector3(-2.5, 1.6, 0.0), Color("a09386"), Host.SCENERY_LAYER)
	_add_solid_box(stage, Vector3(0.4, 3.2, 16.0), Vector3(2.5, 1.6, 0.0), Color("94877b"), Host.SCENERY_LAYER)
	# Kerb seat bench along right alley wall for beaten rival.
	_add_solid_box(stage, Vector3(0.45, 0.36, 2.2), Vector3(2.05, 0.18, -1.0), Color("706a64"), Host.SCENERY_LAYER)

	var cast := StandIn.new({
		"hero": {"height": 1.74, "top": "#2b5b76", "legs": "#232a34"},
		"rival": {"height": 1.76, "top": "#b5523b", "legs": "#2d2626"},
	})
	var hero_person := cast.spawn({"like": "hero"})
	stage.add_child(hero_person)
	var host := Host.new()
	host.bounds = Rect2(Vector2(-2.2, -7.0), Vector2(4.4, 14.0))
	host.seats = [Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(1.55, 0.0, -1.0))]
	host.ai = false
	host.use_ragdoll = true
	stage.add_child(host)
	var hero := host.add_fighter({"id": "hero", "person": hero_person, "side": 0, "at": Vector3(0.0, 0.0, 1.1), "yaw": 0.0, "wind": 140.0})
	var foe := host.add_fighter({"id": "rival", "person": cast.spawn({"like": "rival"}), "side": 1, "at": Vector3(0.0, 0.0, 0.0), "yaw": PI, "wind": 20.0, "outcome": "sit", "lie_for": 0.9})
	host.set_style("muay_thai")
	await physics_frame

	var fall_side: Array[Image] = []
	var fall_play: Array[Image] = []
	var end_side: Array[Image] = []
	var end_play: Array[Image] = []
	var side_eye := Vector3(2.15, 1.25, 0.15)
	var side_look := Vector3(0.0, 0.85, -0.25)

	# Heavy kick knocks foe down with real Jolt physics!
	host.step(DT, {"pressed": {"heavy": true}})
	var snap_fall := [14, 34, 62, 130]
	var snap_end := [165, 220, 290]
	for k in range(1, 300):
		host.step(DT, {})
		await physics_frame
		if k in snap_fall:
			var pc := _player_cam_for(hero, foe)
			var mid_z := (hero.global_position.z + foe.global_position.z) * 0.5
			await _capture_pair(cam, Vector3(2.15, 1.25, mid_z), Vector3(0.0, 0.78, mid_z), pc[0], pc[1], fall_side, fall_play)
		if k in snap_end:
			var pc := _player_cam_for(hero, foe)
			await _capture_pair(cam, Vector3(-1.95, 1.45, 0.2), Vector3(0.55, 0.85, -0.3), pc[0], pc[1], end_side, end_play)

	# Frame 4 of `end`: after host.end_fight(), borrowed hero_person stands upright, hands lowered & free!
	var final_pos := hero.global_position
	host.end_fight()
	await process_frame
	await process_frame
	hero_person.global_position = final_pos
	await _capture_pair(cam, Vector3(2.15, 1.25, final_pos.z), final_pos + Vector3.UP * 0.95,
		final_pos + Vector3(1.0, 1.55, 2.35), final_pos + Vector3.UP * 1.0, end_side, end_play)

	_save_strip("fall_side", fall_side)
	_save_strip("fall_player", fall_play)
	_save_strip("end_side", end_side)
	_save_strip("end_player", end_play)

	stage.free()
	await process_frame


# 4 & 5. Grab (sustained shield hold + hand contact + throw) and Disarm (bat snatch + catch) strips
func _strip_grab_and_disarm() -> void:
	var setup := _make_stage()
	var stage: Node3D = setup.stage
	var cam: Camera3D = setup.cam
	_add_floor_grid(stage, Vector3(24.0, 0.4, 24.0), Color("9a9588"), Color("7d786c"))
	_add_solid_box(stage, Vector3(10.0, 2.8, 0.5), Vector3(0.0, 1.4, -4.5), Color("b0a08e"), Host.SCENERY_LAYER)

	var plain_a := _load_plain("walkers/rocketbox/m01")
	var plain_b := _load_plain("walkers/rocketbox/f01")
	stage.add_child(plain_a)
	stage.add_child(plain_b)
	var cast := StandIn.new({"flank": {"height": 1.78, "top": "#566849", "legs": "#282c26"}})

	var host := Host.new()
	host.ai = false
	host.use_ragdoll = false
	stage.add_child(host)
	var hero := host.add_fighter({"id": "duelist", "figure": plain_a, "side": 0, "at": Vector3(0.0, 0.0, 1.05), "yaw": 0.0, "wind": 140.0})
	var rival := host.add_fighter({"id": "bat_foe", "figure": plain_b, "side": 1, "at": Vector3(0.0, 0.0, 0.0), "yaw": PI, "wind": 110.0, "prop": "bat"})
	var flank := host.add_fighter({"id": "flanker", "person": cast.spawn({"like": "flank"}), "side": 1, "at": Vector3(0.2, 0.0, -2.0), "yaw": PI, "wind": 100.0})
	await physics_frame

	# --- DISARM strip (4 frames: rival armed with bat, snatch wrench, bat airborne, player holds caught bat)
	var dis_side: Array[Image] = []
	var dis_play: Array[Image] = []
	for _k in 6: host.step(DT, {})
	var side_eye := Vector3(2.25, 1.22, 0.48)
	var side_look := Vector3(0.0, 1.05, 0.48)
	var pc := _player_cam_for(hero, rival)
	await _capture_pair(cam, side_eye, side_look, pc[0], pc[1], dis_side, dis_play)
	host.grab.disarm(host, hero, rival, false, false)
	for k in range(1, 20):
		host.step(DT, {})
		await physics_frame
		if k in [4, 11]:
			pc = _player_cam_for(hero, rival)
			await _capture_pair(cam, side_eye, side_look, pc[0], pc[1], dis_side, dis_play)
		if k == 14:
			host.grab.catch_disarmed(host, hero)
			for _m in 4: host.step(DT, {})
			pc = _player_cam_for(hero, rival)
			await _capture_pair(cam, side_eye, side_look, pc[0], pc[1], dis_side, dis_play)
	_save_strip("disarm_side", dis_side)
	_save_strip("disarm_player", dis_play)

	# --- GRAB strip (4 frames: rear approach, sustained shield hold with hand contact, flanker attack blocked by shield, throw forward)
	host.equip("", hero)
	for b in host.loose:
		if is_instance_valid(b): b.queue_free()
	host.loose.clear()
	for _k in 12:
		host.step(DT, {})
		await physics_frame
	hero.global_position = Vector3(0.0, 0.0, 0.90)
	rival.global_position = Vector3(0.0, 0.0, 0.25)
	hero.rotation.y = 0.0
	rival.rotation.y = 0.0
	flank.global_position = Vector3(0.0, 0.0, -1.6)
	var grab_side: Array[Image] = []
	var grab_play: Array[Image] = []
	for _k in 6: host.step(DT, {})
	side_eye = Vector3(2.25, 1.24, 0.35)
	side_look = Vector3(0.0, 1.05, 0.35)
	pc = _player_cam_for(hero, rival)
	await _capture_pair(cam, side_eye, side_look, pc[0], pc[1], grab_side, grab_play)
	host.grab.begin_grab(host, hero, rival, true, true, 0.0)
	for _k in 10:
		host.step(DT, {})
		await physics_frame
	pc = _player_cam_for(hero, rival)
	await _capture_pair(cam, side_eye, side_look, pc[0], pc[1], grab_side, grab_play)
	# Flanker steps in and strikes the human shield!
	flank.global_position = Vector3(0.0, 0.0, -0.85)
	flank.act("cross")
	for k in 10:
		host.step(DT, {})
		if k == 7: host._deliver_rival_hit(flank, 12.0, false)
	pc = _player_cam_for(hero, flank)
	await _capture_pair(cam, Vector3(2.45, 1.25, 0.10), Vector3(0.0, 1.02, 0.10), pc[0], pc[1], grab_side, grab_play)
	# Throw held rival away!
	flank.global_position = Vector3(3.0, 0.0, -2.0)
	host.grab.throw_held(host, Vector3.FORWARD, 6.8)
	for _k in 16:
		host.step(DT, {})
		await physics_frame
	pc = _player_cam_for(hero, rival)
	await _capture_pair(cam, Vector3(2.55, 1.25, -0.25), Vector3(0.0, 1.00, -0.25), pc[0], pc[1], grab_side, grab_play)
	_save_strip("grab_side", grab_side)
	_save_strip("grab_player", grab_play)

	host.end_fight()
	stage.free()
	await process_frame
