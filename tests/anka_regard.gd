extends SceneTree
## Headless tests for addons/anka_world/regard/ (`regard.gd` and `schedule.gd`) on two invented,
## unlike settings:
##   A. A fishing village with market days (Trip + Line + Regard.Circle + Schedule, 7-day cycle,
##      named steps, next-step tokens, multi-scale feelings, gift/choice limits & wearing off,
##      delayed rumours vs direct telling, reasons, plain-word Line integration, mission yielding,
##      on-time/late/stood-up meetings, old-save loading, mid-run JSON save/restore, frame-rate parity).
##   B. A night train crew (custom clock + Line + Regard.Circle + Schedule, 4-day over-midnight
##      shifts, hour cooldowns & wear recovery, over-midnight meetings & next_open, mission claim
##      yielding active meeting without blame, corridor rumours with unless-drop, frame-rate parity,
##      mid-shift JSON save/restore).

const Regard := preload("res://addons/anka_world/regard/regard.gd")
const Schedule := preload("res://addons/anka_world/regard/schedule.gd")
const Line := preload("res://addons/anka_world/journey/line.gd")
const Trip := preload("res://addons/anka_world/journey/trip.gd")

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good:
		return
	ok = false
	push_error("REGARD TEST FAIL: " + what)


func _initialize() -> void:
	test_fishing_village()
	test_village_framerate_and_save()
	test_night_train_crew()
	test_train_framerate_and_save()
	test_old_save_compatibility()
	test_break_and_answers()
	if ok and checks > 0:
		print("ANKA REGARD OK, %d checks" % checks)
	quit(0 if (ok and checks > 0) else 1)


# ============================================================================
# Setting A: Fishing village with market days
# ============================================================================

func _village_rules() -> Dictionary:
	return {
		"bren": {
			"min": -5,
			"max": 10,
			"caps": [2, 5, 10],
			"reason_limit": 5,
			"tags": ["harbour"],
			"uncap_when": ["fact bren.sworn"],
			"post_story_when": ["fact season.ended"],
			"post_story_days": 2,
			"scales": {
				"trust": {"min": -3, "max": 6, "start": 0},
				"warmth": {"min": 0, "max": 8, "start": 1},
				"fear": {"min": 0, "max": 5, "start": 0},
			},
			"steps": [
				{"id": "estranged", "override": true, "when": ["fact bren.feud"]},
				{"id": "sworn_crew", "override": true, "when": ["fact bren.sworn"]},
				{"id": "hostile", "from": -5},
				{"id": "wary", "from": -2},
				{"id": "stranger", "from": 0},
				{"id": "deckhand", "from": 2},
				{"id": "trusted", "from": 4, "chapter": 1},
				{"id": "kin", "from": 7, "chapter": 2},
			],
			"blocks": [
				{"id": "feud", "when": ["fact bren.feud"]},
			],
			"chapters": [
				{"id": "mend_nets", "after": "first_haul", "min_bond": 1, "topic": "net_story", "floor": 2},
				{"id": "night_tide", "after": "done lantern_run", "min_bond": 3, "topic": "tide_secret", "gain": 1},
			],
			"milestones": [
				{"id": "boat_key", "chapter": 2, "min_bond": 6, "when": ["fact storm_clear"], "done_when": ["fact bren.sworn"], "after_visit": true},
			],
			"actions": {
				"gift": {
					"items": {
						"smoked_eel": {"bond": 2, "warmth": 2},
						"brass_hook": {"bond": 2, "trust": 1},
					},
					"default_gain": 1,
					"per_day": 2,
					"wear": [1.0, 0.5, 0.0],
					"wear_days": 3,
				},
				"favours": {
					"from": 2,
					"min_scales": {"trust": 1},
					"max_scales": {"fear": 2},
					"gain": 1,
					"days": 1,
					"limit": 2,
					"tiers": [[2, "rope"], [5, "skiff"]],
				},
				"amends": {
					"through": -1,
					"gain": 2,
					"scales": {"trust": 1},
					"days": 1,
				},
			},
			"choices": {
				"storm_blame": {
					"once": true,
					"remember": "blame_pick",
					"options": {
						"own_up": {"bond": 1, "scales": {"trust": 2}},
						"deny": {"bond": -2, "scales": {"trust": -2, "fear": 1}},
					},
				},
				"haggle": {
					"per_day": 3,
					"wear": [1.0, 0.5, 0.0],
					"wear_days": 2,
					"options": {
						"fair": {"bond": 2, "scales": {"warmth": 2}},
					},
				},
			},
		},
		"mira": {
			"min": -5,
			"max": 8,
			"tags": ["harbour", "market"],
			"scales": {"trust": {"min": -3, "max": 5, "start": 1}},
			"steps": [
				{"id": "cold", "from": -5},
				{"id": "neighbour", "from": 0},
				{"id": "friend", "from": 3},
			],
		},
		"tomas": {
			"min": -5,
			"max": 8,
			"tags": ["harbour"],
			"scales": {"trust": {"min": -3, "max": 5, "start": 1}},
			"steps": [
				{"id": "cold", "from": -5},
				{"id": "neighbour", "from": 0},
				{"id": "friend", "from": 3},
			],
		},
	}


