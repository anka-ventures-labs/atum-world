extends SceneTree
## Headless tests for addons/anka_world/journey/trip.gd:
## 1. Coastal EV ruleset (USD, food/water/comfort/energy/battery): exact clock scaling, drain rates,
##    speed penalty, road pay, consumables/caffeine, hotel sleep + breakfast, charging curve, empty-battery rescue,
##    edge-triggered low notices, and snapshot/restore.
## 2. Second completely invented ruleset (Hokkaido winter drive in JPY with warmth/hydration/stamina and fuel):
##    proves zero regional or need-name hardcoding.
## 3. Assisted 100 km simulation without a window starting from a low battery (12%):
##    stops at least once and arrives with every need and battery above zero.

const Trip := preload("res://addons/anka_world/journey/trip.gd")

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good:
		return
	ok = false
	push_error("TRIP TEST FAIL: " + what)


func _initialize() -> void:
	test_money()
	test_packed_meals()
	test_coastal_ev()
	test_leaving_charger()
	test_invented_winter_trip()
	test_100km_low_battery_assisted()
	if ok:
		print("ANKA TRIP OK, %d checks" % checks)
	quit(0 if ok else 1)


func test_money() -> void:
	var t := Trip.new({"currency": {"symbol": "₫", "minor_unit": 1, "decimals": 0, "suffix": true, "group": "."}})
	var cases := {0: "0 ₫", 500: "500 ₫", 500000: "500.000 ₫", 1250000: "1.250.000 ₫", -25000: "-25.000 ₫"}
	for amount in cases:
		check(t.format_money(amount) == cases[amount], "grouped suffix %d" % amount)
	t.rules.currency.group = ""
	check(t.format_money(-1250000) == "-1250000₫", "empty separator keeps legacy suffix")
	t.configure({})
	check(t.format_money(-150000005) == "-$1500000.05", "default ungrouped")
	t.rules.currency.group = ","
	check(t.format_money(-150000005) == "-$1,500,000.05", "group only the whole part")


