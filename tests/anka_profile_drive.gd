extends SceneTree
## The same driver and ground APIs in two unrelated, georeferenced road networks.
const ProfileRoad := preload("../addons/anka_world/onward/profile_road.gd")
const Traffic := preload("../addons/anka_world/streets/traffic.gd")
const Driver := preload("../addons/anka_world/streets/driver.gd")
const Road := preload("../addons/anka_world/onward/road.gd")
const Later := preload("../addons/anka_world/onward/later.gd")
const Roadside := preload("../addons/anka_world/streets/roadside.gd")
const Part := preload("../addons/anka_world/onward/profile_stretch.gd")
const Coast := preload("../addons/anka_world/audio/coast_sound.gd")

var checks := 0
var failed := false


class ProbedRoad extends ProfileRoad:
	var owner_queries := 0

	func whose(at: Vector3) -> Stretch:
		owner_queries += 1
		return super(at)


class Queue extends Later:
	var tasks := {}

	func ask(path: String, then: Callable, _away := 0.0) -> void:
		tasks[path] = then

	func cancel(path: String) -> void:
		tasks.erase(path)

	func answer(source: String, bad := false) -> void:
		for name: String in tasks.keys():
			if not tasks.has(name): continue
			var callback: Callable = tasks[name]
			tasks.erase(name)
			callback.call(PackedByteArray() if bad else FileAccess.get_file_as_bytes(source.path_join(name.get_file())))


func expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok and not failed:
		failed = true
		push_error(why)


func wait_for(section: String, road: Road, queue: Queue, source: String) -> bool:
	for i in 1200:
		if road.ready_stretch(section): return true
		if road.failed_stretch(section): return false
		if queue != null: queue.answer(source)
		await process_frame
	return false


# A change of map creates a fresh driver. Picking up automatic steering
# in a moving car must not start the low-speed parking manoeuvre.
func rolling(road: ProfileRoad, step: int, start: Transform3D) -> void:
	var traffic := Traffic.new()
	traffic.setup(road.here.net)
	var player := Driver.new()
	player.setup(road.here.town.footing, traffic)
	var yaw := start.basis.get_euler().y
	player.place(start.origin + start.basis.x * .12, yaw + .035)
	player.drive.speed = 11.0
	var before := player.pose.origin
	expect(player.go(road.onward(step)), "moving car could not pick up the route")
	if not player.driving_itself(): return
	expect(player.me.loose.is_empty(), "moving car starts a parking manoeuvre")
	var joined := Traffic.flat(traffic.pose(player.me))
	expect(before.distance_to(joined.origin) < .01, "car jumped when taking the wheel")
	expect(absf(angle_difference(yaw + .035, joined.basis.get_euler().y)) < .001, "heading changed on handover")
	for tick in 12:
		player.step(1.0/60.0)
		traffic.step(1.0/60.0,player.seen())
	expect(player.speed() > 8.0 and player.pose.origin.distance_to(before) > 1.75,
		"lost speed on a clear lane: %.3f" % player.speed())
	player.release()
	player.place(start.origin, yaw)
	expect(player.go(road.onward(step)) and not player.me.loose.is_empty(), "parked car missed the ordinary lane approach")
	player.release()
	player.place(start.origin, yaw + .6)
	player.drive.speed = 6.
	if player.go(road.onward(step)):
		expect(not player.me.loose.is_empty(), "an angled car snapped onto the lane")
		player.release()


func drive(road: ProfileRoad, step: int, shifts: Array, start: Transform3D) -> void:
	var traffic := Traffic.new()
	traffic.setup(road.here.net)
	var player := Driver.new()
	var ground = road.here.town.footing
	player.setup(ground, traffic)
	player.place(start.origin,start.basis.get_euler().y)
	var standing: Vector3 = ground.standing(start.origin)
	expect(standing.is_finite() and standing.distance_to(start.origin) < 1.0, "could not stand on lane")
	expect(player.go(road.onward(step)), "driver could not find a through route")
	if failed: return
	for tick in 480:
		player.step(1.0/60.0)
		traffic.step(1.0/60.0,player.seen())
		var body := player.pose.origin
		body.y = ground.base(body.x,body.z)
		road.occupy([body])
		if road.cross(body):
			var speed := player.speed()
			var by: Vector3 = shifts[-1]
			traffic.ground = road.here.town.footing
			traffic.carry_over(road.here.net,by)
			player.carry_over(traffic.ground,by,road.onward(step))
			expect(player.driving_itself() and player.speed() >= speed - .1 and speed > 1.0, "driver stopped at change of frame")
			expect(player.pose.origin.distance_to(Vector3(body.x,0,body.z)+by) < .01, "relocated driver")
			player.release()
			return
	expect(false,"driver never crossed")


