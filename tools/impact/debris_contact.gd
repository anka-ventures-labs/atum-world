extends RefCounted
## Detached wheels and road furniture already exchange momentum through
## Jolt. Read actual contacts to put the lost work into a pane or panel.
const Shell := preload("res://addons/anka_world/vehicles/free_chassis.gd")
const Prop := preload("res://addons/anka_world/roadside/furniture.gd")
const Pane := preload("res://addons/anka_world/breaking/pane.gd")
const Chunk := preload("res://addons/anka_world/breaking/chunk.gd")
var hits := 0
var dents := 0
var _before := {}
var _cold := {}
var _last := -1.

# A wheel can reach a neighbour before its first full flight step.
func track(wheel: RigidBody3D) -> void:
	wheel.max_contacts_reported = maxi(6,wheel.max_contacts_reported)
	_before[wheel.get_instance_id()] = wheel.linear_velocity

func tick(run, dt: float) -> void:
	if dt <= 0. or run.clock == _last: return
	_last = run.clock
	var now := {}
	for car in run.cars:
		now[car.get_instance_id()] = car.linear_velocity
		if not car.mechanics: continue
		for wheel in car.mechanics.loose.values(): _watch(run,wheel,now)
	for item in run.fixtures:
		if not item.broken: continue
		_watch(run,item.body,now)
		for part in item.pieces: _watch(run,part,now)
	_before = now
	for key in _cold.keys():
		if run.clock >= _cold[key]: _cold.erase(key)

func _watch(run, piece: RigidBody3D, now: Dictionary) -> void:
	if not is_instance_valid(piece) or piece.freeze or piece.is_queued_for_deletion(): return
	if piece.max_contacts_reported < 6: piece.max_contacts_reported = 6
	var id := piece.get_instance_id()
	now[id] = piece.linear_velocity
	if not _before.has(id) or piece.sleeping: return
	var state := PhysicsServer3D.body_get_direct_state(piece.get_rid())
	if not state: return
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i)
		if not is_instance_valid(other): continue
		var glass: bool = other is Chunk and other.held and other.thing is Pane
		if not glass and not other is Shell and not other is Prop.Mount: continue
		var target: int = other.thing.get_instance_id() if glass else other.get_instance_id()
		# A second loose object is already free of its bolts. Count
		# only strikes on the fixture that was standing last tick.
		if other is Prop.Mount and (_before.has(target) or other.get_parent() == piece.get_parent()): continue
		var pair := [id,target]
		if _cold.has(pair):
			_cold[pair] = run.clock + .20
			continue
		var n := -state.get_contact_local_normal(i)
		var at := state.get_contact_collider_position(i)
		var v: Vector3 = _before[id] - _before.get(target,Vector3.ZERO)
		var closing := v.dot(n)
		if closing < 3.: continue
		var impulse := absf(state.get_contact_impulse(i).dot(n))
		var work := .5 * minf(impulse, piece.mass * closing) * closing
		if work < 10.: continue
		_cold[pair] = run.clock + .20
		if glass:
			if other.thing.shattered: continue
			other.thing.strike(at,n,work,.09,other)
		elif other is Shell:
			# The chassis spends the strongest approach in its own
			# callback. Only fill a missed contact or an intact skin.
			# A grazing impulse can set the lock without making a dent.
			if other.car.wreck and (not other._recent.has(id) or other.car.wreck.whole()):
				var result: Dictionary = other.car.wreck.hit({"kind":"blunt","at":at,"way":n,"energy":work},other.global_transform)
				if result.crush or result.broke: dents += 1
				other._recent[id] = other.REBOUND
		# Fixture mounts measure the transferred kinetic energy and
		# release their bolts independently in _integrate_forces.
		hits += 1
		run.record("debris",at,clampf(work/2400.,.12,1.))
