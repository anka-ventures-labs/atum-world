extends "res://tests/anka_screens.gd"
# The journal of a story game in two invented games, by synthetic keys, mouse, fingers and gamepad.
#   godot --headless --path . --script tests/anka_journal.gd                       checks. Add the name of a game or a part, such as `desert many`, for only that
#   godot --path . --script tests/anka_journal.gd -- --pictures FOLDER [--only desert-people] [--at phone]   every section in both looks at five sizes, to be looked at

const Books := preload("res://tests/anka_journal_games.gd")
const Journal := preload("res://addons/anka_world/interface/journal.gd")

# size, what a notch takes
const SCREENS := {"720p": [Vector2i(1280, 720), Vector4.ZERO], "1080p": [Vector2i(1920, 1080), Vector4.ZERO], "phone": [Vector2i(844, 390), NOTCH], "upright": [Vector2i(390, 844), Vector4(0, 47, 0, 34)], "tablet": [Vector2i(1180, 820), Vector4(0, 24, 0, 20)],
	"small": [Vector2i(195, 422), Vector4.ZERO]}

var cut := Vector4.ZERO


func run(args: PackedStringArray) -> void:
	if "--pictures" in args:
		await pictures(args[args.find("--pictures") + 1], args[args.find("--only") + 1] if "--only" in args else "", args[args.find("--at") + 1] if "--at" in args else "")
		print("%d pictures drawn, %d of them bad" % [did, failed])
		quit(mini(failed, 1))
		return
	root.size = Vector2i(1280, 720)
	var loose := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for which in Books.LANGUAGE:
		if which not in args and Books.LANGUAGE.keys().any(func(one): return one in args): continue
		var parts := {"own_lists": own_lists, "spoilers": spoilers, "marks": marks, "hands": hands, "chart": chart, "many": many, "all_sizes": all_sizes, "costs": costs}
		for part in parts:
			if part not in args and parts.keys().any(func(one): return one in args): continue
			stage = Control.new()
			root.add_child(stage)
			stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			hud = Button.new()
			hud.size = Vector2(200, 50)
			stage.add_child(hud)
			await frames()
			hud.grab_focus()
			var began := Time.get_ticks_msec()
			await parts[part].call(which)
			if args: print("  %s %s: %d ms" % [which, part, Time.get_ticks_msec() - began])
			check(not paused and not Screen.any_open(), "%s %s: something is still open or held at the end" % [which, part])
			stage.queue_free()
			await frames()
	var left := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) - loose
	check(left <= 0, "%d nodes are left over that nobody frees" % left)
	if failed == 0: print("ANKA JOURNAL OK: %d checks" % did)
	quit(mini(failed, 1))


func book(game) -> Journal:
	var out: Journal = game.journal()
	stage.add_child(out)
	return out


# Everything that can be read in it, by going through it. Of a section with hundreds, which differ only in their number, about a dozen. What was seen before is put back.
func all_of(one: Journal) -> String:
	var kept := one.snapshot()
	var was := one.is_open()
	if not was: one.open()
	var out := PackedStringArray()
	for section in Journal.SECTIONS:
		if not one._has(section): continue
		one.show_section(section)
		out.append(one.text)
		var rows: Array = one._all[section].filter(func(row): return row.has("id"))
		for i in range(0, rows.size(), maxi(1, rows.size() / 12)):
			var row: Dictionary = rows[i]
			one.show_section(section, row.id)
			out.append(one.text)
	one.restore(kept)
	if not was: one.shut()
	return "\n".join(out)


# --- what may be told

