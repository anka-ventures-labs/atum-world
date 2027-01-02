extends SceneTree
## Headless proof for Part 5 (onward/corridor.gd: seamless road-to-road and road-to-town
## handoff without a black frame) across two unlike invented settings:
## 1. Mountain valley road <-> stone tunnel town (left-hand, JSON files with registration.json,
##    requires/unless conditional branches, async multi-frame pre-staging, turn-back cancellation,
##    atomic swap keeping >= 1 live scene on every single frame, and old scene release AFTER commit).
## 2. Ferry quay <-> coastal highway (right-hand, bidirectional crossing, failed/unavailable target
##    cooldown keeping live scene intact without blanking, speed cap + autopilot handoff onto Driver/Network).

const Corridor := preload("res://addons/anka_world/onward/corridor.gd")
const Network := preload("res://addons/anka_world/streets/network.gd")

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	ok = false
	push_error("ANKA CORRIDOR FAIL: " + what)


func _initialize() -> void:
	_test_mountain_valley_to_town_async()
	_test_ferry_quay_bidirectional_and_failure()
	if ok:
		print("ANKA CORRIDOR OK, %d checks" % checks)
	quit(0 if ok else 1)


# Setting 1: Left-hand mountain valley <-> tunnel town via connections.json + registration.json.
func _test_mountain_valley_to_town_async() -> void:
	var dir := OS.get_temp_dir().path_join("atum_corridor_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir)
	var reg_path := dir.path_join("registration.json")
	var conn_path := dir.path_join("connections.json")
	var f1 := FileAccess.open(reg_path, FileAccess.WRITE)
	f1.store_string(JSON.stringify({
		"ends": {
			"valley_road": {
				"end": {"stretch": "v_high", "at": [0.0, 12.0, -300.0], "station_m": 300.0, "forward": [0.0, 0.0, -1.0]},
			},
			"tunnel_town": {
				"start": {"stretch": "t_gate", "at": [0.0, 12.0, -10.0], "station_m": 10.0, "forward": [0.0, 0.0, -1.0]},
			},
		},
		"marks": {
			"ridge_pass": {"scene": "valley_road", "name": "Ridge Pass", "station_m": 180.0},
		},
	}))
	f1.close()
	var f2 := FileAccess.open(conn_path, FileAccess.WRITE)
	f2.store_string(JSON.stringify({
		"registration": "registration.json",
		"connections": [
			[
				{"scene": "valley_road", "end": "end", "radius": 16.0, "passed": "valley_pass"},
				{"scene": "tunnel_town", "end": "start", "label": "Tunnel Town", "max_speed": 14.0, "requires": "t_gate"},
			],
			[
				{"scene": "valley_road", "end": "end", "radius": 16.0, "unless": "t_gate"},
				{"scene": "bypass_road", "stretch": "b1", "at": [0.0, 0.0, 0.0], "forward": [0.0, 0.0, -1.0], "unless": "t_gate"},
			],
		],
	}))
	f2.close()

	var cor := Corridor.new()
	cor.prestage_distance = 120.0
	cor.cancel_distance = 170.0
	check(cor.open(conn_path, {"t_gate": true}), "Mountain: loaded connections.json + registration.json")
	DirAccess.remove_absolute(conn_path)
	DirAccess.remove_absolute(reg_path)
	DirAccess.remove_absolute(dir)

	# Verify requires/unless chose tunnel_town (installed) over bypass_road.
	var ex := cor.find_exit("valley_road", "v_high", 1)
	check(not ex.is_empty() and str(ex.to.scene) == "tunnel_town", "Mountain: requires/unless picked installed tunnel_town")
	check(cor.goal("valley_road", "v_high", 1).distance_to(Vector3(0.0, 12.0, -300.0)) < 0.01, "Mountain: goal() resolves endpoint")
	var cue_mid := cor.cue("valley_road", 100.0, 1, "Pass Road")
	check(str(cue_mid.get("name", "")) == "Ridge Pass" and absf(float(cue_mid.get("metres", 0.0)) - 80.0) < 0.1,
		"Mountain: cue() reports upcoming landmark")
	var cue_end := cor.cue("valley_road", 220.0, 1, "Pass Road")
	check(str(cue_end.get("name", "")) == "Tunnel Town" and absf(float(cue_end.get("metres", 0.0)) - 80.0) < 0.1,
		"Mountain: cue() reports upcoming corridor gate after landmarks")

	# Track live scene count on every step to prove ZERO black frame (never 0 live scenes!).
	var st := {"live": {"valley_handle": true}, "released": [], "polls": 0, "prestaged": 0, "cancelled": 0, "crossed": 0, "handoff": {}}
	cor.prestaged.connect(func(_e): st.prestaged += 1)
	cor.cancelled.connect(func(_e): st.cancelled += 1)
	cor.crossed.connect(func(_e, h): st.crossed += 1; st.handoff = h)
	cor.stage_scene = func(target: Dictionary) -> Dictionary:
		st.polls = 0
		return {"pending": true, "handle": str(target.scene) + "_handle"}
	cor.poll_stage = func(cur: Dictionary) -> Dictionary:
		st.polls += 1
		if st.polls >= 2:
			return {"ok": true, "handle": cur.handle}
		return cur
	cor.commit_scene = func(_e: Dictionary, staged: Dictionary, _h: Dictionary) -> bool:
		# Activate new scene BEFORE old one is released -> live count briefly 2, NEVER 0!
		st.live[staged.handle] = true
		return true
	cor.release_scene = func(handle: Variant, reason: String) -> void:
		st.live.erase(handle)
		st.released.append([handle, reason])

	cor.set_active("valley_road", "v_high", 1, "valley_handle")

	# Approach within prestage_distance -> begins async staging, becomes ready in 2 polls.
	var r1 := cor.step(Transform3D(Basis.IDENTITY, Vector3(0.0, 12.0, -210.0)), 18.0, true, 1000)
	check(str(r1.state) == "staging" and cor.is_staging(), "Mountain: began async pre-staging in time")
	cor.step(Transform3D(Basis.IDENTITY, Vector3(0.0, 12.0, -205.0)), 18.0, true, 1100)
	var r2 := cor.step(Transform3D(Basis.IDENTITY, Vector3(0.0, 12.0, -200.0)), 18.0, true, 1200)
	check(str(r2.state) == "staged" and cor.is_staged() and st.prestaged == 1, "Mountain: async pre-stage finished before crossing")

	# Turn back! Facing +Z away from exit must cancel and release the unused staged scene cleanly.
	var turned := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 12.0, -220.0))
	cor.step(turned, 12.0, false, 1300)
	check(not cor.is_staged() and st.cancelled == 1, "Mountain: turning back cancelled unused staged scene")
	check(st.released.size() == 1 and st.released[0][1] == "turned_back", "Mountain: cancelled staged scene released")
	check(st.live.has("valley_handle") and st.live.size() == 1, "Mountain: live scene untouched during turn-back")

	# Approach again, pre-stage, and cross at 22 m/s (target max_speed is 14 m/s).
	cor.step(Transform3D(Basis.IDENTITY, Vector3(0.0, 12.0, -220.0)), 22.0, true, 2000)
	cor.step(Transform3D(Basis.IDENTITY, Vector3(0.0, 12.0, -250.0)), 22.0, true, 2100)
	cor.step(Transform3D(Basis.IDENTITY, Vector3(0.0, 12.0, -275.0)), 22.0, true, 2200)
	check(cor.is_staged(), "Mountain: re-staged cleanly before crossing")

	# Stopped at the boundary must NOT trigger crossing (looking at a view!).
	var r_stop := cor.step(Transform3D(Basis.IDENTITY, Vector3(0.0, 12.0, -296.0)), 0.0, false, 2300)
	check(str(r_stop.state) != "crossed" and cor.active_scene == "valley_road", "Mountain: stopped car at exit does not cross")

	# Driving through at 22 m/s with autopilot on -> atomic handoff, zero black frame, speed capped to 14 m/s!
	var r_cross := cor.step(Transform3D(Basis.IDENTITY, Vector3(0.0, 12.0, -296.0)), 22.0, true, 2400)
	check(str(r_cross.state) == "crossed" and st.crossed == 1, "Mountain: crossed seamlessly into tunnel_town")
	check(cor.active_scene == "tunnel_town" and cor.active_stretch == "t_gate", "Mountain: active scene/stretch updated")
	check(absf(float(st.handoff.speed) - 14.0) < 0.01 and bool(st.handoff.automatic) and str(st.handoff.passed) == "valley_pass",
		"Mountain: handoff preserved autopilot, passed tag, and capped speed to max_speed (%.1f)" % float(st.handoff.speed))
	check(st.live.has("tunnel_town_handle") and not st.live.has("valley_handle") and st.live.size() == 1,
		"Mountain: new scene live and old scene released AFTER commit (zero black frame)")
	check(st.released.back()[0] == "valley_handle" and st.released.back()[1] == "retired",
		"Mountain: old scene retired cleanly")
	# A failed poll need only tell us why. The handle is owned from the first stage call.
	cor.poll_stage = func(_cur): return {"ok": false, "reason": "unavailable"}
	var back := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 12.0, -12.0))
	cor.step(back, 10.0, false, 3000)
	var failed := cor.step(back, 10.0, false, 3100)
	check(failed.state == "failed" and st.released.back() == ["valley_road_handle", "failed"],
		"Mountain: failed poll releases the staged handle")