func _village_schedule_data() -> Dictionary:
	return {
		"days_per_cycle": 7,
		"people": {
			"bren": {
				"schedule": [
					{"from": 6, "to": 14, "place": "south_pier", "do": ["talk", "gift", {"id": "sail", "when": ["fact storm_clear"]}]},
					{"from": 14, "to": 20, "place": "smokehouse", "do": ["talk", "gift"]},
					{"from": 6, "to": 14, "place": "market_square", "days": [3, 6], "priority": 1, "do": ["talk", "gift", "buy_fish"]},
				],
			},
			"mira": [
				{"from": 7, "to": 15, "place": "market_square", "days": [3, 6], "do": ["talk", "buy_bread"]},
				{"from": 7, "to": 15, "place": "harbour_inn", "days": [1, 2, 4, 5, 7], "do": ["talk"]},
			],
			"tomas": {
				"when": ["fact boatyard_open"],
				"schedule": [
					{"from": 8, "to": 17, "place": "boatyard", "do": ["talk", "repair"]},
				],
			},
		},
	}


func _village_line_data() -> Dictionary:
	return {
		"stops": [
			{
				"id": "first_haul",
				"name": "First Haul",
				"steps": [
					{
						"id": "bring_eel",
						"text": "Win Bren's trust at the pier",
						"done": ["bond bren 2", "feeling bren trust 1", "at bren south_pier"],
						"then": ["bond bren 1 hauled_together", "feeling bren warmth 1 shared_supper", "remember bren first_catch yes"],
					},
				],
			},
			{
				"id": "lantern_run",
				"name": "Lantern Run",
				"when": ["done first_haul", "standing bren trusted", "fact start_lantern"],
				"steps": [
					{
						"id": "harbour_word",
						"text": "Carry word before gossip spreads",
						"on": ["claim bren mission:lantern_run tide_wall", "spread bren harbour_leak 4 bond:-2 trust:-2"],
						"done": ["knows mira harbour_leak"],
						"then": ["release bren mission:lantern_run", "fact lantern_done"],
					},
				],
			},
		],
	}


