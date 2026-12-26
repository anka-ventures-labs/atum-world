extends RefCounted
## Cumulative damage while a nearby wreck is under rigid-body control.
## Distances follow the car's measured pivots. Loads, wear curves and the
## mass of the released wheel are estimates, not specifications.
const HUB_WORK := 395000. # J of effective impact work centred on one corner
const DRIVE_WORK := 500000. # J at the centre of the front subframe
const WHEEL_MASS := 31. # kg
var loose := {} # wheel id -> world-space RigidBody3D
var damage := {} # estimated wear of that wheel's suspension and axle, 0..1
var power := 1. # available fraction of drive force
var _drive := 0.
# 6.0, independent drive units. Values are cumulative strain, before
# the common power bus loss (_drive) and the individual corner losses.
var _axles := Vector2.ZERO
var _split := false
var axle_power := Vector2.ONE
var _available := {}
var _pending := {}
var _base_mass := 0.

func setup(shell) -> void:
	_base_mass = shell.mass
	_split = shell.dynamics6
	for key in shell.wheels: damage[key] = 0.
	if _split: _refresh(shell)


# A connected drive unit can only send torque to surviving wheels.
# A disabled hub doesn't redirect its requested quarter to the others.
func _refresh(shell) -> void:
	var bus := 1. - smoothstep(.035, 1., _drive)
	for i in 2: axle_power[i] = bus * (1. - smoothstep(.02, 1., _axles[i]))
	power = 0.
	for key in shell.wheels:
		var w: Dictionary = shell.wheels[key]
		var enabled: bool = not (w.failed or loose.has(key) or _pending.has(key) or damage[key] > .68)
		var scale: float = axle_power[0 if w.at.z < 0. else 1.] * (1. - damage[key]) if enabled else 0.
		_available[key] = scale
		power += .25 * scale


func connected(key: String) -> float:
	return _available[key]



# Account once per impact, never per manifold point or resting contact.
func impact(shell, point: Vector3, normal: Vector3, work: float) -> void:
	if work < 4000. or absf(normal.y) > .8: return
	var hard := maxf(0., work - 4000.)
	if _split:
		# Work near an end loads the struck axle first. A severe intrusion
		# can disable the common supply even if the other axle is intact.
		# Resistances and thresholds are gameplay estimates.
		var end := 0 if point.z < 0. else 1
		var inward := -signf(point.z) * normal.z
		var through := 1. - smoothstep(.65, 1.4, absf(point.x))
		if inward > .35 and absf(point.z) > .6:
			var strain := hard * inward * (.55 + .45 * through) / DRIVE_WORK
			_axles[end] += strain * 1.83
			_drive += strain * .63
		elif absf(normal.x) > .65:
			var at_axle := smoothstep(.5, 1.25, absf(point.z))
			_axles[end] += .33 * hard * at_axle / DRIVE_WORK
			_drive += .44 * hard * (1. - at_axle) / DRIVE_WORK
	elif normal.z > .45 and point.z < -.6:
		var centre := 1. - smoothstep(.18, 1.05, absf(point.x))
		_drive += hard * normal.z * (.34 + .66 * centre) / DRIVE_WORK
		power = 1. - smoothstep(.035, 1., _drive)
	for key in shell.wheels:
		if loose.has(key) or _pending.has(key): continue
		var at: Vector3 = shell.wheels[key].at
		var delta := point - at
		# A side hit at the axle can shear a hub. A hit at the middle
		# of a door spends nearly all its work on the body instead.
		var across := 1. - smoothstep(.20, 1.23, absf(delta.x))
		var along := 1. - smoothstep(.68, 1.48, absf(delta.z))
		var height := 1. - smoothstep(.38, .92, absf(delta.y))
		var share := across * along * height
		if share < .03: continue
		var shift: Vector3 = shell.car.wreck.wheel(key) if shell.car.wreck else Vector3.ZERO
		var local := hard * share / HUB_WORK
		# Setback and incident work describe the same event, so use
		# the larger of the two estimates. Later hits add new work.
		var strain := smoothstep(.04, .345, shift.length())
		damage[key] = minf(1., maxf(damage[key] + local, strain))
		if damage[key] >= 1.:
			_pending[key] = shell._before + shell._spin.cross(shell.global_basis * (at - shell.center_of_mass))
	if _split: _refresh(shell)


func step(shell) -> void:
	for key in _pending:
		var wheel := _release(shell, key, _pending[key])
		shell.panel_lost.emit(key, wheel)
	_pending.clear()
	for key in shell.wheels:
		var w: Dictionary = shell.wheels[key]
		if loose.has(key): continue
		var by: Vector3 = shell.car.wreck.wheel(key) if shell.car.wreck else Vector3.ZERO
		var centre: Vector3 = w.center + by + Vector3.UP * (.055 * damage[key] + (.057 if w.failed else 0.))
		if w.stop.position != centre: w.stop.position = centre
	if _split: _refresh(shell)


