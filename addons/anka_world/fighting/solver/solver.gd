extends RefCounted
## One fighter whose body is worked out each tick instead of played from a clip: a guard that breathes and reads the
## other, blows whose knuckle arrives on the place it was sent to on a body of any height, answers to being struck, and
## shoes that stay where they stand. It writes a Skeleton3D directly and is done when step() returns. No
## SkeletonModifier3D, no node, no signal.
##
##   var one := Solver.new()
##   if one.setup(skeleton, figure):                       # false when the skeleton has no arms or legs it can use
##       one.floor_at = func(at: Vector3) -> float: ...    # optional: height of the ground in the world
##       one.raised = "fists"
##       one.other = two.view                              # whom it fights, as that one's solver shows it
##       one.start("jab", book.solved("jab"))              # seconds that it takes
##       one.step(dt)                                      # every physics tick: clock, pose, bones, wrist limits
##       one.observe()                                     # after the bones are final: what the others may see
##
## People.Wrists has the last word on every wrist. Alone, step() calls it. Somebody who calls it later anyway, as a
## People.Controller and fighting/host.gd do, sets `limits = false`. In a controller that is alive and on foot:
##
##       one.join(person)                                  # after all that the controller does, before its wrist limit
##       one.engage = 1.0                                  # the share of the body that is the solver's
##       one.leave()                                       # gives the shoes back to people/feet.gd where they stand
##
## Spaces: the figure looks along +Z with +X to its left. Goals are written in reference metres, which are the metres
## of a body 1.81 m tall (measure.gd). `world` takes them to the world and carries the size of this body: no node and
## no bone is ever scaled.
##
## A blow passes u = 1 at the moment it lands. Alone, the solver lands it when its own clock gets there. Under a host
## that owns the moment (`waits = true`) it holds just short of it until land() is called, so that there is one clock.
##
## Levels: FULL solves every tick. NEAR solves every second tick and holds the body still in the world in between.
## FAR leaves the clip and only nods to a blow that was taken. OFF does nothing but keep the clock.
##
## Cost on the target machine is written in the README of fighting. Nothing is made in step() or under it.
const Rig := preload("rig.gd")
const Measure := preload("measure.gd")
const Rhythm := preload("rhythm.gd")
const Response := preload("response.gd")
const Grip := preload("grip.gd")
const Shape := preload("stance.gd")
const Contact := preload("contact.gd")
const Hands := preload("hands.gd")
const Legs := preload("legs.gd")
const Watch := preload("watch.gd")
const Defence := preload("defence.gd")
const Wrists := preload("../../people/wrists.gd")

const FULL := 0
const NEAR := 1
const FAR := 2
const OFF := 3
const NONE := 0
const HAND := 1
const LEG := 2
const REACTION := 3
const FAMILIES := {"hand": HAND, "leg": LEG, "reaction": REACTION}
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const FLAT := Vector3(1, 0, 1)
## The share of the way to the moment of landing at which a blow waits for a host that owns that moment.
const HOLDS_AT := .985
## Seconds after which a blow that was never let land goes on by itself.
const HOLDS_MOST := .3
## Metres between the roots at the moment a blow lands are the written ones times the size of the two, within this.
## The forms were tuned between .918 and 1.065: wider here so that 1.55 m and 1.92 m can fight. An adaptation.
const SPACING_LEAST := .80
const SPACING_MOST := 1.10
## Three masses that swing in the world when a blow is taken, and one for the arm that gave it: Hz, damping, metres.
const SPRINGS := [[2.25, .78, .108], [3.43, .64, .085], [4.1, .61, .079], [6.35, .68, .085]]


## What one fighter shows of itself to the others, read from its bones as they are drawn. It holds no fighter.
class State:
	var id := 0
	var live := false
	var at := Vector3.ZERO
	var scale := 1.0
	## The middle of the head, the breastbone, the belly and the hips, in the world.
	var head := Vector3.ZERO
	var chest := Vector3.ZERO
	var belly := Vector3.ZERO
	var hips := Vector3.ZERO
	var thigh: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var calf: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var foot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	## Whether it does anything, whether that is a blow, how far that is, with which side and at what height, whom
	## it is meant for, and whether it is one that cannot be answered.
	var idle := true
	var attacking := false
	var phase := 0.0
	var limb := 0
	var low := false
	var aims := 0
	var threat := false


static var _ids := 0

