extends SceneTree
## Four engine supports on a synthetic carriage and three stock bays.
const SCRIPT := "res://addons/anka_world/vehicles/power_mounts.gd"
const Bay := preload("res://addons/anka_world/vehicles/bay.gd")
const STEP := 1./60.
var failed := false


class Carriage extends RigidBody3D:
	var car: Node3D


func _initialize() -> void: run.call_deferred()


func check(ok: bool, why: String) -> void:
	if ok: return
	failed = true
	push_error(why)


func exercise(shell: Carriage, bay: Bay) -> void:
	var unit = load(SCRIPT).new(shell,bay)
	var total := shell.mass
	var tensor := shell.inertia
	for i in 30: unit.step(shell,STEP)
	check(unit.offset.length()<1e-5 and unit.failed==0 and unit.power==1., "Constant speed loaded a mount")
	shell.linear_velocity += Vector3.BACK*2.
	unit.step(shell,STEP)
	var first: Vector3 = unit.offset
	check(first.z<-.003 and unit.failed==0, "Drive unit did not lag braking")
	for i in 45: unit.step(shell,STEP)
	check(unit.offset.length()<.001 and unit.rotation.length()<.001, "Sound mounts never settled")
	shell.linear_velocity -= Vector3.BACK*2.
	unit.step(shell,STEP)
	check(absf(unit.offset.z + first.z)<.001, "Opposite impulse did not mirror the stroke")
	for i in 45: unit.step(shell,STEP)
	shell.linear_velocity += Vector3.RIGHT*17.
	shell.angular_velocity += Vector3.UP*3.
	for i in 12: unit.step(shell,STEP)
	var saved: Dictionary = bytes_to_var(var_to_bytes(unit.state()))
	check(unit.failed==4 and unit.power==(.5 if bay.electric else 0.), "Lost all mounts without losing drive")
	check(unit.offset.length()<.35 and unit.rotation.length()>.002, "Unrestrained unit or no rotation")
	var pose: Vector3 = unit.offset
	for i in 110: unit.step(shell,STEP)
	check(absf(unit.offset.x)<.005 and unit.offset.y<-.03 and unit.rotation.length()<.01, "Unit did not settle on tray")
	check(shell.mass==total and shell.inertia==tensor and shell.angular_velocity.is_equal_approx(Vector3.UP*3.), "Double-counted reaction")
	unit.reset()
	unit.step(shell,STEP)
	check(unit.failed==0 and unit.offset.length()<1e-5, "Repair left a stale impulse")
	unit.restore(saved)
	check(unit.offset==pose and unit.failed==4, "Damage lost by save")
	unit.restore({})
	check(unit.offset==Vector3.ZERO and unit.power==1., "Old save got a broken unit")
	unit.retire()


func timing(shell: Carriage, unit) -> void:
	var series: Array = [[],[]]
	for i in 27:
		for j in 2:
			var enabled := (i+j)%2
			unit.reset()
			var start := Time.get_ticks_usec()
			for k in 50:
				shell.linear_velocity = Vector3(0.,0.,cos(k*.16))
				if enabled: unit.step(shell, STEP)
			var us := (Time.get_ticks_usec()-start)/50.
			if i>3: series[enabled].append(us)
	for row in series:
		row.sort()
		print("Direct us min/median/max ",row[0],"/",row[11],"/",row[-1])



# Check the live handoff, including torque to the tyre solver, stationary
# snapshot restore, repair and return to ordinary body deformation.
func drive(car: Node3D, bay: Bay) -> void:
	var vehicle = load("res://addons/anka_world/vehicles/free_chassis.gd").new()
	root.add_child(vehicle)
	vehicle.freeze = true
	vehicle.adaptive = true
	vehicle.dynamics6 = true
	vehicle.structural = true
	vehicle.weighted = true
	vehicle.bay = bay
	vehicle.take(car,Vector3.FORWARD*17.,2200.)
	vehicle._physics_process(STEP)
	check(vehicle.power_mounts.failed==0 and vehicle.mechanics.power==1.,"Handoff treated launch speed as a crash")
	vehicle.linear_velocity = Vector3.ZERO
	for k in 6: vehicle._physics_process(STEP)
	var cap := .5 if bay.electric else 0.
	check(vehicle.power_mounts.failed==4 and vehicle.mechanics.power==cap,"Mount damage ignored by drivetrain")
	for key in vehicle.wheels:
		check(vehicle.mechanics.connected(key)==cap,"Torque leaked through to wheel")
	var memory: Dictionary = vehicle.mechanical_state()
	car.wreck.heal()
	check(vehicle.mechanics.power==1.,"Drive loss survived repair")
	vehicle.restore_mechanical(memory)
	check(vehicle.mechanics.power==cap,"Drive loss missing on reload")
	vehicle.free()
	check(not bay.material_override.get_shader_parameter("mounted"),"Left mounts armed at retirement")


func run() -> void:
	if not ResourceLoader.exists(SCRIPT):
		check(false,"No supported power unit")
		quit(1)
		return
	var shell := Carriage.new()
	root.add_child(shell)
	shell.mass = 1600.
	shell.inertia = Vector3(2500.,2640.,650.)
	shell.linear_velocity = Vector3.FORWARD * 22.
	var mock := Bay.new()
	mock.set("power_pivot",Vector3(0.,.59,-1.08))
	exercise(shell,mock)
	mock.free()
	shell.free()
	for model in ["model_y","defender_110","volvo_s90"]:
		var path: String = "res://assets/cars/"+model
		shell = Carriage.new()
		root.add_child(shell)
		shell.car = Bay.Car.new()
		root.add_child(shell.car)
		shell.car.open(path,{"throws":false,"probe":false})
		var w:= Bay.Car.Wreck.new(path)
		w.sheet_metal = true
		shell.car.wear(w)
		var bay := Bay.new()
		bay.setup(shell.car)
		var uv: PackedVector2Array = bay.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var marked := uv.count(Vector2.RIGHT)
		check(marked>0 and marked<uv.size()*.65,model+" missing rigid vertex group")
		exercise(shell,bay)
		shell.linear_velocity = Vector3.ZERO
		shell.angular_velocity = Vector3.ZERO
		var unit = load(SCRIPT).new(shell,bay)
		var at := Vector3(.28,.59,-Bay.Car.ends(shell.car.sheet).x)
		w.press(at,Vector3.BACK,104e3,{"wide":.47,"low":.19,"high":.89,"plastic":true})
		for i in 55: unit.step(shell,STEP)
		print(model," marked ",marked," mounts lost ",unit.failed," shift ",unit.offset," rotation ",unit.rotation)
		check(unit.failed>0 and unit.offset.z>.005 and unit.power<1.,model+" failed to move with buckled supports")
		var pose: Projection = bay.material_override.get_shader_parameter("unit_pose")
		var block: Vector3 = bay.get("power_pivot")
		check((Transform3D(pose)*block).is_equal_approx(block+unit.offset),model+" shader pose missing or double counted")
		w.heal()
		check(unit.failed==0 and unit.offset==Vector3.ZERO,model+" lost repair")
		if "timing" in OS.get_cmdline_user_args(): timing(shell,unit)
		unit.retire()
		check(not bay.material_override.get_shader_parameter("mounted"),model+" rigid override survived retirement")
		drive(shell.car,bay)
		shell.car.free()
		shell.free()
	if not failed: print("ANKA ENGINE12 OK")
	quit(int(failed))
