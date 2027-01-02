extends RefCounted
## The only file of the solver that reads or writes a Skeleton3D.
##
## The solver works on a virtual body: the canonical joints below, every one at rest with no turn of its own, in the
## space of the figure (+Z ahead, +X to the left, Y up) and in reference metres, which are the metres of the figure
## divided by `scale`. A joint of the real skeleton may be turned at rest any way it likes, may hang under bones the
## solver does not know, and may be missing: what the virtual joint is turned from rest, the real one is turned from
## its own rest, through its own posed parent. No node and no bone is ever scaled.
##
##   var rig := Rig.new()
##   if rig.setup(skeleton, figure, "humanoid"): ...        # false when a limb is not all there
##   rig.rot(Rig.HEAD, q)   rig.at(Rig.HEAD)   rig.basis(Rig.HEAD)
##   rig.flush(1.0)                                         # writes the real bones
##
## Cost: setup once for a skeleton, about 0.2 ms. `flush` writes at most 52 rotations and one position.
const Motions := preload("../motions.gd")

const PELVIS := 0
const SPINE := 1
const SPINE1 := 2
const SPINE2 := 3
const NECK := 4
const HEAD := 5
## An arm is 19 joints from its collar, the right one first: collar, upper arm, forearm, hand, then five fingers of
## three joints, the thumb first. A leg is four: thigh, calf, foot, toes.
const ARM := 6
const ARM_N := 19
const UPPER := 1
const FORE := 2
const HAND := 3
const FINGER := 4
const LEG := 44
const LEG_N := 4
const CALF := 1
const FOOT := 2
const TOE := 3
const COUNT := 52
## Joints without which nobody can fight. Everything else may be absent.
const NEEDED := [PELVIS, HEAD, ARM + UPPER, ARM + FORE, ARM + HAND, ARM + ARM_N + UPPER, ARM + ARM_N + FORE, ARM + ARM_N + HAND,
	LEG, LEG + CALF, LEG + FOOT, LEG + LEG_N, LEG + LEG_N + CALF, LEG + LEG_N + FOOT]
## Where a joint is put when the skeleton has none, from the joint above and in reference metres: the ball of a foot
## and the knuckle of the middle finger as the Rocketbox adult has them. Stand-ins for a measurement that cannot be made.
const BALL := Vector3(0.0, -0.091, 0.135)
const KNUCKLE := 0.0956

static var _names := {}

var skeleton: Skeleton3D
var figure: Node3D
var ok := false
## The names that were found on this skeleton, as names() gives them.
var map := {}
## Metres of the figure for one reference metre.
var scale := 1.0
## Real bone of each joint, or -1.
var bone := PackedInt32Array()
var parent := PackedInt32Array()
var last := PackedInt32Array()
## From the joint above to this one at rest, in reference metres.
var v := PackedVector3Array()
## The rest of every joint in the space of the figure, in metres.
var rest_at := PackedVector3Array()
var q: Array[Quaternion] = []
## Where the hips are, in reference metres and in the space of the figure.
var hips := Vector3.ZERO
var lacks_toes := [false, false]
var lacks_collar := [false, false]
var lacks_fingers := [false, false]

var _gb: Array[Basis] = []
var _go := PackedVector3Array()
var _dirty := PackedByteArray()
var _pre: Array[Quaternion] = []
var _post: Array[Quaternion] = []
var _above := PackedInt32Array()
var _out: Array[Quaternion] = []
var _held := PackedInt32Array()
var _held_rest: Array[Quaternion] = []
var _to_figure := Transform3D.IDENTITY
var _to_rig := Transform3D.IDENTITY
var _hips_parent := -1
var _hips_out := Vector3.ZERO
var _turn := Basis.IDENTITY
var _rest_back: Array[Basis] = []


static func arm(side: int, part := 0) -> int: return ARM + ARM_N * side + part
static func leg(side: int, part := 0) -> int: return LEG + LEG_N * side + part
static func finger(side: int, digit: int, joint := 0) -> int: return ARM + ARM_N * side + FINGER + digit * 3 + joint


## The names a joint may have, for "humanoid", "rocketbox", "raw", a dictionary of {canonical: actual}, or "" to try them all.
static func names(kind) -> Dictionary:
	if kind is Dictionary: return kind
	var key := str(kind)
	if _names.has(key): return _names[key]
	var out := Motions.humanoid()
	out["L Toe0"] = "LeftToes"
	out["R Toe0"] = "RightToes"
	match key:
		"rocketbox":
			for id in out.keys(): out[id] = "Bip01_" + str(id).replace(" ", "_")
		"raw":
			for id in out.keys(): out[id] = id
		"raw_bip":
			for id in out.keys(): out[id] = "Bip01 " + str(id)
	_names[key] = out
	return out


