extends SceneTree
## Compare the quick plane test with exhaustive clipping in the same order.
## The sites below are distinct and strictly inside the original box.
const Cells := preload("res://addons/anka_world/breaking/cells.gd")
const Patterns := preload("res://addons/anka_world/breaking/patterns.gd")
var failed := false


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	for kind in ["star", "even", "burst", "grain"]:
		var size := Vector3(4.76, 2.94, .006) if kind == "star" else Vector3(.42, 1.1, .64)
		for seed_value in [346, 375]:
			rng.seed = seed_value
			var spot := Vector3(-1.3, -.89, 0.) if kind == "star" else Vector3(.07, -.15, .20)
			var sites := Patterns.sites(kind, size, spot, .09, rng, 40)
			if kind == "star":
				for i in (40 - sites.size()):
					var p := Vector3(rng.randf_range(-.48, .48), rng.randf_range(-.48, .48), 0.) * size
					if p.distance_to(spot) > .36: sites.append(p)
			compare(Cells.box(size), sites, Patterns.grain(kind, size, 4.), str(kind))
	# Equidistant neighbours and bisectors that lie on an existing edge.
	var lattice := PackedVector3Array()
	for x in [-.28, 0., .28]:
		for y in [-.28, 0., .28]:
			for z in [-.12, .12]:
				lattice.append(Vector3(x, y, z))
	compare(Cells.box(Vector3.ONE), lattice, Basis.IDENTITY, "lattice")
	if not failed: print("ANKA CUT6 OK")
	quit(int(failed))


func fail(what: String) -> void:
	failed = true
	push_error(what)


func compare(planes: Array[Plane], sites: PackedVector3Array, grain: Basis, kind: String) -> void:
	var actual := Cells.cut(planes, sites, grain)
	if sites.size() < 12 or actual.size() != sites.size():
		fail(kind + " unexpected site count")
		return
	var back := grain.inverse()
	var whole := Cells._solid(planes, back)
	var wide := 0.0
	for f in whole:
		for p in f[0]: wide = maxf(wide, p.length())
	for i in sites.size():
		var centre := back * sites[i]
		var sorted := []
		for j in sites.size():
			if j != i: sorted.append([centre.distance_squared_to(back * sites[j]), j])
		sorted.sort()
		var solid := whole
		# No pruning and no cached radius. Every neighbour goes through _clip.
		for row in sorted:
			var other := back * sites[row[1]]
			var n := (other - centre).normalized()
			solid = Cells._clip(solid, n, n.dot((other + centre) * .5), row[1], wide * 2e-6)
		var expected := Cells._finish(solid, grain)
		var got := actual[i]
		if not expected or got.corners != expected.corners or got.centre != expected.centre or got.volume != expected.volume or got.faces.size() != expected.faces.size():
			fail("%s piece %d geometry changed" % [kind, i])
			return
		for k in got.faces.size():
			var a := got.faces[k]
			var b := expected.faces[k]
			if a.points != b.points or a.normal != b.normal or a.area != b.area or a.to != b.to:
				fail("%s piece %d face %d geometry or neighbour changed" % [kind, i, k])
				return
