extends SceneTree
## Local section tests, three measured probes and real Jolt hull queries.
## -- timing compares complete press + wear + hull update on alternating cars.
const Body := preload("res://addons/anka_world/vehicles/free_chassis.gd")
const SECTIONS := "res://addons/anka_world/vehicles/sections.gd"
const CAR := "res://assets/cars/model_y"
const OTHER := "res://assets/cars/volvo_s90"
const WALL := .5 * 2163.5 * 15.73 * 15.73
const NOSE := Vector3(0.,.50,-2.40)
var failed := false


func _initialize() -> void: run.call_deferred()


func check(ok: bool, msg: String) -> void:
	if ok: return
	failed = true
	push_error(msg)


func run() -> void:
	if not ResourceLoader.exists(SECTIONS):
		check(false,"No yielding frame sections")
		quit(1)
		return
	if "timing" in OS.get_cmdline_user_args():
		timing()
		quit(int(failed))
		return
	invented()
	measured()
	await geometry()
	if not failed: print("ANKA SECTIONS12 OK")
	quit(int(failed))


func invented() -> void:
	var form := {"from":Vector3(-1.,0.,-2.), "size":Vector3(2.,1.4,4.)}
	var frame = load(SECTIONS).new(form)
	var hit := Vector3(-.65,.74,-2.)
	var mirror := Vector3(.65,.74,-2.)
	var paid: float = frame.absorb(hit,Vector3.BACK,.25,110e3)
	var near: Vector3 = frame.offset(hit)
	var far: Vector3 = frame.offset(mirror)
	var twist: float = frame.twist
	check(absf(paid-27500.)<.01 and frame.cabin==0. and frame.rear==0., "Isolated nose load reached another member")
	check(near.z>far.z*3. and twist<-.005,"Missing offset load or torsion")
	frame.clear()
	frame.absorb(mirror,Vector3.BACK,.25,110e3)
	check(frame.offset(mirror).distance_to(near)<1.e-5 and absf(frame.twist+twist)<1.e-5,"Asymmetric rail response")
	frame.clear()
	frame.absorb(hit,Vector3.BACK,.25,550e3)
	var once := frame.state() as Dictionary
	check(frame.cabin>.015 and frame.rear==0.,"Cabin remained rigid after rail yielded")
	frame.clear()
	for i in 5: frame.absorb(hit,Vector3.BACK,.25,110e3)
	check(frame.state().near.distance_to(once.near)<1.e-6,"Substeps changed the residual cell shape")
	for i in 6: check(absf(frame.state().axial[i]-once.axial[i])<1.e-6,"Substeps changed the axial work")
	# Independently integrate the six forces. This catches duplicate energy
	# at the point where an end and centre member begin moving together.
	var integral := 0.
	for i in [0,1,4,5]:
		var d: float = once.axial[i]
		integral += (145000.*d+.5*2370000.*d*d) if i<2 else (435000.*d+.5*4610000.*d*d)
	check(absf(integral-frame.work)<.01, "Work spent twice across end and cabin")
	frame.absorb(hit,Vector3.BACK,.25,1.e7)
	check(frame.absorb(hit,Vector3.BACK,.25,1.e7)<.01, "Saturated rails consumed more work")
	frame.clear()
	var angled := Vector3.RIGHT + Vector3.BACK
	paid = frame.absorb(hit,angled,.25,25e3)
	check(absf(paid-4625.)<.01 and frame.offset(hit).x>0. and frame.offset(hit).z>0., "Diagonal load used full energy twice")
	frame.clear()
	frame.absorb(Vector3(-1.,.5,0.),Vector3.RIGHT,.25,35e3)
	check(frame.cabin>.02 and frame.front==0. and frame.rear==0., "Central side blow pushed both ends")
	frame.clear()
	frame.floor_load(Vector4(.08,.01,0.,0.))
	check(frame.twist<-.03 and frame.work==0. and frame.offset(hit).y>0., "Lost floor twist or repeated vertical work")


