extends "anka_junction8.gd"
## Analytical limiting cases and a moving two-car contact.
const PLATE:="res://addons/anka_world/vehicles/skid_plate.gd"

func play()->void:
	if not ResourceLoader.exists(PLATE):
		check(false,"Missing deformable shields")
		quit(1)
		return
	var shield=load(PLATE)
	check(shield.friction(0.,.11,.01,.02)==0. and shield.friction(11.,0.,.01,.02)==0.,"Static or suspended plate added drag")
	for speed in [.03,.16,2.,24.]:
		for dt in [.008,.016,.033]:
			var f:float=shield.friction(speed,.18,.24,dt)
			check(f>0. and 4.*f*dt*.24<=speed+.00001 and f<=456.01,"Drag can generate movement or reverse the contact")
	var run=load("res://tools/impact/frame_run.gd").new()
	run.structural=true
	run.trial=run.OFFSET
	run.sounds.enabled=false
	var camera:=Camera3D.new()
	root.add_child(camera)
	root.add_child(run)
	var left=run.player.skid_plate
	var peak:=0.
	var was:=0.
	for i in 108:
		await physics_frame
		run.step(1./60.,camera)
		if i<24: check(left.drag==0. and left.loaded==0,"Undamaged tray rubbing on a flat road")
		peak=maxf(peak,left.drag)
		check(left.work>=was and left.drag<=4.*456.01,"Invalid friction work")
		was=left.work
	check(left.loaded>0 and left.work>1. and peak>50.,"Real strike produced no underbody drag")
	var damaged:=0
	for piece in left.strips:
		if piece.mesh and piece.mesh.visible: damaged+=1
	check(damaged==left.loaded,"Probes and visible plates disagree")
	print("Skid plates ",damaged," peak N ",peak," work J ",left.work)
	run.player.car.wreck.heal()
	check(left.work==0. and left.loaded==0 and left.drag==0.,"Repair must take effect before the body wakes")
	await tick(3)
	check(left.work==0. and left.loaded==0 and left.drag==0.,"Repair failed to remove dragging hardware")
	run.free()
	camera.free()
	if not failed: print("ANKA SKID12 OK")
	quit(int(failed))