## For People.Wrists and whatever else asks for humanoid names: the bone of this skeleton for each of them.
func humanoid_names() -> Dictionary:
	var out := {}
	var usual := names("humanoid")
	for id in usual:
		if map.has(id) and str(map[id]) != str(usual[id]): out[usual[id]] = map[id]
	return out


static func _canonical(i: int) -> String:
	if i < ARM: return ["Pelvis", "Spine", "Spine1", "Spine2", "Neck", "Head"][i]
	if i < LEG:
		var side := "R" if i < ARM + ARM_N else "L"
		var part := (i - ARM) % ARM_N
		if part < FINGER: return side + " " + ["Clavicle", "UpperArm", "Forearm", "Hand"][part]
		@warning_ignore("integer_division")
		return "%s Finger%d%s" % [side, (part - FINGER) / 3, ["", "1", "2"][(part - FINGER) % 3]]
	return ("R " if i < LEG + LEG_N else "L ") + ["Thigh", "Calf", "Foot", "Toe0"][(i - LEG) % LEG_N]


static func _above_of(i: int) -> int:
	if i == PELVIS: return -1
	if i < ARM: return i - 1
	if i < LEG:
		var part := (i - ARM) % ARM_N
		if part == 0: return SPINE2
		if part <= HAND: return i - 1
		return i - 1 if (part - FINGER) % 3 > 0 else i - part + HAND
	return PELVIS if (i - LEG) % LEG_N == 0 else i - 1


## False, and nothing is kept, when a limb or the hips or the head have no bone. `kind` as for names().
func setup(on: Skeleton3D, within: Node3D = null, kind = "", height := 0.0) -> bool:
	ok = false
	skeleton = on
	figure = within if within != null else on
	if not is_instance_valid(on): return false
	map = {}
	for try in ([kind] if (kind is Dictionary or str(kind) != "") else ["humanoid", "rocketbox", "raw", "raw_bip"]):
		map = names(try)
		if on.find_bone(str(map.get("Pelvis", ""))) >= 0 and on.find_bone(str(map.get("L Thigh", ""))) >= 0: break
	bone.resize(COUNT)
	parent.resize(COUNT)
	last.resize(COUNT)
	v.resize(COUNT)
	rest_at.resize(COUNT)
	_go.resize(COUNT)
	_dirty.resize(COUNT)
	_above.resize(COUNT)
	q.resize(COUNT)
	_gb.resize(COUNT)
	_pre.resize(COUNT)
	_post.resize(COUNT)
	_out.resize(COUNT)
	_rest_back.resize(COUNT)
	for i in COUNT:
		_rest_back[i] = Basis.IDENTITY
		_pre[i] = Quaternion.IDENTITY
		_post[i] = Quaternion.IDENTITY
		bone[i] = on.find_bone(str(map.get(_canonical(i), "")))
		parent[i] = _above_of(i)
		q[i] = Quaternion.IDENTITY
		_gb[i] = Basis.IDENTITY
		_out[i] = Quaternion.IDENTITY
		_dirty[i] = 1
	for i: int in NEEDED:
		if bone[i] < 0: return false
	# From the skeleton to the figure, through whatever nodes lie between. Neither needs to be in the tree.
	_to_figure = Transform3D.IDENTITY
	var node: Node = on
	while node != null and node != figure:
		if node is Node3D: _to_figure = (node as Node3D).transform * _to_figure
		node = node.get_parent()
	if node == null: _to_figure = Transform3D.IDENTITY
	_to_rig = _to_figure.affine_inverse()
	_turn = _to_figure.basis.orthonormalized()
	for s in 2:
		lacks_toes[s] = bone[leg(s, TOE)] < 0
		lacks_collar[s] = bone[arm(s)] < 0
		lacks_fingers[s] = bone[finger(s, 2)] < 0
	var head_y := (_to_figure * on.get_bone_global_rest(bone[HEAD]).origin).y
	scale = maxf(0.2, (height / 1.81) if height > 0.0 else head_y / 1.587)
	# A skeleton may hang its thighs on the spine or its collars on the neck. The virtual body hangs them the same way,
	# so that a joint is where the real bone will be.
	var joint_of := {}
	for i in COUNT:
		if bone[i] >= 0: joint_of[bone[i]] = i
	_held.clear()
	_held_rest.clear()
	for i in COUNT:
		var b := bone[i]
		if b < 0 or i == PELVIS: continue
		var real := on.get_bone_parent(b)
		var between := []
		while real >= 0 and not joint_of.has(real):
			between.append(real)
			real = on.get_bone_parent(real)
		if real < 0: continue
		parent[i] = joint_of[real]
		# Bones between two joints stay as they are at rest, or the length of the limb would change.
		for held: int in between:
			if _held.has(held): continue
			_held.append(held)
			_held_rest.append(on.get_bone_rest(held).basis.get_rotation_quaternion())
	for i in COUNT: last[i] = i
	for i in range(COUNT - 1, 0, -1):
		var above := parent[i]
		while above >= 0:
			last[above] = maxi(last[above], last[i])
			above = parent[above]
	_measure_rest()
	for i in COUNT:
		var b := bone[i]
		# The nearest joint above that has a bone: what this one is turned against when it is written.
		var above := parent[i]
		while above >= 0 and bone[above] < 0: above = parent[above]
		_above[i] = maxi(above, 0)
		if b < 0: continue
		var real := on.get_bone_parent(b)
		var under := Basis.IDENTITY if real < 0 else on.get_bone_global_rest(real).basis.orthonormalized()
		_pre[i] = (_turn * under).get_rotation_quaternion().inverse()
		_post[i] = (_turn * on.get_bone_global_rest(b).basis.orthonormalized()).get_rotation_quaternion()
		_rest_back[i] = on.get_bone_global_rest(b).basis.orthonormalized().inverse()
	_hips_parent = on.get_bone_parent(bone[PELVIS])
	hips = rest_at[PELVIS] / scale
	ok = true
	return true