func spoilers(which: String) -> void:
	var game := Books.new(which)
	var one := book(game)
	var line = game.line
	var reads := func(key_: String) -> bool: return all_of(one).contains(game.loc.t(key_))
	if which == "desert":
		game.played()
		await frames()
		var told := all_of(one)
		check(not told.contains("SECRET"), which + ": something is told that nobody has met")
		check(one._missions().all(func(row): return row.has("head") or row.steps.all(func(step): return not game.loc.t(step[0].text).contains("SECRET"))), which + ": one of the stages tells what nobody has met")
		check(told.contains("301") and not told.contains("302"), which + ": the stage that goes on")
		# Saved and read again: line.gd then counts every step of what is over as done.
		var kept: Dictionary = JSON.parse_string(JSON.stringify([line.snapshot(), one.snapshot()]))[0]
		line.restore(kept)
		check(line.is_step_done("s5", "after") and not all_of(one).contains("SECRET"), which + ": after a save a way that nobody went is told")
		one.queue_free()
		return
	# Before anything has begun there are no missions, and no tab for them.
	one.open()
	check(one.part("tab.missions") == null and one._section == "people" and one.part("tab.papers") == null, which + ": a section with nothing in it has a tab, at " + one._section)
	one.shut()
	line.tick(0.1)
	check(reads.call("lamp") and reads.call("lamp.oil") and not reads.call("lamp.stairs") and not reads.call("crate"), which + ": the first step alone")
	# A later step done before its turn is told, for the player did it. Its mission goes on with the one that comes first.
	line.complete_step("lamp", "light")
	check(reads.call("lamp.light") and not reads.call("lamp.stairs"), which + ": done out of turn")
	game.happens("oil")
	check(reads.call("lamp.stairs"), which + ": the second step has begun and is not told")
	game.happens("night")
	var lamp: Dictionary = one._missions().filter(func(row): return row.get("id") == "lamp")[0]
	check(line.is_stop_done("lamp") and lamp.state == "done" and lamp.steps.map(func(row): return row[1]) == ["done", "lost", "done"], "%s: a mission with a lost step, %s %s" % [which, lamp.state, lamp.steps.map(func(row): return row[1])])
	# The card that the story has shown can be seen again, and a paper that it has not shown is none.
	check(Journal.found(line).is_empty() and Journal._beats(line, "card", "lamp").size() == 1, which + ": cards and papers of the story")
	var kept := [line.snapshot(), one.snapshot()]
	line.restore(JSON.parse_string(JSON.stringify(kept[0])))
	one.restore(JSON.parse_string(JSON.stringify(kept[1])))
	check(line.is_step_done("lamp", "boat") and not all_of(one).contains("SECRET"), which + ": after a save a way that nobody went is told")
	# A save from before the book, where nobody has heard how it went. The way that is not open is still none.
	one.restore({})
	check(not all_of(one).contains("SECRET") and reads.call("lamp.oil"), which + ": an older save tells a way that nobody went")
	one.restore(kept[1])
	game.happens("asked")
	check(Journal.found(line).map(func(paper): return paper.id) == ["bill"] and reads.call("bill"), which + ": a paper that was shown is not found")
	# Left open, its next step is done by the way. The one after that has not begun for anybody.
	line.leave_open("crate")
	line.tick(0.1)
	check(one._missions().any(func(row): return row.get("id") == "crate" and row.state == "left" and row.steps.size() == 2), which + ": what was left forgot where it was")
	line.complete_step("crate", "open")
	check(not all_of(one).contains(game.loc.t("crate.truth")), which + ": a step that has not begun is told once the mission is left")
	line.revisit("crate")
	# The next stop has begun by then, since line.gd went on to it. The game ends the one before at once.
	check(one._missions().any(func(row): return row.get("id") == "ferry"), which + ": what has begun is told")
	line.complete_stop("crate")
	var crate: Dictionary = one._missions().filter(func(row): return row.get("id") == "crate")[0]
	check(crate.state == "done" and crate.steps.map(func(row): return row[0].id) == ["ask", "open"], "%s: a mission that was ended at once tells %s" % [which, crate.steps.map(func(row): return row[0].id)])
	# Somebody who is known, with a fact that is not yet, and somebody who is not.
	one.people = game.people
	one.show_section("people", "maud")
	one.open("people", "maud")
	check(one.text.contains(game.loc.t("maud.2")) and not one.text.contains("SECRET") and one.part("row.nobody") == null, which + ": a fact or somebody too early")
	line.set_fact("brother")
	one.open("people", "maud")
	await frames()
	check(one.text.contains(game.loc.t("maud.3")), which + ": a fact that is known now is not there")
	one.shut()
	# Conditions and no story to ask are no permission.
	one.line = null
	one.open("people", "maud")
	check(not one.text.contains("SECRET") and one.part("tab.missions") == null, which + ": without a line every condition holds")
	one.shut()
	# A book with nothing in it says so once.
	for section in ["people", "papers", "moves", "lessons"]: one.set(section, [])
	one.map = {}
	one.open("people")
	await frames()
	check(one.text.count(game.loc.t("ui.journal.empty")) == 1 and one._tabs.is_empty(), which + ": an empty book")
	lit(one, which + " empty")
	await key(KEY_ESCAPE)
	given_back(which + " empty")
	one.queue_free()


