extends SceneTree
## Bodies that are worked out instead of played (addons/anka_world/fighting/solver), on invented people and ground.
##
## Three unlike skeletons, each at 1.55, 1.70 and 1.92 m, on a level floor, at a 15 cm kerb and on a flight of stairs:
##   standin     people/standin.gd: humanoid names, arms that hang at rest, bones between the joints
##   rocketbox   the skeleton of the Rocketbox adult with its prefixed names, made taller and shorter
##   plain       the same joints under raw names with long arms, short legs and broad shoulders, every bone bound
##               off its axes, and hung under a node that is turned (as an import leaves it)
## For every blow of the boxing book it is asked, from the bones as they are after People.Wrists had the last word
## and by nothing that the solver worked out itself:
##   - the knuckle is within 3 cm of where it was sent, and that far from the middle of the head or the trunk of the
##     other as the skin of that one is (the other's own bones say where that is)
##   - a shoe that stands does not move 5 mm while it stands
##   - no wrist is outside what People.Wrists allows, on any tick
##   - no node and no bone was scaled
## Then: answers to a blow and both guards, skeletons without toes, collars or fingers, other names, the four levels
## of detail, letting a People.Controller have the body back, no object more after 600 ticks, and a fighting/host.gd
## with solved fighters, with one of each kind, and with none.
##
## Blows that were sent to the trunk because no arm reaches the head, and blows that did not arrive, are counted and
## printed. Nothing is left out without being counted.
##
##   -- --fault <id>   calibration, targeting, foot_lock, wrist, scale, leak, handoff or lod: breaks one thing by hand.
##                     The run must then fail.
##   -- --bench        microseconds for one fighter and one tick at each level, over alternating turns
##   -- --only <part>  matrix, answers, missing, names, lods, controller, objects or host
##   -- --list         one line for every blow: how far the knuckle was from where it was sent and from the skin

const Solver := preload("res://addons/anka_world/fighting/solver/solver.gd")
const Rig := preload("res://addons/anka_world/fighting/solver/rig.gd")
const Book := preload("res://addons/anka_world/fighting/book.gd")
const Host := preload("res://addons/anka_world/fighting/host.gd")
const Motions := preload("res://addons/anka_world/fighting/motions.gd")
const Props := preload("res://addons/anka_world/fighting/props.gd")
const StandIn := preload("res://addons/anka_world/people/standin.gd")
const Controller := preload("res://addons/anka_world/people/controller.gd")
const Wrists := preload("res://addons/anka_world/people/wrists.gd")

const DT := 1.0 / 60.0
const HEIGHTS := [1.55, 1.70, 1.92]
const KINDS := ["standin", "rocketbox", "plain"]
const GROUNDS := ["floor", "kerb", "stairs"]
const BLOWS := ["jab", "cross", "hook", "rib", "rising", "smash", "drive", "turn_left", "turn_right"]
const ANSWERS := ["flinch", "rock", "fold", "lifted", "buckle", "reel_left", "reel_right", "brace", "slip_left", "slip_right", "dodge"]
## Metres: how near the knuckle has to be, and how far a shoe that stands may move.
const NEAR := 0.03
const STAYS := 0.005
## A kerb 15 cm high across the way, and stairs of 15 cm by 32 cm going up along +Z.
const KERB := 0.15
const KERB_Z := 0.42
const RISER := 0.15
const TREAD := 0.32
const STAIR_Z := 0.2
## From the middle of the head and of the trunk to the skin, in metres of the reference body (solver/hands.gd).
const SKIN_HEAD := 0.139
const SKIN_BODY := 0.186

var fault := ""
var only := ""
var bench := false
var list := false
var passed := 0
var failed := 0
var book: Book
var bodies: Array = []
var _m01: Skeleton3D
var _m01_root: Node3D
var _cast: StandIn
var _counts := {"blows": 0, "to_body": 0, "missed": 0, "short": 0, "late": 0, "stood": 0}
var _worst := {"sent": 0.0, "skin": 0.0, "shoe": 0.0, "flex": 0.0, "side": 0.0, "twist": 0.0}
var _leak: Array = []


## One of the invented people: the figure, its skeleton, its solver, and what the test knows of it without the solver.
class Body:
	var kind := ""
	var fig: Node3D
	var sk: Skeleton3D
	var s: Solver
	var names := {}
	var scale := 1.0
	var print_at: Array[Vector3] = [Vector3.INF, Vector3.INF]
	var print_of := [-1, -1]


func check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		push_error("SOLVER FAIL: " + label)
	return ok


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--fault")
	if at >= 0 and at + 1 < args.size(): fault = args[at + 1]
	at = args.find("--only")
	if at >= 0 and at + 1 < args.size(): only = args[at + 1]
	bench = args.has("--bench")
	list = args.has("--list")
	# Nothing may be put anywhere in the world before the root is in the tree.
	_run.call_deferred()


func _wants(part: String) -> bool: return only == "" or only == part


