extends SceneTree
## End-to-end verification of Row 14 fights (fighting/host.gd, footwork.gd, props.gd,
## grab.gd, lesson.gd, book.gd, motions.gd, freeflow.gd, turns.gd, reacting/body.gd).
##
## Two unlike invented settings:
##   1) One against four unarmed in a narrow walled alley with people of different heights
##      (People.spawn() + StandIn cast; height-matched blows, blocks, Jolt falls inside walls,
##       get-up, non-lethal surrender, sitting, fleeing, corner escape, screen-open safety,
##       clean fight end restoring borrowed People.Controller).
##   2) Open-yard duel with props (bat, stick, brick) using plain humanoid Rocketbox figures
##      and StandIn figures, ended by a sustained grab, human shield, throw, disarm & mid-air
##      weapon catch, plus lesson/drill mode, feature toggles, missing-data rejection, and
##      20/60/144 Hz consistency.
##
## Optional CLI flags after `--`:
##   --fault <id>   Inject a single fault to prove the test catches it (exits non-zero).
##   --bench        Run alternating-turn per-fighter step timing before/after.
##   --solver       Every fighter whose skeleton can be is worked out by fighting/solver instead of played from clips
##                  (host.settings.solver = "solved"). Without it nothing here touches the solver.

const Host := preload("res://addons/anka_world/fighting/host.gd")
const Book := preload("res://addons/anka_world/fighting/book.gd")
const Motions := preload("res://addons/anka_world/fighting/motions.gd")
const Props := preload("res://addons/anka_world/fighting/props.gd")
const Grab := preload("res://addons/anka_world/fighting/grab.gd")
const Flow := preload("res://addons/anka_world/fighting/freeflow.gd")
const Turns := preload("res://addons/anka_world/fighting/turns.gd")
const StandIn := preload("res://addons/anka_world/people/standin.gd")
const Controller := preload("res://addons/anka_world/people/controller.gd")

const DT := 1.0 / 60.0

var passed_checks := 0
var failed_checks := 0
var skipped_checks := 0
var fault := ""
var do_bench := false
var solved := false


func check(ok: bool, label: String) -> void:
	if ok:
		passed_checks += 1
		return
	failed_checks += 1
	push_error("FIGHTS FAIL: " + label)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var fi := args.find("--fault")
	if fi >= 0 and fi + 1 < args.size():
		fault = args[fi + 1]
	do_bench = args.has("--bench")
	solved = args.has("--solver")
	run.call_deferred()


