extends RefCounted
## Where heel and toes go in the world when a fighter steps: into reach of a blow, across a wide gap, and on the spot
## under somebody who is moved about. At a walk the rear leg lets go only after the other shoe has found its floor.
##
## `flow` is the solver. A foot in a pose is written as if the ground under it were level with the figure and an ankle
## stood 0.102 m over it: flow.foot_in() and flow.foot_out() go between that and the world, and know the ground.
const X:=Vector3.RIGHT
const FLAT:=Vector3(1,0,1)
const Y:=Vector3.UP
const _SKIP_STEP_SET := {"spin": true, "twin": true, "knee": true, "catch_knee": true, "sweep_low": true, "axe_kick": true}
const _LONG_AHEAD_SET := {"drive": true, "chase": true, "long_palm": true}
const _LEAP_SET := {"flying": true, "switch_knee": true, "flying_side": true, "tornado": true}
const _LEG_SET := {"flying_side": true, "tornado": true, "kick": true, "stamp": true, "switch_knee": true, "flying": true, "spin": true, "sweep_low": true, "knee": true, "catch_knee": true, "sickle": true, "side_kick": true, "axe_kick": true}
var previous:=Vector3.INF
var at: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _target: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var start:=Vector3.ZERO
var finish:=Vector3.ZERO
var swing: int = -1
var last: int = 0
var elapsed: float = 0.
var period: float = .15
var speed:=Vector3.ZERO
var walk: float = 0.
var twist: float = 0.
var last_basis:=Basis.IDENTITY
var cover: float = 0.
var landing: float = 0.
var front_take: int = -1
var from_print:=Vector3.ZERO
var to_print:=Vector3.ZERO
var land_at: float = .0
var lift: float = .0
var stride_take: int = -1
var progress: float = 0.
var distance: float = 0.
var prints: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var crossing: bool = false
var pivoting: bool = false
var direction:=Vector3.BACK
var right:=Vector3.LEFT
var destination:=Vector3.ZERO

# A step into range starts at the previous print, not the new facing.
# Let the front foot pass the body and catch the weight at a point in
# the world. The collision capsule stays in charge of where we can go.
func approach(m, other: Vector3, spacing: float) -> void:
	var here: Vector3 = m.world.origin
	progress = 0.
	var to: Vector3 = (other - here) * FLAT
	var to_len: float = to.length()
	if to_len < .11: return
	var travel: float = to_len - spacing
	distance = travel
	var form_name: String = m.form
	crossing = travel > .932 or _LEAP_SET.has(form_name)
	pivoting = absf(m.turn) > 1.081
	if crossing or pivoting:
		stride_take = m.count
		direction = to / to_len
		right = direction.cross(Y)
		destination = other - direction * spacing
		prints[0] = m.shoe(0)
		prints[1] = m.shoe(1)
		return
	if travel < -.392 or _SKIP_STEP_SET.has(form_name): return
	if absf(travel) < .086 and absf(m.turn) < .39: return
	from_print = m.shoe(1)
	if from_print.y - m.ground(from_print) > .316 * float(m.scale): return
	var front: Vector3 = to / to_len
	var left: Vector3 = Y.cross(front)
	var kick: bool = _LEG_SET.has(form_name)
	var ahead: float = .184 if kick else (.386 if _LONG_AHEAD_SET.has(form_name) else .343)
	var span: float = float(m.scale) * float(m.measure.wide)
	to_print = here + front * travel + (left * .146 + front * ahead) * span
	to_print.y = m.ground(to_print) + float(m.measure.ankle) * float(m.scale)
	var dx: float = to_print.x - from_print.x
	var dz: float = to_print.z - from_print.z
	var length: float = sqrt(dx * dx + dz * dz)
	if length < .087 or length > 1.158: return
	front_take = m.count
	land_at = .519 if kick else (.839 if travel > .675 else .756)
	lift = clampf(.064 + .123 * length, .069, .164)

