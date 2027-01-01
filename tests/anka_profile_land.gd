extends SceneTree
## At walking and wheel height across a winding mountain climb and a bridge over open water.
const Profile := preload("../addons/anka_world/landscape/profile.gd")
const Land := preload("../addons/anka_world/landscape/profile_land.gd")
const Underfoot := preload("../addons/anka_world/underfoot.gd")
var failed := false
var checks := 0


func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok and not failed:
		failed = true
		push_error(message)


func front(profile: Profile, bytes: PackedByteArray, plain: Land, host: Node3D, wet: bool) -> void:
	var land := Land.new()
	var style := {"wall":"#9ca46f" if wet else "#cba27c", "roof":"#975c4b", "trim":"#e6e6e4",
			"pattern":"shop" if wet else "flats", "bay":3.2, "eave":.28, "rise":1.2 if wet else 0.,
			"canopy":.78, "balcony":.85, "sash":wet}
	var fronts := {"styles":[{"wall":"#332233"},style],"known":{profile.id + "_0":1}}
	var gain := {"T":[.62,.74,.48], "O":[1.], "Q":[NAN,-.5,.0]}
	var level := .95 if wet else 1.3
	expect(land.build(profile, {"land":bytes,"fronts":fronts,"plants":{"T":8.},"reflectance":gain,"window_light":level}), "styled section")
	var drawn := land.draw(host)
	var trees := plain._terrain.cover.find("T".unicode_at(0))
	var tone_at_tree: Color = land._terrain.ground.colors[trees]
	var raw_at_tree: Color = plain._terrain.ground.colors[trees]
	expect(trees >= 0 and tone_at_tree.is_equal_approx(raw_at_tree*Color(.62,.74,.48)),
			"lost the per-cover linear terrain correction")
	expect(plain.foliage == land.foliage, "colour calibration moved the trees")
	for i in plain._terrain.cover.size():
		if plain._terrain.cover[i] == plain._terrain.cover[trees]: continue
		expect(plain._terrain.ground.colors[i] == land._terrain.ground.colors[i],
				"the tree gain spilled onto unrelated ground")
		break
	expect(land.blocks == plain.blocks, "new facade moved the contact box")
	var wall: MeshInstance3D = drawn.get_node("Walls")
	var power = wall.material_override.get_shader_parameter("window_light")
	expect(power != null and is_equal_approx(power, level), "window light of this section")
	var roof: MeshInstance3D = drawn.get_node("Roofs")
	var recipe: ImageTexture = wall.material_override.get_shader_parameter("recipes")
	expect((recipe.get_image().get_pixel(3,1).a > .5)==wet, "mullion layout lost")
	var again := land.draw(host)
	for piece in ["Walls","Roofs","Structures"]:
		expect(drawn.get_node(piece).mesh == again.get_node(piece).mesh,
				"repeated draw retained another copy of the decorative mesh")
	var body: Array = wall.mesh.surface_get_arrays(0)
	var paint: Color = body[Mesh.ARRAY_COLOR][0]
	var tone := Color(style.wall).srgb_to_linear()
	expect(Vector3(paint.r,paint.g,paint.b).distance_to(Vector3(tone.r,tone.g,tone.b)) < .009,
		"the measured wall palette was ignored")
	var door := 0
	for k in range(0,16,4):
		var layout: Vector2 = body[Mesh.ARRAY_TEX_UV2][k]
		if layout.x <= 0: continue
		door += 1
		var corner: Vector3 = body[Mesh.ARRAY_VERTEX][k + 2]
		var other: Vector3 = body[Mesh.ARRAY_VERTEX][k + 3]
		var centre := corner.lerp(other,.5)
		expect(absf(land.terrain_height(centre.x,centre.z) - (centre.y - layout.y)) < .08, "door above the slope")
		var normal: Vector3 = body[Mesh.ARRAY_NORMAL][k]
		expect(normal.dot((profile.points[15] - centre).normalized()) > .75, "entrance away from the road")
	expect(door == 1, "one street front per house")
	var box: Dictionary = land.blocks.values()[0]
	var trim := roof.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = trim[Mesh.ARRAY_VERTEX]
	expect(points.size() > 20, "missing projecting trim")
	var projection := 0.
	var peak := -INF
	for p in points:
		var local: Vector3 = Basis(Vector3.UP,-box.rotation) * (p - box.at)
		var outside := maxf(absf(local.x)-.5*box.size.x,absf(local.z)-.5*box.size.z)
		projection = maxf(outside,projection)
		peak = maxf(peak,p.y)
		if outside > .4:
			expect(p.y >= land.terrain_height(p.x,p.z) + 2.18, "projection too low to pass")
	expect(projection > .7 and projection < 1.0, "missing canopy or balcony")
	expect(absf(peak - box.high) < .001, "changed measured roof height")
	expect(absf(body[Mesh.ARRAY_VERTEX][2].y + style.rise - peak) < .02, "roof profile ignored")
	var indices: PackedInt32Array = trim[Mesh.ARRAY_INDEX]
	for k in range(0,indices.size(),3):
		var a := points[indices[k]]
		var normal := (points[indices[k+2]] - a).cross(points[indices[k+1]] - a)
		expect(normal.length_squared() > 1.e-9 and normal.dot(trim[Mesh.ARRAY_NORMAL][indices[k]]) > 0.,
			"folded roof or trim")
	variety(profile,bytes,host,box)
	var measured := Land.new()
	var id := profile.id + "_0"
	var top: float = box.high - .6
	fronts.tops = {id:top}
	expect(measured.build(profile, {"land":bytes,"fronts":fronts}), "datum section")
	var bound: Dictionary = measured.blocks[id]
	expect(absf(bound.high-top)<.003, "ignored measured roof datum")
	expect(absf(box.low-bound.low)<.003 and box.rotation==bound.rotation, "moved a measured foundation")
	var made := measured.draw(host)
	var cap: MeshInstance3D = made.get_node("Roofs")
	expect(absf(cap.mesh.get_aabb().end.y - bound.high) < .003, "roof and contact height disagree")