func _run() -> void:
	await process_frame
	book = Book.new()
	_cast = StandIn.new({"a": {"height": 1.55}, "b": {"height": 1.70}, "c": {"height": 1.92}})
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(FileAccess.get_file_as_bytes("res://assets/walkers/rocketbox/m01.glb.bin"), "", state) == OK:
		_m01_root = doc.generate_scene(state)
		_m01 = _m01_root.find_children("*", "Skeleton3D", true, false)[0]
	if not check(_m01 != null, "the Rocketbox adult is there to take a skeleton from"):
		_end()
		return
	if bench:
		_bench()
		_end(true)
		return
	_book()
	if _wants("matrix"): _matrix()
	if _wants("answers"): _answers()
	if _wants("missing"): _missing()
	if _wants("names"): _other_names()
	if _wants("lods"): _lods()
	if _wants("controller"): _controller()
	if _wants("objects"): _objects()
	if _wants("host"): await _host()
	_unscaled()
	print("blows %d, sent to the trunk because the head was out of reach %d, did not arrive %d, shoes that could not stay %d, went on without the host %d" % [_counts.blows, _counts.to_body, _counts.missed, _counts.short, _counts.late])
	print("ticks on which a shoe stood on the print of the tick before: %d" % _counts.stood)
	print("worst: knuckle from where it was sent %.1f mm, from the skin %.1f mm, a standing shoe %.2f mm, wrist %.0f/%.0f/%.0f of %.0f/%.0f/%.0f degrees" % [_worst.sent * 1000.0, _worst.skin * 1000.0, _worst.shoe * 1000.0, _worst.flex, _worst.side, _worst.twist, Wrists.FLEX.y, Wrists.SIDE.y, Wrists.TWIST.y])
	_end()


func _end(quiet := false) -> void:
	for b: Body in bodies:
		if is_instance_valid(b.fig): b.fig.free()
	bodies.clear()
	if is_instance_valid(_m01_root): _m01_root.free()
	Motions.clear_cache()
	Props.clear_cache()
	if not quiet:
		if failed == 0: print("ANKA SOLVER OK: checks=%d failed=0 skipped=0" % passed)
		else: print("ANKA SOLVER FAILED: checks=%d failed=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)


# --- invented people

func _dropped(bone: String, drop: Array) -> bool:
	if "toes" in drop and bone.ends_with("Toes"): return true
	if "collar" in drop and bone.ends_with("Shoulder"): return true
	if "forearm" in drop and bone.ends_with("LowerArm"): return true
	if "fingers" in drop:
		for finger in ["Thumb", "Index", "Middle", "Ring", "Little"]:
			if bone.contains(finger): return true
	return false


# The skeleton of the Rocketbox adult as another body: `height` in metres, `arms`, `legs` and `wide` against its own,
# `names` as Rig.names() takes them, `twist` a seed that binds every bone off its axes, `holder` a node between the
# figure and the skeleton, `drop` bones that this one lacks. These are other bones, not a node that is scaled.
func _variant(how: Dictionary) -> Node3D:
	var k := float(how.get("height", 1.81)) / 1.81
	var arms := float(how.get("arms", 1.0))
	var legs := float(how.get("legs", 1.0))
	var wide := float(how.get("wide", 1.0))
	var drop: Array = how.get("drop", [])
	var usual: Dictionary = Rig.names("humanoid")
	var named: Dictionary = Rig.names(how.get("names", "humanoid"))
	var called := {}
	for id in usual: called[usual[id]] = named[id]
	var hips_y := _m01.get_bone_global_rest(_m01.find_bone("Hips")).origin.y
	var rng := RandomNumberGenerator.new()
	rng.seed = int(how.get("twist", 0))
	var fig := Node3D.new()
	var under: Node3D = fig
	var back := Transform3D.IDENTITY
	if how.has("holder"):
		under = Node3D.new()
		under.transform = how.holder
		fig.add_child(under)
		back = (how.holder as Transform3D).affine_inverse()
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	under.add_child(sk)
	var rests := {}
	var index := {}
	for b in _m01.get_bone_count():
		var bone := _m01.get_bone_name(b)
		if _dropped(bone, drop): continue
		var p := _m01.get_bone_global_rest(b).origin
		var side := "Left" if bone.begins_with("Left") else ("Right" if bone.begins_with("Right") else "")
		if bone.contains("Leg") or bone.contains("Foot") or bone.contains("Toes"):
			p.y *= legs
		else:
			var lift := hips_y * (legs - 1.0)
			if side == "": p.y += lift
			elif bone.ends_with("Shoulder"): p = Vector3(p.x * wide, p.y + lift, p.z)
			else:
				var socket := _m01.get_bone_global_rest(_m01.find_bone(side + "UpperArm")).origin
				p = Vector3(socket.x * wide, socket.y + lift, socket.z) + (p - socket) * arms
		p *= k
		var turn := Basis.IDENTITY
		if how.has("twist"): turn = Basis.from_euler(Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6)))
		var rest := back * Transform3D(turn, p)
		var above := _m01.get_bone_parent(b)
		while above >= 0 and not index.has(above): above = _m01.get_bone_parent(above)
		sk.add_bone(str(called.get(bone, bone)))
		var i := sk.get_bone_count() - 1
		if above >= 0:
			sk.set_bone_parent(i, index[above])
			sk.set_bone_rest(i, (rests[index[above]] as Transform3D).affine_inverse() * rest)
		else: sk.set_bone_rest(i, rest)
		rests[i] = rest
		index[b] = i
	sk.reset_bone_poses()
	return fig


func _figure(kind: String, height: float, more := {}) -> Node3D:
	match kind:
		"standin":
			return _cast.figure({"like": "a" if height < 1.6 else ("b" if height < 1.8 else "c")})
		"rocketbox":
			return _variant({"height": height, "names": "rocketbox"}.merged(more, true))
	return _variant({"height": height, "names": "raw", "arms": 1.1, "legs": 0.94, "wide": 1.08, "twist": 7 + int(height * 100.0),
		"holder": Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.UP, 0.4), Vector3(0.0, 0.0, 0.0))}.merged(more, true))


