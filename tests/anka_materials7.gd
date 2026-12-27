extends SceneTree
## Real glass, wood and masonry on an invented fixture, 60 Hz Jolt.
const Pane := preload("res://addons/anka_world/breaking/pane.gd")
const Edge := preload("res://tools/impact/edge_pane.gd")
const Breakable := preload("res://addons/anka_world/breaking/breakable.gd")
const Cells := preload("res://addons/anka_world/breaking/cells.gd")
const Patterns := preload("res://addons/anka_world/breaking/patterns.gd")
var failed := false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	failed = true
	push_error(message)

func glass(mode: int, bg := false) -> Pane:
	var window := Pane.new(Vector2(1.6, 1.25), 219)
	window.glazing = mode
	window.rotation.y = .42
	window.threaded = bg
	window.most = 24
	root.add_child(window)
	return window

func run() -> void:
	for mode in [Pane.Glazing.TEMPERED, Pane.Glazing.LAMINATED]:
		var window := glass(mode)
		var at := window.to_global(Vector3(.04,.6,0.))
		var way := -window.global_basis.z
		var film: bool = mode == Pane.Glazing.LAMINATED
		window.strike(at, way, 18.)
		check(window.cracked == film and not window.shattered, "Different first crack thresholds")
		await physics_frame
		window.strike(at, way, 125.)
		check(window.shattered != film, "Interlayer must hold through moderate hits")
		if film:
			check(window.chunks[0].collision_layer == 1, "Laminated glass stopped blocking before tearing")
			window.strike(at, way, 275.)
		check(window.chunks[0].collision_layer == 0, "A failed sheet still blocks the opening")
		for i in 2: await physics_frame
		check(Breakable.Chips.active == int(not film), "Only tempered granules should create a chip burst")
		var mass := 0.
		var largest := 0
		for c in window.chunks:
			mass += c.mass
			largest = maxi(largest, c.bits.size())
			check(c.collision_layer == 1 and not c.held, "Loose glass lost collision or remained anchored")
		check(absf(mass-30.)<.15, "Lost mass in a release")
		check((largest>1) == film, "Torn film should bind adjacent glass")
		print("Mode ",mode," bodies ",window.chunks.size()," largest group ",largest," mass ",mass)
		window.free()
	await opening()
	for kind in ["wood", "brick", "concrete"]:
		fatigue(kind)
	clip_checks()
	if not failed: print("ANKA MATERIALS 7 OK")
	quit(int(failed))


func opening() -> void:
	var pane := glass(Pane.Glazing.TEMPERED, true)
	var at := pane.to_global(Vector3(0,.6,0.))
	var way := -pane.global_basis.z
	var ray := PhysicsRayQueryParameters3D.create(at-way, at+way)
	await physics_frame
	var space := pane.get_world_3d().direct_space_state
	check(not space.intersect_ray(ray).is_empty(), "Whole window missing")
	pane.strike(at, way, 220.)
	check(space.intersect_ray(ray).is_empty(), "Intact collision left during worker cut")
	for i in 90:
		OS.delay_msec(1)
		await physics_frame
		if not pane._late: break
	check(pane.shattered and pane.chunks.size()>1, "Worker failed to install loose glass")
	pane.free()
	# Frame failure before the first worker finishes must also release film.
	var upper := glass(Pane.Glazing.LAMINATED, true)
	upper.strike(at, way, 18.)
	check(upper.loosen(func(_box): return true), "Frame loss was ignored during a worker cut")
	check(upper.chunks[0].collision_layer == 0, "Lost frame blocked traffic while its first crack was pending")
	for i in 90:
		OS.delay_msec(1)
		await physics_frame
		if upper.shattered and not upper.standing(): break
	check(upper.shattered and not upper.standing(), "Lost support left a floating sheet")
	upper.free()
	var sash := Edge.new(Vector2(4.76,2.94), 346)
	sash.most = 40
	sash.threaded = false
	root.add_child(sash)
	sash.strike(Vector3(-1.3,.58,0.),Vector3.FORWARD,380.)
	check(sash.chunks[0].collision_layer==0, "Sash blocked immediately after release")
	for i in 2: await physics_frame
	var count := 0
	var mass := 0.
	for c in sash.chunks:
		count += c.bits.size()
		mass += c.mass
	check(count == sash.bits.size()-1 and sash.chunks.size()<count, "Fragment grouping lost cells or created one body per cell")
	check(absf(mass-4.76*2.94*.006*2500)<.1, "Sash lost mass")
	print("Sash cells ",count," bodies ",sash.chunks.size()," mass ",mass)
	sash.free()


