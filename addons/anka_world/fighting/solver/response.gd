extends RefCounted
## How much each arm of a fighter works, and how the trunk gives when it is struck: twelve bundles of muscle for each
## arm, each a belly with a tendon in series, driven by how far the elbow is bent and by how hard the blow is thrown.
## It says how full a muscle is and how far a shoulder reaches with it. It moves no bone and is no ragdoll. SI units.
##
##   var body := Response.new()
##   body.hit(force, head, side)                       # when a blow lands on this body
##   body.tick(dt, load, grip, recoil, side, flex_right, flex_left)
##   body.effort                                       # fullness of each deltoid, the right arm first
##
## Cost: 24 bundles of 14 steps each, about 35 µs a tick. Nothing is made after _init().

## Name, best length of a fibre, slack length of the tendon, angle of the fibres, greatest force.
const TABLE := [
	["Biceps", .116, .161, .13, 364.],
	["Triceps", .125, .119, .21, 483.],
	["Brachialis", .091, .081, .16, 306.],
	["Deltoid", .104, .042, .29, 329.],
	["Posterior cuff", .085, .047, .22, 222.],
	["Forearm flexors", .082, .148, .18, 176.],
	["Extensors", .079, .143, .17, 139.],
	["Pectoral", .135, .043, .20, 429.],
	["Serratus", .131, .029, .08, 212.],
	["Trapezius", .139, .038, .13, 319.],
	["Oblique", .177, .092, .11, 401.],
	["Rectus", .19, .075, .064, 269.],
]
const DELTOID := 3
const FLEXORS := 5


## One muscle. Shortening at unit speed is positive in the law of force and speed: 1 when nothing moves, and no more
## than 1.36 when the muscle is pulled out while it holds. The force of a step is solved together with the stretch of
## the tendon, so that a fast extension cannot make the tendon chatter.
class Bundle:
	var prominence := 1.
	var id: String
	var l0: float
	var slack: float
	var phi: float
	var f0: float
	var h: float
	var axial: float
	var active: float
	var ratio: float
	var velocity: float
	var force: float
	var residual: float
	var radius: float
	var fullness: float
	var extension: float

	func _init(spec: Array, suffix: String) -> void:
		id = str(spec[0]) + suffix
		l0 = spec[1]
		slack = spec[2]
		phi = spec[3]
		f0 = spec[4]
		h = sin(phi)
		axial = cos(phi)
		clear()

	func clear() -> void:
		active = .0
		ratio = 1.
		velocity = .0
		force = .0
		fullness = .0
		radius = 1.
		extension = .0
		residual = .0

	func advance(dt: float, drive: float, delta: float, first: bool) -> void:
		var request := clampf(drive, .016, .995)
		var tau := .014 + .013 * active if request > active else .049 + .022 * (1. - active)
		active = request if first else lerpf(active, request, 1. - exp(-dt / tau))
		# How far the belly is shortened along its length by the stretch of the tendon: at a steady length the tendon
		# takes from the belly what it is stretched itself.
		var axial_span := axial + clampf(delta / l0, -.22, .22)
		var lo := 0.
		var hi := .087
		var fiber := ratio
		var rate := 0.
		var transmitted := 0.
		for solve in 14:
			extension = (lo + hi) * .5
			var projected := axial_span - extension * slack / l0
			fiber = sqrt(projected * projected + h * h)
			rate = 0. if first else (fiber - ratio) / dt
			var q := clampf(-rate * .086, -1.8, 1.)
			var fv := (1. - q) / (1. + 3.8 * q) if q >= 0. else 1. + .36 * (-q) / (.124 - q)
			var z := (fiber - 1.) / .396
			var passive := maxf(.0, fiber - 1.027)
			var tension := maxf(0., active * exp(-z * z) * fv + 4.75 * passive * passive + .009 * rate)
			transmitted = extension * extension * 541.
			residual = transmitted - (projected / fiber) * tension
			if residual < 0.: lo = extension
			else: hi = extension
		ratio = fiber
		velocity = rate * l0
		force = transmitted * f0
		# A bundle keeps its volume: as it shortens it gets thicker. This is the bundle alone and not the skin over it.
		radius = 1. / sqrt(ratio)
		var shape := clampf(prominence * (.394 * active + .32 * transmitted + 2.51 * (radius - 1.)), -.147, 1.)
		fullness = shape if first else lerpf(fullness, shape, 1. - exp(-dt * 51.))