func surf(road: ProbedRoad, wet: bool) -> void:
	var sheet := road.shore()
	expect(absf(sheet.level - .9) < .001, "surf has the wrong level")
	if not wet:
		expect(sheet.shore.is_empty(), "surf on a dry climb")
		return
	var metres := 0.0
	for piece: Array in sheet.shore:
		expect(piece[2] > 0.0 and piece[3] >= 0.0 and piece[3] <= 1.0, "shore expects length and exposure")
		metres += piece[2]
	expect(absf(metres - 150.0) < .05, "surveyed shoreline length changed")
	expect(sheet.shore.size() >= 3 and sheet.shore.size() <= 9, "shore sampled at road density")
	var coast := Coast.new()
	coast.along(sheet, road)
	coast.swell(1.4, 87.)
	coast.budget = 1
	var ear := road.pose_at(75.).origin + Vector3.UP * 1.45
	var probes := road.owner_queries
	for jump in 2:
		coast.sync(.016, ear)
		expect(coast._i == 1, "first listen ignored the ground budget")
		for i in sheet.shore.size() - 1: coast.sync(.016, ear)
		expect(coast._i == 0 and is_finite(coast.roar) and coast.roar > -100., "no complete surf round")
		ear.x += 65.
	expect(road.owner_queries == probes, "sound rays searched for the nearest lane")
	coast.carry_over({"level":.9, "shore":[], "incremental":true}, road)
	coast.sync(.016, ear)
	expect(coast.roar == Coast.NONE and coast.hiss == Coast.NONE, "evicted surf still playing inland")
	coast.free()


func growth(road: ProfileRoad) -> Dictionary:
	var found := {}
	var shifted := 0
	expect(road.has_method("plants_in"), "missing surveyed plants")
	if not road.has_method("plants_in"): return {}
	for r in [Rect2(-4096,-4096,4096,8192),Rect2(0,-4096,4096,8192)]:
		var rows: PackedFloat32Array = road.call("plants_in",r)
		expect(rows.size() % 8 == 0, "partial thicket record")
		for i in range(0,rows.size(),8):
			var at := Vector3(rows[i+1],rows[i+2],rows[i+3])
			# Ground coordinates are exact in thirty-seconds of a metre. Rounding
			# half centimetres separately on either side of zero changes the key.
			var key := Vector2i(roundi(at.x * 32),roundi(at.z * 32)) + road.origin * 32
			expect(r.has_point(Vector2(at.x,at.z)) and not found.has(key), "plant drawn twice or in the wrong tile")
			var valid := false
			for part: Part in road.stretches.values():
				var p := at - part.position
				var high := part.scene.terrain_height(p.x,p.z)
				if not is_finite(high) or absf(high-p.y) > .01: continue
				var code := part.scene.kind_at(p.x,p.z)
				if code != ("T" if rows[i] == 0. else "G"): continue
				if not part.scene.body_clear(Transform3D(Basis.IDENTITY,p),Vector2.ONE*.5): continue
				var ground := part.scene._terrain.ground
				var index := int(ground.sample(p.x,p.z).y)
				var vertex := ground.points[index]
				if Vector2(p.x-vertex.x,p.z-vertex.z).length() > .05: shifted += 1
				valid = true
				break
			expect(valid, "vegetation off its ground or inside a building")
			expect(rows[i+5] > 0. and rows[i+6] > 0. and rows[i+5] < (12. if rows[i] == 0 else 2.),
				"vegetation size")
			found[key] = [rows[i],rows[i+2],rows[i+4],rows[i+5],rows[i+6],rows[i+7]]
	expect(not found.is_empty(), "empty verge")
	expect(shifted > found.size() * .4,"plants still line up on the survey grid")
	return found