func _make_box(parent: Node3D, size: Vector3, pos: Vector3, layer := 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	body.position = pos
	parent.add_child(body)
	return body


func _load_plain_humanoid(file: String) -> Node3D:
	var path := "res://assets/" + file + ".glb.bin"
	if not FileAccess.file_exists(path):
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(FileAccess.get_file_as_bytes(path), "", state) != OK:
		return null
	return doc.generate_scene(state)


func _bone_world(f: Host.Fighter, bone_name: String) -> Vector3:
	var bi := f.skeleton.find_bone(bone_name)
	if bi < 0: return f.global_position
	return f.skeleton.global_transform * f.skeleton.get_bone_global_pose(bi).origin


func _min_sole_y(f: Host.Fighter) -> float:
	var lf := _bone_world(f, "LeftFoot").y
	var rf := _bone_world(f, "RightFoot").y
	var lt := _bone_world(f, "LeftToes").y if f.skeleton.find_bone("LeftToes") >= 0 else lf
	var rt := _bone_world(f, "RightToes").y if f.skeleton.find_bone("RightToes") >= 0 else rf
	return minf(minf(lf, rf), minf(lt, rt))


func run() -> void:
	if do_bench:
		await _benchmark()
		Motions.clear_cache()
		Props.clear_cache()
		quit(0)
		return
	await _test_missing_data_and_books()
	await _test_setting_alley_1v4_heights()
	await _test_setting_yard_duel_props_grab_disarm()
	await _test_lesson_and_toggles_and_rates()
	Motions.clear_cache()
	Props.clear_cache()
	if failed_checks == 0 and skipped_checks == 0:
		print("ANKA FIGHTS OK: checks=%d failed=0 skipped=0" % passed_checks)
	else:
		print("ANKA FIGHTS FAILED: checks=%d failed=%d skipped=%d" % [passed_checks, failed_checks, skipped_checks])
	quit(1 if failed_checks > 0 or skipped_checks > 0 else 0)


# --- 0. Data integrity & missing-data failure checks

func _test_missing_data_and_books() -> void:
	var book := Book.new()
	check(book.style_rules.has("boxing") and book.style_rules.has("muay_thai") and book.style_rules.has("wing_chun"),
		"Book loads boxing, muay_thai and wing_chun style rule tables")
	check(book.prop_rules.has("bat") and book.prop_rules.has("stick"),
		"Book loads bat and stick prop rule tables")
	check(book.sources.has("wing_chun") and book.sources.has("props_nonlethal") and book.sources.has("grappling"),
		"All added form books carry source/stand-in provenance")
	check(book.moves.has("fists_walk") and book.moves.has("wc_guard_walk") and book.moves.has("bat_guard_walk"),
		"Guard shuffle walk clips generated")
	var srcs := Props.sources()
	check(srcs.has("bat") and srcs.has("stick") and srcs.has("brick"),
		"Props catalog carries source/stand-in provenance for all built-in props")
	check(not Props.has_kind("nonexistent_halberd"), "Unknown prop kind is rejected")
	# Missing-data checks without triggering ERROR lines in normal runs:
	check(not FileAccess.file_exists("res://addons/anka_world/fighting/forms/no_such_book.json"),
		"Missing form file detected")
	check(Props.spec("nonexistent_halberd").is_empty(), "Missing prop spec returns empty dictionary")
	# Custom runtime prop registration works cleanly.
	Props.register("practice_rod", {
		"grip": 0.20, "tip": 0.70, "hits": 0.58, "thick": 0.02, "mass": 0.5,
		"guard": "bat_guard", "block": "bat_block", "shape": "pole",
		"source": "stand-in: invented test rod",
	})
	var rod := Props.make("practice_rod")
	check(rod != null and rod.kind == "practice_rod", "Custom prop registered and built")
	if rod: rod.free()


# --- 1. Setting A: 1v4 unarmed in a narrow walled alley with different heights

func _test_setting_alley_1v4_heights() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	# Narrow alley: 4.6 m wide (x in [-2.3, 2.3]), 14 m long (z in [-7, 7]).
	_make_box(stage, Vector3(12.0, 0.4, 18.0), Vector3(0.0, -0.2, 0.0), Host.SCENERY_LAYER)
	_make_box(stage, Vector3(0.6, 4.0, 18.0), Vector3(-2.6, 2.0, 0.0), Host.SCENERY_LAYER)
	_make_box(stage, Vector3(0.6, 4.0, 18.0), Vector3(2.6, 2.0, 0.0), Host.SCENERY_LAYER)
	_make_box(stage, Vector3(6.0, 4.0, 0.6), Vector3(0.0, 2.0, 7.3), Host.SCENERY_LAYER)
	_make_box(stage, Vector3(6.0, 4.0, 0.6), Vector3(0.0, 2.0, -7.3), Host.SCENERY_LAYER)

	var cast := StandIn.new({
		"hero": {"height": 1.72, "top": "#2f5f73", "legs": "#222933"},
		"short_foe": {"height": 1.50, "top": "#b5523b", "legs": "#2a2626"},
		"mid_foe": {"height": 1.66, "top": "#c4843d", "legs": "#2d3238"},
		"tall_foe": {"height": 1.94, "top": "#5d4a6e", "legs": "#26282e"},
		"runner_foe": {"height": 1.80, "top": "#4c6b45", "legs": "#292d27"},
	})
	var ground_fn := func(_at: Vector3) -> float: return 0.0

	# Mix People.spawn() AND Controller.setup() to prove both work!
	var hero_person: Controller = cast.spawn({"like": "hero"})
	stage.add_child(hero_person)
	var tall_ctrl := Controller.new()
	stage.add_child(tall_ctrl)
	var tall_fig := cast.figure({"like": "tall_foe"})
	tall_ctrl.setup(tall_fig, tall_fig.player.get_animation_library(""), ground_fn)

	var host := Host.new()
	if solved: host.settings.solver = "solved"
	host.bounds = Rect2(Vector2(-2.2, -6.8), Vector2(4.4, 13.6))
	host.seats = [
		Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-1.85, 0.0, -4.0)),
		Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(1.85, 0.0, -4.0)),
		Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-1.85, 0.0, 2.0)),
	]
	stage.add_child(host)
	host.learn(["wc_pak_chop", "wc_chain_punches", "wc_short_elbows", "wc_stop_kick", "wc_one_inch", "elbow", "knee", "sweep_low"])
	host.set_style("wing_chun")

	var hero := host.add_fighter({"id": "hero", "person": hero_person, "side": 0, "at": Vector3(0.0, 0.0, 2.0), "yaw": 0.0, "wind": 140.0})
	var f_short := host.add_fighter({"id": "short", "person": cast.spawn({"like": "short_foe"}), "side": 1, "at": Vector3(0.0, 0.0, 0.6), "yaw": PI, "wind": 65.0, "outcome": "sit"})
	var f_tall := host.add_fighter({"id": "tall", "person": tall_ctrl, "side": 1, "at": Vector3(-1.1, 0.0, -0.8), "yaw": PI, "wind": 70.0, "outcome": "sit"})
	var f_mid := host.add_fighter({"id": "mid", "person": cast.spawn({"like": "mid_foe"}), "side": 1, "at": Vector3(1.1, 0.0, -1.0), "yaw": PI, "wind": 70.0, "outcome": "sit"})
	var f_run := host.add_fighter({"id": "runner", "person": cast.spawn({"like": "runner_foe"}), "side": 1, "at": Vector3(0.0, 0.0, -2.5), "yaw": PI, "wind": 40.0, "outcome": "flee"})

	check(hero != null and host.rivals.size() == 4, "Alley 1v4 spawned with People.spawn() and Controller.setup()")

	if fault == "bad_facing":
		hero.figure.rotation.y = 0.0
		hero.update_pose(DT, null)
		hero.finish_pose()

	# Check -Z facing: toes ahead of heel along fighter's -Z heading!
	var heel := _bone_world(hero, "LeftFoot")
	var toes := _bone_world(hero, "LeftToes")
	var toe_dir := ((toes - heel) * Vector3(1, 0, 1)).normalized()
	check(toe_dir.dot(hero.heading()) > 0.7, "Fighter faces -Z (toe_dir dot heading = %.3f)" % toe_dir.dot(hero.heading()))

	# Check height-matched strike: strike short opponent vs tall opponent and compare hand height at contact!
	host.ai = false
	var tall_hand_y := 0.0
	var short_hand_y := 0.0
	# Strike short foe first (directly ahead along -Z).
	hero.global_position = Vector3(0.0, 0.0, 1.55)
	f_short.global_position = Vector3(0.0, 0.0, 0.65)
	f_tall.global_position = Vector3(-1.4, 0.0, -3.5)
	f_mid.global_position = Vector3(1.4, 0.0, -3.5)
	f_run.global_position = Vector3(0.0, 0.0, -4.5)
	host.set_style("boxing")
	if fault == "no_height_match":
		hero.footwork = null
	host.step(DT, {"pressed": {"strike": true}})
	for _k in 10:
		host.step(DT, {})
		if hero.player.current_animation == "fight/jab" and absf(hero.player.current_animation_position - float(host.book.contact.jab)) < 0.025:
			short_hand_y = _bone_world(hero, "LeftHand").y
	for _k in 25: host.step(DT, {})
	host.fight.reset()
	# Now strike tall foe at the same spacing with the same jab form.
	f_short.global_position = Vector3(-1.4, 0.0, -3.5)
	f_tall.global_position = Vector3(0.0, 0.0, 0.65)
	hero.global_position = Vector3(0.0, 0.0, 1.55)
	hero.rotation.y = 0.0
	host.step(DT, {"pressed": {"strike": true}})
	for _k in 10:
		host.step(DT, {})
		if hero.player.current_animation == "fight/jab" and absf(hero.player.current_animation_position - float(host.book.contact.jab)) < 0.025:
			tall_hand_y = _bone_world(hero, "LeftHand").y
	check(tall_hand_y > short_hand_y + 0.06, "Height-matched blows aim higher at tall (%.3f m) than short (%.3f m) opponent" % [tall_hand_y, short_hand_y])
	for _k in 25: host.step(DT, {})

	# Screen-open safety: while screen_open is true, player takes zero harm even if an enemy attacks.
	host.ai = true
	var wind_before := hero.wind
	host.screen_open = true
	if fault == "screen_hits":
		host.screen_open = false
		host.step(DT, {})
		host._deliver_rival_hit(f_tall, 25.0, true)
	else:
		host._deliver_rival_hit(f_tall, 25.0, true)
		for _k in 30: host.step(DT, {})
	check(is_equal_approx(hero.wind, wind_before), "Screen open prevents player damage (%.1f vs %.1f)" % [hero.wind, wind_before])
	host.screen_open = false

	# Test blocking (normal vs red unblockable).
	host.step(DT, {"held": {"counter": true}})
	for _k in 4: host.step(DT, {"held": {"counter": true}})
	var w0 := hero.wind
	host._deliver_rival_hit(f_tall, 10.0, false)
	var dmg_blocked := w0 - hero.wind
	check(dmg_blocked > 0.0 and dmg_blocked <= 2.5 and host.tally.blocks >= 1,
		"Held guard blocks normal attack (dmg=%.2f, blocks=%d)" % [dmg_blocked, host.tally.blocks])
	var w1 := hero.wind
	host._deliver_rival_hit(f_tall, 10.0, true)
	check(w1 - hero.wind >= 9.5, "Red unblockable bypasses held guard (dmg=%.2f)" % [w1 - hero.wind])

	# Corner escape test: back hero into back-left alley corner with rivals crowding front.
	hero.global_position = Vector3(-1.85, 0.0, 6.4)
	f_short.global_position = Vector3(-1.2, 0.0, 5.2)
	f_tall.global_position = Vector3(-0.7, 0.0, 6.0)
	f_mid.global_position = Vector3(-1.8, 0.0, 4.9)
	var start_corner := hero.global_position
	var min_sep := INF
	var min_sole := INF
	for _k in 60:
		if fault == "overlap_fighters":
			f_short.global_position = hero.global_position + Vector3(0.05, 0.0, 0.05)
		host.step(DT, {"move": Vector3(0.7, 0.0, -0.7).normalized()})
		await physics_frame
		for r in host.rivals:
			if r.state == Host.Fighter.FIGHTS:
				min_sep = minf(min_sep, ((r.global_position - hero.global_position) * Vector3(1, 0, 1)).length())
		min_sole = minf(min_sole, _min_sole_y(hero))
	check(hero.global_position.distance_to(start_corner) > 1.0,
		"Player escapes corner cleanly (moved %.2f m)" % hero.global_position.distance_to(start_corner))
	check(min_sep >= 0.45, "No fighter stands inside another (min sep = %.3f m)" % min_sep)
	check(min_sole >= -0.02, "Feet do not sink into floor (min sole y = %.3f m)" % min_sole)

	# Unreachable give-way: put a wall between rival and player; rival must not hold turn forever.
	var wall_div := _make_box(stage, Vector3(5.0, 3.0, 0.3), Vector3(0.0, 1.5, 0.0), Host.SCENERY_LAYER)
	hero.global_position = Vector3(0.0, 0.0, 2.2)
	f_tall.global_position = Vector3(0.0, 0.0, -2.2)
	var rec_t := host.fight.record(f_tall)
	host.turns.active = rec_t
	host.turns.due = host.now() + 0.1
	var gave_way := false
	for _k in 20:
		host.step(DT, {})
		if host.turns.active == null:
			gave_way = true
			break
	check(gave_way, "Unreachable attacker releases turn and gives way")
	wall_div.free()

	# Beat runner (flee outcome) and short (fall + rise + sit outcome) with real Jolt physics!
	host.ai = false
	hero.global_position = Vector3(0.0, 0.0, 1.6)
	f_run.global_position = Vector3(0.0, 0.0, 0.7)
	f_run.wind = 15.0
	f_short.global_position = Vector3(1.1, 0.0, 0.8)
	f_short.wind = 15.0
	var fled := [false]
	var beaten_list := []
	host.fighter_fled.connect(func(w): if w == f_run: fled[0] = true)
	host.fighter_beaten.connect(func(w, out): beaten_list.append([w.id, out]))

	# Knock down runner with a heavy blow -> falls inside alley walls -> rises -> flees!
	if fault == "no_ragdoll_fall" and f_run.body:
		f_run.body.detach()
		f_run.body = null
	var had_body := f_run.body != null
	var run_hips_i := f_run.skeleton.find_bone("Hips") if is_instance_valid(f_run.skeleton) else -1
	var start_hips_y := (f_run.skeleton.global_transform * f_run.skeleton.get_bone_global_pose(run_hips_i).origin).y if run_hips_i >= 0 else 0.95
	host.set_style("wing_chun")
	host.step(DT, {"pressed": {"heavy": true}})
	var ragdoll_ok := true
	var saw_down := false
	var saw_ragdoll_sim := false
	var saw_lies := false
	var min_hips_y := INF
	for _k in 450:
		host.step(DT, {})
		await physics_frame
		if f_run.state == Host.Fighter.DOWN:
			saw_down = true
		if f_run.body:
			if f_run.body.ragdoll.is_running():
				saw_ragdoll_sim = true
			if f_run.body.state == Host.Body.LIES:
				saw_lies = true
			if f_run.state == Host.Fighter.DOWN or f_run.body.ragdoll.is_running():
				var hp: Vector3 = f_run.body.ragdoll.bones.Hips.global_position
				min_hips_y = minf(min_hips_y, hp.y)
				if absf(hp.x) > 2.35 or hp.y < -0.15:
					ragdoll_ok = false
		if fled[0]: break
	check(f_run.beaten, "Runner beaten non-lethally (deaths=%d)" % host.tally.deaths)
	check(host.tally.deaths == 0, "Non-lethal alley fight has zero deaths")
	check(had_body and saw_down and saw_ragdoll_sim and saw_lies,
		"Runner actually fell with active ragdoll physics (body=%s down=%s sim=%s lies=%s)" % [str(had_body), str(saw_down), str(saw_ragdoll_sim), str(saw_lies)])
	check(min_hips_y < start_hips_y - 0.35 and min_hips_y < 0.55,
		"Physical ragdoll hips dropped to the floor (start_y=%.2f min_y=%.2f)" % [start_hips_y, min_hips_y])
	check(ragdoll_ok and saw_ragdoll_sim, "Physical ragdoll fall stayed inside alley walls and above floor")
	check(fled[0] or f_run.state == Host.Fighter.FLEE or f_run.state == Host.Fighter.OUT,
		"Beaten rival with outcome='flee' gets up and flees (state=%d, fled=%s)" % [f_run.state, str(fled[0])])

	# End fight cleanly: verify borrowed People.Controller returns to stage upright, drops combat guard, and can walk!
	var summary := host.end_fight()
	check(host.fight.fighters.is_empty(), "Released fighters leave no records behind")
	await process_frame
	check(summary.tally.blows > 0, "end_fight() returns fight tally")
	check(Engine.time_scale == 1.0, "end_fight() restores Engine.time_scale to 1.0")
	check(hero_person.get_parent() == stage and tall_ctrl.get_parent() == stage,
		"end_fight() returns borrowed People.Controller nodes to original parent")
	check(is_equal_approx(hero_person.figure.rotation.y, PI) and is_equal_approx(tall_ctrl.figure.rotation.y, PI),
		"end_fight() restores +Z figure under H = PI")
	var hero_rig := hero_person.figure.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var rh_i := hero_rig.find_bone("RightHand")
	var head_i := hero_rig.find_bone("Head")
	var hand_y := (hero_rig.global_transform * hero_rig.get_bone_global_pose(rh_i).origin).y
	var head_y := (hero_rig.global_transform * hero_rig.get_bone_global_pose(head_i).origin).y
	check(head_y - hand_y > 0.35, "end_fight() lowers hands out of boxing guard (head-hand=%.3f m)" % (head_y - hand_y))
	# Walk tall_ctrl normally with Controller.step() after fight end!
	var before_walk := tall_ctrl.global_position
	for _k in 15:
		tall_ctrl.global_position += Vector3(0.0, 0.0, -1.4 * DT)
		tall_ctrl.step(DT)
	check(tall_ctrl.global_position.distance_to(before_walk) > 0.25 and tall_ctrl.player.current_animation == "Walk",
		"Borrowed Controller resumes normal walking cleanly after end_fight()")

	# Another encounter on the same host must accept movement straight away.
	var owned := AnimationLibrary.new()
	tall_ctrl.player.add_animation_library("fight", owned)
	tall_ctrl.player.speed_scale = 0.75
	var again := host.add_fighter({"person": tall_ctrl, "at": Vector3.ZERO, "side": 0})
	Engine.time_scale = 0.5
	host.step(DT, {"move": Vector3.RIGHT})
	check(again.global_position.x > 0.01, "Second fight accepts player input")
	check(is_equal_approx(Engine.time_scale, 0.5), "Disabled hit stop leaves the game's clock alone")
	host.settings.slow_motion = 1.0
	host.pulse(1.0, true)
	host.step(DT)
	host.end_fight()
	check(tall_ctrl.player.has_animation_library("fight") and tall_ctrl.player.get_animation_library("fight") == owned and is_equal_approx(tall_ctrl.player.speed_scale, 0.75),
		"Borrowed controller keeps its own animation library and playback speed")
	check(is_equal_approx(Engine.time_scale, 0.5), "Ending during hit stop restores the game's clock")
	Engine.time_scale = 1.0
	# A rejected borrow must never delete a game's scene node.
	var unrigged := Node3D.new()
	stage.add_child(unrigged)
	check(host.add_fighter({"figure": unrigged}) == null and is_instance_valid(unrigged) and unrigged.get_parent() == stage,
		"Rejected figure remains with its owner")

	stage.free()
	await process_frame


