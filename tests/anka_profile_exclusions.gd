extends SceneTree
## Headless tests for roadside foliage exclusion zones in landscape/profile_verge.gd,
## landscape/profile_land.gd, and onward/profile_road.gd.

const Verge := preload("res://addons/anka_world/landscape/profile_verge.gd")
const ProfileRoad := preload("res://addons/anka_world/onward/profile_road.gd")
const Part := preload("res://addons/anka_world/onward/profile_stretch.gd")
const Land := preload("res://addons/anka_world/landscape/profile_land.gd")

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	ok = false
	push_error("ANKA PROFILE EXCLUSIONS FAIL: " + what)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_zone_validation()
	_test_rotated_and_crown_margin()
	_test_verge_planting_and_clear()
	_test_candidates()
	_test_profile_road_exclude()
	_test_tile_boundary()
	if ok:
		print("ANKA PROFILE EXCLUSIONS OK, %d checks" % checks)
	quit(0 if ok else 1)


func _test_zone_validation() -> void:
	var z_rect := Verge.zone(Rect2(10.0, 20.0, 30.0, 40.0), 2.0, 0.5)
	check(not z_rect.is_empty() and z_rect.get("_norm", false), "Verge.zone: Rect2 normalizes with _norm")
	check(Verge.zone(z_rect) == z_rect, "Verge.zone: normalized dict is idempotent")
	check(is_equal_approx(z_rect.margin, 2.0) and is_equal_approx(z_rect.crown, 0.5), "Verge.zone: Rect2 inherits default margin/crown")

	var z_mm := Verge.zone({"min": [-5.0, 10.0], "max": [15.0, 30.0], "margin": 1.5, "crown": 0.4})
	check(not z_mm.is_empty() and z_mm.center.is_equal_approx(Vector2(5.0, 20.0)) and z_mm.half.is_equal_approx(Vector2(10.0, 10.0)),
		"Verge.zone: min/max normalizes center and half")

	var z_at := Verge.zone({"at": Vector3(12.0, 99.0, -8.0), "size": [6.0, 4.0], "turn": 0.6})
	check(not z_at.is_empty() and z_at.center.is_equal_approx(Vector2(12.0, -8.0)) and z_at.half.is_equal_approx(Vector2(3.0, 2.0)),
		"Verge.zone: Vector3 at uses XZ and size")

	# Reject degenerate / non-finite / malformed zones cleanly.
	check(Verge.zone(Rect2(0, 0, 0, 5)).is_empty(), "Verge.zone: zero-width Rect2 rejected")
	check(Verge.zone(Rect2(NAN, 0, 5, 5)).is_empty(), "Verge.zone: NaN Rect2 rejected")
	check(Verge.zone({"min": [10, 10], "max": [5, 20]}).is_empty(), "Verge.zone: inverted min/max rejected")
	check(Verge.zone({"at": [0, 0], "size": [-4, 4]}).is_empty(), "Verge.zone: negative size rejected")
	check(Verge.zone({"at": [0, 0], "size": [4, 4], "turn": INF}).is_empty(), "Verge.zone: non-finite turn rejected")
	check(Verge.zone("not a zone").is_empty(), "Verge.zone: string rejected")
	check(Verge.zone(Rect2(0, 0, -4, -4)).is_empty(), "negative rectangle rejected")
	for bad in [true, null, "2"]:
		check(Verge.zone({"at": [bad, 0], "size": [2, 3]}).is_empty(), "non-numeric coordinate rejected")
		check(Verge.zone({"at": [0, 0], "size": [2, 3], "turn": bad}).is_empty(), "non-numeric turn rejected")
	check(Verge.zone({"at": [0, 1, null], "size": [2, 3]}).is_empty(), "array coordinates must be XZ pairs")
	check(Verge.zone({"_norm": true}).is_empty(), "normalization marker cannot bypass validation")
	var v := Verge.new({"exclude": [z_rect]})
	z_rect.center = Vector2.ZERO
	check(v.excluded(Vector3(25, 0, 40)), "mutating caller's zone cannot move a stored exclusion")
	check(not v.excluded(Vector3(NAN, 0, 40)) and not v.excluded(Vector3.INF), "non-finite roots are outside")
	var z_neg_m := Verge.zone({"rect": Rect2(0, 0, 4, 4), "margin": -3.0, "crown": NAN}, 1.0, 0.25)
	check(is_equal_approx(z_neg_m.margin, 1.0) and is_equal_approx(z_neg_m.crown, 0.25),
		"Verge.zone: negative/NaN margin & crown fall back to defaults")