func check(folder: String, remote: bool) -> void:
	for bad in ["jump.json","bad_edges.json"]:
		var probe := ProfileRoad.new()
		expect(not probe.open(folder.path_join(bad),folder), "accepted bad catalogue " + bad)
		probe.free()
	var road := ProbedRoad.new()
	var queue := Queue.new() if remote else null
	road.later = queue
	road.incremental = remote
	road.options = {"side":"left" if remote else "right","speed":17.0,"budget_usec":2000}
	road.options.plants = {"T":10.0,"G":8.0}
	road.options.growth = {"kinds":["spire","bush"],"cover":{
			"T":{"kind":"spire","height":[5.,11.],"breadth":[2.,4.],"scatter":2.1},
			"G":{"kind":"bush","height":[.6,1.7],"breadth":[.8,1.9],"scatter":1.6}}}
	var sea_bindings := []
	var common_bindings := []
	var shared := ShaderMaterial.new()
	shared.shader = preload("res://addons/anka_world/landscape/ground.gdshader")
	road.look = {"sea":{"wind":7.0,"way":[-1,0],"swell":1.1,"length":98.}}
	road.look.terrain = shared
	road.look.bridges = {"concrete":shared}
	road.look.bind = func(mat: ShaderMaterial) -> void:
		if mat == shared: common_bindings.append(mat)
		if mat.shader.resource_path.ends_with("/sea.gdshader"): sea_bindings.append(mat)
	if remote: road.options.roadside = Roadside
	root.add_child(road)
	var where := folder.path_join("index.json")
	expect(road.open(where, "res://missing" if remote else folder), "could not open local index")
	if failed: return
	expect(road.list.size() == 4 and road.row("c").id == "c" and road.row("none").is_empty(), "index rows")
	expect(road.locate(road.row("b").from_m) == "b" and road.locate(-1.0) == "", "section ownership")
	if remote:
		road.bring("d")
		road.cancel_bring("d")
		expect(queue.tasks.is_empty(), "did not cancel")
		road.bring("a")
		queue.answer(folder, true)
		for i in 3: await process_frame
		expect(road.failed_stretch("a") and not road.ready_stretch("a"), "bad remote bytes accepted")
	road.bring("a")
	expect(await wait_for("a", road, queue, folder), "failed to start")
	if failed: return
	expect(road.start("a", Vector3.ZERO, 30.0), "first section")
	var further := road.files_ahead("a", 1, 3)
	var inside: String = road.folder
	expect(further.slice(0, 2) == PackedStringArray([inside.path_join(road.row("b").file), inside.path_join(road.row("b").land)]), "not the next section's files first: %s" % [further])
	expect(further.has(inside.path_join(road.row("c").land)) and not further.has(inside.path_join(road.row("a").file)) and not further.has(inside.path_join(road.row("d").file)), "other files than those of b and c")
	expect(road.files_ahead("d", 1, 5) == road.files_ahead("d", 1, 1) and road.files_ahead("none").is_empty(), "files beyond the end")
	expect(road.files_ahead("d", -1, 2)[-1].get_file() in [road.row("c").land, road.row("c").get("photo", "")], "the way back")
	surf(road, remote)
	var shifts := []
	road.moved.connect(func(by: Vector3): shifts.append(by))
	for pair in [["a", "b", 1], ["b", "c", 1], ["c", "d", 1], ["d", "c", -1]]:
		var here: String = pair[0]
		var next: String = pair[1]
		var step: int = pair[2]
		var seam: float = road.row(next).from_m if step > 0 else road.row(next).to_m
		var pose := road.pose_at(seam - 6.0 * step, step)
		expect(road.here.id == here and pose.is_finite(), "position before join")
		expect(absf(road.station(pose.origin) - (seam - 6.0 * step)) < .15, "projected station")
		road.occupy([pose.origin])
		road.follow(.016, pose.origin)
		expect(await wait_for(next, road, queue, folder), "missing survey ahead")
		if failed: return
		expect(road.stretches.size() <= 2 and road.whose(pose.origin) == road.here, "wrong resident or owner")
		var net = road.here.net
		for lane in net.lanes.size():
			for next_lane in net.lanes[lane].next:
				expect(net.is_turn(lane) != net.is_turn(next_lane), "expected a straight connection")
				expect(net.at[lane][-1].distance_to(net.at[next_lane][0]) < .002, "network gap")
		var closest: Dictionary = net.nearest(pose.origin, -pose.basis.z)
		var target: Dictionary = net.nearest(road.onward(step))
		expect(not closest.is_empty() and not target.is_empty(), "missing road lanes")
		expect(not net.route(closest.lane, target.lane, 1.9).is_empty(), "disconnected lanes")
		if here == "a":
			var rail: Array = road.here.rail_sheet.rails[0].points
			var k := (rail.size() / 6) * 3
			var post := Vector3(rail[k], rail[k+1], rail[k+2])
			expect(road.here.town.footing.hit(post,post,.25) >= 0, "guardrail without collision")
			var beyond = road.stretches[next]
			var rest: Array = beyond.rail_sheet.rails[0].points
			k = rest.size() - 9 if remote else 6
			post = Vector3(rest[k],rest[k+1],rest[k+2]) + beyond.position
			expect(road.here.town.footing.hit(post,post,.25) >= 0, "joint hides the next guardrail")
			var end := 0 if remote else rail.size()-3
			var begin := rest.size()-3 if remote else 0
			var edge := Vector3(rail[end],rail[end+1],rail[end+2])
			var other: Vector3 = Vector3(rest[begin],rest[begin+1],rest[begin+2]) + beyond.position
			expect(edge.distance_to(other) < .003, "guardrail endpoints do not meet")
			expect(road.here.town.footing.hit(edge,edge,.05) >= 0, "open guardrail at joint")
			var inward := 3 if remote else -3
			var previous := Vector3(rail[end+inward],rail[end+inward+1],rail[end+inward+2])
			var following := Vector3(rest[begin-inward],rest[begin-inward+1],rest[begin-inward+2])
			for p: Vector3 in [previous,following + beyond.position]:
				var middle := p.lerp(edge,.5)
				expect(road.here.town.footing.hit(middle,middle,.05) >= 0, "guardrail tapered mid-run")
		var near := road.pose_at(seam - .35 * step, step)
		expect(road.clear(near, Vector2(.92, 2.1)), "car blocked by joint")
		var after := road.pose_at(seam + 3.0 * step, step)
		var floor_y := road.here.town.footing.floor_height_at(after.origin)
		var plants := growth(road)
		expect(common_bindings.size() == 1,"registered a shared finish multiple times")
		expect(absf(floor_y - after.origin.y) < .02, "step at walking boundary")
		expect(road.whose(after.origin).id == next, "failed to find next section")
		if here == "a" or step < 0:
			rolling(road, step, pose)
			drive(road, step, shifts, pose)
		else:
			road.occupy([after.origin])
			expect(road.cross(after.origin), "could not change local frame")
		if failed: return
		var carried := after.origin + Vector3(shifts[-1])
		expect(plants == growth(road), "plants moved or changed during a shift")
		expect(carried.distance_to(road.pose_at(seam + 3.0 * step, step).origin) < .005, "jump at joint")
		expect(road.here.id == next and road.clear(Transform3D(after.basis, carried), Vector2(.92,2.1)), "bad arrival")
		if remote:
			expect(road.ocean != null and road.ocean.visible, "sea lost in change of frame")
			var sea := road.ocean.water
			expect(sea.get_shader_parameter("anka_air_share") == 1., "missing horizon haze")
			expect(is_equal_approx(sea.get_shader_parameter("swell"),1.1) and is_equal_approx(road.ocean.level,.9), "changed waves")
			expect(sea.get_shader_parameter("anka_origin") == Vector2(road.origin), "wave phase left behind")
			var frame: Rect2 = road.here.scene.frame()
			var bed_frame := Vector4(frame.position.x,frame.position.y,1./frame.size.x,1./frame.size.y)
			expect(bed_frame.is_equal_approx(sea.get_shader_parameter("bed_frame")), "bed left behind")
			expect(sea_bindings == [sea], "light bound more than once")
		else: expect(road.ocean == null and sea_bindings.is_empty(), "ocean over inland surface")
	road.trim_to_current()
	expect(road.stretches.size() == 1 and shifts.size() == 4, "leaked resident")
	# A distant restart can evict a part while its traffic still needs the old
	# lanes. With 75 m of continuation on each side the hairpin sections overlap,
	# while the estuary sections touch at just one point.
	var traffic := Traffic.new()
	traffic.setup(road.here.net)
	var prior: WeakRef = weakref(traffic.net)
	var count := traffic.net.lanes.size()
	var car := traffic.add({},0,21.)
	var before := traffic.pose(car)
	var origin := road.origin
	road.bring("a")
	expect(await wait_for("a", road, queue, folder), "missing restart section")
	expect(road.start("a",Vector3.ZERO,0.) and not road.ready_stretch("c"), "restart kept distant stretch")
	# The continuation is a lane in a's network. Its physical surface is in b.
	road.bring("b")
	expect(await wait_for("b", road, queue, folder), "missing restart surface")
	expect(traffic.net.lanes.size() == count and traffic.net.along.size() == count, "eviction emptied active traffic lanes")
	if not failed:
		var by := Vector3(origin.x - road.origin.x, 0, origin.y - road.origin.y)
		traffic.ground = road.here.town.footing
		traffic.carry_over(road.here.net,by)
		if remote:
			expect(car.away, "unseen car followed a non-overlapping lane across the estuary")
		else:
			expect(not car.away and car.loose.is_empty(), "car lost its lane at restart")
			expect(traffic.pose(car).origin.distance_to(before.origin + by) < .01, "car moved at restart")
		expect(prior.get_ref() == null, "old network survived the last vehicle")
	road.queue_free()
	if queue != null: queue.free()
	await process_frame