# A game without a line: its own lists of papers and moves, its own conditions, its own memory of what was looked at.
func own_lists(which: String) -> void:
	var of := which + " own lists"
	var game := Books.new(which)
	var known := {"b": 4, "a": true, "c": false}
	var all := [{"id": "a", "name": "Alpha", "how": "Alpha how", "school": "North", "actions": ["use", "Then left"]}, {"id": "b", "name": "Beta", "how": "Beta how", "school": "South"}, {"id": "c", "name": "Gamma", "how": "Gamma how", "school": "North"}]
	var named := {"title": "name", "text": "how", "group": "school"}
	# In the order in which they were got, with what they had, and the lists of the game as they were.
	var rows := Journal.taken(all, known, named)
	check(rows.map(func(row): return row.id) == ["b", "a"] and rows[1].title == "Alpha" and rows[1].actions.size() == 2 and not all[0].has("title"), of + ": taken %s" % [rows])
	check(Journal.taken(all, ["c", "missing"], {"title": func(row): return row.name + "!"}).map(func(row): return row.title) == ["Gamma!"], of + ": from a list of ids, made by a function")
	var with_all := Journal.taken(all, known, named, "Later")
	check(with_all.map(func(row): return [row.id, row.get("shut", "")]) == [["b", ""], ["a", ""], ["c", "Later"]], of + ": also those not had yet %s" % [with_all])
	var one := Journal.new()
	one.loc = game.loc
	one.keys = game.keys
	stage.add_child(one)
	var truths := ["yes"]
	var looked := {}
	var seen := []
	one.asks = func(when: Array) -> bool: return when.all(func(what): return what in truths)
	one.papers = func() -> Array: return [{"id": "n1", "title": "One", "when": "yes", "pages": [{"fields": [{"label": "Who", "value": "Nobody"}], "text": "First words"}], "new": not looked.has("n1")},
		{"id": "n2", "title": "Two", "when": ["yes", "no"], "pages": [{"text": "SECRET"}]}, {"id": "n3", "title": "Three", "pages": [{"chat": [{"who": "X", "text": "Chat words"}, {"who": "Y", "text": "Second line"}]}], "new": not looked.has("n3")}]
	one.moves = func() -> Array: return Journal.taken(all, known, named, "Later")
	one.seen.connect(func(section: String, id: String) -> void: seen.append([section, id]))
	check(one.news() >= 4, of + ": %d new before it is opened" % one.news())
	one.open("papers", "n1")
	await frames(4)
	check(one._has("papers") and one._has("moves") and not one._has("missions"), of + ": the sections of a game without a line")
	check(one.text.contains("One") and not one.text.contains("SECRET") and not one.text.contains("Two"), of + ": the conditions of the game are not asked")
	check(one.text.contains("Nobody") and one.text.contains("First words"), of + ": a paper of fields says nothing in the book")
	one.show_section("moves", "a")
	await frames(4)
	for words in ["Alpha", "Alpha how", "North", "South", "Gamma", "Later", "Then left"]: check(one.text.containsn(words), "%s: “%s” is not under moves" % [of, words])
	check(one.text.contains(game.keys.cap("use")), of + ": a move without the key for it")
	check(one.text.findn("South") < one.text.findn("North") and one.text.findn("Gamma") > one.text.findn("Beta"), of + ": those of one school are not together")
	check(seen.has(["moves", "a"]) and not seen.has(["moves", "c"]), of + ": the game is not told what was seen %s" % [seen])
	# A paper is told as looked at when it has been held up. Then the game says so itself, and it stays so.
	one.show_section("papers", "n3")
	await frames(3)
	var before := seen.size()
	check(one.part("read") != null, of + ": nothing to read it again with")
	if one.part("read"): one.part("read").grab_focus()
	await key(KEY_ENTER)
	await frames(3)
	check(one.paper.is_open() and one.paper.text.contains("Second line") and not one.paper.coming(), of + ": a chat is not there whole when it is read again")
	one.paper.shut()
	await frames(3)
	check(seen.size() > before and seen.has(["papers", "n3"]), of + ": %s" % [seen])
	for pair in seen: if pair[0] == "papers": looked[pair[1]] = true
	one.shut()
	one.open("papers")
	await frames(3)
	check(not one._shows_new(one._all.papers.filter(func(row): return row.id == "n3")[0], "papers"), of + ": what the game knows to be seen is new")
	one.shut()
	# A tip for hands that hold no keys.
	one.lessons = [{"id": "w", "title": "Walk", "text": "Push the keys", "fingers": "Drag the stick"}]
	one.open("lessons", "w")
	await frames(4)
	check(one.text.contains("Push the keys") and not one.text.contains("Drag the stick"), of + ": a tip for a finger under the keys")
	finger(one.size * 0.5, true)
	await process_frame
	finger(one.size * 0.5, false)
	await frames(4)
	check(one.text.contains("Drag the stick") and not one.text.contains("Push the keys"), of + ": a tip for keys under a finger")
	one.shut()
	one.queue_free()
	await frames()


# --- what is new

func marks(which: String) -> void:
	var game := Books.new(which)
	if which == "desert": game.played()
	else: game.line.tick(0.1)
	var one := book(game)
	var count: int = one.news()
	var whole_: int = {"harbour": 1 + 2 + 2 + 3 + 3, "desert": 301 + 300 + 300 + 300 + 300 + 40}[which]
	check(count == whole_, "%s: %d are new in a new book, and not %d" % [which, count, whole_])
	one.open()
	await frames()
	# What is looked at counts as seen at once, and its mark stays until one goes on.
	var now: String = one._chosen.missions
	var has := func(id: String) -> bool: return one.part("row." + id).find_child("New", true, false) != null
	check(one.news() == count - 1 and has.call(now), "%s: the first is seen and its mark stays, %d" % [which, one.news()])
	one.show_section("people")
	await frames()
	var ids: Array = one._all.people.map(func(row): return row.id)
	check(one._chosen.people == ids[0] and has.call(ids[0]) and has.call(ids[1]), which + ": nobody is marked")
	lit(one, which + " people")
	# The number on a section is that of the marks in its list.
	var number := func() -> String: return one._tabs.people.find_child("New", true, false).get_child(0).text
	check(number.call() == Journal._number(ids.size()), which + ": the number on a section, " + number.call())
	await key(KEY_DOWN)
	await frames()
	check(one._chosen.people == ids[1] and not has.call(ids[0]) and has.call(ids[1]), which + ": a mark that was seen stays, or went too early")
	check(one.news() == count - 3, "%s: three are seen, %d" % [which, count - one.news()])
	await key(KEY_ESCAPE)
	given_back(which + " marks")
	# Through text, as a save goes, into another book.
	var kept: Dictionary = JSON.parse_string(JSON.stringify(one.snapshot()))
	kept.seen.people.gone = 77.0
	kept.seen.songs = {"old": 3}
	var other := book(game)
	other.restore(kept)
	check(other.news() == count - 3, "%s: after a save %d are seen" % [which, count - other.news()])
	check(other.snapshot().seen.people.get("gone") == 77 and other.snapshot().seen.songs == {"old": 3}, which + ": what another version knows is not handed on")
	for junk in [{"seen": 3, "told": []}, {"seen": {"people": []}, "told": {"lamp": 4}}, {"seen": {"people": {ids[0]: "x", 4: null}}}, {7: 7}]:
		other.restore(junk)
		check(other.news() == count, "%s: junk, %d" % [which, other.news()])
	other.restore(kept)
	# More is known about somebody: new again. How they stand to the player is none.
	game.people[0].stands = "other"
	check(other.news() == count - 3, which + ": another standing is news")
	game.people[0].knows.append("x")
	check(other.news() == count - 2, which + ": what is newly known is no news")
	other.open()
	await frames()
	other.show_section("people")
	check(other._chosen.people == ids[0], which + ": does not begin at what is new, at " + other._chosen.people)
	other.shut()
	# Every pin is in sight with the map, so all of them are seen by then, and marked until one leaves.
	var pins: int = other._all.map.size()
	var unseen := other.news()
	other.open("map")
	await frames()
	check(other.news() == unseen - pins and other.part("row." + other._all.map[1].id).find_child("New", true, false) != null, which + ": pins that were seen stay new, or had no mark")
	other.show_section("lessons")
	check(other._tabs.map.find_child("New", true, false) == null, which + ": the map stays marked")
	other.shut()
	# A step further in a mission.
	var before := other.news()
	game.happens("oil" if which == "harbour" else "start 300")
	check(other.news() == before + 1, "%s: a step further is no news, %d and %d" % [which, before, other.news()])
	other.see_all()
	check(other.news() == 0, which + ": all seen")
	other.open("lessons")
	await frames()
	check(other.find_child("New", true, false) == null, which + ": all seen, and something still has a mark")
	other.shut()
	game.loc.set_language("en")
	check(other.news() == 0, which + ": another language makes it new")
	other.queue_free()
	one.queue_free()


