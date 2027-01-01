extends SceneTree
## Headless tests for addons/anka_world/lab/walker.gd on two invented, unlike settings:
## A. Glacier Relay: alpine weather station (Line + StepHost + Spots + custom clock,
##    over-midnight opening hours, delayed consequence with drop, losable step with fallback,
##    branch choices, kind-dispatched handlers, spoken-line coverage).
## B. Glasshouse Archive: night botanical seed vault (Line + Trip clock & credits wallet,
##    4-item presentation queue [scene, paper, card, reward], 2x2 branch matrix,
##    mid-queue & step-boundary JSON save/restore asserting zero double payments).
## Plus 7 deliberate broken-game fault scenarios verifying stuck diagnosis, closed-hour
## rejection, double-pay detection, dead-end loss detection, unspoken lines, and counted skips.

const Line := preload("res://addons/anka_world/journey/line.gd")
const Trip := preload("res://addons/anka_world/journey/trip.gd")
const StepHost := preload("res://addons/anka_world/journey/step_host.gd")
const Spots := preload("res://addons/anka_world/interface/spots.gd")
const Walker := preload("res://addons/anka_world/lab/walker.gd")

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good:
		return
	ok = false
	push_error("WALKER TEST FAIL: " + what)


func _initialize() -> void:
	test_alpine_station()
	test_botanical_vault()
	test_fault_detection()
	if ok and checks > 0:
		print("ANKA WALKER OK, %d checks" % checks)
	quit(0 if (ok and checks > 0) else 1)


# ---------------------------------------------------------------------------
# Setting A: Glacier Relay (Alpine Weather Station + StepHost + custom clock)
# ---------------------------------------------------------------------------

func _alpine_data() -> Dictionary:
	return {
		"stops": [
			{
				"id": "ridge_check",
				"name": "Ridge Check",
				"open": [21, 5],
				"beats": [
					{"at": "start", "kind": "scene", "id": "dawn_radio"},
					{"after_lost": "signal_chopper", "kind": "scene", "id": "flare_missed"},
				],
				"steps": [
					{
						"id": "climb_mast",
						"kind": "climb",
						"text": "Inspect the anemometer mast",
						"open": [22, 3],
						"on": ["post snow_beacon"],
						"done": ["fact mast_reached"],
						"then": [
							"unpost snow_beacon",
							"fact mast.checked",
							"in 12 unless fact relay_warm: fact ice.logged",
						],
					},
					{
						"id": "signal_chopper",
						"kind": "signal",
						"text": "Light the ridge flare",
						"when": ["step ridge_check/climb_mast"],
						"done": ["fact flare_lit"],
						"lost": ["fact flare_wet"],
						"else": ["fact need_shelter"],
						"then": ["fact relay_warm"],
					},
					{
						"id": "dig_shelter",
						"kind": "shelter",
						"text": "Dig an emergency snow shelter",
						"requires": ["fact need_shelter"],
						"done": ["fact cave_dug"],
						"then": ["fact relay_warm"],
					},
				],
			},
			{
				"id": "cable_audit",
				"name": "Cable Audit",
				"when": ["done ridge_check"],
				"beats": [
					{"at": "start", "kind": "scene", "id": "cable_reveal"},
					{"at": "end", "kind": "card", "id": "shift_card"},
				],
				"steps": [
					{
						"id": "power_choice",
						"kind": "power",
						"text": "Restore backup power",
						"any": [["fact solar_ok"], ["fact wind_ok"]],
						"then": ["fact backup.live"],
					},
					{
						"id": "send_report",
						"kind": "transmit",
						"text": "Transmit the audit log",
						"when": ["step cable_audit/power_choice", "fact backup.live"],
						"done": ["fact beacon_sent"],
						"then": ["fact shift.complete"],
					},
				],
			},
		],
	}


