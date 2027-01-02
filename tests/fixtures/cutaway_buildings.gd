extends RefCounted
## Two unlike invented buildings for cutaway tests and visual review:
##   1. `flat_4`: single-storey four-room flat (living, kitchen with soffit, study with mirror,
##      recessed bath) with curtains, glass, pendant lamp, and `interior/baked.gdshader`.
##   2. `house_2f`: two-storey authored house with a steep 42-degree gable roof, staircase,
##      windowless pantry, hanging lamps on both storeys, and an outdoor lawn.

const BakedShader := preload("res://addons/anka_world/interior/baked.gdshader")


static func _mat(hex: String, rough := 0.75, metal := 0.0, name := "", alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = name
	var c := Color(hex)
	c.a = alpha
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _box(parent: Node3D, node_name: String, center: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = center
	mi.mesh.surface_set_material(0, mat)
	parent.add_child(mi)
	return mi


static func _wall(parent: Node3D, walls: Array[AABB], node_name: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, mat: Material) -> MeshInstance3D:
	var sz := Vector3(absf(x1 - x0), absf(y1 - y0), absf(z1 - z0))
	var ct := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	walls.append(AABB(ct - sz * 0.5, sz))
	return _box(parent, node_name, ct, sz, mat)


static func _pendant(parent: Node3D, node_name: String, x: float, z: float, ceil_y: float, drop: float, cord_mat: Material, shade_mat: Material) -> MeshInstance3D:
	# Single MeshInstance3D with cord + shade so auto-hanging detects it as a ceiling-hung fixture.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bm1 := BoxMesh.new()
	bm1.size = Vector3(0.03, drop, 0.03)
	st.append_from(bm1, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, ceil_y - drop * 0.5, 0.0)))
	var bm2 := BoxMesh.new()
	bm2.size = Vector3(0.42, 0.18, 0.42)
	st.append_from(bm2, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, ceil_y - drop - 0.07, 0.0)))
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.mesh.surface_set_material(0, shade_mat)
	mi.position = Vector3(x, 0.0, z)
	parent.add_child(mi)
	var _unused := cord_mat
	return mi


static func _baked_wall_mat(tint_hex: String) -> ShaderMaterial:
	var img_l := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img_l.fill(Color(0.65, 0.45, 0.25, 1.0))
	var img_t := Image.create(4, 4, false, Image.FORMAT_RGB8)
	img_t.fill(Color(0.96, 0.94, 0.90))
	var sm := ShaderMaterial.new()
	sm.shader = BakedShader
	sm.resource_name = "wall.baked"
	sm.set_shader_parameter("tint", Color(tint_hex))
	sm.set_shader_parameter("light_page", ImageTexture.create_from_image(img_l))
	sm.set_shader_parameter("tint_page", ImageTexture.create_from_image(img_t))
	sm.set_shader_parameter("light_scale", Vector3(0.75, 0.55, 0.35))
	sm.set_shader_parameter("sky_light", Vector3(0.72, 0.74, 0.78))
	sm.set_shader_parameter("lamp_light", Vector3(0.55, 0.48, 0.38))
	return sm


static func _prism_gable(parent: Node3D, node_name: String, x0: float, x1: float, y_base: float, y_peak: float, z: float, thick: float, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xm := (x0 + x1) * 0.5
	var zf := z + thick * 0.5
	var zb := z - thick * 0.5
	var f0 := Vector3(x0, y_base, zf)
	var f1 := Vector3(x1, y_base, zf)
	var f2 := Vector3(xm, y_peak, zf)
	var b0 := Vector3(x0, y_base, zb)
	var b1 := Vector3(x1, y_base, zb)
	var b2 := Vector3(xm, y_peak, zb)
	# Front & back triangles
	for tri in [[f0, f1, f2], [b1, b0, b2],
			[f0, b0, b2], [f0, b2, f2],
			[f1, f2, b2], [f1, b2, b1],
			[f0, f1, b1], [f0, b1, b0]]:
		var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
		st.set_normal(n)
		for v in tri: st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.mesh.surface_set_material(0, mat)
	parent.add_child(mi)
	return mi


static func _make_env_and_sun(root_node: Node3D, night := false) -> Dictionary:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("182032") if night else Color("b9cfe6")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("465370") if night else Color("f2eee6")
	env.ambient_light_energy = 0.25 if night else 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_density = 0.002
	env.fog_light_color = Color("222c44") if night else Color("cad9ea")
	var we := WorldEnvironment.new()
	we.environment = env
	root_node.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 148.0, 0.0)
	sun.light_color = Color("8aa4d6") if night else Color("fff4e2")
	sun.light_energy = 0.25 if night else 1.45
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 18.0
	sun.directional_shadow_split_1 = 0.45
	root_node.add_child(sun)
	return {"env": env, "world_env": we, "sun": sun}