var rig := Rig.new()
var measure := Measure.new()
var reach := Contact.new()
var body := Response.new()
var defence := Defence.new()
var view := State.new()
var other: State
var reader: State
var id := 0
var ok := false

## The figure in the world with the size of the body, the way back, and the same without size.
var world := Transform3D.IDENTITY
var inverse := Transform3D.IDENTITY
var turned := Basis.IDENTITY
var scale := 1.0
## Height of the ground in the world at a place, or nothing for ground that is level with the figure.
var floor_at := Callable()
var lod := FULL
var waits := false
## True for a solver that calls People.Wrists.limit() itself at the end of step(). `wrists` is made at setup.
var limits := true
var wrists: Wrists
## Keeps the shoes where a clip had them when the body is taken over from it, in place of putting them into a stance.
var takes_over := false
## The share of the body that is the solver's inside a People.Controller (join()).
var engage := 1.0
## The one the game is played as stands differently and leads.
var lead := false
var leading := 0.0
var number := 0
var style := 0
## "" for hands down, "fists" for a guard, "block" for a shell.
var raised := "fists"
var held := 0
var incoming := ""

var time := 0.0
var feint := -1.0
var near_hit := 0.0
var guard_bump := 0.0
var duck_side := 1.0
var cover := 0.0
var challenge := 0.0
var tired := 0.0
var close_eyes := 0.0
var exhale := 0.0
var strain := 0.0
var impulse := 0.0
var snap := 0.0
var facing := 1.0
var attention := 0.5
var read_face := Vector3.INF
var look_ahead := 0.0
var response_side := 0.0
var whirl := 0.0
var choke := NAN

## What is being done: the name it was begun under, the form it is drawn as (twice, for the files that ask either
## way), the row of hands.gd for it, and what kind it is.
var action := ""
var form := ""
var like := ""
var row: Array = []
var family := NONE
var low := false
var threat := false
var accent := false
var travel := 0.0
var turn := 0.0
var duration := 0.0
var spent := 0.0
var span := 0.0
var until_hit := 0.0
var recovery := 0.0
var rate := 1.0
var count := 0
var transition := 0.0
var arm_k := 1.0
var skin := 1.0
var contact_target := Vector3.INF
var committed_target := Vector3.INF
var mark_base := Vector3.INF
## Where the last blow was sent to and where it arrived, in the world, and how many have landed.
var struck_centre := Vector3.INF
var struck_goal := Vector3.INF
var struck_at := Vector3.INF
var touched := 0
## Blows that were sent to the body because the head was out of reach, blows that did not arrive within 3 cm, and
## blows that went on without the host.
var downgrades := 0
var misses := 0
var late := 0
## True while the bones hold what this solver worked out.
var owned := false

var offset: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var speed: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]

var _phase := 0.0
var _pose := Shape.new()
var _rhythm := PackedFloat32Array()
var _grips: Array[Quaternion] = []
var _due := false
var _over := 0.0
var _landed := false
var _held_for := 0.0
var _tick := 0
var _skipped := 0.0
var _solved_at := Transform3D.IDENTITY
var _ground_at: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]
var _ground_y := PackedFloat32Array([0., 0., 0., 0.])
var _ground_next := 0
var _w2 := PackedFloat32Array()
var _damp2 := PackedFloat32Array()
var _free := false
var _person: WeakRef
var _before := Callable()
var _stood: Array[bool] = [true, true]
var _ankles: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _yaws := PackedFloat32Array([0., 0.])
var _handed := false
var _share_was := 0.0


## `how` may have height (metres, when the skeleton does not say it), girth (1 for the reference build), lead, seed and
## names (as Rig.names takes them). False when the skeleton has no limb that can be used: then nothing is kept.
func setup(skeleton: Skeleton3D, figure: Node3D = null, how := {}) -> bool:
	ok = rig.setup(skeleton, figure, how.get("names", ""), float(how.get("height", 0.0)))
	if not ok: return false
	_ids += 1
	id = _ids
	view.id = id
	scale = rig.scale
	measure.read(rig, float(how.get("girth", 1.0)))
	arm_k = (measure.arm + measure.knuckle[0].length()) / (Measure.UPPER_ARM + Measure.FOREARM + Measure.HAND)
	reach.setup(rig, measure)
	_grips = Grip.build(rig, measure.from_written)
	wrists = how.get("wrists") as Wrists
	if wrists == null: wrists = Wrists.new(skeleton, rig.humanoid_names())
	lead = bool(how.get("lead", false))
	number = int(how.get("seed", id))
	style = posmod(number, 4)
	duck_side = 1.0 if number % 2 else -1.0
	time = fposmod(number * 1.739, Rhythm.LOOP_S)
	_rhythm.resize(Rhythm.CHANNELS)
	_w2.resize(4)
	_damp2.resize(4)
	for i in 4:
		_w2[i] = pow(TAU * float(SPRINGS[i][0]), 2.0)
		_damp2[i] = 2.0 * TAU * float(SPRINGS[i][0]) * float(SPRINGS[i][1])
	_place()
	return true


