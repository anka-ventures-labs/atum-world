extends RefCounted
## A seated passenger with their pelvis on the cushion. Two effective masses
## move in the horizontal plane relative to the seat. X forward, Y left,
## metres and seconds. The returned coordinates are angles for the rig.
## Masses, spring rates, belt take-up and stops are game estimates.
## A belt with a load limiter is recorded in NCAP 11288, p. 19.
const TRUNK_KG := 27.
const HEAD_KG := 4.5
const STOP := Vector2(.108,.088) # usable shoulder travel, forward and sideways
const BACK := -.019
const NECK_MIN := Vector2(-.034,-.055)
const NECK_MAX := Vector2(.070,.055)
const SUBSTEP := 1./240.
var slack := .024 # free webbing, m
var limit := 5200. # estimated maximum shoulder belt load, N
var tension := 0. # peak belt load of this tick, N
var chest := Vector2.ZERO
var skull := Vector2.ZERO
var chest_rate := Vector2.ZERO
var skull_rate := Vector2.ZERO
var torso := Vector2.ZERO # forward pitch and left roll in radians
var head := Vector2.ZERO # relative to torso
var _spine: float
var _neck: float
var _ratio: float

func _init(spine_m := .365, neck_m := .17) -> void:
	assert(spine_m>0. and neck_m>0.)
	_spine = spine_m
	_neck = neck_m
	_ratio = (_spine+_neck)/_spine

## Input is the change in seat velocity in local car axes, including the
## rotational motion at the seat. Spread it across the observed interval.
func advance(delta_v: Vector3, dt: float) -> void:
	if dt <= 0.: return
	tension = 0.
	var steps := maxi(1,ceili(dt/SUBSTEP-1e-6))
	var h := dt/steps
	var inertia := Vector2(delta_v.z,delta_v.x)/dt
	for i in steps:
		var relative := skull-chest*_ratio
		var rate := skull_rate-chest_rate*_ratio
		var neck := -relative*2250.-rate*126.
		var support := -chest*Vector2(4250.,8000.)-chest_rate*Vector2(405.,480.)
		# Webbing can pull but cannot push. Once paid out, the belt
		# progressively takes the load until the limiter starts slipping.
		var stretch := maxf(0.,chest.x-slack)
		if stretch>0.:
			var belt := clampf(stretch*(36000.+360000.*stretch)+chest_rate.x*730.,0.,limit)
			tension = maxf(tension,belt)
			support.x -= belt
		# The seat takes rearward loads even with the belt slack.
		if chest.x<0.: support.x -= chest.x*90000.+minf(0.,chest_rate.x)*1250.
		# The neck reaction at shoulder height includes its lever arm.
		chest_rate += h*(inertia+(support-neck*_ratio)/TRUNK_KG)
		skull_rate += h*(inertia+neck/HEAD_KG)
		var free := chest+chest_rate*h
		chest = free.clamp(Vector2(BACK,-STOP.y),STOP)
		for axis in 2:
			if chest[axis]!=free[axis]: chest_rate[axis]=0.
		# Cervical travel relative to the moving shoulders and clearance
		# to the head restraint, both in the same local frame.
		var want := skull+skull_rate*h
		skull = want.clamp(chest*_ratio+NECK_MIN,chest*_ratio+NECK_MAX)
		for axis in 2:
			if skull[axis]!=want[axis]: skull_rate[axis]=chest_rate[axis]*_ratio
		if skull.x<-.04:
			skull.x=-.04
			skull_rate.x=maxf(0.,skull_rate.x)
	torso = chest/_spine
	head = (skull-chest*_ratio)/_neck
