extends SceneTree
## A heavy piece flies across the shop floor. The public kit must respect
## an intact wall, report a near miss once, and hand a hit to the body.
const Watch:=preload("res://tools/impact/flying_debris.gd")
const Block:=preload("res://tools/impact/block_run.gd")
class Lot extends Block:
	func _ready() -> void:
		living=true
		drum.free()
		sounds.free()
		reactions_floor()
	func reactions_floor() -> void:
		var road:=StaticBody3D.new()
		var ground:=CollisionShape3D.new()
		ground.shape=WorldBoundaryShape3D.new()
		road.add_child(ground)
		add_child(road)
		person("m01",Vector3.ZERO)

var failed:=false
var steps:=0

func check(ok:bool,message:String) -> void:
	if ok: return
	failed=true
	push_error(message)

func _initialize()->void: play.call_deferred()

func play()->void:
	var lot:=Lot.new()
	root.add_child(lot)
	var b=lot.crowd[0]
	b.stumbled.connect(func(_by):steps+=1)
	var watcher:=Watch.new()
	var wheel:=RigidBody3D.new()
	wheel.mass=31.
	wheel.gravity_scale=0.
	wheel.position=Vector3(0.,1.,1.74)
	wheel.collision_layer=2
	wheel.collision_mask=1
	var rim:=CollisionShape3D.new()
	rim.shape=SphereShape3D.new()
	rim.shape.radius=.34
	wheel.add_child(rim)
	lot.add_child(wheel)
	var shield:=StaticBody3D.new()
	shield.position=Vector3(0.,1.,.81)
	shield.collision_layer=8
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=Vector3(1.4,2.,.13)
	shield.add_child(shape)
	lot.add_child(shield)
	for i in 20:
		await physics_frame
		b.go(Vector3.ZERO,1./60.)
	wheel.linear_velocity=Vector3.FORWARD*11.
	watcher.watch(lot,wheel,.34,1./60.)
	check(watcher.reactions==0,"Flinched through masonry")
	shield.free()
	wheel.linear_velocity=Vector3.RIGHT*11.
	watcher.watch(lot,wheel,.34,1./60.)
	check(watcher.reactions==0,"Receding debris gave a false alarm")
	wheel.linear_velocity=Vector3.FORWARD*11.
	for i in 18:
		await physics_frame
		lot.clock+=1./60.
		watcher.watch(lot,wheel,.34,1./60.)
		b.go(Vector3.ZERO,1./60.)
	check(watcher.reactions==1 and watcher.blows==1,"Missing or duplicate debris warning or impact")
	check(steps==1 and -wheel.linear_velocity.z<8.,"No stumbling step or debris did not lose momentum")
	for i in 420:
		await physics_frame
		b.go(Vector3.ZERO,1./60.)
	check(b.state==lot.Body.STANDS and not b.ragdoll.stumbling(),"Walker did not recover")
	# A heavy lump at the end of a busy list must be considered on the
	# same frame as the first. All other entries are motionless.
	for i in 35:
		var piece:=Watch.Pieces.new()
		piece.freeze=true
		piece.position=Vector3(4.,0.,4.)
		lot.add_child(piece)
		Watch.Pieces.loose.append(piece)
	var last:=Watch.Pieces.new()
	last.mass=3.
	last.position=b.who.global_position+Vector3(0.,1.,.12)
	lot.add_child(last)
	Watch.Pieces.loose.append(last)
	last.linear_velocity=Vector3.FORWARD*12.
	watcher.tick(lot,1./60.)
	check(watcher.blows==2,"Missed a fast fragment at the end of the loose-body list")
	print("Warnings ",watcher.reactions," steps ",steps," hits ",watcher.blows," speed ",wheel.linear_velocity.length())
	lot.free()
	if not failed: print("ANKA DEBRIS8 OK")
	quit(int(failed))
