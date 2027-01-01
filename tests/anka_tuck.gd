extends SceneTree
## Panels that go to the edge of the screen and come back, on a wide screen and on a narrow one.
## godot --headless --path . --script tests/anka_tuck.gd

const Tuck := preload("res://addons/anka_world/interface/tuck.gd")
const Chart := preload("res://addons/anka_world/interface/chart.gd")
const Pace := preload("res://addons/anka_world/interface/pace.gd")

const DT := 1.0 / 60.0

var failed := 0
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	failed += 1
	printerr("ANKA TUCK FAIL: ", what)


func _initialize() -> void: _all.call_deferred()


func press(on: Control) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	on._gui_input(event)


func _all() -> void:
	for area in [Vector2(1280, 720), Vector2(560, 360)]:
		var tuck := Tuck.new()
		var panels := {}
		var homes := {}
		for row in [["a", SIDE_LEFT, Rect2(20, 20, 200, 60)], ["b", SIDE_LEFT, Rect2(20, 90, 200, 60)], ["c", SIDE_RIGHT, Rect2(area.x - 220, 30, 200, 90)], ["d", SIDE_TOP, Rect2(area.x * 0.5 - 60, 10, 120, 40)],
				["e", SIDE_BOTTOM, Rect2(area.x * 0.5 - 100, area.y - 60, 200, 50)], ["f", SIDE_LEFT, Rect2(20, area.y - 30, 200, 20)]]:
			var panel := Control.new()
			panel.size = row[2].size
			root.add_child(panel)
			panels[row[0]] = panel
			homes[row[0]] = row[2]
			tuck.add(row[0], panel, "Panel " + row[0], row[1])
		root.add_child(tuck)
		var heard := []
		tuck.changed.connect(func(id, on): heard.append([id, on]))
		var lay := func(dt: float) -> void:
			for id in panels: panels[id].position = homes[id].position
			tuck.lay(area, dt)
		lay.call(0.016)
		for id in panels: check(panels[id].position == homes[id].position and tuck._rows[id].button.visible and not tuck._rows[id].tab.visible, "%s is at home, with a button and no tab" % id)
		for id in panels: check(Rect2(homes[id]).intersects(tuck._rows[id].button.get_rect()) and Rect2(Vector2.ZERO, area).encloses(tuck._rows[id].button.get_rect()) and not Rect2(homes[id]).grow(-8.0).intersects(tuck._rows[id].button.get_rect()), "its button is at its corner and not on its words")
		for id in panels: press(tuck._rows[id].button)
		check(heard.size() == 6 and tuck.away().size() == 6, "a press puts it away and says so: %s" % [heard])
		lay.call(0.1)
		check(panels.a.visible and panels.a.position.x < 20 and panels.a.position.x > -220, "it slides and does not jump")
		for i in 10: lay.call(0.1)
		var screen := Rect2(Vector2.ZERO, area)
		var tabs := []
		for id in panels:
			var tab: Control = tuck._rows[id].tab
			check(not screen.intersects(panels[id].get_rect()) and not tuck._rows[id].button.visible and tab.visible, "%s is a tab only" % id)
			check(screen.encloses(tab.get_rect()), "the tab of %s is on the screen: %s" % [id, tab.get_rect()])
			for other in tabs: check(not other.intersects(tab.get_rect()), "no two tabs on top of each other")
			tabs.append(tab.get_rect())
		check(tuck._rows.a.tab.position.x == 0.0 and tuck._rows.c.tab.get_rect().end.x == area.x and tuck._rows.d.tab.position.y == 0.0 and tuck._rows.e.tab.get_rect().end.y == area.y, "each at its own edge")
		# A panel without anything to say has no tab, unless asked for.
		panels.a.visible = false
		panels.a.position = homes.a.position
		tuck.lay(area, 0.0)
		check(not tuck._rows.a.tab.visible, "no tab for nothing")
		tuck.keeps = ["a"]
		tuck.lay(area, 0.0)
		check(tuck._rows.a.tab.visible, "but one that it was told to keep")
		panels.a.visible = true
		press(tuck._rows.b.tab)
		for i in 10: lay.call(0.1)
		check(panels.b.visible and panels.b.position == homes.b.position and not tuck.is_away("b"), "a press on the tab brings it home")
		var kept := tuck.away()
		tuck.put([])
		lay.call(0.0)
		check(tuck.away().is_empty() and panels.a.visible and panels.a.position == homes.a.position, "a save puts them back at once")
		tuck.put(kept + ["unknown"])
		lay.call(0.0)
		check(tuck.away() == kept and not screen.intersects(panels.a.get_rect()), "and away at once")
		for i in 60: lay.call(DT)
		check(tuck._rows.a.tab.visible, "its tab stays as long as it is away")
		tuck.free()
		for id in panels: panels[id].free()
	# The map takes another way without making its ground anew.
	var chart := Chart.new()
	root.add_child(chart)
	chart.show_ground({"blocks": [PackedVector2Array([Vector2(0, 0), Vector2(9, 0), Vector2(9, 9)])], "route": [Vector2(0, 0), Vector2(0, 50)]})
	var made: Array = chart._meshes
	chart._strokes = [["roads", null]]
	chart.show_route(PackedVector2Array([Vector2(0, 0), Vector2(80, 0), Vector2(80, 80)]))
	check(chart._line.size() == 3 and is_same(made, chart._meshes) and chart._strokes.size() == 1 and chart._route_strokes.is_empty(), "the map has another way over the same ground")
	chart.free()
	var pace := Pace.new()
	pace.show_pace(40, "mph", "D", 0.3, "Cruise 65", 0.42)
	check(pace._parts[5] == 0.42, "the speed that it holds is marked")
	pace.show_pace(40, "mph", "D", 0.3)
	check(pace._parts[5] < 0.0, "and none when it holds none")
	pace.free()
	if failed == 0: print("ANKA TUCK OK, %d checks" % checks)
	quit(mini(failed, 1))