# --- hands

func hands(which: String) -> void:
	var game := Books.new(which)
	if which == "desert": game.played()
	else: for what in ["oil", "stairs", "light", "asked"]: game.happens(what)
	var one := book(game)
	one.paper.guard = 0.0
	one.open()
	await frames()
	check(paused and not one._narrow, which + ": the world goes on, or there is no room for two")
	lit(one, which)
	var first_: String = one._chosen.missions
	check(one.focused() == "row." + first_ and one._entry().state == "now", which + ": does not begin with what to do now, at " + one.focused())
	# Keys: down the list, into what is beside it, back, and round the sections.
	await key(KEY_DOWN)
	check(one.focused() != "row." + first_ and one.focused() == "row." + one._chosen.missions, which + ": down, at " + one.focused())
	lit(one, which + " down")
	var at := one.focused()
	await key(KEY_RIGHT)
	check(one.focused() == "card" or one.focused().begins_with("detail") or one._foot.get_child_count() == 0, which + ": right, at " + one.focused())
	if one.focused() != at: await key(KEY_LEFT)
	check(one.focused() == at, which + ": and left again, at " + one.focused())
	var there := Journal.SECTIONS.filter(one._has)
	for i in there.size():
		await key(KEY_PAGEDOWN)
		check(one._section == there[(i + 1) % there.size()], which + ": the next section, at " + one._section)
		lit(one, which + " " + one._section)
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(one._section == there.back(), which + ": back by gamepad, at " + one._section)
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	await frames()
	# A paper, held up by a key and by a gamepad, and the book again where it was.
	one.show_section("papers")
	await frames()
	var read := []
	one.paper.put_away.connect(func(id: String) -> void: read.append(id))
	var row := one.focused()
	await key(KEY_ENTER)
	check(one.paper.is_on_top() and one.text == "", which + ": Enter on a paper")
	await key(KEY_ESCAPE)
	await frames()
	check(read.size() == 1 and "row." + read[0] == row and one.is_on_top() and one.focused() == row, "%s: after the paper %s, at %s" % [which, read, one.focused()])
	await key(KEY_RIGHT)
	if one.focused().begins_with("detail"): await key(KEY_TAB)
	await pad(JOY_BUTTON_A)
	check(one.paper.is_open(), which + ": the button to read, at " + one.focused())
	await pad(JOY_BUTTON_B)
	await frames()
	lit(one, which + " after the paper")
	# The card of a mission that is over.
	if which == "harbour":
		one.show_section("missions", "lamp")
		await frames()
		await click(one.part("card"))
		check(one._card.is_on_top() and one._card.text.contains(game.loc.t("card.note")), which + ": the card again")
		one._card.guard = 0.0
		await key(KEY_ENTER)
		await frames()
		check(one.is_on_top() and one._chosen.missions == "lamp", which + ": after the card")
	# A mouse: over the rows only the light goes along, and a click chooses.
	one.show_section("people")
	await frames()
	var shown_ := one._entry().id as String
	var next: String = one._all.people.filter(func(row_): return row_.id != shown_)[0].id
	move(one.part("row." + next).get_global_rect().get_center())
	await frames()
	check(one.focused() == "row." + next and one._entry().id == shown_, which + ": a mouse on its way changes what is shown")
	lit(one, which + " mouse")
	await click(one.part("row." + next))
	check(one._entry().id == next and one.is_ancestor_of(one._pane), which + ": a click, at " + one._entry().id)
	await click(one.part("tab.lessons"))
	check(one._section == "lessons", which + ": a click on a section")
	# A finger.
	await tap(one.part("tab.people"))
	await frames()
	await tap(one.part("row." + shown_))
	await frames()
	check(one._section == "people" and one._entry().id == shown_, which + ": a finger, at " + str(one._entry().get("id")))
	# Another language and other letters, at the same place.
	game.loc.set_language("en")
	await frames(3)
	check(one._entry().id == shown_ and one.text.contains("People"), which + ": another language")
	game.loc.set_language(Books.LANGUAGE[which])
	await frames(3)
	# The key that opened it, and not its echo.
	var held := key_event(KEY_J, true)
	held.echo = true
	send(held)
	check(one.is_open(), which + ": a key that is held closes what it opened")
	await key(KEY_J)
	check(not one.is_open(), which + ": its own key does not close it")
	given_back(which)
	one.open()
	await pad(JOY_BUTTON_BACK)
	check(not one.is_open(), which + ": its own button does not close it")
	# Where there is room for one thing at a time.
	root.size = SCREENS.upright[0]
	one.open("people")
	await frames(3)
	check(one._narrow and one._detail == null, which + ": a list and more on an upright phone")
	lit(one, which + " upright")
	var news: int = one.news()
	await key(KEY_DOWN)
	await key(KEY_UP)
	check(one.news() == news, which + ": gone past is not seen")
	at = one.focused()
	await key(KEY_ENTER)
	await frames(3)
	check(one._deep and one.text.contains(game.loc.t("ui.journal.known").to_upper()), which + ": into one of them")
	lit(one, which + " upright, one")
	await pad(JOY_BUTTON_B)
	await frames(3)
	check(one.is_open() and not one._deep and one.focused() == at, which + ": back to the list, at " + one.focused())
	lit(one, which + " upright, back")
	await key(KEY_ESCAPE)
	given_back(which + " upright")
	root.size = Vector2i(1280, 720)
	# A game that goes on behind it, and torn out with a paper over it.
	one.holds = false
	one.open("papers")
	check(not paused, which + ": held")
	await key(KEY_ENTER)
	one.queue_free()
	await frames(3)
	given_back(which + " freed")