func _measure_rest() -> void:
	for i in COUNT:
		if bone[i] >= 0: rest_at[i] = _to_figure * skeleton.get_bone_global_rest(bone[i]).origin
	# A joint with no bone sits on the one above, or where the reference body has it.
	for i in COUNT:
		if bone[i] >= 0: continue
		var above := parent[i]
		rest_at[i] = rest_at[above] if above >= 0 else Vector3.ZERO
		if i >= LEG and (i - LEG) % LEG_N == TOE: rest_at[i] = rest_at[above] + BALL * scale
		elif i >= ARM and i < LEG:
			var part := (i - ARM) % ARM_N
			if part == 0:
				# No collar: it lies on the shoulder, so its turn carries over into the upper arm.
				rest_at[i] = rest_at[i + UPPER] if bone[i + UPPER] >= 0 else rest_at[SPINE2]
			elif part >= FINGER and (part - FINGER) % 3 == 0:
				var wrist := i - part + HAND
				var along := rest_at[wrist] - rest_at[wrist - 1]
				rest_at[i] = rest_at[wrist] + along.normalized() * KNUCKLE * scale
	for i in range(1, ARM):
		if bone[i] < 0: rest_at[i] = rest_at[parent[i]]
	for i in COUNT:
		v[i] = (rest_at[i] - (rest_at[parent[i]] if parent[i] >= 0 else Vector3.ZERO)) / scale


## Every joint back at rest, with the hips where they rest.
func reset() -> void:
	for i in COUNT:
		q[i] = Quaternion.IDENTITY
		_dirty[i] = 1
	hips = rest_at[PELVIS] / scale


func rot(i: int, to: Quaternion) -> void:
	q[i] = to.normalized()
	for k in range(i, last[i] + 1): _dirty[k] = 1


func put_hips(at_: Vector3) -> void:
	hips = at_
	for k in COUNT: _dirty[k] = 1


func _solve(i: int) -> void:
	var above := parent[i]
	if above < 0:
		_gb[i] = Basis(q[i])
		_go[i] = hips
	else:
		if _dirty[above]: _solve(above)
		var over: Basis = _gb[above]
		_gb[i] = over * Basis(q[i])
		_go[i] = _go[above] + over * v[i]
	_dirty[i] = 0


## Where a joint is and how it is turned from rest, in reference metres and in the space of the figure.
func at(i: int) -> Vector3:
	if _dirty[i]: _solve(i)
	return _go[i]


func basis(i: int) -> Basis:
	if _dirty[i]: _solve(i)
	return _gb[i]