func test_fishing_village() -> void:
	var trip := Trip.new({
		"clock": {"start_hour": 8.0, "hours_per_day": 24.0, "use_12h": false},
		"wallet": {"start": 0, "road_pay_every_m": 0},
		"needs": [],
	})
	var state := {}
	var line := Line.new(_village_line_data())
	line.bind_trip(trip)
	var circle := Regard.circle(_village_rules(), state)
	circle.bind_line(line)
	var sched := Schedule.new(_village_schedule_data())
	sched.bind_line(line)

	# Plug Regard.Circle and Schedule directly into Line without glue.
	line.ask = func(w: PackedStringArray) -> bool:
		return circle.ask(w) or sched.ask(w)
	line.perform = func(w: PackedStringArray) -> void:
		if not circle.perform(w):
			sched.perform(w)

	var bren: Regard = circle.person("bren")
	var mira: Regard = circle.person("mira")
	var tomas: Regard = circle.person("tomas")

	# 1. Named steps & override steps from data.
	check(bren.step_id(line.holds) == "stranger", "Initial step is stranger")
	line.set_fact("bren.feud", true)
	check(bren.step_id(line.holds) == "estranged", "Override step estranged wins while feud fact holds")
	check(bren.next_step(trip.day, 0, line.holds).kind == "blocked", "next_step reports blocked token during feud")
	line.set_fact("bren.feud", false)

	# 2. Negative standing -> amends token, then repair.
	bren.move(-3, "tangled_line", trip.total_hours())
	check(bren.step_id(line.holds) == "hostile", "Negative standing maps to hostile")
	var tok := bren.next_step(trip.day, 0, line.holds)
	check(tok.kind == "amends" and tok.bond == -3 and tok.need == 0, "next_step returns amends token below zero")
	check(bren.act("amends", 1, 0, "", {"hours": trip.total_hours()}).bond == -1, "First amends lifts bond -3 -> -1")
	check(bren.act("amends", 1, 0, "", {"hours": trip.total_hours()}).is_empty(), "Amends cools down per day")
	check(bren.act("amends", 2, 0, "", {"hours": trip.total_hours()}).bond == 1, "Second amends lifts bond -1 -> 1")
	check(bren.feeling("trust") == 2, "Amends shifted secondary trust scale twice")

	# 3. Gifts: favourite vs ordinary, per_day limit, wearing off & wear_days recovery.
	var g1: Dictionary = bren.act("gift", 2, 0, "smoked_eel", {"hours": trip.total_hours()})
	check(g1.liked and g1.gain == 2 and bren.feeling("warmth") == 3, "Favourite gift gives full bond+warmth")
	var g2: Dictionary = bren.act("gift", 2, 0, "smoked_eel", {"hours": trip.total_hours()})
	check(g2.gain == 1 and g2.wear == 1 and bren.feeling("warmth") == 4, "Second same gift wears off to 50%")
	check(bren.act("gift", 2, 0, "smoked_eel", {"hours": trip.total_hours()}).is_empty(), "per_day=2 blocks 3rd gift same day")
	var g3: Dictionary = bren.act("gift", 3, 0, "smoked_eel", {"hours": trip.total_hours()})
	check(g3.gain == 0 and g3.wear == 2, "Third same gift wears off to 0")
	var g_other: Dictionary = bren.act("gift", 3, 0, "salt_loaf", {"hours": trip.total_hours(), "bonus": 1})
	check(not g_other.liked and g_other.gain == 2, "Unlisted gift uses default_gain + bonus")
	# After 6 days (2 * wear_days=3), wear recovers by 2 back to count 1 -> 50% gain!
	var g_rec: Dictionary = bren.act("gift", 9, 0, "smoked_eel", {"hours": trip.total_hours()})
	check(g_rec.wear == 1 and g_rec.gain == 1, "Gift wear recovers after wear_days")

	# 4. Multi-scale gates, clamping, & lifetime limit on actions.
	check(bren.shift("fear", 99, "storm_wave", trip.total_hours()) == 5, "Secondary scale clamps at max=5")
	check(bren.shift("fear", -99, "safe_harbour", trip.total_hours()) == 0, "Secondary scale clamps at min=0")
	bren.shift("fear", 3, "cannon_shot", trip.total_hours())
	check(bren.act("favours", 10, 0).is_empty(), "max_scales fear=2 blocks favours when fear=3")
	bren.shift("fear", -2, "calm_evening", trip.total_hours())
	check(bren.act("favours", 10, 0).tier == "rope", "favours succeeds once fear <= 2")
	check(bren.act("favours", 11, 0).tier == "rope", "Second favour allowed next day")
	check(bren.act("favours", 12, 0).is_empty(), "Lifetime limit=2 blocks third favour")

	# 5. Choices with once-limit, memory, and wearing off.
	var c1: Dictionary = bren.choose("storm_blame", "own_up", 12, 0, {"hours": trip.total_hours()})
	check(c1.gain == 1 and bren.knows("blame_pick") and bren.memory("blame_pick") == "own_up", "Choice remembered and applied shifts")
	check(bren.choose("storm_blame", "deny", 13, 0).is_empty(), "once choice cannot be re-picked")
	var h1: Dictionary = bren.choose("haggle", "fair", 12, 0)
	var h2: Dictionary = bren.choose("haggle", "fair", 12, 0)
	var h3: Dictionary = bren.choose("haggle", "fair", 12, 0)
	check(h1.gain == 2 and h2.gain == 1 and h3.gain == 0, "Repeated choice wears off: 2 -> 1 -> 0")

	# 6. Reasons kept for the last changes (ring-buffer capped at reason_limit=5).
	var hist: Array = bren.reasons()
	check(hist.size() == 5, "Reason log keeps at most reason_limit=5 entries, got %d" % hist.size())
	check(bren.last_reason("warmth").reason == "choice:haggle:fair", "Last warmth reason recorded")

	# 7. Next-step tokens & chapter progression through Line integration.
	check(bren.bond() == 2 and bren.raw_bond() > 2, "Chapter 0 cap holds visible bond at 2 while raw bond is banked")
	var nt_story := bren.next_step(1, 0, line.holds)
	check(nt_story.kind == "story" and nt_story.after == "first_haul", "next_step waits for first_haul story gate")
	# Day 1 08:00: Bren is at south_pier -> satisfies Line's first_haul step directly!
	sched.tick()
	line.tick(0.1)
	check(line.is_stop_done("first_haul") and bren.knows("first_catch"), "Line stop completed via Regard+Schedule ask/perform")
	var nt_visit := bren.next_step(1, 1, line.holds)
	check(nt_visit.kind == "visit" and nt_visit.event == "mend_nets" and nt_visit.topic == "net_story",
		"next_step returns visit token with topic once story gate holds")
	check(bren.visit("mend_nets", 1, 1, {"holds": line.holds}), "Chapter 0 visit succeeds")
	check(bren.chapter() == 1 and bren.bond() == 5 and bren.step_id(line.holds) == "trusted",
		"Visit unlocked chapter 1 cap and promoted standing to trusted")

	# 8. Schedule: market days [3, 6], conditional activities, fact-gated person, and mission claim.
	check(sched.where("bren").place == "south_pier", "Day 1 08:00 Bren is at south_pier")
	check(not sched.can_do("bren", "sail"), "Conditional activity sail hidden before storm_clear")
	line.set_fact("storm_clear", true)
	check(sched.can_do("bren", "sail"), "Conditional activity sail appears after storm_clear")
	check(sched.where("tomas").is_empty(), "Tomas hidden before boatyard_open")
	line.set_fact("boatyard_open", true)
	check(sched.where("tomas").place == "boatyard", "Tomas appears after boatyard_open")
	# Day 3 (market day) at 09:00: Bren moves to market_square (priority 1 override) and Mira to market_square.
	var day3_h := 2.0 * 24.0 + 9.0
	check(sched.where("bren", day3_h).place == "market_square" and sched.can_do("bren", "buy_fish", day3_h),
		"Market day 3 overrides Bren to market_square with buy_fish")
	check(sched.where("mira", day3_h).place == "market_square", "Market day 3 puts Mira at market_square")
	check(sched.where("mira", 8.0).place == "harbour_inn", "Non-market day 1 puts Mira at harbour_inn")
	# Day 10 (cycle 7 -> day 3 again!): market day repeats!
	var day10_h := 9.0 * 24.0 + 9.0
	check(sched.where("bren", day10_h).place == "market_square", "7-day cycle repeats market day on day 10")

	# 9. Line's lantern_run claims Bren and spreads a delayed rumour via plain-word on/done/then!
	var yielded_events := []
	sched.yielded.connect(func(w: String, owner: String) -> void: yielded_events.append([w, owner]))
	var heard_events := []
	circle.heard.connect(func(w: String, e: Dictionary) -> void: heard_events.append([w, e.key]))
	check(not line.is_stop_started("lantern_run"), "lantern_run waits until start_lantern fact holds")
	line.set_fact("start_lantern", true)
	line.tick(0.1)
	check(line.is_stop_started("lantern_run") and sched.claimed_by("bren") == "mission:lantern_run",
		"Line step.on claimed Bren via plain-word perform")
	check(sched.where("bren").is_empty() and circle.pending_spread("mira").size() == 1,
		"Plain-word claim hid Bren and plain-word spread queued rumour for Mira")
	# Tell Mira directly -> cancels Mira's rumour and satisfies `knows mira harbour_leak`, releasing Bren!
	circle.tell("mira", "harbour_leak", "honest", {"at": trip.total_hours()})
	circle.cancel_spread("harbour_leak") # clean up other targets before testing explicit spread below
	line.tick(0.1)
	check(line.is_stop_done("lantern_run") and sched.claimed_by("bren") == "" and sched.where("bren").place == "south_pier",
		"Completing lantern_run released Bren back to south_pier via plain-word then")

	# Arrange a meeting with Bren at smokehouse at 16:00 (now is Day 1 08:00), then claim Bren for a mission at 15:50!
	var m_yield_events := []
	sched.meeting_yielded.connect(func(m: Dictionary, owner: String) -> void: m_yield_events.append([m.who, owner]))
	var stood_events := []
	sched.meeting_stood_up.connect(func(m: Dictionary) -> void: stood_events.append(m.who))

	var meet1 := sched.arrange("bren", "tide_wall", 16.0, {
		"early": 0.25, "grace": 0.5, "late": 1.0,
		"do": ["talk", "dinner"],
		"on_stood_up": ["bond bren -2 stood_up_dinner"],
	})
	check(not meet1.is_empty() and sched.meetings("bren").size() == 1, "Meeting arranged with Bren")
	trip.advance_hours(7.85) # 15:51, inside early window (15:45..17:30)
	sched.tick()
	check(sched.where("bren").place == "tide_wall" and sched.where("bren").source == "meeting",
		"Active meeting overrides Bren's 14..20 smokehouse shift (no bilocation)")
	check(sched.who_at("smokehouse").is_empty(), "Bren is NOT at smokehouse during meeting")
	# Mission claims Bren -> schedule & meeting yield cleanly WITHOUT standing up or penalising player!
	var bond_before_claim: int = bren.raw_bond()
	sched.claim("bren", "mission:rescue", "reef")
	check(sched.where("bren").is_empty() and sched.claimed_by("bren") == "mission:rescue", "Claim removes Bren from daily schedule")
	check(m_yield_events.size() == 1 and stood_events.is_empty() and bren.raw_bond() == bond_before_claim,
		"Mission claim yields active meeting without stand-up penalty")
	sched.release("bren", "mission:rescue")
	sched.tick()
	check(sched.where("bren").place == "smokehouse", "Releasing claim returns Bren to scheduled smokehouse")

	# 10. Delayed rumour vs direct telling: tell Mira directly (cancels rumour), let Tomas hear it late!
	var spread_now := trip.total_hours()
	var queued := circle.spread("bren", "broken_keel", 4.0, {
		"now": spread_now, "tag": "harbour", "bond": -2, "scales": {"trust": -2}, "reason": "rumour:broken_keel",
	})
	check(queued.size() == 2, "Rumour queued for both harbour neighbours (mira, tomas)")
	var cancelled := circle.tell("mira", "broken_keel", "honest", {"at": spread_now + 1.0, "bond": 1})
	check(cancelled == 1 and mira.knows("broken_keel") and mira.bond() == 1,
		"Direct telling cancels Mira's pending rumour and gives honest bonus")
	# Advance 3.5 h (not due yet for Tomas)
	trip.advance_hours(3.5)
	check(circle.advance().is_empty() and not tomas.knows("broken_keel"), "Rumour does not arrive early")
	# Advance 0.6 h (past 4.0 h delay -> Tomas hears it!)
	trip.advance_hours(0.6)
	var delivered := circle.advance()
	check(delivered.size() == 1 and delivered[0].to == "tomas", "Tomas hears rumour after delay")
	check(tomas.knows("broken_keel") and tomas.bond() == -2 and tomas.feeling("trust") == -1,
		"Rumour shifts Tomas's bond and trust")
	check(tomas.last_reason("trust").reason == "rumour:broken_keel", "Tomas's reason log explains the rumour drop")
	check(mira.bond() == 1 and mira.feeling("trust") == 1, "Mira stays unharmed because she was told directly")

	# 11. Arriving on time, arriving late, and standing someone up!
	var attended_log := []
	sched.meeting_attended.connect(func(m: Dictionary, r: Dictionary) -> void: attended_log.append([m.who, r.status]))
	var now_h := trip.total_hours()
	# Meeting A: arrive ON TIME
	sched.arrange("mira", "harbour_inn", now_h + 2.0, {
		"early": 0.25, "grace": 0.5, "late": 1.0,
		"do": ["tea"],
		"on_attend": ["bond mira 2 met_on_time"],
		"on_late": ["bond mira -1 met_late"],
		"on_stood_up": ["bond mira -3 stood_up"],
	})
	# Too early check
	var early_res := sched.arrive("mira", "harbour_inn", now_h + 1.0)
	check(not early_res.ok and early_res.status == "early" and is_equal_approx(early_res.wait_hours, 0.75),
		"Early arrival rejected with exact wait_hours")
	trip.advance_hours(2.2) # inside grace (at + 0.2 <= at + 0.5)
	sched.tick()
	var on_time_res := sched.arrive("mira", "harbour_inn")
	check(on_time_res.ok and on_time_res.status == "on_time" and mira.bond() == 3,
		"On-time arrival triggers on_attend (+2 bond)")

	# Meeting B: arrive LATE
	now_h = trip.total_hours()
	var late_sig := []
	sched.meeting_late.connect(func(m: Dictionary) -> void: late_sig.append(m.who))
	sched.arrange("mira", "harbour_inn", now_h + 1.0, {
		"early": 0.25, "grace": 0.25, "late": 1.0,
		"do": ["apologise"],
		"on_late": ["bond mira -1 arrived_late"],
	})
	trip.advance_hours(1.6) # 0.35 h past grace end (1.25), still inside late window (2.25)
	sched.tick()
	check(late_sig == ["mira"] and sched.where("mira").late, "Meeting transitions to late signal & state")
	var late_res := sched.arrive("mira", "harbour_inn")
	check(late_res.ok and late_res.status == "late" and is_equal_approx(late_res.late_by, 0.35),
		"Late arrival succeeds with late_by=0.35 h")
	check(mira.bond() == 2 and mira.last_reason().reason == "arrived_late", "on_late penalty applied with reason")

	# Meeting C: STAND SOMEBODY UP
	now_h = trip.total_hours()
	var tomas_before: int = tomas.bond()
	sched.arrange("tomas", "boatyard", now_h + 1.0, {
		"early": 0.25, "grace": 0.25, "late": 0.5,
		"on_stood_up": ["bond tomas -2 stood_up_boatyard"],
	})
	trip.advance_hours(2.0) # past 1.0 + 0.25 + 0.5 = 1.75
	sched.tick()
	check(stood_events == ["tomas"] and tomas.bond() == tomas_before - 2,
		"Standing Tomas up fires meeting_stood_up and runs on_stood_up")
	check(tomas.last_reason().reason == "stood_up_boatyard", "Stand-up reason recorded on Tomas")

	# 12. Remaining next_step tokens: wait -> visit -> milestone -> uncap -> max.
	var nt_wait := bren.next_step(1, 1, line.holds)
	check(nt_wait.kind == "wait" and nt_wait.days_left == 1 and nt_wait.need_progress,
		"Same day/progress returns wait token")
	check(bren.visit("night_tide", 2, 2, {"holds": line.holds}), "Chapter 1 visit succeeds on day 2 with progress 2")
	var nt_mile := bren.next_step(2, 2, line.holds)
	check(nt_mile.kind == "milestone" and nt_mile.id == "boat_key" and not nt_mile.ready and "wait" in nt_mile.missing,
		"Milestone reports missing wait right after visit")
	var nt_mile_ok := bren.next_step(3, 3, line.holds)
	check(nt_mile_ok.kind == "milestone" and nt_mile_ok.ready, "Milestone ready after later day & progress")
	line.set_fact("bren.sworn", true)
	check(bren.step_id(line.holds) == "sworn_crew", "Sworn override step active")
	check(bren.next_step(3, 3, line.holds).kind == "max", "At top of progression returns max token")


