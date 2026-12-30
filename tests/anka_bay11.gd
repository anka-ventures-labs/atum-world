extends SceneTree
## Fit and wear checks on stock compartments. -- timing alternates a
## parked pair with and without the finish on each model.
const Car := preload("res://addons/anka_world/vehicles/car.gd")
const Mount := preload("res://addons/anka_world/vehicles/panel_mounts.gd")
const FILE := "res://addons/anka_world/vehicles/bay.gd"
var failed := false


func _initialize() -> void: run.call_deferred()


func check(ok: bool, label: String) -> void:
	if ok: return
	failed = true
	push_error(label)


func rig(path: String) -> Car:
	var car := Car.new()
	root.add_child(car)
	car.open(path, {"throws":false, "probe":false})
	var w := Car.Wreck.new(path)
	w.sheet_metal = true
	car.wear(w)
	return car


func run() -> void:
	if not ResourceLoader.exists(FILE):
		push_error("Missing stock bay")
		quit(1)
		return
	var Bay := load(FILE)
	for model in ["model_y", "defender_110", "volvo_s90"]:
		var path: String = "res://assets/cars/"+model
		var car := rig(path)
		var other := rig(path)
		var bay = Bay.new()
		var start := Time.get_ticks_usec()
		bay.setup(car)
		var build := Time.get_ticks_usec()-start
		check(bay.mesh != null and bay.get_parent()==car._model, model+" missing compartment")
		if not bay.mesh: quit(1); return
		var box: AABB = bay.mesh.get_aabb()
		var tris: int = bay.mesh.surface_get_array_index_len(0)/3
		check(bay.mesh.get_surface_count()==1 and tris<4000, model+" batch budget")
		check(box.position.y>.13 and box.position.z > -Car.ends(car.sheet).x, model+" clearance")
		check(box.end.z > .5*car.axle and box.end.y>.82, model+" gear missing")
		check(bay.electric == (model=="model_y"), model+" wrong powertrain")
		check(not other.body.finishes.has("bay"), model+" changed default")
		var mounts := Mount.new()
		mounts.setup(car)
		check("bonnet" in mounts._pieces, model+" stock hood no longer splits")
		for part in mounts._pieces.bonnet: part.hide()
		check(bay.is_visible_in_tree(), model+" attached to hood")
		var mat: ShaderMaterial = bay.material_override
		var hit := Vector3(.36,.61,-Car.ends(car.sheet).x)
		for vehicle in [car,other]:
			vehicle.wreck.press(hit,Vector3.BACK,185e3,{"wide":.42,"low":.21,"high":.92,"plastic":false})
			vehicle.body.weather(.6)
		check(mat.get_shader_parameter("bends")==true and mat.get_shader_parameter("bent_grid")==car.wreck._picture,model+" hit missed")
		check(car.wreck._field == other.wreck._field,model+" changed physical response")
		car.move(.05,0.,0.)
		var progress: float = mat.get_shader_parameter("bent_fraction")
		check(progress>0. and progress<1.,model+" no easing")
		car.move(.2,0.,0.)
		if "timing" in OS.get_cmdline_user_args(): timing(model,[other,car])
		var copy = Bay.new()
		start = Time.get_ticks_usec()
		copy.setup(other)
		var warm := Time.get_ticks_usec()-start
		check(copy.mesh == bay.mesh and copy.material_override!=mat, model+" expected shared geometry and independent finishes")
		car.wreck.heal()
		check(mat.get_shader_parameter("bends")==false and copy.material_override.get_shader_parameter("bends")==true,model+" state leaked")
		car.wear(other.wreck)
		check(mat.get_shader_parameter("bent_grid")==other.wreck._picture,model+" stale grid")
		car.wear(null)
		check(mat.get_shader_parameter("bends")==false,model+" stale after removal")
		print(model," triangles ",tris," cold/cached setup us ",build,"/",warm)
		car.free()
		other.free()
	if not failed: print("ANKA BAY11 OK")
	quit(1 if failed else 0)


func timing(model: String, pair: Array) -> void:
	var costs := [[],[]]
	for i in 33:
		for j in 2:
			var side := (i+j)%2
			var car: Car = pair[side]
			var start := Time.get_ticks_usec()
			for k in 10: car.wreck.changed.emit()
			if i>1: costs[side].append((Time.get_ticks_usec()-start)/10.)
	for list in costs: list.sort()
	print(model," median warmed Wreck.changed us off/on ",costs[0][15],"/",costs[1][15])