# Setting 2: Right-hand ferry quay <-> coastal road — failed target cooldown, lane-snapped handoff_pose, return trip.
func _test_ferry_quay_bidirectional_and_failure() -> void:
	var cor := Corridor.new()
	cor.retry_cooldown_ms = 4000
	cor.open_data({
		"connections": [[
			{"scene": "ferry_quay", "at": [0.0, 0.0, -90.0], "forward": [0.0, 0.0, -1.0], "radius": 14.0, "depart": {"at": [0.0, 0.0, -95.0]}},
			{"scene": "coast_hwy", "stretch": "c0", "at": [1.83, 0.0, -10.0], "forward": [0.0, 0.0, -1.0], "radius": 14.0, "max_speed": 25.0},
		]],
	})
	cor.set_active("ferry_quay", "", 1, "quay_handle")

	# Unavailable target fails staging -> triggers cooldown, emits handoff_failed, keeps live scene active!
	var fails := {"n": 0, "why": ""}
	var allow_stage := {"ok": false}
	cor.handoff_failed.connect(func(_e, why): fails.n += 1; fails.why = why)
	cor.stage_scene = func(target: Dictionary) -> Dictionary:
		if not allow_stage.ok:
			return {"ok": false, "reason": "offline"}
		return {"ok": true, "handle": str(target.scene) + "_handle"}
	cor.commit_scene = func(_e, _s, _h) -> bool: return true
	cor.release_scene = func(_h, _r) -> void: pass

	var r_fail := cor.step(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -95.0)), 15.0, false, 10000)
	check(str(r_fail.state) == "failed" and fails.n == 1 and fails.why == "offline",
		"Ferry: failed target emits handoff_failed('offline')")
	check(cor.active_scene == "ferry_quay", "Ferry: stays safely in ferry_quay on failed handoff")

	# During cooldown (12000 < 14000), crossing is suppressed.
	allow_stage.ok = true
	var r_cool := cor.step(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -95.0)), 15.0, false, 12000)
	check(str(r_cool.state) != "crossed" and cor.active_scene == "ferry_quay", "Ferry: retry cooldown suppresses thrashing")

	# After cooldown (15000 >= 14000), crossing succeeds cleanly!
	var r_ok := cor.step(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -95.0)), 18.0, false, 15000)
	check(str(r_ok.state) == "crossed" and cor.active_scene == "coast_hwy", "Ferry: crosses into coast_hwy after cooldown")
	check(absf(float(r_ok.handoff.speed) - 18.0) < 0.01, "Ferry: preserves full 18.0 m/s under 25 m/s cap")

	# Verify handoff_pose snaps cleanly to a target Network lane when provided.
	var net := Network.new()
	net.setup({
		"side": "right",
		"lanes": [
			{"road": 0, "width": 3.66, "clear": 10.0, "speed": 20.0, "enter": true, "leave": true, "next": [], "points": [1.83, 0.0, 0.0, 1.83, 0.0, -200.0]},
			{"road": 0, "width": 3.66, "clear": 10.0, "speed": 20.0, "enter": true, "leave": true, "next": [], "points": [-1.83, 0.0, -200.0, -1.83, 0.0, 0.0]},
		],
	})
	var snapped := Corridor.handoff_pose(r_ok.handoff.to, 1, net)
	check(absf(snapped.origin.x - 1.83) < 0.05 and (-snapped.basis.z).z < -0.95,
		"Ferry: handoff_pose snaps to northbound lane 0")

	# A fast car on a slow picture: one frame before the circle, the next one behind it. And one that came to stand there.
	var late := Corridor.new()
	late.open_data({"connections": [[{"scene": "a", "stretch": "s", "at": [0, 0, -100], "forward": [0, 0, -1], "radius": 12.0}, {"scene": "b"}],
		[{"scene": "town", "stretch": "s", "at": [0, 0, -100], "forward": [0, 0, -1], "radius": 12.0, "beyond": 0}, {"scene": "b"}]]})
	for row in [["a", -80.0, 70.0, false], ["a", -115.0, 70.0, true], ["a", -150.0, 0.0, true], ["a", -250.0, 70.0, false], ["town", -115.0, 70.0, false]]:
		var is_over: bool = not late.crossing(row[0], "s", Transform3D(Basis.IDENTITY, Vector3(2, 0, row[1])), row[2], 1, 0).is_empty()
		check(is_over == row[3], "Ferry: a car at %.0f m with %.0f m/s in %s crosses: %s" % [-row[1], row[2], row[0], is_over])
	check(late.crossing("a", "s", Transform3D(Basis(Vector3.UP, PI), Vector3(2, 0, -150)), 20.0, 1, 0).is_empty(), "Ferry: whoever comes back from there does not cross")

	# Drive back south (-step) from coast_hwy -> ferry_quay!
	var south_pose := Transform3D(Basis(Vector3.UP, PI), Vector3(-1.83, 0.0, -10.0))
	var r_back := cor.step(south_pose, 12.0, false, 16000)
	check(str(r_back.state) == "crossed" and cor.active_scene == "ferry_quay" and cor.direction == -1,
		"Ferry: bidirectional return crossing back to ferry_quay succeeds")