func _body(kind: String, height: float, more := {}, must := true) -> Body:
	var b := Body.new()
	b.kind = "%s %.2f" % [kind, height]
	b.fig = _figure(kind, height, more)
	root.add_child(b.fig)
	bodies.append(b)
	b.sk = b.fig.find_children("*", "Skeleton3D", true, false)[0]
	b.s = Solver.new()
	var ok := b.s.setup(b.sk, b.fig)
	if must: check(ok, "%s is taken by the solver" % b.kind)
	if not ok: return b
	b.names = b.s.rig.map
	# How tall this one is against the reference body, from its own head at rest.
	b.scale = (_to_fig(b) * b.sk.get_bone_global_rest(_bone(b, "Head")).origin).y / 1.587
	if fault == "calibration": b.s.rig.scale *= 1.06
	if fault == "wrist": b.s.limits = false
	return b


# --- what the bones say, without the solver

func _bone(b: Body, joint: String) -> int: return b.sk.find_bone(str(b.names.get(joint, "")))


func _first(b: Body, joints: Array) -> int:
	for joint: String in joints:
		if _bone(b, joint) >= 0: return _bone(b, joint)
	return -1


func _to_fig(b: Body) -> Transform3D: return b.fig.global_transform.affine_inverse() * b.sk.global_transform


func _at(b: Body, bone: int) -> Vector3: return b.sk.global_transform * b.sk.get_bone_global_pose(bone).origin


# A point that lies at `rest` in the skeleton when nothing is posed, as the bone carries it now, in the world.
func _carried(b: Body, bone: int, rest: Vector3) -> Vector3:
	return b.sk.global_transform * (b.sk.get_bone_global_pose(bone) * (b.sk.get_bone_global_rest(bone).affine_inverse() * rest))


# The knuckle of the middle finger. A hand without fingers has it on from the wrist as the forearm goes.
func _knuckle(b: Body, side: int) -> Vector3:
	var s := "L" if side == 1 else "R"
	var middle := _bone(b, s + " Finger2")
	if middle >= 0: return _at(b, middle)
	var hand := _bone(b, s + " Hand")
	var wrist := b.sk.get_bone_global_rest(hand).origin
	var elbow := b.sk.get_bone_global_rest(_bone(b, s + " Forearm")).origin
	return _carried(b, hand, wrist + (wrist - elbow).normalized() * Rig.KNUCKLE * b.scale)


# The middle of the head a little under its crown, or of the trunk between breastbone and belly.
func _zone(b: Body, low: bool) -> Vector3:
	if low:
		return _at(b, _first(b, ["Spine2", "Neck", "Head"])).lerp(_at(b, _first(b, ["Spine1", "Spine", "Pelvis"])), 0.45)
	var head := _bone(b, "Head")
	var up := _to_fig(b).basis.inverse() * (Vector3(0.0, 0.085, 0.02) * b.scale)
	return _carried(b, head, b.sk.get_bone_global_rest(head).origin + up) - Vector3.UP * (0.043 * b.scale)


func _finite(b: Body) -> bool:
	for i in b.sk.get_bone_count():
		if not b.sk.get_bone_pose(i).is_finite(): return false
	return true


# --- ground

func _ground(kind: String) -> Callable:
	match kind:
		"kerb": return func(at: Vector3) -> float: return KERB if at.z > KERB_Z else 0.0
		"stairs": return func(at: Vector3) -> float: return clampf(floorf((at.z - STAIR_Z) / TREAD) + 1.0, 0.0, 40.0) * RISER
	return func(_at: Vector3) -> float: return 0.0


func _put(b: Body, z: float, yaw: float, ground: Callable) -> void:
	b.fig.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(0.0, ground.call(Vector3(0.0, 0.0, z)), z))
	b.s.floor_at = ground


# --- one tick of one body, and what is asked on every tick

func _tick(b: Body, label: String) -> void:
	var s := b.s
	if fault == "foot_lock":
		for i in 2:
			if s.reach.planted[i]: s.reach.anchor[i] += Vector3(0.0015, 0.0, 0.0)
	s.step(DT)
	s.observe()
	# Wrists: People.Wrists says how each is turned, and how far that may go.
	for side in ["right", "left"]:
		var a: Dictionary = s.wrists.angles(side)
		_worst.flex = maxf(_worst.flex, absf(a.flex))
		_worst.side = maxf(_worst.side, absf(a.side))
		_worst.twist = maxf(_worst.twist, absf(a.twist))
		if absf(a.flex) > Wrists.FLEX.y + 0.5 or absf(a.side) > Wrists.SIDE.y + 0.5 or absf(a.twist) > Wrists.TWIST.y + 0.5:
			check(false, "%s: the %s wrist is inside its limits (%.0f, %.0f, %.0f degrees)" % [label, side, a.flex, a.side, a.twist])
	# Shoes: while one stands on the same print, its ankle stays.
	for i in 2:
		var ankle := _at(b, _bone(b, ("L" if i == 1 else "R") + " Foot"))
		if not s.reach.planted[i] or s.reach.serial[i] != b.print_of[i]:
			b.print_of[i] = s.reach.serial[i] if s.reach.planted[i] else -1
			b.print_at[i] = ankle
			continue
		var moved := ankle.distance_to(b.print_at[i])
		_counts.stood += 1
		_worst.shoe = maxf(_worst.shoe, moved)
		if moved > STAYS:
			check(false, "%s: a shoe that stands stays (%.1f mm)" % [label, moved * 1000.0])
			b.print_at[i] = ankle


