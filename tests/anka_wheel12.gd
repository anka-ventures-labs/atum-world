extends SceneTree
## Run with --fixed-fps 60. Includes free Jolt motion and measured
## contact points, with a standalone corner to check the force law.
const Body := preload("res://addons/anka_world/vehicles/free_chassis.gd")
const MODEL := "res://assets/cars/model_y"
const SUV := "res://assets/cars/defender_110"
const WHEEL := "res://addons/anka_world/vehicles/wheel_load.gd"
var failed := false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> void:
	if ok: return
	failed = true
	push_error(note)


func unit() -> void:
	var solver = load(WHEEL).new()
	var wheel := {"previous":null,"opposite":"","failed":false,"compression":0.}
	var wheels := {"tyre":wheel}
	solver.setup(wheels,.135,.125)
	var quarter := 402.
	var dt := 1./60.
	solver.advance(wheel,wheels,quarter,dt,0.,0.,0.,false,true)
	check(is_equal_approx(wheel.load,quarter*9.81) and is_equal_approx(wheel.load,wheel.transmitted),"Static load error")
	for i in 50: solver.advance(wheel,wheels,quarter,dt,0.,0.,0.,false,false)
	check(wheel.load==0. and wheel.transmitted==0. and wheel.compression<-.06 and wheel.compression>=-.135,"Wheel held up by air")
	solver.advance(wheel,wheels,quarter,dt,.09,-1.,0.,false,true)
	check(wheel.hub_speed>0. and wheel.compression<.09 and wheel.load>wheel.transmitted,"Hub jumps instantly to road height")
	for i in 36: solver.advance(wheel,wheels,quarter,dt,.24,-1.,0.,false,true)
	check(solver.stops==1 and wheel.bottomed and wheel.compression==.125 and wheel.transmitted<=92.*quarter,"Repeated stop or unbounded travel")
	for i in 110: solver.advance(wheel,wheels,quarter,dt,0.,0.,0.,false,true)
	check(absf(wheel.hub_speed)<.002 and absf(wheel.compression)<.001 and not wheel.bottomed,"Bump stop trapped hub")
	check(absf(wheel.load-quarter*9.81)<2.,"Static load lost")


func rig(x: float, speed: float, height: float, bank: float, folder: String, modern: bool) -> Body:
	var car := Body.Car.new()
	root.add_child(car)
	car.open(folder, {"throws":false,"probe":false})
	car.wear(Body.Car.Wreck.new(folder))
	car.wreck.mortal = false
	car.position = Vector3(x,height,20.)
	car.rotation.z = deg_to_rad(bank)
	var shell := Body.new()
	root.add_child(shell)
	shell.collision_layer = 2
	shell.collision_mask = 9
	shell.yield_mask = 8
	shell.adaptive = true
	shell.dynamics6 = true
	shell.weighted = true
	shell.set("structural",modern)
	shell.take(car,Vector3.FORWARD*speed,2350. if folder==SUV else 2163.5,.76 if folder==SUV else .56)
	return shell


func block(at: Vector3, layer: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var slab := CollisionShape3D.new()
	slab.shape = BoxShape3D.new()
	slab.shape.size = Vector3(.66,.12,1.4)
	body.add_child(slab)
	body.position = at
	root.add_child(body)


func run() -> void:
	if not ResourceLoader.exists(WHEEL):
		check(false,"No unsprung corner model")
		quit(1)
		return
	unit()
	var road := StaticBody3D.new()
	var slab := CollisionShape3D.new()
	slab.shape = WorldBoundaryShape3D.new()
	road.add_child(slab)
	root.add_child(road)
	if "timing" in OS.get_cmdline_user_args():
		await timing()
		quit(int(failed))
		return
	var bank := 6.
	var height := 1.12 + .5 * 1.91 * sin(deg_to_rad(bank))
	var updated := rig(0.,5.,height,bank,SUV,true)
	var earlier := rig(-15.,5.,height,bank,SUV,false)
	var step := rig(15.,11.,0.,0.,SUV,true)
	var mirror := rig(30.,11.,0.,0.,SUV,true)
	var launch := rig(45.,0.,0.,0.,MODEL,true)
	var braking := rig(60.,19.,0.,0.,MODEL,true)
	var offset: float = step.wheels["wheel-fl"].at.x
	block(Vector3(15.+offset,.06,11.),8)
	block(Vector3(30.-offset,.06,11.),1)
	check(not earlier.get("wheel_load") and updated.get("wheel_load")!=null,"Wheel model leaked to comparison")
	braking.brake = 1.
	launch.drive_force = 13200.
	var peak := 0.
	var opposite := 0.
	var mirror_peak := 0.
	var hub_speed := 0.
	var saw_edge := false
	var travel := 0.
	var mesh_peak := 0.
	var rim: MeshInstance3D = step.car.body.parts["wheel-fl"][0]
	var rebound := 0.
	var baseline := 0.
	var gap := false
	var bottom := 0.
	for tick in 165:
		await physics_frame
		var front: Dictionary = step.wheels["wheel-fl"]
		peak = maxf(peak,front.compression)
		mirror_peak = maxf(mirror_peak,mirror.wheels["wheel-fr"].compression)
		if tick<43: opposite = maxf(opposite,step.wheels["wheel-fr"].compression)
		if front.shoulder>0. and front.load>0.: saw_edge = true
		if tick>38 and tick<55 and front.load==0.: gap = true
		hub_speed = maxf(hub_speed,front.hub_speed)
		travel = maxf(travel,front.travel)
		var hub: Vector3 = rim.transform * front.at
		mesh_peak = maxf(mesh_peak, hub.y - front.at.y)
		rebound = maxf(rebound,updated.linear_velocity.y)
		baseline = maxf(baseline,earlier.linear_velocity.y)
		bottom = maxf(bottom,updated.wheels["wheel-fl"].compression)
	print("Step m ",peak," mirror ",mirror_peak," opposite ",opposite," mesh ",mesh_peak," hub m/s ",hub_speed," approach ",saw_edge," gap ",gap)
	print("Drop m ",bottom," rise m/s ",rebound," previous ",baseline," brake ",braking.linear_velocity.length()," launch ",-launch.linear_velocity.z)
	check(saw_edge and gap and peak>.06 and opposite<.03 and hub_speed>1.,"Missed kerb, travelled as a single axle or never unloaded")
	check(travel>.04 and absf(mesh_peak - travel)<.0001 and absf(peak-mirror_peak)<.006,"Mesh missed the step or support layer mismatch")
	check(bottom>.08 and rebound<baseline and rebound<.65,"Abrupt landing or no compression")
	check(updated.grounded==4 and absf(updated.linear_velocity.y)<.05 and absf(updated.position.y)<.025,"Vehicle failed to settle")
	check(braking.linear_velocity.length()<.55 and launch.linear_velocity.z< -8.,"Braking or tread power failed")
	if not failed: print("ANKA WHEEL12 OK")
	quit(int(failed))


func timing() -> void:
	for j in 6:
		var modern: bool = j in [1,2,5]
		var cars := []
		for i in 4:
			cars.append(rig(i*9.,9.,0.,0.,MODEL if i<2 else SUV,modern))
		var times := []
		for i in 110:
			var start := Time.get_ticks_usec()
			await physics_frame
			if i>=10: times.append(Time.get_ticks_usec()-start)
		times.sort()
		print("4 rolling cars modern=",modern," us median/p95/max ",times[50]," ",times[95]," ",times[99])
		for car in cars:
			var view = car.car
			car.free()
			view.free()
		for i in 3: await physics_frame
