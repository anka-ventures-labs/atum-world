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

const Titles := preload("res://addons/anka_world/interface/titles.gd")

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


# Two places, a title that fades by itself and one that waits.
func titles(args: PackedStringArray) -> void:
	var on := Titles.new()
	root.add_child(on)
	var left := [0]
	on.left.connect(func() -> void: left[0] += 1)
	var rows := [[{"kicker": "Kyoto  /  Japan", "title": "The last tram", "body": "Nine stops to the river", "grand": true}, 0, 3, 0.4], [{"kicker": "Kap Arkona", "title": "A line far too long to stand on one screen in letters of this size", "body": "Checked in"}, 2, 3, -1.0]]
	for i in 2:
		on.callv("show_title", rows[i])
		check(on.visible and rows[i][0].title in on.text and rows[i][0].body in on.text, "titles: what they say")
		for frame in 3: await process_frame
		if args: root.get_texture().get_image().save_png(args[0].path_join("titles-%d.png" % i))
	press(on, Vector2(40, 400))
	check(left[0] == 0, "titles: a tap elsewhere left")
	press(on, on._button().get_center())
	check(left[0] == 1, "titles: the button did not leave")
	rows[1][0].title = "Another chapter"
	on.callv("show_title", rows[1])
	check("Another chapter" in on.text, "titles: changing the same card left the old words")
	on.show_title({})
	check(not on.visible and on.text.is_empty(), "titles: nothing to say, and still there")
	on.queue_free()


func _initialize() -> void: run.call_deferred(OS.get_cmdline_user_args())


func run(args: PackedStringArray) -> void:
	words()
	buttons()
	chart()
	tide()
	await steady()
	card()
	await titles(args)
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


func tide() -> void:
	const Heights := preload("res://addons/anka_world/landscape/heights.gd")
	var grid := Heights.new({"columns": 5, "rows": 3, "x": 10.0, "z": -8.0, "cell": 2.0},
		PackedFloat32Array([-1, -1, 1, 1, 1, -1, -1, 1, 1, 1, -1, -1, 1, 1, 1]))
	var half: Array = Chart.water(grid, 0.)
	var area := 0.
	for polygon in half:
		for i in polygon.size():
			area += Vector2(polygon[i-1]).cross(polygon[i]) * .5
	check(absf(absf(area) - 12.) < .001, "the measured shoreline runs midway between columns 1 and 2")
	check(Chart.water(grid, -1.).is_empty(), "the tide is below the beach")
	check(Chart.water(grid, -INF).is_empty(), "an inland grid has no sea")
	var full: Array = Chart.water(grid, 4., 2)
	check(full.size() == 1 and full[0].has(Vector2(18., -4.)) and full[0].has(Vector2(10., -8.)), "full grid covers exactly its bounds at lower detail")
	# A pool, then two channels round an island, with an uneven final interval.
	grid.y = PackedFloat32Array([1, -1, -1, -1, 1, 1, -1, 1, -1, 1, 1, -1, -1, -1, 1])
	var wet: Array = Chart.water(grid, 0.)
	for point in [Vector2(12,-6.2), Vector2(16,-5.8), Vector2(14,-7.8)]:
		check(wet.any(func(ring): return Geometry2D.is_point_in_polygon(point, ring)), "water missing at %s" % point)
	for point in [Vector2(10.7,-6.2), Vector2(14,-6.2), Vector2(14,-5.8)]:
		check(not wet.any(func(ring): return Geometry2D.is_point_in_polygon(point, ring)), "land submerged at %s" % point)
	# One inlet per row, at opposite ends of the grid. Neither runs across the land.
	grid.y = PackedFloat32Array([-1,-1,1,1,1, 1,1,1,-1,-1, 1,1,1,-1,-1])
	var inlets: Array = Chart.water(grid, 0.)
	check(not inlets.any(func(ring): return Geometry2D.is_point_in_polygon(Vector2(14,-7.1),ring)), "disconnected inlets crossed dry ground")
	var low: Array = Chart.water(grid, 4., 3)
	check(low.size() == 1 and low[0].has(Vector2(18.,-4.)), "last column survives a stride not dividing the width")
	check(Chart._joined(wet).get_surface_count() == 1, "water draws as one mesh")
	check(Chart.water(grid, 0., 0).is_empty(), "ignore a zero stride")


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
	chart.show_place(Vector2(0, -100), 0.0, 1.0, "Town", "78 %", "Main Street", "9:41 AM")
	check(chart.text == "Town   78 %\nMain Street   9:41 AM" and chart._meshes.size() == 1, "the map with a clock says " + chart.text)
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


# Who only travels makes the map turn and move, and hardly anything is drawn anew.
func steady() -> void:
	var chart := Chart.new()
	root.add_child(chart)
	var way := []
	for i in 400: way.append(Vector2(sin(i * 0.05) * 40.0, -10.0 * i))
	chart.show_ground({"route": way, "sand": [way], "roads": range(300).map(func(i): return [6.0, [Vector2(-90, -9.0 * i), Vector2(0, -9.0 * i), Vector2(90, -9.0 * i - 30.0)]])})
	check(chart._way.get_child_count() == 0 and chart.pins.is_empty(), "the map begins with something on it")
	var drawn := {"ground": 0, "way": 0, "over": 0, "pin": 0}
	chart._ground.draw.connect(func(): drawn.ground += 1)
	chart._way.draw.connect(func(): drawn.way += 1)
	chart._over.draw.connect(func(): drawn.over += 1)
	for i in 100:
		var at := Vector2(0, -500.0 - i)
		chart.pins = [{"at": Vector2(20, -560), "letter": "C", "colour": Color.BROWN}, {"at": at, "letter": "Y"}]
		if i == 0: chart._marks[1].draw.connect(func(): drawn.pin += 1)
		chart.show_place(at, i * 0.01, 50.0 + i * 0.1, "Town")
		await process_frame
	check(drawn.ground == 1 and drawn.over == 1 and drawn.pin == 1 and drawn.way >= 3 and drawn.way < 9, "along a hundred metres the map was drawn anew: %s" % drawn)
	check(chart._strokes.size() + chart._route_strokes.size() == 4 and chart._strokes[1][1].get_surface_count() == 1, "three hundred streets are not one mesh")
	check(chart._marks.size() == 2 and chart._marks[1].position.is_equal_approx(chart._middle()), "a pin does not go with the traveller")
	# A line keeps its width on the way and round a corner.
	var line: PackedVector2Array = Chart._stroked([[10.0, [Vector2(0, 0), Vector2(100, 0), Vector2(100, 100)]]], 1.0).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check(line.size() == 12 and is_equal_approx(line[1].distance_to(line[2]), 10.0) and is_equal_approx(line[5].distance_to(line[6]), 10.0 * sqrt(2.0)), "a wide line is %s" % [line])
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