## Begins something. `how` is its row as fighting/book.gd resolves it: family ("hand", "leg", "reaction"), like (the
## row of hands.gd), lands and recovers in seconds for a blow, lasts for an answer, zone ("head" or "body"), threat.
## Returns the seconds it takes, or 0 for something it cannot do.
func start(name: String, how: Dictionary, quick := 1.0, step_ := 0.0, turn_ := 0.0) -> float:
	var kind: int = FAMILIES.get(how.get("family", ""), NONE)
	if not ok or kind == NONE: return 0.0
	_place()
	var template := str(how.get("like", name))
	if kind == HAND and not Hands.HAND.has(template): return 0.0
	defence.type = ""
	# What it is called by whoever plays it, and the form that it is drawn as.
	action = name
	form = template
	like = template
	family = kind
	row = Hands.HAND[template] if kind == HAND else []
	count += 1
	transition = 0.0
	threat = bool(how.get("threat", false))
	accent = bool(how.get("accent", false))
	turn = turn_
	travel = step_
	_phase = 0.0
	spent = 0.0
	_due = false
	_landed = false
	_free = false
	_held_for = 0.0
	contact_target = Vector3.INF
	committed_target = Vector3.INF
	rate = clampf(quick, .4, 2.3)
	if kind == REACTION:
		span = float(how.get("lasts", .48))
		until_hit = 0.0
		recovery = 0.0
		if bool(how.get("evades", false)):
			var slip := 1.0 if template.ends_with("left") else (-1.0 if template.ends_with("right") else duck_side)
			defence.enter(template, incoming, slip, float(how.get("until", .184)), false)
	else:
		until_hit = maxf(.02, float(how.get("lands", .2)))
		recovery = float(how.get("recovers", .2))
		# The end of a pose need not be the moment when the next one may begin.
		span = until_hit + maxf(.235, recovery * 1.47)
		low = Hands._LOW_SET.has(template) or str(how.get("zone", "head")) == "body"
		_resolve_zone()
	duration = span / rate
	return duration


# A head that no arm of this body can reach is not aimed at: the blow goes to the body, and that is counted.
func _resolve_zone() -> void:
	skin = 1.0
	if other == null or not other.live: return
	skin = other.scale / scale
	if low or family != HAND: return
	var shoulder := world.origin.y + measure.shoulders * scale
	var rise := other.head.y - .043 * other.scale - shoulder
	var arm := (measure.arm + measure.knuckle[0].length()) * scale
	if rise > arm * .72:
		low = true
		downgrades += 1


## Metres that the roots should be apart at the moment a blow with this row lands on `whom`.
func spacing(how: Dictionary, whom: State = null) -> float:
	var metres := float(how.get("spacing", 1.0))
	if whom == null: return metres * scale
	metres *= clampf(.76 * scale * arm_k + .24 * whom.scale, SPACING_LEAST, SPACING_MOST)
	# An arm that goes up or down to its target reaches less far along the ground.
	var long := (measure.arm + measure.knuckle[0].length()) * scale * .92
	var aim := whom.chest.y if Hands._LOW_SET.has(str(how.get("like", ""))) or str(how.get("zone", "head")) == "body" else whom.head.y - .043 * whom.scale
	var rise := clampf(absf(aim - (world.origin.y + (measure.shoulders - .09) * scale)), 0.0, long * .8)
	return metres - (long - sqrt(long * long - rise * rise))


## A step into range for the blow that was just begun: `to` is where the other stands and `metres` how far apart the
## two are to be when it lands. Whoever moves the body moves it. This lets the feet show it.
func approach(to: Vector3, metres: float) -> void:
	travel = ((to - world.origin) * FLAT).length() - metres
	reach.gait.approach(self, to, metres)


## True from the start of a blow until it has landed.
func pending() -> bool: return attacks() and not _landed


func remaining() -> float:
	return maxf(.001, (span - spent) / rate) if action != "" else 0.0