func _test_rotated_and_crown_margin() -> void:
	# Rotated deck (20 m wide along local X, 6 m deep along local Z, rotated by 0.7 rad around Y).
	var turn := 0.7
	var center := Vector3(50.0, 0.0, -30.0)
	var basis := Basis(Vector3.UP, turn)
	var v := Verge.new({"kinds": ["pine", "shrub"], "cover": {}})
	v.exclude([{"at": center, "size": [20.0, 6.0], "turn": turn, "margin": 1.0, "crown": 0.5}])

	# Points along local X/Z axes transformed by Godot's Basis(Vector3.UP, turn).
	var inside_long := center + basis * Vector3(10.5, 0.0, 0.0) # within half.x(10) + margin(1)
	var outside_long := center + basis * Vector3(12.5, 0.0, 0.0) # 1.5 m past edge + margin
	var outside_short := center + basis * Vector3(0.0, 0.0, 5.5) # 1.5 m past half.z(3) + margin(1)
	check(v.excluded(inside_long, 0.0), "Verge.excluded: point inside rotated long axis + margin is excluded")
	check(not v.excluded(outside_long, 0.0), "Verge.excluded: trunk 1.5 m outside rotated long axis is clear")
	check(not v.excluded(outside_short, 0.0), "Verge.excluded: trunk 1.5 m outside rotated short axis is clear")
	# Small shrub (breadth 2 m -> crown pad 1.0 m) stays clear at 1.5 m outside, while wide pine (breadth 6 m -> pad 3.0 m) is excluded.
	check(not v.excluded(outside_short, 2.0), "Verge.excluded: narrow shrub crown stays clear")
	check(v.excluded(outside_short, 6.0), "Verge.excluded: wide tree crown intruding into rotated deck is excluded")
	check(v.excluded(outside_long, 4.0), "Verge.excluded: wide tree crown intruding along rotated X is excluded")
	# Verify rotation is not axis-aligned: corner of unrotated box at (50 + 9, -30 + 3) is outside rotated deck.
	var unrot_corner := center + Vector3(9.0, 0.0, 3.0)
	var local_check := basis.inverse() * (unrot_corner - center)
	var expected_out := absf(local_check.x) > 11.0 or absf(local_check.z) > 4.0
	check(expected_out and not v.excluded(unrot_corner, 0.0), "Verge.excluded: respects rotation instead of AABB only")
	# Both local half-extents gain 3 m. Their projections add at these four corners.
	var planted := Verge.new({"kinds": ["pine"]})
	for x in [-13.9, 13.9]:
		for z in [-6.9, 6.9]:
			var p := center + basis * Vector3(x, 0, z)
			check(v.excluded(p, 6.0), "rotated crown reaches projected corner")
			planted.fix("pine", p, 0, 8, 6)
	planted.clear(v._exclusions)
	check(planted._cells.is_empty(), "clear uses the same projected corners as planting")
	var edge := Verge.new({"exclude": [Rect2(-2, -3, 4, 6)]})
	check(edge.excluded(Vector3(2, 0, 3)) and not edge.excluded(Vector3(2.001, 0, 3)), "positive edges included")