func chart(which: String) -> void:
	var game := Books.new(which)
	if which == "desert": game.played()
	var one := book(game)
	one.open("map")
	await frames(3)
	lit(one, which + " map")
	var of := one._chart
	var ground: Array = of._meshes
	var at: Vector2 = game.map.at.call().at
	check(of.aside == Vector2.ZERO and (of._view * at).distance_to(of.size * 0.5) < 1.0, which + ": the player is not in the middle")
	check(one.part("row.hide") == null and of.pins.size() == one._all.map.size(), which + ": a pin that is not known")
	# To a pin by the list, back by the button, about by drag, stick and keys, and never off the ground.
	await key(KEY_HOME)
	await key(KEY_DOWN)
	var pin: Dictionary = one._all.map[1].raw
	check((of._view * (pin.at as Vector2)).distance_to(of.size * 0.5) < 1.0, which + ": a pin that was chosen is not in the middle")
	await click(one.part("here"))
	check(of.aside == Vector2.ZERO, which + ": back to the player")
	var middle := one._table.get_global_rect().get_center()
	mouse(middle, true)
	var drag := InputEventMouseMotion.new()
	drag.position = middle - Vector2(40, 0)
	drag.global_position = drag.position
	drag.relative = Vector2(-40, 0)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	send(drag)
	mouse(middle - Vector2(40, 0), false)
	var far := 40.0 / of.zoom / one.unit()
	check(absf(of.aside.x - minf(far, maxf(0.0, of.extent().end.x - at.x))) < 1.0, "%s: a drag, %s and not %.1f" % [which, of.aside, far])
	one._nearer(0.001)
	stick(JOY_AXIS_RIGHT_X, 1.0)
	await wait(0.4)
	stick(JOY_AXIS_RIGHT_X, 0.0)
	check(of.aside.x > far * 0.5, which + ": the stick")
	for i in 40: one._pan(Vector2(9000, 9000))
	check(of.extent().grow(1.0).has_point(at + of.aside), which + ": one can look where there is nothing")
	var zoom: float = of.zoom
	await key(KEY_EQUAL)
	check(of.zoom > zoom, which + ": nearer by key")
	# Two fingers.
	zoom = of.zoom
	finger(middle, true, 0)
	finger(middle + Vector2(50, 0), true, 1)
	var apart_ := InputEventScreenDrag.new()
	apart_.index = 1
	apart_.position = middle + Vector2(100, 0)
	send(apart_)
	for i in 2: finger(middle, false, i)
	check(is_equal_approx(of.zoom, minf(of.nearest, zoom * 2.0)), "%s: two fingers, %.3f from %.3f" % [which, of.zoom, zoom])
	# A press on a pin.
	one._centre()
	await click(one.part("here"))
	var k := of.pins.size() - 1
	one._chart.aside = of.pins[k].at - at
	await click(one._table)
	check(one._chosen.map == one._all.map[k].id, which + ": a press on a pin, at " + str(one._chosen.get("map")))
	# The ground is made once, however often the book is built.
	one.shut()
	one.open("map")
	await frames()
	check(one._chart == of and of._meshes == ground, which + ": the ground is made again")
	# From a mission to its place.
	if which == "desert":
		one.show_section("missions", "s30")
		await frames(3)
		await click(one.part("on_map"))
		await frames()
		check(one._section == "map" and one._chosen.map == "s30" and one.focused() == "row.s30", which + ": from a mission to the map, at " + one.focused())
	one.shut()
	one.queue_free()


# --- three hundred