func _initialize() -> void:
	run.call_deferred()


func different_levels() -> void:
	# The upper and lower road are in different local frames at the same plan position.
	var road := ProfileRoad.new()
	var low := Part.new()
	var high := Part.new()
	high.position = Vector3(256.,0.,-64.)
	var bridge := Vector3(0.,16.,0.)
	var street := Vector3(0.,7.,0.)
	for part: Part in [low,high]:
		var p := (street if part == low else bridge) - part.position
		var deck := part.scene._road
		deck.points = PackedVector3Array([p+Vector3(-4,0,-4),p+Vector3(4,0,-4),p+Vector3(0,0,4)])
		expect(deck.add(0,1,2), "test crossing")
	road.stretches = {"low":low,"high":high}
	expect(road.whose(bridge) == high and road.whose(street) == low, "first crossing hides the other deck")
	var foot := Part.ProfileFooting.new()
	foot.take(low.scene)
	foot.other = high.scene
	foot.offset = high.position
	foot.near_y = street.y
	expect(foot.base(0.,0.) == street.y, "wheel left the lower road")
	expect(foot.floor_height_at(bridge) == bridge.y, "walker fell from the upper road")
	foot.near_y = bridge.y
	expect(foot.base(0.,0.) == bridge.y, "wheel fell from the upper road")
	foot.release_memory()
	road.stretches.clear()
	high.free()
	low.free()
	road.free()