func phase() -> float: return _phase


func attacks() -> bool: return action != "" and (family == HAND or family == LEG)


## The host says that the blow lands on this tick. Call before step().
func land() -> void:
	if attacks() and not _landed: _due = true


## The host gives the moment up, as when a turn is taken away: the blow goes on by its own clock and meets nobody.
func go_on() -> void:
	_free = true


func stop() -> void:
	action = ""
	form = ""
	like = ""
	family = NONE
	_phase = 0.0
	_due = false
	contact_target = Vector3.INF
	committed_target = Vector3.INF
	threat = false
	accent = false


## Everything as at the start of a fight: after being knocked down, carried off or put somewhere else.
func reset() -> void:
	stop()
	reach.forget()
	reach.resume()
	body.clear()
	owned = false
	for i in 4:
		offset[i] = Vector3.ZERO
		speed[i] = Vector3.ZERO
		_ground_at[i] = Vector3.INF
	near_hit = 0.0
	cover = 0.0
	impulse = 0.0
	snap = 0.0
	guard_bump = 0.0
	feint = -1.0


## Keeps a blow in the lane it was begun in: it follows how the other moves on the spot and not where the other walks.
func commit_line() -> void:
	committed_target = _pick_target()
	mark_base = other.at if other != null and other.live else Vector3.INF


func window(x: float, start_: float, peak: float, end: float) -> float:
	return smoothstep(start_, peak, x) * (1. - smoothstep(peak, end, x))


## A blow that passes close: the guard closes and the head goes to `side`.
func flinch(amount: float, side: float) -> void:
	if amount <= near_hit: return
	near_hit = amount
	duck_side = side


## A blow that was taken on the forearms.
func block_recoil() -> void:
	guard_bump = 1.
	close_eyes = .11


## A show of a blow that does not come.
func load_up() -> void:
	if feint < 0. and near_hit < .15:
		feint = 0.


## A blow that was taken: which way it pushes in the world, how hard from 0 to about 2, whether on the head, and
## from which side (1 from the left).
func recoil(push: Vector3, force: float, head: bool, side: float) -> void:
	body.hit(force, head, side)
	if push.length_squared() < 1e-8: return
	var j: Vector3 = push.normalized() * clampf(force / measure.wide, .18, 2.1)
	speed[0] += j * (.51 if head else 1.17)
	speed[1] += j * (1.51 if head else 2.60)
	speed[2] += j * (3.25 if head else .63)
	impulse = maxf(impulse, minf(force, 1.))
	close_eyes = maxf(close_eyes, .92 if head else .57)
	exhale = maxf(exhale, .88)
	response_side = side
	tired = minf(1., tired + .16 * force)


## A blow of one's own that arrived: the arm is thrown back along `way`.
func landed(way: Vector3, force: float) -> void:
	if way.length_squared() < 1e-8: return
	var n: Vector3 = way.normalized()
	speed[3] -= n * minf(force * 1.85, 4.1)
	speed[1] -= n * minf(force * .49, 1.05)
	snap = minf(1., force)
	exhale = maxf(exhale, .62)
	tired = minf(1., tired + .10 * force)


## Height of the ground in the world under a place. Asked again only when the place has moved by two centimetres.
func ground(at: Vector3) -> float:
	if not floor_at.is_valid(): return world.origin.y
	for i in 4:
		var was: Vector3 = _ground_at[i]
		if absf(was.x - at.x) < .02 and absf(was.z - at.z) < .02: return _ground_y[i]
	var y: float = floor_at.call(at)
	if not is_finite(y) or absf(y - world.origin.y) > .6: y = world.origin.y
	_ground_at[_ground_next] = at
	_ground_y[_ground_next] = y
	_ground_next = (_ground_next + 1) & 3
	return y


## A foot as a pose has it, in the world: an ankle as high over the ground there as this body has its own.
func foot_out(a: Vector3) -> Vector3:
	var w := world * Vector3(a.x, a.y + measure.ankle - Measure.ANKLE, a.z)
	w.y += (ground(w) - world.origin.y) * (1. - smoothstep(.15, .45, a.y - Measure.ANKLE))
	return w


## And back: a place of an ankle in the world as a pose would have it.
func foot_in(w: Vector3) -> Vector3:
	var a := inverse * Vector3(w.x, w.y - (ground(w) - world.origin.y), w.z)
	a.y -= measure.ankle - Measure.ANKLE
	return a