func many(which: String) -> void:
	if which != "desert": return
	var game := Books.new(which)
	game.played()
	var one := book(game)
	# Every other device builds the list anew.
	var window := func() -> ScrollContainer: return one._list.get_parent()
	for narrow in [false, true]:
		root.size = SCREENS.upright[0] if narrow else Vector2i(1280, 720)
		var of := "%s, %s" % [which, "upright" if narrow else "wide"]
		one.open("people")
		check(one._list.made() <= 40, "%s: %d rows at once" % [of, one._list.made()])
		await frames(3)
		check(one._list.made() <= 40 and one._list.made() >= 4, "%s: %d rows" % [of, one._list.made()])
		await straight(one, of)
		# Keys, one after the other, and to both ends. It opens at the first who is new, which is another one the second time.
		await key(KEY_HOME)
		for i in 45:
			await key(KEY_DOWN)
			if not sight(one, "%s: down %d" % [of, i]): break
		check(one.focused() == "row.r45", of + ": 45 times down, at " + one.focused())
		await key(KEY_END)
		await frames(3)
		check(one.focused() == "row.r299", of + ": the last, at " + one.focused())
		sight(one, of + ": the last")
		await straight(one, of + ", the last")
		await key(KEY_DOWN)
		check(one.is_ancestor_of(root.gui_get_focus_owner()), of + ": beyond the last")
		await key(KEY_HOME)
		await frames(3)
		check(one.focused() == "row.r0", of + ": the first, at " + one.focused())
		sight(one, of + ": the first")
		# A cross that is held goes on by itself.
		var down := pad_event(JOY_BUTTON_DPAD_DOWN, true)
		send(down)
		await wait(1.3)
		# A busy machine draws few pictures in that time, and Godot counts only part of a long one.
		for i in 10:
			if one._list.number(root.gui_get_focus_owner()) >= 4: break
			await wait(0.5)
		send(pad_event(JOY_BUTTON_DPAD_DOWN, false))
		await frames(3)
		var far: int = one._list.number(root.gui_get_focus_owner())
		check(far >= 4, "%s: held, the cross came to %d" % [of, far])
		sight(one, of + ": held")
		# The wheel takes the light along, and what is shown beside the list stays.
		var shown_ = one._chosen.people
		# The first event of a mouse after a gamepad builds it anew.
		move(Vector2(3, 3), Vector2(200, 0))
		await frames(3)
		var over: Vector2 = window.call().get_global_rect().get_center()
		move(over)
		var back := 0
		var last_: int = window.call().scroll_vertical
		for i in 60:
			mouse(over, true, MOUSE_BUTTON_WHEEL_DOWN)
			mouse(over, false, MOUSE_BUTTON_WHEEL_DOWN)
			await process_frame
			back = maxi(back, last_ - window.call().scroll_vertical)
			last_ = window.call().scroll_vertical
		check(back == 0, "%s: the wheel goes down and the list up, by %d" % [of, back])
		await frames(8)
		check(window.call().scroll_vertical > window.call().size.y, "%s: the wheel, %d" % [of, window.call().scroll_vertical])
		sight(one, of + ": the wheel")
		await straight(one, of + ", the wheel")
		check(one._chosen.people == shown_, of + ": the wheel changes what is shown")
		check(one._list.made() <= 40, "%s: %d rows after the wheel" % [of, one._list.made()])
		# A row that somebody holds down stays there, however far the list goes meanwhile.
		mouse(over, true)
		await process_frame
		var held: Variant = one._list._hand
		var high: int = window.call().scroll_vertical
		# Twice: at the first it still has the light, and that alone would keep it.
		for far_ in [3000, 6000]:
			window.call().scroll_vertical = high + far_
			await frames(8)
		check(held != null and is_instance_valid(held) and held.is_inside_tree(), of + ": a row goes away under the finger")
		mouse(over, false)
		await frames(3)
		check(not one._deep and one._list._hand == null and one._list.made() <= 40, "%s: let go again, %d rows" % [of, one._list.made()])
		window.call().scroll_vertical = high
		await frames(4)
		# A finger that pulls. Godot asks whether there is a touch screen, which this makes true.
		Input.emulate_touch_from_mouse = true
		var from: int = window.call().scroll_vertical
		var at := over
		finger(at, true)
		await frames(3)
		for i in 12:
			at.y -= 22.0
			var pull := InputEventScreenDrag.new()
			pull.position = at
			pull.relative = Vector2(0, -22)
			send(pull)
			await process_frame
		finger(at, false)
		await frames(8)
		Input.emulate_touch_from_mouse = false
		check(window.call().scroll_vertical > from + 120, "%s: a finger, from %d to %d" % [of, from, window.call().scroll_vertical])
		check(not one._deep and one._chosen.people == shown_, of + ": a finger that pulls chooses")
		await wait(0.3)
		sight(one, of + ": a finger")
		# The stick for reading moves the list where nothing else is to be read.
		stick(JOY_AXIS_RIGHT_Y, 1.0)
		await frames(3)
		from = window.call().scroll_vertical
		await wait(0.4)
		stick(JOY_AXIS_RIGHT_Y, 0.0)
		await frames(6)
		check(window.call().scroll_vertical > from, "%s: the stick, from %d to %d" % [of, from, window.call().scroll_vertical])
		sight(one, of + ": the stick")
		# In the middle of it into another language: the same place.
		one._by_hand = false
		one._list.reach(150).grab_focus()
		await frames(3)
		game.loc.set_language("en")
		await frames(5)
		check(one.focused() == "row.r150", of + ": another language, at " + one.focused())
		sight(one, of + ": another language")
		check(one._list.made() <= 40, "%s: %d rows after another language" % [of, one._list.made()])
		game.loc.set_language("vi")
		await frames(3)
		one.shut()
	root.size = Vector2i(1280, 720)
	one.queue_free()