class Scans extends RefCounted:
	var folder := "flat-photo-test"
	var rows := {"stone":{"metres":[3.,3.]}}

	func image(_kind: String, _part: String) -> Image:
		var im := Image.create(8,8,false,Image.FORMAT_RGB8)
		im.fill(Color(.55,.45,.26))
		im.generate_mipmaps()
		return im


# A photograph is optional. A streaming road must open without it and
# lose the request when the part retires. Local rendering uses the same rect.
func photographs(folder: String, remote: bool) -> void:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("index.json")))
	var im := Image.create(16,8,false,Image.FORMAT_RGBA8)
	im.fill(Color(.35,.65,.19,.75))
	var bytes := im.save_png_to_buffer()
	var path := folder.path_join("first.rgb")
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_buffer(bytes)
	file = null
	var row: Dictionary = index.segments[0]
	row.merge({"photo":"first.rgb","photo_frame":[-90.,-120.,280.,530.],
			"photo_bytes":bytes.size(),"photo_sha256":ProfileRoad._digest(bytes)})
	var entry := folder.path_join("with-photo.json")
	for fault in [{"photo":"../outside.rgb"},{"photo_frame":[0,0,1,0]},{"photo_bytes":-1}]:
		var bad := index.duplicate(true)
		bad.segments[0].merge(fault,true)
		file = FileAccess.open(entry,FileAccess.WRITE)
		file.store_string(JSON.stringify(bad,"",true,true))
		file = null
		var probe := ProfileRoad.new()
		expect(not probe.open(entry, folder), "accepted invalid photo metadata")
		probe.free()
	file = FileAccess.open(entry,FileAccess.WRITE)
	file.store_string(JSON.stringify(index,"",true,true))
	file = null
	for attempt in 3:
		var road := ProfileRoad.new()
		road.look = {"scans":Scans.new(),"ground":{"plants":"stone","soil":"stone","cliff":"stone","rock":"stone"}}
		if attempt == 2: road.options.photo_strength = 0.
		var queue := Queue.new() if remote else null
		road.later = queue
		root.add_child(road)
		var route := "res://not-present" if remote else folder
		expect(road.open(entry,route), "index with a photo")
		if failed:
			road.free()
			if queue: queue.free()
			return
		if attempt == 1: road.list[0].photo_sha256 = "0".repeat(64)
		road.bring("a")
		expect(await wait_for("a",road,queue,folder), "photo held up the drive")
		expect(road.start("a",Vector3.ZERO,0.), "road starts without waiting on image")
		var mat: ShaderMaterial = road.here.get_node("a/Ground").material_override
		if queue:
			expect(queue.tasks.has(route.path_join("first.rgb")) == (attempt != 2), "optional request")
			if attempt != 1: queue.answer(folder)
		if attempt == 0:
			expect(mat.get_shader_parameter("photo") is ImageTexture,"colour mosaic was not attached to the ground")
			var rect = mat.get_shader_parameter("photo_frame")
			expect(rect is Vector4 and rect.is_equal_approx(Vector4(-90.,-120.,1./280.,1./530.)), "photo moved out of the local frame")
			road.here.lie(road.here.at + Vector2i(500,-320))
			expect(mat.get_shader_parameter("photo_frame") == rect,"photo swam across the ground on a shift")
		else:
			expect(mat.get_shader_parameter("photo") == null,"disabled or damaged photo attached")
		road.free()
		if queue:
			expect(queue.tasks.is_empty(), "photo requested after disposal")
			queue.free()
		if failed: return


