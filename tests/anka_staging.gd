extends SceneTree
const Cinema := preload("res://addons/anka_world/staging/cinema.gd")
var cinema := Cinema.new()
var view := Camera3D.new()
var controls := Node.new()
var pier := Transform3D(Basis(Vector3.UP, PI / 2), Vector3(20, 3, -10))
var hall := Transform3D(Basis(Vector3.UP, -0.3), Vector3(-8, 7, 2))
var language := 0
var endings := []
var handover := 0
var failed := false


func _initialize() -> void: run.call_deferred()


func check(ok: bool, label: String) -> void:
	if ok: return
	failed = true
	push_error(label)


func frame(place: String) -> Transform3D: return pier if place == "pier" else hall


func make(tag: String, data: Dictionary) -> Node3D:
	if data.has("missing"): return null
	var actor := Node3D.new()
	actor.name = tag
	actor.set_meta("item", data.get("item", ""))
	return actor


func resolve(line: Array) -> String: return line[language]


func on_mark(kind: String, row: Array) -> void:
	if kind == "act" and row[2] == "pass":
		handover += 1
		cinema.cast.mate.set_meta("item", cinema.cast[row[1]].get_meta("item"))
		cinema.cast[row[1]].set_meta("item", "")


func clean() -> void:
	check(root.get_camera_3d() == view and controls.process_mode == Node.PROCESS_MODE_ALWAYS, "camera and input restored")
	check(not cinema.playing() and cinema.cast.is_empty() and cinema.get_child_count() == 0, "cast and stage removed")
	check(not cinema.camera and not cinema.rig and not cinema.curtain and not cinema.asks(), "no live scene state")
	check(cinema.words == "" and cinema.caption == "" and cinema.speaker == "" and cinema.speaker_tag == "", "subtitles cleared")


func run() -> void:
	root.add_child(view)
	root.add_child(controls)
	controls.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(cinema)
	cinema.finished.connect(func(skipped): endings.append(skipped))
	cinema.mark.connect(on_mark)
	var delivery := {"place": "pier", "cast": {"pilot": {"item": "log"}, "mate": {}}, "shots": [
		{"put": [["pilot", [-2, 0], 90], ["mate", [1, 0], -90]], "go": [["pilot", [0, 0], 2]],
		"cam": {"from": [0, 2, 6], "to": [0, 2, 2], "look": "pilot", "then": "mate", "fov": 50, "fov_to": 30},
		"time": 2, "act": [[1, "pilot", "pass"]], "fade": "in"},
		{"time": 1, "cam": {"from": [2, 1, 3], "look": "mate"}, "fade": "out"}]}
	check(cinema.play(delivery, make, frame, resolve, controls), "start handover")
	check(cinema.cast.size() == 2 and cinema.cast.pilot.global_position.is_equal_approx(pier * Vector3(-2, 0, 0)), "factory and rotated frame")
	check(cinema.curtain.visible and cinema.curtain.get_parent().get_child_count() == 3, "letterbox and curtain")
	cinema.tick(1)
	check(cinema.cast.pilot.global_position.is_equal_approx(pier.origin) and cinema.cast.mate.get_meta("item") == "log", "handover")
	check(cinema.camera.global_position.is_equal_approx(pier * Vector3(0, 2, 4)) and cinema.camera.fov == 40, "dolly midpoint")
	check(not cinema.curtain.visible and not cinema.rig, "daylight")
	cinema.tick(1.5)
	check(cinema.camera.global_position.is_equal_approx(pier * Vector3(2, 1, 3)) and cinema.curtain.visible, "cut with remaining time")
	cinema.tick(0.5)
	clean()
	check(handover == 1 and endings == [false], "one mark and natural completion")
	var row := {"place": "hall", "night": true, "light_mask": 8, "cast": {}, "shots": [
		{"put": [], "time": 5, "lead": 0, "says": [["c", ["Seven", "Sept"], 2], ["a", ["Ten", "Dix"], 2]],
		"cam": {"from": [0, 2, 8], "look": "c"}, "insert": {"at": 1, "cam": {"from": [0, 3, 0], "look": [0, 0, 0], "fov": 23}}}]}
	for tag in ["a", "b", "c", "d", "e"]:
		row.cast[tag] = {"name": tag.to_upper()}
		row.shots[0].put.append([tag, [row.cast.size() - 3, 0], 0])
	var line_events := []
	cinema.line_changed.connect(func(s: int, l: int, tag: String) -> void: line_events.append([s, l, tag]))
	check(cinema.play(row, make, frame, resolve, controls), "night lineup")
	var actor: Node3D = cinema.cast.c
	check(cinema.cast.size() == 5 and actor.global_position.is_equal_approx(hall.origin), "indoor frame")
	check(controls.process_mode == Node.PROCESS_MODE_DISABLED and root.get_camera_3d() == cinema.camera, "controls held")
	check(cinema.rig.get_child_count() == 3 and cinema.rig.rim.light_cull_mask == 8 and cinema.rig.key.light_energy > cinema.rig.fill.light_energy, "portrait lamps")
	cinema.tick(1.2)
	check(cinema.speaker == "C" and cinema.speaker_tag == "c" and cinema.words == "Seven" and cinema.camera.fov == 23, "insert during dialogue")
	check(cinema.camera.global_position.is_equal_approx(hall * Vector3(0, 3, 0)) and cinema.camera.global_basis.z.is_equal_approx(Vector3.UP), "overhead insert")
	language = 1
	cinema.refresh()
	check(cinema.words == "Sept", "live translation")
	cinema.tick(0.9)
	check(cinema.words == "Dix" and cinema.speaker_tag == "a", "no clock restart")
	check([0, 0, "c"] in line_events and [0, 1, "a"] in line_events, "line_changed reported speakers")
	cinema.skip()
	cinema.skip()
	clean()
	await process_frame
	check(not is_instance_valid(actor) and endings == [false, true], "skip freed cast and completed once")
	row.cast.e.missing = true
	check(not cinema.play(row, make, frame, resolve, controls), "factory rollback")
	clean()
	check(not cinema.play(delivery, make, func(_id): return Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO), resolve, controls), "singular frame refused")
	clean()
	check(cinema.play(delivery, make, frame, resolve, controls), "replay")
	cinema.request_skip()
	check(cinema.asks(), "confirm skip")
	cinema.request_skip()
	clean()
	check(endings == [false, true, true], "confirmed once")
	cinema.play(delivery, make, frame, resolve, controls)
	root.remove_child(cinema)
	clean()
	cinema.free()
	if not failed: print("ANKA STAGING OK")
	quit(int(failed))
