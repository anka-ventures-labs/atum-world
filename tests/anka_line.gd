extends SceneTree
## Headless tests for addons/anka_world/journey/line.gd on two invented, unlike uses:
## 1. A harbour ferry run (stops in order, out of order, unplayable cut skipped, capability-gated step,
##    contextual lessons with priority/while/secs/disable, action-to-key formatting, save & restore).
## 2. A pottery kiln workshop (not a road trip: clay wedging, throwing, trimming, glazing, firing;
##    out-of-order craft stages, `once`/`if`/`note` results, and save continuity).

const Line := preload("res://addons/anka_world/journey/line.gd")

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good:
		return
	ok = false
	push_error("LINE TEST FAIL: " + what)


func _initialize() -> void:
	test_harbour_ferry()
	test_pottery_workshop()
	if ok and checks > 0:
		print("ANKA LINE OK, %d checks" % checks)
	quit(0 if (ok and checks > 0) else 1)


func test_harbour_ferry() -> void:
	var data := {
		"stops": [
			{
				"id": "pier_a",
				"name": "North Pier",
				"playable": true,
				"steps": [
					{"id": "cast_off", "text": "Cast off the mooring line", "action": "line", "done": ["cast_off"]},
					{"id": "throttle", "text": "Leave the harbour basin", "action": "sail", "done": ["clear_basin"]},
					{"id": "horn", "text": "Sound the fog horn", "action": "horn", "requires": ["can horn"], "done": ["horned"]},
				],
				"then": ["fact left_pier_a", "note Clear of North Pier"],
			},
			{
				"id": "fog_buoy",
				"name": "Outer Fog Buoy",
				"playable": false,
				"steps": [
					{"id": "pass", "text": "Pass the outer buoy", "done": ["near buoy 20"]},
				],
			},
			{
				"id": "island_quay",
				"name": "Lantern Island Quay",
				"playable": true,
				"steps": [
					{"id": "approach", "text": "Bring the ferry alongside the quay", "done": ["near quay 15"]},
					{"id": "tie_up", "text": "Tie up at the bollard", "action": "line", "done": ["tied_up"]},
				],
				"then": ["fact docked_island"],
			},
		],
		"lessons": [
			{"id": "cast", "at": ["pier_a/cast_off"], "text": "Press {line} to cast off.", "action": "line", "done": ["cast_off"]},
			{"id": "steer", "after": "cast", "at": ["pier_a/throttle"], "text": "Use {sail} to steer out.", "action": "sail", "done": ["clear_basin"]},
			{"id": "alert", "now": ["near_dock"], "while": true, "priority": 5, "text": "Press {line} beside a bollard.", "action": "line", "done": ["tied_up"]},
			{"id": "timed", "at": ["island_quay/approach"], "text": "Watch the tide markers.", "secs": 2.0, "done": ["near quay 15"]},
		],
	}

	var world := {
		"cast_off": false,
		"clear_basin": false,
		"can_horn": false,
		"horned": false,
		"near_dock": false,
		"near_quay": false,
		"tied_up": false,
	}
	var notes := []
	var entered := []
	var done_stops_seen := []
	var custom_results := []

	var line := Line.new(data)
	line.over_secs = 0.2
	line.rest_secs = 0.1
	line.ask = func(w: PackedStringArray) -> bool:
		if w.size() == 2 and w[0] == "can" and w[1] == "horn":
			return world.can_horn
		if w.size() == 3 and w[0] == "near" and w[1] == "quay":
			return world.near_quay
		return bool(world.get(w[0], false))
	line.perform = func(w: PackedStringArray) -> void:
		custom_results.append(" ".join(w))
	line.noted.connect(func(t: String) -> void: notes.append(t))
	line.step_entered.connect(func(s: Dictionary, st: Dictionary) -> void: entered.append(s.id + "/" + st.id))
	line.stop_done.connect(func(s: Dictionary) -> void: done_stops_seen.append(s.id))

	# 1. Start: first stop is pier_a, first step is cast_off, first lesson shows with {line}.
	line.tick(0.016)
	check(line.current_stop().id == "pier_a" and line.current_step().id == "cast_off", "Starts at pier_a/cast_off")
	check(line.active_steps("pier_a").size() == 2, "Capability-gated step (horn) stays inactive while can horn is false")
	check(line.current_lesson().get("id", "") == "cast", "First lesson appears when first of use")
	var caps := {"line": "E", "sail": "WASD", "horn": "H"}
	var shown := Line.format_actions(line.current_lesson().text, func(a: String) -> String: return caps.get(a, a))
	check(shown == "Press E to cast off.", "Action placeholder formats to game key without engine knowing key names: " + shown)

	# 2. High-priority `while` lesson interrupts and disappears when `now` stops holding without marking known.
	world.near_dock = true
	line.tick(0.016)
	check(line.current_lesson().get("id", "") == "alert", "Higher priority lesson interrupts")
	world.near_dock = false
	line.tick(0.016)
	check(not line.knows_lesson("alert") and line.current_lesson().get("id", "") == "cast", "While-lesson clears when context ends without marking known")

	# 3. Out-of-order within a stop: player leaves basin BEFORE casting off!
	world.clear_basin = true
	line.tick(0.016)
	check(line.is_step_done("pier_a", "throttle") and not line.is_stop_done("pier_a"), "Out-of-order step throttle recorded immediately")
	check(line.current_step().id == "cast_off", "Still asks for remaining open step cast_off")

	# Complete cast_off -> pier_a finishes without asking for throttle again!
	world.cast_off = true
	line.tick(0.016)
	check(line.is_stop_done("pier_a") and line.has_fact("left_pier_a"), "Completing remaining step finishes pier_a without repeating throttle")
	check(notes.has("Clear of North Pier"), "Stop then-result emitted note")
	check(line.knows_lesson("cast"), "Completing cast_off marks lesson cast known")

	# 4. Next stop is unplayable fog_buoy: no active step, skipped cleanly via complete_stop().
	check(line.current_stop().id == "fog_buoy" and line.current_step().is_empty(), "Unplayable stop is current stop with no active step")
	line.tick(0.5)
	check(not line.is_stop_done("fog_buoy"), "Unplayable stop never auto-completes on tick")
	check(line.complete_stop("fog_buoy"), "Skipping unplayable stop succeeds")
	line.tick(0.016)
	check(line.current_stop().id == "island_quay" and line.current_step().id == "approach", "Advances cleanly to island_quay/approach")

	# 5. Timed lesson shows and retires after `secs`.
	line.tick(0.5)
	check(line.current_lesson().get("id", "") == "timed", "Timed lesson appears at island_quay/approach")
	line.tick(2.1)
	check(line.knows_lesson("timed") and line.current_lesson().is_empty(), "Timed lesson expires by itself and is remembered")

	# 6. Save & restore halfway through island_quay, plus turning lessons off.
	world.near_quay = true
	line.tick(0.016)
	check(line.is_step_done("island_quay", "approach") and line.current_step().id == "tie_up", "Mid-stop progress at island_quay/tie_up")
	line.set_lessons_enabled(false)
	var snap := line.snapshot()

	var restored := Line.new(data)
	restored.ask = line.ask
	restored.restore(snap)
	check(restored.is_stop_done("pier_a") and restored.is_stop_done("fog_buoy"), "Restore preserved completed stops")
	check(restored.is_step_done("island_quay", "approach") and restored.current_step().id == "tie_up", "Restore asks only for remaining open step")
	check(not restored.lessons_enabled and restored.knows_lesson("timed"), "Restore preserved lessons_enabled=false and known lessons")
	world.near_dock = true
	restored.tick(0.016)
	check(restored.current_lesson().is_empty(), "Disabled lessons never show even when context holds")

	# Finish island_quay -> all stops complete!
	world.tied_up = true
	restored.tick(0.016)
	check(restored.is_stop_done("island_quay") and restored.current_stop().is_empty(), "All ferry stops finished cleanly")

	# 7. Capability-gated step activates when `can horn` is true.
	var with_horn := Line.new(data)
	world.cast_off = true
	world.clear_basin = true
	world.can_horn = true
	world.horned = false
	world.near_dock = false
	world.near_quay = false
	world.tied_up = false
	with_horn.ask = line.ask
	with_horn.tick(0.016)
	check(not with_horn.is_stop_done("pier_a") and with_horn.current_step().id == "horn", "Enabled capability step activates and waits for horned")
	with_horn.did("horned")
	with_horn.tick(0.016)
	check(with_horn.is_stop_done("pier_a"), "Transient did('horned') satisfies waiting step and finishes stop")

	# A diversion changes only the directions. No credits or lessons are earned.
	var ferry := Line.new(data)
	var awards := []
	ferry.step_done.connect(func(s, st): awards.append(s.id + "/" + st.id))
	ferry.stop_done.connect(func(s): awards.append(s.id))
	ferry.noted.connect(func(t): awards.append(t))
	ferry.complete_stop("fog_buoy", false)
	ferry.complete_step("pier_a", "throttle")
	ferry.tick(0.01)
	awards.clear()
	var before := ferry.snapshot()
	check(not ferry.leave_open("missing") and not ferry.leave_open("fog_buoy"), "Reject unknown and completed stops")
	check(ferry.leave_open("pier_a") and not ferry.leave_open("pier_a"), "A stop is left open once")
	check(ferry.current_lesson().is_empty(), "Cast-off prompt retires on departure")
	ferry.tick(0.01)
	check(ferry.current_step_key() == "island_quay/approach" and ferry.holds(["doing island_quay"]), "Directions move ahead")
	check(ferry.current_lesson().get("id") == "timed" and not ferry.knows_lesson("cast"), "New lesson replaces the unfinished one")
	check(ferry.current_step("pier_a").get("id") == "cast_off", "Explicit lookup still finds the remaining task")
	check(awards.is_empty() and ferry.done_steps == before.done_steps and ferry.done_stops == before.done_stops and ferry.facts == before.facts,
		"Leaving a stop grants no work, results or signals")
	check(ferry.leave_open("island_quay"), "Can leave the last stop open")
	ferry.tick(0.01)
	check(ferry.current_stop().is_empty() and ferry.current_step().is_empty() and ferry.current_lesson().is_empty() and ferry.done_stop_count() == 1,
		"No default directions with every unfinished stop open")
	var saved := ferry.snapshot()
	check(ferry.revisit("pier_a") and not ferry.revisit("pier_a") and not ferry.revisit("missing"), "Only open stops can rejoin the line")
	ferry.tick(0.01)
	check(ferry.current_step_key() == "pier_a/cast_off" and ferry.current_lesson().get("id") == "cast", "Revisit resumes the unfinished lesson")
	saved.left_open.merge({"missing":true, "fog_buoy":true, "":true})
	ferry.restore(saved)
	check(ferry.snapshot().left_open == {"pier_a":true, "island_quay":true} and ferry.current_stop().is_empty(), "Only known unfinished stops round trip")
	before.erase("left_open")
	before.erase("revisit")
	ferry.restore(before)
	check(not ferry.left_open("pier_a") and ferry.current_step_key() == "pier_a/cast_off", "An older save clears open flags")
	ferry.leave_open("pier_a")
	check(ferry.complete_stop("pier_a", false) and not ferry.left_open("pier_a"), "Explicit completion clears the flag")
	ferry.leave_open("island_quay")
	ferry.reset()
	check(not ferry.left_open("island_quay"), "Reset clears the open list")

	# Choose a later stop while an earlier one is unfinished.
	ferry.tick(0.01)
	ferry.leave_open("island_quay")
	check(ferry.revisit("island_quay") and ferry.current_lesson().is_empty(), "Choosing a later stop retires the earlier lesson")
	ferry.tick(0.01)
	check(ferry.current_step_key() == "island_quay/approach" and ferry.current_lesson().get("id") == "timed",
		"A return journey takes priority over earlier directions")
	var chosen := ferry.snapshot()
	ferry.reset()
	check(ferry.current_step_key() == "pier_a/cast_off", "Reset releases the chosen stop")
	ferry.restore(chosen)
	check(ferry.holds(["doing island_quay"]) and not ferry.left_open("pier_a"), "The return journey survives a save with the earlier stop intact")
	ferry.leave_open("island_quay")
	check(ferry.current_step_key() == "pier_a/cast_off", "Leaving the chosen stop again restores normal order")
	ferry.restore(chosen)
	ferry.complete_stop("island_quay", false)
	check(ferry.holds(["doing pier_a"]) and ferry.snapshot().get("revisit", "") == "", "Explicit completion releases priority")
	chosen.revisit = "missing"
	ferry.restore(chosen)
	check(ferry.holds(["doing pier_a"]) and ferry.snapshot().get("revisit", "") == "", "Reject unknown return stops")
	chosen.revisit = "island_quay"
	chosen.left_open["island_quay"] = true
	ferry.restore(chosen)
	check(ferry.holds(["doing pier_a"]) and ferry.snapshot().get("revisit", "") == "", "Open status wins over a stale return choice")
	chosen.done_stops["island_quay"] = true
	ferry.restore(chosen)
	check(ferry.holds(["doing pier_a"]) and ferry.snapshot().get("revisit", "") == "", "A finished stop cannot take priority")