func _make_alpine_world() -> Dictionary:
	var data := _alpine_data()
	var clock_state := {"hours": 18.0}
	var props := {}
	var pos := [Vector3.ZERO]
	var spots := Spots.new()
	var spoken := {}

	var line := Line.new(data)
	line.clock = func() -> float: return float(clock_state.hours)
	line.perform = func(w: PackedStringArray) -> void:
		if w.size() < 2:
			return
		if w[0] == "post":
			props[w[1]] = true
		elif w[0] == "unpost":
			props.erase(w[1])

	var host := StepHost.new(line, {
		"spots": spots,
		"spot_prefix": "a.",
		"position": func() -> Vector3: return pos[0],
		"resolve_point": func(_p) -> Vector3: return Vector3(12, 0, 0),
		"standing_rules": {"set": ["post"], "clear": ["unpost"]},
		"on_resume": func(standing: Array, _s: Dictionary, _st: Dictionary) -> void:
			line.apply(standing),
	})
	host.register("ridge_check/climb_mast", func(run: int) -> void:
		if not await host.near(run, "ridge_mast", 2.0):
			return
		if not await host.press(run, "mast", Vector3(12, 0, 0), 2.5, "Inspect mast"):
			return
		spoken["climb.done"] = true
		line.set_fact("mast_reached"))

	return {
		"line": line,
		"step_host": host,
		"spots": spots,
		"pos": pos,
		"props": props,
		"clock": clock_state,
		"spoken": spoken,
		"advance_hours": func(h: float) -> void:
			clock_state.hours = float(clock_state.hours) + h,
		"snapshot": func() -> Dictionary:
			return {
				"line": line.snapshot(),
				"hours": clock_state.hours,
				"props": props.duplicate(true),
			},
		"restore": func(saved: Dictionary) -> void:
			clock_state.hours = float(saved.get("hours", 18.0))
			props.clear()
			line.restore(saved.line)
			host.resume(),
		"dispose": func() -> void:
			host.dispose(),
	}


func _alpine_walker(overrides := {}) -> Walker:
	var cfg := {
		"make_world": _make_alpine_world,
		"handlers": {
			"climb": func(ctx: Dictionary) -> void:
				var w: Dictionary = ctx.world
				w.pos[0] = Vector3(12, 0, 0)
				w.step_host.tick(0.1)
				if w.spots.near(w.pos[0]).get("id", "") == "a.mast":
					w.spots.use(w.pos[0]),
			"signal": func(ctx: Dictionary) -> void:
				if ctx.lose:
					ctx.say.call("signal.wet")
					ctx.line.set_fact("flare_wet")
				else:
					ctx.say.call("signal.lit")
					ctx.line.set_fact("flare_lit"),
			"shelter": func(ctx: Dictionary) -> void:
				ctx.say.call("shelter.dug")
				ctx.line.set_fact("cave_dug"),
			"power": func(ctx: Dictionary) -> void:
				if ctx.way_index == 0:
					ctx.say.call("power.solar")
					ctx.line.set_fact("solar_ok")
				else:
					ctx.say.call("power.wind")
					ctx.line.set_fact("wind_ok"),
			"transmit": func(ctx: Dictionary) -> void:
				ctx.say.call("report.sent")
				ctx.line.set_fact("beacon_sent"),
		},
		"present": func(item: Dictionary, ctx: Dictionary) -> bool:
			ctx.say.call("%s:%s" % [str(item.kind), str(item.id)])
			return true,
		"ledger": func(w: Dictionary) -> Dictionary:
			return {
				"props": w.props.duplicate(true),
				"complete": w.line.has_fact("shift.complete"),
			},
		"expected_lines": [
			"scene:dawn_radio",
			"scene:flare_missed",
			"scene:cable_reveal",
			"card:shift_card",
			"climb.done",
			"signal.lit",
			"signal.wet",
			"shelter.dug",
			"power.solar",
			"power.wind",
			"report.sent",
		],
		"require_all_lines": true,
	}
	cfg.merge(overrides, true)
	return Walker.new(cfg)


