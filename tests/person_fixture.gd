extends "res://addons/anka_world/people/people.gd"
## Invented dimensions and clips. Only the parts come from here. The library builds
## the actual skinned actor, with its player and contacts, in the usual way.
## Fixture.new(size).person({"like": "guest"}) faces +Z. Read actor.rig for the bones.
const SIZES := [0.8, 1.1]
const HIPS := 0.87
const FPS := 24

var body := Part.new()
var _size: float
var _surface := SurfaceTool.new()


func _init(factor: float) -> void:
	super("res://no-library-installed")
	_size = factor
	looks.guest = {"body": "test"}
	body.about = {"name": "test", "height": 1.7 * factor, "bones": [], "parents": [], "at": [],
		"measures": {"seat": 0.1 * factor, "sits": []}, "textures": {}, "clips": {}}
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_bone("Hips", "", Vector3(0, HIPS, 0))
	_bone("Spine", "Hips", Vector3(0, 1, 0))
	_bone("Chest", "Spine", Vector3(0, 1.16, 0))
	_bone("UpperChest", "Chest", Vector3(0, 1.32, 0))
	_bone("Neck", "UpperChest", Vector3(0, 1.43, 0))
	_bone("NeckTwist", "Neck", Vector3(0, 1.46, 0))
	_bone("Head", "Neck", Vector3(0, 1.51, 0))
	_box("Hips", Vector3(0, 1.09, 0), Vector3(0.34, 0.62, 0.20))
	_box("Neck", Vector3(0, 1.44, 0), Vector3(0.1, 0.1, 0.1))
	_box("Head", Vector3(0, 1.59, 0), Vector3(0.17, 0.22, 0.18))
	_box("Head", Vector3(0, 1.58, 0.1), Vector3(0.04, 0.05, 0.04))
	_side("Left", 1.0)
	_side("Right", -1.0)
	body.surfaces.body = {"arrays": _surface.commit_to_arrays(), "shapes": {}, "lods": {}}
	body.clips = AnimationLibrary.new()
	for action in ["Idle", "Walk", "Sit", "SitDown", "Rise", "Turn"]:
		_clip(action)


func offers(id: String) -> bool:
	return looks.has(id)


func part(id: String) -> Resource:
	return body if id in ["body.test", "clips.f"] else null


func _point(p: Vector3) -> Array:
	return [p.x * _size, p.y * _size, p.z * _size]


func _bone(id: String, parent: String, at: Vector3) -> void:
	body.about.parents.append(body.about.bones.find(parent))
	body.about.bones.append(id)
	body.about.at.append(_point(at))