func test_pottery_workshop() -> void:
	# Second, unlike use: not a road trip or vehicle at all — a ceramic studio firing cycle.
	var studio := {
		"stops": [
			{
				"id": "prep",
				"name": "Clay Table",
				"steps": [
					{"id": "wedge", "text": "Wedge the clay on the plaster bat", "action": "wedge", "done": ["wedged"]},
					{"id": "centre", "text": "Centre the lump on the wheel", "action": "spin", "done": ["centred"], "then": ["once centred_note: note Ready to pull walls"]},
				],
			},
			{
				"id": "finish",
				"name": "Glaze Bench",
				"steps": [
					{"id": "trim", "text": "Trim the foot ring", "action": "trim", "done": ["trimmed"]},
					{"id": "glaze", "text": "Dip the vessel in ash glaze", "action": "glaze", "done": ["glazed"], "then": ["if wet_glaze: fact needs_dry"]},
				],
			},
			{
				"id": "kiln",
				"name": "Wood Kiln",
				"steps": [
					{"id": "stack", "text": "Stack the kiln shelves", "action": "stack", "done": ["stacked"]},
					{"id": "fire", "text": "Light the firebox to cone 10", "action": "fire", "done": ["fired"], "then": ["ring_bell"]},
				],
			},
		],
		"lessons": [
			{"id": "l_wedge", "at": ["prep/wedge"], "text": "Hold {wedge} to press air bubbles out.", "done": ["wedged"]},
			{"id": "l_glaze", "at": ["finish/glaze"], "text": "Tap {glaze} to dip smoothly.", "done": ["glazed"]},
		],
	}

	var kiln_bells := [0]
	var notes := []
	var line := Line.new(studio)
	line.set_fact("wet_glaze", true)
	line.noted.connect(func(t: String) -> void: notes.append(t))
	line.perform = func(w: PackedStringArray) -> void:
		if w.size() == 1 and w[0] == "ring_bell":
			kiln_bells[0] += 1

	# Out-of-order across stops: potter trims and glazes an already-thrown vessel BEFORE finishing prep!
	line.set_fact("trimmed", true)
	line.set_fact("glazed", true)
	line.tick(0.016)
	check(line.is_stop_done("finish"), "Out-of-order stop (Glaze Bench) completes before Clay Table")
	check(line.has_fact("needs_dry"), "Conditional `if wet_glaze: fact needs_dry` ran")
	check(line.current_stop().id == "prep", "Current stop remains Clay Table until its own steps finish")

	# Finish prep -> skips already-done finish and goes straight to kiln!
	line.set_fact("wedged", true)
	line.set_fact("centred", true)
	line.tick(0.016)
	check(line.is_stop_done("prep") and line.current_stop().id == "kiln", "Skips already-finished Glaze Bench straight to Wood Kiln")
	check(notes.size() == 1 and notes[0] == "Ready to pull walls", "`once` result emitted note once")
	# Re-applying the same `once` result does not emit again.
	line.apply(["once centred_note: note Ready to pull walls"])
	check(notes.size() == 1, "`once` result is idempotent")

	# Already-done lesson `l_glaze` is not shown even if revisited; `l_wedge` marked known silently because wedged held.
	check(line.knows_lesson("l_wedge") or line.current_lesson().is_empty(), "No stale lesson after prep completed")

	# Complete kiln -> custom result `ring_bell` fires through `perform`.
	line.did("stacked")
	line.did("fired")
	line.tick(0.016)
	check(line.is_stop_done("kiln") and kiln_bells[0] == 1 and line.done_stop_count() == 3, "Kiln finished and custom perform fired once")

	var next := Line.new(studio)
	next.perform = line.perform
	check(next.leave_open("kiln") and kiln_bells[0] == 1, "Deferring the kiln does not ring the bell")
	next.did("stacked")
	next.tick(0.01)
	check(next.left_open("kiln") and next.is_step_done("kiln", "stack"), "A partial visit still counts")
	next.did("fired")
	next.tick(0.01)
	next.tick(0.01)
	check(next.is_stop_done("kiln") and not next.left_open("kiln") and kiln_bells[0] == 2,
		"Out-of-order firing clears the open stop and rings the bell once")
	next.leave_open("finish")
	next.revisit("finish")
	next.did("trimmed")
	next.tick(0.01)
	check(next.current_step_key() == "finish/glaze" and next.current_lesson().get("id") == "l_glaze", "Keep the chosen bench through a partial visit")
	next.did("glazed")
	next.tick(0.01)
	check(next.is_stop_done("finish") and next.current_step_key() == "prep/wedge" and next.snapshot().get("revisit", "") == "",
		"Automatic completion hands guidance back to the first unfinished task")