func specimen(folder: String, enabled := true):
	var w = Body.Car.Wreck.new(folder)
	w.continuous_front = true
	w.fold_corners = true
	w.sheet_metal = true
	if enabled: w.enable_sections()
	return w


# Same six stations as tests/anka_wrecks.gd, NHTSA 11288. Sample
# total displacement, including the skin above its load-bearing members.
func mean_front(w, expected := []) -> float:
	var total := 0.
	var station := 0
	for x in [-.695,-.417,-.139,.139,.417,.695]:
		var i := clampi(roundi((x-w.form.from.x)/w.form.step.x),0,w.form.many.x-1)
		var deep := INF
		for j in range(1,4): deep=minf(deep,w.form.near[0][i+j*w.form.many.x])
		var v: float = w.at(Vector3(x,.5,w.form.from.z+deep)).z
		if expected: check(absf(v-expected[station])<.08, "Front station %d measured %.3f m" % [station+1,v])
		station += 1
		total += v*(.5 if absf(x)>.65 else 1.)
	return total/5.


func measured() -> void:
	var stock = specimen(CAR,false)
	check(not stock.sections,"Changed default vehicle")
	var w = specimen(CAR)
	var got := {"broke":[],"flat":[]}
	w.press(NOSE,Vector3.BACK,WALL,{},got)
	var avg := mean_front(w,[.345,.420,.425,.415,.421,.380])
	var wheels: float = .5*(w.wheel("wheel-fl").z+w.wheel("wheel-fr").z)
	check(absf(avg-.409)<.04 and absf(wheels-.095)<.035,"Reference wall or wheel displacement changed")
	check(not "tempered" in got.broke and not "laminated" in got.broke, "Reference wall broke the glass")
	w.heal()
	check(w.whole() and w.sections.cabin==0. and w.sections.front==0. and w.sections.work==0., "Repair retained frame damage")
	# Match the residual panel hardening on a separate panel-only wreck.
	# Identical column displacements require exactly 75% of the plastic work.
	var law: Array = stock.form.crush.get("front",Body.Car.Wreck.CRUSH.front)
	stock.form = stock.form.duplicate(true)
	stock.form.crush["front"] = [law[0],law[1]*1.5]
	stock.press(NOSE,Vector3.BACK,.75*WALL,{"plastic":true})
	w.press(NOSE,Vector3.BACK,WALL,{"plastic":true})
	check(w._k[0]==stock._k[0] and absf(w.sections.work-.25*WALL)<.01,"Incorrect work deducted from local panels")
	w.heal()
	w.press(NOSE,Vector3.BACK,480e3)
	check(w.cracks and w.sections.cabin>.01 and mean_front(w)>avg, "Deeper wall strike did not break through to cell")
	w.heal()
	w.press(Vector3(-1.,.60,-.35),Vector3.RIGHT,27e3,{"wide":.84,"low":.33,"high":.84})
	var door: float = w.at(Vector3(-.95,.71,-.35)).x
	var sill: float = w.at(Vector3(-.95,.993,-.35)).x
	check(absf(door-.194)<.04 and absf(sill-.107)<.05 and w.at(Vector3(.9,.7,-.35)).length()<.01,"Side probe lost localization")
	w.heal()
	w.press(Vector3(0.,.50,2.4),Vector3.FORWARD,83e3)
	var tail: float = -w.at(Vector3(0.,.60,w.form.from.z+w.form.size.z-.1)).z
	check(absf(tail-.16)<.025 and w.sections.rear>.025 and w.sections.front==0., "Rear load missed its member")
	print("Reference m mean ",avg," wheel ",wheels," door ",door," sill ",sill," tail ",tail)
	w.heal()
	w.press(NOSE,Vector3.BACK,4.e3)
	w.press(NOSE,Vector3.BACK,28.e3,{"skin":true})
	w.press(Vector3(0.,1.5,0.),Vector3.DOWN,28.e3)
	check(w.sections.work==0., "Elastic, sheet or roof hit spent work on the longitudinal frame")