func _run_village_sim(fps: int, save_midway: bool) -> Dictionary:
	var clock_h := [6.0]
	var now_fn := func() -> float: return clock_h[0]
	var state := {}
	var line := Line.new({"stops": []})
	line.clock = now_fn
	var circle := Regard.circle(_village_rules(), state)
	circle.bind_line(line)
	var sched := Schedule.new(_village_schedule_data())
	sched.bind_line(line)
	line.ask = func(w: PackedStringArray) -> bool: return circle.ask(w) or sched.ask(w)
	line.perform = func(w: PackedStringArray) -> void:
		if not circle.perform(w): sched.perform(w)

	var log := {"ready": 0, "late": 0, "stood": 0, "heard": 0, "moved": 0}
	var wire := func(c, s) -> void:
		s.meeting_ready.connect(func(_m) -> void: log.ready += 1)
		s.meeting_late.connect(func(_m) -> void: log.late += 1)
		s.meeting_stood_up.connect(func(_m) -> void: log.stood += 1)
		s.moved.connect(func(_w, _a, _b, _i) -> void: log.moved += 1)
		c.heard.connect(func(_w, _e) -> void: log.heard += 1)
	wire.call(circle, sched)

	sched.tick()
	sched.arrange("bren", "tide_wall", 9.0, {
		"early": 0.25, "grace": 0.5, "late": 0.75,
		"on_stood_up": ["bond bren -2 missed_tide"],
	})
	circle.spread("mira", "storm_rumour", 2.5, {"to": ["bren", "tomas"], "bond": -1, "scales": {"trust": -1}})

	# Simulate 6 hours (from 06:00 to 12:00) at the given FPS (1 second = 0.05 game hours -> 120s).
	var total_s := 120.0
	var steps := fps * 120
	var dt := total_s / float(steps)
	var saved := false
	for i in steps:
		clock_h[0] = 6.0 + float(i + 1) * dt * 0.05
		circle.advance()
		sched.tick()
		if save_midway and not saved and clock_h[0] >= 8.0:
			saved = true
			var s_state: Dictionary = JSON.parse_string(JSON.stringify(state))
			var s_sched: Dictionary = JSON.parse_string(JSON.stringify(sched.snapshot()))
			var s_line: Dictionary = JSON.parse_string(JSON.stringify(line.snapshot()))
			# Rebuild fresh objects in the middle of the pending rumour & scheduled meeting!
			line = Line.new({"stops": []})
			line.clock = now_fn
			line.restore(s_line)
			state = s_state
			circle = Regard.circle(_village_rules(), state)
			circle.bind_line(line)
			sched = Schedule.new(_village_schedule_data())
			sched.bind_line(line)
			sched.restore(s_sched)
			line.ask = func(w: PackedStringArray) -> bool: return circle.ask(w) or sched.ask(w)
			line.perform = func(w: PackedStringArray) -> void:
				if not circle.perform(w): sched.perform(w)
			wire.call(circle, sched)
	return {
		"bren_bond": circle.person("bren").bond(),
		"bren_trust": circle.person("bren").feeling("trust"),
		"tomas_bond": circle.person("tomas").bond(),
		"bren_reasons": circle.person("bren").reasons().size(),
		"log": log,
	}


