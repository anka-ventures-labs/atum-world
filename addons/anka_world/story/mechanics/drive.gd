extends "mechanic.gd"
## Thin adapter over `streets/ride.gd`, `vehicles/{car,drive,contact}.gd` and `people/astride.gd`:
## drives cars and rides scooters declared in `place.json` `"vehicles"` (or on a `streets/town.gd`),
## with `"drive"` and `"park"` mission steps, safe dismount, helmet + foot-on-road IK, and saves.

const Ride := preload("../../streets/ride.gd")
const Town := preload("../../streets/town.gd")
const Car := preload("../../vehicles/car.gd")
const Drive := preload("../../vehicles/drive.gd")
const Contact := preload("../../vehicles/contact.gd")
const Scooter := preload("../../vehicles/scooter.gd")
const Astride := preload("../../people/astride.gd")

const BOARD_RADIUS := 2.8
const EXIT_MAX_SPEED := 1.2
const SCOOTER_DRIVE := {
	"mass": 115.0, "power": 3500.0, "top": 19.5, "pull": 3.1,
	"reverse": 1.2, "backwards": 1.2, "brake": 7.5, "authority": 7.5, "front_drive": 0.0,
}

## Optional street Ride when `place.json` or config supplies a built `town` folder.
var town: Town = null
var ride: Ride = null

var _vehicles := {}    # id -> {id, kind, node, car, drive, scooter, sheet, half, pose, initial, helmet, astride, is_ride, radius}
var _order := []
var _active_id := ""
var _last_pos := Vector3.ZERO
var _last_yaw := 0.0
var _view_mode := "chase"
var _lean := 0.0


func setup(host_game: Node3D, cfg: Dictionary, place_data: Dictionary) -> void:
	super.setup(host_game, cfg, place_data)
	id = "drive"
	var town_path := str(cfg.get("town", place_data.get("town", "")))
	if town_path != "" and FileAccess.file_exists(town_path.path_join("town.json")):
		town = Town.new()
		game.add_child(town)
		if town.open(town_path):
			var own_folder := str(cfg.get("own", ""))
			if own_folder == "":
				var vlist: Variant = place_data.get("vehicles", [])
				if vlist is Array and not vlist.is_empty() and vlist[0] is Dictionary:
					own_folder = str(vlist[0].get("folder", ""))
			if own_folder != "":
				ride = Ride.new()
				game.add_child(ride)
				var ropts := {"own": own_folder, "cars": int(cfg.get("cars", 0)), "models": []}
				if not ride.setup(town, ropts):
					ride.queue_free()
					ride = null
		else:
			town.queue_free()
			town = null

	var rows: Array = []
	var raw_place: Variant = place_data.get("vehicles", [])
	if raw_place is Array: rows.append_array(raw_place)
	var raw_cfg: Variant = cfg.get("vehicles", [])
	if raw_cfg is Array: rows.append_array(raw_cfg)
	for raw in rows:
		if raw is Dictionary: _spawn_vehicle(raw)