func _meet(a: Body, b: Body) -> void:
	a.s.other = b.s.view
	b.s.other = a.s.view
	a.s.reader = b.s.view
	b.s.reader = a.s.view
	for body: Body in [a, b]:
		body.s.reset()
		body.print_of = [-1, -1]
		body.s.observe()


# A blow from `a` on `b` as the book has it. True when it arrived where the test can find it.
func _blow(a: Body, b: Body, ground_kind: String, form: String, turned_about := false) -> bool:
	var label := "%s on %s, %s, %s" % [a.kind, b.kind, ground_kind, form]
	var ground := _ground(ground_kind)
	var row: Dictionary = book.solved(form)
	# `a` looks up the stairs and over the kerb, or down them when the two are turned about.
	var z_a := 2.0 if turned_about else 0.0
	var way := -1.0 if turned_about else 1.0
	_put(a, z_a, PI if turned_about else 0.0, ground)
	_put(b, z_a + way * 1.1, 0.0 if turned_about else PI, ground)
	_meet(a, b)
	# Twice, because how far apart the two are to stand depends on how they stand: then both are left to settle, and
	# nobody is put anywhere again. A body that is moved just before a blow is still catching up with its feet.
	for again in 2:
		_put(b, z_a + way * a.s.spacing(row, b.s.view), 0.0 if turned_about else PI, ground)
		_meet(a, b)
		for i in 12 + 18 * again:
			_tick(b, label)
			_tick(a, label)
	var before := a.s.touched
	var lows := a.s.downgrades
	var misses := a.s.misses
	var shorts := a.s.reach.short
	if a.s.start(form, row) <= 0.0:
		return check(false, label + ": the solver begins it")
	a.s.commit_line()
	var arrived := false
	for i in 70:
		# The one who is struck first, then the one who strikes: the fist meets the other as that one is drawn.
		_tick(b, label)
		if fault == "targeting":
			b.s.view.head += Vector3(0.0, 0.08, 0.0)
			b.s.view.chest += Vector3(0.0, 0.08, 0.0)
			b.s.view.belly += Vector3(0.0, 0.08, 0.0)
		_tick(a, label)
		if a.s.touched == before or arrived: continue
		arrived = true
		_counts.blows += 1
		_counts.to_body += a.s.downgrades - lows
		var side: int = a.s.view.limb
		var knuckle := _knuckle(a, side)
		var sent := knuckle.distance_to(a.s.struck_goal)
		var skin := (SKIN_BODY if a.s.low else SKIN_HEAD) * b.scale
		var off := absf(knuckle.distance_to(_zone(b, a.s.low)) - skin)
		if a.s.misses > misses:
			# The solver says itself that this one did not arrive. It is counted, and it is a failure on ground on
			# which every arm reaches.
			_counts.missed += 1
			check(ground_kind == "stairs", "%s: arrives (the solver says it is %.0f mm short)" % [label, sent * 1000.0])
			continue
		_worst.sent = maxf(_worst.sent, sent)
		_worst.skin = maxf(_worst.skin, off)
		if list: print("%-58s sent %5.1f mm  skin %5.1f mm  %s" % [label, sent * 1000.0, off * 1000.0, "trunk" if a.s.low else "head"])
		check(sent < NEAR, "%s: the knuckle is where it was sent (%.1f mm)" % [label, sent * 1000.0])
		check(off < NEAR, "%s: the knuckle is on the skin of the other (%.1f mm off)" % [label, off * 1000.0])
	_counts.short += a.s.reach.short - shorts
	check(arrived, label + ": lands")
	check(_finite(a) and _finite(b), label + ": every bone is a number")
	return arrived


func _book() -> void:
	for form: String in BLOWS:
		var row: Dictionary = book.solved(form)
		check(row.get("family", "") == "hand" and float(row.get("lands", 0.0)) > 0.0, "the book says how %s is worked out" % form)
	check(book.solved("parry").is_empty() and book.solved("opened").is_empty(), "parry and opened stay clips")
	check(book.templates.size() == 73 and book.solved("backfist").is_empty(), "73 templates are there and none is played unless a book names it")
	check(book.moves.has("jab") and not book.moves.has("backfist"), "the templates made no clip")
	check(is_equal_approx(book.timing("jab").x, 0.16) and is_equal_approx(book.timing("jab", true).x, 0.149), "one row says when a jab lands, as a clip and as it is solved")
	check(Book.new(true).solved("jab").is_empty(), "the other stance is played from clips")


func _matrix() -> void:
	for kind: String in KINDS:
		var line: Array[Body] = []
		for h: float in HEIGHTS: line.append(_body(kind, h))
		for ground: String in GROUNDS:
			for i in HEIGHTS.size():
				# 1.55 strikes 1.70, 1.70 strikes 1.92 and 1.92 strikes 1.55. The middle one looks the other way:
				# down the stairs and off the kerb.
				for form: String in BLOWS: _blow(line[i], line[(i + 1) % 3], ground, form, i == 1)
		# And somebody of another kind.
		var other := _body(KINDS[(KINDS.find(kind) + 1) % 3], 1.70)
		_blow(line[0], other, "floor", "cross")
		_blow(other, line[2], "kerb", "hook")