func fatigue(kind: String) -> void:
	var part := {"size":Vector3(1.6,.28,.08),"place":Transform3D.IDENTITY}
	var object := Breakable.new(kind,[part],19)
	object.threaded = false
	object.fragmentation = true
	object.most = 6
	root.add_child(object)
	var energy: float = object.is_.tough * .28 * .08 * .6 / object.is_.takes
	var here := Vector3(-.55,.02,0.)
	for i in 6: object.strike(here,Vector3.FORWARD,.25*energy)
	check(object.wear_state().is_empty(),kind+" accumulated trivial knocks")
	object.strike(here,Vector3.FORWARD,.65*energy)
	check(object._cut.is_empty() and not object.wear_state().is_empty(), kind+" forgot first meaningful blow")
	var wear: Dictionary = bytes_to_var(var_to_bytes(object.wear_state()))
	# Identical separation along and across the local board.
	if kind == "wood":
		var distance := .076
		object.strike(here + Vector3.UP*distance,Vector3.FORWARD,.70*energy)
		check(not object._cut.has(0), "Damage leaked across the wood grain")
		object.restore_wear(wear)
		object.strike(here + Vector3.RIGHT*distance,Vector3.FORWARD,.70*energy)
		check(object._cut.has(0), "Longitudinal split failed to propagate along grain")
		object.free()
		object = Breakable.new(kind,[part],19)
		object.threaded = false
		object.fragmentation = true
		object.most = 6
		root.add_child(object)
	object.restore_wear({})
	object.restore_wear(wear)
	object.strike(-here,Vector3.FORWARD,.65*energy)
	check(object._cut.is_empty() and object.wear_state().get(0,[]).size()==2, kind+" failed to separate two damage sites")
	object.strike(here,Vector3.FORWARD,.65*energy)
	check(object._cut.has(0)==(kind=="wood"),kind+" has wrong material fatigue rate")
	if kind!="wood": object.strike(here,Vector3.FORWARD,.65*energy)
	check(object._cut.has(0) and object.wear_state().is_empty(), kind+" stale or missing split")
	object.free()


func clip_checks() -> void:
	var slow := []
	var quick := []
	var size := Vector3(4.76,2.94,.006)
	var repeated := PackedVector3Array([Vector3.ZERO,Vector3.ZERO,Vector3.LEFT])
	check(Cells.sheet(size,repeated).size()==2,"Duplicate site changed output cell count")
	for seed_value in range(346,386):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var p := Vector3(-1.3,-.89,0.)
		var sites := Patterns.sites("star",size,p,.16,rng,40)
		for j in 40-sites.size():
			var q := Vector3(rng.randf_range(-.96,.96)*size.x*.5,rng.randf_range(-.96,.96)*size.y*.5,0.)
			if q.distance_to(p)>.36: sites.append(q)
		var old: Array
		var flat: Array
		for j in 2:
			var start := Time.get_ticks_usec()
			if (seed_value+j)%2:
				flat = Cells.sheet(size,sites)
				quick.append((Time.get_ticks_usec()-start)*.001)
			else:
				old = Cells.cut(Cells.box(size),sites)
				slow.append((Time.get_ticks_usec()-start)*.001)
		check(flat.size()==old.size(),"Changed number of cells")
		var volume := 0.
		for i in mini(flat.size(),old.size()):
			var cell: Cells.Piece = flat[i]
			volume += cell.volume
			check(cell.centre.distance_to(old[i].centre)<.002,"Shifted centroid on seed %s"%seed_value)
			for face in cell.faces:
				if face.to<0: continue
				var found := false
				for opposite in flat[face.to].faces:
					if opposite.to==i and absf(face.area-opposite.area)<.00001: found=true
				check(found, "Unmatched internal face on seed %s"%seed_value)
		check(absf(volume/(size.x*size.y*size.z)-1.)<.001,"Lost glass volume on seed %s"%seed_value)
	slow.sort()
	quick.sort()
	print("Geometry only, 40 alternating pairs, ms median, p90. General ",(slow[19]+slow[20])*.5,", ",slow[35],". Flat ",(quick[19]+quick[20])*.5,", ",quick[35])
