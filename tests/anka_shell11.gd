extends SceneTree
## Vertical contact pulses, residual rail bending, Jolt hulls and reload.
const Body := preload("res://addons/anka_world/vehicles/free_chassis.gd")
const LOAD := "res://addons/anka_world/vehicles/shell_load.gd"
const SUV := "res://assets/cars/defender_110"
const CAR := "res://assets/cars/model_y"
var failed := false


func _initialize() -> void: run.call_deferred()


func check(ok: bool, note: String) -> void:
	if ok: return
	failed = true
	push_error(note)


func rig(folder: String, x: float, moving := false, inverted := false) -> Body:
	var car := Body.Car.new()
	root.add_child(car)
	car.open(folder, {"probe":false, "throws":false})
	var panel := Body.Car.Wreck.new(folder)
	panel.sheet_metal = true
	car.wear(panel)
	car.position = Vector3(x, 1.32 if moving else 0., 0.)
	if inverted:
		car.position.y += car.sheet.size[2]
		car.rotation.z = PI + .108
	var shell := Body.new()
	shell.adaptive = true
	shell.set("weighted", true)
	shell.freeze = not moving
	shell.dynamics6 = true
	shell.collision_layer = 2
	shell.collision_mask = 1
	root.add_child(shell)
	shell.take(car, Vector3.ZERO, 2350. if folder == SUV else 2163.5)
	return shell