# What has the focus is wholly in its window.
func sight(one: Journal, what: String) -> bool:
	var on := root.gui_get_focus_owner()
	var i := one._list.number(on) if on else -1
	var good := i >= 0 and one._list.in_sight(on) and on.has_focus(true)
	check(good, "%s: the light is out of sight, at %s" % [what, one.focused()])
	return good


# The window is full of rows that follow each other without a hole.
func straight(one: Journal, what: String) -> void:
	await process_frame
	var window: ScrollContainer = one._list.get_parent()
	var y := float(window.scroll_vertical)
	var rows := one._list.get_children().filter(func(row): return row.position.y + row.size.y > window.scroll_vertical and row.position.y < window.scroll_vertical + window.size.y)
	for i in rows.size():
		check(rows[i].size.y >= rows[i].get_combined_minimum_size().y - 0.5, "%s: a row is lower than what is in it" % what)
		if i: check(absf(rows[i].position.y - rows[i - 1].position.y - rows[i - 1].size.y - one._list.gap) < 1.0, "%s: a hole or rows over each other" % what)
	check(not rows.is_empty() and rows[0].position.y <= y + one._list.gap + 1.0 and rows[-1].position.y + rows[-1].size.y >= minf(y + window.size.y, one._list.size.y) - one._list.gap - 1.0, what + ": the window is not full")


# --- every size

func all_sizes(which: String) -> void:
	var image := ImageTexture.create_from_image(Image.create(300, 200, false, Image.FORMAT_RGB8))
	var game := Books.new(which, image)
	if which == "desert": game.played()
	else: for what in ["oil", "night", "light", "asked"]: game.happens(what)
	var lowest := 99.0
	var seen := 0
	# One screen can be named after the part: -- desert all_sizes small
	var named := SCREENS.keys().filter(func(one): return one in OS.get_cmdline_user_args())
	for screen in named if named else SCREENS.keys():
		for density in [1.0, 2.0, 3.0]:
			Screen.density = density
			root.size = Vector2i((Vector2(SCREENS[screen][0]) * density).round())
			cut = SCREENS[screen][1] * density
			Screen.insets = cut
			# Both sizes of letters at one pixel a point, and at two and three what rounds otherwise.
			for scale in ([1.0, 1.5] if density == 1.0 else [1.0]):
				Look.text_scale = scale
				var one := book(game)
				one.open()
				for section in Journal.SECTIONS.filter(one._has):
					var ids: Array = one._all[section].filter(func(row): return row.has("id")).map(func(row): return row.id)
					# The list, or the list with its first beside it. Then those that are unlike: the longest, one that is over, one with a picture.
					for id in [""] + ([] if section == "map" else ids.slice(0, 3 if density == 1.0 else 1)):
						one.show_section(section, id)
						await frames(4)
						var what := "%s %s %s, %s ×%d, letters %.1f" % [which, section, id, screen, int(density), scale]
						seen += 1
						lowest = minf(lowest, await whole(one, what))
						apart_from_each_other(one, what)
				one.shut()
				one.queue_free()
				await frames()
	check(lowest >= 4.5, "%s: words with a contrast of %.2f" % [which, lowest])
	print("%s: %d pages, least contrast of words %.2f" % [which, seen, lowest])
	Screen.insets = null
	Screen.density = 0.0
	cut = Vector4.ZERO
	root.size = Vector2i(1280, 720)


# As in anka_screens.gd, for rows that come and go.
# Pixels of a point, reckoned here and not asked of what is being tested.
func _point() -> float: return maxf(maxf(1.0, Screen.density), minf(root.size.x / 1280.0, root.size.y / 720.0))


func whole(one: Control, what: String, _quick := false) -> float:
	var room := Rect2(cut.x, cut.y, root.size.x - cut.x - cut.z, root.size.y - cut.y - cut.w).grow(1.0)
	var lowest := 99.0
	lit(one, what)
	for node in one.find_children("*", "Control", true, false):
		if not is_instance_valid(node) or not node.is_visible_in_tree() or node is Journal.Chart or one._chart and one._chart.is_ancestor_of(node): continue
		var in_roll := _roll_of(node, one)
		var at: Rect2 = node.get_global_rect()
		if node is BaseButton:
			check(node.size.x >= 44.0 * _point() - 0.5 and node.size.y >= 44.0 * _point() - 0.5, "%s: %s is %s large" % [what, node.get_meta("id", "?"), node.size])
			if not in_roll or at.intersects(in_roll.get_global_rect()): check(room.encloses(at.intersection(in_roll.get_global_rect()) if in_roll else at), "%s: %s lies outside, %s" % [what, node.get_meta("id", "?"), at])
			for child in node.get_children(): if child is Control: check(child.get_combined_minimum_size().x <= node.size.x + 1.0 and child.get_combined_minimum_size().y <= node.size.y + 1.0, "%s: %s is too small for what is in it" % [what, node.get_meta("id", "?")])
		if node is ScrollContainer: check(room.encloses(at) and node.size.y >= 90.0 * one.unit(), "%s: a window of %s at %s" % [what, node.size, at.position])
		if node.name == "Table": check(room.encloses(at) and node.size.y >= 120.0 * one.unit() and node.size.x >= 180.0 * one.unit(), "%s: a map of only %s" % [what, node.size])
		if not node is Label or not node.text: continue
		check(at.position.x >= room.position.x and at.end.x <= room.end.x, "%s: “%s” is cut off at a side, %s" % [what, node.text.left(20), at])
		if in_roll: check(at.position.x >= in_roll.global_position.x - 1.0 and at.end.x <= in_roll.get_global_rect().end.x + 1.0, "%s: “%s” is wider than its window" % [what, node.text.left(20)])
		else: check(at.position.y >= room.position.y and at.end.y <= room.end.y, "%s: “%s” is cut off above or below, %s" % [what, node.text.left(20), at])
		check(node.size.y >= node.get_minimum_size().y - 0.5 and node.get_visible_line_count() == node.get_line_count(), "%s: “%s” has lines that are not drawn" % [what, node.text.left(20)])
		check(node.get_line_count() <= node.text.replace("\n", " ").split(" ", false).size() + node.text.count("\n") + node.text.count("-"), "%s: “%s” is broken inside its words" % [what, node.text.left(20)])
		check(node.get_theme_font_size("font_size") >= roundi(Screen.SMALLEST * _point()), "%s: “%s” has letters of %d" % [what, node.text.left(20), node.get_theme_font_size("font_size")])
		if in_roll and not at.intersects(in_roll.get_global_rect()) or node.modulate.a < 1.0 or node.get_parent().modulate.a < 1.0: continue
		var value := Look.contrast(node.get_theme_color("font_color"), _ground(node, one))
		if value < 4.5: print("  %s: “%s” %.2f" % [what, node.text.left(20), value])
		lowest = minf(lowest, value)
	return lowest