## Where a joint is in the world: as solved while the bones are this solver's, else as the clip has it.
func limb(joint: int) -> Vector3:
	if owned: return world * rig.at(joint)
	var seen := rig.seen(joint)
	return rig.place() * seen if seen.is_finite() else world * rig.at(joint)


func shoe(side: int) -> Vector3: return limb(Rig.leg(side, Rig.FOOT))


## Where the limb that strikes is in the world, as the bones have it now: the knuckle of a fist, the ball of a foot.
func striker() -> Vector3:
	var side := maxi(_pose.attacking, 0)
	if family == LEG: return rig.place() * rig.seen_at(Rig.leg(side, Rig.FOOT), rig.v[Rig.leg(side, Rig.TOE)] * scale)
	return rig.place() * rig.seen_at(Rig.arm(side, Rig.HAND), (measure.knuckle[side] as Vector3) * scale)


# The figure in the world. Nothing in the solver relies on a scale that somebody has put on a node.
func _place() -> void:
	var place := rig.place()
	turned = place.basis
	world = Transform3D(place.basis * scale, place.origin)
	inverse = world.affine_inverse()


## What the others may see of this fighter, from the bones as they are now. Call when they are final for this tick.
func observe(alive := true) -> void:
	var s := view
	s.live = alive and ok
	if not ok: return
	var place := rig.place()
	s.at = place.origin
	s.scale = scale
	s.head = place * rig.seen_at(Rig.HEAD, Vector3(0., .085, .02) * scale)
	s.chest = place * rig.seen_first(Rig.SPINE2, Rig.NECK, Rig.HEAD)
	s.belly = place * rig.seen_first(Rig.SPINE1, Rig.SPINE, Rig.PELVIS)
	s.hips = place * rig.seen(Rig.PELVIS)
	for i in 2:
		s.thigh[i] = place * rig.seen(Rig.leg(i))
		s.calf[i] = place * rig.seen(Rig.leg(i, Rig.CALF))
		s.foot[i] = place * rig.seen(Rig.leg(i, Rig.FOOT))
	s.idle = action == ""
	s.attacking = attacks()
	s.phase = _phase
	s.limb = maxi(_pose.attacking, 0)
	s.low = low
	s.aims = other.id if other != null else 0
	s.threat = threat


## One tick. `share` below 1 lays the solved pose over what is there, as when a fighter lets go of it or takes it up.
## True when the bones were written.
func step(dt: float, share := 1.0) -> bool:
	if not ok or dt <= 0.0: return false
	_place()
	var lands := _clock(dt)
	if lod == FAR:
		integrate(dt)
		if lands: _lose_contact()
		_let_go()
		_nod()
		return false
	if lod == OFF or share <= 0.0:
		if lands: _lose_contact()
		_let_go()
		return false
	_tick += 1
	if lod == NEAR and (_tick & 1) == 1 and not lands and owned:
		# Every second tick the body is held where it was in the world and nothing is worked out.
		_skipped += dt
		rig.again(rig.place().affine_inverse() * _solved_at, share)
		if limits: wrists.limit()
		return true
	var whole := dt + _skipped
	_skipped = 0.0
	perform(whole)
	if lands:
		# The moment itself, without another tick of the clock: the pose is solved once more on the spot, where
		# every limit on how fast a limb may turn is off, and the knuckle is where it was sent.
		perform(0.0)
		_touch()
		spent = minf(span, spent + _over)
		_over = 0.0
	rig.flush(share)
	_solved_at = rig.place()
	owned = true
	if limits: wrists.limit()
	return true


## Puts this solver into a People.Controller that is alive, poses and is on foot: it then runs inside the controller's
## own step(), after clip, feet, head, arms and what is held, and before the controller limits the wrists. Whatever
## was in `perform` before still runs first. False for a controller with another skeleton.
func join(person) -> bool:
	if not ok or person == null or person.skeleton != rig.skeleton: return false
	leave()
	_person = weakref(person)
	_before = person.perform
	person.perform = _in_person
	limits = false
	takes_over = true
	return true


## Takes it out again, puts back what was in `perform`, and hands the shoes to people/feet.gd where they stand.
func leave() -> void:
	var person = _person.get_ref() if _person != null else null
	_person = null
	if person == null: return
	if person.perform == _in_person: person.perform = _before
	_before = Callable()
	if owned: hand_over(person.feet)
	_let_go()


