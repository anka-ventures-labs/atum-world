extends SceneTree
## Headless tests for campaign extensions in addons/anka_world/journey/
## (`line.gd`, `trip.gd`, `step_host.gd`) on two invented, unlike settings:
## A. A night watchman's shift (custom host clock, opening hours over midnight,
##    consequence a day later + conditional drop, lost step with another way on,
##    saved & loaded mid-step with StepHost.resume()).
## B. A baker's week in two languages via interface/loc.gd + journey/trip.gd
##    (declarative start/after/end beats, token-gated queue with scene/card/paper/reward,
##    skip + save/load mid-queue paying once, StepHost waiting words and clear() cancellation).

const Line := preload("res://addons/anka_world/journey/line.gd")
const Trip := preload("res://addons/anka_world/journey/trip.gd")
const StepHost := preload("res://addons/anka_world/journey/step_host.gd")
const Spots := preload("res://addons/anka_world/interface/spots.gd")
const Loc := preload("res://addons/anka_world/interface/loc.gd")

class TalkGate extends RefCounted:
	signal done

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good:
		return
	ok = false
	push_error("CAMPAIGN TEST FAIL: " + what)


func begins_once() -> void:
	var line := Line.new({"stops": [{"id": "lamp", "when": ["fact dusk"], "steps": [{"id": "light", "on": ["lit"], "done": ["fact burning"]}]}]})
	var lit := [0]
	line.perform = func(_words): lit[0] += 1
	line.tick(0.1)
	check(lit[0] == 0, "A step does not begin before its stop may")
	for dusk in [true, false, true]:
		line.set_fact("dusk", dusk)
		line.tick(0.1)
	check(lit[0] == 1, "A step begins once, also when its stop's condition comes and goes")


func test_queue_boundaries() -> void:
	var line := Line.new({"stops": [
		{"id": "first", "steps": [{"id": "leave", "done": ["ready"]}]},
		{"id": "next", "when": ["done first"], "steps": [{"id": "arrive", "done": ["ready"]}],
			"beats": [{"at": "start", "kind": "scene", "id": "welcome", "then": ["fact briefed"]}]},
	]})
	line.set_fact("ready")
	line.tick(0.1)
	check(line.blocked() and not line.is_stop_done("next"), "A newly current stop plays its opening before checking ready steps")
	check(line.finish("scene:welcome") and line.has_fact("briefed"), "Opening results survive immediate progression")
	line.tick(0.1)
	check(line.is_stop_done("next"), "The ready step completes after the opening")
	line.restore({"facts": {"earlier": true}})
	check(not line.is_stop_done("first") and line.current_step_key() == "first/leave",
		"An older slot without progress tables does not inherit completed stops or steps")
	line.restore({"pending": [{"token": ""}, {"token": "scene:welcome"}]})
	check(not line.has_fact("earlier"), "A partial save starts with clean facts")
	check(line.finish("scene:welcome") and not line.blocked(), "Skip an unfinishable empty token")
	line.restore({"later": [{"at": null, "then": ["fact lost"]}, {"at": 3, "then": ["fact due"]}],
		"queue_seq": [], "pending": [{"token": "scene:next"}]})
	check(line.pending_later().size() == 1 and line.finish("scene:next"),
		"Bad saved times and counters cannot discard later actions or the waiting scene")

	for token in ["", "wages"]:
		var opts := {"once": false, "then": ["pay"], "token": token}
		var pays := [0]
		var first := Line.new()
		first.perform = func(_words): pays[0] += 1
		var old := first.enqueue("reward", "shift", opts)
		check(first.finish(old) and pays[0] == 1, "First shift pays once")
		var loaded := Line.new()
		loaded.perform = first.perform
		loaded.restore(JSON.parse_string(JSON.stringify(first.snapshot())))
		var fresh := loaded.enqueue("reward", "shift", opts)
		check(not loaded.finish(old), "An old skip cannot dismiss a new shift after loading " + token)
		check(loaded.finish(fresh) and pays[0] == 2, "A repeatable reward pays once per shift after loading " + token)