func footfall(m, p) -> bool:
	var u: float = m.phase()
	if m.count != front_take or m.form == "" or u > 1.58: return false
	var t: float = clampf(u / land_at, .0, 1.)
	var roll: float = sin(PI * t)
	var s: float = smoothstep(.0, 1., t)
	var where: Vector3 = from_print.lerp(to_print, s)
	where.y += lift * roll * float(m.scale)
	var point: Vector3 = m.foot_in(where)
	var pdx: float = point.x - p.hip.x
	var pdz: float = point.z - p.hip.z
	if pdx * pdx + pdz * pdz > .459684: # .678^2
		# An obstacle may have stopped the actual approach.
		front_take = -1
		return false
	p.foot[1] = point
	p.toe[1] = (p.toe[1] as Basis) * Basis(X, .356 * roll * (1. - 1.73 * t))
	p.raised[1] = t < .98
	p.anchor = 0.
	p.hip.y -= .028 * roll
	return true

func striding(m) -> bool:
	return m.count == stride_take and m.form != "" and m.phase() < 1.524

# Vault the space with a push, passing knee and a catch step. Lock the
# planted shoe in world space as the torso finishes turning. Always test
# the true distance left. A wall can shorten any part of this stride.
func bound(m, p) -> void:
	var form_name: String = m.form
	var fly: bool = _LEAP_SET.has(form_name)
	var kick: bool = _LEG_SET.has(form_name)
	var u: float = m.phase()
	var t: float = progress if u <= 1. else u
	var turn: float = clampf(m.turn * .49, -1., 1.)
	var take: float = sin(PI * smoothstep(.017, .43, t))
	var airborne: float = sin(PI * smoothstep(.093, .824, t))
	var arc: float = sin(PI * smoothstep(.06, .726, t))
	var scale: float = float(m.scale) * float(m.measure.wide)
	var step: float = .171 if kick else .367
	var front: Vector3 = destination + direction * (step * scale) - right * (.146 * scale)
	front.y = m.ground(front) + float(m.measure.ankle) * float(m.scale)
	var strength: float = .0 if not crossing else clampf((distance - .598) / 1.78, .12, 1.)
	var knee: float = smoothstep(.074, .555, t)
	var twist_v: float = sin(PI * smoothstep(.0, .817, t))
	var lead: float = smoothstep(.0, .734, t)
	if pivoting:
		# The gaze leads the rib cage. The rear knee unloads while the
		# planted shoe pivots instead of twisting the ankle in place.
		p.look = Basis(Y, turn * .624 * twist_v) * p.look
		p.chest = Basis(Y, turn * .166 * twist_v) * p.chest
		p.hip.y -= .051 * twist_v
	if crossing:
		p.hip.y -= .052 * take
		if not fly:
			p.hip.y += .084 * airborne * strength
			p.chest = Basis(X, .126 * arc) * p.chest
		p.hip.x += .035 * arc
	# Let the rear foot push first, then tuck back as the knee drives.
	var lead_foot: int = 0 if form_name == "tornado" else 1
	if pivoting and not crossing and not kick and turn < .0:
		lead_foot = 0
	var s_load_y: float = smoothstep(.0, .212, t)
	var s_end_foot: float = smoothstep(1.151, 1.514, t)
	var hip: Vector3 = p.hip
	var is_fly_spin: bool = form_name == "flying_side" or form_name == "tornado"
	var inv_front: Vector3 = m.foot_in(front)
	for i in 2:
		var front_leg: bool = i == lead_foot
		var side: float = .173 if i == 1 else -.192
		var loaded: Vector3 = m.foot_in(prints[i])
		var ox: float = loaded.x - hip.x
		var oz: float = loaded.z - hip.z
		var o_sq: float = ox * ox + oz * oz
		if o_sq > .164836: # .406^2
			var inv_o: float = .406 / sqrt(o_sq)
			loaded.x = hip.x + ox * inv_o
			loaded.z = hip.z + oz * inv_o
		loaded.y = lerpf(loaded.y, .102, s_load_y)
		var f: Vector3 = p.foot[i]
		if fly:
			if is_fly_spin:
				# Unlike a switch knee the two finishes carry the lead knee
				# past the launching ankle. Keep the drive foot low until
				# takeoff and let the authored fold take over in the air.
				var plant: float = .407 if form_name == "tornado" else .317
				var near: float = smoothstep(.372, .96, distance)
				var send: float = smoothstep(.125 if front_leg else plant - .067, plant + .181, u)
				var trail: Vector3 = Vector3(side, .102 + .273 * knee, -.072) if front_leg else Vector3(side, .102, -.243)
				trail.y += .073 * near * arc
				var passing: float = smoothstep(.036 if front_leg else .153, .436, t) * near
				p.foot[i] = loaded.lerp(trail, passing).lerp(f, send)
				p.raised[i] = p.raised[i] or (near > .35 and t > (.077 if front_leg else .22) and u < plant)
				continue
			# The launching ankle trails well behind. The other knee
			# lifts first and opens from the chamber into the kick.
			var aim: Vector3 = Vector3(side, .102 + (knee * .331 if front_leg else .055 * arc), lerpf(.13, -.086, knee) if front_leg else -.29)
			var pass_at: float = smoothstep(.02 if front_leg else .113, .387, t)
			var through: float = smoothstep(.206, .552, u)
			var base: Vector3 = loaded.lerp(aim, pass_at).lerp(f, through)
			base.y += .109 * arc * (1. - through)
			p.foot[i] = base
			p.raised[i] = p.raised[i] or (t > .037 if front_leg else t > .152) and u < 1.418
			if u < .48: p.toe[i] = (p.toe[i] as Basis) * Basis(X, (-.269 if front_leg else .762) * arc)
			continue
		if kick and not front_leg:
			# Do not pull a raised kicking leg back to the floor.
			var lock: float = 1. - smoothstep(.026, .272, u)
			p.foot[i] = f.lerp(loaded, lock)
			continue
		var height: float = .155 if crossing else .117
		var change: float = lead if front_leg else smoothstep(.173, .931, t)
		if front_leg and crossing and not kick:
			# Keep the leading heel clear until the print is within
			# a leg's reach. Sliding a low ankle reads as skating.
			var span: float = clampf(distance * .034, .025, .115)
			change = smoothstep(.0, .769 + span, t)
		var heel: Vector3 = inv_front if i == 1 else Vector3(-.168, .102, -.205)
		var lift_leg: float = sin(PI * change)
		var middle: Vector3 = Vector3(side + .093 * turn * (1. if i == 0 else -1.), .102, .186 if front_leg else -.31)
		if pivoting: middle.x += signf(side) * .086
		var h_sq: float = heel.x * heel.x + heel.z * heel.z
		if h_sq > .375769: # .613^2
			var inv_h: float = .613 / sqrt(h_sq)
			heel.x *= inv_h
			heel.z *= inv_h
		var catch_t: float = smoothstep(.382 if front_leg else .503, .805 if front_leg else .935, t)
		var foot_v: Vector3 = loaded.lerp(middle, smoothstep(.0, .308, change)).lerp(heel, catch_t)
		foot_v.y += lift_leg * height * (.748 + strength * .48)
		if not front_leg: foot_v.y += .044 * lift_leg
		p.raised[i] = lift_leg > .102
		p.foot[i] = foot_v.lerp(f, s_end_foot)
		p.toe[i] = (p.toe[i] as Basis) * Basis(X, lift_leg * (-.248 if front_leg else .716))
		p.knee[i] = (p.knee[i] as Vector3).lerp(Vector3(side * 1.48, .127, 1.), lift_leg * .56)
	p.anchor = 0.
	p.moving = false

