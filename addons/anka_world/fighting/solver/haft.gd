extends RefCounted
## Keeps a stiff thing in the hand, a blade or a pole, outside the body of the one who holds it and of the one it is
## pointed at: while the wrist is led, while hands change on a shaft, and on the way back from a cut. Each body part is
## a ball that the line may touch but not enter, and the line stays on the side of it where it was.
##
## In the space of the figure and in reference metres. `flow` is the solver, `rig` its Rig.
##
## Nothing in the first round of the solver holds a weapon: `flow.held` is always NONE there, and this file is carried
## with the rest so that the hand code does not have to change when weapons come. It has not been judged in a fight.
const Rig := preload("rig.gd")
const Joint := preload("joints.gd")
const Y := Vector3.UP
const NONE := 0
const BLADE := 1
const POLE := 2
## Metres of a pole ahead of the hand that holds it at its middle and behind it, and of a blade ahead and behind.
const POLE_AHEAD := 1.422
const POLE_BEHIND := 1.18
const BLADE_AHEAD := .775
const BLADE_BEHIND := .243

var last := Vector3.ZERO
var held := NONE
var spare := .35
var grip := 1.
var travel := .35
var seen := Vector3.ZERO
## From 0 to 1: how freely the thing turns in the fist. A finish may roll it over the wrist faster than a guard can.
var free := .0


# After something done with one hand the open palm finds the pole again over five or six ticks, and cannot steer it
# before that.
func support(p, dt: float, impact: float) -> float:
	if not p.foregrip:
		if dt > 0.: grip = .0
		return .0
	var t := maxf(impact, move_toward(grip, 1., dt * 10.6))
	if dt > 0.: grip = t
	var f := smoothstep(.08, .959, t)
	p.fist[1] = lerpf(.249, p.fist[1], smoothstep(.51, .992, t))
	return f


# How far the line may turn in a tick, from where it was last seen, so that its far end goes one way without a jump.
func arc(turned: Basis, goal: Vector3, dt: float, pole: bool, sharp: float) -> Vector3:
	if seen == Vector3.ZERO: return goal
	var src: Vector3 = (turned.transposed() * seen).normalized()
	var cut := dt * lerpf(13.81 if pole else 22.68, 58., free)
	var room := lerpf(cut, PI, sharp * sharp)
	if room > PI - .0001 or src.dot(goal) > cos(room): return goal
	return Joint.around(src, goal, Y if absf(src.y) < .866 else Vector3.RIGHT, room).normalized()


func clear() -> void:
	last = Vector3.ZERO
	grip = 1.
	travel = .35
	seen = Vector3.ZERO
	spare = .35
	held = NONE


## The line `axis` from a hand, turned the least that keeps it out of a ball of `radius` at `delta` from the hand, between
## `back` and `point` metres along it.
static func tangent(axis: Vector3, delta: Vector3, radius: float, back: float, point: float) -> Vector3:
	if radius < .001: return axis
	var along := delta.dot(axis)
	if along < back - radius or along > point + radius: return axis
	var gap := delta - axis * along
	if gap.length_squared() >= radius * radius: return axis
	var limit := maxf(radius, delta.length())
	if delta.length_squared() < .000001: return axis
	var lateral := axis.slide(delta.normalized())
	if lateral.length_squared() < .000001:
		lateral = axis.cross(Vector3.UP if absf(axis.y) < .883 else Vector3.RIGHT)
	var angle := asin(radius / limit)
	return (lateral.normalized() * sin(angle) + delta.normalized() * signf(along) * cos(angle)).normalized()