## Fullness of the deltoid of the right and of the left arm.
var effort := Vector2.ZERO
## How hard the body holds itself, from 0 to 1.
var brace := 0.0
## Metres that the front of the trunk is pressed in by a blow to the body, and how it swings back. Estimated.
var press := 0.0
## Twelve bundles for the right arm, then twelve for the left.
var arms: Array[Bundle] = []

var _press_speed := 0.0
var _drive := PackedFloat32Array()
var _excursion := PackedFloat32Array()


func _init() -> void:
	_drive.resize(TABLE.size())
	_excursion.resize(TABLE.size())
	for suffix: String in [".R", ".L"]:
		for spec: Array in TABLE: arms.append(Bundle.new(spec, suffix))


func clear() -> void:
	for one in arms: one.clear()
	effort = Vector2.ZERO
	brace = 0.0
	press = 0.0
	_press_speed = 0.0


## A blow that lands on this body. Only one to the trunk presses it in: a braced body gives less.
func hit(power: float, high: bool, _side: float) -> void:
	if high: return
	_press_speed += clampf(power * 4., 1., 10.) * .111 * .5 / (.89 + .42 * brace)


## `load` is how hard a blow is thrown from 0 to 1, `grip` how hard the hands hold, `recoil` what is left of a blow that
## was taken, `side` below 0 when the left arm strikes, and the two last how far each elbow is bent in radians.
func tick(dt: float, load: float, grip: float, recoil: float, side: float, flex_right: float, flex_left: float) -> void:
	if dt <= 0.: return
	dt = minf(dt, .10)
	# The trunk swings back at about 9 Hz and is at rest after two swings.
	var steps := clampi(ceili(dt * 240.), 1, 24)
	var h := dt / float(steps)
	for i in steps:
		_press_speed -= (press * 3200. + _press_speed * 62.) * h
		press += _press_speed * h
	press = clampf(press, -.012, .012)
	brace = lerpf(brace, maxf(grip, load), 1. - exp(-19. * dt))
	var count := TABLE.size()
	for i in 2:
		var flex := clampf((flex_right if i == 0 else flex_left) / 2.35, 0., 1.)
		var thrust := load if (side < 0.) == (i == 1) else .22 * load
		_drive[0] = .17 + .47 * flex + .53 * grip
		_drive[1] = .11 + thrust * (1. - .55 * flex)
		_drive[2] = .18 + .58 * flex
		_drive[3] = .26 + .7 * thrust
		_drive[4] = .11 + .43 * grip
		_drive[5] = .14 + .84 * grip + .53 * load
		_drive[6] = .12 + .65 * load
		_drive[7] = .14 + .73 * thrust
		_drive[8] = .11 + .65 * thrust
		_drive[9] = .12 + .43 * grip
		_drive[10] = .16 + .63 * load
		_drive[11] = .11 + .57 * load + recoil
		_excursion[0] = 1. - 2. * flex
		_excursion[1] = 2. * flex - 1.
		_excursion[2] = 1. - 2. * flex
		_excursion[3] = -thrust
		_excursion[4] = grip
		_excursion[5] = -grip
		_excursion[6] = grip
		_excursion[7] = -thrust
		_excursion[8] = -thrust
		_excursion[9] = -grip
		_excursion[10] = -load
		_excursion[11] = -load
		for n in count:
			var fibre: Bundle = arms[i * count + n]
			fibre.advance(dt, _drive[n], fibre.l0 * .128 * _excursion[n], false)
		effort[i] = arms[i * count + DELTOID].fullness