func test_removed_targets() -> void:
	var host := StepHost.new()
	var target := Node3D.new()
	var result := []
	host.start("visit", func(run: int) -> void:
		result.append(await host.press(run, "bell", target, 1.0, "Ring")))
	target.free()
	host.tick(0.1)
	check(result == [false] and host.spots.rows.is_empty(), "Removed prompt target wakes the waiter and clears the offer")
	var moving := Node3D.new()
	root.add_child(moving)
	host.start("follow", func(run: int) -> void:
		result.append(await host.near(run, moving, 1.0)))
	moving.free()
	host.tick(0.1)
	check(result == [false, false], "Removed proximity target wakes the waiter")
	var owner := Node.new()
	host.spots.offer("other", Vector3.ZERO, 1.0, "Use", owner.queue_free)
	owner.free()
	check(host.spots.near(Vector3.ZERO).is_empty(), "A freed callback cannot take priority over live offers")
	host.dispose()


func test_kind_handlers() -> void:
	var line := Line.new({"stops": [{
		"id": "rounds",
		"steps": [
			{"id": "first", "kind": "use", "done": ["fact one"]},
			{"id": "second", "kind": "use", "when": ["step rounds/first"], "done": ["fact two"]},
		],
	}]})
	var seen := []
	var host := StepHost.new(line)
	host.register("kind:use", func(_run: int) -> void:
		seen.append("kind:" + str(host.current_step().id)))
	host.register("rounds/second", func(_run: int) -> void:
		seen.append("exact:second"))
	host.tick(0.1)
	check(seen == ["kind:first"], "StepHost falls back to kind:<kind> when no exact handler is registered")
	line.set_fact("one")
	line.tick(0.1)
	host.tick(0.1)
	check(seen == ["kind:first", "exact:second"], "Explicit stop/step handler overrides kind:<kind>")
	host.dispose()


func _initialize() -> void:
	await process_frame
	test_removed_targets()
	test_queue_boundaries()
	test_kind_handlers()
	test_night_watchman()
	test_baker_week()
	test_step_host_cancellation()
	begins_once()
	if ok and checks > 0:
		print("ANKA CAMPAIGN OK, %d checks" % checks)
	quit(0 if (ok and checks > 0) else 1)


func _watchman_data() -> Dictionary:
	return {
		"stops": [
			{
				"id": "night_watch",
				"name": "Harbour Yard Night Shift",
				"open": [22, 5],
				"beats": [
					{"at": "start", "kind": "scene", "id": "shift_brief"},
					{"after_lost": "catch_prowler", "kind": "scene", "id": "prowler_slipped"},
				],
				"steps": [
					{
						"id": "unlock_yard",
						"text": "Unlock the east yard gate",
						"open": [23, 3],
						"on": ["post watch_dog", "light yard_lamp"],
						"done": ["yard_unlocked"],
						"then": [
							"unpost watch_dog",
							"in 24 unless invoice_signed: fact inspector_fined",
							"in 24 fact shift_logged",
						],
					},
					{
						"id": "catch_prowler",
						"text": "Intercept the prowler by the crane",
						"when": ["step night_watch/unlock_yard"],
						"on": ["post prowler_spot"],
						"done": ["prowler_caught"],
						"lost": ["prowler_fled"],
						"else": ["fact track_mud", "unpost prowler_spot"],
						"then": ["fact prowler_in_custody", "unpost prowler_spot"],
					},
					{
						"id": "follow_tracks",
						"text": "Follow muddy boots to the boathouse",
						"requires": ["fact track_mud"],
						"on": ["post mud_trail"],
						"done": ["stash_found"],
						"then": ["unpost mud_trail"],
					},
					{
						"id": "lock_manifest",
						"text": "Lock the harbour manifest",
						"when": ["past night_watch/catch_prowler"],
						"done": ["manifest_locked"],
					},
				],
				"then": ["fact night_shift_complete"],
			},
		],
	}