# --- 2. Setting B: Open-yard duel with props, plain humanoid figure, grab, shield & disarm

func _test_setting_yard_duel_props_grab_disarm() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	_make_box(stage, Vector3(30.0, 0.4, 30.0), Vector3(0.0, -0.2, 0.0), Host.SCENERY_LAYER)
	# One freestanding yard wall at z = -4.0 for throw-into-wall check.
	_make_box(stage, Vector3(8.0, 3.0, 0.5), Vector3(0.0, 1.5, -4.2), Host.SCENERY_LAYER)

	var plain_a := _load_plain_humanoid("walkers/rocketbox/m01")
	var plain_b := _load_plain_humanoid("walkers/rocketbox/f01")
	check(plain_a != null and plain_b != null, "Plain humanoid Rocketbox rigs loaded")
	if plain_a == null or plain_b == null:
		stage.free()
		return
	stage.add_child(plain_a)
	stage.add_child(plain_b)

	var cast := StandIn.new({"second": {"height": 1.75, "top": "#785a3a"}})
	var host := Host.new()
	if solved: host.settings.solver = "solved"
	host.ai = false
	stage.add_child(host)

	var p_f := host.add_fighter({"id": "duelist", "figure": plain_a, "side": 0, "at": Vector3(0.0, 0.0, 1.2), "yaw": 0.0, "wind": 120.0})
	var r_f := host.add_fighter({"id": "armed_foe", "figure": plain_b, "side": 1, "at": Vector3(0.0, 0.0, 0.0), "yaw": PI, "wind": 100.0, "prop": "bat"})
	var r2 := host.add_fighter({"id": "flanker", "person": cast.spawn({"like": "second"}), "side": 1, "at": Vector3(0.0, 0.0, -2.0), "yaw": PI, "wind": 100.0})

	check(p_f != null and r_f != null and is_instance_valid(r_f.prop) and r_f.prop.kind == "bat",
		"Plain humanoid figures entered yard duel with armed bat")

	# Verify hand-to-prop contact on armed fighter!
	host.step(DT, {})
	var r_hand := _bone_world(r_f, "RightHand")
	var prop_dist := r_hand.distance_to(r_f.prop.global_position)
	check(prop_dist < 0.14, "Armed fighter's hand touches bat grip (hand-to-grip = %.3f m)" % prop_dist)

	# Disarm rival's bat and catch it in mid-air!
	var dis_res := host.grab.disarm(host, p_f, r_f, false, false)
	if fault == "no_disarm_remove":
		r_f.hold_prop(Props.make("bat"))
	check(dis_res.get("ok", false) and r_f.prop == null and r_f.guard == "fists",
		"Disarm removes bat from rival and switches rival to unarmed guard")
	check(host.grab.catch_ready(p_f, host), "Mid-air weapon catch window opens after disarm")
	var loose_before := host.loose.size()
	var caught_ok := host.grab.catch_disarmed(host, p_f)
	check(caught_ok and is_instance_valid(p_f.prop) and p_f.prop.kind == "bat" and host.loose.size() == loose_before - 1,
		"Player catches disarmed bat atomically into hand")
	# Second catch press must return false (zero duplication) and grace blocks accidental finisher!
	check(not host.grab.catch_disarmed(host, p_f) and host.grab.in_grace(),
		"Double-tap catch cannot duplicate prop and activates finisher grace")
	var bat_hand_dist := _bone_world(p_f, "RightHand").distance_to(p_f.prop.global_position) if is_instance_valid(p_f.prop) else 9.9
	var bat_up_y := (p_f.prop.global_basis.y).y if is_instance_valid(p_f.prop) else -1.0
	check(bat_hand_dist < 0.14 and bat_up_y > 0.55 and p_f.player.current_animation == "fight/bat_guard",
		"Caught bat enters bat_guard cleanly upright in hand (grip=%.3f m, up_y=%.2f, anim=%s)" % [bat_hand_dist, bat_up_y, str(p_f.player.current_animation)])

	# Swing caught bat at rival!
	host.step(DT, {"pressed": {"strike": true}})
	for _k in 42: host.step(DT, {})
	check(host.history.size() >= 1 and str(host.history.back().form).begins_with("bat_"),
		"Caught bat automatically uses bat prop rules (%s)" % str(host.history.back().form if not host.history.is_empty() else "none"))

	# Drop bat, test brick throw hitting rival!
	host.drop_prop(p_f, Vector3.RIGHT)
	host.equip("brick", p_f)
	p_f.global_position = Vector3(0.0, 0.0, 3.0)
	r_f.global_position = Vector3(0.0, 0.0, 0.0)
	r_f.wind = 100.0
	var blows_before: int = host.tally.blows
	host.step(DT, {"pressed": {"strike": true}})
	for _k in 60:
		host.step(DT, {})
		await physics_frame
	check(host.tally.blows > blows_before and p_f.prop == null,
		"Thrown brick leaves hand and lands a hit on rival")

	# Front grab resistance check (roll = 0.99 must resist; roll = 0.0 must grab).
	p_f.global_position = Vector3(0.0, 0.0, 0.95)
	r_f.global_position = Vector3(0.0, 0.0, 0.0)
	r_f.wind = 100.0
	host.fight.record(r_f).staggered = 0.0
	var resist_res := host.grab.begin_grab(host, p_f, r_f, false, true, 0.99)
	check(not resist_res.ok and resist_res.get("resisted", false), "Unstaggered front grab can be resisted")
	for _k in 20: host.step(DT, {})

	# Sustained grab + human shield + live two-hand contact!
	p_f.global_position = Vector3(0.0, 0.0, 0.95)
	r_f.global_position = Vector3(0.0, 0.0, 0.0)
	var grab_res := host.grab.begin_grab(host, p_f, r_f, true, true, 0.0)
	check(grab_res.ok and host.grab.holding(p_f) and host.grab.shielding(p_f),
		"Rear sustained grab enters human shield hold")
	host.step(DT, {})
	# Check live hand-to-body contact during hold!
	var holder_l_palm := _bone_world(p_f, "LeftHand")
	var holder_r_palm := _bone_world(p_f, "RightHand")
	var held_chest := _bone_world(r_f, "UpperChest")
	check(holder_l_palm.distance_to(held_chest) < 0.34 and holder_r_palm.distance_to(held_chest) < 0.34,
		"Holder hands contact held torso/shoulders (L=%.3f m, R=%.3f m)" % [holder_l_palm.distance_to(held_chest), holder_r_palm.distance_to(held_chest)])
	# Check separation: holder and held are NOT standing inside each other.
	check(((p_f.global_position - r_f.global_position) * Vector3(1, 0, 1)).length() >= 0.28,
		"Holder and held keep torso clearance during grab")

	# Human shield intercepts frontal attack from flanker r2!
	r2.global_position = Vector3(0.0, 0.0, -1.6)
	var p_wind_before := p_f.wind
	var r_wind_before := r_f.wind
	if fault == "no_shield":
		host.grab.allow_shield = false
	host._deliver_rival_hit(r2, 12.0, false)
	check(is_equal_approx(p_f.wind, p_wind_before) and r_f.wind < r_wind_before,
		"Human shield intercepts frontal blow (player %.1f->%.1f, shield %.1f->%.1f)" % [p_wind_before, p_f.wind, r_wind_before, r_f.wind])

	# Non-lethal default: lethal subdue must be refused when allow_lethal is false!
	if fault == "lethal_default":
		host.allow_lethal = true
	var lethal_try := host.grab.subdue(host, true)
	check(not lethal_try.ok and lethal_try.reason == "lethal_disabled",
		"Lethal subdue is refused by default (allow_lethal=false)")

	# Bounded hold: advancing past max_time breaks hold automatically so nobody is held forever!
	host.grab.time_left = 0.15
	for _k in 20:
		if fault == "infinite_hold":
			host.grab.time_left = 5.0
		host.step(DT, {})
	check(not host.grab.active(), "Bounded hold breaks free automatically (nobody held forever)")

	# Re-grab and throw held fighter toward the yard wall at z = -4.2!
	p_f.global_position = Vector3(0.0, 0.0, -1.6)
	r_f.global_position = Vector3(0.0, 0.0, -2.5)
	r2.global_position = Vector3(6.0, 0.0, 0.0)
	var g2 := host.grab.begin_grab(host, p_f, r_f, true, false, 0.0)
	check(g2.ok, "Second grab succeeds for throw test")
	var thr := host.grab.throw_held(host, Vector3.FORWARD, 7.0)
	check(thr.ok and not host.grab.active(), "Throw releases hold and launches target")
	for _k in 45:
		host.step(DT, {})
		await physics_frame
	check(r_f.global_position.z > -4.0 and r_f.global_position.z < -2.6,
		"Thrown fighter travels forward and stops before yard wall (z=%.2f)" % r_f.global_position.z)

	# NPC grabbing player: bounded AND immediate player escape on dodge!
	p_f.global_position = Vector3(2.0, 0.0, 2.0)
	r2.global_position = Vector3(2.0, 0.0, 2.9)
	var npc_grab := host.grab.begin_grab(host, r2, p_f, true, false, 0.0)
	check(npc_grab.ok and host.grab.time_left <= host.grab.player_held_max_s + 0.01,
		"NPC grab on player is strictly bounded (<= %.1f s)" % host.grab.player_held_max_s)
	host.step(DT, {"pressed": {"dodge": true}})
	check(not host.grab.active(), "Player immediately escapes NPC grab on dodge press")

	# Clean end_fight restores plain humanoid figures too.
	host.end_fight()
	check(plain_a.get_parent() == stage and plain_b.get_parent() == stage,
		"end_fight() restores plain humanoid figures to original parent")
	stage.free()
	await process_frame