func _test_verge_planting_and_clear() -> void:
	var deck := Rect2(10.0, 10.0, 20.0, 12.0) # x in [10,30], z in [10,22]
	var settings := {
		"kinds": ["pine", "bush"],
		"cover": {"T": {"kind": "pine", "height": [8.0, 8.0], "breadth": [6.0, 6.0], "clearance": 0.0}},
		"exclude": [{"rect": deck, "margin": 1.0, "crown": 0.5}],
	}
	var v := Verge.new(settings)
	var road := _EmptyRoad.new()
	# Inside deck: accepts() rejects immediately.
	check(not v.accepts("T".unicode_at(0), Color.GREEN, Vector3(20.0, 0.0, 15.0), Vector3i(1, 0, 1), road),
		"Verge.accepts: rejects root inside exclusion rect")
	# 2 m outside deck edge (x=33): trunk outside deck+margin(31), so accepts() passes,
	# but pine breadth=6 -> crown pad=3 reaches x=30 <= 31, so add() rejects it!
	check(v.accepts("T".unicode_at(0), Color.GREEN, Vector3(33.0, 0.0, 15.0), Vector3i(2, 0, 1), road),
		"Verge.accepts: trunk outside base margin passes fast check")
	check(not v.add("T".unicode_at(0), Vector3(33.0, 0.0, 15.0), Vector3i(2, 0, 1)),
		"Verge.add: rejects wide tree whose crown overlaps exclusion zone")
	# 5 m outside deck edge (x=36): outside 30 + 1 + 3 = 34 -> accepted and stored!
	check(v.add("T".unicode_at(0), Vector3(36.0, 0.0, 15.0), Vector3i(3, 0, 1)),
		"Verge.add: accepts tree cleanly outside margin + crown")

	# Garden & fix also honor exclusions, and an excluded fix does NOT ghost-pin neighbours.
	var yard_rule := {"trees": ["pine"], "shrubs": ["bush"], "height": [5.0, 5.0], "breadth": [4.0, 4.0], "low": [1.0, 1.0], "low_breadth": [1.0, 1.0]}
	v.garden(yard_rule, false, Vector3(20.0, 0.0, 15.0), 11)
	v.fix("pine", Vector3(29.0, 0.0, 15.0), 0.0, 8.0, 10.0)
	check(v._pinned.is_empty(), "Verge.fix: excluded tree leaves no ghost pin")
	# Outside neighbour at x=35 (within 4.6 m of x=29 if ghost-pinned) must still pass accepts().
	check(v.accepts("T".unicode_at(0), Color.GREEN, Vector3(35.0, 0.0, 15.0), Vector3i(4, 0, 1), road),
		"Verge.accepts: outside tree not blocked by excluded fix")

	# Add a second clear tree far away (x=80), then runtime clear() around x=36 only.
	check(v.add("T".unicode_at(0), Vector3(80.0, 0.0, 15.0), Vector3i(9, 0, 1)), "Verge.add: adds distant tree")
	var rows_before := PackedFloat32Array()
	v._append(v._bounds, Vector2.ZERO, {}, rows_before)
	check(rows_before.size() == 2 * Verge.STRIDE, "Verge: 2 clear trees stored before clear() (got %d)" % (rows_before.size() / Verge.STRIDE))

	var empty_clear := v.clear([Rect2(-100.0, -100.0, 10.0, 10.0)])
	check(not empty_clear.has_area(), "Verge.clear: zone with no trees returns empty Rect2")

	var removed_area := v.clear([Rect2(34.0, 13.0, 4.0, 4.0)])
	check(removed_area.has_area() and removed_area.has_point(Vector2(36.0, 15.0)),
		"Verge.clear: single removed tree returns non-empty Rect2 containing its root")
	var rows_after := PackedFloat32Array()
	v._append(v._bounds, Vector2.ZERO, {}, rows_after)
	check(rows_after.size() == 1 * Verge.STRIDE and is_equal_approx(rows_after[1], 80.0),
		"Verge.clear: removes target tree and preserves distant tree")
	v.fix("pine", Vector3(-1, 0, 48), 0, 8, 10)
	v.fix("pine", Vector3(8, 0, 48), 0, 8, 10)
	v.clear([Rect2(-2, 47, 2, 2)])
	check(not v._measured(Vector3(1, 0, 48)) and v._measured(Vector3(7, 0, 48)), "clear removes only the deleted crown's pins across cells")
	check(not v.patches.has(Vector2i(-1, 0)) and v.patches.has(Vector2i.ZERO), "clear retires empty patches")


