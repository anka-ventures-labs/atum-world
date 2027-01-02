extends SceneTree

const Pursuit := preload("res://addons/anka_world/stealth/pursuit.gd")
const Rest := preload("res://addons/anka_world/journey/rest.gd")
const Regard := preload("res://addons/anka_world/regard/regard.gd")

var failed := 0


func check(ok: bool, what: String) -> void:
	if ok: return
	failed += 1
	push_error(what)


func pursuit() -> void:
	var rules := {"cooling": {"hidden": 2, "sheltered": 4},
		"wanted_seconds": 3, "wanted_from": 2, "remember_seconds": 8,
		"weights": {"wanted": 0.9, "recognised": 0.5, "rush": 0.2, "alarm": 1}}
	var search := Pursuit.new(rules)
	search.alert(4, 16, "red", 1)
	check(not search.wanted("red"), "early chapters allow recognition only")
	search.alert(4, 16, "red", 2)
	search.tick(20, true, "red", "sheltered")
	check(search.level() == 4 and search.wanted("red"), "sighting defeats shelter")
	check(not search.wanted("grey"), "new outfit")
	search.tick(2, false, "grey", "hidden")
	check(search.level() == 3 and not search.wanted("red"), "one star gone and warrant expired")
	var report := search.evaluate("red", ["rush", "rush"])
	check(is_equal_approx(report.score, 0.6) and report.reason == "recognised", "independent reasons, counted once")
	search.tick(1, false, "grey", "sheltered")
	check(search.level() == 2 and search.evaluate("red", []).score == 0.0, "descriptions expire")
	check(not search.recognised("red") and not search.recognised("grey"), "nobody is remembered")
	search.tick(5, false, "grey")
	check(search.level() == 1, "last star")
	search.tick(3, false, "grey")
	check(search.level() == 0, "clear")
	search.alert(3, 9, "red", 2)
	search.capture()
	check(search.level() == 0 and search.evaluate("red", []).score == 0.0, "capture clears memory")
	search.alert(3, 9, "blue", 1)
	search.tick(1, false)
	search.alert(3, 9, "red", 2)
	search.tick(1, false)
	var saved := search.state()
	var copy := Pursuit.new(rules)
	copy.restore(JSON.parse_string(JSON.stringify(saved)))
	check(copy.level() == 3 and copy.wanted("red") and not copy.wanted("blue"), "restored active warrant")
	check(copy.state().left == 8 and copy.evaluate("blue", []).reason == "recognised", "earlier description retained")
	for i in 8:
		search.tick(1, false)
		copy.tick(1, false)
		check(copy.state() == search.state() and copy.level() == search.level(), "matching countdown %s" % i)
		check(copy.wanted("red") == (i == 0), "warrant expired on schedule")
		check((copy.evaluate("blue", []).score > 0) == (i < 5), "old outfit expiry")
		check(copy.recognised("blue") == (i < 5), "the same memory, asked directly")
	check(copy.level() == 0 and saved.described.red == 7, "clear, no snapshot alias")
	copy.restore(saved)
	copy.tick(1, false)
	check(saved.described.red == 7, "restore does not share timers")
	copy.restore({"left": 3, "peak": 2})
	check(copy.level() == 0 and not copy.wanted("red"), "missing duration safe")
	# A save from a higher limit must not give a game a level it cannot handle.
	var high := {"left": 9, "duration": 9, "peak": 4}
	var limited := Pursuit.new({"max_stars": 3})
	limited.restore(high)
	check(limited.level() == 3 and limited.state().peak == 3, "restored search obeys the configured limit")
	copy.restore(high)
	check(copy.level() == 4, "an uncapped search keeps all its stars")
	# 3 * t / t can come out a hair above 3. Every tenth of a second up to five minutes.
	var over := 0
	var crept := 0
	for tenths in range(1, 3001):
		var hunt := Pursuit.new(rules)
		hunt.alert(3, tenths / 10.0)
		if hunt.level() != 3: over += 1
		hunt.alert(1, tenths / 10.0)
		if hunt.state().peak != 3: crept += 1
	check(over == 0, "%s of 3000 searches show a star nobody gave" % over)
	check(crept == 0, "%s of 3000 searches keep that star after a second alert" % crept)
	copy.restore({})
	check(copy.state() == Pursuit.new(rules).state(), "empty save clears previous search")
	# A sensor scores overlapping equipment faults without a disguise or story.
	var sensor := Pursuit.new({"weights": {"hot": 0.25, "loud": 0.6}})
	check(is_equal_approx(sensor.evaluate("", ["hot", "loud"]).score, 0.7), "sensor fusion")
	sensor.alert(1, 2)
	sensor.tick(1, false)
	sensor.alert(1, 2)
	sensor.tick(1.5, false)
	check(sensor.level() == 1, "another signal extends the alarm")