# A town from a few styles: heights where the survey has only its stand-in, several tenants in a long block, a hipped roof, and trees beside the walls.
func variety(profile: Profile, bytes: PackedByteArray, host: Node3D, box: Dictionary) -> void:
	var id := profile.id + "_0"
	var stand_in := profile.buildings[5]
	var block := {"pattern":"shop","walls":["#aa3322","#22aa33","#2233aa","#aaaa22"],"spread":.1,"accents":["#123456","#654321"],"board":true,"canopy":.8,
			"unit":4.,"bay":1.6,"form":"hip","tiles":true,"rise":1.1,"eave":.3,"roofs":["#a5583a"],"tall":[stand_in+2.,stand_in+3.]}
	var yards := {"trees":["spire"],"shrubs":["bush"],"height":[4,6],"breadth":[2,3],"low":[1,2],"low_breadth":[1,2],"every":3.,"share":1.,"near":-4.,"far":45.,"reach":1e6}
	var growth := {"kinds":["spire","bush"],"cover":{"T":{"kind":"spire"}},"yards":yards}
	var fronts := {"styles":[{"wall":"#332233"},block],"unknown":stand_in,"rules":[{"pick":[0]}],"sets":{"row":[{"pick":[1]}]},"sections":{profile.id:"row"}}
	var land := Land.new()
	expect(land.build(profile,{"land":bytes,"fronts":fronts,"growth":growth}),"a town of several styles")
	var tall: Dictionary = land.blocks[id]
	expect(tall.high > box.high+1.95 and tall.high < box.high+3.05,"a building %.1f m above its stand-in for a style of 2 to 3" % (tall.high-box.high))
	expect(tall.size.x == box.size.x and tall.size.z == box.size.z,"another footprint")
	var drawn := land.draw(host)
	var body: Array = (drawn.get_node("Walls") as MeshInstance3D).mesh.surface_get_arrays(0)
	var tenants := {}
	var doors := 0
	for k in range(0,body[Mesh.ARRAY_VERTEX].size(),4):
		if body[Mesh.ARRAY_TEX_UV2][k].x <= 0.: continue
		doors += 1
		tenants[body[Mesh.ARRAY_COLOR][k]] = true
	expect(doors >= 2 and tenants.size() >= 2,"%d tenants in %d colours" % [doors,tenants.size()])
	var cap: Array = (drawn.get_node("Roofs") as MeshInstance3D).mesh.surface_get_arrays(0)
	var ridge := PackedVector3Array()
	var tiled := 0
	for k in cap[Mesh.ARRAY_VERTEX].size():
		if cap[Mesh.ARRAY_TEX_UV2][k].y < -1.5: tiled += 1
		if absf(cap[Mesh.ARRAY_VERTEX][k].y-tall.high) < .01: ridge.append(cap[Mesh.ARRAY_VERTEX][k])
	expect(tiled > 8,"no tiles on the roof")
	for p in ridge:
		var local: Vector3 = Basis(Vector3.UP,-tall.rotation)*(p-tall.at)
		expect(absf(local.x) < .5*tall.size.x-.5 and absf(local.z) < .5*tall.size.z-.5 and minf(absf(local.x),absf(local.z)) < .02,"the ridge of a hipped roof runs out to its eave")
	var rows := PackedFloat32Array()
	land.growth._append(land.growth._bounds,Vector2.ZERO,{},rows)
	expect(rows.size() >= 8*4,"%d plants beside the house" % (rows.size()/8))
	var kinds := {}
	for k in range(0,rows.size(),8):
		var p := Vector3(rows[k+1],rows[k+2],rows[k+3])
		kinds[int(rows[k])] = true
		for by: Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3.BACK]:
			expect(not is_finite(land.road_height(p.x+by.x*1.9,p.z+by.z*1.9)),"a plant at the edge of the road")
		expect(not is_finite(land.road_height(p.x,p.z)) and land.body_clear(Transform3D(Basis.IDENTITY,p),Vector2.ONE*.5),"a tree on the road or in the house")
		expect(absf(p.y-land.terrain_height(p.x,p.z)) < .01,"a tree in the air")
	expect(kinds.size() == 2,"only one kind beside the house")
	var again := Land.new()
	expect(again.build(profile,{"land":bytes,"fronts":fronts,"growth":growth}) and again.blocks == land.blocks,"a town looks different the second time")
	var other := PackedFloat32Array()
	again.growth._append(again.growth._bounds,Vector2.ZERO,{},other)
	expect(other == rows,"plants moved between two visits")
	# A tree that was surveyed there keeps its crown to itself.
	var known := growth.duplicate()
	known.fixed = {profile.id:[["spire",rows[1]+1.,rows[3],0.,9.,10.]]}
	var third := Land.new()
	expect(third.build(profile,{"land":bytes,"fronts":fronts,"growth":known}),"a surveyed tree beside a house")
	var beside := PackedFloat32Array()
	third.growth._append(third.growth._bounds,Vector2.ZERO,{},beside)
	var crowded := 0
	for k in range(0,beside.size(),8): crowded += int(Vector2(beside[k+1]-rows[1],beside[k+3]-rows[3]).length() < 4.)
	expect(crowded == 1,"%d trees in the crown of a surveyed one" % crowded)
	# A plain gable keeps the pitch that it always had.
	var low := Land.new()
	expect(low.build(profile,{"land":bytes,"fronts":{"styles":[{"wall":"#332233","rise":9.}]}}),"a plain style")
	expect(absf(low._detail._rise({"rise":9.},0,4.)-minf(1.12,.38*profile.buildings[3])) < .001,"another pitch for a style that asks for nothing new")


