extends SceneTree
# The panels of the game's screen: what they say, where they lead, and one picture to look at.
#   godot --headless --path . --script tests/anka_panels.gd             checks
#   godot --path . --script tests/anka_panels.gd -- FOLDER              and two pictures, a town by day and an open road by night

const Look := preload("res://addons/anka_world/interface/look.gd")
const Gauges := preload("res://addons/anka_world/interface/gauges.gd")
const Tools := preload("res://addons/anka_world/interface/tools.gd")
const Cue := preload("res://addons/anka_world/interface/cue.gd")
const Pace := preload("res://addons/anka_world/interface/pace.gd")
const Chart := preload("res://addons/anka_world/interface/chart.gd")
const Card := preload("res://addons/anka_world/interface/card.gd")

var failed := 0


func check(good: bool, what: String) -> void:
	if good: return
	failed += 1
	printerr("FAIL ", what)


func press(on: Control, at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = button
	event.pressed = true
	on._gui_input(event)


func _initialize() -> void: run.call_deferred(OS.get_cmdline_user_args())


func run(args: PackedStringArray) -> void:
	words()
	buttons()
	chart()
	card()
	if args: for night in [false, true]: await picture(args[0], night)
	if failed == 0: print("ANKA PANELS OK")
	quit(mini(failed, 1))


func words() -> void:
	var gauges := Gauges.new()
	root.add_child(gauges)
	gauges.show_state("8:06 AM", [["food", 0.774], ["water", 1.7]], "$50.00")
	check(gauges.text == "8:06 AM   food 77   water 100   $50.00", "the gauges say " + gauges.text)
	var wide := gauges.size.x
	gauges.show_state("12:59 PM", [["food", 0.1], ["water", 0.0]], "$50.00")
	check(gauges.size.x == wide, "the bar changes its width with the hour")
	var cue := Cue.new()
	root.add_child(cue)
	cue.show_cue("right", "300 m", "A street with a name so long that no panel could ever hold all of it on one line", "Below")
	check(cue.visible and cue.size.x == cue.most, "a long name makes the cue wider than allowed")
	cue.show_cue("")
	check(not cue.visible, "a cue without an icon stays")
	var pace := Pace.new()
	root.add_child(pace)
	pace.show_pace(45, "mph", "D", 3.0)
	check(pace.text == "45 mph   D", "the pace says " + pace.text)
	for name in Look.icons: check(Look.icon(name, 20).get_size().x == 40, "no picture for " + name)
	check(Look.wide("Harbour", Look.inter(800), 40) > Look.wide("Harbour", Look.inter(400), 40) + 2.0, "heavy letters are no heavier")
	for part in [gauges, cue, pace]: part.free()


func buttons() -> void:
	var tools := Tools.new()
	root.add_child(tools)
	var heard := []
	tools.pressed.connect(func(id): heard.append(id))
	tools.show_tools([{"id": "auto", "icon": "wheel", "label": "Drive for me", "key": "G", "on": true}, {"id": "pause", "icon": "pause"}])
	press(tools, Vector2(20, 20))
	press(tools, Vector2(tools.size.x - 10, 20))
	check(heard == ["auto", "pause"], "the buttons said %s" % [heard])
	check(not tools._has_point(Vector2(tools.size.x - Tools.TALL - 5, 20)), "the gap between two buttons takes the mouse")
	tools.free()


func chart() -> void:
	var chart := Chart.new()
	root.add_child(chart)
	chart.show_ground({"route": [Vector2(0, 0), Vector2(0, -100), Vector2(0, -200)], "blocks": [[Vector2(10, 0), Vector2(20, 0), Vector2(20, 10), Vector2(10, 10)]], "roads": [[6.0, [Vector2(-50, 0), Vector2(50, 0)]]]})
	check(chart._meshes.size() == 1 and chart._meshes[0][1].get_surface_count() == 1, "the houses are not one mesh")
	for at in [[0.0, Vector2(0, -150)], [PI / 2.0, Vector2(-50, -100)], [PI, Vector2(0, -50)]]:
		chart.show_place(Vector2(0, -100), at[0], 1.0, "Town", "78 %", "Main Street")
		var seen: Vector2 = chart._ground.transform * at[1]
		var me: Vector2 = chart._middle()
		check(absf(seen.x - me.x) < 0.01 and is_equal_approx(me.y - seen.y, 50.0 * chart.zoom), "facing %.2f, what lies ahead is drawn at %s, and the traveller at %s" % [at[0], seen, me])
	check(chart.text == "Town   78 %\nMain Street", "the map says " + chart.text)
	var before := chart.zoom
	press(chart, chart._button(0).get_center())
	check(chart.zoom > before, "plus does not bring the ground nearer")
	for i in 40: press(chart, Vector2(50, 200), MOUSE_BUTTON_WHEEL_DOWN)
	check(is_equal_approx(chart.zoom, chart.farthest), "the map goes farther than it should")
	# The network of a town has points in space.
	var streets: Array = Chart.lanes({"at": [PackedVector3Array([Vector3(1, 9, 2), Vector3(3, 9, 4)])]})
	chart.show_ground({"roads": streets})
	check(streets[0][1] == PackedVector2Array([Vector2(1, 2), Vector2(3, 4)]), "streets lie at %s" % [streets])
	# Nothing to show yet, and a route that is one point.
	chart.show_ground({})
	chart.show_place(Vector2.ZERO, 0.0, 4.0, "Nowhere")
	chart.show_ground({"route": [Vector2.ZERO]})
	chart.free()


func card() -> void:
	var card := Card.new()
	root.add_child(card)
	var heard := []
	card.asked.connect(func(what): heard.append(what))
	card.show_card({"title": "Pier", "story": "One two three four five six seven eight nine ten eleven twelve thirteen fourteen."}, "1 / 9")
	check(card._lines.size() > 1 and " ".join(card._lines).begins_with("One two three"), "the story is broken as %s" % [card._lines])
	for line in card._lines: check(Look.wide(line, Look.STORY, 15) <= Card.WIDE - 33.0, "a line is wider than the card: " + line)
	press(card, card.size - Vector2(20, 18))
	press(card, card.size - Vector2(60, 18))
	check(heard == ["next", "back"], "the card asked for %s" % [heard])
	press(card, Vector2(100, 10))
	check(card.folded and card.size.x < 60, "the card does not fold")
	card.show_card({"title": "Hill", "story": "Short."}, "2 / 9")
	check(card.folded, "a new card opens although the player closed it")
	press(card, Vector2(20, 20))
	check(not card.folded, "the tab does not open")
	card.show_card({})
	check(not card.visible, "an empty card stays")
	card.free()


# An invented town by the sea, or a road on a cliff with nobody near.
func picture(folder: String, night: bool) -> void:
	root.size = Vector2i(1280, 720)
	var parts := Control.new()
	root.add_child(parts)
	var ground := ColorRect.new()
	ground.color = Color("1f2c3a") if night else Color("7d93a3")
	ground.size = Vector2(1280, 720)
	parts.add_child(ground)
	var gauges := Gauges.new()
	gauges.show_state("9:40 PM" if night else "8:06 AM", [["food", 0.77], ["water", 0.62], ["comfort", 0.9], ["rest", 0.12 if night else 0.95], ["battery", 0.78]], "$50.00")
	gauges.position = Vector2(370, 32)
	var tools := Tools.new()
	tools.show_tools([{"id": "auto", "icon": "wheel", "label": "Autopilot", "key": "G", "on": night}, {"id": "travel", "icon": "map", "label": "Travel"}, {"id": "sound", "icon": "sound"}, {"id": "photo", "icon": "photo"}, {"id": "pause", "icon": "pause"}])
	tools.position = Vector2(1248 - tools.size.x, 32)
	var cue := Cue.new()
	cue.show_cue("straight" if night else "arrive", "12 mi" if night else "300 m", "The lighthouse" if night else "Harbour Street", "Coast road")
	cue.position = Vector2(400, 90)
	var pace := Pace.new()
	pace.show_pace(45, "mph", "D", 0.5 if night else 0.95, "Electric estate")
	pace.position = Vector2(1000, 580)
	var chart := Chart.new()
	chart.day = not night
	var way := []
	for i in 60: way.append(Vector2(sin(i * 0.2) * 40.0, -i * 25.0))
	var sea := [Vector2(-900, 200), Vector2(-90, 200), Vector2(-110, -1600), Vector2(-900, -1600)]
	var blocks := []
	if not night: for i in 40: for side in [30.0, 62.0]:
		var at := Vector2(way[i].x + side, way[i].y)
		blocks.append([at, at + Vector2(16, 0), at + Vector2(16, 12), at + Vector2(0, 12)])
	chart.show_ground({"route": way, "water": [sea], "sand": [[Vector2(-90, 200), Vector2(-110, -1600)]], "blocks": blocks, "roads": [] if night else [[6.0, [Vector2(20, -400), Vector2(300, -430)]]]})
	chart.pins = [{"at": way[24] + Vector2(18, 0), "letter": "C", "colour": Color("5b3a29")}]
	chart.show_place(way[16], atan2(-(way[17] - way[16]).x, -(way[17] - way[16]).y), 16.0, "North coast" if night else "Harbour", "78 %", "Coast road")
	chart.position = Vector2(32, 278)
	var card := Card.new()
	card.show_card({"kicker": "BY THE HARBOUR", "title": "The old crane", "story": "It lifted stone for the breakwater, then boats for ninety winters, and has not moved since the last of them went over to the new quay.", "credit": "Nobody · invented"}, "3 / 12 visited")
	card.position = Vector2(935, 100)
	for part in [gauges, tools, cue, pace, chart, card]: parts.add_child(part)
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join("panels_%s.png" % ("night" if night else "day")))
	parts.free()