func test_village_framerate_and_save() -> void:
	var r20 := _run_village_sim(20, false)
	var r60 := _run_village_sim(60, false)
	var r144 := _run_village_sim(144, false)
	var r_save := _run_village_sim(60, true)
	check(r20 == r60 and r60 == r144, "Village sim is identical across 20, 60, and 144 Hz: %s vs %s vs %s" % [str(r20), str(r60), str(r144)])
	check(r_save == r60, "Village mid-run JSON save/restore matches uninterrupted run: %s vs %s" % [str(r_save), str(r60)])
	check(r60.bren_bond == -3 and r60.log.stood == 1 and r60.log.heard == 2,
		"Village sim fired both rumours (-1) and stand-up (-2) cleanly")


# ============================================================================
# Setting B: Night train crew (over midnight, 4-day cycle, custom clock)
# ============================================================================

func _train_rules() -> Dictionary:
	return {
		"nadia": {
			"min": -4,
			"max": 8,
			"scales": {
				"trust": {"min": -3, "max": 6, "start": 0},
				"suspicion": {"min": 0, "max": 5, "start": 0},
			},
			"steps": [
				{"id": "distrusted", "from": -4},
				{"id": "passenger", "from": 0},
				{"id": "confidant", "from": 3},
				{"id": "ally", "from": 6},
			],
			"actions": {
				"coffee": {
					"items": {"espresso": {"bond": 2, "trust": 1}, "tea": 1},
					"cooldown_hours": 3.0,
					"wear": [1.0, 0.5, 0.0],
					"wear_hours": 8.0,
				},
			},
		},
		"viktor": {
			"min": -4,
			"max": 8,
			"scales": {"trust": {"min": -3, "max": 6, "start": 1}, "suspicion": {"min": 0, "max": 5, "start": 0}},
			"steps": [{"id": "wary", "from": -4}, {"id": "crew", "from": 0}, {"id": "trusted", "from": 4}],
		},
		"ines": {
			"min": -4,
			"max": 8,
			"scales": {"trust": {"min": -3, "max": 6, "start": 0}},
			"steps": [{"id": "wary", "from": -4}, {"id": "regular", "from": 0}, {"id": "friend", "from": 3}],
		},
	}