func apron(profile: Profile, bytes: PackedByteArray, host: Node3D) -> void:
	var land := Land.new()
	var road := profile.points[28]
	var right := profile.forward(28).cross(Vector3.UP)
	var near := road + right * 20.
	var pin := road + right * 28.
	var a := near.x
	var b := near.z
	var patch := {"paving":[[a-4,b-4,a-4,b+4,a+4,b+4,a+4,b-4]],
			"walks":[[a-7,b-3,a-5,b-3,a-5,b+3,a-7,b+3]],
			"paint":[[a-.06,b-2,a+.06,b-2,a+.06,b+2,a-.06,b+2]]}
	var trees := {"kinds":["spire"],"cover":{"T":{"kind":"spire"}},
			"fixed":{profile.id:[["spire",pin.x,pin.z,.15,6.,3.],["spire",a,b,.1,7.,3.],
					["spire",a-6,b,.3,8.,4.],
					["spire",road.x,road.z,.2,8.,4.]]}}
	expect(land.build(profile,{"land":bytes,"plants":{"T":3.},"growth":trees,
			"aprons":{profile.id:patch}}),"approach surface")
	var drawing := land.draw(host)
	var lot := drawing.get_node_or_null("Aprons") as MeshInstance3D
	var stripe := drawing.get_node_or_null("Markings") as MeshInstance3D
	var path := drawing.get_node_or_null("Footways") as MeshInstance3D
	expect(lot != null and stripe != null,"surveyed lot or paint missing")
	expect(path != null and land.kind_at(a-6,b)=="pavement","missing measured footway")
	if not lot or not stripe or not path: return
	expect(land.kind_at(a,b) == "lot" and land.kind_at(a-5,b) != "lot","paved boundary")
	var height := land.terrain_height(a,b)
	expect(absf(land.base(a,b)-height) < .001 and absf(land.floor_at(a,b)-height) < .001,
			"paint changed footing")
	for node: MeshInstance3D in [lot,stripe,path]:
		var arrays := node.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var area := 0.
		for i in range(0,indices.size(),3):
			var v := vertices[indices[i]]
			var w := vertices[indices[i+1]]
			var u := vertices[indices[i+2]]
			var normal := (u-v).cross(w-v)
			expect(normal.y > 0., "folded parking triangle")
			area += normal.y*.5
			var middle := (v+w+u)/3.
			var gap := middle.y-land.terrain_height(middle.x,middle.z)
			expect(gap > .001 and gap < .042, "paving left the terrain")
		var expected := 64. if node == lot else 12. if node == path else .48
		expect(absf(area - expected) < .02, "paving overlap or holes")
	var view := land.growth
	var roots := PackedFloat32Array()
	view._append(Rect2(a-11,b-11,22,22),Vector2.ZERO,{},roots)
	var found := 0
	for i in range(0,roots.size(),8):
		var p := Vector3(roots[i+1],roots[i+2],roots[i+3])
		expect(land.kind_at(p.x,p.z) not in ["lot","pavement"], "planted through paving")
		if roots[i+5] < 2.: continue
		found += 1
		expect(absf(land.terrain_height(p.x,p.z)-p.y)<.002 and absf(p.x-pin.x)<.001
				and absf(p.z-pin.z)<.001 and roots[i+5]==6., "moved a measured tree")
	expect(found == 1, "missing or repeated measured tree")


