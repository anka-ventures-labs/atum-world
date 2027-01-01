extends SceneTree
## The middle of a through road out of its lanes (streets/middle.gd), on invented roads: a winding one of three lengths with a junction between two of them, driven on the right
## and on the left, and a yard without one. What the shader looks up in the two pictures is looked up here the same way.
##
##   godot --headless --path . --script tests/anka_middle.gd

const Middle := preload("res://addons/anka_world/streets/middle.gd")
const Network := preload("res://addons/anka_world/streets/network.gd")
const Simple := preload("res://addons/anka_world/display/simple.gd")
const Wet := preload("res://addons/anka_world/weather/wet.gd")

var failed := 0


func expect(ok: bool, what: String) -> void:
	if ok: return
	failed += 1
	push_error(what)


func _init() -> void: run.call_deferred()


# An S of two bends, 60 m at the tightest.
func bend(s: float) -> Vector2: return Vector2(s, 45.0 * sin(s / 52.0))


func lane(id: int, from: float, to: float, side: float, more: Dictionary) -> Dictionary:
	var at := []
	var many := ceili(absf(to - from) / 0.8)
	for k in many + 1:
		var s := lerpf(from, to, float(k) / many)
		var way := (bend(s + 0.05) - bend(s - 0.05)).normalized()
		# To the right of whoever goes towards larger s: x right, z down.
		var p := bend(s) + Vector2(-way.y, way.x) * side
		at.append_array([p.x, 20.0 + 0.02 * s, p.y])
	return {"id": id, "points": at, "width": 3.6, "speed": 20.0, "kind": "primary", "rank": 7, "who": ["car"], "next": [], "clear": 0.0, "enter": false, "leave": false}.merged(more, true)


func network(side: String) -> Network:
	var to := 1.8 if side == "right" else -1.8
	var lanes := [lane(0, 0, 200, to, {"next": [2, 6]}), lane(1, 200, 0, -to, {}), lane(2, 200, 212, to, {"next": [4], "junction": 0, "turn": "straight"}), lane(3, 212, 200, -to, {"next": [1], "junction": 0, "turn": "straight"}),
		lane(4, 212, 400, to, {}), lane(5, 400, 212, -to, {"next": [3]}), lane(6, 200, 206, to + 4.0, {"junction": 0, "turn": "right"}), lane(7, 0, 150, 30.0, {"kind": "service"})]
	var net := Network.new()
	net.setup({"side": side, "lanes": lanes})
	return net