func _box(bone: String, at: Vector3, extent: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = extent
	var a := box.get_mesh_arrays()
	_surface.set_bones([body.about.bones.find(bone), 0, 0, 0])
	_surface.set_weights([1.0, 0.0, 0.0, 0.0])
	for i in a[Mesh.ARRAY_INDEX]:
		_surface.set_normal(a[Mesh.ARRAY_NORMAL][i])
		_surface.add_vertex((at + a[Mesh.ARRAY_VERTEX][i]) * _size)


func _side(s: String, d: float) -> void:
	var x := 0.1 * d
	_bone(s + "Eye", "Head", Vector3(0.035 * d, 1.62, 0.09))
	_bone(s + "Shoulder", "UpperChest", Vector3(x, 1.35, 0))
	_bone(s + "UpperArm", s + "Shoulder", Vector3(0.2 * d, 1.35, 0))
	_bone(s + "LowerArm", s + "UpperArm", Vector3(0.27 * d, 1.06, -0.035))
	_bone(s + "Hand", s + "LowerArm", Vector3(0.29 * d, 0.81, 0.05))
	for i in Actor.FINGERS.size():
		var parent := s + "Hand"
		for j in Actor.PARTS.size():
			var id: String = s + Actor.FINGERS[i] + Actor.PARTS[j]
			_bone(id, parent, Vector3(0.29 * d, 0.73 - 0.032 * j, 0.07 - 0.02 * i))
			parent = id
	_bone(s + "UpperLeg", "Hips", Vector3(x, HIPS, 0))
	_bone(s + "LowerLeg", s + "UpperLeg", Vector3(x, 0.47, 0.04))
	_bone(s + "Foot", s + "LowerLeg", Vector3(x, 0.07, 0))
	_bone(s + "Toes", s + "Foot", Vector3(x + 0.011 * d, 0.025, 0.15))
	for limb in ["UpperArm", "LowerArm", "UpperLeg", "LowerLeg"]:
		var id: String = s + limb
		var a: Array = body.about.at[body.about.bones.find(id)]
		var p := Vector3(a[0], a[1], a[2]) / _size
		var ends := ["1", "2"] if limb == "LowerArm" else ["0", "1"]
		for end in ([""] if limb == "LowerLeg" else ends):
			_bone(id + "Twist" + end, id, p)
	body.about.measures[s] = {"heel": _point(Vector3(x, 0, -0.055)), "ball": _point(Vector3(x, 0, 0.15)),
		"toe": _point(Vector3(x + d * 0.017, 0, 0.18)), "palm": [-d, 0, 0], "depth": 0.012 * _size}
	_box(s + "UpperArm", Vector3(0.23 * d, 1.21, 0), Vector3(0.11, 0.33, 0.11))
	_box(s + "LowerArm", Vector3(0.27 * d, 0.94, 0), Vector3(0.08, 0.26, 0.09))
	_box(s + "Hand", Vector3(0.29 * d, 0.74, 0.05), Vector3(0.05, 0.16, 0.09))
	_box(s + "UpperLeg", Vector3(x, 0.67, 0.02), Vector3(0.14, 0.4, 0.15))
	_box(s + "LowerLeg", Vector3(x, 0.27, 0.02), Vector3(0.11, 0.4, 0.11))
	_box(s + "Foot", Vector3(x, 0.045, 0.06), Vector3(0.11, 0.09, 0.24))


func _track(clip: Animation, path: String, keys: Array) -> void:
	var track := clip.add_track(Animation.TYPE_POSITION_3D if keys[0] is Vector3 else Animation.TYPE_ROTATION_3D)
	clip.track_set_path(track, NodePath(path))
	for i in keys.size(): clip.track_insert_key(track, float(i) / (keys.size() - 1), keys[i])


func _clip(action: String) -> void:
	var clip := Animation.new()
	var info := {"loop": action in ["Idle", "Walk", "Sit"]}
	if info.loop: clip.loop_mode = Animation.LOOP_LINEAR
	if action == "Idle": info.merge({"group": "idle", "stand": true})
	if action == "Sit": info.group = "sit idle"
	if action == "Turn":
		info.turns = PI / 2
		_track(clip, ".", [Vector3.ZERO, Vector3.BACK * 0.45 / (HIPS * _size)])
		_track(clip, ".", [Quaternion.IDENTITY, Quaternion(Vector3.UP, PI / 2)])
	var walk := action == "Walk"
	if walk:
		info.merge({"speed": 1.2, "stride": 1.2, "fps": FPS, "down": PackedByteArray()})
		clip.set_meta("speed", info.speed)
	var hips := []
	for i in (FPS + 1 if walk else 2):
		var t := float(i) / (FPS if walk else 1)
		var sit: float = {"Sit": 1.0, "SitDown": t, "Rise": 1.0 - t}.get(action, 0.0)
		var low := 0.055 * pow(cos(TAU * t), 2) if walk else 0.0
		hips.append(Vector3(0, HIPS - low - 0.32 * sit, -0.315 * sit) / HIPS)
		if walk:
			var left := int(t < 0.5)
			info.down.append_array(PackedByteArray([left, left, 1 - left, 1 - left]))
	_track(clip, "Skeleton3D:Hips", hips)
	_track(clip, "Skeleton3D:Hips", [Quaternion.IDENTITY, Quaternion.IDENTITY])
	for s in Actor.SIDES:
		var thigh := []
		var shin := []
		var foot := []
		for i in hips.size():
			var phase := TAU * i / FPS + (0.0 if s == "Left" else PI)
			var bend: float = maxf(-sin(phase), 0.0) * 0.85 if walk else -hips[i].z * HIPS / 0.315 * PI / 2
			var swing := -0.38 * cos(phase) - bend / 2 if walk else -bend
			thigh.append(Quaternion(Vector3.RIGHT, swing))
			shin.append(Quaternion(Vector3.RIGHT, bend))
			foot.append(Quaternion(Vector3.RIGHT, -swing - bend))
		_track(clip, "Skeleton3D:" + s + "UpperLeg", thigh)
		_track(clip, "Skeleton3D:" + s + "LowerLeg", shin)
		_track(clip, "Skeleton3D:" + s + "Foot", foot)
	body.about.clips[action] = info
	body.clips.add_animation(action, clip)
