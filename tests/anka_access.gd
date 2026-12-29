extends SceneTree
## A long street past a harbour and a hillside service road with traffic on the left.
const Access := preload("res://addons/anka_world/streets/access.gd")

const Traffic := preload("res://addons/anka_world/streets/traffic.gd")
const Driver := preload("res://addons/anka_world/streets/driver.gd")

class Surface:
	extends "res://addons/anka_world/streets/footing.gd"
	var grade := 0.0
	func knows(x: float, z: float) -> bool:
		return absf(x) <= 48.0 and absf(z) <= 40.0
	func kind(x: float, z: float) -> int:
		return FLUSH if knows(x, z) else NOTHING
	func base(x: float, z: float) -> float:
		return 2.0 + grade * z if knows(x, z) else NAN
	func floor_at(x: float, z: float) -> float:
		return NAN if x > 33 and z > 23 else base(x, z)


var failures := 0


func check(ok: bool, what: String) -> void:
	if ok: return
	failures += 1
	push_error(what)


func _initialize() -> void:
	for side in ["left", "right"]:
		var land := Surface.new()
		land.grade = 0.07 if side == "left" else 0.0
		var inbound := [[-78, 1, 0], [-60, 1, 0], [-35, 1, 0], [-20, 1, 0], [-20, 1, 0], [0, 1, 0]]
		var outbound := [[0, 1, 0], [20, 1, 0], [36, 1, 0], [60, 1, 0]]
		var bay := {"at": [0, 23, 5], "nose": [0, 1]}
		if side == "left":
			inbound = [[0, 1, 45], [0, 8, 30], [0, 7, 22], [0, 1, 10]]
			outbound = [[0, 8, 10], [0, 1, 0], [10, 1, -20], [10, 1, -33], [10, 1, -71]]
			bay = {"at": [6, 0, 10], "nose": [1, 0]}
		var plan := {"approach":{"points":inbound}, "depart":{"points":outbound}, "bay":bay, "title":"Landing"}
		var before := plan.duplicate(true)
		var access := Access.new()
		check(access.setup(land, plan, {"side":side, "speed":7.5}), "Could not build routes to a bay")
		if access.net == null: continue
		var traffic := Traffic.new()
		traffic.setup(access.net)
		var driver := Driver.new()
		driver.setup(land,traffic)
		driver.place(access.net.point(0, 2), access.entry.basis.get_euler().y)
		check(traffic.fits(0,driver.kind), "traffic rejects the approach as a dead end")
		check(driver.go(access.exit_pose.origin), "the driver cannot negotiate the aisle")
		check(access.net.side == side and access.net.lanes.size() == 3, "wrong side or lane count")
		check(access.net.route(0,2).size() == 3 and access.net.is_turn(1), "no onwards route")
		check(access.net.lanes[2].next.is_empty(), "end must not loop through the car park")
		for lane: PackedVector3Array in access.net.at:
			for i in lane.size():
				var p := lane[i]
				check(land.knows(p.x,p.z) and absf(land.base(p.x,p.z) - p.y) < 0.001, "outside the surface")
				if i > 0: check(lane[i-1].distance_to(p) > 0.01, "zero-length segment")
		check(access.net.at[0][-1] == access.net.at[1][0] and access.net.at[1][-1] == access.net.at[2][0], "aisle is discontinuous")
		check(access.entry.origin == access.net.at[0][0] and access.exit_pose.origin == access.net.at[2][-1], "wrong end of street")
		var nose := Vector3(bay.nose[0],0,bay.nose[1])
		check((-access.parking.basis.z).dot(nose) > 0.999, "wrong bay orientation")
		check(absf(access.parking.origin.y - land.base(bay.at[0],bay.at[2])) < 0.001, "parking on a stale deck height")
		check(plan == before, "setup changed the original points")
		var original := access.net
		var poses := [access.entry, access.parking, access.exit_pose]
		var bad := plan.duplicate(true)
		bad.bay.at = [39,0,33]
		check(not access.setup(land,bad), "bay parked on a submerged rock")
		bad = plan.duplicate(true)
		bad.bay.nose = [1e100,0]
		check(not access.setup(land,bad), "invalid converted heading")
		bad = plan.duplicate(true)
		bad.bay.nose = [0, 0]
		check(not access.setup(land, bad), "a zero heading parks the car")
		bad = plan.duplicate(true)
		bad.depart.points[0] = [43,1,20]
		check(not access.setup(land, bad), "unconnected departure was accepted")
		bad = plan.duplicate(true)
		bad.approach.points[1] = [null, 1, 0]
		check(not access.setup(land, bad), "invalid position accepted")
		check(access.net == original and [access.entry, access.parking, access.exit_pose] == poses, "a failed replacement must keep the previous map")
	if failures == 0: print("ANKA ACCESS OK")
	quit(1 if failures else 0)