func probe(car: Body, p: Vector3, axis: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(car.to_global(p + axis*3.), car.to_global(p), 2)
	var hit := car.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.get("collider") != car:
		check(false, "Missing collision hull")
		return NAN
	return car.to_local(hit.position).y


func run() -> void:
	if not ResourceLoader.exists(LOAD):
		check(false, "No vertical shell response")
		quit(1)
		return
	var at := Vector3(-.64,.17,-1.3)
	var panel := Body.Car.Wreck.new(CAR)
	var stress = load(LOAD).new(panel)
	stress.enqueue(at, Vector3.UP, 150., Vector3.ZERO)
	stress.advance(.1)
	check(panel.whole() and stress.hits == 0, "Elastic brush bent the floor")
	stress.enqueue(at, Vector3.UP, 24e3, Vector3.ZERO)
	for i in 10: stress.advance(1./120.)
	var delta: Vector3 = panel.at(at)
	var angle: float = stress.twist
	check(delta.y > .04 and angle < -.03 and stress.roof == 0., "Asymmetric load failed to lift a rail")
	panel.heal()
	stress.enqueue(at, Vector3.UP, 24e3, Vector3.ZERO)
	stress.advance(.1)
	check(panel.at(at).distance_to(delta) < .0001, "Floor depends on update rate")
	panel.heal()
	var mirror := at * Vector3(-1.,1.,1.)
	stress.enqueue(mirror, Vector3.UP, 24e3, Vector3.ZERO)
	stress.advance(.1)
	check(absf(angle + stress.twist) < .002, "Roll response was not mirrored")
	panel.heal()
	for i in 20: stress.enqueue(at, Vector3.UP, 1e6, Vector3.ZERO)
	stress.advance(.1)
	check(stress.hits == 4 and is_equal_approx(stress.floor_crush, .16), "Unbounded rail damage or pulse queue")
	panel.heal()
	var extreme := Body.Car.Wreck.new(SUV)
	var pulse = load(LOAD).new(extreme, 1.962*.45)
	pulse.enqueue(Vector3(-.58,1.9,-.4), Vector3.DOWN, 450000., Vector3.ZERO)
	pulse.advance(1./60.)
	var first: float = pulse.roof
	for i in 4: pulse.advance(1./60.)
	check(first > .01 and first < pulse.roof*.4 and pulse.roof < .672, "Roof bypassed the staged upper hull limit")
	var blank := Body.new()
	var supported: bool = "shell_load" in blank
	check(not blank.get("weighted") and blank.get("shell_load") == null, "Vertical loads enabled by default")
	blank.free()
	if not supported:
		check(false, "No shell integration")
		quit(1)
		return
	var shell := rig(CAR, -18.)
	if "timing" in OS.get_cmdline_user_args():
		timing(shell)
		quit(int(failed))
		return
	var loads = shell.get("shell_load")
	var wreck = shell.car.wreck
	var centre := Vector3(-.38,.50,-.40)
	for i in 3: await physics_frame
	var initial_floor := probe(shell, centre, Vector3.DOWN)
	var initial_roof := probe(shell, centre, Vector3.UP)
	loads.enqueue(at, Vector3.UP, 24e3, Vector3.ZERO)
	for i in 8: await physics_frame
	var gap := probe(shell, centre, Vector3.DOWN) - initial_floor
	check(gap > .015, "Floor collider did not move")
	var formerly_inside := Vector3(centre.x, initial_floor + .005, centre.z)
	check(not shell.skin.includes(formerly_inside, 0.), "Floor still blocks the lifted gap")
	var floor_hit: Vector3 = wreck.at(at)
	check(shell.car._last_grid == wreck._picture and wreck._picture != null, "Future dents would erase the floor")
	check(not loads.active, "Rail pulse did not settle")
	loads.enqueue(Vector3(-.35,1.7,-.40), Vector3.DOWN, 24e3, Vector3(.61,0.,.48))
	var readings := []
	for i in 9:
		await physics_frame
		if not readings.has(loads.roof): readings.append(loads.roof)
	var dent := initial_roof - probe(shell, centre, Vector3.UP)
	print("Vertical travel ", gap, " roof ", dent, " stages ", readings)
	check(readings.size()>=3 and dent>.04, "Roof failed to collapse progressively")
	check(wreck.at(at).distance_to(floor_hit)<.001, "Roof re-applied floor bend")
	var saved: Dictionary = bytes_to_var(var_to_bytes(wreck.state()))
	var original: PackedFloat32Array = wreck._field.duplicate()
	wreck.heal()
	wreck.restore(saved)
	check(wreck._field == original and loads.twist < -.03, "Shell lost its shape on reload")
	saved.erase("rails")
	wreck.restore(saved)
	check(loads.floor_crush == 0. and loads.roof > .04 and not wreck.state().has("rails"), "Old roof saves acquired rail damage")
	loads.enqueue(at, Vector3.UP, 24e3, Vector3.ZERO)
	wreck.heal()
	for i in 4: await physics_frame
	check(wreck.whole() and not shell.skin.active and loads.hits==0, "Repair left damage or continued a pulse")
	var road := StaticBody3D.new()
	var slab := CollisionShape3D.new()
	slab.shape = WorldBoundaryShape3D.new()
	road.add_child(slab)
	root.add_child(road)
	var kerb := StaticBody3D.new()
	var block := CollisionShape3D.new()
	block.shape = BoxShape3D.new()
	block.shape.size = Vector3(.60,.46,.67)
	kerb.position = Vector3(-.38,.23,-.65)
	kerb.add_child(block)
	root.add_child(kerb)
	var dropped := rig(SUV, 0., true)
	var landing := rig(CAR, 12., true)
	var tipped := rig(SUV, 24., true, true)
	for i in 90: await physics_frame
	var under = dropped.get("shell_load")
	var upper = tipped.get("shell_load")
	print("Platform ", under.floor_crush, " twist ", under.twist, " hits ", under.hits, " inverted ", upper.roof, " hits ", upper.hits)
	check(under.hits == 1 and under.floor_crush>.015 and under.twist<0. and under.roof==0., "Missed or duplicated high-centre strike")
	check(landing.get("shell_load").floor_crush == 0., "Tyre stops pierced the floor")
	check(upper.hits >= 1 and upper.roof > .05 and upper.floor_crush == 0., "Real roof landing reached the wrong face")
	if not failed: print("ANKA SHELL11 OK")
	quit(int(failed))


# Compare a single press and a pulsed press at equal plastic energy. Include
# visible grid upload and the hull rebuild. Exclude the solver and rendering.
func timing(shell: Body) -> void:
	var point := Vector3(-.35, 1.7, -.40)
	var wreck = shell.car.wreck
	var loads = shell.get("shell_load")
	var totals := [[], [], []]
	var peaks := [[], [], []]
	shell.skin.reuse = true
	for pair in 22:
		for offset in 3:
			var mode := (offset + pair) % 3
			wreck.heal()
			shell.skin.update()
			var start := Time.get_ticks_usec()
			var peak := 0
			var last := start
			match mode:
				0: wreck.press(point, Vector3.DOWN, 17138., {"wide":.685, "plastic":true})
				1: loads.enqueue(point, Vector3.DOWN, 24e3, Vector3(.61,0.,.48))
				2: loads.enqueue(Vector3(-.64,.17,-1.3), Vector3.UP, 24e3, Vector3.ZERO)
			for i in 5:
				loads.advance(1./60.)
				shell.skin.update()
				var now := Time.get_ticks_usec()
				peak = maxi(peak, now - last)
				last = now
			if pair >= 3:
				totals[mode].append(last - start)
				peaks[mode].append(peak)
	for mode in 3:
		totals[mode].sort()
		peaks[mode].sort()
		var t: Array = totals[mode]
		var p: Array = peaks[mode]
		print(["one roof", "staged roof", "staged floor"][mode], " total us ", [t[0], t[9], t.back()], " busiest update us ", [p[0], p[9], p.back()])