func _train_schedule_data() -> Dictionary:
	return {
		"days_per_cycle": 4,
		"people": [
			{
				"id": "nadia",
				"schedule": [
					{"from": 22, "to": 4, "place": "sleeper_b", "days": [1, 3], "do": ["talk", "coffee"]},
					{"from": 22, "to": 4, "place": "dining_car", "days": [2, 4], "do": ["talk", "coffee"]},
					{"from": 4, "to": 12, "place": "sleeper_b", "away": true},
					{"from": 12, "to": 22, "place": "sleeper_b", "away": true},
				],
			},
			{
				"id": "viktor",
				"schedule": [
					{"from": 21, "to": 5, "place": "locomotive", "do": ["talk", "inspect_gauge"]},
				],
			},
			{
				"id": "ines",
				"schedule": [
					{"from": 23, "to": 3, "place": "dining_car", "when": ["!fact galley_closed"], "do": ["talk", "supper"]},
				],
			},
		],
	}


func test_night_train_crew() -> void:
	var clk := [22.5] # Day 1, 22:30
	var now_fn := func() -> float: return clk[0]
	var state := {}
	var line := Line.new({
		"stops": [
			{
				"id": "midnight_check",
				"open": [22, 4],
				"steps": [
					{
						"id": "meet_steward",
						"done": ["at nadia sleeper_b", "bond nadia 2"],
						"then": ["remember nadia pass_checked true", "feeling nadia trust 2 checked_pass"],
					},
				],
			},
		],
	})
	line.clock = now_fn
	var circle := Regard.circle(_train_rules(), state)
	circle.bind_line(line)
	var sched := Schedule.new(_train_schedule_data())
	sched.bind_line(line)
	line.ask = func(w: PackedStringArray) -> bool: return circle.ask(w) or sched.ask(w)
	line.perform = func(w: PackedStringArray) -> void:
		if not circle.perform(w): sched.perform(w)

	var nadia: Regard = circle.person("nadia")
	var viktor: Regard = circle.person("viktor")
	var ines: Regard = circle.person("ines")

	# 1. Over-midnight shift day matching (4-day cycle).
	check(sched.where("nadia", 22.5).place == "sleeper_b", "Day 1 22:30 Nadia is in sleeper_b")
	check(sched.where("nadia", 25.5).place == "sleeper_b", "Day 2 01:30 (past midnight of Day 1 shift!) Nadia is STILL in sleeper_b")
	check(sched.where("nadia", 28.0).is_empty(), "Day 2 04:00 Nadia is off duty (away=true)")
	check(sched.where("nadia", 46.5).place == "dining_car", "Day 2 22:30 Nadia is on Day 2 shift in dining_car")
	check(sched.where("nadia", 49.5).place == "dining_car", "Day 3 01:30 (past midnight of Day 2 shift) Nadia is in dining_car")
	check(sched.where("nadia", 4.0 * 24.0 + 22.5).place == "sleeper_b", "Day 5 wraps 4-day cycle back to Day 1 sleeper_b")

	# 2. `next_open()` over midnight and across `away` slots.
	var nx := sched.next_open("nadia", 28.5) # Day 2 04:30 -> next shift is Day 2 22:00 (17.5 h away)
	check(nx.place == "dining_car" and is_equal_approx(nx.in_hours, 17.5) and nx.day == 2,
		"next_open skips away slot and finds Day 2 22:00 dining_car: " + str(nx))

	# 3. Hour-based cooldown & hour-based wear recovery.
	var c1: Dictionary = nadia.act("coffee", 1, 0, "espresso", {"hours": 22.5})
	check(c1.gain == 2 and nadia.feeling("trust") == 1, "First espresso gives +2 bond, +1 trust")
	check(nadia.act("coffee", 1, 0, "espresso", {"hours": 24.0}).is_empty(), "cooldown_hours=3.0 blocks after 1.5 h")
	var c2: Dictionary = nadia.act("coffee", 2, 0, "espresso", {"hours": 25.5})
	check(c2.gain == 1 and c2.wear == 1, "After 3.0 h cooldown passes, espresso wears to 50%")
	# After 8.0 more hours (33.5), wear_hours=8.0 recovers count by 1 -> count back to 1 (from 2)!
	var c3: Dictionary = nadia.act("coffee", 2, 0, "espresso", {"hours": 33.5})
	check(c3.wear == 1 and c3.gain == 1, "wear_hours=8.0 recovers one wear step over hours")
	# After 16.0 hours (49.5), wear recovers fully to 0 -> full gain again!
	var c4: Dictionary = nadia.act("coffee", 3, 0, "espresso", {"hours": 49.5})
	check(c4.wear == 0 and c4.gain == 2, "wear_hours recovers fully back to 0")

	# 4. Line integration across midnight.
	clk[0] = 25.0 # Day 2 01:00
	line.tick(0.1)
	check(line.is_stop_done("midnight_check") and nadia.knows("pass_checked"),
		"Over-midnight Line stop completes using Schedule `at` + Regard `bond`")

	# 5. Over-midnight arranged meeting: 23:30 start -> late at 00:15 -> attended late!
	clk[0] = 23.0 # Day 1 23:00
	var meet_at := sched.next_hour(23.5, clk[0])
	check(is_equal_approx(meet_at, 23.5), "next_hour(23.5) from 23:00 is 23.5")
	sched.arrange("ines", "baggage_van", meet_at, {
		"early": 0.25, "grace": 0.5, "late": 1.0,
		"do": ["whisper"],
		"on_late": ["bond ines -1 late_baggage"],
	})
	clk[0] = 24.25 # Day 2 00:15 (0.25 h past grace end 24.0)
	sched.tick()
	check(sched.where("ines").place == "baggage_van" and sched.where("ines").late,
		"Over-midnight meeting is active and marked late at 00:15")
	var late_res := sched.arrive("ines", "baggage_van")
	check(late_res.ok and late_res.status == "late" and is_equal_approx(late_res.late_by, 0.25),
		"Over-midnight late arrival works accurately")
	check(ines.bond() == -1 and ines.last_reason().reason == "late_baggage", "Late over-midnight penalty recorded")

	# 6. Mission claims Viktor mid-meeting -> yields without stand-up, zero bilocation.
	var yielded := []
	var stood := []
	sched.meeting_yielded.connect(func(m: Dictionary, o: String) -> void: yielded.append([m.who, o]))
	sched.meeting_stood_up.connect(func(m: Dictionary) -> void: stood.append(m.who))
	sched.arrange("viktor", "platform_west", 24.5, {
		"early": 0.5, "grace": 0.25, "late": 0.5,
		"on_stood_up": ["bond viktor -3"],
	})
	sched.tick()
	check(sched.where("viktor").place == "platform_west" and sched.who_at("locomotive").is_empty(),
		"Viktor is at platform_west for meeting and NOT in locomotive")
	sched.claim("viktor", "mission:brake_fault")
	check(sched.where("viktor").is_empty() and sched.who_at("platform_west").is_empty(),
		"Claimed Viktor appears nowhere in daily schedule or meetings")
	check(yielded == [["viktor", "mission:brake_fault"]] and stood.is_empty() and viktor.bond() == 0,
		"Mission claim yielded Viktor's meeting with zero stand-up penalty")
	sched.release("viktor", "mission:brake_fault")
	check(sched.where("viktor").place == "locomotive", "Released Viktor returns to locomotive shift")

	# 7. Corridor rumour with `unless` drop condition.
	circle.spread("nadia", "stowed_case", 1.5, {
		"now": clk[0], "to": ["viktor", "ines"],
		"scales": {"suspicion": 2}, "unless": ["fact manifest_signed"],
	})
	# Sign manifest before 1.5 hours pass -> drops rumour before delivery!
	line.set_fact("manifest_signed", true)
	clk[0] += 2.0
	check(circle.advance().is_empty() and not viktor.knows("stowed_case") and viktor.feeling("suspicion") == 0,
		"unless condition dropped pending corridor rumour cleanly")
	# Without manifest_signed, a new rumour delivers after 1.5 h!
	line.set_fact("manifest_signed", false)
	circle.spread("nadia", "loose_seal", 1.5, {
		"now": clk[0], "to": ["viktor"], "scales": {"suspicion": 3},
	})
	clk[0] += 1.5
	check(circle.advance().size() == 1 and viktor.knows("loose_seal") and viktor.feeling("suspicion") == 3,
		"Unconditional corridor rumour reaches Viktor after 1.5 h")