func optional_terrain() -> void:
	var queue := Later.new()
	var path := "res://absent-optional-land.rgb"
	var receive := func(_data: PackedByteArray) -> bool: return true
	queue.ask("res://required.land", receive, 1800.)
	expect(not queue.ask_optional("res://required.land",receive), "optional replaced required")
	expect(queue.ask_optional(path,receive), "optional missing")
	var row: Dictionary = queue._wait[path]
	expect(row.away > queue._wait["res://required.land"].away, "photo competes with the next survey")
	queue._wait.erase(path)
	queue._again(path,row,"missing")
	expect(not queue._wait.has(path) and not queue._refused and queue.failed == 0, "photo lost the connection")
	expect(queue._wait.has("res://required.land"), "lost a required request with the photograph")
	queue.free()


func run() -> void:
	optional_terrain()
	var base := OS.get_cmdline_user_args()[0]
	different_levels()
	if not failed: await photographs(base.path_join("hairpin"), false)
	if not failed: await photographs(base.path_join("estuary"), true)
	if not failed: await check(base.path_join("hairpin"), false)
	if not failed: await check(base.path_join("estuary"), true)
	var seat := Part._lane(5.4,3)
	expect(seat - 1.01 > .19 and seat + 1.01 < 2.7-.075, "three lane guide crosses a dash")
	expect(is_equal_approx(Part._lane(3.6,2),1.8), "two lane guide moved")
	if not failed: print("ANKA PROFILE DRIVE OK ", checks)
	quit(1 if failed else 0)