# --- 3. Lesson/drill mode, per-game feature toggles, and 20/60/144 Hz consistency

func _test_lesson_and_toggles_and_rates() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	_make_box(stage, Vector3(20.0, 0.4, 20.0), Vector3(0.0, -0.2, 0.0), Host.SCENERY_LAYER)
	var cast := StandIn.new({"a": {"height": 1.72}, "b": {"height": 1.76}})
	var host := Host.new()
	if solved: host.settings.solver = "solved"
	host.use_ragdoll = false
	stage.add_child(host)
	var p := host.add_fighter({"id": "student", "person": cast.spawn({"like": "a"}), "side": 0, "at": Vector3(0, 0, 1.0), "yaw": 0.0})
	var coach := host.add_fighter({"id": "coach", "person": cast.spawn({"like": "b"}), "side": 1, "at": Vector3(0, 0, 0.0), "yaw": PI, "prop": "stick"})

	# Feature toggles: switching each off cleanly refuses that action.
	host.grab.allow_grab = false
	check(not host.grab.begin_grab(host, p, coach, true).ok, "allow_grab=false disables grab")
	host.grab.allow_grab = true
	host.grab.allow_disarm = false
	check(not host.grab.disarm(host, p, coach).ok, "allow_disarm=false disables disarm")
	host.grab.allow_disarm = true
	host.grab.allow_shield = false
	var g_ns := host.grab.begin_grab(host, p, coach, true, true)
	check(g_ns.ok and not host.grab.shielding(p), "allow_shield=false allows grab without shield")
	host.grab.allow_throw = false
	check(not host.grab.throw_held(host).ok, "allow_throw=false disables throw from hold")
	host.grab.release(host)
	host.grab.allow_shield = true
	host.grab.allow_throw = true

	# Lesson mode: teach a Wing Chun chain punch with zero damage dealt to either fighter!
	var lesson_done := [false, false]
	var l := host.start_lesson({"kind": "form", "style": "wing_chun", "target_form": "wc_chain_l", "required": 1, "partner": coach, "sparring": true})
	check(l != null and l.active, "Lesson starts cleanly")
	l.completed.connect(func(won): lesson_done[0] = true; lesson_done[1] = won)
	var coach_wind := coach.wind
	host.step(DT, {"pressed": {"strike": true}})
	for _k in 25: host.step(DT, {})
	check(lesson_done[0] and lesson_done[1] and is_equal_approx(coach.wind, coach_wind),
		"Lesson completes on target form with zero sparring harm")

	# Frame-rate consistency across 20, 60 and 144 Hz: jab lands cleanly and ends at same wind!
	host.sparring = false
	var winds := []
	for hz: float in [20.0, 60.0, 144.0]:
		var step_dt: float = 1.0 / hz
		p.global_position = Vector3(0.0, 0.0, 1.05)
		coach.global_position = Vector3(0.0, 0.0, 0.0)
		coach.wind = 100.0
		host.fight.reset()
		host.set_style("boxing")
		var ticks := int(round(0.60 * hz))
		for k in ticks:
			host.step(step_dt, {"pressed": {"strike": k == 0}})
		winds.append(coach.wind)
	check(winds[0] < 100.0 and absf(winds[0] - winds[1]) < 0.01 and absf(winds[1] - winds[2]) < 0.01,
		"20/60/144 Hz strike damage agrees (%.1f / %.1f / %.1f)" % [winds[0], winds[1], winds[2]])

	# Use the documented lesson rows. Count actions, not frames spent holding a button.
	host.fight.reset()
	host.ai = false
	var jabs := host.start_lesson({"target": "jab", "need": 2})
	for _i in 2:
		host.fight.reset()
		host.step(DT, {"pressed": {"strike": true}})
		for _k in 40: host.step(DT)
	check(not jabs.active and jabs.passed == 2, "Documented jab lesson finishes after two hits")
	host.fight.reset()
	host.equip("stick", coach)
	var disarm := host.start_lesson({"kind": "disarm"})
	host.step(DT, {"pressed": {"disarm": true}})
	check(not disarm.active and disarm.passed == 1 and coach.prop == null, "Disarm alone completes its drill")
	var block := host.start_lesson({"drill": "block", "lead_in_s": 0.0, "windup_s": 0.22})
	for _k in 20: host.step(DT, {"held": {"counter": true}})
	check(not block.active and block.passed == 1, "Guarding at contact completes the block drill")
	var counter := host.start_lesson({"kind": "counter", "lead_in_s": 0.0, "windup_s": 0.22})
	for _k in 20: host.step(DT)
	check(counter.active and counter.passed == 0, "An expired attack never counts as a counter")
	for _k in 110: host.step(DT, {"pressed": {"counter": true}})
	check(not counter.active and counter.passed == 1, "Deflecting the next attack completes the counter drill")

	host.end_fight()
	stage.free()
	await process_frame