func test_night_watchman() -> void:
	var data := _watchman_data()
	var clock_state := {"day": 1, "hour": 18.0}
	var now_fn := func() -> float:
		return float(clock_state.day - 1) * 24.0 + float(clock_state.hour)
	var world_props := {}
	var player_pos := [Vector3.ZERO]
	var lost_seen := []
	var spots := Spots.new()

	var line := Line.new(data)
	line.clock = now_fn
	line.perform = func(w: PackedStringArray) -> void:
		if w.size() < 2:
			return
		match w[0]:
			"post", "light":
				world_props[w[1]] = w[0]
			"unpost", "dim":
				world_props.erase(w[1])
	line.step_lost.connect(func(s: Dictionary, st: Dictionary) -> void:
		lost_seen.append(str(s.id) + "/" + str(st.id)))

	var host := StepHost.new(line, {
		"spots": spots,
		"spot_prefix": "w.",
		"position": func() -> Vector3: return player_pos[0],
		"resolve_point": func(place) -> Vector3:
			return Vector3(10, 0, 0) if str(place) == "east_gate" else Vector3(25, 0, 0),
		"standing_rules": {"set": ["post", "light"], "clear": ["unpost", "dim"]},
	})
	var step_runs := {"unlock": 0, "tracks": 0}
	host.register("night_watch/unlock_yard", func(run: int) -> void:
		step_runs.unlock += 1
		if not await host.near(run, "east_gate", 2.0):
			return
		if not await host.press(run, "gate", "east_gate", 2.0, "Unlock gate"):
			return
		line.set_fact("yard_unlocked"))
	host.register("night_watch/follow_tracks", func(run: int) -> void:
		step_runs.tracks += 1
		if not await host.press(run, "boathouse", Vector3(25, 0, 0), 2.5, "Inspect stash"):
			return
		line.set_fact("stash_found"))

	# 1. Start beat blocks until dismissed; step_host does not start unlock_yard yet.
	line.tick(0.1)
	host.tick(0.1)
	check(line.blocked() and line.presentation().get("token") == "scene:shift_brief", "Start beat blocks campaign")
	check(step_runs.unlock == 0 and world_props.is_empty(), "Coded step and step.on wait while start beat is active")
	check(line.finish("scene:shift_brief"), "Dismiss start scene")

	# 2. Opening hours over midnight: stop [22, 5], step [23, 3].
	line.tick(0.1)
	var w18 := line.open_window()
	check(w18.has_window and not w18.open and is_equal_approx(w18.from, 23.0) and is_equal_approx(w18.to, 3.0),
		"Combined over-midnight window reports 23:00..3:00")
	check(is_equal_approx(w18.opens_in, 5.0) and w18.shut, "At 18:00 step opens in 5 h and is shut")

	# At 22:00 stop is open, step still closed, within early_hours (1.0 <= 1.5 -> not shut).
	clock_state.hour = 22.0
	var w22 := line.open_window()
	check(not w22.open and is_equal_approx(w22.opens_in, 1.0) and not w22.shut, "At 22:00 opens in 1 h and is no longer shut")
	check(line.is_open("night_watch") and not line.is_open("night_watch", "unlock_yard"), "Stop is open at 22:00 while step waits for 23:00")

	# Trying to satisfy unlock_yard while closed at 22:00 must NOT complete it.
	line.set_fact("yard_unlocked", true)
	line.tick(0.1)
	check(not line.is_step_done("night_watch", "unlock_yard"), "Closed step cannot complete outside its opening hours")
	line.set_fact("yard_unlocked", false)

	# Past midnight at 01:00: open, closes in 2 h, `hour 23-3` holds.
	clock_state.day = 2
	clock_state.hour = 1.0
	var w01 := line.open_window()
	check(w01.open and is_equal_approx(w01.opens_in, 0.0) and is_equal_approx(w01.closes_in, 2.0) and not w01.shut,
		"At 01:00 after midnight step is open and closes in 2 h")
	check(line.holds(["hour 23-3", "!hour 6-18"]), "Built-in hour condition wraps over midnight")

	# At 03:00 boundary (half-open [23, 3)): closed again.
	clock_state.hour = 3.0
	check(not line.is_open() and is_equal_approx(line.opens_in(), 20.0), "Half-open end boundary 03:00 is closed (20 h until 23:00)")

	# Return to 01:00 and complete unlock_yard through StepHost near + press (interface/spots.gd).
	clock_state.hour = 1.0
	host.tick(0.1)
	check(step_runs.unlock == 1 and world_props.get("watch_dog") == "post" and world_props.get("yard_lamp") == "light",
		"unlock_yard handler started and step.on spawned props")
	player_pos[0] = Vector3(10, 0, 0)
	host.tick(0.1)
	check(spots.near(player_pos[0]).get("id") == "w.gate", "StepHost.press offered prompt through interface/spots.gd")
	check(spots.use(player_pos[0]), "Using spot triggers press")
	host.tick(0.1)
	line.tick(0.1)
	check(line.is_step_done("night_watch", "unlock_yard"), "unlock_yard completed after near + press")
	check(not world_props.has("watch_dog") and world_props.get("yard_lamp") == "light", "then unposted watch_dog while lamp stays lit")
	check(is_equal_approx(line.time_left("fact shift_logged"), 24.0) and is_equal_approx(line.time_left("fact inspector_fined"), 24.0),
		"Both 24-hour consequences scheduled")

	# 3. Lose catch_prowler -> else opens fallback step follow_tracks + queues after_lost scene.
	check(line.current_step().get("id") == "catch_prowler" and line.active_steps("night_watch").size() == 3,
		"Before loss, fallback follow_tracks is not active")
	line.set_fact("prowler_fled")
	line.tick(0.1)
	check(line.is_step_lost("night_watch", "catch_prowler") and not line.is_step_done("night_watch", "catch_prowler") and line.is_step_over("night_watch", "catch_prowler"),
		"Lost step records lost=true, done=false, over=true")
	check(lost_seen == ["night_watch/catch_prowler"], "step_lost signal fired")
	check(not line.has_fact("prowler_in_custody") and line.has_fact("track_mud"), "Lost step ran else and skipped then")
	check(line.holds(["lost night_watch/catch_prowler", "past night_watch/catch_prowler", "!step night_watch/catch_prowler"]),
		"lost/past/step conditions distinguish lost from done")
	check(line.blocked() and line.presentation().get("token") == "scene:prowler_slipped", "after_lost beat queued")
	check(line.finish("scene:prowler_slipped"), "Dismiss after_lost scene")
	line.tick(0.1)
	check(line.current_step().get("id") == "follow_tracks", "Fallback step follow_tracks became active current_step")

	# Drop conditional consequence by satisfying its `unless` condition, then flip condition back off.
	line.set_fact("invoice_signed")
	line.tick(0.1)
	check(line.time_left("fact inspector_fined") < 0.0, "unless condition dropped inspector_fined early")
	check(line.time_left("fact shift_logged") > 23.0, "Unconditional 24h consequence remains pending")
	line.set_fact("invoice_signed", false)

	# 4. Save mid-step (follow_tracks) through JSON round-trip and restore into a brand-new world!
	host.tick(0.1)
	check(step_runs.tracks == 1 and spots.rows.has("w.boathouse"), "follow_tracks handler active with prompt before save")
	var raw_json := JSON.stringify(line.snapshot())
	var saved_dict: Dictionary = JSON.parse_string(raw_json)

	var fresh_props := {}
	var fresh_spots := Spots.new()
	var fresh_pos := [Vector3(25, 0, 0)]
	var restored_line := Line.new(data)
	restored_line.clock = now_fn
	restored_line.perform = func(w: PackedStringArray) -> void:
		if w.size() >= 2 and w[0] in ["post", "light"]:
			fresh_props[w[1]] = w[0]
		elif w.size() >= 2 and w[0] in ["unpost", "dim"]:
			fresh_props.erase(w[1])
	restored_line.restore(saved_dict)

	var resumed_count := [0]
	var restored_host := StepHost.new(restored_line, {
		"spots": fresh_spots,
		"spot_prefix": "w.",
		"position": func() -> Vector3: return fresh_pos[0],
		"standing_rules": {"set": ["post", "light"], "clear": ["unpost", "dim"]},
		"on_resume": func(standing: Array, _stop: Dictionary, _step: Dictionary) -> void:
			resumed_count[0] += 1
			restored_line.apply(standing),
	})
	var restored_tracks_runs := [0]
	restored_host.register("night_watch/follow_tracks", func(run: int) -> void:
		restored_tracks_runs[0] += 1
		if not await restored_host.press(run, "boathouse", Vector3(25, 0, 0), 2.5, "Inspect stash"):
			return
		restored_line.set_fact("stash_found"))

	var standing := restored_host.resume()
	check(resumed_count[0] == 1 and standing == ["light yard_lamp", "post mud_trail"],
		"StepHost.resume() replayed only still-standing setup lines: " + str(standing))
	check(fresh_props == {"yard_lamp": "light", "mud_trail": "post"},
		"Restored world holds yard_lamp and mud_trail, not cleared watch_dog or prowler_spot")
	check(restored_line.is_step_lost("night_watch", "catch_prowler") and not restored_line.is_step_done("night_watch", "catch_prowler"),
		"Lost step state survived JSON save/restore")
	check(not restored_line.blocked(), "Start and after_lost scenes do not replay after load")

	# Continue playing after load: tick restarts follow_tracks handler cleanly and completes stop.
	restored_host.tick(0.1)
	check(restored_tracks_runs[0] == 1 and fresh_spots.use(fresh_pos[0]), "Reloaded step handler offers and accepts prompt")
	restored_host.tick(0.1)
	restored_line.tick(0.1)
	check(restored_line.is_step_done("night_watch", "follow_tracks") and restored_line.current_step().get("id") == "lock_manifest",
		"Completed fallback step and advanced to lock_manifest")

	# 5. Delayed consequence fires a day later (24 h after hour 1.0 of day 2 -> hour 1.0 of day 3).
	clock_state.day = 3
	clock_state.hour = 0.5
	restored_line.tick(0.1)
	check(not restored_line.has_fact("shift_logged"), "Delayed consequence does not fire early at 23.5 h")
	clock_state.hour = 1.0
	restored_line.tick(0.1)
	check(restored_line.has_fact("shift_logged"), "Delayed consequence survived save and fired at 24 h")
	check(not restored_line.has_fact("inspector_fined"), "Dropped conditional consequence never resurrects after save")

	# Finish stop: lost step stays marked lost even after stop finishes.
	restored_line.set_fact("manifest_locked")
	restored_line.tick(0.1)
	check(restored_line.is_stop_done("night_watch") and restored_line.has_fact("night_shift_complete"), "Stop finishes cleanly after fallback")
	check(restored_line.is_step_lost("night_watch", "catch_prowler") and not restored_line.is_step_done("night_watch", "catch_prowler"),
		"Lost step stays distinct from done even after stop completes")

	# 6. Verify alternate (won) branch does not activate fallback step.
	var won_line := Line.new(data)
	clock_state.day = 2
	clock_state.hour = 1.0
	won_line.clock = now_fn
	won_line.tick(0.1)
	won_line.finish("scene:shift_brief")
	won_line.set_fact("yard_unlocked")
	won_line.set_fact("prowler_caught")
	won_line.tick(0.1)
	check(won_line.is_step_done("night_watch", "catch_prowler") and won_line.has_fact("prowler_in_custody"),
		"Winning catch_prowler runs then")
	check(won_line.current_step().get("id") == "lock_manifest", "Winning skips fallback step straight to lock_manifest")

	# 7. Verify legacy save (missing all new keys) restores without errors or replaying start beat.
	var legacy := Line.new(data)
	legacy.clock = now_fn
	legacy.restore({
		"facts": {"yard_unlocked": true},
		"done_stops": {},
		"done_steps": {"night_watch/unlock_yard": true},
		"known_lessons": {},
		"lessons_enabled": true,
	})
	legacy.tick(0.1)
	check(not legacy.blocked() and legacy.current_step().get("id") == "catch_prowler",
		"Legacy save mid-stop resumes cleanly without replaying start beat")
	host.dispose()
	restored_host.dispose()