## Gives the shoes to a People.Feet where this solver has them, so that it steps from there to where its clip wants
## them. Call it once, on the tick at which the body is no longer all the solver's.
func hand_over(feet) -> void:
	if feet == null or not ok or not (reach.shoes[0] as Vector3).is_finite(): return
	for i in 2:
		# The solver counts from the right and people/feet.gd from the left.
		var mine := 1 - i
		var heading: Vector3 = turned * (rig.basis(Rig.leg(mine, Rig.FOOT)) * Z)
		_ankles[i] = reach.shoes[mine]
		_yaws[i] = atan2(heading.x, heading.z)
		_stood[i] = reach.planted[mine]
	feet.take_over(rig.place(), _ankles, _yaws, _stood)


func _in_person(dt: float) -> void:
	if _before.is_valid(): _before.call(dt)
	var person = _person.get_ref() if _person != null else null
	if person == null or dt <= 0.0: return
	# Nobody fights from a chair, and a blend into or out of one is the controller's.
	var share := 0.0 if person.is_seated() else clampf(engage, 0.0, 1.0)
	# On the tick at which the solver begins to let go, the shoes are the controller's again, where they stand.
	if share >= _share_was: _handed = false
	elif owned and not _handed:
		hand_over(person.feet)
		_handed = true
	_share_was = share
	step(dt, share)


func _let_go() -> void:
	if not owned: return
	owned = false
	reach.resume()
	_skipped = 0.0


# The clock of what is being done. True on the tick at which a blow lands.
func _clock(dt: float) -> bool:
	transition += dt
	if action == "":
		_phase = 0.
		return false
	if spent >= span:
		stop()
		return false
	var before := spent
	spent = minf(span, spent + dt * rate)
	if not attacks():
		_phase = 0.
		return false
	var lands := false
	if not _landed:
		if _due:
			lands = true
		elif waits and not _free:
			# The host owns the moment: hold just short of it.
			if spent >= until_hit * HOLDS_AT:
				spent = until_hit * HOLDS_AT
				_held_for += dt
				if _held_for > HOLDS_MOST:
					late += 1
					lands = true
		elif before < until_hit and spent >= until_hit:
			lands = true
		if lands:
			# What the clock ran past the moment goes into the way back, after this tick.
			_over = maxf(0.0, spent - until_hit)
			spent = until_hit
			_landed = true
			_due = false
	_phase = spent / until_hit
	return lands


func _touch() -> void:
	touched += 1
	var i := maxi(_pose.attacking, 0)
	struck_centre = contact_target
	if family == HAND and (_pose.knuckle[i] as Vector3).is_finite():
		struck_goal = world * (_pose.knuckle[i] as Vector3)
		struck_at = reach.knuckle(world, i)
		if reach.goal_error[i] * scale > .03: misses += 1
	else:
		struck_goal = contact_target
		struck_at = world * rig.at(Rig.leg(i, Rig.FOOT)) if family == LEG else reach.knuckle(world, i)


func _lose_contact() -> void:
	touched += 1
	struck_centre = _pick_target()
	struck_goal = struck_centre
	struck_at = Vector3.INF


# At FAR the clip is left as it is, and a body that was struck nods to it.
func _nod() -> void:
	var o1: Vector3 = offset[1]
	var o2: Vector3 = offset[2]
	if o1.length_squared() + o2.length_squared() < 1e-7: return
	var ribs := turned.transposed() * o1
	var skull := turned.transposed() * o2
	rig.nudge(Rig.SPINE2 if rig.bone[Rig.SPINE2] >= 0 else Rig.SPINE, Quaternion.from_euler(Vector3(ribs.z * 2.5, 0., -ribs.x * 2.2)))
	rig.nudge(Rig.HEAD, Quaternion.from_euler(Vector3(skull.z * 3.5, skull.x * 3., -skull.x * 2.67)))


func _pick_target() -> Vector3:
	var o := other
	if o == null or not o.live:
		return world * Vector3(0., 1.14 if low else 1.518, 1.08 if low else 1.)
	if family == LEG:
		if like == "stamp":
			var side := 0 if world.origin.distance_squared_to(o.calf[0]) < world.origin.distance_squared_to(o.calf[1]) else 1
			return o.calf[side].lerp(o.thigh[side], .237)
		if like == "sweep_low":
			var near: Vector3 = o.foot[1] if world.origin.distance_squared_to(o.foot[1]) < world.origin.distance_squared_to(o.foot[0]) else o.foot[0]
			return near + Vector3.UP * (.102 * o.scale)
	if low: return o.chest.lerp(o.belly, .45)
	return o.head - Vector3.UP * (.043 * o.scale)