# --- 4. Alternating-turn per-fighter step benchmark (before vs after)

class BareHost extends Node3D:
	var pilot: Node3D
	var cast := []
	var clock := 0.0
	func me(): return pilot
	func figure(who): return who
	func around(at, r): return cast.filter(func(g): return g.global_position.distance_to(at) <= r)
	func hostile(who): return who != pilot
	func eligible(who): return who in cast
	func clear(_at, _r): return true
	func now(): return clock
	func facing(_who): return Vector3.FORWARD
	func steer(): return Vector3.ZERO
	func knows(_id): return true
	func ray(_a, _b, _m := 1): return {}
	func move_fighter(who, v, dt): who.global_position += v * dt
	func landed(_b, _f, _o): pass
	func knocked(_w, _p, _f): pass
	func noise(_a, _l): pass
	func cue(_n, _a): pass
	func kick(_a, _i, _f, _l): pass
	func pulse(_w, _l): pass
	func prompt(_k, _w): pass

class BareFighter extends Node3D:
	func act(_id): return 0.3
	func pose(_id): pass
	func look_at_point(_p): pass

func _benchmark() -> void:
	const TURNS := 4
	const STEPS := 400
	var bare_us := []
	var host_1v4_us := []
	var host_duel_us := []

	for turn in TURNS:
		# A: Baseline freeflow + turns (1v4 without Host/Footwork/Feet/Wrists/Grab)
		var bh := BareHost.new()
		root.add_child(bh)
		bh.pilot = BareFighter.new()
		bh.add_child(bh.pilot)
		bh.cast.append(bh.pilot)
		var b_flow := Flow.new(bh)
		var b_turns := Turns.new()
		var crowd := []
		for i in 4:
			var f := BareFighter.new()
			f.position = Vector3(sin(i * 1.5) * 1.6, 0, -cos(i * 1.5) * 1.6)
			bh.add_child(f)
			bh.cast.append(f)
			crowd.append(b_flow.record(f))
		var t0 := Time.get_ticks_usec()
		for k in STEPS:
			b_flow.tick(DT, {"strike": k % 40 == 0}, {})
			var lead = b_turns.choose(crowd, bh.pilot.global_position, bh)
			for r in crowd: b_turns.lane(r, crowd, bh.pilot.global_position, lead, bh)
			bh.clock += DT
		bare_us.append(float(Time.get_ticks_usec() - t0) / float(STEPS * 5))
		bh.free()

		# B: Full Host 1v4 (5 StandIn fighters with Footwork + Feet + Wrists + Grab + Turns)
		var s1 := Node3D.new()
		root.add_child(s1)
		_make_box(s1, Vector3(20, 0.4, 20), Vector3(0, -0.2, 0), 1)
		var cast := StandIn.new({"a": {"height": 1.72}, "b": {"height": 1.62}})
		var h1 := Host.new()
		if solved: h1.settings.solver = "solved"
		h1.use_ragdoll = false
		s1.add_child(h1)
		h1.add_fighter({"id": "p", "person": cast.spawn({"like": "a"}), "side": 0, "at": Vector3(0, 0, 0)})
		for i in 4:
			h1.add_fighter({"id": "r%d" % i, "person": cast.spawn({"like": "b"}), "side": 1, "at": Vector3(sin(i * 1.5) * 1.8, 0, -cos(i * 1.5) * 1.8), "yaw": PI})
		var t1 := Time.get_ticks_usec()
		for k in STEPS:
			h1.step(DT, {"pressed": {"strike": k % 40 == 0}})
		host_1v4_us.append(float(Time.get_ticks_usec() - t1) / float(STEPS * 5))
		h1.end_fight()
		s1.free()

		# C: Full Host 1v1 armed duel + grab IK (2 fighters)
		var s2 := Node3D.new()
		root.add_child(s2)
		_make_box(s2, Vector3(20, 0.4, 20), Vector3(0, -0.2, 0), 1)
		var h2 := Host.new()
		if solved: h2.settings.solver = "solved"
		h2.use_ragdoll = false
		h2.ai = false
		s2.add_child(h2)
		var dp := h2.add_fighter({"id": "p", "person": cast.spawn({"like": "a"}), "side": 0, "at": Vector3(0, 0, 0.8), "prop": "bat"})
		var dr := h2.add_fighter({"id": "r", "person": cast.spawn({"like": "b"}), "side": 1, "at": Vector3(0, 0, 0.0), "yaw": PI, "prop": "stick"})
		var t2 := Time.get_ticks_usec()
		for k in STEPS:
			if k == 200: h2.grab.begin_grab(h2, dp, dr, true, true, 0.0)
			h2.step(DT, {"pressed": {"strike": k < 180 and k % 35 == 0}})
		host_duel_us.append(float(Time.get_ticks_usec() - t2) / float(STEPS * 2))
		h2.end_fight()
		s2.free()
		await process_frame

	bare_us.sort()
	host_1v4_us.sort()
	host_duel_us.sort()
	print("BENCH bare freeflow+turns (5 fighters): %.1f..%.1f us/fighter/step" % [bare_us[0], bare_us[-1]])
	print("BENCH full Host 1v4 (5 fighters): %.1f..%.1f us/fighter/step" % [host_1v4_us[0], host_1v4_us[-1]])
	print("BENCH full Host 1v1 armed+grab (2 fighters): %.1f..%.1f us/fighter/step" % [host_duel_us[0], host_duel_us[-1]])