func rig(folder: String, x: float, enabled: bool) -> Body:
	var car := Body.Car.new()
	root.add_child(car)
	car.open(folder,{"throws":false,"probe":false})
	car.wear(specimen(folder,enabled))
	car.position.x = x
	var shell := Body.new()
	shell.freeze = true
	shell.adaptive = true
	shell.weighted = true
	shell.dynamics6 = true
	shell.collision_layer = 2
	shell.collision_mask = 8
	root.add_child(shell)
	shell.take(car,Vector3.ZERO,2040.)
	shell.skin.reuse = true
	return shell


func probe(body: Body, at: Vector3, outward: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(body.to_global(at+outward*4.),body.to_global(at),2)
	var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.get("collider")!=body:
		check(false,"No Jolt surface for deformed body")
		return at
	return body.to_local(hit.position)


func geometry() -> void:
	var shell := rig(OTHER,0.,true)
	var body = shell.car.wreck
	for i in 3: await physics_frame
	var p := Vector3(.0,.52,0.)
	var first := probe(shell,p,Vector3.FORWARD)
	var under := Vector3(-.4,.52,-1.48)
	var base := probe(shell,under,Vector3.DOWN)
	var patch := {"wide":.51,"plastic":true,"batch":true}
	body.press(Vector3(-.36,.77,-2.5),Vector3.BACK,205e3,patch)
	body.press(Vector3(.56,.34,2.5),Vector3.FORWARD,92e3,patch)
	body.bend_rails(Vector4(.06,.012,0.,.01))
	body.flush_batch()
	for i in 4: await physics_frame
	var dent := probe(shell,p,Vector3.FORWARD).z-first.z
	var up := probe(shell,under,Vector3.DOWN).y-base.y
	var floor_bend: float = body.sections.offset(under).y
	print("Jolt gap ",dent," raised ",up," sampled ",floor_bend)
	check(dent>.13 and up>.014 and absf(up-floor_bend)<.04,"Collision hull missed the structural field")
	check(shell.skin.revisions==1 and shell.skin.cells.size()<=54,"Duplicate or excessive hull rebuild")
	check(body.sections.front>.04 and body.sections.rear>.04, "Batched loads dropped one section")
	var field: PackedFloat32Array = body._field.duplicate()
	var saved := var_to_bytes(body.state())
	var angle: float = body.sections.twist
	body.heal()
	body.restore(bytes_to_var(saved))
	check(body._field==field and body.sections.twist==angle,"Residual section lost on restore")
	var legacy: Dictionary = bytes_to_var(saved)
	legacy.erase("sections")
	body.restore(legacy)
	check(body.sections.work==0. and body.sections.front>0. and body.rails.x>.05,"Old save lost vertical rail bend")
	body.heal()
	for i in 3: await physics_frame
	check(not shell.skin.active and probe(shell,p,Vector3.FORWARD).distance_to(first)<.002,"Repair left a displaced hull")


func timing() -> void:
	var cars := [rig(CAR,0.,false),rig(CAR,9.,true)]
	var samples := [[],[]]
	for n in 27:
		for i in 2:
			var j := (n+i)%2
			var car: Body = cars[j]
			var w := car.car.wreck
			w.heal()
			car.skin.update()
			var start := Time.get_ticks_usec()
			w.press(Vector3(-.36,.77,-2.5),Vector3.BACK,205e3,{"wide":.51,"plastic":true})
			car.skin.update()
			if n>=4: samples[j].append(Time.get_ticks_usec()-start)
	for j in 2:
		samples[j].sort()
		print("Sections ",j," press+skin us min/median/max ",[samples[j][0],samples[j][11],samples[j][-1]])