func clear() -> void:
	previous = Vector3.INF
	at[0] = Vector3.INF
	at[1] = Vector3.INF
	swing = -1
	speed = Vector3.ZERO
	elapsed = 0.
	cover = 0.
	twist = 0.
	landing = 0.

func prepare(m, world: Transform3D, p, dt: float) -> void:
	var here: Vector3 = world.origin
	var basis: Basis = world.basis.orthonormalized()
	if previous == Vector3.INF or previous.distance_squared_to(here) > 1.44:
		clear()
		previous = here
		last_basis = basis
		at[0] = m.foot_out(p.foot[0])
		at[1] = m.foot_out(p.foot[1])
	if dt <= 0.: return
	var delta: Vector3 = (here - previous) * FLAT
	var next_v: Vector3 = delta / dt
	speed = speed.lerp(next_v.limit_length(11.), 1. - exp(-dt * 21.))
	var turn: float = last_basis.z.signed_angle_to(basis.z, Y)
	twist = lerpf(twist, clampf(turn / dt, -9., 9.), 1. - exp(-dt * 20.))
	var pace: float = speed.length()
	walk += delta.length()
	last_basis = basis
	previous = here
	if striding(m) or p.locked > .035 or p.flight > .01:
		swing = -1
		return
	var pform: String = p.form
	# Long crossings have a separate drive and catch step. The ordinary
	# planted kick, paired throw and take-off own their own legs.
	var lunge: bool = p.attacking >= 0 and not p.raised[p.attacking] and p.contact < .76 and float(m.travel) > .48
	var move: bool = (p.moving or (pform == "" and (pace > .21 or absf(twist) > 1.27))) or lunge
	var weave: bool = pform == "slip_left" or pform == "slip_right" or pform == "dodge"
	var stride: bool = move or weave
	if not stride and (pform != "" or swing < 0):
		swing = -1
		return
	if lunge:
		var advance: Vector3 = (m.turned as Basis).transposed() * speed
		var fraction: float = m.phase()
		var pump: float = sin(PI * smoothstep(.04, .79, fraction))
		var side: float = 1. if advance.x >= 0. else -1.
		p.hip.y -= .057 * pump
		p.chest *= Basis(X, .15 * pump)
		p.foot[0].z -= .108 * pump
		p.foot[1].x += side * .058 * pump
	var biggest: float = .0
	var candidate: int = -1
	var twist_term: float = .018 * minf(1., absf(twist))
	var twist_neg: int = int(twist < 0.)
	for i in 2:
		var wanted: Vector3 = m.foot_out(Vector3(p.foot[i].x, .102, p.foot[i].z))
		var dx: float = wanted.x - at[i].x
		var dz: float = wanted.z - at[i].z
		var score: float = sqrt(dx * dx + dz * dz) + (twist_term if i == twist_neg else .0) - (.071 if i == last else 0.)
		if score > biggest:
			biggest = score
			candidate = i
		_target[i] = wanted
	if swing < 0 and candidate != -1 and biggest > (.113 if pace < .5 else .083):
		swing = candidate
		if pace > .5 and biggest < .26 and swing == last: swing = 1 - last
		start = at[swing]
		period = clampf(.205 - .032 * pace - .006 * absf(twist), .087, .211)
		elapsed = 0.
		finish = _target[swing] + (speed * (period * .81)).limit_length(.505)
	if swing >= 0:
		elapsed += dt
		var r: float = minf(1., elapsed / period)
		var sw_target: Vector3 = _target[swing]
		var aim: Vector3 = sw_target + (speed * (period * (1.025 - r * .71))).limit_length(.518)
		finish = finish.lerp(aim, (1. - smoothstep(.31, .85, r)) * (1. - exp(-dt * 26.)))
		var pos_sw: Vector3 = start.lerp(finish, smoothstep(0., 1., r))
		pos_sw.y = maxf(pos_sw.y, m.ground(pos_sw) + float(m.measure.ankle) * float(m.scale))
		var arc: float = sin(PI * r)
		pos_sw.y += arc * clampf(.058 + .018 * pace, .055, .176)
		at[swing] = pos_sw
		p.toe[swing] = (p.toe[swing] as Basis) * Basis(X, .397 * arc * (1. - 1.68 * r))
		p.raised[swing] = r < .965
		p.support = 1 - swing
		p.hip.y += .021 * arc
		p.hip.x += (-.038 if swing == 1 else .038) * arc
		if r >= 1.:
			last = swing
			swing = -1
	var maximum: float = .381 if weave else .454
	var max_sq: float = maximum * maximum
	var hip: Vector3 = p.hip
	var blend_w: float = 1. - p.contact
	for i in 2:
		var point: Vector3 = m.foot_in(at[i])
		var cx: float = point.x - hip.x
		var cz: float = point.z - hip.z
		var c_sq: float = cx * cx + cz * cz
		if c_sq > max_sq:
			var inv_c: float = maximum / sqrt(c_sq)
			point.x = hip.x + cx * inv_c
			point.z = hip.z + cz * inv_c
			if pace > 3.2 and i != swing: point.y += .046
		if i != swing: point.y = .102
		p.foot[i] = (p.foot[i] as Vector3).lerp(point, blend_w)
	p.moving = false

func record(shoes: Array[Vector3]) -> void:
	if swing != 0 and shoes[0] != Vector3.INF: at[0] = shoes[0]
	if swing != 1 and shoes[1] != Vector3.INF: at[1] = shoes[1]