func _answers() -> void:
	var a := _body("standin", 1.70)
	var b := _body("plain", 1.92)
	var ground := _ground("floor")
	_put(a, 0.0, 0.0, ground)
	_put(b, 1.1, PI, ground)
	_meet(a, b)
	for raised in ["fists", "block", ""]:
		a.s.raised = raised
		b.s.raised = raised
		for i in 40:
			_tick(a, "guard " + raised)
			_tick(b, "guard " + raised)
	a.s.raised = "fists"
	b.s.raised = "fists"
	for form: String in ANSWERS:
		var row: Dictionary = book.solved(form)
		for body: Body in [a, b]:
			var long := body.s.start(form, row)
			check(long > 0.0, "%s begins %s" % [body.kind, form])
			body.s.recoil(Vector3(0.0, 0.0, 1.0 if body == b else -1.0), 1.0, form != "fold", 1.0)
			for i in int(long / DT) + 12: _tick(body, "%s, %s" % [body.kind, form])
			check(_finite(body), "%s after %s: every bone is a number" % [body.kind, form])
	# People.Wrists has the last word: a hand that something bends too far after the solver is brought back.
	var hand := _bone(a, "L Hand")
	for i in 30:
		a.s.limits = false
		a.s.step(DT)
		a.sk.set_bone_pose_rotation(hand, a.sk.get_bone_pose_rotation(hand) * Quaternion(Vector3.RIGHT, 1.5))
		if fault != "wrist": a.s.wrists.limit()
		var bent: Dictionary = a.s.wrists.angles("left")
		if absf(bent.flex) > Wrists.FLEX.y + 0.5 or absf(bent.side) > Wrists.SIDE.y + 0.5 or absf(bent.twist) > Wrists.TWIST.y + 0.5:
			check(false, "a wrist that was bent too far is brought back (%.0f, %.0f, %.0f degrees)" % [bent.flex, bent.side, bent.twist])
			break
	a.s.limits = true
	passed += 1


func _missing() -> void:
	var whole := _body("rocketbox", 1.81)
	for drop: Array in [["toes"], ["collar"], ["fingers"], ["toes", "collar", "fingers"]]:
		var a := _body("plain", 1.70, {"drop": drop})
		a.kind += " without " + ", ".join(drop)
		if not a.s.ok: continue
		check(("toes" in drop) == bool(a.s.rig.lacks_toes[0]) and ("collar" in drop) == bool(a.s.rig.lacks_collar[1]) and ("fingers" in drop) == bool(a.s.rig.lacks_fingers[0]), a.kind + ": the solver knows what is not there")
		_blow(a, whole, "floor", "jab")
		_blow(a, whole, "kerb", "hook")
		_blow(whole, a, "floor", "cross")
	var none := _body("rocketbox", 1.70, {"drop": ["forearm"]}, false)
	check(not none.s.ok and not none.s.step(DT), "a skeleton without forearms is refused, and nothing is done to it")


func _other_names() -> void:
	var usual := _body("rocketbox", 1.70, {"names": "humanoid"})
	for names in ["raw", "raw_bip", "rocketbox"]:
		var a := _body("rocketbox", 1.70, {"names": names})
		a.kind += " named " + str(names)
		if a.s.ok: _blow(a, usual, "floor", "rib")
	# Names of one's own.
	var own := {}
	var from: Dictionary = Rig.names("raw")
	for id in from: own[id] = "my_" + str(from[id]).replace(" ", "_")
	var fig := _variant({"height": 1.70, "names": own})
	root.add_child(fig)
	var s := Solver.new()
	check(s.setup(fig.find_children("*", "Skeleton3D", true, false)[0], fig, {"names": own}), "a skeleton with names of its own is taken when they are given")
	check(s.wrists.hands.size() == 2, "and People.Wrists finds its hands by the same names")
	fig.free()


func _lods() -> void:
	var a := _body("standin", 1.70)
	var b := _body("rocketbox", 1.70)
	var ground := _ground("floor")
	var row: Dictionary = book.solved("cross")
	for lod in [Solver.FULL, Solver.NEAR, Solver.FAR, Solver.OFF]:
		var label: String = "level " + ["FULL", "NEAR", "FAR", "OFF"][lod]
		_put(a, 0.0, 0.0, ground)
		_put(b, 1.1, PI, ground)
		_meet(a, b)
		_put(b, a.s.spacing(row, b.s.view), PI, ground)
		a.s.lod = Solver.FULL
		for i in 20:
			_tick(b, label)
			_tick(a, label)
		a.s.lod = Solver.FULL if fault == "lod" else lod
		a.sk.reset_bone_poses()
		var before := a.s.touched
		a.s.start("cross", row)
		a.s.recoil(Vector3(0.0, 0.0, -1.0), 1.0, true, 1.0)
		var wrote := 0
		var still := true
		var nodded := false
		var landed_near := INF
		for i in 50:
			_tick(b, label)
			var was := a.s.touched
			if a.s.step(DT): wrote += 1
			a.s.observe()
			for bone in a.sk.get_bone_count():
				if a.sk.get_bone_pose_rotation(bone).is_equal_approx(a.sk.get_bone_rest(bone).basis.get_rotation_quaternion()): continue
				still = false
				if bone == _bone(a, "Head"): nodded = true
			if a.s.touched != was and a.s.struck_goal.is_finite() and a.s.owned: landed_near = _knuckle(a, a.s.view.limb).distance_to(a.s.struck_goal)
		check(a.s.touched == before + 1, label + ": the clock runs and the blow lands once")
		match lod:
			Solver.FULL: check(wrote == 50 and landed_near < NEAR, label + ": every tick is worked out (%d of 50, %.1f mm)" % [wrote, landed_near * 1000.0])
			Solver.NEAR: check(wrote == 50 and landed_near < NEAR and _finite(a), label + ": every tick has a body, and the blow is worked out when it lands (%.1f mm)" % (landed_near * 1000.0))
			Solver.FAR: check(wrote == 0 and nodded and not a.s.owned, label + ": the body is left alone but for a head that nods to a blow")
			Solver.OFF: check(wrote == 0 and still and not a.s.owned, label + ": no bone is touched")
	a.s.lod = Solver.FULL