func _run_train_sim(fps: int, save_midway: bool) -> Dictionary:
	var clk := [22.0]
	var now_fn := func() -> float: return clk[0]
	var state := {}
	var line := Line.new({"stops": []})
	line.clock = now_fn
	var circle := Regard.circle(_train_rules(), state)
	circle.bind_line(line)
	var sched := Schedule.new(_train_schedule_data())
	sched.bind_line(line)
	line.ask = func(w: PackedStringArray) -> bool: return circle.ask(w) or sched.ask(w)
	line.perform = func(w: PackedStringArray) -> void:
		if not circle.perform(w): sched.perform(w)

	var counts := {"ready": 0, "late": 0, "stood": 0, "heard": 0}
	var wire := func(c, s) -> void:
		s.meeting_ready.connect(func(_m) -> void: counts.ready += 1)
		s.meeting_late.connect(func(_m) -> void: counts.late += 1)
		s.meeting_stood_up.connect(func(_m) -> void: counts.stood += 1)
		c.heard.connect(func(_w, _e) -> void: counts.heard += 1)
	wire.call(circle, sched)

	sched.tick()
	# Arrange over-midnight meeting at 23:30 (grace 0.5 -> 24:00, late 1.0 -> 25:00)
	sched.arrange("ines", "baggage_van", 23.5, {
		"early": 0.25, "grace": 0.5, "late": 1.0,
		"on_stood_up": ["bond ines -2 missed_midnight"],
	})
	circle.spread("nadia", "ticket_swap", 2.0, {"to": ["viktor"], "scales": {"suspicion": 2}})

	# Run 5 hours across midnight (22:00 -> 27:00 = Day 2 03:00)
	var steps := fps * 100
	var dh := 5.0 / float(steps)
	var saved := false
	for i in steps:
		clk[0] = 22.0 + float(i + 1) * dh
		circle.advance()
		sched.tick()
		if save_midway and not saved and clk[0] >= 23.75:
			saved = true
			var s_state: Dictionary = JSON.parse_string(JSON.stringify(state))
			var s_sched: Dictionary = JSON.parse_string(JSON.stringify(sched.snapshot()))
			line = Line.new({"stops": []})
			line.clock = now_fn
			state = s_state
			circle = Regard.circle(_train_rules(), state)
			circle.bind_line(line)
			sched = Schedule.new(_train_schedule_data())
			sched.bind_line(line)
			sched.restore(s_sched)
			line.ask = func(w: PackedStringArray) -> bool: return circle.ask(w) or sched.ask(w)
			line.perform = func(w: PackedStringArray) -> void:
				if not circle.perform(w): sched.perform(w)
			wire.call(circle, sched)
	return {
		"ines_bond": circle.person("ines").bond(),
		"viktor_susp": circle.person("viktor").feeling("suspicion"),
		"nadia_place": str(sched.where("nadia").get("place", "")),
		"counts": counts,
	}