func _spawn_vehicle(raw: Dictionary) -> void:
	var vid := str(raw.get("id", "vehicle_%d" % _order.size()))
	var vkind := str(raw.get("kind", "car"))
	var at: Vector3 = game.place_point(str(raw.place)) if raw.has("place") else game.vec3(raw.get("at"), Vector3.ZERO)
	if not at.is_finite(): at = Vector3.ZERO
	var gy: float = game.ground_height_at(at)
	at.y = gy
	var yaw := float(raw.get("yaw", 0.0))
	var pose := Transform3D(Basis(Vector3.UP, yaw), at)
	var folder := str(raw.get("folder", ""))
	var is_ride := false
	var node: Node3D = null
	var car_node: Car = null
	var sheet := {}

	if ride != null and _order.is_empty() and (folder == "" or folder == ride.folder):
		is_ride = true
		car_node = ride.car
		node = ride.car
		sheet = ride.car.sheet
		ride.set_down(pose)
		if ride.bike: vkind = "scooter"
	elif folder != "" and FileAccess.file_exists(folder.path_join("sheet.json")):
		car_node = Car.new()
		game.add_child(car_node)
		var open_opts := {"inside": false, "throws": true}
		if raw.has("pigment"): open_opts["pigment"] = str(raw.pigment)
		elif raw.has("paint"): open_opts["paint"] = raw.paint
		car_node.open(folder, open_opts)
		car_node.transform = pose
		node = car_node
		sheet = car_node.sheet
		if sheet.has("rider"): vkind = "scooter"
	else:
		# Stand-in vehicle box when a test supplies no asset folder.
		node = Node3D.new()
		node.name = "Vehicle_" + vid
		node.transform = pose
		var sz := Vector3(0.72, 1.05, 1.9) if vkind == "scooter" else Vector3(1.88, 1.48, 4.4)
		var body := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = sz
		body.mesh = box
		body.position = Vector3(0.0, sz.y * 0.5, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(str(raw.get("pigment", "#c95f32" if vkind == "scooter" else "#2a4359")))
		mat.roughness = 0.55
		body.material_override = mat
		node.add_child(body)
		game.add_child(node)
		sheet = {"size": [sz.z, sz.x, sz.y]}
		if vkind == "scooter":
			sheet["rider"] = {
				"hip": [0.0, 0.78, 0.14],
				"grips": [0.30, 0.96, -0.42],
				"bar": [0.95, 0.0, 0.3],
				"feet": [0.16, 0.28, -0.22],
				"lean": 12.0,
			}

	var size_arr: Array = sheet.get("size", [1.9, 0.72, 1.05] if vkind == "scooter" else [4.4, 1.88, 1.48])
	var half := Vector2(float(size_arr[1]) * 0.5, float(size_arr[0]) * 0.5)
	var d_spec: Dictionary = (SCOOTER_DRIVE if vkind == "scooter" else {}).duplicate(true)
	if car_node != null and car_node.axle > 0.1: d_spec["axle"] = car_node.axle
	elif vkind == "scooter": d_spec["axle"] = 1.32
	if sheet.get("drive") is Dictionary: d_spec.merge(sheet.drive, true)
	if raw.get("drive") is Dictionary: d_spec.merge(raw.drive, true)
	var drv := Drive.new(d_spec)
	drv.heading = yaw

	var tread: Scooter = null
	if vkind == "scooter" and car_node != null:
		tread = Scooter.new()
		if not tread.fit(sheet): tread = null

	var astride: Astride = null
	if vkind == "scooter" and game.player != null:
		var target_node: Node3D = ride if is_ride else (car_node if car_node != null else node)
		astride = Astride.new(target_node, game.player, false, sheet)
		astride.use_physics = false
		astride.floor_at = game.ground_height_at
		if raw.has("helmet"):
			var hv: Variant = raw.helmet
			if hv is String and hv != "": astride.set_helmet(Color(hv))
			elif hv is Dictionary: astride.set_helmet(hv)

	_vehicles[vid] = {
		"id": vid,
		"kind": vkind,
		"node": node,
		"car": car_node,
		"drive": drv,
		"scooter": tread,
		"sheet": sheet,
		"half": half,
		"pose": pose,
		"initial": pose,
		"astride": astride,
		"is_ride": is_ride,
		"radius": float(raw.get("radius", BOARD_RADIUS)),
		"lean": 0.0,
	}
	_order.append(vid)
	if car_node != null and vkind == "scooter":
		car_node.stand = 1.0


func keys() -> Array:
	return [
		{
			"id": "enter", "keys": [KEY_F], "pad": [JOY_BUTTON_B],
			"says": "key.enter", "short": "key.enter.short", "icon": "wheel",
			"group": "key.group.move", "in": ["play", "drive"], "touch": {"play": "near", "drive": "near"},
		},
		{
			"id": "handbrake", "keys": [KEY_SPACE], "pad": [JOY_BUTTON_LEFT_SHOULDER],
			"says": "key.handbrake", "short": "key.handbrake.short", "icon": "brake",
			"group": "key.group.move", "in": ["drive"], "touch": {"drive": "far"},
		},
		{
			"id": "view", "keys": [KEY_V], "pad": [JOY_BUTTON_Y],
			"says": "key.view", "short": "key.view.short", "icon": "eye",
			"group": "key.group.move", "in": ["drive"], "touch": {"drive": "top"},
		},
	]


func shared_key_states() -> Dictionary:
	return {"move": ["drive"], "look": ["drive"], "use": ["drive"], "tips": ["drive"]}


func words() -> Dictionary:
	return {
		"key.enter": {"en": "Get in / out", "vi": "Lên / xuống xe"},
		"key.enter.short": {"en": "Drive", "vi": "Lái"},
		"key.exit_vehicle": {"en": "Get out", "vi": "Xuống xe"},
		"key.get_off": {"en": "Get off", "vi": "Xuống xe"},
		"key.handbrake": {"en": "Handbrake", "vi": "Phanh tay"},
		"key.handbrake.short": {"en": "Brake", "vi": "Phanh"},
		"key.view": {"en": "Change view", "vi": "Đổi góc nhìn"},
		"key.view.short": {"en": "View", "vi": "Góc"},
		"spot.enter_vehicle": {"en": "Get in", "vi": "Lên xe"},
		"spot.ride_scooter": {"en": "Ride scooter", "vi": "Đi xe máy"},
		"hud.cannot_exit": {"en": "Stop before getting out", "vi": "Dừng xe trước khi xuống"},
	}


func steps() -> Dictionary:
	return {"kind:drive": _run_drive_step, "kind:park": _run_park_step}


func _step_target_point(step: Dictionary, key_name: String) -> Vector3:
	if step.has(key_name) and step[key_name] is String:
		var pt: Vector3 = game.place_point(str(step[key_name]))
		if pt.is_finite(): return pt
	if step.has("mark") and step.mark is Dictionary:
		var pt: Vector3 = game._resolve_mark_target(step.mark)
		if pt.is_finite(): return pt - Vector3.UP * 1.5
	return Vector3.INF


func _run_drive_step(run: int) -> void:
	var step: Dictionary = game.host.current_step()
	var want_vid := str(step.get("vehicle", ""))
	var target := _step_target_point(step, "drive_to")
	var radius := float(step.get("radius", 4.5))
	while game.host.is_live(run):
		if _active_id != "" and (want_vid == "" or _active_id == want_vid):
			var v: Dictionary = _vehicles.get(_active_id, {})
			if not v.is_empty() and is_instance_valid(v.node) and target.is_finite():
				var dist := Vector2(v.pose.origin.x - target.x, v.pose.origin.z - target.z).length()
				if dist <= radius and game.line.is_open():
					var fid := str(step.get("fact", ""))
					if fid != "": game.line.set_fact(fid)
					game.line.tick(0.0)
					game.save_slot("auto")
					return
		if not await game.host.later(run): return


func _run_park_step(run: int) -> void:
	var step: Dictionary = game.host.current_step()
	var want_vid := str(step.get("vehicle", ""))
	var target := _step_target_point(step, "park_at")
	var radius := float(step.get("radius", 4.0))
	var max_spd := float(step.get("speed", 0.5))
	var need_exit := bool(step.get("exit", false))
	while game.host.is_live(run):
		var check_ids: Array = [want_vid] if want_vid != "" else _order
		for vid in check_ids:
			if not _vehicles.has(vid): continue
			var v: Dictionary = _vehicles[vid]
			if not is_instance_valid(v.node) or not target.is_finite(): continue
			var dist := Vector2(v.pose.origin.x - target.x, v.pose.origin.z - target.z).length()
			var spd := absf(_vehicle_speed(v))
			var exit_ok: bool = (not need_exit) or (_active_id != vid)
			if dist <= radius and spd <= max_spd and exit_ok and game.line.is_open():
				var fid := str(step.get("fact", ""))
				if fid != "": game.line.set_fact(fid)
				game.line.tick(0.0)
				game.save_slot("auto")
				return
		if not await game.host.later(run): return


func ask(w: PackedStringArray) -> bool:
	if w.is_empty(): return false
	match w[0]:
		"driving":
			return _active_id != "" and _vehicles.has(_active_id) and _vehicles[_active_id].kind == "car"
		"riding_scooter":
			return _active_id != "" and _vehicles.has(_active_id) and _vehicles[_active_id].kind == "scooter"
		"in_vehicle":
			if _active_id == "": return false
			return w.size() < 2 or _active_id == w[1]
		"parked":
			if w.size() < 2:
				return _active_id == "" and not _order.is_empty()
			var v: Dictionary = _vehicles.get(w[1], {})
			return not v.is_empty() and absf(_vehicle_speed(v)) <= 0.5
		"parked_at", "vehicle_at":
			if w.size() < 2: return false
			var vid := ""
			var pid := ""
			var rad := 4.5
			if w.size() >= 3 and _vehicles.has(w[1]):
				vid = w[1]
				pid = w[2]
				if w.size() >= 4: rad = float(w[3])
			else:
				pid = w[1]
				if w.size() >= 3: rad = float(w[2])
			var pt: Vector3 = game.place_point(pid)
			if not pt.is_finite(): return false
			var ids: Array = [vid] if vid != "" else _order
			for cid in ids:
				var v: Dictionary = _vehicles.get(cid, {})
				if v.is_empty() or not is_instance_valid(v.node): continue
				var d := Vector2(v.pose.origin.x - pt.x, v.pose.origin.z - pt.z).length()
				if d <= rad and (w[0] == "vehicle_at" or absf(_vehicle_speed(v)) <= 0.5):
					return true
			return false
	return false


func perform(w: PackedStringArray) -> bool:
	if w.size() >= 3 and w[0] == "park_vehicle" and _vehicles.has(w[1]):
		var pt: Vector3 = game.place_point(w[2])
		if not pt.is_finite(): return true
		var v: Dictionary = _vehicles[w[1]]
		if _active_id == w[1]: game.release_player("leave")
		var yaw := float(game.place.get("places", {}).get(w[2], {}).get("yaw", 0.0))
		pt.y = game.ground_height_at(pt)
		_place_vehicle(v, Transform3D(Basis(Vector3.UP, yaw), pt))
		return true
	return false


func _vehicle_speed(v: Dictionary) -> float:
	if v.is_ride and ride != null: return ride.driver.speed()
	return float(v.drive.speed)


func _nearest_vehicle_id(at: Vector3) -> String:
	var best_id := ""
	var best_d := INF
	for vid in _order:
		var v: Dictionary = _vehicles[vid]
		if not is_instance_valid(v.node): continue
		var d := Vector2(v.pose.origin.x - at.x, v.pose.origin.z - at.z).length()
		if d <= float(v.radius) and d < best_d:
			best_d = d
			best_id = vid
	return best_id


func board(vid := "") -> bool:
	if game == null or game.cinema.playing(): return false
	if _active_id != "": return false
	if game.active_mechanic() != null and game.active_mechanic() != self: return false
	var target_id := vid if (vid != "" and _vehicles.has(vid)) else _nearest_vehicle_id(game.player_position())
	if target_id == "": return false
	var v: Dictionary = _vehicles[target_id]
	if not is_instance_valid(v.node): return false
	if v.is_ride and ride != null:
		ride.enter(game.camera)
	_active_id = target_id
	if not game.claim_player(self):
		_active_id = ""
		if v.is_ride and ride != null and ride.seated: ride.leave()
		return false
	if v.car != null and v.kind == "scooter":
		v.car.stand = 0.0
	if v.astride != null:
		var side := -1.0
		var local_p: Vector3 = v.pose.affine_inverse() * game.player_position()
		if local_p.x > 0.0: side = 1.0
		v.astride.mount(side)
	elif game.player != null:
		game.player.visible = false
	_last_pos = v.pose.origin
	_last_yaw = v.pose.basis.get_euler().y
	game.moved = true
	return true


func exit_vehicle(force := false) -> bool:
	if _active_id == "" or not _vehicles.has(_active_id): return false
	var v: Dictionary = _vehicles[_active_id]
	if not force and absf(_vehicle_speed(v)) > EXIT_MAX_SPEED:
		game.notice(game.ui.say("hud.cannot_exit"))
		return false
	if not force and v.astride != null and v.astride.seated():
		v.drive.stop(v.pose.basis.get_euler().y)
		v.astride.dismount()
		return true
	var out_pos := _safe_exit_spot(v)
	var out_yaw: float = v.pose.basis.get_euler().y
	game.release_player("leave", out_pos, out_yaw)
	return true


func _safe_exit_spot(v: Dictionary) -> Vector3:
	if not is_instance_valid(v.node):
		return _last_pos if _last_pos.is_finite() else game._start_position()
	if v.is_ride and ride != null and ride.seated:
		var r_out: Vector3 = ride.leave()
		if r_out.is_finite(): return r_out
	var pose: Transform3D = v.pose
	var side_dist: float = float(v.half.x) + 0.85
	var candidates := [
		pose.origin - pose.basis.x * side_dist,
		pose.origin + pose.basis.x * side_dist,
		pose.origin + pose.basis.z * (float(v.half.y) + 0.9),
		pose.origin - pose.basis.z * (float(v.half.y) + 0.9),
		pose.origin,
	]
	for cand in candidates:
		var gy: float = game.ground.floor_height_at(cand)
		if is_nan(gy) or absf(gy - pose.origin.y) > 1.2: continue
		var pt := Vector3(cand.x, gy, cand.z)
		if game.ground.passes(game.ground.blocks, pt, pt, 0.28):
			return pt
	var fallback := pose.origin
	var fy: float = game.ground_height_at(fallback)
	return Vector3(fallback.x, fy, fallback.z)


func on_action(action: String) -> bool:
	if action == "enter":
		if _active_id != "": return exit_vehicle(false)
		return board("")
	if action == "view" and _active_id != "":
		if _vehicles[_active_id].is_ride and ride != null:
			_view_mode = ride.next_view()
		else:
			_view_mode = "wide" if _view_mode == "chase" else "chase"
		return true
	return false


func action_available(action: String) -> bool:
	if game == null: return false
	if action == "enter":
		if game.cinema.playing(): return false
		if _active_id != "": return true
		if game.active_mechanic() != null and game.active_mechanic() != self: return false
		return _nearest_vehicle_id(game.player_position()) != ""
	if action in ["handbrake", "view"]:
		return _active_id != ""
	return true


func action_calls() -> Array:
	if game == null: return []
	if _active_id == "" and not game.cinema.playing() and _nearest_vehicle_id(game.player_position()) != "":
		return ["enter"]
	return []


## One gets out of a car and off a scooter.
func _leaves() -> String:
	return "key.get_off" if _vehicles.get(_active_id, {}).get("kind", "") == "scooter" else "key.exit_vehicle"


func action_shows() -> Dictionary:
	if _active_id != "":
		return {"enter": {"short": _leaves(), "icon": "leave"}}
	return {}


func goal_mark(step: Dictionary) -> Dictionary:
	var skind := str(step.get("kind", ""))
	if skind not in ["drive", "park"]: return {}
	var want_vid := str(step.get("vehicle", ""))
	var at: Vector3 = game.player_position()
	if _active_id == "" or (want_vid != "" and _active_id != want_vid):
		var target_id: String = want_vid if (want_vid != "" and _vehicles.has(want_vid)) else (str(_order[0]) if not _order.is_empty() else "")
		if target_id == "" or not _vehicles.has(target_id): return {}
		var v: Dictionary = _vehicles[target_id]
		if not is_instance_valid(v.node): return {}
		var vpos: Vector3 = v.pose.origin + Vector3.UP * 1.5
		return {
			"at": vpos,
			"key": game.keys.cap("enter"),
			"label": game.ui.say("spot.ride_scooter" if v.kind == "scooter" else "spot.enter_vehicle"),
			"near": 1.0 if at.distance_to(vpos) < 12.0 else 0.5,
		}
	var dest := _step_target_point(step, "park_at" if skind == "park" else "drive_to")
	if not dest.is_finite(): return {}
	var v: Dictionary = _vehicles[_active_id]
	var dist := Vector2(v.pose.origin.x - dest.x, v.pose.origin.z - dest.z).length()
	if skind == "park" and bool(step.get("exit", false)) and dist <= float(step.get("radius", 4.0)) and absf(_vehicle_speed(v)) <= float(step.get("speed", 0.5)):
		return {
			"at": v.pose.origin + Vector3.UP * 1.6,
			"key": game.keys.cap("enter"),
			"label": game.ui.say(_leaves()),
			"near": 1.0,
		}
	return {
		"at": dest + Vector3.UP * 1.6,
		"key": "",
		"label": game.ui.say(step.get("label", step.get("text", ""))),
		"near": 1.0 if at.distance_to(dest) < 18.0 else 0.5,
	}


func sync_spots() -> void:
	if game == null: return
	if game.cinema.playing() or game.line.blocked() or _active_id != "" or (game.active_mechanic() != null and game.active_mechanic() != self):
		game.spots.clear("drive.")
		return
	for vid in _order:
		var v: Dictionary = _vehicles[vid]
		if not is_instance_valid(v.node):
			game.spots.drop("drive.board." + vid)
			continue
		var lbl := "spot.ride_scooter" if v.kind == "scooter" else "spot.enter_vehicle"
		game.spots.offer("drive.board." + vid, v.pose.origin, float(v.radius), lbl, board.bind(vid), {}, {"action": "use"})


func _free_for(v: Dictionary, cand: Transform3D) -> bool:
	var half: Vector2 = v.half
	var corners := [
		cand.origin,
		cand.origin + cand.basis.x * half.x - cand.basis.z * half.y,
		cand.origin - cand.basis.x * half.x - cand.basis.z * half.y,
		cand.origin + cand.basis.x * half.x + cand.basis.z * half.y,
		cand.origin - cand.basis.x * half.x + cand.basis.z * half.y,
	]
	for pt in corners:
		if is_nan(game.ground.floor_height_at(pt)): return false
	var radius: float = minf(half.x, half.y)
	if not game.ground.passes(game.ground.blocks, v.pose.origin, cand.origin, radius):
		return false
	# Keep clear of other parked vehicles.
	for other_id in _order:
		if other_id == v.id: continue
		var o: Dictionary = _vehicles[other_id]
		if not is_instance_valid(o.node): continue
		if Contact.overlap(cand, o.pose, half, o.half).depth > 0.0:
			return false
	return true


func _place_vehicle(v: Dictionary, pose: Transform3D) -> void:
	v.pose = pose
	v.drive.stop(pose.basis.get_euler().y)
	if v.is_ride and ride != null:
		ride.set_down(pose)
	elif is_instance_valid(v.node):
		v.node.transform = pose


func step(dt: float) -> void:
	var safe_dt := minf(dt, 0.1)
	if safe_dt <= 0.0: return
	if _active_id != "":
		if not _vehicles.has(_active_id) or not is_instance_valid(_vehicles[_active_id].node):
			_active_id = ""
			return
		var v: Dictionary = _vehicles[_active_id]
		var st := input_state()
		game.view.turn_from_keys(game.keys, "look", st, safe_dt)
		var wish: Vector2 = game.keys.way("move", st)
		var hand: bool = game.keys.held("handbrake", st)
		var boarding: bool = v.astride != null and v.astride.active() and not v.astride.seated()
		if boarding:
			wish = Vector2.ZERO
			hand = true
		if wish.length_squared() > 0.01: game.moved = true

		if v.is_ride and ride != null:
			ride.step(safe_dt, wish, hand, 0.0, Vector3.INF)
			v.pose = ride.car.transform
			if ride.car != null and game.rig != null:
				ride.show_at(safe_dt, game.camera, {"daylight": game.rig.day})
				ride.car.light(game.rig)
		else:
			var prev_yaw: float = v.pose.basis.get_euler().y
			var next_pose: Transform3D = v.drive.step(v.pose, clampf(wish.y, -1.0, 1.0), clampf(-wish.x, -1.0, 1.0), hand, safe_dt)
			var gy: float = game.ground.floor_height_at(next_pose.origin)
			if not is_nan(gy): next_pose.origin.y = gy
			if _free_for(v, next_pose):
				v.pose = next_pose
			else:
				# Slide along obstacle using Contact.brush so the player never gets wedged.
				var slide_res: Dictionary = Contact.brush(v.pose, next_pose.origin - v.pose.origin, next_pose.basis.get_euler().y, safe_dt, func(p: Transform3D) -> bool: return _free_for(v, p))
				if slide_res.get("ok", false):
					v.pose = slide_res.pose
					v.drive.speed *= 0.65
				else:
					v.drive.stop(prev_yaw)
			var draw_xf: Transform3D = v.pose
			if v.kind == "scooter":
				var dyaw := angle_difference(prev_yaw, v.pose.basis.get_euler().y)
				var target_lean := clampf(dyaw / maxf(safe_dt, 0.016) * v.drive.speed * 0.045, -0.45, 0.45)
				v.lean = lerpf(float(v.lean), target_lean, 1.0 - exp(-10.0 * safe_dt))
				draw_xf.basis *= Basis(Vector3.BACK, float(v.lean))
				if v.scooter != null: draw_xf *= v.scooter.settle(float(v.lean), v.drive.wheel_angle)
			v.node.transform = draw_xf
			if v.car != null:
				v.car.move(safe_dt, v.drive.speed, v.drive.wheel_angle, 0.0)
				v.car.show_at(safe_dt, game.camera, {"awake": true, "occupied": v.kind == "car", "inside": false, "daylight": game.rig.day if game.rig != null else 1.0})
				if game.rig != null: v.car.light(game.rig)

		if v.astride != null:
			if v.car == null:
				v.astride.set_frame(v.pose, _vehicle_speed(v), v.sheet)
			v.astride.step(safe_dt)
			if not v.astride.active():
				_last_pos = game.player.global_position if game.player != null else _safe_exit_spot(v)
				_last_yaw = game.player.rotation.y if game.player != null else v.pose.basis.get_euler().y
				if v.car != null: v.car.stand = 1.0
				_active_id = ""
				return

		_last_pos = v.pose.origin
		_last_yaw = v.pose.basis.get_euler().y
		game.walker.body = _last_pos
		if game.player != null and v.astride == null:
			game.player.position = _last_pos
			game.player.rotation.y = _last_yaw

	# Idle visuals for parked vehicles.
	for vid in _order:
		if vid == _active_id: continue
		var v: Dictionary = _vehicles[vid]
		if not is_instance_valid(v.node): continue
		if v.car != null and not v.is_ride:
			v.car.show_at(safe_dt, game.camera, {"awake": false, "occupied": false, "inside": false, "daylight": game.rig.day if game.rig != null else 1.0})


func has_player() -> bool:
	return _active_id != "" and _vehicles.has(_active_id) and is_instance_valid(_vehicles[_active_id].node)


func input_state() -> String:
	return "drive" if has_player() else "play"


func player_position() -> Vector3:
	if has_player(): return _vehicles[_active_id].pose.origin
	return _last_pos


func player_yaw() -> float:
	if has_player(): return _vehicles[_active_id].pose.basis.get_euler().y
	return _last_yaw


func player_velocity() -> Vector3:
	if not has_player(): return Vector3.ZERO
	var v: Dictionary = _vehicles[_active_id]
	var spd := _vehicle_speed(v)
	return Drive.forward(v.pose.basis.get_euler().y) * spd


func player_subject() -> Node3D:
	if not has_player(): return game.player
	var v: Dictionary = _vehicles[_active_id]
	if v.kind == "scooter" and game.player != null: return game.player
	return v.node


func player_seated() -> bool:
	return has_player()


func camera_mode() -> String:
	if has_player() and _vehicles[_active_id].kind == "scooter":
		return "ride"
	return "drive"


func can_save() -> bool:
	if not has_player(): return true
	var v: Dictionary = _vehicles[_active_id]
	if v.astride != null and v.astride.active() and not v.astride.seated():
		return false
	return absf(_vehicle_speed(v)) <= EXIT_MAX_SPEED


func snapshot() -> Dictionary:
	var vs := {}
	for vid in _order:
		var v: Dictionary = _vehicles[vid]
		if not is_instance_valid(v.node): continue
		var o: Vector3 = v.pose.origin
		vs[vid] = {"at": [o.x, o.y, o.z], "yaw": v.pose.basis.get_euler().y}
	return {"vehicles": vs, "active": _active_id}


func restore(data: Dictionary) -> void:
	var vs: Variant = data.get("vehicles", {})
	if vs is Dictionary:
		for vid in vs:
			if not _vehicles.has(vid) or not vs[vid] is Dictionary: continue
			var row: Dictionary = vs[vid]
			var at: Vector3 = game.vec3(row.get("at"), _vehicles[vid].initial.origin)
			var yaw := float(row.get("yaw", 0.0))
			_place_vehicle(_vehicles[vid], Transform3D(Basis(Vector3.UP, yaw), at))
	var active_saved := str(data.get("active", ""))
	if active_saved != "" and _vehicles.has(active_saved):
		var v: Dictionary = _vehicles[active_saved]
		if is_instance_valid(v.node):
			_active_id = active_saved
			if game.claim_player(self):
				if v.is_ride and ride != null: ride.enter(game.camera)
				if v.car != null and v.kind == "scooter": v.car.stand = 0.0
				if v.astride != null: v.astride.sit_now(true)
				elif game.player != null: game.player.visible = false


func let_go(reason: String) -> void:
	if _active_id != "" and _vehicles.has(_active_id):
		var v: Dictionary = _vehicles[_active_id]
		if is_instance_valid(v.node):
			v.drive.stop(v.pose.basis.get_euler().y)
			if v.car != null and v.kind == "scooter": v.car.stand = 1.0
		if v.is_ride and ride != null and ride.seated:
			ride.leave()
		if v.astride != null and v.astride.active():
			v.astride.dismount_now()
		_last_pos = _safe_exit_spot(v)
		_last_yaw = v.pose.basis.get_euler().y if is_instance_valid(v.node) else _last_yaw
		if game != null and game.player != null and is_instance_valid(game.player):
			game.player.visible = true
	_active_id = ""
	if reason == "reset":
		for vid in _order:
			var v: Dictionary = _vehicles[vid]
			if is_instance_valid(v.node):
				_place_vehicle(v, v.initial)
				if v.car != null and v.kind == "scooter": v.car.stand = 1.0
	if game != null and game.spots != null:
		game.spots.clear("drive.")


func dispose() -> void:
	super.dispose()
	for vid in _order:
		var v: Dictionary = _vehicles[vid]
		if v.astride != null: v.astride.give_back()
		if not v.is_ride and is_instance_valid(v.node): v.node.queue_free()
	_vehicles.clear()
	_order.clear()
	if is_instance_valid(ride): ride.queue_free()
	if is_instance_valid(town): town.queue_free()
	ride = null
	town = null