## Where a blow goes, in reference metres and as the figure sees it.
func target_point(u: float) -> Vector3:
	if contact_target == Vector3.INF:
		var aim: Vector3 = _pick_target() if committed_target == Vector3.INF else committed_target
		if committed_target.is_finite() and mark_base.is_finite() and other != null and other.live and other.idle:
			# The chin moves as a guard comes up. The blow stays in its lane, and every metre the other walks is left out.
			var moved: Vector3 = other.at - mark_base
			var articulation: Vector3 = _pick_target() - moved - committed_target
			var planted: float = 1. - smoothstep(.047, .18, moved.length())
			aim += articulation.limit_length(.132) * planted
		if u >= .9999: contact_target = aim
		return inverse * aim
	return inverse * contact_target


func integrate(dt: float) -> void:
	if guard_bump > 0.: guard_bump = move_toward(guard_bump, 0., dt * 3.7)
	var d: float = 4.
	if other != null and other.live: d = other.at.distance_to(world.origin)
	attention = lerpf(attention, 1. - smoothstep(1.27, 3.67, d), 1. - exp(-dt * 6.))
	var steps: int = clampi(ceili(dt * 120.), 1, 15)
	var h: float = minf(.125, dt) / float(steps)
	for i in 4:
		var x: Vector3 = offset[i]
		var v: Vector3 = speed[i]
		if x.length_squared() + v.length_squared() < .0000001: continue
		var w2: float = _w2[i]
		var damp2: float = _damp2[i]
		var lim: float = SPRINGS[i][2]
		for j in steps:
			v -= (x * w2 + v * damp2) * h
			x += v * h
			if x.length_squared() > lim * lim:
				x = x.limit_length(lim)
				var xv: float = x.dot(v)
				if xv > 0.: v -= x * (xv / (lim * lim))
		offset[i] = x
		speed[i] = v
	time += dt
	if feint >= 0.:
		feint += dt
		if feint > .54: feint = -1.
	if near_hit > 0.: near_hit *= exp(-5.1 * dt)
	if close_eyes > 0.: close_eyes = maxf(0., close_eyes - dt * 5.4)
	if exhale > 0. or impulse > 0.:
		var e7: float = exp(-7. * dt)
		exhale *= e7
		impulse *= e7
	if tired > 0.: tired *= exp(-.44 * dt)
	if snap > 0.: snap *= exp(-13. * dt)


## The rhythm of the guard at this moment: thirteen numbers as rhythm.gd has them. A broad body moves slower.
func rhythm() -> PackedFloat32Array:
	Rhythm.sample(time / measure.wide, _rhythm)
	return _rhythm


# The eyes are there before the chin. A look at the other is held while that one is ahead, and let go as the body
# turns away.
func _spot(p: Shape, acting: bool, receiving: bool, u: float, dt: float) -> void:
	read_face = Vector3.INF
	var subject := other
	if not acting and reader != null and reader.live and reader.threat:
		subject = reader
	if subject == null or not subject.live or receiving: return
	var target: Vector3 = subject.head
	var dist_sq: float = world.origin.distance_squared_to(target)
	if dist_sq > 28.09: return
	var mark: Vector3 = target - Vector3.UP * (.028 if dist_sq < 3.6481 else .072)
	if acting and like == "sweep_low": mark = mark.lerp(subject.at, .4)
	var eyes: Vector3 = p.hip + p.chest * Vector3(.0, .596, .013) + p.look * Vector3(.0, .129, .099)
	var dir: Vector3 = inverse * mark - eyes
	var dir_sq: float = dir.length_squared()
	if dir_sq < .01: return
	var where: Vector3 = p.look.transposed() * (dir / sqrt(dir_sq))
	var forward: float = smoothstep(-.18, .436, where.z)
	if acting and like == "shoulder": forward *= 1. - smoothstep(.21, .674, u)
	if dt > 0.: look_ahead = lerpf(look_ahead, forward, 1. - exp(-dt * 17.5))
	var on_target: float = minf(forward, look_ahead)
	if on_target < .015: return
	read_face = mark
	var raise: float = clampf(asin(clampf(where.y, -1., 1.)), -.66, .362)
	var turn_head: float = clampf(atan2(where.x, where.z), -.625, .625)
	var settle: float = on_target * (.698 if acting else .452)
	p.look *= Basis(Y, turn_head * settle) * Basis(X, -raise * settle)