func _test_candidates() -> void:
	var land := Land.new()
	land.profile = Land.Survey.new()
	land._terrain = Land.Terrain.new()
	var code := "T".unicode_at(0)
	land._cover[code] = 10.0
	land._trees[code] = PackedVector3Array()
	land._terrain.cover = PackedByteArray([code, code])
	land._terrain.ground.normals = PackedVector3Array([Vector3.UP, Vector3.UP])
	land._terrain.ground.colors = PackedColorArray([Color.GREEN, Color.GREEN])
	land._terrain.ground.points = PackedVector3Array([Vector3(2, 0, 2), Vector3(8, 0, 2)])
	land.growth = Verge.new({"kinds": ["pine"], "cover": {"T": {"kind": "pine", "breadth": [6, 6]}},
		"exclude": [Rect2(-2, 0, 2, 4)], "exclude_crown": 0.5})
	land._plant(0)
	land._complete()
	check(land.foliage.T == PackedVector3Array([Vector3(8, 0, 2)]), "a rejected crown leaves the same cell available for the next candidate")


func _test_profile_road_exclude() -> void:
	# Exercise ProfileRoad.exclude_foliage() both for a loaded stretch (invalidating Thicket)
	# and for a stretch that arrives later via _share_growth().
	var road := ProfileRoad.new()
	root.add_child(road)
	road._numbers = {"s0": 0, "s1": 1}

	var fake_thicket := _FakeThicket.new()
	road._foliage = fake_thicket

	# 1. Loaded stretch s0 at world offset (100, 0, 200): exclude_foliage prunes root and calls forget(world_area).
	var p0 := Part.new()
	p0.id = "s0"
	p0.position = Vector3(100.0, 0.0, 200.0)
	p0.scene = Land.new()
	p0.scene.growth = Verge.new({"kinds": ["pine"], "cover": {"T": {"kind": "pine", "height": [6.0, 6.0], "breadth": [4.0, 4.0]}}})
	p0.scene.growth.add("T".unicode_at(0), Vector3(12.0, 0.0, 8.0), Vector3i(1, 0, 1))
	p0.scene.growth.add("T".unicode_at(0), Vector3(60.0, 0.0, 8.0), Vector3i(2, 0, 1))
	road.stretches["s0"] = p0
	p0.scene.foliage.T = PackedVector3Array([Vector3(12, 0, 8), Vector3(60, 0, 8)])
	road._roots.parts["s0"] = [p0.scene.growth, Vector2(100.0, 200.0)]

	var hit := road.exclude_foliage("s0", [Rect2(10.0, 6.0, 5.0, 5.0)])
	check(hit, "ProfileRoad.exclude_foliage: returns true when removing loaded roots")
	var remaining0 := PackedFloat32Array()
	p0.scene.growth._append(p0.scene.growth._bounds, Vector2.ZERO, {}, remaining0)
	check(remaining0.size() == Verge.STRIDE and is_equal_approx(remaining0[1], 60.0),
		"ProfileRoad.exclude_foliage: prunes loaded stretch growth cleanly")
	check(fake_thicket.forgot.size() == 2 and not fake_thicket.forgot[0].has_area() and fake_thicket.forgot[1].has_point(Vector2(112.0, 208.0)),
		"ProfileRoad.exclude_foliage: syncs worker first then forgets translated world Rect2")
	check(p0.scene.foliage.T == PackedVector3Array([Vector3(60, 0, 8)]), "loaded candidates track removed growth")
	road.exclude_foliage("s0", [Rect2(10, 6, 5, 5)])
	check(road._extra_exclude.s0.size() == 1 and p0.scene.growth._exclusions.size() == 1 and fake_thicket.forgot.size() == 2,
		"repeat exclusions neither accumulate nor stall workers")
	road.options.growth = {"exclude_margin": 1.0, "exclude_crown": 0.5}
	fake_thicket.failed = true
	check(road.exclude_foliage("s0", [Rect2(54, 7, 3.5, 2)]) and fake_thicket.forgot.size() == 2,
		"runtime zones inherit margin and crown and still clear with a failed renderer")

	# 2. Queued exclusion for stretch s1 before it arrives: applied automatically in _share_growth().
	var queued := road.exclude_foliage("s1", [{"at": [20.0, 20.0], "size": [10.0, 10.0]}], 1.0, 0.5)
	check(not queued, "ProfileRoad.exclude_foliage: unloaded stretch returns false while recording zone")
	var p1 := Part.new()
	p1.id = "s1"
	p1.position = Vector3(300.0, 0.0, 0.0)
	p1.scene = Land.new()
	p1.scene.growth = Verge.new({"kinds": ["pine"], "cover": {"T": {"kind": "pine", "height": [6.0, 6.0], "breadth": [4.0, 4.0]}}})
	p1.scene.growth.add("T".unicode_at(0), Vector3(20.0, 0.0, 20.0), Vector3i(1, 0, 1))
	p1.scene.growth.add("T".unicode_at(0), Vector3(80.0, 0.0, 20.0), Vector3i(2, 0, 1))
	road.stretches["s1"] = p1
	p1.scene.foliage.T = PackedVector3Array([Vector3(20, 0, 20), Vector3(80, 0, 20)])
	road._foliage = null
	road._share_growth()
	var remaining1 := PackedFloat32Array()
	p1.scene.growth._append(p1.scene.growth._bounds, Vector2.ZERO, {}, remaining1)
	check(remaining1.size() == Verge.STRIDE and is_equal_approx(remaining1[1], 80.0),
		"ProfileRoad._share_growth: applies queued exclusion when stretch arrives")
	check(p1.scene.foliage.T == PackedVector3Array([Vector3(80, 0, 20)]), "queued exclusions update candidates without a renderer")
	road.stretches.erase("s1")
	road._share_growth()
	p1.scene = Land.new()
	p1.scene.growth = Verge.new({"kinds": ["pine"]})
	p1.scene.growth.fix("pine", Vector3(27, 0, 20), 0, 6, 4)
	p1.position = Vector3(-100, 0, 10)
	road.stretches.s1 = p1
	road._share_growth()
	check(road.plants_in(Rect2(-80, 25, 10, 10)).is_empty() and p1.scene.growth._pinned.is_empty(),
		"reloaded growth is cleared in its local frame after rebasing")

	road.stretches.clear()
	road.free()
	p0.free()
	p1.free()
	fake_thicket.free()