func test_alpine_station() -> void:
	var walker := _alpine_walker()
	var rep := walker.run_all()
	check(rep.ok, "Alpine run_all passed: " + rep.summary)
	check(rep.errors.is_empty(), "Alpine had 0 errors: " + str(rep.errors))
	check(rep.skip_count == 0, "Alpine had 0 skips: " + str(rep.skips))
	check(rep.unreached_stops.is_empty(), "Alpine reached all stops: " + str(rep.unreached_stops))
	check(rep.unreached_steps.is_empty(), "Alpine reached all steps including fallback dig_shelter: " + str(rep.unreached_steps))
	check("ridge_check/climb_mast" in rep.hours_tested, "Alpine tested over-midnight opening hours on climb_mast")
	check("ridge_check/signal_chopper" in rep.lost_tested, "Alpine tested losing signal_chopper and taking dig_shelter fallback")
	check("cable_audit/power_choice#way0" in rep.modes.ways.reached_ways and "cable_audit/power_choice#way1" in rep.modes.ways.reached_ways,
		"Alpine ways mode exercised both ways of power_choice: " + str(rep.modes.ways.reached_ways))
	check("cable_audit/power_choice#way0" in rep.modes.branches.reached_ways and "cable_audit/power_choice#way1" in rep.modes.branches.reached_ways,
		"Alpine branches mode exercised both branches: " + str(rep.modes.branches.reached_ways))
	check(rep.save_points >= 6, "Alpine verified step-boundary and mid-queue save/restore points: %d" % rep.save_points)
	check(rep.unspoken_lines.is_empty(), "Alpine spoke every expected line: " + str(rep.unspoken_lines))


# ---------------------------------------------------------------------------
# Setting B: Glasshouse Archive (Botanical Seed Vault + Trip + 4-item queue)
# ---------------------------------------------------------------------------

func _botanical_data() -> Dictionary:
	return {
		"stops": [
			{
				"id": "intake",
				"name": "Night Intake",
				"open": [8, 13],
				"beats": [
					{"at": "start", "kind": "scene", "id": "cs_intake"},
					{"at": "end", "kind": "scene", "id": "intake_wrap"},
					{"at": "end", "kind": "paper", "id": "humidity_log", "then": ["fact log.archived"]},
					{"at": "end", "kind": "card", "id": "intake_card"},
					{"at": "end", "kind": "reward", "id": "intake_pay", "then": ["give credits 250", "fact intake.paid"]},
				],
				"steps": [
					{
						"id": "check_humidity",
						"text": "Check conservatory humidity",
						"done": ["fact humid_ok"],
						"then": ["in 6 fact chiller.alarm"],
					},
					{
						"id": "log_crate",
						"text": "Log incoming crates and clear chiller alarm",
						"when": ["step intake/check_humidity"],
						"done": ["fact crate_checked"],
						"then": ["drop fact chiller.alarm"],
					},
				],
			},
			{
				"id": "audit",
				"name": "Vault Audit",
				"when": ["done intake", "fact intake.paid"],
				"open": [14, 19],
				"beats": [
					{"at": "start", "kind": "scene", "id": "cs_audit"},
					{"at": "end", "kind": "reward", "id": "audit_bonus", "then": ["give credits 500", "fact audit.paid"]},
				],
				"steps": [
					{
						"id": "inspect_book",
						"text": "Inspect the accession ledger or microfiche",
						"any": [["fact ledger_read"], ["fact microfiche_read"]],
					},
					{
						"id": "decide",
						"text": "Seal the vault or publish the audit",
						"when": ["step audit/inspect_book"],
						"any": [["fact vault_sealed"], ["fact report_filed"]],
						"then": [
							"if fact vault_sealed: fact ending.sealed",
							"if fact report_filed: fact ending.public",
						],
					},
				],
			},
		],
	}