func _release(shell, key: String, carried: Vector3, restoring := false) -> RigidBody3D:
	var car = shell.car
	var w: Dictionary = shell.wheels[key]
	var at: Vector3 = w.at
	var radius: float = car.sheet.parts[key].radius
	w.stop.disabled = true
	w.failed = true
	var wheel := RigidBody3D.new()
	wheel.top_level = true
	wheel.name = "Released_" + key
	wheel.collision_layer = shell.collision_layer
	wheel.collision_mask = shell.collision_mask
	wheel.mass = minf(WHEEL_MASS, _base_mass * .02)
	shell.mass -= wheel.mass
	wheel.continuous_cd = true
	wheel.physics_material_override = PhysicsMaterial.new()
	wheel.physics_material_override.friction = .83
	wheel.physics_material_override.bounce = .28
	var shape := CollisionShape3D.new()
	var tyre := CylinderShape3D.new()
	tyre.radius = radius
	tyre.height = radius * .68
	shape.rotation.z = PI * .5
	shape.shape = tyre
	wheel.add_child(shape)
	# Wheel mesh vertices are in car coordinates. Take a copy so repair
	# restores the original assets and further dents cannot bend the rim.
	for mesh in car.body.parts.get(key, []):
		var copy := MeshInstance3D.new()
		copy.mesh = mesh.mesh
		copy.position = -at
		if mesh.material_override:
			copy.material_override = mesh.material_override.duplicate()
			if copy.material_override is ShaderMaterial:
				copy.material_override.set_shader_parameter("tyre_plane", Vector4.ZERO)
		wheel.add_child(copy)
		mesh.visible = false
	var side: Vector3 = shell.global_basis.x * signf(at.x)
	var spin: Vector3 = shell.global_basis.x * carried.dot(shell.global_basis.z) / radius
	wheel.transform = Transform3D(shell.global_basis, shell.to_global(at) + side * .10)
	# Most forward motion is spent in the collision. A sideways impulse
	# separates the wheel from the arch, with a small recoil on the car.
	var velocity: Vector3 = shell.linear_velocity + shell.angular_velocity.cross(shell.global_basis * (at - shell.center_of_mass))
	var kick := (carried - velocity).limit_length(4.) * .55 + side * 3.15 + Vector3.UP * 1.65
	wheel.linear_velocity = velocity + kick
	wheel.angular_velocity = spin.limit_length(62.) + shell.global_basis.z * signf(at.x) * 2.4
	wheel.angular_damp = .24
	shell.add_child(wheel)
	wheel.add_collision_exception_with(shell)
	if not restoring: shell.apply_impulse(-kick * wheel.mass, shell.global_basis * at)
	loose[key] = wheel
	return wheel


func state() -> Dictionary:
	var out := {}
	for key in loose:
		var wheel: RigidBody3D = loose[key]
		if is_instance_valid(wheel):
			out[key] = [wheel.global_transform, wheel.linear_velocity, wheel.angular_velocity]
	# A caller can save from the collision signal, one physics step
	# before it is safe to spawn the released wheel.
	var snapshot := {"drive":_drive, "damage":damage.duplicate(), "pending":_pending.duplicate(), "loose":out}
	if _split: snapshot.axles = _axles
	return snapshot


func restore(shell, data: Dictionary) -> void:
	reset(shell)
	_drive = data.get("drive", 0.)
	_axles = data.get("axles", Vector2.ZERO)
	power = 1. - smoothstep(.035, 1., _drive)
	for key in damage:
		damage[key] = data.get("damage", {}).get(key, 0.)
		if _split:
			# The restored car can be parked even if take() launched it at speed.
			# A handoff can also read power before the first suspension tick.
			var w: Dictionary = shell.wheels[key]
			w.tread = -shell.global_basis.z.dot(shell.linear_velocity)
			w.slip = 0.
			var wreck = shell.car.wreck
			w.failed = damage[key] > .68 or (wreck != null and wreck.wheel(key).length() >= wreck.FAILURE)
		if data.get("pending", {}).has(key): _pending[key] = data.pending[key]
		if not data.get("loose", {}).has(key): continue
		var row: Array = data.loose[key]
		var wheel := _release(shell, key, Vector3.ZERO, true)
		wheel.global_transform = row[0]
		wheel.linear_velocity = row[1]
		wheel.angular_velocity = row[2]
	if _split: _refresh(shell)


func reset(shell) -> void:
	for key in loose:
		if is_instance_valid(loose[key]): loose[key].queue_free()
		for mesh in shell.car.body.parts.get(key, []): mesh.visible = true
		shell.wheels[key].stop.disabled = false
	for key in damage:
		damage[key] = 0.
		shell.wheels[key].failed = false
		shell.wheels[key].erase("deflect")
		shell.wheels[key].stop.position = shell.wheels[key].center
	loose.clear()
	_pending.clear()
	shell.mass = _base_mass
	_drive = 0.
	_axles = Vector2.ZERO
	power = 1.
	if _split: _refresh(shell)