## Building A: Four-room flat (living, kitchen, study, recessed bath) with curtains, glass, mirror, pendant & soffit.
static func build_flat_4(parent: Node, night := false) -> Dictionary:
	var scene := Node3D.new()
	scene.name = "Flat4Scene"
	parent.add_child(scene)
	var lit := _make_env_and_sun(scene, night)
	var building := Node3D.new()
	building.name = "BuildingFlat4"
	scene.add_child(building)

	var ceil_h := 2.72
	var t := 0.16
	var wall_mat := _mat("e9e4da", 0.85, 0.0, "wall.paint")
	var baked_wall := _baked_wall_mat("ebe5db")
	var roof_mat := _mat("c8c3ba", 0.88, 0.0, "ceiling.slab")
	var wood_floor := _mat("a87d56", 0.48, 0.0, "floor.oak")
	var tile_warm := _mat("cfc4b2", 0.52, 0.0, "floor.kitchen")
	var carpet_mat := _mat("6e7b84", 0.90, 0.0, "floor.study")
	var tile_bath := _mat("b9c2c6", 0.42, 0.0, "floor.bath")
	var sofa_mat := _mat("4d6473", 0.86, 0.0, "textile.sofa")
	var timber_mat := _mat("754f34", 0.45, 0.0, "timber.frame")
	var olive_mat := _mat("5c6e58", 0.36, 0.0, "joinery.kitchen")
	var counter_mat := _mat("edeae4", 0.28, 0.0, "stone.counter")
	var rug_mat := _mat("c79b6b", 0.92, 0.0, "textile.rug")
	var glass_mat := _mat("a8d2e2", 0.08, 0.0, "glass", 0.22)
	var lamp_mat := _mat("f0d8a8", 0.40, 0.0, "accent.lamp")
	var curtain_mat := _mat("dcd7ce", 0.90, 0.0, "textile.curtain")
	var tub_mat := _mat("f6f5f2", 0.18, 0.0, "ceramic.white")

	# Floors (living, kitchen, study, recessed bath)
	_box(building, "FloorLiving", Vector3(2.6, -0.06, 2.1), Vector3(5.2, 0.12, 4.2), wood_floor)
	_box(building, "FloorKitchen", Vector3(6.9, -0.06, 2.1), Vector3(3.4, 0.12, 4.2), tile_warm)
	_box(building, "FloorStudy", Vector3(2.1, -0.06, 5.8), Vector3(4.2, 0.12, 3.2), carpet_mat)
	_box(building, "FloorBath", Vector3(6.4, -0.08, 5.8), Vector3(4.4, 0.12, 3.2), tile_bath)

	var walls: Array[AABB] = []
	# Perimeter walls (with window opening on north living wall z=0)
	_wall(building, walls, "WallNorthLeft", 0.0, 1.3, 0.0, ceil_h, -t * 0.5, t * 0.5, wall_mat)
	_wall(building, walls, "WallNorthSill", 1.3, 3.9, 0.0, 0.78, -t * 0.5, t * 0.5, wall_mat)
	_wall(building, walls, "WallNorthHead", 1.3, 3.9, 2.25, ceil_h, -t * 0.5, t * 0.5, wall_mat)
	_box(building, "WindowGlassNorth", Vector3(2.6, 1.52, 0.0), Vector3(2.6, 1.47, 0.04), glass_mat)
	_wall(building, walls, "WallNorthRight", 3.9, 8.6, 0.0, ceil_h, -t * 0.5, t * 0.5, wall_mat)
	_wall(building, walls, "WallSouth", 0.0, 8.6, 0.0, ceil_h, 7.4 - t * 0.5, 7.4 + t * 0.5, wall_mat)
	# Use ShaderMaterial (baked.gdshader) on West wall to verify ShaderMaterial slicing + restore
	var west_wall := _wall(building, walls, "WallWestBaked", -t * 0.5, t * 0.5, 0.0, ceil_h, 0.0, 7.4, wall_mat)
	west_wall.set_surface_override_material(0, baked_wall)
	_wall(building, walls, "WallEast", 8.6 - t * 0.5, 8.6 + t * 0.5, 0.0, ceil_h, 0.0, 7.4, wall_mat)

	# Interior partitions with doorways (door top = 2.15 m)
	# Living / Kitchen partition at x = 5.2 (door z = 1.6..2.6)
	_wall(building, walls, "PartLivingKitchenA", 5.2 - t * 0.5, 5.2 + t * 0.5, 0.0, ceil_h, 0.0, 1.6, wall_mat)
	_wall(building, walls, "PartLivingKitchenB", 5.2 - t * 0.5, 5.2 + t * 0.5, 0.0, ceil_h, 2.6, 4.2, wall_mat)
	_wall(building, walls, "LintelLivingKitchen", 5.2 - t * 0.5, 5.2 + t * 0.5, 2.15, ceil_h, 1.6, 2.6, wall_mat)
	# North / South partition at z = 4.2 (door to study x = 1.5..2.4, door to bath x = 6.0..6.9)
	_wall(building, walls, "PartMidA", 0.0, 1.5, 0.0, ceil_h, 4.2 - t * 0.5, 4.2 + t * 0.5, wall_mat)
	_wall(building, walls, "PartMidB", 2.4, 6.0, 0.0, ceil_h, 4.2 - t * 0.5, 4.2 + t * 0.5, wall_mat)
	_wall(building, walls, "PartMidC", 6.9, 8.6, 0.0, ceil_h, 4.2 - t * 0.5, 4.2 + t * 0.5, wall_mat)
	_wall(building, walls, "LintelStudy", 1.5, 2.4, 2.15, ceil_h, 4.2 - t * 0.5, 4.2 + t * 0.5, wall_mat)
	_wall(building, walls, "LintelBath", 6.0, 6.9, 2.15, ceil_h, 4.2 - t * 0.5, 4.2 + t * 0.5, wall_mat)
	# Study / Bath partition at x = 4.2
	_wall(building, walls, "PartStudyBath", 4.2 - t * 0.5, 4.2 + t * 0.5, 0.0, ceil_h, 4.2, 7.4, wall_mat)

	# Kitchen soffit at y = 2.40 and flat ceiling slab
	_box(building, "SoffitKitchen", Vector3(6.9, 2.56, 0.8), Vector3(3.2, 0.32, 1.4), roof_mat)
	_box(building, "CeilingSlab", Vector3(4.3, ceil_h + 0.08, 3.7), Vector3(8.8, 0.16, 7.6), roof_mat)

	# Furniture across all four rooms
	_box(building, "LivingRug", Vector3(2.4, 0.01, 2.1), Vector3(2.5, 0.02, 1.7), rug_mat)
	_box(building, "LivingSofa", Vector3(1.1, 0.38, 2.1), Vector3(0.9, 0.76, 2.2), sofa_mat)
	_box(building, "LivingTable", Vector3(2.45, 0.22, 2.1), Vector3(0.75, 0.44, 1.15), timber_mat)
	_box(building, "LivingBookcase", Vector3(4.8, 0.95, 0.65), Vector3(0.36, 1.90, 1.1), timber_mat)
	_box(building, "KitchenCounter", Vector3(7.9, 0.45, 1.9), Vector3(0.68, 0.90, 3.2), olive_mat)
	_box(building, "KitchenTop", Vector3(7.9, 0.92, 1.9), Vector3(0.72, 0.05, 3.24), counter_mat)
	_box(building, "KitchenIsland", Vector3(6.4, 0.45, 2.0), Vector3(0.85, 0.90, 1.65), olive_mat)
	_box(building, "StudyDesk", Vector3(0.95, 0.38, 6.2), Vector3(0.75, 0.76, 1.6), timber_mat)
	_box(building, "StudyChair", Vector3(1.75, 0.42, 6.2), Vector3(0.55, 0.84, 0.55), sofa_mat)
	_box(building, "BathTub", Vector3(7.7, 0.28, 6.3), Vector3(0.95, 0.60, 1.8), tub_mat)
	_box(building, "BathVanity", Vector3(5.0, 0.42, 6.8), Vector3(1.2, 0.84, 0.52), olive_mat)
	_box(building, "BathGlassScreen", Vector3(7.0, 1.0, 5.7), Vector3(0.04, 2.0, 1.2), glass_mat)

	# Ceiling-hung pendant lamp over kitchen island (must dissolve, never float)
	var pendant := _pendant(building, "PendantKitchen", 6.4, 2.0, ceil_h, 0.72, timber_mat, lamp_mat)

	# Curtain beside north window (scales Y to cut height)
	var curtain := _box(building, "CurtainNorth", Vector3(1.55, 1.25, 0.16), Vector3(0.45, 2.50, 0.10), curtain_mat)

	# Interior warm point lights
	for lp in [Vector3(2.6, 2.4, 2.1), Vector3(6.8, 2.3, 2.2), Vector3(2.1, 2.4, 5.8), Vector3(6.4, 2.4, 5.8)]:
		var ol := OmniLight3D.new()
		ol.position = lp
		ol.omni_range = 5.5
		ol.light_color = Color("ffebd2")
		ol.light_energy = 1.4 if night else 0.75
		scene.add_child(ol)

	# Exterior backdrop panel (hidden when table covers screen)
	var outside_yard := _box(scene, "OutsideYard", Vector3(4.3, -0.35, 3.7), Vector3(36.0, 0.1, 36.0), _mat("6e8560", 0.95, 0.0, "ground.yard"))

	var floors := [
		{"id": "living", "name": "Living Room", "min_x": 0.0, "max_x": 5.2, "min_z": 0.0, "max_z": 4.2, "y": 0.0},
		{"id": "kitchen", "name": "Kitchen", "min_x": 5.2, "max_x": 8.6, "min_z": 0.0, "max_z": 4.2, "y": 0.0},
		{"id": "study", "name": "Study", "min_x": 0.0, "max_x": 4.2, "min_z": 4.2, "max_z": 7.4, "y": 0.0},
		{"id": "bath", "name": "Bathroom", "min_x": 4.2, "max_x": 8.6, "min_z": 4.2, "max_z": 7.4, "y": -0.02},
	]
	var cam := Camera3D.new()
	cam.fov = 69.0
	cam.near = 0.035
	cam.far = 400.0
	scene.add_child(cam)
	cam.look_at_from_position(Vector3(3.6, 1.57, 3.2), Vector3(1.5, 1.25, 1.6))

	return {
		"scene": scene,
		"building": building,
		"camera": cam,
		"env": lit.env,
		"sun": lit.sun,
		"spec": {
			"camera": cam,
			"building": building,
			"environment": lit.env,
			"sun": lit.sun,
			"floors": floors,
			"walls": walls,
			"ceiling_height": ceil_h,
			"doors": [2.15, 2.15, 2.15],
			"lowest_soffit": 2.40,
			"curtains": [{"node": curtain, "height": 2.50}],
			"outside": [outside_yard],
		},
		"pendant": pendant,
		"curtain": curtain,
		"baked_wall": baked_wall,
		"outside_yard": outside_yard,
	}