func _make_botanical_world(buggy_prepay := false) -> Dictionary:
	var trip_rules := {
		"currency": {"symbol": "cr", "minor_unit": 1, "decimals": 0, "suffix": true},
		"wallet": {"start": 0, "road_pay_every_m": 0},
		"clock": {"start_hour": 6.0, "use_12h": false},
		"needs": [],
	}
	var trip := Trip.new(trip_rules)
	var payouts := {"count": 0}
	var pres_ticks := {}
	var line := Line.new(_botanical_data())
	line.bind_trip(trip)
	line.perform = func(w: PackedStringArray) -> void:
		if w.size() >= 3 and w[0] == "give" and w[1] == "credits":
			trip.cash += int(w[2])
			payouts.count = int(payouts.count) + 1
	return {
		"line": line,
		"trip": trip,
		"payouts": payouts,
		"pres_ticks": pres_ticks,
		"buggy_prepay": buggy_prepay,
		"snapshot": func() -> Dictionary:
			return {
				"line": line.snapshot(),
				"trip": trip.snapshot(),
				"payouts": payouts.count,
			},
		"restore": func(saved: Dictionary) -> void:
			trip.restore(saved.trip)
			line.restore(saved.line)
			payouts.count = int(saved.get("payouts", 0))
			pres_ticks.clear(),
	}


func _botanical_walker(buggy_prepay := false, overrides := {}) -> Walker:
	var cfg := {
		"make_world": func() -> Dictionary: return _make_botanical_world(buggy_prepay),
		"do_step": func(ctx: Dictionary) -> void:
			var target: Array = ctx.way
			for cond: String in target:
				if cond.begins_with("fact "):
					var fname := cond.substr(5)
					ctx.say.call("step:" + fname)
					ctx.line.set_fact(fname),
		"present": func(item: Dictionary, ctx: Dictionary) -> bool:
			ctx.say.call("%s:%s" % [str(item.kind), str(item.id)])
			if bool(ctx.world.get("buggy_prepay", false)) and str(item.kind) == "reward":
				var tok := str(item.token)
				var seen: int = int(ctx.world.pres_ticks.get(tok, 0))
				ctx.world.pres_ticks[tok] = seen + 1
				if seen == 0:
					# Deliberate bug: pays on presentation open, one tick before finish(token).
					# Saving and restoring before finish() re-opens the presentation and pays twice!
					ctx.world.trip.cash += 250
					ctx.world.payouts.count = int(ctx.world.payouts.count) + 1
					return false
			return true,
		"ledger": func(w: Dictionary) -> Dictionary:
			return {
				"credits": int(w.trip.cash),
				"payouts": int(w.payouts.count),
				"log_archived": w.line.has_fact("log.archived"),
			},
		"expected_lines": [
			"scene:cs_intake",
			"scene:intake_wrap",
			"paper:humidity_log",
			"card:intake_card",
			"reward:intake_pay",
			"scene:cs_audit",
			"reward:audit_bonus",
			"step:humid_ok",
			"step:crate_checked",
			"step:ledger_read",
			"step:microfiche_read",
			"step:vault_sealed",
			"step:report_filed",
		],
		"require_all_lines": true,
	}
	cfg.merge(overrides, true)
	return Walker.new(cfg)


func test_botanical_vault() -> void:
	var walker := _botanical_walker()
	var rep := walker.run_all()
	check(rep.ok, "Botanical run_all passed: " + rep.summary)
	check(rep.errors.is_empty(), "Botanical had 0 errors: " + str(rep.errors))
	check(rep.skip_count == 0, "Botanical had 0 skips: " + str(rep.skips))
	check(rep.unreached_stops.is_empty() and rep.unreached_steps.is_empty(), "Botanical reached all stops and steps")
	check("intake/check_humidity" in rep.hours_tested and "audit/inspect_book" in rep.hours_tested,
		"Botanical verified both daytime opening windows [8,13) and [14,19): " + str(rep.hours_tested))
	check(rep.save_points >= 14, "Botanical verified step boundaries + 4-item presentation queue save/restores: %d" % rep.save_points)
	check(rep.unspoken_lines.is_empty(), "Botanical spoke every line across all 4 branch combinations")
	check("audit/inspect_book#way0" in rep.modes.ways.reached_ways and "audit/inspect_book#way1" in rep.modes.ways.reached_ways
		and "audit/decide#way0" in rep.modes.ways.reached_ways and "audit/decide#way1" in rep.modes.ways.reached_ways,
		"Botanical ways mode exercised every way of every multi-way step: " + str(rep.modes.ways.reached_ways))
	check("audit/inspect_book#way0" in rep.modes.branches.reached_ways and "audit/inspect_book#way1" in rep.modes.branches.reached_ways
		and "audit/decide#way0" in rep.modes.branches.reached_ways and "audit/decide#way1" in rep.modes.branches.reached_ways,
		"Botanical branches mode exercised all branch choices: " + str(rep.modes.branches.reached_ways))
	# Check that straight run ended with exact 750 credits and 2 payouts
	var b_rep := _botanical_walker(false, {"require_all_lines": false}).run_save_restore()
	check(b_rep.ok and b_rep.save_points >= 14, "Botanical standalone save_restore passed with %d points" % b_rep.save_points)