# A People.Controller that is alive and on foot lets the solver have the body and takes it back.
func _controller() -> void:
	var person := Controller.new()
	root.add_child(person)
	var body := _cast.figure({"like": "b"})
	person.setup(body, body.player.get_animation_library(""), func(_at: Vector3) -> float: return 0.0)
	person.global_position = Vector3(3.0, 0.0, 0.0)
	for i in 30: person.step(DT)
	var b := Body.new()
	b.kind = "controller"
	b.fig = person.figure
	b.sk = person.skeleton
	b.s = Solver.new()
	b.names = Rig.names("humanoid")
	var hands_down := _at(b, _bone(b, "L Hand")).y
	check(b.s.setup(person.skeleton, person.figure, {"wrists": person.wrists, "seed": 0}), "the skeleton of a controller is taken")
	var before := person.perform
	check(b.s.join(person) and not b.s.limits, "the solver joins the controller, which limits the wrists itself")
	var feet := [_bone(b, "L Foot"), _bone(b, "R Foot")]
	var moved := 0.0
	var was: Array[Vector3] = [Vector3.INF, Vector3.INF]
	for i in 120:
		b.s.engage = minf(1.0, i / 12.0)
		person.step(DT)
		b.s.observe()
		for k in 2:
			var ankle := _at(b, feet[k])
			if was[k].is_finite(): moved = maxf(moved, ankle.distance_to(was[k]))
			was[k] = ankle
	check(b.s.owned and _at(b, _bone(b, "L Hand")).y > hands_down + 0.35, "inside the controller the guard is up (owned %s, the hand at %.2f m against %.2f m hanging, style %d)" % [b.s.owned, _at(b, _bone(b, "L Hand")).y, hands_down, b.s.style])
	check(moved < 0.05, "taking the body over did not throw a shoe anywhere (%.1f mm in one tick)" % (moved * 1000.0))
	b.s.start("jab", book.solved("jab"))
	for i in 40: person.step(DT)
	check(b.s.touched == 1 and _finite(b), "a blow inside the controller lands")
	# And back. The shoes are handed over where they stand.
	for k in 2: was[k] = _at(b, feet[k])
	b.s.leave()
	if fault == "handoff": person.feet.reset()
	var jump := 0.0
	var frozen := true
	var left := _at(b, _bone(b, "L Hand"))
	for i in 120:
		person.step(DT)
		for k in 2:
			var ankle := _at(b, feet[k])
			if i == 0: jump = maxf(jump, ankle.distance_to(was[k]))
			was[k] = ankle
		if i > 0 and _at(b, _bone(b, "L Hand")).distance_to(left) > 0.2: frozen = false
		if not _finite(b):
			check(false, "every bone is a number after the solver let go")
			break
	check(person.perform == before and not b.s.owned, "the controller has its own `perform` back")
	check(jump < 0.03, "the shoes are where the solver left them on the first tick after (%.1f mm)" % (jump * 1000.0))
	check(not frozen and _at(b, _bone(b, "L Hand")).y < hands_down + 0.12, "no guard stays frozen: the hands are down again")
	var off := 0.0
	for leg in person.feet.legs: off = maxf(off, (leg.offset as Vector3).length())
	check(off < 0.12, "and the shoes have gone back under the body by a step (%.0f mm off)" % (off * 1000.0))
	person.free()


func _objects() -> void:
	var a := _body("standin", 1.70)
	var b := _body("plain", 1.55)
	var ground := _ground("kerb")
	_put(a, 0.0, 0.0, ground)
	_put(b, 1.1, PI, ground)
	_meet(a, b)
	var order := [a, b]
	# Once through everything first: what is made once is made.
	for round in 2:
		if round == 1: _leak.clear()
		var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
		for i in 600:
			if i % 50 == 0:
				var who: Body = order[(i / 50) % 2]
				var whom: Body = order[1 - (i / 50) % 2]
				who.s.start(BLOWS[(i / 50) % BLOWS.size()], book.solved(BLOWS[(i / 50) % BLOWS.size()]))
				whom.s.start(ANSWERS[(i / 50) % ANSWERS.size()], book.solved(ANSWERS[(i / 50) % ANSWERS.size()]))
				whom.s.recoil(Vector3(0.0, 0.0, 1.0), 0.8, true, 1.0)
			if fault == "leak" and round == 1: _leak.append(RefCounted.new())
			for body: Body in order:
				body.s.lod = (i / 150) % 4
				body.s.step(DT)
				body.s.observe()
		if round == 1:
			var grew := Performance.get_monitor(Performance.OBJECT_COUNT) - objects
			check(grew == 0.0, "600 ticks of two fighters at all four levels leave no object behind (%d more)" % int(grew))
	a.s.lod = Solver.FULL
	b.s.lod = Solver.FULL
	_leak.clear()