func test_train_framerate_and_save() -> void:
	var r20 := _run_train_sim(20, false)
	var r60 := _run_train_sim(60, false)
	var r144 := _run_train_sim(144, false)
	var r_save := _run_train_sim(60, true)
	check(r20 == r60 and r60 == r144, "Night train sim identical at 20, 60, and 144 Hz: %s vs %s vs %s" % [str(r20), str(r60), str(r144)])
	check(r_save == r60, "Night train mid-midnight JSON save/restore matches baseline: %s vs %s" % [str(r_save), str(r60)])
	check(r60.ines_bond == -2 and r60.viktor_susp == 2 and r60.nadia_place == "sleeper_b" and r60.counts.stood == 1,
		"Night train sim delivered rumour, stood-up penalty, and kept over-midnight shift")


func test_old_save_compatibility() -> void:
	var appointments := Schedule.new()
	appointments.restore({"meetings": [{"who": "a", "place": "dock", "at": null},
		{"who": "b", "place": "dock", "at": 12.0}]})
	check(appointments.meetings().size() == 1 and appointments.meetings()[0].who == "b",
		"A bad saved appointment time must not lose the following meeting")
	var circle := Regard.circle(_village_rules(), {"pending": [
		{"to": "bren", "key": "damaged", "at": null},
		{"to": "bren", "key": "news", "at": 4.0}]})
	circle.advance(5.0)
	check(circle.person("bren").knows("news") and circle.pending_spread().is_empty(),
		"A damaged rumour cannot block the next one every frame")
	circle.rebind({"people": [], "pending": {}})
	circle.tell("bren", "visited")
	circle.spread("bren", "visited", 1.0, {"to": ["crew"]})
	check(circle.has("bren") and circle.pending_spread().size() == 1,
		"After a partial load the cast can remember new events again")
	# Minimal v1 save containing only bond + chapter + visit + actions (no scales, memories, wear, reasons).
	var legacy: Dictionary = JSON.parse_string('{"bond":3,"chapter":1,"visit":{"day":2,"progress":1},"actions":{"gesture":{"day":2,"progress":1}}}')
	var rules: Dictionary = _village_rules().bren
	var r := Regard.new(rules, legacy)
	check(r.bond() == 3 and r.chapter() == 1, "Legacy save preserves bond and chapter")
	check(r.feeling("trust") == 0 and r.feeling("warmth") == 1, "Legacy save falls back to scale starts")
	check(r.reasons().is_empty() and not r.knows("anything"), "Legacy save handles missing reasons and memories")
	check(r.step_id() == "deckhand", "Legacy save resolves named step from bond")
	var res := r.act("gift", 3, 2, "smoked_eel")
	check(res.gain == 2 and r.bond() == 5 and r.reasons().size() == 2, "Legacy save upgrades cleanly on first action")


# A break ends in the middle of a shift, and a game answers a signal at once.
func test_break_and_answers() -> void:
	var sched := Schedule.new({"ines": [
		{"from": 8, "to": 20, "place": "kiosk"},
		{"from": 12, "to": 13, "away": true, "priority": 1},
	]})
	var nx := sched.next_open("ines", 12.5)
	check(str(nx.get("place", "")) == "kiosk" and is_equal_approx(float(nx.get("at_hours", -1.0)), 13.0),
		"next_open finds the end of a break in a shift: " + str(nx))
	for who in ["a", "b", "c"]: sched.arrange(who, "pier", 10.0, {"now": 1.0, "id": who})
	var came := []
	var answer := func(m: Dictionary): came.append(str(m.id) + ":" + str(sched.arrive(str(m.id), "", 10.0).status))
	sched.meeting_ready.connect(answer)
	sched.tick(10.0)
	sched.meeting_ready.disconnect(answer)
	check(came == ["a:on_time", "b:on_time", "c:on_time"] and sched.meetings().is_empty(),
		"a game may arrive, cancel or arrange inside a signal: " + str(came))
