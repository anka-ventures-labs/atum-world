extends SceneTree
## Land that is drawn coarser in the distance (landscape/far_piece.gd): no gaps, no hole, the same ground to within what was allowed, fewer triangles.
##
##   godot --headless --path . --script tests/anka_far_land.gd
##
## Two invented grounds: a cliffed shore with a road cut through it, and rolling sand with somebody else's land beside it.

const Land := preload("res://addons/anka_world/landscape/land.gd")
const Heights := preload("res://addons/anka_world/landscape/heights.gd")
const FarPiece := preload("res://addons/anka_world/landscape/far_piece.gd")

var failed := 0


func expect(ok: bool, what: String) -> void:
	if ok: return
	failed += 1
	push_error(what)


func _init() -> void: run.call_deferred()


func run() -> void:
	shape("shore", shore(), 2.0, Rect2i(0, 0, 400, 300), -3.0)
	shape("sand", sand(), 5.0, Rect2i(10, 7, 250, 190), -INF)
	walk()
	if failed == 0: print("ANKA FAR LAND OK")
	quit(1 if failed else 0)


func ground(columns: int, rows: int, cell: float, high: Callable, taken: Callable) -> Dictionary:
	var y := PackedFloat32Array()
	for j in rows: for i in columns: y.append(high.call(i * cell, j * cell))
	var others := PackedByteArray()
	for j in rows - 1: for i in columns - 1: others.append(1 if taken.call(i, j) else 0)
	return {"heights": Heights.new({"cell": cell, "x": 0.0, "z": 0.0, "columns": columns, "rows": rows}, y), "taken": others}


# Cliffs over the sea, a spur, gullies, and a road that somebody else draws.
func shore() -> Dictionary:
	return ground(401, 301, 2.0,
		func(px: float, pz: float) -> float: return 90.0 * smoothstep(180.0, 260.0, px + 30.0 * sin(pz * 0.02)) + 6.0 * sin(px * 0.11) * sin(pz * 0.07) - 12.0,
		func(i: int, j: int) -> bool: return absi(i - 150 - int(20.0 * sin(j * 0.03))) < 4)


func sand() -> Dictionary:
	return ground(301, 201, 5.0, func(px: float, pz: float) -> float: return 20.0 + 9.0 * sin(px * 0.01) + 4.0 * cos(pz * 0.017), func(_i: int, _j: int) -> bool: return false)


func shape(name: String, of: Dictionary, cell: float, only: Rect2i, deep: float) -> void:
	var from: Heights = of.heights
	var full := 0
	var made := 0
	for off: float in [0.5, 2.0]:
		made = 0
		full = 0
		for z in range(0, from.rows - 1, 128):
			for x in range(0, from.columns - 1, 128):
				var first := Vector2i(x, z)
				var piece: FarPiece = FarPiece.begin(first, from, of.taken, only, deep, 128, off)
				var turns := 0
				while not piece.step(300): turns += 1
				made += piece.index.size() / 3
				full += check(name, piece, from, of.taken, only, deep, cell, off)
		print("%s, %.1f m: %d triangles for %d" % [name, off, made, full])
		expect(made * 2 < full, "%s saves too little: %d of %d" % [name, made, full])