func check(folder: String, wet: bool) -> void:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("index.json")))
	var previous := Land.new()
	var last := Profile.new()
	var count := 0
	var lots := 0
	var trees := 0
	var host := Node3D.new()
	for entry: Dictionary in index.segments:
		var profile := Profile.new()
		if not profile.open(folder.path_join(entry.file)):
			expect(false, "missing source")
			return
		var bytes := FileAccess.get_file_as_bytes(folder.path_join(entry.land))
		var land := Land.new()
		expect(not land.begin(profile, {"land": bytes.slice(0, -1)}), "short packet")
		if count: expect(not land.begin(last, {"land": bytes}), "wrong road")
		var options := {"land": bytes, "side":"left" if wet else "right", "plants": {"T": 8.0}, "paint": {"line_centre": {"width": .14, "apart": .1}}}
		if wet: options.window_light = .55
		if count == 0:
			expect(land.begin(profile, options), "incremental build")
			var steps := 0
			while not land.advance(20):
				steps += 1
				if steps > 100000:
					expect(false, "terrain build stalled")
					return
			expect(steps > 0, "budget ignored")
		else:
			expect(land.build(profile, options), "direct build")
		expect(Underfoot.missing(land, Underfoot.COUNTRY).is_empty(), "unknown terrain contract")
		expect(Underfoot.missing(land, Underfoot.FEET).is_empty(), "unknown walking contract")
		expect(Underfoot.missing(land, Underfoot.WHEELS).is_empty(), "unknown driving contract")
		var shown := land.draw(host)
		expect(shown != null and shown.get_parent() == host and shown.get_child_count() >= 2, "missing scenery")
		expect(land.has_sea() == wet, "wrong water")
		# The years on a road go on from section to section: metres in the picture and what is added make the metres of the whole road.
		var aged = land._road_finish({"road_age": {}}).get_shader_parameter("anka_age_shift")
		expect(aged == null, "years on a road without any")
		aged = land._road_finish({"road_age": {"age": 1.0}}).get_shader_parameter("anka_age_shift")
		var run: PackedVector2Array = (shown.get_node("Road") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		expect(aged != null and absf(run[0].x+aged-fposmod(profile.s[0],30272.)) < .05, "the years on the road begin anew in section %d" % count)
		if not count:
			expect(not land.walls.is_empty(), "missing bridge or tunnel walls")
			for wall: Array in land.walls:
				expect(wall.size() == 6 and wall[4] > wall[5], "wall without vertical bounds")
			var road: MeshInstance3D = shown.get_node("Road")
			var paint: PackedVector2Array = road.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
			for row in [20,26,30]:
				var left := paint[row*3].y
				var right := paint[row*3+2].y
				expect(left+right == profile.lanes[row], "paint changed the total lane count")
				expect(paint[row*3+1].y == .5 * profile.lanes[row], "inconsistent lane transition")
				if row == 26:
					expect(left-right == (1 if wet else -1), "unassigned lane on wrong side")
				else: expect(left == right, "unbalanced lane paint")
			var facade: MeshInstance3D = shown.get_node("Walls")
			var room = facade.material_override.get_shader_parameter("window_light")
			expect(room != null and is_equal_approx(room, .55 if wet else 0.), "plain windows are unlit by default")
			expect(facade.material_override is ShaderMaterial and facade.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2].size() == 16, "missing facade layout")
			front(profile,bytes,land,host,wet)
			apron(profile,bytes,host)
		expect(not land.inside(1e6, 1e6) and is_nan(land.floor_at(1e6, 1e6)), "outside ground")
		expect(is_finite(land.height_at(1e6, 1e6)), "no fallback for plants")
		for i in profile.s.size() - 1:
			for t in [0.0, .37, .82]:
				var station := lerpf(profile.s[i], profile.s[i + 1], t)
				for off in [-2.4, 0.0, 2.4]:
					var here := land.deck(station, off)
					if off == 0:
						expect(here.distance_to(profile.points[i].lerp(profile.points[i + 1], t)) < .003, "centreline changed")
					expect(land.inside(here.x, here.z), "hole in pavement")
					expect(absf(land.base(here.x, here.z) - here.y) < .003, "wheel above road")
					expect(absf(land.floor_height_at(here) - here.y) < .003, "shoe above road")
					expect(land.kind_at(here.x, here.z) == "road", "wrong surface")
		if count == 0:
			var where := land.deck(profile.s[15], 20.0)
			expect(not land.body_clear(Transform3D(Basis.IDENTITY, where), Vector2(1, 1)), "house without walls")
			var a := land.deck(profile.s[29])
			var b := land.deck(profile.s[30])
			expect(land.opens(a, b, .25, .35), "blocked path on road")
			expect(land.body_clear(Transform3D(Basis.IDENTITY, a), Vector2(.9, 2.1)), "clear road blocked")
			if wet:
				var bridge := land.deck(profile.s[52])
				var beneath := land.height_at(bridge.x, bridge.z)
				expect(bridge.y - beneath > 8, "bridge filled to deck")
				expect(is_nan(land.floor_height_at(Vector3(bridge.x, beneath, bridge.z))), "walking on the sea")
		else:
			var shift := Vector3(last.base_x - profile.base_x, 0.0, last.base_z - profile.base_z)
			for d in [-2.5, 0., 2.5]:
				var along := profile.s[0]
				expect((previous.deck(along, d) + shift).distance_to(land.deck(along, d)) < .001, "open deck seam")
		lots += land.blocks.size()
		trees += land.foliage.get("T", PackedVector3Array()).size()
		count += 1
		previous = land
		last = profile
	expect(count == 2 and lots == 1, "missing house or section")
	expect(trees > 0, "vegetation not placed")
	host.free()