func _baker_data() -> Dictionary:
	return {
		"stops": [
			{
				"id": "monday_bake",
				"name": "Monday Loaves",
				"beats": [
					{
						"at": "start",
						"kind": "scene",
						"id": "dawn_ovens",
						"data": {"title": {"en": "Dawn at the Ovens", "fr": "L'aube aux fours"}},
					},
					{
						"after": "knead",
						"kind": "paper",
						"id": "rye_recipe",
						"then": ["fact recipe.read"],
					},
					{
						"at": "end",
						"kind": "scene",
						"id": "first_loaves",
					},
					{
						"at": "end",
						"kind": "card",
						"id": "monday_card",
						"data": {"title": {"en": "Monday Done", "fr": "Lundi terminé"}},
					},
					{
						"at": "end",
						"kind": "reward",
						"id": "monday_pay",
						"then": ["give cash 4500", "fact monday.paid"],
					},
				],
				"steps": [
					{"id": "knead", "text": "Knead the rye dough", "done": ["dough_ready"]},
					{"id": "bake", "text": "Pull loaves from the oven", "when": ["step monday_bake/knead"], "done": ["loaves_baked"]},
				],
			},
			{
				"id": "tuesday_market",
				"name": "Tuesday Stall",
				"beats": [
					{"at": "start", "kind": "scene", "id": "market_bell"},
				],
				"steps": [
					{"id": "sell", "text": "Open the market stall", "on": ["fact stall_open"], "done": ["sold_out"]},
				],
			},
		],
	}


