extends SceneTree
## Loose hubs meet a stationary door, a sheet of glass and a bin.
const Guard := preload("res://tools/impact/debris_contact.gd")
const Car := preload("res://addons/anka_world/vehicles/free_chassis.gd")
const Prop := preload("res://addons/anka_world/roadside/furniture.gd")
const Pane := preload("res://addons/anka_world/breaking/pane.gd")

class Lot extends Node3D:
	var cars := []
	var fixtures := []
	var marks := []
	var clock := 0.
	func record(id,at,_level) -> void:
		marks.append([id,at])

var failed := false
var lot := Lot.new()

func _initialize() -> void: play.call_deferred()

func check(value: bool, why: String) -> void:
	if value: return
	failed = true
	push_error(why)

func rig(x: float) -> Car:
	var view := Car.Car.new()
	lot.add_child(view)
	var path := "res://assets/cars/volvo_s90"
	view.open(path,{"throws":false,"probe":false})
	view.wear(Car.Car.Wreck.new(path))
	view.position=Vector3(x,0,0)
	var shell := Car.new()
	shell.collision_layer=2
	shell.collision_mask=31
	shell.gravity_scale=0.
	shell.adaptive=true
	shell.dynamics6=true
	lot.add_child(shell)
	shell.take(view,Vector3.ZERO,2040.)
	lot.cars.append(shell)
	return shell

func play() -> void:
	root.add_child(lot)
	var source := rig(-20.)
	var target := rig(0.)
	# Also test a contact omitted from the chassis manifold.
	var spare := rig(24.)
	spare.max_contacts_reported=0
	var pane := Pane.new(Vector2(3.,1.6),248)
	pane.position=Vector3(8.,0.,0.)
	pane.layer=4
	pane.mask=31
	pane.threaded=false
	pane.most=15
	lot.add_child(pane)
	var bin := Prop.new("bin")
	bin.position=Vector3(16.,0.,0.)
	lot.add_child(bin)
	lot.fixtures.append(bin)
	for key in source.wheels:
		source.mechanics.impact(source,source.wheels[key].at,Vector3.RIGHT,504000.)
	for i in 4: await physics_frame
	var watch := Guard.new()
	var n := 0
	for wheel in source.mechanics.loose.values():
		var path := Vector3.RIGHT if n==0 or n==3 else Vector3.FORWARD
		wheel.global_position=Vector3(8.*n,.54,0.) - path*4.
		wheel.gravity_scale=0.
		wheel.linear_velocity=path*16.
		wheel.angular_velocity=Vector3.ZERO
		n+=1
	for i in 36:
		await physics_frame
		lot.clock+=1./60.
		watch.tick(lot,1./60.)
		watch.tick(lot,1./60.)
	print("Fragments ",watch.hits," events ",lot.marks," depths ",target.car.wreck.depth," / ",spare.car.wreck.depth)
	check(watch.hits==4 and lot.marks.size()==4,"Missed strike or duplicate debris event")
	check(not spare.car.wreck.whole() and not target.car.wreck.whole(),"Loose hub missed vehicle skin")
	check(bin.broken and pane.shattered,"Loose hub missed fixture or pane")
	check(target.linear_velocity.length()<.6 and spare.linear_velocity.length()<.6,"Double impulse")
	lot.free()
	if not failed: print("ANKA FRAGMENTS9 OK")
	quit(int(failed))
