extends SceneTree
## Headless tests for addons/anka_world/stealth/ (`senses.gd`, `pursuit.gd`,
## `hunt.gd`, `guard.gd`) on invented data in two unlike settings:
## A. Sunny daytime campus: polygon zones, hours, outfits/passes, offences,
##    thrown lure, roadblock, patrol vehicle dismount at no-vehicle alley,
##    foot give-up, fair warning, sustained catch (no instant loss), stuck recovery.
## B. Rainy night walled yard: footsteps by surface/posture/rain, walls blocking
##    sight and muffling sound, partial cover, roof perches and shot lines,
##    oddities (open gate, grouped bodies, missing colleague), delayed guard relay,
##    crowd/company blending by pace, finite-range weapon + display tokens.
## Plus: 20 / 60 / 144 Hz frame-rate independence, mid-action JSON save/restore,
## and 50-guard tick cost measurement.

const Senses := preload("res://addons/anka_world/stealth/senses.gd")
const Pursuit := preload("res://addons/anka_world/stealth/pursuit.gd")
const Hunt := preload("res://addons/anka_world/stealth/hunt.gd")
const Guard := preload("res://addons/anka_world/stealth/guard.gd")

var failed := 0
var checks := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok:
		return
	failed += 1
	push_error("GUARDS TEST FAIL: " + what)


# ------------------------------------------------------- wall ray helper

