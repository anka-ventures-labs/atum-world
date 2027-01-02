extends RefCounted
## The thumb of a closed hand lies across the folded first finger instead of curling about its own hinge. Where its
## joints point is written for the reference hand at rest and carried over to the hand that is there.
const Rig := preload("rig.gd")

## Six turns for each hand, the right one first: three joints for a fist, three for a hand that holds a shaft.
static func build(rig: Rig, from_written: Array[Basis]) -> Array[Quaternion]:
	var data: Array[Quaternion] = []
	data.resize(12)
	for s in 2:
		var sign_x := 1.0 if s == 1 else -1.0
		var to: Basis = from_written[s]
		var a: Vector3 = rig.v[Rig.finger(s, 0, 1)].normalized()
		var b: Vector3 = rig.v[Rig.finger(s, 0, 2)].normalized()
		if a == Vector3.ZERO or b == Vector3.ZERO or rig.bone[Rig.finger(s, 0, 2)] < 0:
			for i in 6: data[s * 6 + i] = Quaternion.IDENTITY
			continue
		var first := Quaternion(a, (to * Vector3(-.658 * sign_x, -.731, .18)).normalized())
		var second := Quaternion(b, (to * Vector3(-.503 * sign_x, -.694, -.514)).normalized())
		var tip := Quaternion(b, (to * Vector3(.094 * sign_x, -.175, -.98)).normalized())
		# Roll across the folded first finger, short of the knuckle. A shaft between fingers and palm keeps the
		# thumb elsewhere.
		var a1 := Quaternion(a, (to * Vector3(-.666 * sign_x, -.704, .284)).normalized())
		var a2 := Quaternion(b, (to * Vector3(-.49 * sign_x, -.856, -.16)).normalized())
		var a3 := Quaternion(b, (to * Vector3(.09 * sign_x, -.523, -.85)).normalized())
		data[s * 6] = first
		data[s * 6 + 1] = first.inverse() * second
		data[s * 6 + 2] = second.inverse() * tip
		data[s * 6 + 3] = a1
		data[s * 6 + 4] = a1.inverse() * a2
		data[s * 6 + 5] = a2.inverse() * a3
	return data


## After the fingers are curled: the further the first finger is folded, the further the thumb comes over it.
static func oppose(rig: Rig, grips: Array[Quaternion]) -> void:
	for s in 2:
		if rig.bone[Rig.finger(s, 0, 2)] < 0: continue
		var angle: float = rig.q[Rig.finger(s, 1)].get_angle()
		var curl := smoothstep(.28, 1.15, angle)
		if curl <= .001: continue
		var empty := smoothstep(1.18, 1.445, angle)
		for i in 3:
			var joint := Rig.finger(s, 0, i)
			var goal: Quaternion = grips[s * 6 + i].slerp(grips[s * 6 + 3 + i], empty)
			rig.rot(joint, rig.q[joint].slerp(goal, curl))