# Triangles the piece has in full.
func check(name: String, piece: FarPiece, from: Heights, taken: PackedByteArray, only: Rect2i, deep: float, cell: float, off: float) -> int:
	var at := piece.at
	var index := piece.index
	var wide := mini(128, from.columns - 1 - piece.first.x)
	var tall := mini(128, from.rows - 1 - piece.first.y)
	var mine := {}
	for j in tall:
		for i in wide:
			var g := piece.first + Vector2i(i, j)
			if not only.has_point(g) or taken[g.y * (from.columns - 1) + g.x]: continue
			var a := g.y * from.columns + g.x
			if maxf(maxf(from.y[a], from.y[a + 1]), maxf(from.y[a + from.columns], from.y[a + from.columns + 1])) < deep: continue
			mine[Vector2i(i, j)] = true
	var area := 0.0
	var edges := {}
	var worst := 0.0
	var under := 0
	for t in range(0, index.size(), 3):
		var a := at[index[t]]
		var b := at[index[t + 1]]
		var c := at[index[t + 2]]
		var flat := (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)
		if flat <= 0.0: under += 1
		area += flat * 0.5
		for e in [[index[t], index[t + 1]], [index[t + 1], index[t + 2]], [index[t + 2], index[t]]]:
			var key := Vector2i(e[0], e[1])
			if edges.has(key): expect(false, "%s: an edge is drawn twice" % name)
			edges[key] = true
		# Every point of the grid below this triangle.
		for j in range(roundi(minf(a.z, minf(b.z, c.z)) / cell), roundi(maxf(a.z, maxf(b.z, c.z)) / cell) + 1):
			for i in range(roundi(minf(a.x, minf(b.x, c.x)) / cell), roundi(maxf(a.x, maxf(b.x, c.x)) / cell) + 1):
				var v := ((i * cell - a.x) * (c.z - a.z) - (j * cell - a.z) * (c.x - a.x)) / flat
				var w := ((b.x - a.x) * (j * cell - a.z) - (b.z - a.z) * (i * cell - a.x)) / flat
				if v < -1e-4 or w < -1e-4 or v + w > 1.0001: continue
				var y := a.y + (b.y - a.y) * v + (c.y - a.y) * w
				worst = maxf(worst, absf(y - from.y[(piece.first.y + j) * from.columns + piece.first.x + i]))
	expect(under == 0, "%s: %d triangles face down" % [name, under])
	expect(absf(area - mine.size() * cell * cell) < 1.0, "%s: %.0f square metres for %.0f" % [name, area, mine.size() * cell * cell])
	# A point that only took up its neighbours' may add their error to its own.
	expect(worst <= off * 2.0, "%s: %.2f m off where %.2f were allowed" % [name, worst, off])
	# Where the piece ends, at its rim, a road or other land, it has each point of the grid, as whoever goes on there has.
	var long := 0
	for key: Vector2i in edges:
		if edges.has(Vector2i(key.y, key.x)): continue
		var a := at[key.x]
		var b := at[key.y]
		if absf(a.x - b.x) + absf(a.z - b.z) > cell * 1.001: long += 1
	# Under water nobody goes on.
	if deep == -INF or name == "shore" and not touches_deep(piece, from, deep): expect(long == 0, "%s: %d open edges skip points" % [name, long])
	return mine.size() * 2


func touches_deep(piece: FarPiece, from: Heights, deep: float) -> bool:
	for j in range(piece.first.y, mini(piece.first.y + 128, from.rows - 1) + 1):
		for i in range(piece.first.x, mini(piece.first.x + 128, from.columns - 1) + 1):
			if from.y[j * from.columns + i] < deep: return true
	return false


# Somebody drives along it: no piece is ever missing once it was there, and what is near is there in full.
func walk() -> void:
	var land := Land.new()
	root.add_child(land)
	land.piece_size = 32
	land.incremental = true
	land.step_budget_ms = 2.0
	land.farther = [[150.0, 0.5], [500.0, 2.0]]
	land.take(shore())
	var count := land._left.size()
	land.fill(Vector3(0, 0, 300))
	expect(land.complete() and land.pieces.size() <= count, "The land is not whole")
	var whole := land.pieces.size()
	var seen := {}
	for metres in range(0, 800, 10):
		var eye := Vector3(metres, 0, 300)
		for k in 40: land.follow(eye)
		expect(land.pieces.size() == whole and land.complete(), "A piece went missing at %d m" % metres)
		for first: Vector2i in land.pieces:
			var box := Rect2(Vector2(first) * 2.0, Vector2.ONE * 64.0)
			var d := Vector2(eye.x, eye.z).distance_to(Vector2(eye.x, eye.z).clamp(box.position, box.end))
			var level: int = land._levels[first]
			seen[level] = true
			if d < 140.0: expect(level == 0, "At %d m the piece %s, %.0f m away, is drawn by %d" % [metres, first, d, level])
			if d > 570.0: expect(level == 2, "At %d m the piece %s, %.0f m away, is drawn in full" % [metres, first, d])
			expect(land.pieces[first].mesh == land._meshes[first][level], "The mesh shown is another")
	expect(seen.size() == 3, "Only %s were drawn" % [seen.keys()])
	# Somebody is set down elsewhere while a far piece is in the making: that one is still made.
	for coarse: Array in [[], [[150.0, 0.5], [500.0, 2.0]]]:
		var other := Land.new()
		root.add_child(other)
		other.piece_size = 32
		other.incremental = true
		other.step_budget_ms = 0.001
		other.farther = coarse if coarse else [[1e9, 1.0]]
		other.take(shore())
		for k in 200:
			other.follow(Vector3(0, 0, 0))
			if other._builder != null: break
		expect(other._builder != null, "Nothing is in the making")
		other.fill_near(Vector3(700, 0, 500), 64.0)
		other.step_budget_ms = 0.0
		for k in 400: other.follow(Vector3(700, 0, 500))
		expect(other.complete() and other.pieces.size() == whole, "%d of %d pieces after somebody was set down elsewhere" % [other.pieces.size(), whole])
		if coarse:
			for first: Vector2i in other.pieces:
				expect(other._level_at(first, Vector2(700, 500)) == other._levels[first], "Who stands still keeps the far land in full")
		other.free()
	land.fill_near(Vector3(0, 0, 0), 64.0)
	expect(land._levels.get(Vector2i(0, 0), 0) == 0, "Who is set down somewhere stands on coarse ground")
	land.free()