func crossing() -> void:
	var surface := preload("../addons/anka_world/landscape/profile_surface.gd").new()
	for y in [13.0, 5.0]:
		var i := surface.points.size()
		surface.points.append_array(PackedVector3Array([Vector3(-8,y,-8),Vector3(8,y,-8),Vector3(0,y,8)]))
		expect(surface.add(i, i + 1, i + 2), "bad crossing")
	expect(surface.sample(0,0,13.2).x == 13 and surface.sample(0,0,5.6).x == 5, "wrong road at underpass")


func detail(folder: String, wet: bool) -> void:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("index.json")))
	var entry: Dictionary = index.segments[2 if wet else 0]
	var profile := Profile.new()
	expect(profile.open(folder.path_join(entry.file)), "missing survey")
	var land := Land.new()
	expect(land.build(profile, {"land": folder.path_join(entry.land)}), "infill terrain")
	var p := profile.points[6]
	var q := Vector2(p.x, p.z) + (Vector2(1.25, 2.5) if wet else Vector2(-27.75, .25))
	var height := land.terrain_height(q.x, q.y)
	expect(is_finite(height) and absf(height - (-7.25 if wet else 1267.5)) < .05, "lost extra sounding")
	if wet:
		expect(land.road_height(q.x, q.y) > 8., "lost bridge above infill")


func _initialize() -> void:
	crossing()
	var folder := OS.get_cmdline_user_args()[0]
	check(folder.path_join("hairpin"), false)
	check(folder.path_join("estuary"), true)
	detail(folder.path_join("outcrop"), false)
	detail(folder.path_join("soundings"), true)
	expect(checks > 9000, "both roads were not checked")
	if not failed: print("ANKA PROFILE LAND OK ", checks)
	quit(1 if failed else 0)