func test_coastal_ev() -> void:
	var t := Trip.new()
	check(absf(t.hour - 8.1) < 1e-5 and t.clock_text() == "8:06 AM", "Default clock starts at 8:06 AM")
	check(t.format_money(5000) == "$50.00" and t.format_money(-225) == "-$2.25", "USD formatting")
	check(absf(t.route_clock(0.0) - 1.0) < 1e-5 and absf(t.route_clock(3.0) - 1.0) < 1e-5, "routeClock is 1.0 up to 3 m/s")
	check(absf(t.route_clock(14.0) - 0.2) < 1e-5 and absf(t.route_clock(35.0) - 0.2) < 1e-5, "routeClock floors at 0.2 at 14+ m/s")
	check(t.route_clock(8.5) > 0.55 and t.route_clock(8.5) < 0.65, "routeClock midpoint smoothstep")

	# 180 s at speed 0 (clock_scale 1.0) = exactly 1.0 game hour, exact drain rates.
	t.step(180.0, 0.0, false, 1.0, false, 0.0)
	check(absf(t.hour - 9.1) < 1e-4, "180 s at 1x advances 1 game hour (got %.4f)" % t.hour)
	check(absf(t.need_value("food") - (78.0 - 180.0 / 14.4)) < 1e-3, "Food drain matches 180/14.4")
	check(absf(t.need_value("water") - (68.0 - 180.0 / 8.1)) < 1e-3, "Water drain matches 180/8.1")
	check(absf(t.need_value("comfort") - (90.0 - 180.0 / 10.8)) < 1e-3, "Comfort drain matches 180/10.8")
	check(absf(t.need_value("energy") - (95.0 - 180.0 / 28.8)) < 1e-3, "Energy drain matches 180/28.8")
	check(absf(t.power - 78.0) < 1e-4, "Stationary car drains zero battery")

	# Highway driving at 20 m/s for 900 s (18 km): clock scales by 0.2 (1.0 h), battery & mileage are UNSCALED, road pay hits once (16,093.44 m -> +600 cents).
	t.reset()
	var res := t.step(900.0, 20.0, false, 1.0, true)
	check(absf(t.hour - 9.1) < 1e-4, "900 s highway at 20 m/s advances 1 game hour (0.2x scale)")
	check(absf(t.distance_m - 18000.0) < 1e-3, "Distance is unscaled (18,000 m)")
	check(res.road_pay == 600 and t.cash == 5600 and t.road_pay_earned == 600, "10-mile road pay credits $6.00 once")
	var expected_batt := 78.0 - (18000.0 * 100.0 / 492459.264)
	check(absf(t.power - expected_batt) < 1e-3, "Battery drain uses unscaled distance (got %.3f, expected %.3f)" % [t.power, expected_batt])

	# High-speed penalty above 30 m/s (40 m/s -> factor 1.18).
	t.reset()
	t.step(100.0, 40.0, false, 1.0, true)
	var fast_batt := 78.0 - (4000.0 * 100.0 / 492459.264) * (1.0 + 10.0 * 0.018)
	check(absf(t.power - fast_batt) < 1e-3, "High-speed battery penalty matches 1 + (v - 30) * 0.018")

	# Walking & running exertion multipliers.
	t.reset()
	t.step(10.0, 3.2, true, 1.0, false)
	check(absf(t.need_value("energy") - (95.0 - 10.0 * 2.3 / 28.8)) < 1e-3, "Running energy load is 2.3")
	check(absf(t.need_value("food") - (78.0 - 10.0 * 1.3 / 14.4)) < 1e-3, "Walking food exertion is 1.3")

	# Consumables: Bubuey's breakfast (coffee + meal) restores exact old-game amounts + caffeine.
	t.reset()
	t.set_need("food", 20.0)
	t.set_need("water", 40.0)
	t.set_need("comfort", 80.0)
	t.set_need("energy", 70.0)
	var applied := t.apply_order([{"item": "coffee"}, {"item": "meal"}])
	check(applied == 2, "Applied coffee + meal")
	check(absf(t.need_value("food") - 92.0) < 1e-3, "Meal restores +72 food (3 bites x 24)")
	check(absf(t.need_value("water") - 58.0) < 1e-3, "Coffee restores +18 water (3 sips x 6)")
	check(absf(t.need_value("comfort") - 67.0) < 1e-2, "Coffee costs -13 comfort")
	check(absf(t.need_value("energy") - 88.0) < 1e-3 and absf(t.caffeine - 18.0) < 1e-3, "Coffee adds +18 caffeine boost to energy")

	# Caffeine decay subtracts from both caffeine and energy.
	t.step(24.0, 0.0, false, 1.0, false, 0.0)
	check(absf(t.caffeine - 17.0) < 1e-3, "Caffeine decays 1 pt per 24 scaled s")
	check(t.need_value("energy") < 86.2, "Caffeine crash reduces energy alongside fatigue")

	# Hotel sleep with morning breakfast clears caffeine debt and restores food/water/comfort/energy.
	t.hour = 23.0
	t.day = 1
	t.set_need("food", 40.0)
	t.set_need("water", 40.0)
	t.set_need("comfort", 50.0)
	t.set_need("energy", 30.0)
	t.caffeine = 10.0
	check(absf(t.sleep_length() - 8.0) < 1e-3 and t.room_rate(8.0) == 5400, "Night sleep defaults to 8h at $54")
	var slept := t.sleep(8.0, true, true)
	check(slept.breakfast_served and t.day == 2 and absf(t.hour - 7.0) < 1e-3, "Overnight sleep wraps day to 7 AM with breakfast")
	check(t.caffeine == 0.0 and absf(t.need_value("energy") - 100.0) < 1e-3 and absf(t.need_value("comfort") - 100.0) < 1e-3, "Hotel sleep restores energy and comfort")
	check(absf(t.need_value("food") - 100.0) < 1e-3 and absf(t.need_value("water") - 100.0) < 1e-3, "Morning hotel breakfast restores food and water")

	# Charging curve + completion notice + empty-battery rescue (never stranded).
	t.reset()
	t.set_need("battery", 20.0)
	var ch := t.start_charge()
	check(ch.ok and ch.charging and absf(ch.duration - ceilf(3.0 + 80.0 * 0.36)) < 1e-3, "EV charge duration matches ceil(3 + (100-from)*0.36)")
	var mid := t.step(ch.duration * 0.5, 0.0, false, 1.0, false, 0.0)
	check(t.power > 65.0 and t.power < 75.0 and not mid.charge_done, "Charging follows concave 1.43 power curve")
	var fin := t.step(ch.duration * 0.5 + 0.1, 0.0, false, 1.0, false, 0.0)
	check(fin.charge_done and absf(t.power - 100.0) < 1e-3 and fin.notices.has("Charging complete · 100%"), "Charging finishes at 100% with notice")

	# Edge-triggered low notice fires once and does not spam.
	t.reset()
	t.set_need("water", 20.5)
	var n1 := t.step(10.0, 0.0, false, 1.0, false, 0.0)
	var n2 := t.step(10.0, 0.0, false, 1.0, false, 0.0)
	check(n1.notices.has("Time for a water stop"), "Low water notice fires when crossing below 20")
	check(not n2.notices.has("Time for a water stop"), "Low water notice does not repeat on next step")

	# Empty battery rescue gives 8% and +0.5 h for free.
	t.set_need("battery", 0.0)
	var h_before := t.hour
	var cash_before := t.cash
	var resc := t.rescue_power()
	check(resc.ok and absf(t.power - 8.0) < 1e-3 and absf(t.hour - (h_before + 0.5)) < 1e-3 and t.cash == cash_before, "Roadside rescue gives 8% battery and +0.5 h free")

	# Point F: urgent_needs() returns all needs below service_at ordered by urgency so autopilot can fall through.
	t.set_need("battery", 80.0)
	t.set_need("energy", 10.0) # 10 / 34 = 0.294 (most urgent)
	t.set_need("food", 14.0)   # 14 / 22 = 0.636 (second urgent)
	t.set_need("water", 90.0)
	t.set_need("comfort", 90.0)
	check(t.has_method("urgent_needs"), "Point F: Trip must provide urgent_needs()")
	if t.has_method("urgent_needs"):
		var ordered: Array = t.call("urgent_needs")
		check(ordered == ["energy", "food"], "Point F: urgent_needs ordered most urgent first (got %s)" % [ordered])
		t.set_need("battery", 15.0)
		var ordered_p: Array = t.call("urgent_needs")
		check(ordered_p == ["battery", "energy", "food"], "Point F: urgent_needs puts low power first then remaining needs (got %s)" % [ordered_p])

	# Snapshot & restore round-trip.
	var snap := t.snapshot()
	var t2 := Trip.new()
	t2.restore(snap)
	check(absf(t2.hour - t.hour) < 1e-4 and t2.day == t.day and t2.cash == t.cash and absf(t2.power - t.power) < 1e-4 and absf(t2.need_value("water") - t.need_value("water")) < 1e-4, "Snapshot and restore round-trip")


