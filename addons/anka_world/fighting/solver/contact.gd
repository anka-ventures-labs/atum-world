extends RefCounted
## Turns one pose of goals (stance.gd) into joints: two bones for each limb at the lengths they have, the hips over
## feet that can reach the ground where it is, a knuckle on the place it was sent to. What a limb did last tick is
## carried in the world, so that a change of facing between two ticks bends no elbow the other way.
##
## Works on the virtual body of rig.gd, in the space of the figure and in reference metres. `flow` is the solver: its
## `world` is the figure in the world with the size of the body in it, `inverse` the way back, `turned` the same without
## size. Nothing here reads or writes a Skeleton3D, and nothing is made after setup().
##
## A shoe that stands is held at one place in the world, its anchor, with the ground as high as it is under that shoe.
## `serial` counts every time a shoe was given a new anchor, `planted` says whether it is held now, `support_on`
## whether it stands on its heel or on its ball alone, and `short` how often a leg could not reach its anchor.
const Rig := preload("rig.gd")
const Joint := preload("joints.gd")
const Haft := preload("haft.gd")
const Steps := preload("steps.gd")
const Clearance := preload("clearance.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const FLAT := Vector3(1, 0, 1)
const BASE := 0
const TRUNK := 1
const FACE := 2
const FOOT := 3
const ATTITUDE := 5
const HEEL := 0
const BALL := 1
## Reference metres that the hips may come down so that a shoe on lower ground is reached, and up for one on higher.
const DROP_MOST := .2
const RISE_MOST := .1
## Forms whose raised foot travels with the body, and those that swing round and keep the elbow where it is.
const _CARRIED_SET := {"axe_kick": true, "flying": true, "switch_knee": true, "flying_side": true, "tornado": true}
const _ROUND_SET := {"backfist": true, "folding_arm": true, "hook": true, "short_hook": true, "turn_left": true, "turn_right": true}

var rig: Rig
var mounts: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var slide_along := .35
var haft := Haft.new()
var gait := Steps.new()
var clearance := Clearance.new()
var shoes: Array[Vector3] = [Vector3.INF, Vector3.INF]
var planted_ball := Vector3.INF
var hips := Vector3.INF
var velocity := Vector3.ZERO
var previous := Vector3.INF
var since := 0.
var action := ""
var take := -1
var basis := Basis.IDENTITY
var goal_error: Array[float] = [0., 0.]
var locked_slot: Array[Vector3] = [Vector3.INF, Vector3.INF]
var strength := .0
var commit := false
var grounded_limb := false
var lifting_off := false
var actual_contact := .0
var track_motion := Vector3.ZERO
var roll_history: Array[float] = [.0, .0]
## The line of something carried in peace, in the world, for the first pose that takes it over.
var handed := Vector3.ZERO
var handed_slide := .35

var anchor: Array[Vector3] = [Vector3.INF, Vector3.INF]
var planted: Array[bool] = [false, false]
var serial := PackedInt32Array([0, 0])
var support_on := PackedInt32Array([HEEL, HEEL])
var floor_under := PackedFloat32Array([0., 0.])
var short := 0
## Reference metres that the hips are lower, or higher when negative, than the pose has them, for the ground.
var sunk := 0.

var _point: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _point_has: Array[bool] = [false, false]
var _spin: Array[Basis] = []
var _spin_has := PackedByteArray()
var _poles: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _rays: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _carried := PackedByteArray([0, 0, 0, 0])
var _sole: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _heel: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _pivot: Array[bool] = [false, false]
var _neutral: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _measure


func setup(on: Rig, measure) -> void:
	rig = on
	_measure = measure
	_spin.resize(7)
	_spin_has.resize(7)
	for i in 7: _spin[i] = Basis.IDENTITY
	for i in 2:
		# A hand at ease is a little cocked. Written for the reference hand, turned into this one.
		var to: Basis = measure.from_written[i]
		_neutral[i] = to * (Basis(Z, (1. if i else -1.) * .11) * Basis(X, .084)) * to.transposed()
	forget()


func resume() -> void:
	previous = Vector3.INF
	take = -1


## Forgets everything that was carried from the tick before: after a jump in place, a long wait, a new fight.
func forget() -> void:
	_point_has[0] = false
	_point_has[1] = false
	_spin_has.fill(0)
	_carried.fill(0)
	gait.clear()
	haft.clear()
	roll_history[0] = .0
	roll_history[1] = .0
	hips = Vector3.INF
	velocity = Vector3.ZERO
	sunk = 0.
	for i in 2:
		shoes[i] = Vector3.INF
		anchor[i] = Vector3.INF
		planted[i] = false


func at(i: int) -> Vector3: return rig.at(i)


## The knuckle of the middle finger of a hand, in the world, as the virtual body has it.
func knuckle(world: Transform3D, side: int) -> Vector3:
	var wrist := Rig.arm(side, Rig.HAND)
	return world * (rig.at(wrist) + rig.basis(wrist) * (_measure.knuckle[side] as Vector3))


func frame(dir: Vector3, up: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(up)
	if x.length_squared() < 1e-7: x = y.cross(X if absf(y.x) < .8 else Y)
	x = x.normalized()
	return Basis(x, y, x.cross(y))


# Two bones from `a` through `b` to `c`, with `c` put on `goal`. `tip` is added to the second bone: the knuckle of a
# fist lies on from the wrist, and it is the knuckle that has to arrive. `floor` is the height of the ground for a limb
# that rests on it. Returns how the second bone is turned.
func chain(slot: int, a: int, b: int, c: int, goal: Vector3, hint: Vector3, arm: bool, dt: float, hook := Vector3.ZERO, axis2 := Vector3.ZERO, grip := .0, tip := Vector3.ZERO, ground := .0) -> Basis:
	var root := rig.at(a)
	var v: Vector3 = rig.v[b]
	var w: Vector3 = rig.v[c] + tip
	# For an elbow or a knee that strikes, the middle joint is placed and the end follows from it. Nothing is stretched.
	if grip > .001 and hook != Vector3.ZERO:
		var upper: Vector3 = (hook - root).normalized()
		if upper.is_zero_approx(): upper = Z
		var middle := root + upper * v.length()
		var lower: Vector3 = axis2.normalized() if axis2 != Vector3.ZERO else (goal - middle).normalized()
		var swing := lower.slide(upper)
		if swing.length_squared() < .00001: swing = Y.slide(upper) if absf(upper.y) < .9 else X.slide(upper)
		var along := clampf(upper.dot(lower), -.814, .97)
		lower = upper * along + swing.normalized() * sqrt(maxf(0., 1. - along * along))
		goal = goal.lerp(middle + lower * w.length(), grip)
		hint = hint.lerp(upper * 1.47, grip)
	var ray := goal - root
	if ray.length_squared() < .0001: ray = Vector3.DOWN * .064
	var axis := ray.normalized()
	var len1 := v.length()
	var len2 := w.length()
	var distance := clampf(ray.length(), Joint.minimum(len1, len2, arm), len1 + len2 - .0015)
	if grounded_limb:
		var height := maxf((.076 if arm else .097) + ground, goal.y)
		var y := clampf((height - root.y) / distance, -.999, .999)
		if axis.y < y:
			var flat := axis * FLAT
			axis = flat.normalized() * sqrt(1. - y * y) + Y * y
	# The plane of the bend is carried along the swing, above all when the pole that is wanted passes through the
	# line from shoulder to hand: the bare hint there can turn an elbow or a knee right round.
	var old := axis
	var pole := hint
	var carry := _carried[slot] == 1
	if carry:
		old = (basis.transposed() * _rays[slot]).normalized()
		pole = (basis.transposed() * _poles[slot]).normalized()
		if dt > 0.:
			var rate: float = (28. if arm else 23.) + 26. * haft.free + 7. * smoothstep(.19, .628, distance)
			# Before it lands the real end point takes over by and by. A hard limit up to the last tick would leave
			# the end of a fast blow stuck behind the shoulder.
			var share := smoothstep(.681, .986, maxf(actual_contact, grip))
			if grounded_limb: share = maxf(share, .52)
			var limit := dt * rate
			limit = maxf(limit, old.angle_to(axis) * share)
			if axis.dot(old) < cos(minf(limit, PI)):
				axis = Joint.around(old, axis, pole, limit)
		pole = Quaternion(old, axis) * pole
	var depth := (len1 * len1 - len2 * len2 + distance * distance) / (2. * distance)
	var side := hint.slide(axis)
	if side.length_squared() < .0001:
		side = pole if carry else (X if absf(axis.x) < .85 else Y).slide(axis)
	side = side.normalized()
	if carry:
		var angle := pole.signed_angle_to(side, axis)
		var limit := (35. if arm else 18.) + 30. * haft.free
		# A short reach cannot turn the arm across the chest in one tick. At full stretch the joint that strikes comes first.
		if grip > .01: limit += 14. * grip
		var rate := 1. - exp(-dt * (28. + 19. * strength))
		var delta := clampf(angle * rate, -dt * limit, dt * limit)
		if dt == 0.: delta = angle * grip
		side = pole.rotated(axis, delta).slide(axis).normalized()
	if arm and grip < .1:
		var reach := sqrt(maxf(.0, len1 * len1 - depth * depth))
		side = clearance.bend(side, axis, root + axis * depth, reach, root + axis * distance, dt * 27. if carry else 1.67)
	if grounded_limb:
		# A palm on the ground leaves the elbow a circle to go round. The hinge stays on the part of it over the ground.
		var up := Y.slide(axis)
		var reach := sqrt(maxf(.0, len1 * len1 - depth * depth))
		var below := (.062 if arm else .083) + ground - (root + axis * depth).y
		if side.y * reach < below and up.length_squared() > .0001:
			var height := clampf(below / maxf(.001, reach * up.length()), -1., 1.)
			var across := axis.cross(up).normalized()
			if across.dot(side) < .0: across = -across
			side = up.normalized() * height + across * sqrt(maxf(.0, 1. - height * height))
	if dt > 0. or commit or not carry:
		_poles[slot] = basis * side
		_rays[slot] = basis * axis
		_carried[slot] = 1
	var bend := axis * depth + side * sqrt(maxf(0., len1 * len1 - depth * depth))
	var ref := Vector3.FORWARD if arm else Z
	var one := frame(bend, side) * frame(v, ref).transposed()
	var two := frame(axis * distance - bend, side) * frame(w, ref).transposed()
	var parent: Basis = rig.basis(rig.parent[a])
	rig.rot(a, (parent.transposed() * one).get_rotation_quaternion())
	rig.rot(b, (one.transposed() * two).get_rotation_quaternion())
	return two


# The far joints of the fingers roll into the palm. Something held wants a round grip instead, and the little finger
# closes first.
func curl(s: int, f: float, handle := false, pinch := .0) -> void:
	if rig.lacks_fingers[s]: return
	var fold: Vector3 = _measure.fold[s]
	var press := smoothstep(.561, .956, f) if not handle else .0
	for digit in range(1, 5):
		var clench := clampf(f + (.31 - .306 * pinch) * (digit - 2.5) * f * (1. - f), .0, 1.)
		var knuckle_ := 1.18 * clench + (.359 - .096 * float(digit == 4)) * press
		var middle := 1.36 * clench + (.353 + .061 * float(digit == 1)) * press
		var tip := .77 * clench + (.37 + .144 * float(digit == 1)) * press
		rig.rot(Rig.finger(s, digit), Quaternion(fold, knuckle_))
		rig.rot(Rig.finger(s, digit, 1), Quaternion(fold, middle))
		rig.rot(Rig.finger(s, digit, 2), Quaternion(fold, tip))
	var thumb := Quaternion(fold, .36 * f)
	for j in 3: rig.rot(Rig.finger(s, 0, j), thumb)


func change(i: int, goal: Vector3, weight: float, world: Transform3D, inv: Transform3D, dt: float) -> Vector3:
	var point := world * goal
	if _point_has[i]: point = (_point[i] + track_motion).lerp(point, weight)
	if dt > 0. or commit:
		_point[i] = point
		_point_has[i] = true
	return inv * point


func spin(key: int, goal: Basis, weight: float, dt: float) -> Basis:
	var facing: Basis = basis * goal
	if _spin_has[key]: facing = _spin[key].slerp(facing, weight)
	if dt > 0. or commit:
		_spin[key] = facing.orthonormalized()
		_spin_has[key] = 1
	return basis.transposed() * facing


# An edge that cuts passes along the near cheek and not through the middle of the head.
func edge_line(centre: Vector3, mark: Vector3, slice: float) -> Vector3:
	var aim: Vector3 = (mark - centre).normalized()
	if slice == .0: return aim
	var tangent := Vector3(slice, .425, .0).slide(aim).normalized()
	var offset := asin(minf(.816, .109 / maxf(.01, centre.distance_to(mark))))
	return aim * cos(offset) + tangent * sin(offset)


func collar(s: int, chest: Basis, goal: Vector3, pull: float, lock: float) -> void:
	var clav := Rig.arm(s)
	var rest_axis: Vector3 = rig.v[Rig.arm(s, Rig.UPPER)]
	# Without a collarbone, or with one that ends in the shoulder it starts from, the shoulder stays where it is.
	if rig.lacks_collar[s] or rest_axis.length_squared() < .0001: return
	var side := 1. if s == 1 else -1.
	var shrug := clampf((goal.y - (float(_measure.shoulders) - .048)) * .58, -.15, .23)
	var axis := (chest.transposed() * (goal - rig.at(clav))).normalized()
	var slide := Quaternion(rest_axis.normalized(), axis)
	var amount := clampf((goal - rig.at(clav)).length() - .524 * float(_measure.arm_k), .0, .19)
	rig.rot(clav, Quaternion(Z, side * (shrug + .068 * pull)) * Quaternion.IDENTITY.slerp(slide, minf(.44, amount * 1.7 + .134 * pull + .068 * lock)))


# Reach is found through the step and the shift of the weight: a second pass with the collarbone and the spine as
# they really are after the turn. `low` and `high` are how far down and up the hips may be.
func body_shift(p, chest: Basis, local: Vector3, k: float, low: float, high: float) -> Vector3:
	if p.attacking < 0 or k <= .001: return local
	var i: int = p.attacking
	var upper := Rig.arm(i, Rig.UPPER)
	var delta := Vector3.ZERO
	collar(i, chest, p.hand[i], p.reach[i], p.locked)
	if p.ram != Vector3.INF:
		delta = ((p.ram as Vector3) - rig.at(upper)).limit_length(.245)
	elif p.extension > 0.:
		var point: Vector3 = p.knuckle[i]
		if point == Vector3.INF: point = (p.striking_palm[i] as Vector3) - Vector3.UP * .05
		if point == Vector3.INF: return local
		var ray := point - rig.at(upper)
		var k_arm: float = _measure.arm_k
		var preferred: float = clampf(p.extension, .38 * k_arm, .645 * k_arm)
		var plane := ray * FLAT
		var radius := sqrt(maxf(.022, preferred * preferred - ray.y * ray.y))
		delta = plane.normalized() * clampf(plane.length() - radius, -.15, .17)
		delta.x *= .4
	else: return local
	delta *= k
	local += delta
	local.y = clampf(local.y, low, high)
	rig.put_hips(local)
	return local


func _hand(i: int) -> Transform3D:
	var wrist := Rig.arm(i, Rig.HAND)
	var turned: Basis = rig.basis(wrist)
	return Transform3D(turned * (_measure.own[i] as Basis), rig.at(wrist) + turned * (_measure.hollow[i] as Vector3))


# The ground under a shoe, in the world: under the ankle, or under the ball when that stands higher, as on the edge of
# a step. Says in support_on which of the two carries it.
func _floor(flow, i: int, sole: Vector3, shoe: Basis) -> float:
	var under: float = flow.ground(sole)
	var ball: Vector3 = rig.v[Rig.leg(i, Rig.TOE)]
	var ahead: Vector3 = sole + (flow.world.basis as Basis) * (shoe * Vector3(ball.x, 0., ball.z))
	var front: float = flow.ground(ahead)
	support_on[i] = BALL if front > under + .02 else HEEL
	return maxf(under, front)


func pose(flow, p, dt: float, phase_hit: float) -> void:
	var m = _measure
	grounded_limb = p.on_floor
	actual_contact = p.contact
	var world: Transform3D = flow.world
	var inv: Transform3D = flow.inverse
	var scale: float = flow.scale
	basis = flow.turned
	track_motion = Vector3.ZERO
	if previous.is_finite() and previous.distance_to(world.origin) < .7 and dt > 0.:
		track_motion = ((world.origin - previous) * FLAT) * (.884 * (1. - p.locked))
	if not previous.is_finite() or previous.distance_to(world.origin) > 1.2 or dt > .17:
		forget()
		# A body that is taken over from a clip keeps its shoes where that had them, and steps from there.
		if flow.takes_over:
			for i in 2: shoes[i] = flow.limb(Rig.leg(i, Rig.FOOT))
	var armed: bool = flow.held != Haft.NONE
	if handed != Vector3.ZERO:
		# The guard takes what is carried from where it is seen.
		haft.seen = handed
		haft.last = handed
		haft.held = flow.held
		haft.travel = handed_slide
		handed = Vector3.ZERO
	gait.prepare(flow, world, p, dt)
	var stepping: bool = gait.footfall(flow, p)
	var bound: bool = gait.striding(flow)
	if bound: gait.bound(flow, p)
	if action != flow.action or take != flow.count:
		take = flow.count
		locked_slot[0] = shoes[0]
		locked_slot[1] = shoes[1]
		planted_ball = Vector3.INF
		# A hand starts from where the wrist is drawn. The blow before it may have ended on a palm or a knuckle.
		for s in 2:
			_point[s] = flow.limb(Rig.arm(s, Rig.HAND))
			_point_has[s] = true
		hips = flow.limb(Rig.PELVIS)
		lifting_off = flow.lead and previous.is_finite() and hips.y - world.origin.y < .472 * scale and not p.on_floor
		action = flow.action
		since = 0.
	since += dt
	var match_pose := maxf(phase_hit, p.locked * .87)
	var pace := lerpf(18., 37., smoothstep(.0, .15, since))
	var whirl: float = flow.whirl
	pace = lerpf(pace, 88., whirl)
	haft.free = whirl
	if lifting_off:
		pace = lerpf(3.6, pace, smoothstep(.0, .126, since))
	var blend := lerpf(1. - exp(-dt * pace), 1., match_pose)
	var guide: float = phase_hit if p.blade_goal != Vector3.INF or p.form == "shaft" else .0
	var gripping := haft.support(p, dt, guide)
	if dt == 0.: blend = 1.
	strength = match_pose
	commit = dt == 0. and strength > .99
	# Legs that drive and hips that shift have to be there before the fist.
	var root_blend := lerpf(blend, 1., maxf(p.tense * .604, phase_hit))
	var pelvis := spin(BASE, p.pelvis, root_blend, dt)
	var chest := spin(TRUNK, p.chest, root_blend, dt)
	var head := spin(FACE, p.look, blend, dt)
	var point: Vector3 = world * (p.hip as Vector3)
	if hips != Vector3.INF and dt > 0.:
		var went: Vector3 = (world.origin - previous) * FLAT if previous.is_finite() else Vector3.ZERO
		var stride: float = smoothstep(.031, .146, went.length())
		var lead := hips + velocity * dt * .41
		lead += ((went - velocity * dt * .41) * FLAT) * stride
		# While a foot crosses, the hips ride with it.
		var travel := .0
		if stepping:
			travel = smoothstep(.07, .539, flow.phase()) * .887
		var carry := maxf(blend, travel)
		point += ((lead - point) * (1. - carry)).limit_length(.445)
		velocity = velocity.lerp(((point - hips) / dt).limit_length(6.), 1. - exp(-dt * 26.))
	if dt > 0.:
		hips = point
		previous = world.origin
	var local := inv * point
	var low: float = float(m.hips) - (.895 - .532) * float(m.leg_k)
	var high: float = float(m.hips) - (.895 - .849) * float(m.leg_k)
	# Where each shoe goes in the world, before the hips are settled: the hips have to suit the shoes.
	var standing: bool = not p.moving
	if standing:
		for i in 2: _place_sole(flow, p, i, dt, phase_hit, blend, whirl, bound, stepping)
	local.y -= sunk
	rig.put_hips(local)
	rig.rot(Rig.PELVIS, pelvis.get_rotation_quaternion())
	var trunk := Quaternion.IDENTITY.slerp((pelvis.transposed() * chest).get_rotation_quaternion(), 1. / 3.)
	rig.rot(Rig.SPINE, trunk)
	rig.rot(Rig.SPINE1, trunk)
	rig.rot(Rig.SPINE2, trunk)
	var neck := (chest.transposed() * head).get_rotation_quaternion()
	rig.rot(Rig.NECK, Quaternion.IDENTITY.slerp(neck, .48))
	rig.rot(Rig.HEAD, Quaternion.IDENTITY.slerp(neck, .52))
	local = body_shift(p, chest, local, phase_hit, low - sunk, high - sunk)
	if standing: local = _settle(p, local, inv, dt)
	if dt > 0. or commit: hips = world * local
	clearance.measure(local, rig.at(Rig.NECK), rig.at(Rig.HEAD) + head * Vector3(.0, .089, .037), chest)
	for i in 2:
		var sign_x := 1. if i else -1.
		if standing: _leg(flow, p, i, dt, blend, phase_hit, inv)
		if dt > 0. or commit: shoes[i] = world * rig.at(Rig.leg(i, Rig.FOOT))
		if standing and planted[i] and shoes[i].distance_to(anchor[i]) > .004:
			# The leg did not reach where the shoe was held. It stands where it could, and that is said.
			short += 1
			serial[i] += 1
			anchor[i] = shoes[i]
		var upper := Rig.arm(i, Rig.UPPER)
		var fore := Rig.arm(i, Rig.FORE)
		var wrist := Rig.arm(i, Rig.HAND)
		if i == 1 and p.foregrip:
			# The front hand reaches for the shaft that the rear hand really holds, and slides along it when the
			# elbow runs out of room.
			var grip: Transform3D = _hand(0)
			var line: Vector3 = mounts[0]
			var offset := rig.at(Rig.arm(1, Rig.UPPER)) - grip.origin
			var perp := offset.slide(line)
			var span := sqrt(maxf(.001, .549 * .549 - perp.length_squared()))
			var slide := clampf(line.dot(offset) + span, .265, .586)
			p.hand[1] = grip.origin + line * slide
			p.grip_dir[1] = line
		var brace: bool = p.foregrip and i == 1
		var carry := lerpf(blend, 1., gripping) if brace else blend
		if p.releasing == i and dt > 0.:
			carry = lerpf(1. - exp(-dt * 20.), 1., phase_hit)
		if armed and i == 0 and p.form == "spin":
			carry = maxf(carry, 1. - exp(-dt * 55.))
		var goal := change(i, p.hand[i], carry, world, inv, dt)
		var reserved: float = p.locked
		if i == p.attacking: reserved = maxf(reserved, p.contact)
		if p.foregrip or grounded_limb: reserved = 1.
		goal = clearance.wrist(goal, sign_x, 1. - reserved)
		var fist: bool = p.knuckle[i] != Vector3.INF
		var push: bool = p.striking_palm[i] != Vector3.INF
		var pull: float = p.reach[i]
		collar(i, chest, goal, pull, p.locked)
		var along: Vector3 = rig.v[wrist].normalized()
		var tip := along * (.084 * gripping) if brace else Vector3.ZERO
		var impact: float = p.contact
		var twist := Basis(along, -float(p.glove[i]) * sign_x)
		if fist:
			# The knuckle lies on from the wrist, turned with the fist. It is the knuckle that is sent to the place.
			tip = (twist * (m.knuckle[i] as Vector3)) * impact
			goal = goal.lerp((p.knuckle[i] as Vector3) + (p.carry[i] as Vector3), impact)
		if push:
			goal = goal.lerp((p.striking_palm[i] as Vector3) + Vector3(sign_x * .006, -.065, -.036) + (p.carry[i] as Vector3), impact)
		# Somebody who steps carries the loaded hand ahead of the shoulder. Behind it a straight blow folds across
		# the ribs and turns the elbow over at the last.
		if (fist or push) and not _ROUND_SET.has(p.form):
			var socket := rig.at(upper)
			var reach := goal - socket
			var outside := 1. - smoothstep(.36, .95, impact)
			var gap := float(.142 if push else .121)
			if lifting_off: gap *= smoothstep(.019, .119, since)
			reach.z = maxf(reach.z, gap * outside)
			var amount := maxf(.0, .223 - reach.length())
			goal = socket + reach + Vector3(sign_x * .133, .0, .99) * amount * outside
		var lower := chain(i, upper, fore, wrist, goal, p.elbow[i], true, dt, p.arm_goal[i], p.wrist_axis[i], p.wrist_strength[i], tip, (floor_under[i] - world.origin.y) / scale)
		goal_error[i] = goal.distance_to(rig.at(wrist) + lower * tip)
		var adjust: Basis = _neutral[i]
		var dir: Vector3 = p.palm[i]
		var own: Basis = m.own[i]
		if dir.length_squared() > .01:
			var normal := lower * (own.x * -sign_x)
			var swing := Quaternion(normal, dir.normalized())
			var amount_palm := minf(1., 1.28 / maxf(.001, swing.get_angle())) * minf(1., dir.length())
			adjust = lower.transposed() * Basis(Quaternion.IDENTITY.slerp(swing, amount_palm)) * lower
		adjust *= twist.transposed()
		if fist:
			adjust = adjust.orthonormalized().slerp(twist, impact)
		elif push:
			# Fingers up, the heel of the hand through the other.
			var out := Vector3(-sign_x * .16, .08, .982).normalized()
			var side: Vector3 = -sign_x * out
			var fingers := Y.slide(side).normalized()
			var flat := Basis(side, fingers.cross(side), fingers)
			adjust = adjust.orthonormalized().slerp((lower.transposed() * flat * own.transposed()).orthonormalized(), impact)
		var blade: Vector3 = p.grip_dir[i]
		mounts[i] = Vector3.ZERO
		if blade.length_squared() > .001:
			var line := blade.normalized()
			if i == p.attacking and p.blade_goal != Vector3.INF:
				var centre := rig.at(wrist) + Joint.hold(lower, own, line) * (m.hollow[i] as Vector3)
				var toward := edge_line(centre, p.blade_goal, p.slice)
				line = line.lerp(toward, phase_hit * phase_hit).normalized()
			if i == 0 and armed and p.form != "twin":
				var centre: Vector3 = rig.at(wrist) + Joint.hold(lower, own, line) * (m.hollow[i] as Vector3)
				line = haft.solve(flow, p, centre, line, dt, phase_hit if (p.blade_goal != Vector3.INF and p.attacking == 0) or p.form == "shaft" else .0)
			adjust = lower.transposed() * Joint.hold(lower, own, line, brace)
			mounts[i] = line
		var wanted := (lower * adjust).orthonormalized()
		var aim: Vector3 = p.fingers[i]
		if aim.length_squared() > .0001 and blade == Vector3.ZERO:
			# A pinch stays on the outside of what it holds as the elbow folds back.
			var out := aim.normalized()
			var side: Vector3 = (-sign_x * dir).slide(out).normalized()
			if side.length_squared() > .01:
				var close := Basis(side, out.cross(side), out) * own.transposed()
				wanted = wanted.slerp(close.orthonormalized(), minf(1., aim.length()))
		var desired := spin(ATTITUDE + i, wanted, 1. if brace else maxf(.36, blend), dt)
		var limit := 1.133 if push else (.666 if dir.length_squared() > .01 else .544)
		var rests: float = rig.at(wrist).y - (floor_under[i] - world.origin.y) / scale
		if grounded_limb and rests < .24:
			var open := 1. - smoothstep(.118, .24, rests)
			var ahead := (lower * own).z.slide(Y).normalized()
			if ahead.length_squared() < .01: ahead = Z
			if p.post[i] != Vector3.ZERO: ahead = (p.post[i] as Vector3).slide(Y).normalized()
			var beside := sign_x * Y
			var flat := Basis(beside, ahead.cross(beside), ahead)
			desired = desired.orthonormalized().slerp((flat * own.transposed()).orthonormalized(), open)
			limit = lerpf(limit, 1.362, open)
			p.fist[i] *= 1. - open
		var palm_angle := Joint.wrist(lower, own, desired, limit)
		# What the hand turns about its own length is shared between the forearm and the wrist: a turn about the
		# line from wrist to elbow leaves every joint where it is.
		var local_delta := lower.transposed() * palm_angle
		var pronation := own.y.signed_angle_to((local_delta * own.y).slide(along), along)
		var roll := clampf(pronation * .618, -1.08, 1.08)
		# The thumb as it is seen along the arm can pass half a turn. That must not turn the forearm over in one tick.
		roll = move_toward(roll_history[i], roll, dt * (16.4 + 20. * whirl))
		if dt > 0.: roll_history[i] = roll
		var share := Basis(along, roll)
		rig.rot(fore, rig.q[fore] * share.get_rotation_quaternion())
		rig.rot(wrist, (share.transposed() * local_delta).get_rotation_quaternion())
		if mounts[i] != Vector3.ZERO and armed:
			var centre: Vector3 = _hand(i).origin
			var pole: bool = flow.held == Haft.POLE and i == 0
			var edge: bool = i == p.attacking and p.blade_goal != Vector3.INF
			var keep: float = phase_hit * phase_hit if edge else .0
			if edge and p.slice != .0 and keep > .534:
				var toward := edge_line(centre, p.blade_goal, p.slice)
				mounts[i] = mounts[i].lerp(toward, smoothstep(.534, 1., keep)).normalized()
			if i == 0:
				mounts[0] = Haft.clear_body(rig, centre, mounts[0], pole, haft.spare, keep)
				mounts[0] = haft.arc(basis, mounts[0], dt, pole, guide if pole else keep)
			elif p.form == "twin":
				mounts[1] = -Haft.clear_body(rig, centre, -mounts[1], false, .0, .0)
		curl(i, p.fist[i], blade != Vector3.ZERO, minf(1., aim.length()))
	if armed: _carry_line(flow, p, dt, phase_hit, guide, gripping, whirl)
	else:
		slide_along = haft.spare
		if dt > 0. or commit: haft.seen = Vector3.ZERO
	if dt > 0. or commit: gait.record(shoes)


# Where a shoe goes in the world this tick, and whether it is held where it stood.
func _place_sole(flow, p, i: int, dt: float, phase_hit: float, blend: float, whirl: float, bound: bool, stepping: bool) -> void:
	var m = _measure
	var world: Transform3D = flow.world
	var scale: float = flow.scale
	var sole: Vector3 = flow.foot_out(p.foot[i])
	var lifted: float = sole.y - flow.ground(sole)
	var prev: Vector3 = Vector3.INF if (stepping and i == 1) or bound else shoes[i]
	if shoes[i] != Vector3.INF and p.raised[i] and dt > 0. and phase_hit < .982 and p.locked < .07:
		# A sole that lifts lets go from where it last stood. A leg that is stretched in a kick keeps its snap.
		var carried: Vector3 = shoes[i]
		var catch := smoothstep(.22, .912, phase_hit)
		if whirl > .0 or _CARRIED_SET.has(p.form) or bound: carried += track_motion
		var distance: float = carried.distance_to(sole)
		var peak: float = dt * maxf(17.5 * whirl, 13.6 if bound else (14.25 if p.form == "axe_kick" else 9.5))
		if distance > peak:
			sole = carried.lerp(sole, lerpf(peak / distance, 1., catch))
	var pivot: bool = p.support == i and p.swivel > .001 and p.grounded and not p.raised[i] and not p.on_floor and p.locked < .01
	_heel[i] = p.toe[i]
	if pivot:
		# The ball of the foot stays on its spot and the heel goes round it. Holding the ankle instead drags the
		# toes in a wide arc and works against the knee as the hip opens.
		var ball: Vector3 = rig.v[Rig.leg(i, Rig.TOE)]
		var foot := Rig.leg(i, Rig.FOOT)
		_heel[i] = spin(FOOT + i, p.toe[i], blend, dt)
		var across := world.basis * (_heel[i] * ball)
		if not planted_ball.is_finite():
			planted_ball = world * (rig.at(foot) + rig.basis(foot) * ball)
			if shoes[i].is_finite() and _spin_has[FOOT + i]:
				planted_ball = shoes[i] + across
			if not planted_ball.is_finite() or planted_ball.distance_to(sole) > .49:
				planted_ball = sole + across
		var centre := planted_ball - across
		centre.y = flow.ground(planted_ball) + .011 * scale - across.y
		if ((centre - sole) * FLAT).length() > .391:
			planted_ball += ((sole - centre) * FLAT).limit_length(.124)
			centre.x = planted_ball.x - across.x
			centre.z = planted_ball.z - across.z
		sole = sole.lerp(centre, p.swivel)
		prev = Vector3.INF
	if not pivot and p.support == i and p.anchor > .77 and p.locked < .01 and dt > 0.:
		var place: Vector3 = locked_slot[i]
		if place != Vector3.INF and (place - sole).length() < .124:
			sole.x = place.x
			sole.z = place.z
		else: locked_slot[i] = sole
	var stands: bool = prev != Vector3.INF and p.grounded and not p.raised[i]
	var hold := false
	var slid := false
	# Sampling the very moment of a blow must not put a shoe that stands on another print.
	if stands and commit and p.locked < .05: hold = true
	if stands and dt > 0.:
		var drift := ((sole - prev) * FLAT).length()
		if drift < .067 and float(p.foot[i].y) < .122 and prev.y - flow.ground(prev) < (float(m.ankle) + .023) * scale:
			hold = true
		else:
			hold = false
			slid = true
			var to := prev.lerp(sole, lerpf(1. - exp(-dt * 18.), .95, p.locked))
			sole.x = to.x
			sole.z = to.z
			lifted = maxf(lifted, float(m.ankle) * scale) + .049 * smoothstep(.084, .32, drift)
	if hold and not pivot:
		if not planted[i] or not anchor[i].is_finite():
			# A new print: where the shoe is, flat on the ground that is under it there.
			anchor[i] = prev
			floor_under[i] = _floor(flow, i, prev, _heel[i])
			anchor[i].y = floor_under[i] + float(m.ankle) * scale
			serial[i] += 1
		planted[i] = true
		_sole[i] = anchor[i]
	else:
		planted[i] = false
		if p.grounded and not p.raised[i]:
			floor_under[i] = _floor(flow, i, sole, _heel[i])
			sole.y = floor_under[i] + maxf(lifted, (float(m.ankle) - .004) * scale)
			if slid and prev.is_finite(): sole.y = lerpf(prev.y, sole.y, .5)
		else:
			floor_under[i] = flow.ground(sole)
		_sole[i] = sole
	_pivot[i] = pivot


# The hips over the shoes that stand: down at once until the leg on the lower ground reaches its shoe, up when the one
# on the higher ground would have to fold further than a knee does, and back by and by when neither is needed. A shoe
# that is planted is never pulled off its print by the hips.
func _settle(p, local: Vector3, inv: Transform3D, dt: float) -> Vector3:
	var more := -INF
	var up := 0.
	for i in 2:
		if not p.grounded or p.raised[i]: continue
		var goal := inv * _sole[i]
		var socket := rig.at(Rig.leg(i))
		var len1: float = rig.v[Rig.leg(i, Rig.CALF)].length()
		var len2: float = rig.v[Rig.leg(i, Rig.FOOT)].length()
		var reach := len1 + len2 - .005
		var flat := ((goal - socket) * FLAT).length_squared()
		# A print that is further off than the leg is long is not reached by going down: the step is shortened in _leg().
		if flat < reach * reach:
			more = maxf(more, socket.y - goal.y - sqrt(reach * reach - flat))
		var least := Joint.minimum(len1, len2, false) + .01
		if flat < least * least:
			up = maxf(up, goal.y + sqrt(least * least - flat) - socket.y)
	var eased := sunk * exp(-dt * 9.)
	var target := eased
	if more > 0.: target = sunk + more
	elif up > 0.: target = sunk - up
	elif sunk > 0.: target = maxf(eased, sunk + more)
	target = clampf(target, -RISE_MOST, DROP_MOST)
	var step := target - sunk
	if dt > 0. or commit: sunk = target
	if step != 0.:
		local.y -= step
		rig.put_hips(local)
	return local


func _leg(flow, p, i: int, dt: float, blend: float, phase_hit: float, inv: Transform3D) -> void:
	var world: Transform3D = flow.world
	var scale: float = flow.scale
	var thigh := Rig.leg(i)
	var calf := Rig.leg(i, Rig.CALF)
	var foot := Rig.leg(i, Rig.FOOT)
	var toe := Rig.leg(i, Rig.TOE)
	var pivot: bool = _pivot[i]
	var goal := inv * _sole[i]
	# The ground under this shoe as the figure sees it.
	var under: float = (floor_under[i] - world.origin.y) / scale
	if p.grounded and not p.raised[i] and (float(p.foot[i].y) <= .123 or pivot):
		# The shoe stays on the ground. When its print is out of reach, the step ends under the arc that the leg has.
		var socket := rig.at(thigh)
		var limit: float = rig.v[calf].length() + rig.v[foot].length() - .003
		var extent := sqrt(maxf(.0, limit * limit - pow(socket.y - goal.y, 2.)))
		var delta := ((goal - socket) * FLAT).limit_length(extent)
		goal.x = socket.x + delta.x
		goal.z = socket.z + delta.z
	var shin := chain(2 + i, thigh, calf, foot, goal, p.knee[i], false, dt, p.leg_goal[i], Vector3.ZERO, p.knee_lock, Vector3.ZERO, under)
	var ball: Vector3 = rig.v[toe]
	if not p.raised[i] and p.grounded:
		var lowest: float = ((p.toe[i] as Basis) * ball).y + rig.at(foot).y - under
		if lowest < .003: p.toe[i] = (p.toe[i] as Basis) * Basis(X, -clampf((.003 - lowest) * 6.71, 0., .63))
	if p.articulated[i] > .0:
		# Pointing the foot belongs to the shin, whatever plane the knee bends in.
		var joint: Basis = shin * Basis.from_euler(p.plantar[i])
		p.toe[i] = (p.toe[i] as Basis).orthonormalized().slerp(joint.orthonormalized(), p.articulated[i])
	var shoe: Basis = _heel[i] if pivot else spin(FOOT + i, p.toe[i], blend, dt)
	var height: float = rig.at(foot).y - under
	if p.articulated[i] > 0. and height < .247:
		# Toes that lift or land roll flat before the ankle is down.
		var pad := shoe * (ball + Vector3(0., .008, .021))
		var min_y := .002 - height
		if pad.y < min_y:
			var h := clampf(min_y / pad.length(), -.999, .999)
			var plane := pad.slide(Y).normalized()
			if not plane.is_zero_approx():
				var raised := Y * h + plane * sqrt(1. - h * h)
				shoe = Basis(Quaternion(pad.normalized(), raised)) * shoe
				if dt > 0. or commit: _spin[FOOT + i] = (basis * shoe).orthonormalized()
	if grounded_limb:
		var vector: Vector3 = shoe * ball
		var y := clampf((.007 - height) / vector.length(), -.999, .999)
		if vector.normalized().y < y:
			var out := vector.slide(Y).normalized()
			var safe := y * Y + out * sqrt(1. - y * y)
			shoe = Basis(Quaternion(vector.normalized(), safe)) * shoe
	rig.rot(foot, (shin.transposed() * shoe).get_rotation_quaternion())
	rig.rot(toe, Quaternion.IDENTITY)


# What is held in the hands after both arms are solved: the line of a pole between two hands, how far the grip has
# slid along it, and that neither end goes through the ground or the legs.
func _carry_line(flow, p, dt: float, phase_hit: float, guide: float, gripping: float, whirl: float) -> void:
	var pole: bool = flow.held == Haft.POLE
	if p.foregrip:
		var rear: Transform3D = _hand(0)
		var front: Transform3D = _hand(1)
		var axis: Vector3 = (front.origin - rear.origin).normalized()
		if axis.dot(mounts[0]) > .38:
			# Only a real blow needs the edge or the point to overrule the front hand.
			var steer := gripping * gripping * (1. - guide * guide)
			var aimed: Vector3 = mounts[0].lerp(axis, steer).normalized()
			mounts[0] = haft.arc(basis, aimed, dt, true, guide)
			mounts[1] = mounts[0]
		# The grip slides down the shaft on a thrust, as far as the shaft is long.
		var thrust := .35
		if p.blade_goal != Vector3.INF:
			thrust = clampf(rear.origin.distance_to(p.blade_goal) - Haft.POLE_AHEAD - .163, lerpf(.19, -.36, whirl), .714)
		slide_along = lerpf(haft.spare, thrust, phase_hit)
	else: slide_along = haft.spare
	if pole and mounts[0] != Vector3.ZERO:
		var palm_pos: Vector3 = _hand(0).origin
		if not p.foregrip:
			mounts[0] = haft.outside(rig, flow, palm_pos, mounts[0], slide_along, dt)
		var height: float = palm_pos.y
		var floor_pitch := clampf((.036 - height) / (Haft.POLE_AHEAD + slide_along), -1., .0)
		if mounts[0].y < floor_pitch:
			var flat: Vector3 = mounts[0].slide(Y).normalized()
			if flat.length_squared() < .1: flat = Vector3.LEFT
			mounts[0] = flat * sqrt(1. - floor_pitch * floor_pitch) + Y * floor_pitch
		var pitch: float = mounts[0].y
		# The butt stays over the ground when the wrist comes down.
		if pitch > .09:
			var minimum := clampf(Haft.POLE_BEHIND - (height - .043) / pitch, -.5 * whirl, 1.123)
			slide_along = maxf(slide_along, minimum)
	elif not pole and mounts[0] != Vector3.ZERO and p.form == "spin":
		mounts[0] = haft.outside(rig, flow, _hand(0).origin, mounts[0], .0, dt)
	if dt > 0. or commit:
		if mounts[0] != Vector3.ZERO:
			haft.seen = (basis * mounts[0]).normalized()
			haft.last = haft.seen
			haft.travel = slide_along if pole else .35
		else: haft.seen = Vector3.ZERO