func rest() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 507
	var bag := {"token": 12, "bread": 3, "key": 1, "tool": 2}
	var curve := [[10, 0.3], [25, 0.6]]
	check(Rest.stamina_rate(9, curve) == 0.3 and Rest.stamina_rate(10, curve) == 0.6 and Rest.stamina_rate(40, curve) == 1.0, "fatigue thresholds")
	var tea := {"cost": {"token": 1}, "energy": 35}
	var meal := {"cost": {"bread": 1}, "energy": 15, "health": 10}
	var inn := {"cost": {"token": 15}, "hours": 8, "energy": 100}
	var before := bag.duplicate()
	check(Rest.apply(inn, 10, bag, rng).is_empty() and bag == before, "cannot pay")
	check(Rest.apply(tea, 10, bag, rng).energy == 45 and bag.token == 11, "drink")
	check(Rest.apply(meal, 95, bag, rng).health == 10 and bag.bread == 2, "meal")
	bag.token = 16
	check(Rest.apply(inn, 0, bag, rng).hours == 8 and bag.token == 1, "paid bed")
	check(Rest.apply({"hours": 4, "energy": 100}, 12, bag, rng).energy == 100, "safe room")
	var hide := {"hours": 3, "energy": 40, "cap": 80, "requires": "safe"}
	check(Rest.apply(hide, 50, bag, rng).is_empty(), "hiding under pursuit")
	check(Rest.apply(hide, 50, bag, rng, ["safe"]).energy == 80, "hiding cap")
	var street := {"hours": 4, "energy": 30, "cap": 70, "loot": ["key", "bread", "bread"], "draws": 2,
		"levy": {"item": "token", "fraction": 0.25, "limit": 3}}
	bag.token = 20
	var result := Rest.apply(street, 90, bag, rng, [], ["key"])
	check(result.energy == 90 and result.lost == {"token": 3, "bread": 1}, "partial rest never reduces energy")
	check(bag == {"token": 17, "bread": 1, "key": 1, "tool": 2}, "protected and unlisted items")
	# A work shift charges a battery from a finite supply.
	var pack := {"cell": 2}
	check(Rest.apply({"cost": {"cell": 2}, "energy": 12, "cap": 16}, 9, pack, rng).energy == 16 and pack.cell == 0, "recharge")
	check(Rest.stamina_rate(8, [[12, 0.75]]) == 0.75, "different scale")


func regard() -> void:
	var rules: Dictionary = JSON.parse_string('{"min":-3,"max":9,"caps":[1,4,9],"chapters":["met","helped"],"actions":{"chat":{"gain":1,"group":"gesture","progress":true},"flirt":{"gain":2,"group":"gesture","progress":true,"tiers":[[0,"smile"],[3,"dance"]]},"gift":{"items":{"pear":3},"group":"gesture","progress":true},"perk":{"from":4,"days":1},"sorry":{"through":-1,"gain":2,"days":1}}}')
	var state := {}
	var friend := Regard.new(rules, state)
	check(friend.act("chat", 1, 0).bond == 1, "chat")
	check(friend.act("flirt", 2, 0).is_empty(), "more than time")
	check(friend.act("gift", 1, 1, "pear").is_empty(), "more than progress")
	check(friend.act("gift", 2, 1, "twig").is_empty(), "unlisted gift")
	check(friend.act("gift", 2, 1, "pear").bond == 1 and state.bond == 4, "stored bond above cap")
	check(friend.act("perk", 2, 1).is_empty(), "cap gates perk")
	check(not friend.visit("helped", 2, 1) and friend.visit("met", 2, 1), "ordered visits")
	check(not friend.visit("helped", 2, 2) and not friend.visit("helped", 3, 1), "pace visits")
	check(friend.act("perk", 2, 1).bond == 4 and friend.act("perk", 2, 1).is_empty(), "daily perk")
	check(friend.act("flirt", 3, 2).tier == "dance", "chapter selects tier")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(state))
	var back := Regard.new(rules, saved)
	check(back.visit("helped", 3, 2) and back.bond() == 6, "restore and unlock stored bond")
	back.move(-99)
	check(back.act("sorry", 4, 3).bond == -1 and back.act("sorry", 4, 3).is_empty(), "forgiveness is paced")
	check(back.act("sorry", 5, 3).bond == 1 and back.act("flirt", 5, 3).tier == "smile", "early tier")
	# An organisation grants clearance repeatedly, with no personal visits.
	var club := Regard.new({"min": 0, "max": 2, "actions": {"train": {"gain": 1}, "enter": {"from": 2}}}, {})
	check(club.act("enter", 0, 0).is_empty(), "restricted")
	for i in 3: club.act("train", 0, 0)
	check(club.act("enter", 0, 0).bond == 2, "clearance and clamp")


func _initialize() -> void:
	pursuit()
	rest()
	regard()
	if not failed: print("ANKA GAMEPLAY OK")
	quit(int(failed > 0))