func test_baker_week() -> void:
	var loc := Loc.new({
		"languages": ["en", "fr"],
		"tables": {
			"en": {"paid": "Earned {amount} €", "skip": "Press [Esc] to skip"},
			"fr": {"paid": "Reçu {amount} €", "skip": "Appuyez sur [Esc] pour passer"},
		},
		"variables": ["amount"],
		"money": ["amount"],
		"grouping": {"en": ",", "fr": " "},
		"caps": {"[Esc]": "skip"},
	})
	var trip_rules := {
		"currency": {"symbol": "€", "minor_unit": 1, "decimals": 0, "suffix": true, "group": " "},
		"wallet": {"start": 0, "road_pay_every_m": 0},
		"clock": {"start_hour": 5.0, "use_12h": false},
		"needs": [],
	}
	var trip := Trip.new(trip_rules)
	var data := _baker_data()
	var payouts := [0]
	var make_line := func(t: Trip) -> Line:
		var l := Line.new(data)
		l.bind_trip(t)
		l.perform = func(w: PackedStringArray) -> void:
			if w.size() >= 3 and w[0] == "give" and w[1] == "cash":
				t.cash += int(w[2])
				payouts[0] += 1
		return l

	var line: Line = make_line.call(trip)

	# 1. Start scene in two languages + token gating.
	line.tick(0.1)
	check(line.blocked() and line.presentation().get("kind") == "scene", "Start scene queued on first tick")
	var start_ev := line.presentation()
	check(loc.pick(start_ev.data.title) == "Dawn at the Ovens", "Start scene title in English")
	loc.language = "fr"
	check(loc.pick(start_ev.data.title) == "L'aube aux fours", "Start scene title switches live to French")
	check(not line.finish("") and not line.finish("scene:wrong"), "Empty or wrong token cannot dismiss presentation")
	check(line.blocked(), "Still blocked after wrong token")
	check(line.finish(start_ev.token) and not line.finish(start_ev.token), "Captured token finishes once and rejects repeat")
	check(not line.blocked(), "Queue empty after start scene")

	# 2. Step 1 (knead) triggers `after: knead` paper beat and applies its `then` on finish.
	line.tick(0.1)
	line.set_fact("dough_ready")
	line.tick(0.1)
	check(line.blocked() and line.presentation().get("kind") == "paper" and line.presentation().get("id") == "rye_recipe",
		"after-step paper beat queued immediately after knead")
	check(not line.has_fact("recipe.read"), "Paper then-results wait for finish(token)")
	var paper_tok: String = line.presentation().token
	check(line.finish(paper_tok) and line.has_fact("recipe.read"), "Finishing paper applies its then once")

	# 3. Step 2 (bake) finishes monday_bake -> queues [scene, card, reward] in exact order.
	line.tick(0.1)
	line.set_fact("loaves_baked")
	line.tick(0.1)
	check(line.is_stop_done("monday_bake") and line.pending.size() == 3, "End beats queued scene, card, reward in order")
	check(line.pending[0].kind == "scene" and line.pending[1].kind == "card" and line.pending[2].kind == "reward",
		"Queue order is scene -> card -> reward")
	check(not line.has_fact("stall_open") and not line.has_queued("scene:market_bell"),
		"Next stop does not start while end queue is still draining")
	check(trip.cash == 0 and payouts[0] == 0, "Reward has not been paid before its queue turn")

	# 4. Skip scene in the middle (normal finish and skip both pass the same captured token).
	var scene_tok: String = line.presentation().token
	check(line.finish(scene_tok) and not line.finish(scene_tok), "Skipping end scene pops it once via its token")
	check(line.presentation().get("kind") == "card" and trip.cash == 0, "After skipping scene, card is next and reward awaits")
	check(loc.pick(line.presentation().data.title) == "Lundi terminé", "Card title renders in French")

	# 5. Save and load in the middle of the queue (card + reward still pending).
	var saved_line: Dictionary = JSON.parse_string(JSON.stringify(line.snapshot()))
	var saved_trip: Dictionary = JSON.parse_string(JSON.stringify(trip.snapshot()))
	var trip2 := Trip.new(trip_rules)
	trip2.restore(saved_trip)
	var line2: Line = make_line.call(trip2)
	line2.restore(saved_line)
	check(line2.blocked() and line2.pending.size() == 2 and line2.presentation().get("kind") == "card",
		"Mid-queue save/restore kept remaining [card, reward]")
	check(not line2.finish(scene_tok), "Already-skipped scene token cannot fire after reload")

	# Finish card, then finish reward -> pays ONCE.
	var card_tok: String = line2.presentation().token
	check(line2.finish(card_tok) and line2.presentation().get("kind") == "reward", "Card dismissed, reward now front")
	var pay_tok: String = line2.presentation().token
	check(line2.finish(pay_tok) and not line2.finish(pay_tok), "Reward finishes once")
	check(trip2.cash == 4500 and payouts[0] == 1 and line2.has_fact("monday.paid"),
		"Reward paid exactly once across scene skip and mid-queue save/load")
	check(loc.t("paid", {"amount": trip2.cash}) == "Reçu 4 500 €", "Localized French payout text formats grouped amount")
	loc.language = "en"
	check(loc.t("paid", {"amount": trip2.cash}) == "Earned 4,500 €", "Localized English payout text formats grouped amount")
	check(line2.enqueue("reward", "monday_pay", {"then": ["give cash 4500"]}) == "", "Once-reward cannot be re-enqueued")

	# Save AFTER payment, reload, and advance -> pays zero extra times and cleanly starts tuesday_market!
	var after_pay: Dictionary = JSON.parse_string(JSON.stringify(line2.snapshot()))
	var trip3 := Trip.new(trip_rules)
	trip3.restore(trip2.snapshot())
	var line3: Line = make_line.call(trip3)
	line3.restore(after_pay)
	trip3.advance_hours(19.0)
	check(trip3.day == 2 and is_equal_approx(trip3.hour, 0.0) and is_equal_approx(line3.now_hours(), 24.0),
		"Trip.advance_hours + bind_trip share one clock cleanly")
	line3.tick(0.1)
	check(trip3.cash == 4500 and payouts[0] == 1, "Reloading after payment never double-pays")
	check(line3.blocked() and line3.presentation().get("token") == "scene:market_bell",
		"Next stop's start scene plays once previous end queue finished")
	check(not line3.has_fact("stall_open"), "Tuesday step.on still waits for market_bell to finish")
	check(line3.finish("scene:market_bell"), "Finish Tuesday start scene")
	line3.tick(0.1)
	check(line3.has_fact("stall_open") and line3.current_step_key() == "tuesday_market/sell",
		"Tuesday step entered cleanly after mid-queue save/load (entered_key preserved)")