static func _seg_hit(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var ab := b - a
	var cd := d - c
	var denom := ab.x * cd.y - ab.y * cd.x
	if absf(denom) < 1e-8:
		return false
	var ac := c - a
	var t := (ac.x * cd.y - ac.y * cd.x) / denom
	var u := (ac.x * ab.y - ac.y * ab.x) / denom
	return t >= 0.0 and t <= 1.0 and u >= 0.0 and u <= 1.0


## Walls: Array of {a: Vector2, b: Vector2, height: float}
static func _make_wall_ray(walls: Array) -> Callable:
	return func(from: Vector3, to: Vector3) -> bool:
		var a2 := Vector2(from.x, from.z)
		var b2 := Vector2(to.x, to.z)
		var min_y := minf(from.y, to.y)
		for w: Dictionary in walls:
			if min_y >= float(w.height):
				continue
			if _seg_hit(a2, b2, w.a, w.b):
				# Check ray height at crossing (linear approx via midpoint height).
				var mid_y := 0.5 * (from.y + to.y)
				if mid_y < float(w.height):
					return false
		return true


# --------------------------------------------------- 1. Pure Senses checks

func test_senses() -> void:
	var eye := Vector3(0, 1.55, 0)
	var fwd := Vector3(0, 0, -1) # -Z forward
	var ahead := Vector3(0, 1.55, -18)
	var side_edge := Vector3(14, 1.55, -4)
	var behind := Vector3(0, 1.55, 10)
	var q_day := Senses.sight(eye, fwd, ahead, 1.0, false, 1.5, 0.0)
	var q_dark := Senses.sight(eye, fwd, ahead, 0.15, false, 1.5, 0.0)
	var q_crouch := Senses.sight(eye, fwd, ahead, 1.0, true, 1.5, 0.0)
	var q_sprint := Senses.sight(eye, fwd, ahead, 1.0, false, 5.0, 0.0)
	var q_still := Senses.sight(eye, fwd, ahead, 1.0, false, 0.0, 0.0)
	var q_alert := Senses.sight(eye, fwd, ahead, 1.0, false, 1.5, 1.0)
	var q_edge := Senses.sight(eye, fwd, side_edge, 1.0, false, 1.5, 0.0)
	check(q_day > q_dark and q_dark == 0.0, "darkness shrinks sight reach")
	check(q_day > q_crouch, "crouching reduces sight quality")
	check(q_sprint > q_day and q_day > q_still, "sprinting seen better than walking than standing still")
	check(q_alert > q_day, "alert observer sees farther")
	check(q_day > q_edge and q_edge > 0.0, "core cone stronger than peripheral edge")
	check(Senses.sight(eye, fwd, behind, 1.0, false, 2.0, 1.0) == 0.0, "nothing seen behind")
	check(Senses.sight(eye, fwd, Vector3(0.9, 1.55, 0.0), 1.0) == 1.0, "beside at arm's length is seen")
	check(Senses.sight(eye, fwd, Vector3(0.0, 1.55, 0.9), 1.0) == 0.0, "directly behind even close is missed")

	# Cover via ray: bool ray and Godot-style Dictionary hit ray both block sight.
	var blocked_bool := func(_a: Vector3, _b: Vector3) -> bool: return false
	var clear_bool := func(_a: Vector3, _b: Vector3) -> bool: return true
	var blocked_dict := func(_a: Vector3, _b: Vector3) -> Dictionary: return {"position": Vector3.ZERO}
	var clear_dict := func(_a: Vector3, _b: Vector3) -> Dictionary: return {}
	check(Senses.see(eye, fwd, ahead, blocked_bool, 1.0) == 0.0, "wall ray (bool) blocks sight completely")
	check(Senses.see(eye, fwd, ahead, blocked_dict, 1.0) == 0.0, "wall ray (dict hit) blocks sight completely")
	check(Senses.see(eye, fwd, ahead, clear_bool, 1.0, false, 1.5, 0.0) == q_day, "clear bool ray preserves sight")
	check(Senses.see(eye, fwd, ahead, clear_dict, 1.0, false, 1.5, 0.0) == q_day, "clear dict ray preserves sight")
	# Partial cover: 3 body points, waist-high wall hides knees (y < 0.9).
	var low_wall := [{"a": Vector2(-5, -10), "b": Vector2(5, -10), "height": 1.0}]
	var low_ray := _make_wall_ray(low_wall)
	var body_pts := [Vector3(0, 1.7, -18), Vector3(0, 1.25, -18), Vector3(0, 0.4, -18)]
	var q_full := Senses.see(eye, fwd, body_pts, clear_bool, 1.0, false, 1.5, 0.0)
	var q_partial := Senses.see(eye, fwd, body_pts, low_ray, 1.0, false, 1.5, 0.0)
	check(q_partial > 0.0 and q_partial < q_full * 0.75, "low cover reduces multi-point exposure")

	# Hearing: distance, walls, rain, surfaces.
	var ear := Vector3.ZERO
	var h_open := Senses.heard(ear, Vector3(8, 0, 0), 16.0, false, 0.0)
	var h_wall := Senses.heard(ear, Vector3(8, 0, 0), 16.0, true, 0.0)
	var h_rain := Senses.heard(ear, Vector3(8, 0, 0), 16.0, false, 0.8)
	check(h_open > h_wall and h_wall > 0.0, "wall muffles sound")
	check(h_open > h_rain and h_rain > 0.0, "rain masks sound")
	check(Senses.heard(ear, Vector3(12, 0, 0), 16.0, true, 0.0) == 0.0, "wall cuts hearing reach below distance")
	check(Senses.hear_ray(ear, Vector3(12, 0, 0), 16.0, blocked_bool, 0.0) == 0.0, "hear_ray applies wall attenuation")
	check(Senses.step_loudness("gravel", 4.6, false) > Senses.step_loudness("stone", 4.6, false), "gravel louder than stone")
	check(Senses.step_loudness("stone", 4.6, false) > Senses.step_loudness("earth", 4.6, false), "stone louder than earth")
	check(Senses.step_loudness("stone", 4.6, false) > 3.0 * Senses.step_loudness("stone", 1.5, true), "crouching quiet")
	check(is_equal_approx(Senses.sound_delay(Vector3.ZERO, Vector3(170, 0, 0)), 0.5), "sound delay at 340 m/s")

	# Frame-rate independence of Senses.advance() at 20 / 60 / 144 Hz.
	var results := []
	for hz in [20, 60, 144]:
		var dt := 1.0 / float(hz)
		var m := 0.0
		for _i in int(hz): # 1.0 s rising at 0.7/s
			m = Senses.advance(m, dt, 0.7, 1.0, 0.2)
		var peak := m
		for _i in int(hz * 2): # 2.0 s forgetting at 0.2/s
			m = Senses.advance(m, dt, 0.0, 1.0, 0.2)
		results.append([peak, m])
	for i in range(1, results.size()):
		check(absf(results[i][0] - results[0][0]) < 1e-4, "senses linear rise equal across 20/60/144 Hz")
		check(absf(results[i][1] - results[0][1]) < 1e-4, "senses linear decay equal across 20/60/144 Hz")


# ----------------------------------------- 2. Setting A: Sunny Daytime Campus

func _campus_rules() -> Dictionary:
	return {
		"max_stars": 3,
		"wanted_from": 0,
		"wanted_level": 2,
		"wanted_seconds": 40.0,
		"remember_seconds": 80.0,
		"unmistakable": 0.9,
		"cooling": {"open": 1.0, "unseen": 2.0, "hidden": 3.0, "alley": 5.0},
		"signs": {
			"running": {"weight": 0.18, "why": "running_in_quad", "help": "walk"},
			"recognised": {"weight": 0.45, "why": "outfit_recognised", "help": "change_outfit"},
			"wanted": {"weight": 0.95, "why": "wanted_suspect", "help": "hide_or_change"},
		},
		"zones": {
			"annex": {
				"polygon": [[10, -20], [40, -20], [40, 10], [10, 10]],
				"hours": [8.0, 20.0],
				"allowed_outfits": ["staff_coat"],
				"allowed_passes": ["annex_keycard"],
				"weight": 0.72,
				"why": "restricted_annex",
				"help": "pass:annex_keycard",
				"priority": 2,
			},
			"courtyard": {
				"polygon": [[-30, -30], [10, -30], [10, 20], [-30, 20]],
				"open_hours": [7.0, 19.0],
				"allowed_outfits": ["staff_coat"],
				"weight": 0.55,
				"why": "after_hours_quad",
				"help": "leave_or_staff",
				"priority": 1,
			},
			"service_passage": {
				"polygon": [[40, -20], [80, -20], [80, 10], [40, 10]],
				"weight": 0.0,
				"cover": "alley",
				"allow_vehicle": false,
				"foot_give_up_seconds": 5.0,
				"priority": 2,
			},
		},
		"offences": {
			"vandalism": {
				"smash_bench": {"stars": 1, "seconds": 45.0},
			},
			"campus": {
				"hit_cyclist": {"add_stars": 1, "seconds": 45.0},
			},
			"vehicle": {
				"wreck": {
					"stars": 2, "seconds": 90.0,
					"escalate": {"count": 3, "window_seconds": 60.0, "stars": 3, "seconds": 120.0, "id": "wreck_spree"},
				},
			},
			"security": {
				"guard_down": {
					"stars": 2, "seconds": 90.0,
					"escalate": {"count": 2, "stars": 3, "seconds": 120.0, "id": "guards_down"},
				},
			},
		},
	}


func test_sunny_campus() -> void:
	var rules := _campus_rules()
	var pursuit := Pursuit.new(rules)
	var hunt := Hunt.new(pursuit, {"seed": 101})

	# Zones, hours, outfits and passes as data.
	var in_annex := Vector3(25, 0, -5)
	var in_quad := Vector3(-10, 0, 0)
	var in_alley := Vector3(55, 0, -5)
	var rep_trespass := pursuit.evaluate("visitor", [], 0.0, {"pos": in_annex, "hour": 14.0})
	check(rep_trespass.trespassing and is_equal_approx(rep_trespass.score, 0.72), "annex trespassing detected from data polygon")
	check(rep_trespass.tokens.size() == 1 and rep_trespass.tokens[0].why == "restricted_annex" and rep_trespass.tokens[0].help == "pass:annex_keycard", "display token carries weight, why, help")
	var rep_pass := pursuit.evaluate("visitor", [], 0.0, {"pos": in_annex, "hour": 14.0, "passes": ["annex_keycard"]})
	check(not rep_pass.trespassing and rep_pass.score == 0.0 and rep_pass.tokens.is_empty(), "pass grants entry to annex")
	var rep_outfit := pursuit.evaluate("staff_coat", [], 0.0, {"pos": in_annex, "hour": 14.0})
	check(not rep_outfit.trespassing and rep_outfit.score == 0.0, "allowed outfit grants entry")
	var rep_after := pursuit.evaluate("visitor", [], 0.0, {"pos": in_annex, "hour": 22.0})
	check(not rep_after.trespassing and rep_after.score == 0.0, "outside zone restricted hours allows entry")
	var rep_quad_day := pursuit.evaluate("visitor", [], 0.0, {"pos": in_quad, "hour": 14.0})
	var rep_quad_night := pursuit.evaluate("visitor", [], 0.0, {"pos": in_quad, "hour": 22.0})
	check(rep_quad_day.score == 0.0 and is_equal_approx(rep_quad_night.score, 0.55), "open_hours opens courtyard by day and restricts at night")
	check(pursuit.zone_at(in_alley, 14.0).get("allow_vehicle", true) == false, "alley zone forbids vehicles")

	# Data-driven offences + windowed spree + per-pursuit count + expired pursuit stays cold.
	var un := pursuit.report_offence("vandalism.smash_bench", false, "visitor", 0, 0.0, in_quad, 14.0)
	check(not un.reported and pursuit.level() == 0, "unwitnessed offence ignored")
	var r1 := pursuit.report_offence("vandalism.smash_bench", true, "visitor", 0, 0.0, in_quad, 14.0)
	check(r1.reported and r1.level == 1, "witnessed bench smash raises 1 star")
	var r2 := pursuit.report_offence("hit_cyclist", true, "visitor", 0, 1.0, in_quad, 14.0)
	check(r2.level == 2, "add_stars increments pursuit level")
	pursuit.capture()
	# Windowed wreck spree: 3 within 60s -> 3 stars.
	check(pursuit.report_offence("vehicle.wreck", true, "visitor", 0, 10.0).level == 2, "1st wreck is 2 stars")
	check(pursuit.report_offence("vehicle.wreck", true, "visitor", 0, 30.0).level == 2, "2nd wreck is 2 stars")
	check(pursuit.report_offence("vehicle.wreck", true, "visitor", 0, 70.0).level == 3, "3rd wreck within 60s escalates to 3 stars")
	pursuit.capture()
	check(pursuit.report_offence("vehicle.wreck", true, "visitor", 0, 10.0).level == 2, "spree reset after capture")
	check(pursuit.report_offence("vehicle.wreck", true, "visitor", 0, 30.0).level == 2, "2nd wreck fresh")
	check(pursuit.report_offence("vehicle.wreck", true, "visitor", 0, 70.5).level == 2, "expired 1st wreck outside 60s does not escalate")
	pursuit.capture()
	# Per-pursuit guard_down count resets when pursuit cools to 0, and cooling_scale works.
	check(pursuit.report_offence("security.guard_down", true, "visitor", 0, 0.0).level == 2, "1st guard down is 2 stars")
	check(pursuit.report_offence("security.guard_down", true, "visitor", 0, 5.0).level == 3, "2nd guard down escalates to 3 stars")
	pursuit.tick(10.0, false, "visitor", "alley", 2.0) # 10 * 5 * 2 = 100s off 120s
	check(pursuit.level() == 1, "alley cover + cooling_scale cools pursuit")
	pursuit.tick(5.0, false, "visitor", "alley", 2.0) # fully cold
	check(pursuit.level() == 0, "pursuit cooled to 0")
	pursuit.tick(1.0, true, "visitor", "open") # sighting after expiry must NOT resurrect pursuit!
	check(pursuit.level() == 0, "expired pursuit stays cold on passing sighting")
	check(pursuit.report_offence("security.guard_down", true, "visitor", 0, 50.0).level == 2, "per-pursuit count cleared after cooling to 0")
	pursuit.capture()

	# Thrown lure on a patrolling guard.
	var barks: Array[String] = []
	var cbs := {
		"ray": func(_a: Vector3, _b: Vector3) -> bool: return true,
		"floor": func(_p: Vector3) -> float: return 0.0,
		"zones": func(p: Vector3, h: float) -> Dictionary: return pursuit.zone_at(p, h),
		"say": func(_g, key: String, _info: Dictionary) -> void: barks.append(key),
	}
	var guard := Guard.new({
		"id": "campus_1",
		"pos": Vector3(15, 0, 0),
		"yaw": 0.0,
		"lure_seconds": 4.0,
		"duty": {"kind": "beat", "points": [Vector3(15, 0, 0), Vector3(15, 0, -10)], "loop": true, "pause": 0.5},
	}, cbs, hunt, pursuit)
	guard.tick(0.1)
	check(guard.mode == Guard.State.PATROL, "starts patrolling")
	var lure_spot := Vector3(22, 0, -4)
	guard.hear(lure_spot, 0.8, "stone")
	check(guard.mode == Guard.State.LURED and "lured" in barks, "thrown stone lures guard")
	for _i in 240: # 4.0s at 60 Hz
		guard.tick(1.0 / 60.0)
	check(guard.pos.distance_to(lure_spot) < 1.5, "lured guard walked to lure spot")
	guard.tick(0.1)
	check(guard.mode == Guard.State.RETURN, "after lure expires guard returns to patrol")
	for _i in 420:
		guard.tick(1.0 / 60.0)
	check(guard.mode == Guard.State.PATROL, "returned guard resumes patrol")

	# Fair warning time + sustained catch (no instant loss).
	var sentry := Guard.new({
		"id": "annex_sentry",
		"pos": Vector3(20, 0, 5),
		"yaw": 0.0, # faces -Z toward (20, 0, -5)
		"catch_seconds": 1.2,
		"catch_radius": 1.8,
		"duty": {"kind": "post", "at": Vector3(20, 0, 5), "yaw": 0.0},
	}, cbs, hunt, pursuit)
	var player_pos := Vector3(20, 0, -5)
	var rep := pursuit.evaluate("visitor", [], 0.0, {"pos": player_pos, "hour": 14.0})
	var target := {"pos": player_pos, "vel": Vector3.ZERO, "light": 1.0, "report": rep, "hour": 14.0}
	sentry.tick(1.0 / 60.0, target)
	check(sentry.mode == Guard.State.PATROL and sentry.meter < 0.1, "fair warning: never instant spot in one frame")
	var saw_curious := false
	var time_to_chase := 0.0
	for step_i in 180:
		var dt := 1.0 / 60.0
		sentry.tick(dt, target)
		if sentry.mode == Guard.State.CURIOUS:
			saw_curious = true
		if sentry.mode == Guard.State.CHASE:
			time_to_chase = float(step_i + 1) * dt
			break
	check(saw_curious and sentry.mode == Guard.State.CHASE and time_to_chase >= 0.45,
		"passes through curious with fair warning time (%.2fs)" % time_to_chase)
	# Move sentry next to player and verify no instant catch; requires ~1.2s sustained reach.
	sentry.pos = player_pos + Vector3(0, 0, 1.0)
	var instant_res := sentry.tick(1.0 / 60.0, target)
	check(not instant_res.caught and instant_res.catch_progress < 0.1, "no instant loss on contact")
	var caught_at := -1.0
	for step_i in 120:
		var dt := 1.0 / 60.0
		var res := sentry.tick(dt, target)
		if res.caught:
			caught_at = float(step_i + 1) * dt
			break
	check(caught_at >= 1.1 and caught_at <= 1.35, "sustained catch takes ~1.2s (%.2fs)" % caught_at)
	var held := sentry.tick(1.0 / 60.0, target)
	check(not held.caught and not held.events.any(func(ev): return ev.kind == "caught"),
		"holding the same player does not fire another capture every frame")

	# Patrol vehicle approaches no-vehicle service passage, dismounts cleanly before entering,
	# then gives up on foot after foot_give_up_seconds.
	var patrol_car := Guard.new({
		"id": "cart_guard",
		"pos": Vector3(15, 0, -5),
		"yaw": -PI * 0.5, # facing +X toward service passage at x >= 40
		"vehicle": {"id": "cart_1", "mounted": true, "speed": 10.0, "dismount_distance": 6.0},
		"duty": {"kind": "post", "at": Vector3(15, 0, -5), "yaw": -PI * 0.5},
	}, cbs, hunt, pursuit)
	patrol_car.alert_to(Vector3(55, 0, -5), "chase")
	var dismounted_before_alley := false
	var entered_alley_mounted := false
	for _i in 300:
		var res := patrol_car.tick(1.0 / 60.0, {"pos": Vector3(55, 0, -5), "hidden": true, "hour": 14.0})
		if patrol_car.is_mounted() and patrol_car.pos.x >= 40.0:
			entered_alley_mounted = true
		for ev: Dictionary in res.events:
			if ev.kind == "dismount":
				dismounted_before_alley = patrol_car.pos.x < 40.5
	check(not entered_alley_mounted and dismounted_before_alley and not patrol_car.is_mounted(),
		"patrol vehicle dismounts before entering no-vehicle service passage (x=%.2f)" % patrol_car.pos.x)
	# Player hides inside service_passage (foot_give_up_seconds = 5.0): guard gives up cleanly.
	var gave_up := false
	for _i in 400:
		var res := patrol_car.tick(1.0 / 60.0, {"pos": Vector3(60, 0, -5), "hidden": true, "hour": 14.0})
		if patrol_car.mode == Guard.State.RETURN:
			gave_up = true
			break
		for ev: Dictionary in res.events:
			if ev.kind == "zone_give_up":
				gave_up = true
	check(gave_up and patrol_car.mode == Guard.State.RETURN, "foot pursuit gives up in alley zone")

	# Roadblock geometry leaves guaranteed clearance gap.
	var rb := Guard.roadblock_layout(Vector3(0, 0, 0), Vector3(0, 0, -1), 2.4, 2.2, 3.5)
	check(rb.cones.size() == 5 and rb.gap_width >= 2.2, "roadblock builds 5 cones and passable gap")
	check(rb.bay_pos.distance_to(rb.gap_center) >= 2.0, "parked roadblock bay leaves clear corridor")
	var rb_guard := Guard.new({"id": "rb_1", "pos": Vector3(0, 0, 0)}, cbs, hunt, pursuit)
	rb_guard.assign_roadblock(Vector3(2, 0, 0), 0.0, 2.2)
	check(rb_guard.duty.kind == "roadblock", "roadblock duty assigned")

	# Verify path, move, and noises pull callbacks are driven cleanly.
	var path_calls := [0]
	var move_calls := [0]
	var pull_noises: Array = []
	var cb_guard := Guard.new({
		"id": "cb_guard", "pos": Vector3(0, 0, 0), "yaw": 0.0,
		"duty": {"kind": "post", "at": Vector3(0, 0, 0), "yaw": 0.0},
	}, {
		"ray": func(_a: Vector3, _b: Vector3) -> bool: return true,
		"floor": func(_p: Vector3) -> float: return 0.0,
		"path": func(_from: Vector3, to: Vector3) -> Array:
			path_calls[0] += 1
			return [Vector3(to.x * 0.5, 0, to.z * 0.5), to],
		"move": func(_g, desired: Vector3, _dir: Vector3, _spd: float, _dt: float) -> Vector3:
			move_calls[0] += 1
			return desired,
		"noises": func(_g) -> Array:
			var out := pull_noises.duplicate()
			pull_noises.clear()
			return out,
		"say": func(_g, _k: String, _i: Dictionary) -> void: pass,
	}, hunt, pursuit)
	pull_noises.append({"at": Vector3(6, 0, 0), "loud": 14.0, "kind": "lure", "source": "player"})
	cb_guard.tick(0.1)
	check(cb_guard.mode == Guard.State.LURED, "noises pull callback triggers LURED")
	check(path_calls[0] >= 1 and move_calls[0] >= 1 and cb_guard.pos.x > 0.0, "path and move callbacks drive guard step")

	# Stuck recovery: boxed-in guard never stays stuck for good.
	var boxed_cbs := {
		"ray": func(_a: Vector3, _b: Vector3) -> bool: return true,
		"floor": func(p: Vector3) -> float: return 0.0 if p.distance_to(Vector3.ZERO) < 0.3 else NAN,
		"say": func(_g, _k: String, _i: Dictionary) -> void: pass,
	}
	var trapped := Guard.new({
		"id": "trapped_1",
		"pos": Vector3.ZERO,
		"stuck_repath_seconds": 0.5,
		"stuck_turn_seconds": 1.2,
		"duty": {"kind": "post", "at": Vector3.ZERO, "yaw": 0.0},
	}, boxed_cbs, hunt, pursuit)
	trapped.lure(Vector3(10, 0, 0), 20.0)
	var recovered := false
	for _i in 150: # 2.5s
		var res := trapped.tick(1.0 / 60.0)
		for ev: Dictionary in res.events:
			if ev.kind == "stuck_recovered":
				recovered = true
		if trapped.mode == Guard.State.RETURN or trapped.mode == Guard.State.PATROL:
			break
	check(recovered and trapped.mode in [Guard.State.RETURN, Guard.State.PATROL],
		"trapped guard recovers from stuck lure instead of freezing forever")


# ------------------------------------ 3. Setting B: Rainy Night Walled Yard

func _yard_rules() -> Dictionary:
	return {
		"wanted_from": 1,
		"wanted_level": 2,
		"wanted_seconds": 45.0,
		"remember_seconds": 90.0,
		"unmistakable": 0.9,
		"blend_cap": 0.88,
		"cooling": {"open": 1.0, "hidden": 3.0},
		"signs": {
			"crouching": {"weight": 0.28, "why": "crouching_in_yard", "help": "stand_up"},
			"running": {"weight": 0.22, "why": "running_at_night", "help": "walk"},
			"recognised": {"weight": 0.50, "why": "coat_recognised", "help": "change_coat"},
			"wanted": {"weight": 0.92, "why": "wanted_intruder", "help": "hide_or_change"},
		},
		"zones": [
			{
				"id": "inner_yard",
				"box": [-25, -40, 25, 10],
				"hours": [20.0, 5.0],
				"allowed_outfits": ["night_watch"],
				"allowed_passes": ["gate_token"],
				"weight": 0.65,
				"why": "night_yard_curfew",
				"help": "pass:gate_token",
				"priority": 1,
			},
		],
	}


func test_rainy_walled_yard() -> void:
	var rules := _yard_rules()
	var pursuit := Pursuit.new(rules)
	var hunt := Hunt.new(pursuit, {"seed": 202, "initial_radius": 6.0, "spread_rate": 1.5, "max_radius": 36.0})

	# Masonry wall along z = -5 (height 3.5 m, x from -15 to 15).
	var walls := [{"a": Vector2(-15, -5), "b": Vector2(15, -5), "height": 3.5}]
	var wall_ray := _make_wall_ray(walls)
	var noises_queue: Array = []
	var barks: Array[String] = []
	var cbs := {
		"ray": wall_ray,
		"floor": func(_p: Vector3) -> float: return 0.0,
		"zones": func(p: Vector3, h: float) -> Dictionary: return pursuit.zone_at(p, h),
		"noises": func(_g) -> Array: return noises_queue,
		"say": func(_g, key: String, _info: Dictionary) -> void: barks.append(key),
	}

	# Never seen through walls: guard at z=0 looking -Z, player at z=-7 (behind wall at z=-5).
	var yard_g := Guard.new({
		"id": "yard_1",
		"pos": Vector3(0, 0, 0),
		"yaw": 0.0,
		"duty": {"kind": "post", "at": Vector3(0, 0, 0), "yaw": 0.0},
	}, cbs, hunt, pursuit)
	var rep_hostile := pursuit.evaluate("intruder", [], 0.0, {"pos": Vector3(0, 0, -7), "hour": 23.0, "weapon": {"id": "blade", "weight": 1.0, "range": 9.0, "why": "blade_in_hand", "help": "{holster}"}})
	for _i in 180:
		yard_g.tick(1.0 / 60.0, {"pos": Vector3(0, 0, -7), "light": 1.0, "report": rep_hostile, "hour": 23.0, "rain": 0.7})
	check(yard_g.meter == 0.0 and not yard_g.seen and yard_g.mode == Guard.State.PATROL,
		"guard NEVER sees through masonry wall even with weapon in hand")

	# Rainy night footsteps: crouching on earth behind wall unheard; sprinting on gravel open heard!
	var step_quiet := Senses.step_loudness("earth", 1.5, true)
	var step_loud := Senses.step_loudness("gravel", 4.8, false)
	var heard_quiet := hunt.report_noise(Vector3(0, 0, -8), step_quiet, "step", [yard_g], wall_ray, 0.7)
	check(heard_quiet.is_empty(), "crouched earth footsteps behind wall in rain go unheard")
	var heard_loud := hunt.report_noise(Vector3(0, 0, -3), step_loud, "step", [yard_g], wall_ray, 0.7)
	check(heard_loud == ["yard_1"], "sprinting gravel footsteps on same side of wall are heard")
	var evs := hunt.tick(0.1)
	for ev in evs:
		yard_g.handle_hunt_event(ev)
	check(yard_g.mode == Guard.State.CURIOUS, "heard footsteps make guard curious")

	# Roof perch & shot lines: near muzzle vs under supersonic crack + repeated shot narrowing.
	var roof_perch := Vector3(0, 6.0, -90)
	hunt.register_perch(roof_perch)
	var g_near := Guard.new({"id": "g_near", "pos": Vector3(12, 0, -70), "yaw": 0.0}, cbs, hunt, pursuit)
	var g_under := Guard.new({"id": "g_under", "pos": Vector3(8, 0, -8), "yaw": 0.0}, cbs, hunt, pursuit)
	var shot1 := hunt.report_shot(roof_perch, Vector3(0, 1.5, 0), [g_near, g_under], cbs.floor)
	check(shot1.heard_ids.size() == 2 and shot1.sectors.size() >= 4, "shot heard by muzzle and crack listeners and generates sectors")
	check(shot1.near != null and Vector3(shot1.near).distance_to(roof_perch) < 20.0, "near listener attributes shot near roof perch")
	# Deliver delayed shot notifications to both guards.
	var shot_evs := hunt.tick(1.0)
	for ev in shot_evs:
		g_near.handle_hunt_event(ev)
		g_under.handle_hunt_event(ev)
	check(g_near.mode == Guard.State.SEARCH and g_under.mode == Guard.State.SEARCH, "both guards enter SEARCH on shot")
	check(g_near.known_pos.distance_to(roof_perch) < g_under.known_pos.distance_to(roof_perch),
		"muzzle listener knows shooter closer than crack listener along trajectory")
	var shot2 := hunt.report_shot(roof_perch + Vector3(2, 0, 0), Vector3(0, 1.5, 0), [g_near, g_under], cbs.floor)
	check(shot2.shots == 2 and shot2.error_deg <= 7.0, "second shot from same roof narrows line error")
	check(hunt.suspicion_of(roof_perch) > 0.3, "remembered shooting perch carries suspicion")
	# Search places claim distinct sectors and spread with time.
	var r_t0 := hunt.search_radius()
	hunt.tick(10.0)
	var r_t10 := hunt.search_radius()
	check(r_t10 > r_t0 + 10.0, "search radius spreads with time (%.1f -> %.1f)" % [r_t0, r_t10])
	var c1 := hunt.next_search_point("g_near", g_near.pos, cbs.floor)
	var c2 := hunt.next_search_point("g_under", g_under.pos, cbs.floor)
	check(not c1.is_empty() and not c2.is_empty() and c1.sector_index != c2.sector_index,
		"guards claim distinct shot-line sectors")
	hunt.fade_memory(96.0)
	check(hunt.remembered_origins.is_empty(), "remembered sniper origins fade over game hours")

	# Oddities: open gate undone by guard, 3 grouped bodies = 1 discovery, hidden body ignored, missing colleague.
	var hunt_odd := Hunt.new(pursuit, {"seed": 303})
	var gate_closed := [false]
	hunt_odd.add_oddity("east_gate", Vector3(0, 0, -2), "door", {"undo": func() -> void: gate_closed[0] = true})
	var door_g := Guard.new({
		"id": "door_g", "pos": Vector3(0, 0, 2), "yaw": 0.0,
		"duty": {"kind": "post", "at": Vector3(0, 0, 2), "yaw": 0.0},
	}, {
		"ray": func(_a: Vector3, _b: Vector3) -> bool: return true,
		"floor": func(_p: Vector3) -> float: return 0.0,
		"say": func(_g, k: String, _i: Dictionary) -> void: barks.append(k),
	}, hunt_odd, pursuit)
	for _i in 300:
		door_g.tick(1.0 / 60.0)
		if gate_closed[0]:
			break
	check(gate_closed[0], "guard spots open door, walks over and shuts it")

	hunt_odd.add_oddity("b1", Vector3(0, 0, -3), "body", {"lethal": true})
	hunt_odd.add_oddity("b2", Vector3(3, 0, -4), "body", {"lethal": true})
	hunt_odd.add_oddity("b3", Vector3(-3, 0, -4), "body", {"lethal": false})
	hunt_odd.add_oddity("b_hid", Vector3(1, 0, -2), "body", {"lethal": true, "hidden": true})
	var body_find := hunt_odd.check_oddities("g_a", Vector3(0, 1.55, 2), Vector3(0, 0, -1))
	check(body_find.count == 3 and body_find.lethal_count == 2, "three nearby unhidden bodies discovered as one incident")
	var body_second := hunt_odd.check_oddities("g_b", Vector3(0, 1.55, 2), Vector3(0, 0, -1))
	check(body_second.is_empty(), "hidden body ignored and already-found bodies do not re-trigger")

	# Missing colleague triggers once.
	var mate_g := Guard.new({"id": "mate_a", "pos": Vector3(0, 0, 0), "missing_grace": 2.0}, cbs, hunt_odd, pursuit)
	check(not mate_g.check_missing_mate("mate_b", Vector3(5, 0, 0), false, 1.0), "missing mate waits for grace window")
	check(mate_g.check_missing_mate("mate_b", Vector3(5, 0, 0), false, 1.2), "missing mate triggers search after grace")
	check(mate_g.mode == Guard.State.SEARCH, "guard searches for missing colleague")
	var mate_g2 := Guard.new({"id": "mate_c", "pos": Vector3(0, 0, 0), "missing_grace": 0.1}, cbs, hunt_odd, pursuit)
	check(not mate_g2.check_missing_mate("mate_b", Vector3(5, 0, 0), false, 0.5), "same missing colleague is not reported twice")

	# Delayed telling between guards + giving up when pursuit cools to 0.
	pursuit.alert(2, 10.0, "intruder", 1)
	var hunt_tell := Hunt.new(pursuit, {"seed": 404})
	hunt_tell.tick(0.01) # sync _was_hot = true
	var g_caller := Guard.new({"id": "caller", "pos": Vector3(0, 0, 0)}, cbs, hunt_tell, pursuit)
	var g_peer := Guard.new({"id": "peer", "pos": Vector3(24, 0, 0)}, cbs, hunt_tell, pursuit)
	var g_far := Guard.new({"id": "far", "pos": Vector3(60, 0, 0)}, cbs, hunt_tell, pursuit)
	var sent := hunt_tell.tell("caller", g_caller.pos, Vector3(0, 0, -10), "spotted", [g_caller, g_peer, g_far], 35.0)
	check(sent == 1, "tell reaches only guards within range")
	var early_evs := hunt_tell.tick(0.4) # delay = 0.5 + 24/60 = 0.9s
	check(early_evs.is_empty() and g_peer.mode == Guard.State.PATROL, "telling has realistic delay (not instant)")
	var due_evs := hunt_tell.tick(0.6)
	for ev in due_evs:
		g_peer.handle_hunt_event(ev)
		g_far.handle_hunt_event(ev)
	check(g_peer.mode == Guard.State.SEARCH and g_far.mode == Guard.State.PATROL,
		"peer enters SEARCH after relay delay; distant guard stays on patrol")
	hunt_tell.note_sighting(Vector3(0, 0, -10), Vector3.ZERO, "caller")
	pursuit.tick(12.0, false, "intruder", "open")
	check(pursuit.level() == 0, "pursuit cooled to zero")
	var end_evs := hunt_tell.tick(0.1)
	var got_give_up := false
	for ev in end_evs:
		if ev.type == "give_up":
			got_give_up = true
		g_peer.handle_hunt_event(ev)
	check(got_give_up and g_peer.mode == Guard.State.RETURN, "hunt gives up when pursuit cools and sends guard back")

	# Crowd/company blending by pace + weapon distance + single evaluate() for display & guards.
	var p_pos := Vector3(50, 0, 50) # outside restricted inner_yard
	var crowd := [
		{"pos": p_pos + Vector3(1.5, 0, 0.5), "vel": Vector3(0, 0, -1.4)},
		{"pos": p_pos + Vector3(-1.8, 0, -0.5), "vel": Vector3(0, 0, -1.4)},
		{"pos": p_pos + Vector3(0.5, 0, 2.0), "vel": Vector3(0, 0, -1.4)},
	]
	pursuit.alert(1, 30.0, "grey_coat", 0) # marks grey_coat as recognised (weight 0.50)
	var rep_alone := pursuit.evaluate("grey_coat", [], 0.0, {"pos": p_pos, "vel": Vector3(0, 0, -1.4), "neighbours": []})
	var rep_pace := pursuit.evaluate("grey_coat", [], 0.0, {"pos": p_pos, "vel": Vector3(0, 0, -1.4), "neighbours": crowd})
	var rep_sprint := pursuit.evaluate("grey_coat", ["running"], 0.0, {"pos": p_pos, "vel": Vector3(0, 0, -4.6), "neighbours": crowd})
	check(rep_pace.blended and is_equal_approx(rep_pace.company_pace, 1.4), "walking at company pace blends in")
	check(rep_pace.score < rep_alone.score * 0.25, "blending sharply reduces non-unmistakable suspicion")
	check(not rep_sprint.blended and rep_sprint.blend == 0.0, "sprinting past walking crowd breaks blend")
	# Finite-range weapon: same report feeds display tokens AND guards at different distances.
	var rep_blade := pursuit.evaluate("grey_coat", [], 0.0, {
		"pos": p_pos, "vel": Vector3(0, 0, -1.4), "neighbours": crowd,
		"weapon": {"id": "blade", "weight": 1.0, "range": 9.0, "why": "blade_in_hand", "help": "{holster}"},
	})
	check(rep_blade.tokens.size() == 2 and rep_blade.tokens[0].id == "blade" and rep_blade.tokens[0].help == "{holster}",
		"display tokens sorted heaviest-first with why and help")
	var s_far := Pursuit.score_at(rep_blade, 15.0)
	var s_near := Pursuit.score_at(rep_blade, 6.0)
	var direct_far: float = float(pursuit.evaluate("grey_coat", [], 0.0, {
		"pos": p_pos, "vel": Vector3(0, 0, -1.4), "neighbours": crowd, "distance": 15.0,
		"weapon": {"id": "blade", "weight": 1.0, "range": 9.0, "why": "blade_in_hand", "help": "{holster}"},
	}).score)
	var direct_near: float = float(pursuit.evaluate("grey_coat", [], 0.0, {
		"pos": p_pos, "vel": Vector3(0, 0, -1.4), "neighbours": crowd, "distance": 6.0,
		"weapon": {"id": "blade", "weight": 1.0, "range": 9.0, "why": "blade_in_hand", "help": "{holster}"},
	}).score)
	check(is_equal_approx(s_far, direct_far) and is_equal_approx(s_near, direct_near),
		"score_at(report, d) matches evaluate(..., distance=d) exactly")
	check(s_far < 0.15 and is_equal_approx(s_near, 1.0),
		"concealed blade invisible at 15m in crowd, unmistakable at 6m")


# ------------------------------------ 4. Frame-rate independence (20/60/144 Hz)

func _sim_hz(hz: int) -> Dictionary:
	var dt := 1.0 / float(hz)
	var pursuit := Pursuit.new(_campus_rules())
	var hunt := Hunt.new(pursuit, {"seed": 505})
	var walls := [{"a": Vector2(5, -25), "b": Vector2(5, -5), "height": 4.0}]
	var ray := _make_wall_ray(walls)
	var cbs := {
		"ray": ray,
		"floor": func(_p: Vector3) -> float: return 0.0,
		"zones": func(p: Vector3, h: float) -> Dictionary: return pursuit.zone_at(p, h),
	}
	var guard := Guard.new({
		"id": "hz_guard",
		"pos": Vector3(0, 0, 0),
		"yaw": 0.0,
		"lose_sight_seconds": 2.0,
		"search_seconds": 3.0,
		"duty": {"kind": "beat", "points": [Vector3(0, 0, 0), Vector3(0, 0, -4)], "loop": true, "pause": 0.5},
	}, cbs, hunt, pursuit)
	var t_curious := -1.0
	var t_chase := -1.0
	var t_search := -1.0
	var t_return := -1.0
	var total_steps := hz * 11 # 11.0 seconds
	for i in total_steps:
		var t := float(i) * dt
		# 0..3.5s: visible trespassing player walks slowly at z = -12; 3.5..11s: ducks behind wall at x = 10, z = -15.
		var p_pos := Vector3(-1.0 + t * 0.4, 0, -12.0) if t < 3.5 else Vector3(12.0, 0, -15.0)
		var p_vel := Vector3(0.4, 0, 0) if t < 3.5 else Vector3.ZERO
		var rep := pursuit.evaluate("visitor", [], 0.0, {"pos": Vector3(25, 0, -5), "hour": 14.0}) # score 0.72
		var res := guard.tick(dt, {"pos": p_pos, "vel": p_vel, "light": 1.0, "report": rep, "hour": 14.0})
		if res.seen and pursuit.level() == 0:
			pursuit.alert(1, 5.0, "visitor", 0)
		pursuit.tick(dt, res.seen, "visitor", "open")
		var evs := hunt.tick(dt)
		for ev in evs:
			guard.handle_hunt_event(ev)
		if t_curious < 0.0 and guard.mode == Guard.State.CURIOUS:
			t_curious = t
		if t_chase < 0.0 and guard.mode == Guard.State.CHASE:
			t_chase = t
		if t_search < 0.0 and guard.mode == Guard.State.SEARCH:
			t_search = t
		if t_return < 0.0 and t_search >= 0.0 and guard.mode == Guard.State.RETURN:
			t_return = t
	return {
		"t_curious": t_curious,
		"t_chase": t_chase,
		"t_search": t_search,
		"t_return": t_return,
		"end_state": guard.mode,
		"end_pos": guard.pos,
		"end_meter": guard.meter,
		"pursuit_left": pursuit.state().left,
	}


func test_frame_rates() -> void:
	var r20 := _sim_hz(20)
	var r60 := _sim_hz(60)
	var r144 := _sim_hz(144)
	check(r60.t_curious > 0.0 and r60.t_chase > r60.t_curious and r60.t_search > r60.t_chase and r60.t_return > r60.t_search,
		"frame-rate scenario traverses curious -> chase -> search -> return")
	for pair in [[r20, r60, "20vs60"], [r144, r60, "144vs60"]]:
		var a: Dictionary = pair[0]
		var b: Dictionary = pair[1]
		var tag: String = pair[2]
		check(absf(a.t_curious - b.t_curious) <= 0.12, "%s curious timing within 0.12s (%.3f vs %.3f)" % [tag, a.t_curious, b.t_curious])
		check(absf(a.t_chase - b.t_chase) <= 0.12, "%s chase timing within 0.12s (%.3f vs %.3f)" % [tag, a.t_chase, b.t_chase])
		check(absf(a.t_search - b.t_search) <= 0.15, "%s search timing within 0.15s (%.3f vs %.3f)" % [tag, a.t_search, b.t_search])
		check(absf(a.t_return - b.t_return) <= 0.20, "%s return timing within 0.20s (%.3f vs %.3f)" % [tag, a.t_return, b.t_return])
		check(a.end_state == b.end_state, "%s equal end state" % tag)
		check(a.end_pos.distance_to(b.end_pos) <= 0.35, "%s end position within 0.35m (%.3f)" % [tag, a.end_pos.distance_to(b.end_pos)])
		check(absf(a.end_meter - b.end_meter) <= 0.03, "%s end meter within 0.03" % tag)
		check(absf(a.pursuit_left - b.pursuit_left) <= 0.10, "%s pursuit timer within 0.10s" % tag)


# ------------------------------------ 5. Save and restore midway (JSON)

func test_save_restore() -> void:
	var rules := _campus_rules()
	var p1 := Pursuit.new(rules)
	var h1 := Hunt.new(p1, {"seed": 707})
	var cbs := {
		"ray": func(_a: Vector3, _b: Vector3) -> bool: return true,
		"floor": func(_p: Vector3) -> float: return 0.0,
		"zones": func(pos: Vector3, hr: float) -> Dictionary: return p1.zone_at(pos, hr),
	}
	var g_chase := Guard.new({"id": "s_chase", "pos": Vector3(12, 0, -2), "yaw": 0.0,
		"vehicle": {"id": "v1", "mounted": true, "speed": 9.0, "dismount_distance": 5.0}}, cbs, h1, p1)
	var g_search := Guard.new({"id": "s_search", "pos": Vector3(0, 0, 5), "yaw": 0.0}, cbs, h1, p1)
	var g_lure := Guard.new({"id": "s_lure", "pos": Vector3(-10, 0, 0), "yaw": 0.0}, cbs, h1, p1)

	p1.report_offence("vehicle.wreck", true, "visitor", 0, 5.0, Vector3(15, 0, 0), 14.0)
	h1.add_oddity("gate_1", Vector3(4, 0, -8), "door")
	h1.report_shot(Vector3(0, 5, -60), Vector3(0, 1.5, 0), [g_search], cbs.floor)
	h1.tell("s_chase", g_chase.pos, Vector3(25, 0, -5), "spotted", [g_chase, g_search], 40.0)
	g_chase.alert_to(Vector3(35, 0, -5), "chase")
	g_search.alert_to(Vector3(0, 0, -15), "search", 18.0)
	g_lure.lure(Vector3(-4, 0, -6), 7.0)

	# Step 1.5s before saving midway.
	var dt := 1.0 / 60.0
	for _i in 90:
		var evs := h1.tick(dt)
		for g in [g_chase, g_search, g_lure]:
			for ev in evs:
				g.handle_hunt_event(ev)
			g.tick(dt, {"pos": Vector3(35, 0, -5), "hidden": true, "hour": 14.0})
		p1.tick(dt, false, "visitor", "open")

	# Full JSON round-trip snapshot.
	var saved_json := JSON.stringify({
		"pursuit": p1.state(),
		"hunt": h1.state(),
		"guards": [g_chase.state(), g_search.state(), g_lure.state()],
	})
	var loaded: Dictionary = JSON.parse_string(saved_json)
	var p2 := Pursuit.new(rules)
	p2.restore(loaded.pursuit)
	var h2 := Hunt.new(p2, {"seed": 999}) # different seed proves rng_state restores!
	h2.restore(loaded.hunt)
	var cbs2 := {
		"ray": func(_a: Vector3, _b: Vector3) -> bool: return true,
		"floor": func(_p: Vector3) -> float: return 0.0,
		"zones": func(pos: Vector3, hr: float) -> Dictionary: return p2.zone_at(pos, hr),
	}
	var g2_chase := Guard.new({"id": "s_chase", "pos": Vector3.ZERO,
		"vehicle": {"id": "v1", "mounted": true, "speed": 9.0, "dismount_distance": 5.0}}, cbs2, h2, p2)
	var g2_search := Guard.new({"id": "s_search", "pos": Vector3.ZERO}, cbs2, h2, p2)
	var g2_lure := Guard.new({"id": "s_lure", "pos": Vector3.ZERO}, cbs2, h2, p2)
	g2_chase.restore(loaded.guards[0])
	g2_search.restore(loaded.guards[1])
	g2_lure.restore(loaded.guards[2])

	# Step both original and restored side by side for 4.0s.
	for _i in 240:
		var evs1 := h1.tick(dt)
		var evs2 := h2.tick(dt)
		for g in [g_chase, g_search, g_lure]:
			for ev in evs1: g.handle_hunt_event(ev)
			g.tick(dt, {"pos": Vector3(35, 0, -5), "hidden": true, "hour": 14.0})
		for g in [g2_chase, g2_search, g2_lure]:
			for ev in evs2: g.handle_hunt_event(ev)
			g.tick(dt, {"pos": Vector3(35, 0, -5), "hidden": true, "hour": 14.0})
		p1.tick(dt, false, "visitor", "open")
		p2.tick(dt, false, "visitor", "open")

	check(p1.level() == p2.level() and is_equal_approx(p1.state().left, p2.state().left), "restored pursuit matches countdown")
	check(is_equal_approx(h1.clock, h2.clock) and h1.last_seen.distance_to(h2.last_seen) < 1e-4, "restored hunt matches clock and last_seen")
	check(not h2.shot_line.is_empty() and h1.shot_line.sectors.size() == h2.shot_line.sectors.size(), "restored hunt preserves shot_line sectors")
	var claim1 := h1.next_search_point("check_sync", Vector3.ZERO, cbs.floor)
	var claim2 := h2.next_search_point("check_sync", Vector3.ZERO, cbs2.floor)
	check(claim1.kind == claim2.kind and claim1.sector_index == claim2.sector_index and Vector3(claim1.at).distance_to(claim2.at) < 1e-3,
		"restored hunt assigns identical next search sector")
	for pair in [[g_chase, g2_chase, "chase"], [g_search, g2_search, "search"], [g_lure, g2_lure, "lure"]]:
		var a: Guard = pair[0]
		var b: Guard = pair[1]
		var label: String = pair[2]
		check(a.mode == b.mode and a.is_mounted() == b.is_mounted(), "restored %s guard matches state & vehicle" % label)
		check(a.pos.distance_to(b.pos) < 1e-3 and absf(a.yaw - b.yaw) < 1e-3 and absf(a.meter - b.meter) < 1e-4,
			"restored %s guard matches pos/yaw/meter (d=%.5f)" % [label, a.pos.distance_to(b.pos)])


# ------------------------------------ 6. Cost benchmark for 50 guards

func test_cost_50_guards() -> void:
	var rules := _campus_rules()
	var pursuit := Pursuit.new(rules)
	var hunt := Hunt.new(pursuit, {"seed": 808})
	var walls: Array = []
	for i in 12:
		var x := -60.0 + float(i) * 11.0
		walls.append({"a": Vector2(x, -10.0), "b": Vector2(x + 6.0, -10.0), "height": 3.5})
	var ray := _make_wall_ray(walls)
	var cbs := {
		"ray": ray,
		"floor": func(_p: Vector3) -> float: return 0.0,
		"zones": func(pos: Vector3, hr: float) -> Dictionary: return pursuit.zone_at(pos, hr),
	}
	var guards: Array[Guard] = []
	for i in 50:
		var gx := -75.0 + float(i % 10) * 16.0
		var gz := -60.0 + float(int(i / 10.0)) * 28.0
		var cfg := {
			"id": "bench_%d" % i,
			"pos": Vector3(gx, 0, gz),
			"yaw": float(i % 4) * (PI * 0.5),
			"duty": {"kind": "beat", "points": [Vector3(gx, 0, gz), Vector3(gx + 10.0, 0, gz)], "loop": true, "pause": 1.0},
		}
		if i < 4:
			cfg["vehicle"] = {"id": "car_%d" % i, "mounted": true, "speed": 10.0, "dismount_distance": 8.0}
		var g := Guard.new(cfg, cbs, hunt, pursuit)
		if i >= 4 and i < 12:
			g.alert_to(Vector3(10, 0, -5), "search", 40.0)
		elif i >= 12 and i < 16:
			g.alert_to(Vector3(20, 0, -5), "chase")
		elif i >= 16 and i < 20:
			g.lure(Vector3(gx + 4.0, 0, gz + 4.0), 15.0)
		guards.append(g)

	var dt := 1.0 / 60.0
	var samples_us: Array[int] = []
	var total_us := 0
	var ticks := 300
	# Warm up 10 ticks.
	for w in 10:
		var wp := Vector3(20.0 + sin(float(w) * 0.1) * 10.0, 0, -5.0)
		var rep := pursuit.evaluate("visitor", [], 0.0, {"pos": wp, "hour": 14.0})
		for g in guards:
			g.tick(dt, {"pos": wp, "vel": Vector3(1.5, 0, 0), "light": 1.0, "report": rep, "hour": 14.0})
		hunt.tick(dt)
	for i in ticks:
		var p_pos := Vector3(20.0 + sin(float(i) * 0.05) * 12.0, 0, -5.0 + cos(float(i) * 0.04) * 8.0)
		var t0 := Time.get_ticks_usec()
		var rep := pursuit.evaluate("visitor", [], 0.0, {"pos": p_pos, "hour": 14.0})
		var target := {"pos": p_pos, "vel": Vector3(1.5, 0, 0), "light": 1.0, "report": rep, "hour": 14.0}
		var any_seen := false
		for g in guards:
			var res := g.tick(dt, target)
			if res.seen:
				any_seen = true
		pursuit.tick(dt, any_seen, "visitor", "open")
		var evs := hunt.tick(dt)
		if not evs.is_empty():
			for g in guards:
				for ev in evs:
					g.handle_hunt_event(ev)
		var elapsed := Time.get_ticks_usec() - t0
		samples_us.append(elapsed)
		total_us += elapsed
	samples_us.sort()
	var mean_ms := float(total_us) / (float(ticks) * 1000.0)
	var med_ms := float(samples_us[ticks / 2]) / 1000.0
	var p95_ms := float(samples_us[int(ticks * 0.95)]) / 1000.0
	var min_ms := float(samples_us[0]) / 1000.0
	var max_ms := float(samples_us[-1]) / 1000.0
	print("COST 50 guards (%d ticks @ 60Hz): median=%.3f ms mean=%.3f ms p95=%.3f ms range=%.3f..%.3f ms" % [
		ticks, med_ms, mean_ms, p95_ms, min_ms, max_ms])
	check(med_ms < 5.0, "50-guard tick median under 5.0 ms (%.3f ms)" % med_ms)


func _initialize() -> void:
	test_senses()
	test_sunny_campus()
	test_rainy_walled_yard()
	test_frame_rates()
	test_save_restore()
	test_cost_50_guards()
	if failed == 0:
		print("ANKA GUARDS OK, %d checks" % checks)
	quit(int(failed > 0))
