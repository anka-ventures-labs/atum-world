extends SceneTree
## Replacing a block repeatedly must not leave its obsolete bodies in front of the current one.

const Solid := preload("res://addons/anka_world/streets/solid.gd")


func _initialize() -> void:
	var solid := Solid.new()
	var section: Node3D = null
	var old := []
	for i in 12:
		if section:
			solid._left("block")
			section.free()
		section = Node3D.new()
		var part := MeshInstance3D.new()
		part.set_meta("triangles", PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.BACK]))
		section.add_child(part)
		solid._came("block", section)
		old.append(solid.bodies.block)
	var current: StaticBody3D = old.pop_back()
	while solid._sorting.any(func(row): return not WorkerThreadPool.is_task_completed(row[0])):
		await process_frame
	solid._process(0.0)
	var ok := solid.whole() and current.get_parent() == section and not old.any(is_instance_valid)
	if ok: print("ANKA SOLID JUMPS OK")
	else: push_error("Completed bodies for departed blocks delayed the replacement")
	solid.free()
	section.free()
	quit(0 if ok else 1)
