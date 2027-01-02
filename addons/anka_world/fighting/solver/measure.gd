extends RefCounted
## What a body measures, read once from its rest pose through the rig, and what that makes of the goals of a form.
##
## The forms were written on one body, in its metres. Another body is never scaled to it. Its height gives `rig.scale`,
## and what is left over, longer legs, a shorter trunk, wider shoulders, is taken about the joint that it belongs to:
## a free hand about its shoulder by the length of the arm, a foot about the hips by the length of the leg, the hips by
## how high they rest. Where a blow lands is a place in the world and is never converted.
##
## The reference lengths are measured on the rest pose of assets/walkers/rocketbox/m01 (Microsoft Rocketbox
## Male_Adult_01, MIT, 1.81 m): the body the goals were tuned on. Nothing else was used to fit them.
const Rig := preload("rig.gd")

## Metres on the reference body: measured.
const STATURE := 1.81
const HEAD := 1.587
const HIPS := 0.895
const SHOULDERS := 1.428
const HALF_SHOULDER := 0.210
const HALF_HIP := 0.088
const UPPER_ARM := 0.2857
const FOREARM := 0.2704
const HAND := 0.0956
const THIGH := 0.3989
const CALF := 0.3963
const ANKLE := 0.102
## How the reference left hand lies at rest, from its wrist: to the knuckle of the middle finger, and from the knuckle
## of the little finger to that of the first. Measured on the same rest pose, and used for a hand without finger bones
## and to carry what was written for that hand over to another.
const FINGERS_LIE := Vector3(0.059, -0.069, 0.030)
const ACROSS_LIES := Vector3(-0.002, 0.009, 0.064)

## All of these are in reference metres, which for the reference body are its own.
var hips := HIPS
var shoulders := SHOULDERS
var half_shoulder := HALF_SHOULDER
var half_hip := HALF_HIP
var arm := UPPER_ARM + FOREARM
var leg := THIGH + CALF
var ankle := ANKLE
## This body against the reference one, each 1 on the reference body: arm, leg, height of the hips, breadth.
var arm_k := 1.0
var leg_k := 1.0
var hips_k := 1.0
var wide := 1.0
## What a guard takes from the build: metres that each hand and each foot stand further out, and the hands further ahead.
var guard_out := 0.0
var stance_out := 0.0
var guard_ahead := 0.0
## The frame of each hand as the hand bone sees it at rest, the right one first: +Z to the fingers, +Y to the thumb.
## And the hollow of the fist, where what is held lies, and the axis the fingers fold about.
var own: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var hollow: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var fold: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT]
## Turns a direction written for the reference hand at rest into the same one for this hand at rest.
var from_written: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
## From the wrist to the knuckle of the middle finger at rest.
var knuckle: Array[Vector3] = [Vector3.DOWN * HAND, Vector3.DOWN * HAND]
## From the ankle to the ball of the foot at rest.
var ball: Array[Vector3] = [Rig.BALL, Rig.BALL]


## `girth` is how thick the trunk is against the reference body, 1 for the same: no skeleton says that.
func read(rig: Rig, girth := 1.0) -> void:
	var at := rig.rest_at
	var k := 1.0 / rig.scale
	hips = at[Rig.PELVIS].y * k
	shoulders = (at[Rig.arm(0, Rig.UPPER)].y + at[Rig.arm(1, Rig.UPPER)].y) * 0.5 * k
	half_shoulder = absf(at[Rig.arm(1, Rig.UPPER)].x - at[Rig.arm(0, Rig.UPPER)].x) * 0.5 * k
	half_hip = absf(at[Rig.leg(1)].x - at[Rig.leg(0)].x) * 0.5 * k
	arm = 0.0
	leg = 0.0
	ankle = 0.0
	for s in 2:
		arm += (rig.v[Rig.arm(s, Rig.FORE)].length() + rig.v[Rig.arm(s, Rig.HAND)].length()) * 0.5
		leg += (rig.v[Rig.leg(s, Rig.CALF)].length() + rig.v[Rig.leg(s, Rig.FOOT)].length()) * 0.5
		ankle += at[Rig.leg(s, Rig.FOOT)].y * k * 0.5
		ball[s] = rig.v[Rig.leg(s, Rig.TOE)]
		_hand(rig, s)
	arm_k = arm / (UPPER_ARM + FOREARM)
	leg_k = leg / (THIGH + CALF)
	hips_k = hips / HIPS
	wide = clampf(half_shoulder / HALF_SHOULDER, 0.7, 1.4) * girth
	# A guard stands a fifth of what the shoulders are broader further out, and a thick trunk holds its hands further ahead.
	guard_out = 0.4 * (half_shoulder - HALF_SHOULDER)
	stance_out = half_hip - HALF_HIP
	guard_ahead = 0.1 * (girth - 1.0)


func _hand(rig: Rig, s: int) -> void:
	var wrist := Rig.arm(s, Rig.HAND)
	var ahead: Vector3 = rig.v[Rig.finger(s, 2)]
	var side := 1.0 if s == 1 else -1.0
	# Without fingers the hand goes on as the forearm does, with the thumb ahead of a hanging arm.
	var across := Vector3.BACK
	if rig.lacks_fingers[s] or ahead.length() < 0.001:
		ahead = rig.v[wrist].normalized() * Rig.KNUCKLE
	elif rig.bone[Rig.finger(s, 1)] >= 0 and rig.bone[Rig.finger(s, 4)] >= 0:
		across = rig.v[Rig.finger(s, 1)] - rig.v[Rig.finger(s, 4)]
	knuckle[s] = ahead
	own[s] = frame(ahead, across)
	var palm: Vector3 = -own[s].x * side
	hollow[s] = ahead * 0.92 + palm * 0.034
	fold[s] = own[s].z.cross(palm).normalized()
	# What was written in the axes of the reference hand at rest, in the axes of this one.
	from_written[s] = own[s] * frame(Vector3(FINGERS_LIE.x * side, FINGERS_LIE.y, FINGERS_LIE.z), Vector3(ACROSS_LIES.x * side, ACROSS_LIES.y, ACROSS_LIES.z)).transposed()


## The frame of a hand: +Z where the fingers point, +Y to the thumb. Out of the back of a left hand is +X, and of a
## right one -X.
static func frame(ahead: Vector3, across: Vector3) -> Basis:
	var z := ahead.normalized()
	var y := across.slide(z)
	if y.length() < 0.001: y = Vector3.BACK.slide(z)
	if y.length() < 0.001: y = Vector3.UP.slide(z)
	y = y.normalized()
	return Basis(y.cross(z), y, z)