# --- inside fighting/host.gd: solved, mixed, and not at all

func _bone_world(f: Host.Fighter, bone: String) -> Vector3:
	return f.skeleton.global_transform * f.skeleton.get_bone_global_pose(f.skeleton.find_bone(bone)).origin


func _host() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var cast := StandIn.new({"hero": {"height": 1.74}, "short": {"height": 1.56}, "tall": {"height": 1.9}})
	# Not at all: a host as it always was has no solver anywhere.
	var plain := Host.new()
	plain.use_ragdoll = false
	plain.floor_at = func(_at: Vector3) -> float: return 0.0
	stage.add_child(plain)
	var p0 := plain.add_fighter({"id": "p0", "figure": cast.figure({"like": "hero"}), "side": 0, "at": Vector3(20.0, 0.0, 1.2)})
	var p1 := plain.add_fighter({"id": "p1", "figure": cast.figure({"like": "short"}), "side": 1, "at": Vector3(20.0, 0.0, 0.0), "yaw": PI})
	for i in 30: plain.step(DT, {})
	check(plain.settings.solver == "clips" and p0.solver == null and p1.solver == null and plain.solver_report().solved == 0, "a host that was asked for nothing has no solver")
	plain.end_fight()
	plain.free()

	var host := Host.new()
	host.use_ragdoll = false
	host.ai = false
	host.floor_at = func(_at: Vector3) -> float: return 0.0
	stage.add_child(host)
	var hero := host.add_fighter({"id": "hero", "figure": cast.figure({"like": "hero"}), "side": 0, "at": Vector3(0.0, 0.0, 1.3), "solver": true, "wind": 400.0})
	# One who is played from clips, and one who is worked out.
	var clip := host.add_fighter({"id": "clip", "figure": cast.figure({"like": "short"}), "side": 1, "at": Vector3(0.0, 0.0, 0.0), "yaw": PI, "wind": 400.0})
	var rival := host.add_fighter({"id": "rival", "figure": cast.figure({"like": "tall"}), "side": 1, "at": Vector3(1.3, 0.0, 0.7), "yaw": PI, "solver": true, "wind": 400.0})
	check(hero.solved and rival.solved and not clip.solved and clip.solver != null, "one fighter of three was not asked to be worked out, and is still seen by the others")
	host.set_style("boxing")
	for i in 30: host.step(DT, {})
	check(hero.solves >= 1.0 and hero.solver.owned and rival.solver.owned and not clip.solver.owned, "the solver has the bodies that asked for it and leaves the other to its clip")
	check(_bone_world(hero, "LeftHand").y > 1.1, "the solved guard is up")

	# The one played strikes the one who is played from clips: the blow does what it does on the tick on which the
	# fist is there, once.
	var landed := 0
	for blow in 3:
		var blows: int = host.tally.blows
		var touched := hero.solver.touched
		host.step(DT, {"pressed": {"strike": true}})
		for i in 45:
			var was := hero.solver.touched
			var count: int = host.tally.blows
			host.step(DT, {})
			if hero.solver.touched == was: continue
			landed += 1
			var side := "Left" if hero.solver.view.limb == 1 else "Right"
			var knuckle := _bone_world(hero, side + "MiddleProximal")
			var sent := knuckle.distance_to(hero.solver.struck_goal)
			check(host.tally.blows == count + 1, "blow %d: it counts on the tick on which the fist arrives" % blow)
			check(sent < NEAR, "blow %d in the host: the knuckle is where it was sent (%.1f mm)" % [blow, sent * 1000.0])
			check((host.history[-1].form as String) == hero.solver.action or hero.solver.action == "", "blow %d: the host and the solver mean the same blow" % blow)
		check(host.tally.blows == blows + 1 and hero.solver.touched == touched + 1, "blow %d landed once (%d in the host, %d in the solver)" % [blow, host.tally.blows - blows, hero.solver.touched - touched])
	check(landed == 3, "three blows of the one played landed")

	# Rivals attack by themselves: a solved one closes to where its fist reaches.
	host.ai = true
	var wind := hero.wind
	for i in 900:
		host.step(DT, {})
		if rival.solver.touched > 0 and hero.wind < wind: break
	var report := host.solver_report()
	if list: print("   rival attacks %d clip attacks %d hero wind %.0f of %.0f, rival at %s state %d solves %.2f, clip at %s, hero at %s, turn %s" % [rival.attacks, clip.attacks, hero.wind, wind, rival.global_position, rival.state, rival.solves, clip.global_position, hero.global_position, host.turns.active != null])
	check(rival.solver.touched > 0 and hero.wind < wind, "a solved rival struck the one played (%d blows)" % rival.solver.touched)
	check(report.late == 0, "no blow went on without the host (%d)" % report.late)
	_counts.late += report.late
	_counts.missed += report.missed
	print("host: ", report)

	# Something the solver does not draw: a bat. The clip has the body back, and the shoes do not jump.
	host.ai = false
	for i in 60: host.step(DT, {})
	var ankles: Array[Vector3] = [_bone_world(hero, "LeftFoot"), _bone_world(hero, "RightFoot")]
	hero.hold_prop(Props.make("bat"))
	var jump := 0.0
	var fine := true
	for i in 40:
		host.step(DT, {})
		for k in 2:
			var ankle := _bone_world(hero, ["LeftFoot", "RightFoot"][k])
			jump = maxf(jump, ankle.distance_to(ankles[k]))
			ankles[k] = ankle
		for bone in hero.skeleton.get_bone_count():
			if not hero.skeleton.get_bone_pose(bone).is_finite(): fine = false
	check(hero.solves == 0.0 and not hero.solver.owned and fine, "with a bat in the hand the clip has the body")
	check(jump < 0.03, "and no shoe jumped on the way (%.1f mm in one tick)" % (jump * 1000.0))
	hero.hold_prop(null)
	for i in 40: host.step(DT, {})
	check(hero.solves >= 1.0 and hero.solver.owned, "without it the solver has the body again")

	# Nothing is left behind by 600 ticks of a fight.
	host.ai = true
	for i in 200: host.step(DT, {})
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	for i in 600: host.step(DT, {"pressed": {"strike": i % 40 == 0}})
	var grew := Performance.get_monitor(Performance.OBJECT_COUNT) - objects
	check(grew <= 0.0, "600 ticks of a fight in the host leave no object behind (%d more)" % int(grew))
	for f: Host.Fighter in [hero, clip, rival]:
		var ones := true
		for node in f.find_children("*", "Node3D", true, false): ones = ones and (node as Node3D).scale.is_equal_approx(Vector3.ONE)
		check(ones and f.scale.is_equal_approx(Vector3.ONE), "%s: no node of a fighter in the host was scaled" % f.id)
	host.end_fight()
	await process_frame
	stage.free()