func test_step_host_cancellation() -> void:
	# Exercises all waiting words (near, press, talk, barks, rest, later) both succeeding
	# and returning false immediately when clear() or a new run interrupts them.
	var spots := Spots.new()
	var pos := [Vector3.ZERO]
	var busy := [true]
	var shown_barks := []
	var talk_gate := TalkGate.new()
	var cleared := [0]

	var host := StepHost.new(null, {
		"spots": spots,
		"spot_prefix": "b.",
		"position": func() -> Vector3: return pos[0],
		"converse": func(_rows: Array, _where, _stands: Dictionary) -> void:
			await talk_gate.done,
		"show_bark": func(row) -> void: shown_barks.append(row),
		"bark_busy": func() -> bool: return busy[0],
		"reading_time": func(_row) -> float: return 0.2,
		"on_clear": func() -> void: cleared[0] += 1,
	})

	# 1. Happy path for barks (respects bark_busy), rest, later, talk.
	var happy_done := [false]
	var happy_talk := [false]
	host.start("bake_flow", func(run: int) -> void:
		if not await host.barks(run, ["line1", "line2"], 0.1):
			return
		if not await host.rest(run, 0.2):
			return
		if not await host.later(run):
			return
		happy_done[0] = true
		if await host.talk(run, ["hi"]):
			happy_talk[0] = true)

	# While bark_busy is true, line1 waits.
	host.tick(0.1)
	check(shown_barks.is_empty(), "barks waits while bark_busy is true")
	busy[0] = false
	host.tick(0.1) # emits line1, begins rest(0.3)
	check(shown_barks == ["line1"], "barks emits first line once HUD is free")
	host.tick(0.15)
	host.tick(0.15) # finishes line1 rest -> emits line2, begins rest(0.3)
	check(shown_barks == ["line1", "line2"], "barks advances to second line after reading + pause")
	host.tick(0.15)
	host.tick(0.15) # finishes line2 rest -> enters rest(0.2)
	host.tick(0.1)
	host.tick(0.1)  # finishes rest(0.2) -> enters later()
	check(not happy_done[0], "later() waits one tick")
	host.tick(0.1)  # finishes later() -> enters talk()
	check(happy_done[0] and not happy_talk[0], "barks + rest + later completed; talk waits for converse")
	talk_gate.done.emit()
	host.tick(0.1)
	check(happy_talk[0], "talk completes one tick after converse finishes")

	# 2. Cancellation path: every waiting word returns false when clear() interrupts it.
	var results := {}
	var r := host.start("cancel_test")
	var watch_near := func() -> void: results["near"] = await host.near(r, Vector3(50, 0, 0), 1.0)
	var watch_press := func() -> void: results["press"] = await host.press(r, "oven", Vector3(50, 0, 0), 2.0, "Open")
	var watch_rest := func() -> void: results["rest"] = await host.rest(r, 10.0)
	var watch_later := func() -> void: results["later"] = await host.later(r)
	var watch_barks := func() -> void:
		busy[0] = true
		results["barks"] = await host.barks(r, ["never_shown"], 1.0)
	var watch_talk := func() -> void: results["talk"] = await host.talk(r, ["interrupted"])
	watch_near.call()
	watch_press.call()
	watch_rest.call()
	watch_later.call()
	watch_barks.call()
	watch_talk.call()
	check(spots.rows.has("b.oven"), "press registered spot before clear()")
	var clears_before: int = cleared[0]
	host.clear()
	talk_gate.done.emit()
	check(cleared[0] == clears_before + 1 and not spots.rows.has("b.oven"), "clear() invokes on_clear and drops step spots")
	for word in ["near", "press", "rest", "later", "barks", "talk"]:
		check(results.has(word) and results[word] == false, "Waiting word '%s' returned false on clear()" % word)
	host.dispose()