func solve(flow, p, hand: Vector3, axis: Vector3, dt: float, hit: float) -> Vector3:
	var pole: bool = flow.held == POLE
	var inv: Transform3D = flow.inverse
	var rig: Rig = flow.rig
	var aim: Vector3 = axis
	var protect: float = (1. - hit) * (1. - free) if p.blade_goal != Vector3.INF or p.form == "shaft" else 1.
	var ignore_head := maxf(hit if p.slice != .0 else .0, free)
	var butt := .35
	if pole:
		# The grip slides toward the butt as the free hand comes off, so that the heel of a long pole does not trail
		# through a raised leg.
		var sweet := .35 if p.foregrip else (.953 if p.form == "spin" else .704)
		if not is_nan(flow.choke): sweet = flow.choke
		butt = move_toward(travel, sweet, dt * lerpf(2.38, 6.4, free))
		if not p.foregrip and free < .5: butt = maxf(butt, lerpf(.35, 1.004, 1. - smoothstep(.1, 1.026, hand.y)))
	var lo: float = butt - POLE_BEHIND if pole else -BLADE_BEHIND
	var hi: float = POLE_AHEAD + butt if pole else BLADE_AHEAD
	var other = flow.other if flow.other != null and flow.other.live else flow.reader
	# A blow may reach the other on purpose. Head and breastbone are kept clear on the way in and on the way out.
	var blocked: bool = other != null and other.live and other.id != flow.id and (flow.world.origin as Vector3).distance_squared_to(other.at) < 8.12
	if blocked:
		aim = tangent(aim, inv * (other.head as Vector3) - hand, .192 * (1. - ignore_head), lo, hi)
		aim = tangent(aim, inv * (other.chest as Vector3) - hand, .199 * protect, lo, hi)
	aim = tangent(aim, rig.at(Rig.HEAD) - hand, .195, lo, hi)
	aim = tangent(aim, rig.at(Rig.SPINE2) - hand, .201, lo, hi)
	if pole:
		aim = tangent(aim, rig.at(Rig.SPINE1) - hand, .195, lo, hi)
		aim = tangent(aim, rig.at(Rig.SPINE) - hand, .181, lo, hi)
		if blocked:
			aim = tangent(aim, inv * (other.belly as Vector3) - hand, .185 * protect, lo, hi)
			aim = tangent(aim, inv * (other.hips as Vector3) - hand, .192 * protect, lo, hi)
		var up := clampf((hand.y - .05) / -lo, .0, 1.)
		var down := clampf((hand.y - .05) / hi, .0, 1.)
		if aim.y > up or aim.y < -down:
			var h := clampf(aim.y, -down, up)
			var flat := Vector3(aim.x, 0., aim.z).normalized()
			if flat.is_zero_approx(): flat = Vector3.LEFT
			aim = flat * sqrt(1. - h * h) + Vector3.UP * h
	# What the line turned at is carried from pose to pose, also when the front hand lets go.
	if held == flow.held and last != Vector3.ZERO and hit < .998:
		var from: Vector3 = (inv.basis * last).normalized()
		var angle := from.angle_to(aim)
		var cap := maxf(.0, dt) * lerpf(12.71 if pole else 24.73, 58., free) + hit * hit * .876
		if angle > cap + .00001: aim = from.slerp(aim, cap / angle).normalized()
	# At the moment it lands the edge keeps its line, also along the inside of a bent arm.
	if hit > .0: aim = aim.lerp(axis, hit * hit).normalized()
	held = flow.held
	last = ((flow.turned as Basis) * aim).normalized()
	spare = butt
	return aim


# The last turn of the wrist moves the grip by some centimetres: the line is cleared again from there, with its near
# end, before the second hand reaches for it.
static func clear_body(rig: Rig, palm: Vector3, axis: Vector3, pole: bool, slide: float, power: float) -> Vector3:
	var lo := slide - POLE_BEHIND if pole else -BLADE_BEHIND
	var hi := slide + POLE_AHEAD if pole else BLADE_AHEAD
	var head: Vector3 = rig.at(Rig.HEAD)
	var chest: Vector3 = rig.at(Rig.SPINE2)
	var waist: Vector3 = rig.at(Rig.SPINE)
	var hip: Vector3 = rig.at(Rig.PELVIS)
	var correction := axis
	for pass_ in 2:
		correction = tangent(correction, hip - palm, .181, lo, hi)
		correction = tangent(correction, waist - palm, .183, lo, hi)
		correction = tangent(correction, chest - palm, .192, lo, hi)
		correction = tangent(correction, head - palm, .182, lo, hi)
		if axis.dot(correction) > .99999: break
	return correction.lerp(axis, power).normalized()


# The place on a limb that is nearest to the line goes up the shin as the knee rises, so it is found again after
# every turn.
static func limb(aim: Vector3, lo: float, hi: float, a: Vector3, b: Vector3, r: float) -> Vector3:
	var on_line := Geometry3D.get_closest_point_to_segment(a.lerp(b, .5), aim * lo, aim * hi)
	var on_limb := Geometry3D.get_closest_point_to_segment(on_line, a, b)
	on_line = Geometry3D.get_closest_point_to_segment(on_limb, aim * lo, aim * hi)
	if on_line.distance_squared_to(on_limb) >= r * r: return aim
	return tangent(aim, on_limb, r, lo, hi)


func outside(rig: Rig, flow, palm: Vector3, goal: Vector3, slide: float, dt: float) -> Vector3:
	var pole: bool = flow.held == POLE
	var lo := slide - POLE_BEHIND if pole else -BLADE_BEHIND
	var hi := slide + POLE_AHEAD if pole else BLADE_AHEAD
	var head: Vector3 = rig.at(Rig.HEAD) + rig.basis(Rig.HEAD) * Vector3(0., .085, .02) - palm
	var aim := goal
	for k in 3:
		var start := aim
		for s in 2:
			var thigh: Vector3 = rig.at(Rig.leg(s)) - palm
			var calf: Vector3 = rig.at(Rig.leg(s, Rig.CALF)) - palm
			var foot: Vector3 = rig.at(Rig.leg(s, Rig.FOOT)) - palm
			aim = limb(aim, lo, hi, thigh, calf, .121)
			aim = limb(aim, lo, hi, calf, foot, .093)
		aim = tangent(aim, head, .179, lo, hi)
		aim = clear_body(rig, palm, aim, pole, slide, .0)
		if start.dot(aim) > .999994: break
	var limit := arc(flow.turned, aim, dt, pole, .0)
	return limit.lerp(aim, .78 if pole else .719).normalized()
