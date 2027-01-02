extends RefCounted
## A ground-cover observation is a patch, not an individual tree. Regional
## recipes estimate species and size within it. Only accepted roots are stored.
const CELL := 48.
const PATCH := 384.
const STRIDE := 8
const Terrain := preload("profile_terrain.gd")

var patches := {}
var _names := []
var _pinned := {}
var _kinds := {}
var _cells := {}
var _bounds := Rect2()
var _exclusions: Array[Dictionary] = []
var _exclude_margin := 0.0
var _exclude_crown := 0.0


func _init(settings: Dictionary) -> void:
	var kinds: Array = settings.get("kinds",[])
	_names = kinds
	_exclude_margin = _nonneg(settings.get("exclude_margin", 0.0))
	_exclude_crown = _nonneg(settings.get("exclude_crown", 0.0))
	var excl = settings.get("exclude")
	if excl is Array: exclude(excl, _exclude_margin, _exclude_crown)
	var cover: Dictionary = settings.get("cover",{})
	for code: String in cover:
		if code.length() != 1: continue
		var rule: Dictionary = cover[code]
		var use: Array = rule.get("pick",[rule.get("kind","")])
		var which := PackedInt32Array()
		for name: String in use:
			var kind := kinds.find(name)
			if kind >= 0: which.append(kind)
		if which.is_empty(): continue
		var h: Array = rule.get("height",[1.,1.])
		var w: Array = rule.get("breadth",[1.,1.])
		if h.size() != 2 or w.size() != 2 or minf(h[0],w[0]) <= 0. or h[1] < h[0] or w[1] < w[0]: continue
		_kinds[code.unicode_at(0)] = {"use":which,"h":Vector2(h[0],h[1]),"w":Vector2(w[0],w[1]),
				"green":rule.get("green",false),"clearance":maxf(0.,rule.get("clearance",1.5)),
				"scatter":maxf(0.,rule.get("scatter",0.)),
				"rate":clampf(rule.get("rate",1.),0.,1.)}


## Break up visible survey rows without crossing a cover boundary. Displace
## estimated roots only, on the same 1/32 m grid as the two resident surveys.
func scatter(code: int, p: Vector3, cell: Vector3i, spacing: float, terrain: Terrain) -> Vector3:
	if not _kinds.has(code): return Vector3.INF
	var radius := minf(_kinds[code].scatter,.4*spacing)
	if radius <= 0.: return p
	var seed := hash(Vector3i(cell.z,cell.y*13,cell.x))
	var delta := Vector2(float(seed & 65535),float((seed >> 16) & 65535))/32767.5 - Vector2.ONE
	var xz := Vector2(p.x,p.z) + (delta.limit_length() * (radius*32.)).round() / 32.
	var sample := terrain.ground.sample(xz.x,xz.y)
	var row := int(sample.y)
	if row < 0 or terrain.cover[row] != code or terrain.ground.normals[row].y < .55: return Vector3.INF
	return Vector3(xz.x,sample.x,xz.y)


# Whether the crown of a surveyed tree is there.
func _measured(p: Vector3) -> bool:
	var at := Vector2(p.x,p.z)
	for root: Vector4 in _pinned.get(Vector2i((at/CELL).floor()),[]):
		if at.distance_squared_to(Vector2(root.x,root.z)) < root.y: return true
	return false


static func _nonneg(v: Variant, fallback := 0.0) -> float:
	if not (v is int or v is float): return fallback
	var f := float(v)
	return f if is_finite(f) and f >= 0.0 else fallback


static func _xz(v: Variant) -> Vector2:
	if v is Vector2: return v
	if v is Vector3: return Vector2(v.x, v.z)
	if v is Array and v.size() == 2 and (v[0] is int or v[0] is float) and (v[1] is int or v[1] is float):
		return Vector2(float(v[0]), float(v[1]))
	return Vector2(NAN, NAN)