func test_leaving_charger() -> void:
	var t := Trip.new()
	t.hour = 23.9
	var duration := float(t.start_charge().duration)
	t.step(0.0, 24.0)
	check(t.is_charging() and t.distance_m == 0.0, "A zero frame leaves the plug alone")
	t.step(180.0, 0.0)
	check(t.day == 2 and absf(t.hour - (0.9 + duration / 60.0)) < 1e-6, "Only time connected accelerates the clock across midnight")
	t.reset()
	t.distance_m = 16093.44 - 50.0
	t.start_charge()
	t.step(1.0, 0.0)
	var saved := t.snapshot()
	var from := t.power
	var before := t.hour
	var leg := t.simulate_leg(100.0, 20.0)
	check(not t.is_charging() and is_equal_approx(t.distance_m, saved.distance_m + leg.distance_m) and leg.road_pay == 600, "A departure counts the entire leg and credits the crossed pay boundary")
	check(t.power < from and is_equal_approx(t.hour, before + 1.0 / 180.0), "A departure cannot charge on the way")
	t.restore(saved)
	t.step(1.0, 1.4, true)
	check(t.is_charging() and t.power > from, "Walking away leaves the parked car charging")
	t.step(1.0, 0.2, false, 1.0, false, 0.2)
	check(not t.is_charging() and is_equal_approx(t.distance_m, saved.distance_m + 0.2), "Slow rolling counts after restoring a charge")