func run() -> void:
	for look: Shader in [Middle.AgedLook, load("res://addons/anka_world/landscape/profile_road.gdshader"), load("res://addons/anka_world/landscape/profile_worn.gdshader"), load("res://addons/anka_world/weather/wettable.gdshader")]:
		expect(look.get_shader_uniform_list().size() > 8, "Unreadable shader " + look.resource_path)
	for side: String in ["right", "left"]:
		var middle: Middle = Middle.of(network(side))
		expect(middle != null and middle._roads.size() == 1, "%s: the lanes make %d roads" % [side, middle._roads.size() if middle else 0])
		if middle == null: continue
		var begin := bend(4) + Vector2(-(bend(4.05) - bend(3.95)).y, (bend(4.05) - bend(3.95)).x).normalized() * 4.5
		var forward := signf(middle.at(begin.x, begin.y).y)
		var last := NAN
		for k in range(4, 396, 3):
			var way := (bend(k + 0.05) - bend(k - 0.05)).normalized()
			for off: float in [-4.5, -1.8, 0.0, 1.8, 4.5, 9.0]:
				var p := bend(k) + Vector2(-way.y, way.x) * off
				var found := middle.at(p.x, p.y)
				if off == 4.5 or off == -4.5: expect(signf(found.y) == forward * signf(off), "%s: at %d m the sides are mixed up" % [side, k])
				expect(absf(absf(found.y) - absf(off)) < 0.12, "%s: %.1f m from the middle at %d m is taken for %.2f" % [side, off, k, found.y])
				if off == 0.0:
					expect(is_nan(last) or absf(absf(found.x - last) - 3.0 * (bend(k).distance_to(bend(k - 3)) / 3.0)) < 0.2, "%s: metres along jump at %d m" % [side, k])
					last = found.x
				expect(absf(found.z - 3.6) < 0.01, "The lane is %.2f m wide" % found.z)
		expect(middle.at(100.0, 400.0).y == 30.0, "A field has a road in it")
		expect(middle.points.size() < 130, "%d points for a road of 430 m" % middle.points.size())
	# Two directions that part around an island for a while have a middle each there, and one before and after.
	var island := Network.new()
	var parts := [lane(0, 0, 150, 1.8, {"next": [1]}), lane(1, 150, 400, 6.0, {"next": [2]}), lane(2, 400, 560, 1.8, {}), lane(3, 560, 400, -1.8, {"next": [4]}), lane(4, 400, 150, -6.0, {"next": [5]}), lane(5, 150, 0, -1.8, {})]
	island.setup({"side": "right", "lanes": parts})
	var two: Middle = Middle.of(island)
	var long := two._roads.map(func(r: Vector2i) -> float: return two.points[r.y].b)
	expect(long.size() == 2 and long[0] > 590.0 and long[1] < 300.0, "An island gives roads of %s m" % [long])
	# Two lanes each way, and a third for a while on one side: one middle for all of them, where the paint is.
	for side: String in ["right", "left"]:
		var s := 1.0 if side == "right" else -1.0
		var broad := Network.new()
		broad.setup({"side": side, "lanes": [lane(0, 0, 400, 1.8 * s, {}), lane(1, 0, 400, 5.4 * s, {}), lane(2, 400, 0, -1.8 * s, {}), lane(3, 400, 0, -5.4 * s, {}), lane(4, 120, 260, 9.0 * s, {})]})
		var one: Middle = Middle.of(broad)
		expect(one._roads.size() == 1, "%s: a road of four lanes has %d middles" % [side, one._roads.size()])
		for k in range(10, 390, 6):
			var way := (bend(k + 0.05) - bend(k - 0.05)).normalized()
			for off: float in [-7.2, -3.6, 0.0, 3.6, 7.2]:
				var p := bend(k) + Vector2(-way.y, way.x) * off
				expect(absf(absf(one.at(p.x, p.y).y) - absf(off)) < 0.15, "%s: %.1f m from the middle of four lanes at %d m is taken for %.2f" % [side, off, k, one.at(p.x, p.y).y])
	# Streets count only where no larger road is.
	var street := Network.new()
	street.setup({"side": "right", "lanes": [lane(0, 0, 300, 1.5, {"kind": "unclassified"}), lane(1, 300, 0, -1.5, {"kind": "unclassified"})]})
	expect(Middle.of(street) != null and Middle.of(street)._roads.size() == 1, "A lone street has no middle")
	var both := Network.new()
	both.setup({"side": "right", "lanes": [lane(0, 0, 300, 1.8, {}), lane(1, 300, 0, -1.8, {}), lane(2, 0, 300, 41.8, {"kind": "residential"})]})
	expect(Middle.of(both)._roads.size() == 1, "A side street is taken for a through road")
	# The browser's shaders are turned file by file: a picture of colours is read where it is declared, or its light is mistaken.
	var turned := Simple.turned(FileAccess.get_file_as_string("res://addons/anka_world/weather/wettable.gdshaderinc"), {"lay": [true, false]})
	expect("anka_to_light(textureLod(texture_albedo" in turned, "The mean of the asphalt is not turned for the browser")
	expect(not "texture(" in Middle.AgedLook.code and not "textureLod(" in Middle.AgedLook.code, "A picture is read where nothing turns it")
	# A yard of service lanes is no through road.
	var yard := Network.new()
	yard.setup({"side": "right", "lanes": [lane(0, 0, 100, 1.3, {"kind": "service"})]})
	expect(Middle.of(yard) == null, "A yard is taken for a through road")
	# The older finish is another material, gets wet with the rest and leaves them again.
	var wet := Wet.new()
	var fresh := wet.over(StandardMaterial3D.new(), {"level": true})
	var old := Middle.aged(fresh, {"age": 0.8, "half_width": 5.0, "under": Color(0.3, 0.3, 0.3)})
	expect(old != fresh and fresh.shader == Wet.Look and old.get_shader_parameter("anka_age") == 0.8 and old.get_shader_parameter("half_width") == 5.0 and old.get_shader_parameter("painted"), "The older finish is not as told")
	wet.adopt(old)
	wet.leave(old)
	expect(wet.materials == [fresh], "A finish that went is still kept")
	if failed == 0: print("ANKA MIDDLE OK")
	quit(1 if failed else 0)