# What was written for the reference body, for this one: hips as high as these legs carry them, and each hand about
# its own shoulder by the length of its own arm. Where a blow lands is a place in the world and is left alone.
func _retarget(p: Shape) -> void:
	var m := measure
	var hip_written: Vector3 = p.hip
	p.hip.y = m.hips - (Measure.HIPS - hip_written.y) * m.leg_k
	if p.on_floor: return
	var long := (m.arm + (m.knuckle[0] as Vector3).length()) / (Measure.UPPER_ARM + Measure.FOREARM + Measure.HAND)
	for i in 2:
		var s := 1. if i else -1.
		var written := hip_written + p.chest * Vector3(s * .202, .532, -.02)
		var own := p.hip + p.chest * Vector3(s * m.half_shoulder * (.202 / Measure.HALF_SHOULDER), m.shoulders - m.hips - .001, -.02)
		p.hand[i] = own + (p.hand[i] - written) * long
		p.carry[i] *= long


## Works the pose out and leaves it in the rig. A dt of 0 solves the same moment again without moving the clock.
func perform(dt: float) -> void:
	if dt > 0.: integrate(dt)
	var attack := attacks()
	var reaction := action != "" and family == REACTION
	var u := _phase
	# A full stretch is kept long enough to be read, and the way back is brisk. This changes only the path after
	# the blow has landed and never the time of the next one.
	if attack and spent > until_hit:
		u = 1. + (spent - until_hit) / maxf(.116, recovery * 1.25)
	if cover != near_hit: cover = lerpf(cover, near_hit, 1. - exp(-dt * 29.))
	challenge = window(feint, .01, .17, .48) if feint >= .0 else .0
	var p := _pose
	p.reset()
	p.form = form
	p.turn = turn
	whirl = .0
	choke = NAN
	if not (attack or reaction):
		var block := raised == "block"
		p.guard(self, block, reach.gait.speed.length() > .15)
		if not block:
			Watch.live(p, self, false)
			Defence.read(p, self, reader)
		if other != null and other.live:
			var line: Vector3 = inverse.basis * (other.at - world.origin)
			p.look = Basis(Y, clampf(atan2(line.x, line.z), -.52, .52)) * p.look
	elif attack:
		var target := target_point(u)
		if family == HAND: Hands.draw(p, self, u, target)
		else: Legs.draw(p, self, u, target)
	elif defence.type != "":
		defence.draw(p, spent, span)
	else:
		p.reaction(form, spent / maxf(.001, span), response_side if response_side != 0. else duck_side, impulse)
	_spot(p, attack, reaction, u, dt)
	if attack: facing = p.side
	var free: float = 1. - p.locked
	if free > .0:
		var o0: Vector3 = offset[0]
		var o1: Vector3 = offset[1]
		var o2: Vector3 = offset[2]
		var o3: Vector3 = offset[3]
		if o0 != Vector3.ZERO or o1 != Vector3.ZERO or o2 != Vector3.ZERO or o3 != Vector3.ZERO:
			var local: Basis = turned.transposed()
			var root: Vector3 = local * o0
			var ribs: Vector3 = local * o1
			var skull: Vector3 = local * o2
			var arm: Vector3 = local * o3
			p.hip += root * free
			p.hip.y -= absf(root.z) * .62 * free
			p.chest *= Basis.from_euler(Vector3(ribs.z * 2.5 + body.press * 3., response_side * impulse * .11, -ribs.x * 2.2) * free)
			p.look *= Basis.from_euler(Vector3(skull.z * 3.5, skull.x * 3., -skull.x * 2.67) * free)
			var hi: int = 0 if facing > 0. else 1
			p.hand[hi] = p.hand[hi] + arm * free
		elif body.press != 0. or impulse != 0.:
			p.chest *= Basis.from_euler(Vector3(body.press * 3. * free, response_side * impulse * .11 * free, 0.))
	p.reach[0] = p.reach[0] + .103 * body.effort.x
	p.reach[1] = p.reach[1] + .103 * body.effort.y
	strain = maxf(impulse, maxf(snap, p.power))
	_retarget(p)
	reach.pose(self, p, dt, p.contact)
	Grip.oppose(rig, _grips)
	body.tick(dt, p.power, 0., impulse, facing, rig.q[Rig.arm(0, Rig.FORE)].get_angle(), rig.q[Rig.arm(1, Rig.FORE)].get_angle())