func _unscaled() -> void:
	if fault == "scale" and not bodies.is_empty(): (bodies[0] as Body).sk.scale = Vector3.ONE * 1.04
	var bad := ""
	for b: Body in bodies:
		if not is_instance_valid(b.fig): continue
		var nodes: Array = b.fig.find_children("*", "Node3D", true, false)
		nodes.append(b.fig)
		for node: Node3D in nodes:
			if not node.scale.is_equal_approx(Vector3.ONE): bad = "%s: %s" % [b.kind, node.name]
		for i in b.sk.get_bone_count():
			if not b.sk.get_bone_pose_scale(i).is_equal_approx(Vector3.ONE): bad = "%s: %s" % [b.kind, b.sk.get_bone_name(i)]
	check(bad == "", "no node and no bone of %d bodies was scaled (%s)" % [bodies.size(), bad])


# --- cost

func _bench() -> void:
	var a := _body("standin", 1.70)
	var b := _body("rocketbox", 1.81)
	var ground := _ground("floor")
	_put(a, 0.0, 0.0, ground)
	_put(b, 1.1, PI, ground)
	_meet(a, b)
	var order := [a, b]
	print("ANKA SOLVER BENCH: microseconds for one fighter and one tick, alternating turns, %d ticks a run" % 3000)
	for lod in [Solver.FULL, Solver.NEAR, Solver.FAR, Solver.OFF]:
		var means := []
		var worst := 0.0
		for run in 4:
			_meet(a, b)
			a.s.lod = lod
			b.s.lod = lod
			var spent := 0
			var longest := 0
			for i in 3000:
				if i % 45 == 0:
					var who: Body = order[(i / 45) % 2]
					var whom: Body = order[1 - (i / 45) % 2]
					who.s.start(BLOWS[(i / 45) % BLOWS.size()], book.solved(BLOWS[(i / 45) % BLOWS.size()]))
					whom.s.start(ANSWERS[(i / 45) % ANSWERS.size()], book.solved(ANSWERS[(i / 45) % ANSWERS.size()]))
					whom.s.recoil(Vector3(0.0, 0.0, 1.0), 0.8, true, 1.0)
				for body: Body in order:
					var from := Time.get_ticks_usec()
					body.s.step(DT)
					body.s.observe()
					var took := Time.get_ticks_usec() - from
					spent += took
					longest = maxi(longest, took)
			# The first run warms everything and is left out.
			if run > 0:
				means.append(spent / 6000.0)
				worst = maxf(worst, float(longest))
		print("  %s  mean %.1f to %.1f over three runs, longest single tick %.0f" % [["FULL", "NEAR", "FAR ", "OFF "][lod], means.min(), means.max(), worst])
	# And a whole host.step() for one against one, played from clips and worked out.
	var cast := StandIn.new({"one": {"height": 1.74}, "two": {"height": 1.66}})
	for mode in ["clips", "solved"]:
		var means := []
		for run in 4:
			var host := Host.new()
			host.use_ragdoll = false
			host.settings.solver = mode
			host.floor_at = func(_at: Vector3) -> float: return 0.0
			root.add_child(host)
			host.add_fighter({"id": "one", "figure": cast.figure({"like": "one"}), "side": 0, "at": Vector3(8.0, 0.0, 1.3), "wind": 1e6})
			host.add_fighter({"id": "two", "figure": cast.figure({"like": "two"}), "side": 1, "at": Vector3(8.0, 0.0, 0.0), "yaw": PI, "wind": 1e6})
			host.set_style("boxing")
			for i in 60: host.step(DT, {})
			var from := Time.get_ticks_usec()
			for i in 1800: host.step(DT, {"pressed": {"strike": i % 30 == 0}})
			if run > 0: means.append((Time.get_ticks_usec() - from) / 1800.0)
			host.end_fight()
			host.free()
		print("  host.step, one against one, %s  mean %.0f to %.0f over three runs" % [mode, means.min(), means.max()])
