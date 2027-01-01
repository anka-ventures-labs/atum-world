extends SceneTree
## A pair on a kerb and a lone walker in an aisle, across the seams of the furniture grid.
const Strollers := preload("res://addons/anka_world/streets/strollers.gd")

class Path extends "res://addons/anka_world/streets/footing.gd":
	var raised := false
	var narrow := false
	func kind(x: float, z: float) -> int:
		if narrow and x > 28 and absf(z) > 0.25: return HOUSE
		return FLUSH if raised and z > 0.5 else RAISED


func _initialize() -> void:
	var failed := false
	for street in [true, false]:
		var ground := Path.new()
		ground.raised = street
		ground.furnish([[16, 0, 1.1, 0.52, 0.17]], [[7.98, 0.05, 0.18], [23.9, -0.2, 0.1]])
		var crowd := Strollers.new()
		if "avoid_furniture" in crowd: crowd.set("avoid_furniture", true)
		crowd.setup({"lines": [{"kind": "sidewalk", "points": [0, 0, 40, 0]}]}, ground)
		crowd.count = 2 if street else 1
		crowd.standing = 0
		crowd.pace = Vector2(1.3, 1.3)
		for i in crowd.count:
			var one := crowd._person([0, 2.0], -0.62 * i)
			one.merge({"sense": 1.0, "yaw": -PI / 2, "body": Vector3(2, 0, -0.62 * i)}, true)
			one.at = Transform3D(Basis(Vector3.UP, one.yaw), one.body)
			if i: one.with = crowd.people[0].id
			crowd.people.append(one)
		var closest := INF
		var apart := INF
		var road := 0
		var turn := 0.0
		for frame in 1320:
			crowd.step(1.0 / 60, Vector3(15, 0, 0) if street else Vector3(60, 0, 0))
			if street: apart = minf(apart, crowd.people[0].at.origin.distance_to(crowd.people[1].at.origin))
			for one in crowd.people:
				var p := Vector2(one.at.origin.x, one.at.origin.z)
				var yaw: float = one.at.basis.get_euler().y
				turn = maxf(turn, absf(angle_difference(one.get("last", yaw), yaw)))
				one.last = yaw
				road += int(ground.kind(p.x, p.y) == ground.FLUSH)
				closest = minf(closest, minf(p.distance_to(Vector2(7.98, 0.05)) - 0.18, p.distance_to(Vector2(23.9, -0.2)) - 0.1))
				closest = minf(closest, ((p - Vector2(16, 0)).rotated(0.17).abs() - Vector2(1.1, 0.52)).max(Vector2.ZERO).length())
		print("street ", street, " clearance ", closest, " apart ", apart, " road ", road, " max turn ", rad_to_deg(turn), " positions ", crowd.people.map(func(p): return p.body))
		if apart < 0.42 or closest < 0.25 or road or turn > 0.07 or crowd.people.any(func(p): return p.body.x < 27): failed = true
		if not street:
			# Close the aisle across its full width. The walker should come back out.
			ground.narrow = true
			ground.furnish([[34, 0, 0.25, 1, 0]])
			for i in 600: crowd.step(1.0 / 60, Vector3(32, 0, 0))
			if crowd.people[0].body.x > 31 or crowd.people[0].sense > 0: failed = true
	if not failed: print("ANKA PAVEMENT OK")
	quit(int(failed))