# Words, pictures and buttons that lie over each other.
func apart_from_each_other(one: Journal, what: String) -> void:
	var words := []
	var buttons := []
	for node in one.find_children("*", "Control", true, false):
		if not node.is_visible_in_tree() or one._chart and one._chart.is_ancestor_of(node): continue
		var at: Rect2 = node.get_global_rect()
		var in_roll := _roll_of(node, one)
		if in_roll: at = at.intersection(in_roll.get_global_rect())
		if at.size.x < 2.0 or at.size.y < 2.0: continue
		if node is BaseButton: buttons.append([node, at.grow(-0.6)])
		elif node is Label and node.text or node is TextureRect or node.name == "Table": words.append([node, at.grow(-0.6)])
	for list in [words, buttons]:
		for i in list.size():
			for k in i: check(not list[i][1].intersects(list[k][1]), "%s: %s lies over %s" % [what, _called(list[i][0]), _called(list[k][0])])


func _called(node: Control) -> String: return "“%s”" % node.text.left(20) if node is Label else str(node.get_meta("id", node.name))


# --- what it costs

func costs(which: String) -> void:
	var game := Books.new(which)
	if which == "desert": game.played()
	else: game.happens("oil")
	var one := book(game)
	var took := {"open": [], "first frame": [], "section": [], "a row on": [], "frame": [], "news": []}
	var ms := func(what: Callable) -> float:
		var began := Time.get_ticks_usec()
		await what.call()
		return (Time.get_ticks_usec() - began) / 1000.0
	for i in 9:
		took.news.append(await ms.call(one.news))
		took.open.append(await ms.call(one.open.bind("people")))
		took["first frame"].append(await ms.call(frames.bind(1)))
		await frames(4)
		took["a row on"].append(await ms.call(one._choose.bind(one._all.people[(i + 1) % 2].id)))
		await frames(4)
		var began := Time.get_ticks_usec()
		for k in 50: one._process(0.016)
		took.frame.append((Time.get_ticks_usec() - began) / 50000.0)
		took.section.append(await ms.call(one.show_section.bind("missions")))
		await frames(3)
		one.shut()
	var says := PackedStringArray()
	for what in took:
		took[what].sort()
		says.append("%s %.2f to %.2f, middle %.2f" % [what, took[what][0], took[what][-1], took[what][4]])
	print("%s, %d people, in ms: %s" % [which, game.people.size(), "; ".join(says)])
	one.queue_free()


# --- pictures

func pictures(folder: String, only: String, at := "") -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	print("Drawn by ", RenderingServer.get_video_adapter_name(), " with ", RenderingServer.get_current_rendering_method())
	for which in Books.LANGUAGE:
		var photo := await photo_of(which == "harbour")
		for screen in SCREENS:
			for scale in [1.0, 1.5]:
				if at and screen != at: continue
				if scale != Books.SCALE[which] and screen not in ["phone", "upright"]: continue
				var on := view(SCREENS[screen][0], which == "harbour")
				await frames(2)
				var bare := small(shown(on))
				Screen.insets = SCREENS[screen][1]
				for section in Journal.SECTIONS + ["missions-one", "people-one", "papers-one", "lessons-one", "moves-one"]:
					var of := "%s-%s-%s-%d" % [which, section, screen, scale * 100]
					if only and not of.contains(only): continue
					var narrow: bool = screen == "upright" or screen == "phone" and scale > 1.0
					if section.ends_with("-one") and not narrow: continue
					var game := Books.new(which, photo)
					Look.text_scale = scale
					# No fading, which a busy computer may not have ended.
					Look.calm = true
					if which == "desert": game.played()
					else: for what in ["oil", "night", "light", "asked"]: game.happens(what)
					var one: Journal = game.journal()
					on.add_child(one)
					if which == "desert": one.see_all()
					if which == "desert": one._seen.people.erase("r4")
					one.open(section.get_slice("-", 0))
					if section.ends_with("-one"): one.show_section(one._section, one._chosen[one._section])
					await wait(0.35)
					var image := shown(on)
					check(apart(small(image), bare) > 0.02, of + " shows no journal")
					image.save_png(folder.path_join(of + ".png"))
					one.shut()
					one.queue_free()
					await frames(2)
				on.queue_free()
				await frames(2)
	Screen.insets = null