## Normalize one section-local XZ exclusion zone: Rect2, {rect}, {min, max}, or {at, size, turn?}, with optional margin (m) and crown (breadth share).
static func zone(raw: Variant, default_margin := 0.0, default_crown := 0.0) -> Dictionary:
	var dm := _nonneg(default_margin)
	var dc := _nonneg(default_crown)
	if raw is Rect2: raw = {"rect": raw}
	if not raw is Dictionary: return {}
	var margin := _nonneg(raw.get("margin", dm), dm)
	var crown := _nonneg(raw.get("crown", dc), dc)
	var center := Vector2.ZERO
	var half := Vector2.ZERO
	var c := 1.0
	var s := 0.0
	if raw.has("_norm"):
		# Treat even normalized zones as caller data. Rebuild the bounds and
		# keep only value types so edits cannot move an installed exclusion.
		if not is_same(raw._norm, true) or not raw.get("center") is Vector2 or not raw.get("half") is Vector2: return {}
		if not raw.get("cos") is float or not raw.get("sin") is float: return {}
		center = raw.center
		half = raw.half
		c = raw.cos
		s = raw.sin
		if not is_finite(c) or not is_finite(s) or not is_equal_approx(c*c + s*s, 1.0): return {}
	elif raw.get("rect") is Rect2:
		var r: Rect2 = raw.rect
		if not r.has_area() or not r.position.is_finite() or not r.size.is_finite(): return {}
		center = r.get_center()
		half = r.size * 0.5
	elif raw.has("min") and raw.has("max"):
		var lo := _xz(raw.min)
		var hi := _xz(raw.max)
		if not lo.is_finite() or not hi.is_finite() or hi.x <= lo.x or hi.y <= lo.y: return {}
		center = (lo + hi) * 0.5
		half = (hi - lo) * 0.5
	elif raw.has("at") and raw.has("size"):
		center = _xz(raw.at)
		var sz := _xz(raw.size)
		if not center.is_finite() or not sz.is_finite() or sz.x <= 0.0 or sz.y <= 0.0: return {}
		half = sz * 0.5
		var t = raw.get("turn", 0.0)
		if not (t is int or t is float) or not is_finite(t): return {}
		c = cos(t)
		s = sin(t)
	else:
		return {}
	if not center.is_finite() or not half.is_finite() or half.x <= 0.0 or half.y <= 0.0: return {}
	var ex := absf(c) * (half.x + margin) + absf(s) * (half.y + margin)
	var ez := absf(s) * (half.x + margin) + absf(c) * (half.y + margin)
	var aabb := Rect2(center - Vector2(ex, ez), Vector2(ex * 2.0, ez * 2.0))
	if not aabb.is_finite(): return {}
	return {"_norm": true, "center": center, "half": half, "cos": c, "sin": s, "margin": margin, "crown": crown, "aabb": aabb}


## Add section-local XZ exclusion zones so roadside decks, overlooks and landmarks stay free of foliage.
func exclude(raw_zones: Array, default_margin := -1.0, default_crown := -1.0) -> void:
	_register(raw_zones, default_margin, default_crown)


func _register(raw_zones: Array, default_margin: float, default_crown: float) -> Array[Dictionary]:
	var dm := _nonneg(default_margin, _exclude_margin)
	var dc := _nonneg(default_crown, _exclude_crown)
	var zones: Array[Dictionary] = []
	for raw in raw_zones:
		var z := zone(raw, dm, dc)
		if z.is_empty() or z in zones: continue
		zones.append(z)
		if z not in _exclusions: _exclusions.append(z)
	return zones


## True when a root at `p` (with optional crown `breadth` in metres) falls inside any exclusion zone.
func excluded(p: Vector3, breadth := 0.0) -> bool:
	if _exclusions.is_empty() or not p.is_finite(): return false
	return _inside(Vector2(p.x, p.z), _nonneg(breadth), _exclusions)