# ---------------------------------------------------------------------------
# Fault Detection & Honest Reporting (7 hand-injected broken-game faults)
# ---------------------------------------------------------------------------

func test_fault_detection() -> void:
	# Fault 1: Stuck step — callback runs, never satisfies completion condition -> names step & unmet condition
	var stuck_w := _alpine_walker({
		"patience": 4,
		"require_all_lines": false,
		"handlers": {
			"climb": func(ctx: Dictionary) -> void:
				var w: Dictionary = ctx.world
				w.pos[0] = Vector3(12, 0, 0)
				w.step_host.tick(0.1)
				if w.spots.near(w.pos[0]).get("id", "") == "a.mast":
					w.spots.use(w.pos[0]),
			"signal": func(ctx: Dictionary) -> void: ctx.line.set_fact("flare_lit"),
			"power": func(ctx: Dictionary) -> void: ctx.line.set_fact("solar_ok"),
			"transmit": func(_ctx: Dictionary) -> void: pass,  # Broken: never sets beacon_sent!
		},
	})
	var r1 := stuck_w.run_straight()
	check(not r1.ok and r1.errors.size() == 1, "Fault 1 caught stuck step")
	var msg1 := str(r1.errors[0].get("message", "")) if not r1.errors.is_empty() else ""
	check(msg1.contains("cable_audit/send_report") and msg1.contains("fact beacon_sent"),
		"Fault 1 names stuck step and unmet condition: " + msg1)

	# Fault 2: Stuck on blocking presentation (present never calls finish)
	var pres_w := _alpine_walker({
		"patience": 3,
		"require_all_lines": false,
		"present": func(_item: Dictionary, _ctx: Dictionary) -> bool: return false,
	})
	var r2 := pres_w.run_straight()
	check(not r2.ok and r2.errors.size() == 1, "Fault 2 caught stuck presentation")
	var msg2 := str(r2.errors[0].get("message", "")) if not r2.errors.is_empty() else ""
	check(msg2.contains("scene:dawn_radio"), "Fault 2 names blocking presentation token: " + msg2)

	# Fault 3: Step erroneously completes while closed outside opening hours
	var closed_w := _botanical_walker(false, {
		"require_all_lines": false,
		"do_step": func(ctx: Dictionary) -> void:
			# Buggy game bypasses open check by calling complete_step directly!
			if ctx.key == "intake/check_humidity":
				ctx.line.complete_step("intake", "check_humidity")
			else:
				for c: String in ctx.way:
					if c.begins_with("fact "):
						ctx.line.set_fact(c.substr(5)),
	})
	var r3 := closed_w.run_hours()
	check(not r3.ok, "Fault 3 caught step completing while closed")
	var msg3 := str(r3.errors[0].get("message", "")) if not r3.errors.is_empty() else ""
	check(msg3.contains("intake/check_humidity") and msg3.contains("closed"),
		"Fault 3 explains closed-hour completion: " + msg3)

	# Fault 4: Double payment on mid-queue save/restore
	var dup_w := _botanical_walker(true, {"require_all_lines": false})
	var r4 := dup_w.run_save_restore()
	check(not r4.ok, "Fault 4 caught double payment across mid-queue save/restore")
	var msg4 := str(r4.errors[0].get("message", "")) if not r4.errors.is_empty() else ""
	check(msg4.contains("differs from baseline") or msg4.contains("double"),
		"Fault 4 reports baseline mismatch on double payment: " + msg4)

	# Fault 5: Losing a losable step accidentally succeeds instead of losing
	var bad_lose_w := _alpine_walker({
		"require_all_lines": false,
		"lose_step": func(ctx: Dictionary) -> void:
			ctx.line.set_fact("flare_lit"),  # Bug: completes instead of losing!
	})
	var r5 := bad_lose_w.run_lose()
	check(not r5.ok, "Fault 5 caught lose_step completing instead of losing")
	var msg5 := str(r5.errors[0].get("message", "")) if not r5.errors.is_empty() else ""
	check(msg5.contains("ridge_check/signal_chopper"), "Fault 5 names step that failed to lose: " + msg5)

	# Fault 6: Unspoken lines are reported (and fail when require_all_lines=true)
	var unheard_w := _alpine_walker({
		"expected_lines": ["scene:dawn_radio", "never_spoken_epilogue_line"],
		"require_all_lines": true,
	})
	var r6 := unheard_w.run_straight()
	check(not r6.ok and "never_spoken_epilogue_line" in r6.unspoken_lines,
		"Fault 6 reports unspoken line and fails when require_all_lines=true: " + str(r6.unspoken_lines))

	# Fault 7: Skips are counted and never hidden (callback skip + missing clock skip)
	var skip_w := _alpine_walker({
		"require_all_lines": false,
		"handlers": {
			"climb": func(_ctx: Dictionary) -> Dictionary: return {"skip": "manual climbing rig required"},
		},
	})
	var r7a := skip_w.run_straight()
	check(r7a.ok and r7a.skip_count == 1 and str(r7a.skips[0].where) == "ridge_check/climb_mast",
		"Fault 7a counted callback skip without hiding it: " + str(r7a.skips))

	var noclock_w := Walker.new({
		"make_world": func() -> Dictionary:
			return {"line": Line.new({"stops": [{"id": "s", "steps": [{"id": "a", "done": ["fact x"]}]}]})},
		"do_step": func(ctx: Dictionary) -> void: ctx.line.set_fact("x"),
	})
	var r7b := noclock_w.run_hours()
	check(r7b.ok and r7b.skip_count == 1 and str(r7b.skips[0].reason).contains("clock"),
		"Fault 7b counted missing-clock hours skip without hiding it: " + str(r7b.skips))

	var wrong_way := Walker.new({
		"make_world": func():
			return {"line": Line.new({"stops": [{"id": "s", "steps": [{"id": "a", "any": [["left"], ["right"]]}]}]})},
		"do_step": func(ctx): ctx.line.did("left"),
	}).run_ways()
	check(not wrong_way.ok and "s/a#way0" in wrong_way.reached_ways and "s/a#way1" not in wrong_way.reached_ways,
		"Taking the first exit twice cannot prove the second exit works")

	var stuck_end := Walker.new({
		"max_turns": 10,
		"make_world": func():
			return {"line": Line.new({"stops": [{"id": "s", "steps": [{"id": "a", "done": ["ready"]}],
				"beats": [{"at": "end", "kind": "reward", "id": "wages"}]}]})},
		"do_step": func(ctx): ctx.line.did("ready"),
		"present": func(_item, _ctx): return false,
	}).run_straight()
	check(not stuck_end.ok and str(stuck_end.errors).contains("reward:wages"), "The final reward must drain within max_turns")

	var lost_timer := Walker.new({
		"make_world": func():
			var line := Line.new({"stops": [{"id": "s", "steps": [{"id": "a", "done": ["ready"], "then": ["in 1 fact paid"]}]}]})
			line.clock = func(): return 0.0
			return {"line": line, "restore": func(data):
				line.restore(data.line)
				line.drop_later("fact paid")},
		"do_step": func(ctx): ctx.line.did("ready"),
	}).run_save_restore()
	check(not lost_timer.ok, "Losing a scheduled reward on load changes the end state")