## Writes the real bones. `share` below 1 is part of the way from the pose that is there, as when a fighter lets go.
func flush(share := 1.0) -> void:
	if not ok or share <= 0.0: return
	for i in COUNT:
		if _dirty[i]: _solve(i)
	var whole := share >= 0.999
	for k in _held.size():
		var held := _held[k]
		skeleton.set_bone_pose_rotation(held, _held_rest[k] if whole else skeleton.get_bone_pose_rotation(held).slerp(_held_rest[k], share))
	var root := bone[PELVIS]
	var under := Transform3D.IDENTITY if _hips_parent < 0 else skeleton.get_bone_global_pose(_hips_parent)
	var below := under.basis.orthonormalized()
	_hips_out = under.affine_inverse() * (_to_rig * (hips * scale))
	_out[PELVIS] = ((_turn * below).get_rotation_quaternion().inverse() * Quaternion(_gb[PELVIS]) * _post[PELVIS]).normalized()
	if whole:
		skeleton.set_bone_pose_position(root, _hips_out)
		skeleton.set_bone_pose_rotation(root, _out[PELVIS])
	else:
		skeleton.set_bone_pose_position(root, skeleton.get_bone_pose_position(root).lerp(_hips_out, share))
		skeleton.set_bone_pose_rotation(root, skeleton.get_bone_pose_rotation(root).slerp(_out[PELVIS], share))
	for i in range(1, COUNT):
		var b := bone[i]
		if b < 0: continue
		var turned: Basis = (_gb[_above[i]] as Basis).transposed() * (_gb[i] as Basis)
		var to: Quaternion = (_pre[i] * Quaternion(turned) * _post[i]).normalized()
		_out[i] = to
		skeleton.set_bone_pose_rotation(b, to if whole else skeleton.get_bone_pose_rotation(b).slerp(to, share))


## Writes what was last solved once more, on a tick that solves nothing. `moved` is where the figure was when it was
## solved, as the figure sees it now, so that the whole body and both shoes stay where they were in the world.
func again(moved: Transform3D, share := 1.0) -> void:
	if not ok or share <= 0.0: return
	var whole := share >= 0.999
	for k in _held.size():
		var held := _held[k]
		skeleton.set_bone_pose_rotation(held, _held_rest[k] if whole else skeleton.get_bone_pose_rotation(held).slerp(_held_rest[k], share))
	var root := bone[PELVIS]
	var under := Transform3D.IDENTITY if _hips_parent < 0 else skeleton.get_bone_global_pose(_hips_parent)
	var carried := moved.basis.orthonormalized()
	var place: Vector3 = under.affine_inverse() * (_to_rig * (moved * (hips * scale)))
	var turn: Quaternion = ((_turn * under.basis.orthonormalized()).get_rotation_quaternion().inverse() * Quaternion(carried * (_gb[PELVIS] as Basis)) * _post[PELVIS]).normalized()
	if whole:
		skeleton.set_bone_pose_position(root, place)
		skeleton.set_bone_pose_rotation(root, turn)
	else:
		skeleton.set_bone_pose_position(root, skeleton.get_bone_pose_position(root).lerp(place, share))
		skeleton.set_bone_pose_rotation(root, skeleton.get_bone_pose_rotation(root).slerp(turn, share))
	for i in range(1, COUNT):
		var b := bone[i]
		if b < 0: continue
		skeleton.set_bone_pose_rotation(b, _out[i] if whole else skeleton.get_bone_pose_rotation(b).slerp(_out[i], share))


## A turn laid over the bone as it is posed now, for a body that the solver does not own: `by` is in the space of the figure.
func nudge(i: int, by: Quaternion) -> void:
	var b := bone[i]
	if not ok or b < 0: return
	var real := skeleton.get_bone_parent(b)
	var under := Quaternion.IDENTITY if real < 0 else (_turn * skeleton.get_bone_global_pose(real).basis.orthonormalized()).get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(b, (under.inverse() * by * under * skeleton.get_bone_pose_rotation(b)).normalized())


## Where a real bone is now in the space of the figure, in metres: what a body shows that is not solved. INF without the bone.
func seen(i: int) -> Vector3:
	var b := bone[i]
	if not ok or b < 0: return Vector3.INF
	return _to_figure * skeleton.get_bone_global_pose(b).origin


## A place on a real bone, now and in the space of the figure, in metres. `local` is from the joint, in metres, along
## the axes of the figure as the bone has them at rest. INF without the bone.
func seen_at(i: int, local: Vector3) -> Vector3:
	var b := bone[i]
	if not ok or b < 0: return Vector3.INF
	var pose := skeleton.get_bone_global_pose(b)
	return _to_figure * (pose.origin + pose.basis.orthonormalized() * (_rest_back[i] * (_to_rig.basis * local)))


## The first of three joints that has a bone, as seen().
func seen_first(a: int, b: int, c: int) -> Vector3:
	return seen(a if bone[a] >= 0 else (b if bone[b] >= 0 else c))


## The figure in the world without any scale that somebody may have put on it: the solver never relies on one.
func place() -> Transform3D:
	if not is_instance_valid(figure): return Transform3D.IDENTITY
	var t := figure.global_transform if figure.is_inside_tree() else figure.transform
	return Transform3D(t.basis.orthonormalized(), t.origin)