func _test_tile_boundary() -> void:
	var grove := ProfileRoad.Thicket.new()
	grove.profile = {"tile": 48.0, "mid": 80.0}
	grove._gathered = Vector3(48, 0, 8)
	grove._listed = grove._gathered
	grove._slow = {"key": Vector2i(3, 0)}
	grove._tiles[Vector2i(1, 0)] = {"node": null, "rows": PackedFloat32Array([0, 48, 0, 8, 0, 6, 4, -1])}
	grove.forget(Rect2())
	check(not grove._slow.is_empty() or not grove._listed.is_finite(), "worker sync cannot lose a partially grown tile")
	grove.forget(Rect2(47.5, 7.5, 1, 1))
	check(grove._tiles.is_empty() and not grove._gathered.is_finite(), "a stationary eye refreshes near forms when a boundary tile empties")
	grove._listed = Vector3.ZERO
	grove._slow = {"key": Vector2i(3, 0)}
	grove.forget(Rect2(145, 1, 1, 1))
	check(grove._slow.is_empty() and not grove._listed.is_finite(), "an invalidated partial tile is requested again at rest")
	grove.free()


class _EmptyRoad extends RefCounted:
	func empty_cell(_at: Vector2, _gap: float) -> bool: return true
	func sample(_x: float, _z: float) -> Vector2: return Vector2(NAN, -1.0)


class _FakeThicket extends "res://addons/anka_world/planting/thicket.gd":
	var forgot: Array[Rect2] = []
	func forget(part: Rect2) -> void: forgot.append(part)