func test_invented_winter_trip() -> void:
	# Completely different region, currency (JPY, 0 decimals), 24h clock, fuel tank, and custom needs (warmth/hydration/stamina).
	var hokkaido := {
		"currency": {"symbol": "¥", "minor_unit": 1, "decimals": 0, "suffix": false},
		"clock": {"start_hour": 16.5, "seconds_per_hour": 120.0, "use_12h": false, "highway_min_scale": 0.25},
		"wallet": {"start": 12000, "road_pay_every_m": 10000.0, "road_pay_amount": 500},
		"power": {
			"id": "fuel",
			"electric": false,
			"start": 60.0,
			"range_m": 600000.0,
			"speed_penalty_from": 25.0,
			"speed_penalty_rate": 0.02,
			"low_at": 15.0,
			"service_at": 20.0,
			"low_notice": "Low fuel · Find a petrol stand",
			"empty_notice": "Out of fuel · Call road patrol",
			"fuel_hours": 0.1,
			"rescue_level": 10.0,
			"rescue_hours": 0.4,
		},
		"caffeine": {"need": "stamina", "step": 8.0, "cap": 16.0, "decay_s": 20.0},
		"rest": {"restroom_need": "warmth", "restroom_hours": 0.15, "short_hours": 1.5, "long_hours": 7.0, "short_price": 2500, "long_price": 8800},
		"needs": [
			{"id": "warmth", "start": 80.0, "drain_s": 10.0, "drive_mult": 0.5, "walk_mult": 2.0, "low_at": 25.0, "service_at": 30.0, "low_notice": "Getting cold · Warm up inside", "hotel_to": 100.0},
			{"id": "hydration", "start": 75.0, "drain_s": 12.0, "drive_mult": 1.0, "walk_mult": 1.4, "low_at": 20.0, "service_at": 28.0, "low_notice": "Time for hot tea", "sleep_per_h": -1.5, "breakfast_to": 100.0},
			{"id": "stamina", "start": 90.0, "drain_s": 20.0, "drive_mult": 1.0, "idle_mult": 0.6, "walk_speed": 0.4, "walk_mult": 1.5, "run_speed": 2.5, "run_mult": 2.8, "caffeine_affected": true, "low_at": 20.0, "service_at": 30.0, "low_notice": "Stamina low", "sleep_per_h": 14.0, "hotel_per_h": 18.0},
		],
		"items": {
			"ramen": {"name": "Miso ramen", "price": 950, "portions": 1, "per_portion": {"warmth": 40.0, "hydration": 20.0}},
			"tea": {"name": "Hot green tea", "price": 180, "portions": 2, "per_portion": {"warmth": 12.0, "hydration": 18.0}, "caffeine": true},
		},
	}
	var t := Trip.new(hokkaido)
	check(t.clock_text() == "16:30", "24h clock formatting in second trip")
	check(t.format_money(12000) == "¥12000", "JPY zero-decimal formatting")
	check(t.needs.keys().size() == 3 and t.needs.has("warmth") and not t.needs.has("food"), "Custom need IDs replace defaults")
	var step_res := t.step(1000.0, 20.0, false, 1.0, true)
	check(step_res.road_pay == 1000 and t.cash == 13000, "20 km at ¥500/10 km pays ¥1000")
	check(absf(t.power - (60.0 - 20000.0 * 100.0 / 600000.0)) < 1e-3, "Fuel tank drains against 600 km range")
	var refuel := t.start_charge()
	check(refuel.ok and not refuel.charging and absf(t.power - 100.0) < 1e-3, "Non-electric vehicle refuels immediately")
	t.set_need("warmth", 26.0)
	var cold := t.step(20.0, 1.5, true, 1.0, false)
	check(cold.notices.has("Getting cold · Warm up inside"), "Custom low-need notice fires for warmth")
	t.consume("ramen")
	check(t.need_value("warmth") > 60.0, "Custom item restores warmth")