static func _inside(at: Vector2, breadth: float, zones: Array[Dictionary]) -> bool:
	for z: Dictionary in zones:
		var d := at - (z.center as Vector2)
		var c: float = z.cos
		var s: float = z.sin
		var pad: float = breadth * z.crown
		# Both local axes grow. Project both onto each world axis and include
		# both edges (Rect2.has_point omits the positive edges).
		var extra := pad * (absf(c) + absf(s))
		var extent: Vector2 = z.aabb.size * 0.5
		if absf(d.x) > extent.x + extra or absf(d.y) > extent.y + extra: continue
		# Local axes for Basis(Vector3.UP, turn): X = (cos, -sin), Z = (sin, cos).
		var h: Vector2 = z.half
		var reach: float = z.margin + pad
		if absf(d.x*c - d.y*s) <= h.x + reach and absf(d.x*s + d.y*c) <= h.y + reach: return true
	return false


## Record exclusion zones and prune stored roots. Return local bounds of removals.
## A section can collect removed positions to update its cover candidates.
func clear(raw_zones: Array, default_margin := -1.0, default_crown := -1.0, removed := {}) -> Rect2:
	var zones := _register(raw_zones, default_margin, default_crown)
	if zones.is_empty() or _cells.is_empty(): return Rect2()
	var area := Rect2()
	var old_count := _cells.size()
	for key in _cells.keys():
		var rows: PackedFloat32Array = _cells[key]
		var kept := PackedFloat32Array()
		var start := 0
		for i in range(0, rows.size(), STRIDE):
			var at := Vector2(rows[i + 1], rows[i + 3])
			if not _inside(at, rows[i + 6], zones): continue
			removed[Vector3(at.x, rows[i + 2], at.y)] = true
			var spot := Rect2(at - Vector2.ONE * 0.5, Vector2.ONE)
			area = area.merge(spot) if area.has_area() else spot
			if i > start: kept.append_array(rows.slice(start, i))
			start = i + STRIDE
		if start == 0: continue
		if start < rows.size(): kept.append_array(rows.slice(start))
		if kept.is_empty(): _cells.erase(key)
		else: _cells[key] = kept
	if not area.has_area(): return area
	# Measured crowns can reserve several cells, including ones without roots.
	for key in _pinned.keys():
		var pins: Array = _pinned[key]
		for i in range(pins.size() - 1, -1, -1):
			var pin: Vector4 = pins[i]
			if _inside(Vector2(pin.x, pin.z), pin.w, zones): pins.remove_at(i)
		if pins.is_empty(): _pinned.erase(key)
	if old_count != _cells.size():
		patches.clear()
		_bounds = Rect2()
		for key: Vector2i in _cells: _index(key)
	return area


func accepts(code: int, colour: Color, p: Vector3, cell: Vector3i, road: Object) -> bool:
	if not _kinds.has(code): return false
	if _measured(p) or excluded(p, 0.0): return false
	var spec: Dictionary = _kinds[code]
	# Developed ground can still contain planted strips. Use this optional
	# gate only where colour was sampled, and keep grey surfaces bare.
	if spec.green and (colour.g < colour.r*.97 or colour.g < colour.b*1.15): return false
	if float(hash(cell) & 65535) >= spec.rate * 65536.: return false
	var gap: float = spec.clearance
	if gap <= 0. or road.empty_cell(Vector2(p.x,p.z),gap): return true
	return (not is_finite(road.sample(p.x+gap,p.z).x) and not is_finite(road.sample(p.x-gap,p.z).x)
			and not is_finite(road.sample(p.x,p.z+gap).x) and not is_finite(road.sample(p.x,p.z-gap).x))


func add(code: int, p: Vector3, cell: Vector3i) -> bool:
	var recipe: Dictionary = _kinds[code]
	var seed := hash(cell)
	var twist := hash(Vector3i(cell.z,cell.x,cell.y))
	var kind: int = recipe.use[posmod(twist,recipe.use.size())]
	var height := lerpf(recipe.h.x,recipe.h.y,float((seed>>16)&65535)/65535.)
	var breadth := lerpf(recipe.w.x,recipe.w.y,float((twist>>16)&65535)/65535.)
	if excluded(p, breadth): return false
	var turn := TAU * float(twist & 65535) / 65536.
	_store(kind,p,turn,height,breadth)
	return true


