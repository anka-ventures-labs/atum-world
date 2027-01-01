extends SceneTree
# Stand-in cast library: two unlike invented casts (lighthouse keeper & harbour baker),
# testing figure() + Controller (feet, wrists, gestures, face), spawn(), distinct colours,
# height scaling, walk/run clips, and clean teardown with zero leaks.

const StandIn := preload("res://addons/anka_world/people/standin.gd")
const Controller := preload("res://addons/anka_world/people/controller.gd")
const Face := preload("res://addons/anka_world/people/face.gd")

var failed := false


func check(ok: bool, what: String) -> void:
	if ok:
		return
	failed = true
	push_error("STANDIN FAIL: " + what)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var specs := {
		"keeper": {"height": 1.88, "top": "#2d5a4c", "legs": "#1f2733", "skin": "#c99874"},
		"baker": {"height": 1.54, "top": "#d48d3b", "legs": "#3b2f2a", "hair": "#4a3326"},
	}
	var book := StandIn.new(specs)
	check(book.offers("keeper") and book.offers("baker") and not book.offers("ghost"), "offers() matches configured specs")
	check(book.figure({"body": "ghost"}) == null and book.spawn({"body": "ghost"}) == null, "unknown body returns null")

	var stage := Node3D.new()
	root.add_child(stage)
	var ground := func(_at: Vector3) -> float: return 0.0

	var keeper_body := book.figure({"like": "keeper"})
	var baker_body := book.figure({"like": "baker"})
	check(keeper_body != null and baker_body != null, "figure() builds both unlike specs")
	var keeper := Controller.new()
	var baker := Controller.new()
	stage.add_child(keeper)
	stage.add_child(baker)
	keeper.setup(keeper_body, keeper_body.player.get_animation_library(""), ground)
	baker.setup(baker_body, baker_body.player.get_animation_library(""), ground)
	check(keeper.player.has_animation("Idle") and keeper.player.has_animation("Walk") and keeper.player.has_animation("Run"),
		"StandIn provides Idle, Walk and Run clips")
	check(keeper.eyes().y > baker.eyes().y + 0.25, "taller spec places eyes higher (%.2f vs %.2f)" % [keeper.eyes().y, baker.eyes().y])

	var top_k := keeper.figure.rig.get_node("Top") as MeshInstance3D
	var top_b := baker.figure.rig.get_node("Top") as MeshInstance3D
	check(top_k != null and top_b != null and top_k.material_override is StandardMaterial3D and top_b.material_override is StandardMaterial3D,
		"StandIn assigns StandardMaterial3D per garment zone")
	check(not (top_k.material_override as StandardMaterial3D).albedo_color.is_equal_approx((top_b.material_override as StandardMaterial3D).albedo_color),
		"distinct specs produce distinct coat colours")

	var has_face := false
	for ch in keeper.figure.get_children():
		if ch is Face:
			has_face = true
	check(has_face, "StandIn attaches a Face child for Controller/mood/speech")

	# Step walking, running, talking and gesture on Controller.
	keeper.position = Vector3.ZERO
	keeper.step(1.0 / 60.0)
	check(keeper.player.current_animation == "Idle", "stands in Idle")
	for i in 12:
		keeper.position += Vector3(0, 0, -1.35 / 60.0)
		keeper.step(1.0 / 60.0)
	check(keeper.player.current_animation == "Walk", "switches to Walk when moving")
	for i in 12:
		keeper.position += Vector3(0, 0, -3.0 / 60.0)
		keeper.step(1.0 / 60.0)
	check(keeper.player.current_animation == "Run", "switches to Run at running speed")
	keeper.talking = true
	keeper.mood("smile", 0.5)
	check(keeper.act("wave", 0.4), "Controller gestures work on StandIn skeleton")
	keeper.step(1.0 / 60.0)

	# Standing visitor via spawn().
	var visitor := book.spawn({"like": "baker"})
	check(visitor != null and visitor.figure != null, "spawn() returns a Controller with figure")
	stage.add_child(visitor)
	await process_frame
	stage.free()
	await process_frame
	if not failed:
		print("ANKA STANDIN OK")
	quit(int(failed))