func test_100km_low_battery_assisted() -> void:
	# 100 km assisted drive without a window starting from a low battery (12%, ~59 km range).
	# Service plazas every 40 km: must stop at least once and arrive with every need and battery > 0.
	var t := Trip.new()
	t.set_need("battery", 12.0)
	t.set_need("food", 42.0)
	t.set_need("water", 38.0)
	t.set_need("comfort", 45.0)
	t.set_need("energy", 60.0)
	var sim := t.simulate_leg(100000.0, 24.0, {
		"dt": 1.0,
		"on_highway": true,
		"service_every_m": 40000.0,
		"rescue_if_empty": true,
	})
	check(absf(sim.distance_m - 100000.0) < 1.0, "Simulated full 100 km (%.1f m)" % sim.distance_m)
	check(sim.stops.size() >= 1, "Assisted 100 km from 12%% battery made at least one stop (%d stops)" % sim.stops.size())
	var charged := false
	for s in sim.stops:
		if s.actions.has("battery"):
			charged = true
	check(charged, "At least one stop recharged the battery")
	check(t.power > 0.0, "Arrived with battery > 0 (%.1f pct)" % t.power)
	for g in t.gauges():
		check(float(g.value) > 0.0, "Arrived with %s > 0 (%.1f)" % [g.id, float(g.value)])
	check(sim.road_pay == 3600, "100 km (62.1 mi = 6 x 10 mi) earned $36.00 road pay (got %d)" % sim.road_pay)

	# A road that is skipped had its stops, too: what was low is lifted, what was better stays, and no money changes hands.
	var after := Trip.new()
	after.simulate_leg(700000.0, 24.0, {"on_highway": true})
	check(after.power <= 0.0, "700 km without a stop empties the battery")
	after.set_need("food", 80.0)
	var purse := after.cash
	after.raise_to({"battery": 60, "food": 55, "water": 55, "nothing": 50})
	check(is_equal_approx(after.power, 60.0) and is_equal_approx(after.need_value("water"), 55.0), "raise_to lifts what lies below")
	check(is_equal_approx(after.need_value("food"), 80.0) and after.cash == purse, "and leaves the rest and the purse alone")
	check(after.collect_low_notices().size() == 0 or after.need_value("energy") < 20.0, "nothing lifted is called low")


func test_packed_meals() -> void:
	var t = Trip.new()
	if not t.has_method("pack_order"):
		check(false, "No way to receive a meal for later")
		return
	t.needs.food = 10.0
	t.needs.water = 20.0
	var old: Dictionary = t.snapshot()
	var packed: Array = [{"item": "meal", "name": "Country roll"}, {"item": "coffee", "name": "Short black"}]
	check(t.pack_order(packed, "market") == 2, "Two menu selections packed")
	check(t.needs.food == 10 and t.needs.water == 20 and t.caffeine == 0, "A purchase is not a bite")
	check(t.serving("sip").name == "Short black" and t.serving("eat").remaining == 3, "The menu name and portions travel")
	var detached: Dictionary = t.serving("sip")
	detached.remaining = 0
	check(t.take_portion("sip").remaining == 2 and t.needs.water == 26, "A sip at the counter")
	check(t.take_portion("eat").remaining == 2 and t.needs.food == 34, "First bite")
	var saved: Dictionary = t.snapshot()
	t.take_portion("eat")
	t.take_portion("eat")
	check(t.take_portion("eat").is_empty() and t.needs.food == 82, "A finished meal gives no more")
	t.restore(JSON.parse_string(JSON.stringify(saved)))
	check(t.serving("eat").remaining == 2 and t.serving("sip").source == "market", "A sealed snapshot after a bite and a sip")
	t.pack_order(["water"], "well")
	check(t.serving("sip").kind == "water", "A fresh drink goes in front")
	for i in 4: t.take_portion("sip")
	check(t.serving("sip").remaining == 2 and t.serving("sip").kind == "coffee", "The first drink was not lost")
	old.erase("provisions")
	t.restore(old)
	check(t.serving("sip").is_empty() and t.serving("eat").is_empty(), "No second meal on importing a paid receipt")
	var snow = Trip.new({"needs": [{"id": "heat", "start": 30.0}], "items": {
		"broth": {"name": "Leek", "action": "ladle", "portions": 2, "per_portion": {"heat": 8.0}}}})
	check(snow.pack_order(["unknown", "broth"], "winter") == 1, "An unrelated set of provisions")
	snow.take_portion("ladle")
	check(snow.needs.heat == 38.0 and snow.serving("ladle").remaining == 1, "One spoon for warmth")
	snow.restore({"provisions": ["bad", {}, {"kind": "other"}, {"kind": "broth", "remaining": -1}, {"kind": "broth", "remaining": 90}]})
	check(snow.serving("ladle").remaining == 2, "Restore bounds portions to the current recipe")
	snow.reset()
	check(snow.serving("ladle").is_empty(), "Starting over clears the pack")