## One that somebody has planted beside a house. Neighbours of another survey leave it its place.
func garden(rule: Dictionary, shrub: bool, p: Vector3, seed: int) -> void:
	var use: Array = rule.get("shrubs" if shrub else "trees",[])
	if use.is_empty() or _measured(p): return
	var twist := hash(Vector2i(seed,31))
	var kind := _names.find(use[posmod(twist,use.size())])
	if kind < 0: return
	var tall: Array = rule.get("low" if shrub else "height",[1.,2.])
	var wide: Array = rule.get("low_breadth" if shrub else "breadth",[1.,2.])
	var breadth := lerpf(wide[0],wide[1],float((twist>>12)&4095)/4095.)
	if excluded(p, breadth): return
	_store(kind,p,TAU*float(twist & 65535)/65536.,lerpf(tall[0],tall[1],float((seed>>4)&4095)/4095.),breadth)


## Measured roots take precedence over estimates in the area of the crown.
func fix(species: String, p: Vector3, turn: float, height: float, breadth: float) -> void:
	var kind := _names.find(species)
	if kind < 0 or minf(height,breadth) <= 0. or excluded(p, breadth): return
	var gap := clampf(breadth*.46,.5,CELL)
	for x in range(floori((p.x-gap)/CELL),floori((p.x+gap)/CELL)+1):
		for z in range(floori((p.z-gap)/CELL),floori((p.z+gap)/CELL)+1):
			_pinned.get_or_add(Vector2i(x,z),[]).append(Vector4(p.x,gap*gap,p.z,breadth))
	_store(kind,p,turn,height,breadth)


func _store(kind: int, p: Vector3, turn: float, height: float, breadth: float) -> void:
	var pos := Vector2(p.x,p.z)
	var key := Vector2i((pos/CELL).floor())
	var rows: PackedFloat32Array = _cells.get_or_add(key,PackedFloat32Array())
	rows.append_array(PackedFloat32Array([kind,p.x,p.y,p.z,turn,height,breadth,-1.]))
	_index(key)


func _index(key: Vector2i) -> void:
	var patch := Vector2i((Vector2(key) * CELL / PATCH).floor())
	patches[patch] = true
	var area := Rect2(Vector2(key)*CELL,Vector2.ONE*CELL)
	_bounds = area if not _bounds.has_area() else _bounds.merge(area)


func _append(rect: Rect2, by: Vector2, seen: Dictionary, out: PackedFloat32Array) -> void:
	var area := Rect2(rect.position-by,rect.size).intersection(_bounds)
	if not area.has_area(): return
	for x in range(floori(area.position.x/CELL),ceili(area.end.x/CELL)):
		for z in range(floori(area.position.y/CELL),ceili(area.end.y/CELL)):
			var key := Vector2i(x,z)
			if not _cells.has(key): continue
			var rows: PackedFloat32Array = _cells[key]
			for i in range(0,rows.size(),STRIDE):
				var local := Vector2(rows[i+1],rows[i+3])
				if not area.has_point(local): continue
				var world := local + by
				# The two resident surveys share their end row and sometimes
				# a patch of grid around it. Never draw a trunk twice.
				if seen.has(world): continue
				seen[world] = true
				out.append_array(PackedFloat32Array([rows[i],world.x,rows[i+2],world.y,
						rows[i+4],rows[i+5],rows[i+6],rows[i+7]]))


## Immutable snapshot for planting/Thicket. No callers need a scene node
## or its transforms to stay alive while they prepare a tile.
class View:
	var parts := {}

	func rows(rect: Rect2) -> PackedFloat32Array:
		var seen := {}
		var out := PackedFloat32Array()
		for part: Array in parts.values():
			part[0]._append(rect,part[1],seen,out)
		return out