## Building B: Two-floor authored house with steep 42-deg pitched roof, staircase, windowless pantry & hanging lamps.
static func build_house_2f(parent: Node, night := false) -> Dictionary:
	var scene := Node3D.new()
	scene.name = "House2FScene"
	parent.add_child(scene)
	var lit := _make_env_and_sun(scene, night)
	var building := Node3D.new()
	building.name = "BuildingHouse2F"
	scene.add_child(building)

	var t := 0.18
	var f0_y := 0.0
	var c0_y := 2.75
	var f1_y := 3.0
	var c1_y := 5.65
	var ridge_y := 8.45

	var stucco := _mat("dfd5c6", 0.86, 0.0, "wall.stucco")
	var brick := _mat("8c4d3e", 0.84, 0.0, "wall.brick")
	var roof_tile := _mat("94422f", 0.72, 0.0, "roof.terracotta")
	var slab_mat := _mat("b8b1a6", 0.88, 0.0, "slab.floor")
	var hall_tile := _mat("b87a58", 0.56, 0.0, "floor.terracotta")
	var walnut := _mat("6e4b34", 0.45, 0.0, "floor.walnut")
	var stone := _mat("99948b", 0.65, 0.0, "floor.stone")
	var pine := _mat("c29a6b", 0.50, 0.0, "floor.pine")
	var sofa_mat := _mat("7a3538", 0.85, 0.0, "textile.burgundy")
	var timber := _mat("5e3e28", 0.46, 0.0, "timber.oak")
	var bed_sheet := _mat("ece8df", 0.88, 0.0, "textile.sheet")
	var duvet := _mat("4a6375", 0.90, 0.0, "textile.duvet")
	var lamp_gold := _mat("e3be74", 0.30, 0.4, "accent.brass")

	# ---------- Storey 0 (ground) ----------
	_box(building, "F0FloorHall", Vector3(1.7, -0.08, 2.7), Vector3(3.4, 0.16, 5.4), hall_tile)
	_box(building, "F0FloorParlour", Vector3(5.9, -0.08, 2.7), Vector3(5.0, 0.16, 5.4), walnut)
	_box(building, "F0FloorPantry", Vector3(1.7, -0.08, 6.5), Vector3(3.4, 0.16, 2.2), stone)
	_box(building, "F0FloorDining", Vector3(5.9, -0.08, 6.5), Vector3(5.0, 0.16, 2.2), pine)

	var walls0: Array[AABB] = []
	_wall(building, walls0, "F0WallNorth", 0.0, 8.4, f0_y, c0_y, -t * 0.5, t * 0.5, brick)
	_wall(building, walls0, "F0WallSouth", 0.0, 8.4, f0_y, c0_y, 7.6 - t * 0.5, 7.6 + t * 0.5, brick)
	_wall(building, walls0, "F0WallWest", -t * 0.5, t * 0.5, f0_y, c0_y, 0.0, 7.6, brick)
	_wall(building, walls0, "F0WallEast", 8.4 - t * 0.5, 8.4 + t * 0.5, f0_y, c0_y, 0.0, 7.6, brick)
	# Partitions with doorways (door top = 2.15)
	_wall(building, walls0, "F0PartHallParlourA", 3.4 - t * 0.5, 3.4 + t * 0.5, f0_y, c0_y, 0.0, 1.8, stucco)
	_wall(building, walls0, "F0PartHallParlourB", 3.4 - t * 0.5, 3.4 + t * 0.5, f0_y, c0_y, 2.8, 7.6, stucco)
	_wall(building, walls0, "F0LintelHP", 3.4 - t * 0.5, 3.4 + t * 0.5, 2.15, c0_y, 1.8, 2.8, stucco)
	_wall(building, walls0, "F0PartNorthSouthA", 0.0, 1.2, f0_y, c0_y, 5.4 - t * 0.5, 5.4 + t * 0.5, stucco)
	_wall(building, walls0, "F0PartNorthSouthB", 2.1, 5.0, f0_y, c0_y, 5.4 - t * 0.5, 5.4 + t * 0.5, stucco)
	_wall(building, walls0, "F0PartNorthSouthC", 6.0, 8.4, f0_y, c0_y, 5.4 - t * 0.5, 5.4 + t * 0.5, stucco)
	_wall(building, walls0, "F0LintelPantry", 1.2, 2.1, 2.15, c0_y, 5.4 - t * 0.5, 5.4 + t * 0.5, stucco)
	_wall(building, walls0, "F0LintelDining", 5.0, 6.0, 2.15, c0_y, 5.4 - t * 0.5, 5.4 + t * 0.5, stucco)

	# Staircase in hall (12 risers from y=0.0 to y=3.0)
	for s in 12:
		var sy := (s + 0.5) * 0.25
		var sz := 0.7 + s * 0.26
		_box(building, "StairTread%d" % s, Vector3(0.75, sy, sz), Vector3(1.1, 0.24, 0.27), timber)

	# Storey 0 furniture
	_box(building, "F0Sofa", Vector3(7.4, 0.40, 2.7), Vector3(0.95, 0.80, 2.4), sofa_mat)
	_box(building, "F0CoffeeTable", Vector3(5.9, 0.22, 2.7), Vector3(0.80, 0.44, 1.3), timber)
	_box(building, "F0PantryShelf", Vector3(0.55, 0.90, 6.8), Vector3(0.50, 1.80, 1.2), timber)
	_box(building, "F0DiningTable", Vector3(6.0, 0.38, 6.5), Vector3(1.9, 0.76, 0.95), timber)
	var chandelier0 := _pendant(building, "ChandelierF0", 5.9, 2.7, c0_y, 0.75, timber, lamp_gold)

	# Mid-floor slab (with stairwell cutout around x=0..1.4, z=0.4..4.0), kept strictly below F1 floor finishes.
	_box(building, "SlabMidEast", Vector3(4.9, 2.84, 3.8), Vector3(7.0, 0.20, 7.6), slab_mat)
	_box(building, "SlabMidSouthWest", Vector3(0.7, 2.84, 5.8), Vector3(1.4, 0.20, 3.6), slab_mat)

	# ---------- Storey 1 (upper) ----------
	_box(building, "F1FloorLanding", Vector3(2.4, f1_y - 0.02, 2.7), Vector3(2.0, 0.08, 5.4), pine)
	_box(building, "F1FloorBedroom", Vector3(5.9, f1_y - 0.02, 2.7), Vector3(5.0, 0.08, 5.4), walnut)
	_box(building, "F1FloorLoft", Vector3(4.2, f1_y - 0.02, 6.5), Vector3(8.4, 0.08, 2.2), pine)

	var walls1: Array[AABB] = []
	_wall(building, walls1, "F1WallNorth", 0.0, 8.4, f1_y, c1_y, -t * 0.5, t * 0.5, stucco)
	_wall(building, walls1, "F1WallSouth", 0.0, 8.4, f1_y, c1_y, 7.6 - t * 0.5, 7.6 + t * 0.5, stucco)
	_wall(building, walls1, "F1WallWest", -t * 0.5, t * 0.5, f1_y, c1_y, 0.0, 7.6, stucco)
	_wall(building, walls1, "F1WallEast", 8.4 - t * 0.5, 8.4 + t * 0.5, f1_y, c1_y, 0.0, 7.6, stucco)
	_wall(building, walls1, "F1PartLandBedA", 3.4 - t * 0.5, 3.4 + t * 0.5, f1_y, c1_y, 0.0, 2.0, stucco)
	_wall(building, walls1, "F1PartLandBedB", 3.4 - t * 0.5, 3.4 + t * 0.5, f1_y, c1_y, 3.0, 5.4, stucco)
	_wall(building, walls1, "F1LintelBed", 3.4 - t * 0.5, 3.4 + t * 0.5, f1_y + 2.08, c1_y, 2.0, 3.0, stucco)
	_wall(building, walls1, "F1PartLoftA", 0.0, 1.8, f1_y, c1_y, 5.4 - t * 0.5, 5.4 + t * 0.5, stucco)
	_wall(building, walls1, "F1PartLoftB", 2.8, 8.4, f1_y, c1_y, 5.4 - t * 0.5, 5.4 + t * 0.5, stucco)
	_wall(building, walls1, "F1LintelLoft", 1.8, 2.8, f1_y + 2.08, c1_y, 5.4 - t * 0.5, 5.4 + t * 0.5, stucco)

	# Storey 1 furniture
	_box(building, "F1BedFrame", Vector3(6.8, f1_y + 0.25, 2.4), Vector3(2.1, 0.50, 1.75), timber)
	_box(building, "F1Mattress", Vector3(6.8, f1_y + 0.56, 2.4), Vector3(2.0, 0.16, 1.68), bed_sheet)
	_box(building, "F1Duvet", Vector3(6.4, f1_y + 0.65, 2.4), Vector3(1.3, 0.10, 1.72), duvet)
	_box(building, "F1Wardrobe", Vector3(4.1, f1_y + 1.0, 0.6), Vector3(1.1, 2.0, 0.58), timber)
	_box(building, "F1LoftDesk", Vector3(5.8, f1_y + 0.38, 6.6), Vector3(1.7, 0.76, 0.78), timber)
	var chandelier1 := _pendant(building, "ChandelierF1", 5.9, 2.6, c1_y, 0.70, timber, lamp_gold)

	# ---------- Steep pitched gable roof (y = 5.65 .. 8.45) ----------
	_box(building, "CeilingF1", Vector3(4.2, c1_y + 0.06, 3.8), Vector3(8.6, 0.12, 7.8), slab_mat)
	_prism_gable(building, "GableNorth", 0.0, 8.4, c1_y, ridge_y, 0.0, t, stucco)
	_prism_gable(building, "GableSouth", 0.0, 8.4, c1_y, ridge_y, 7.6, t, stucco)
	var slope_len := Vector2(4.45, ridge_y - c1_y).length()
	var slope_ang := atan2(ridge_y - c1_y, 4.45)
	var roof_w := _box(building, "RoofSlopeWest", Vector3(2.05, (c1_y + ridge_y) * 0.5, 3.8), Vector3(slope_len, 0.22, 8.1), roof_tile)
	roof_w.rotation.z = slope_ang
	var roof_e := _box(building, "RoofSlopeEast", Vector3(6.35, (c1_y + ridge_y) * 0.5, 3.8), Vector3(slope_len, 0.22, 8.1), roof_tile)
	roof_e.rotation.z = -slope_ang
	_box(building, "Chimney", Vector3(7.2, 7.6, 2.2), Vector3(0.65, 2.1, 0.65), brick)

	# Indoor lights on both storeys
	for lp in [Vector3(5.9, 2.4, 2.7), Vector3(1.7, 2.4, 6.5), Vector3(5.9, 2.4, 6.5),
			Vector3(5.9, f1_y + 2.3, 2.7), Vector3(4.2, f1_y + 2.3, 6.5)]:
		var ol := OmniLight3D.new()
		ol.position = lp
		ol.omni_range = 5.5
		ol.light_color = Color("ffe7c8")
		ol.light_energy = 1.3 if night else 0.7
		scene.add_child(ol)

	var lawn := _box(scene, "GardenLawn", Vector3(4.2, -0.25, 3.8), Vector3(40.0, 0.1, 40.0), _mat("5c7a4e", 0.95, 0.0, "ground.lawn"))

	var storeys := [
		{
			"id": "ground", "name": "Ground Floor",
			"floor_y": f0_y, "ceiling_y": c0_y, "doors": [2.15, 2.15],
			"floors": [
				{"id": "hall", "name": "Hall", "min_x": 0.0, "max_x": 3.4, "min_z": 0.0, "max_z": 5.4, "y": f0_y},
				{"id": "parlour", "name": "Parlour", "min_x": 3.4, "max_x": 8.4, "min_z": 0.0, "max_z": 5.4, "y": f0_y},
				{"id": "pantry", "name": "Pantry", "min_x": 0.0, "max_x": 3.4, "min_z": 5.4, "max_z": 7.6, "y": f0_y},
				{"id": "dining", "name": "Dining", "min_x": 3.4, "max_x": 8.4, "min_z": 5.4, "max_z": 7.6, "y": f0_y},
			],
			"walls": walls0,
		},
		{
			"id": "upper", "name": "Upper Floor",
			"floor_y": f1_y, "ceiling_y": c1_y, "doors": [f1_y + 2.08],
			"floors": [
				{"id": "landing", "name": "Landing", "min_x": 0.0, "max_x": 3.4, "min_z": 0.0, "max_z": 5.4, "y": f1_y},
				{"id": "bedroom", "name": "Bedroom", "min_x": 3.4, "max_x": 8.4, "min_z": 0.0, "max_z": 5.4, "y": f1_y},
				{"id": "loft", "name": "Loft", "min_x": 0.0, "max_x": 8.4, "min_z": 5.4, "max_z": 7.6, "y": f1_y},
			],
			"walls": walls1,
		},
	]

	var cam := Camera3D.new()
	cam.fov = 69.0
	cam.near = 0.035
	cam.far = 400.0
	scene.add_child(cam)
	cam.look_at_from_position(Vector3(4.8, 1.57, 3.8), Vector3(6.8, 1.2, 2.2))

	return {
		"scene": scene,
		"building": building,
		"camera": cam,
		"env": lit.env,
		"sun": lit.sun,
		"spec": {
			"camera": cam,
			"building": building,
			"environment": lit.env,
			"sun": lit.sun,
			"storeys": storeys,
			"outside": [lawn],
		},
		"chandeliers": [chandelier0, chandelier1],
		"lawn": lawn,
	}
