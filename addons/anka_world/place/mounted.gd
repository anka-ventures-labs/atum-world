extends Node3D
## Stand a mounted place package (`res://places/<id>/`, pinned by `tools/play/place.py`)
## from its own data in one call, without any place names, coordinates or tuning in the engine.
##
##   var world := Mounted.new()
##   add_child(world)
##   world.stand("ocean_park_hanoi", {"camera": camera, "rig": rig})
##   world.step(dt, eye)
##
## Each part that has data in the package stands automatically; absent parts stand nothing.
## A game may switch off (`{"parts": {"lamps": false}}`), configure (`{"parts": {"finish": {...}}}`),
## or replace (`{"parts": {"landmarks": my_node}}`) any part, and layer its own JSON facts over
## the package's `data/place.json` (`"facts"` / `"overlay"`) or other data files (`"overlays"`).
## Two `Mounted` instances can stand side by side under different positions, sharing one rig/camera.

const Place := preload("../place.gd")
const Threads := preload("../threads.gd")
const Rig := preload("../lighting/light_rig.gd")
const Clock := preload("../lighting/clock.gd")
const Wet := preload("../weather/wet.gd")
const Ground := preload("../walking/ground.gd")
const Town := preload("../streets/town.gd")
const Finish := preload("../finish/finish.gd")

const KNOWN_PARTS := [
	"rig", "town", "finish", "ground", "plants",
	"water", "shore", "mirror", "skyline", "canyon", "lawn", "pits",
	"furniture", "lamps", "signs", "shopfronts", "fences",
	"landmarks", "porches", "far_country",
	"road", "corridor", "coast",
]

## Mounted package id (empty until stand() succeeds).
var id := ""
## Parsed `place.package.json` manifest.
var manifest := {}
## Merged `data/place.json` facts (package + game overlay).
var facts := {}
## Effective options passed to stand().
var options := {}
## Quality tier: "full", "middle" or "cheap".
var quality := "full"

## Primary exposed nodes/objects handed out to games.
var rig: Rig
var clock: Clock
var wet: Wet
var camera: Camera3D
var town: Town
var finish: Finish
var fallback_ground: Ground

var _owns_rig := false
var _owns_world_env := false
var _owns_wet := false
var _world_env: WorldEnvironment
var _parts := {}          # part_name -> Node or RefCounted (or custom replacement)
var _disabled := {}       # part_name -> true
var _part_opts := {}      # part_name -> Dictionary
var _replacements := {}   # part_name -> Node or Callable
var _assets := "res://assets"
var _finish_assets := "res://assets/finish"
var _layout := {}
var _views: Array = []
var _named_places := {}
var _rain := 0.0
var _sky_accum := 0.0
var _stood := false
var _stages_total := 1
var _stages_done := 0
var _stage_label := "idle"
var _pending_eye := Vector3.INF
var _last_eye := Vector3.INF
var _last_hour := -1.0


func _exit_tree() -> void:
	teardown()


## Stand the mounted place `place_id`. Returns false with a clear `push_error()` if the package
## is missing, malformed, or options are invalid. Safe to call again after `teardown()`.
func stand(place_id: String, opts: Dictionary = {}) -> bool:
	teardown()
	if not Place.has(place_id):
		push_error("mounted.gd: place '%s' is not mounted under res://places/%s/ (missing place.package.json)" % [place_id, place_id])
		return false
	var pkg := Place.manifest(place_id)
	if pkg.is_empty() or int(pkg.get("format", 0)) != 1:
		push_error("mounted.gd: invalid place.package.json in '%s' (expected format 1)" % place_id)
		return false
	if str(pkg.get("id", "")) != place_id:
		push_error("mounted.gd: manifest id '%s' does not match folder '%s'" % [str(pkg.get("id", "")), place_id])
		return false
	if not _parse_options(opts):
		return false

	id = place_id
	manifest = pkg
	options = opts.duplicate(false)
	_stage_label = "facts"
	_stages_done = 0
	_stages_total = 4

	var base_place: Variant = _load_place_json("data/place.json")
	if base_place == null:
		# A minimal package may omit data/place.json only if it supplies a town or road directly;
		# malformed JSON in an existing data/place.json is refused loudly.
		if Place.exists(id, "data/place.json"):
			push_error("mounted.gd: malformed data/place.json in '%s'" % id)
			teardown()
			return false
		base_place = {}
	if not base_place is Dictionary:
		push_error("mounted.gd: data/place.json in '%s' must be a JSON object" % id)
		teardown()
		return false

	facts = base_place.duplicate(true)
	var overlay_opt = opts.get("overlay", "")
	if overlay_opt is String and not overlay_opt.is_empty():
		var ov = Place.read_json(overlay_opt)
		if ov == null:
			push_error("mounted.gd: unreadable overlay '%s' for '%s'" % [overlay_opt, id])
			teardown()
			return false
		facts = Place.merge(facts, ov)
	elif overlay_opt is Dictionary:
		facts = Place.merge(facts, overlay_opt)
	if opts.has("facts"):
		if not opts.facts is Dictionary:
			push_error("mounted.gd: options.facts must be a Dictionary")
			teardown()
			return false
		facts = Place.merge(facts, opts.facts)

	_layout = facts.get("layout", {}) if facts.get("layout") is Dictionary else {}
	if opts.has("offset") and opts.offset is Vector3:
		position = opts.offset

	_setup_env(opts)
	_stages_done = 1

	_stage_label = "finish"
	if not _setup_finish_and_town():
		teardown()
		return false
	_stages_done = 2

	_stage_label = "places"
	_load_places_catalog()
	_stages_done = 3

	_stage_label = "fill"
	var start := start_pose()
	var initial_eye: Vector3 = opts.get("at", start.at) if opts.get("at") is Vector3 else start.at
	_pending_eye = initial_eye
	if opts.get("immediate", false):
		fill(initial_eye)
	else:
		if town:
			town.ahead(to_local(initial_eye))
		_stages_done = _stages_total
		_stage_label = "ready"
	_stood = true
	light(true)
	return true


func _parse_options(opts: Dictionary) -> bool:
	_disabled.clear()
	_part_opts.clear()
	_replacements.clear()
	var q: Variant = opts.get("quality", "full")
	if q == "auto":
		var args := OS.get_cmdline_user_args()
		quality = "cheap" if args.has("--cheap") else "middle" if args.has("--middle") else "full"
	elif q in ["full", "middle", "cheap"]:
		quality = str(q)
	else:
		push_error("mounted.gd: unknown quality '%s' (expected full, middle, cheap or auto)" % str(q))
		return false
	_assets = str(opts.get("assets", "res://assets")).trim_suffix("/")
	_finish_assets = str(opts.get("finish_assets", _assets.path_join("finish"))).trim_suffix("/")
	var parts_cfg = opts.get("parts", {})
	if not parts_cfg is Dictionary:
		push_error("mounted.gd: options.parts must be a Dictionary")
		return false
	for k in parts_cfg:
		var pname := str(k)
		if pname not in KNOWN_PARTS:
			push_error("mounted.gd: unknown part '%s' in options.parts" % pname)
			return false
		var val = parts_cfg[k]
		if val is bool:
			if not val: _disabled[pname] = true
		elif val is Dictionary:
			_part_opts[pname] = val.duplicate(true)
		elif val is Node or val is Callable:
			_replacements[pname] = val
		else:
			push_error("mounted.gd: options.parts['%s'] must be bool, Dictionary, Node or Callable" % pname)
			return false
	return true


func _part_enabled(pname: String) -> bool:
	return not _disabled.has(pname)


func _load_place_json(rel: String, overlay_key := "") -> Variant:
	var over = null
	var overlays = options.get("overlays", {})
	if not overlay_key.is_empty() and overlays is Dictionary and overlays.has(overlay_key):
		var spec = overlays[overlay_key]
		if spec is String and not spec.is_empty():
			over = Place.read_json(spec)
		elif spec is Dictionary:
			over = spec
	var base = Place.read_json(Place.path(id, rel)) if Place.exists(id, rel) else null
	if base == null: return over.duplicate(true) if (over is Dictionary or over is Array) else over
	if over == null: return base
	return Place.merge(base, over)


func _resolve_dir(key: String, candidates: Array) -> String:
	if _layout.has(key):
		var p := Place.ref(id, str(_layout[key]))
		if not p.is_empty() and (DirAccess.dir_exists_absolute(p) or FileAccess.file_exists(p)):
			return p
	for rel in candidates:
		var p := Place.path(id, str(rel))
		if DirAccess.dir_exists_absolute(p) or FileAccess.file_exists(p):
			return p
	return ""


func _setup_env(opts: Dictionary) -> void:
	if opts.get("camera") is Camera3D:
		camera = opts.camera
	if opts.get("wet") is Wet:
		wet = opts.wet
		_owns_wet = false
	else:
		wet = Wet.new()
		_owns_wet = true

	var lat := float(_num_field(facts.get("latitude", 0.0), 0.0))
	var decl := float(_num_field(facts.get("declination", 0.0), 0.0))
	var start_hour := float(opts.get("hour", facts.get("hour", 12.0)))
	clock = Clock.new(lat, decl, start_hour)

	if opts.get("rig") is Rig:
		rig = opts.rig
		_owns_rig = false
	elif _part_enabled("rig") and opts.get("rig", true) != false:
		rig = Rig.new()
		_owns_rig = true
		add_child(rig)
		var profile := _rig_profile()
		rig.setup(profile)
		rig.sun.shadow_enabled = true
		if opts.get("world_environment", true):
			_world_env = WorldEnvironment.new()
			_world_env.environment = rig.environment
			add_child(_world_env)
			_owns_world_env = true
		_parts["rig"] = rig


func _rig_profile() -> Dictionary:
	var profile := {"distance": 1.0, "even_sky": true, "atmosphere": {}}
	var air = facts.get("air", {})
	if air is Dictionary and not air.is_empty():
		var atmo := {"scattering": 2}
		if air.has("depth"): atmo["aerosol_depth"] = float(_num_field(air.depth, 0.2))
		if air.has("angstrom"): atmo["aerosol_angstrom"] = float(_num_field(air.angstrom, 1.3))
		if air.has("albedo"): atmo["aerosol_albedo"] = float(_num_field(air.albedo, 0.93))
		if air.has("asymmetry"): atmo["mie_anisotropy"] = float(_num_field(air.asymmetry, 0.65))
		if air.has("height"): atmo["mie_height"] = float(_num_field(air.height, 1.0))
		if air.has("land"):
			var lv = _vec3_field(air.land, Vector3(0.21, 0.19, 0.16))
			atmo["ground"] = lv
			profile["land"] = lv
		profile["atmosphere"] = atmo
		if air.has("glow"):
			var gv := _vec3_field(air.glow, Vector3(0.002, 0.002, 0.003))
			profile["night_glow"] = Color(gv.x, gv.y, gv.z)
	elif facts.has("aerosol_depth"):
		profile["atmosphere"] = {"aerosol_depth": float(_num_field(facts.aerosol_depth, 0.14))}
	var look_data = _load_place_json("data/look.json", "look")
	if look_data is Dictionary and not look_data.is_empty():
		if look_data.has("by_sun") and look_data.by_sun is Array:
			profile["grade"] = look_data.by_sun
		if look_data.has("air") and look_data.air is Dictionary:
			profile["air_fog"] = look_data.air
		if look_data.has("rig") and look_data.rig is Dictionary:
			var rc: Dictionary = look_data.rig
			if rc.has("adaptation"): profile["adaptation"] = float(rc.adaptation)
			if rc.has("moon"): profile["moon_energy"] = float(rc.moon)
			if rc.has("moon_tone") and rc.moon_tone is Array and rc.moon_tone.size() >= 3:
				profile["moon_color"] = Color(float(rc.moon_tone[0]), float(rc.moon_tone[1]), float(rc.moon_tone[2]))
	return profile


func _setup_finish_and_town() -> bool:
	var town_dir := _resolve_dir("town", ["built/town", "data/town"])
	var finish_dir := _resolve_dir("finish", ["built/finish", "data/finish"])
	var has_town := not town_dir.is_empty() and FileAccess.file_exists(town_dir.path_join("town.json"))
	var has_finish := not finish_dir.is_empty() and FileAccess.file_exists(finish_dir.path_join("finish.json"))

	if _replacements.has("finish"):
		_mount_replacement("finish")
	elif has_finish and _part_enabled("finish"):
		finish = Finish.new()
		add_child(finish)
		finish.cheap = quality == "cheap"
		finish.middle = quality == "middle"
		finish.rich = bool(_part_opts.get("finish", {}).get("rich", true))
		finish.litter_last = bool(_part_opts.get("finish", {}).get("litter_last", true))
		finish.place_root = Place.root(id)
		if quality == "full": finish.depth = "both"
		if camera != null: finish.fronts.watched = camera
		var beside := _resolve_dir("beside", ["built/beside.bin", "data/beside.bin"])
		if not beside.is_empty(): finish.beside_path = beside
		var lawns_f := _resolve_dir("lawns", ["built/lawns.bin", "data/lawns.bin"])
		if not lawns_f.is_empty(): finish.lawns_path = lawns_f
		var sward_f := _resolve_dir("sward", ["built/sward.bin", "data/sward.bin"])
		if not sward_f.is_empty(): finish.sward_path = sward_f
		if not finish.open(finish_dir, _finish_assets):
			finish.queue_free()
			finish = null
		else:
			var finish_over = _load_place_json("data/finish.json", "finish")
			if finish_over is Dictionary and finish_over.has("over") and finish_over.over is Dictionary:
				var apply_signs := not bool(options.get("invented_signs", false)) and _part_enabled("signs")
				finish.apply_over(finish_over.over, apply_signs)
				if options.has("signs") and options.signs is Array:
					finish.how.walls.signs = options.signs.duplicate(true)
			if not _part_enabled("plants"):
				finish.book.plants_at = {}
			_parts["finish"] = finish

	if _replacements.has("town"):
		_mount_replacement("town")
	elif has_town and _part_enabled("town"):
		town = Town.new()
		add_child(town)
		if finish != null:
			finish.dress(town)
			var finish_over = _load_place_json("data/finish.json", "finish")
			if finish_over is Dictionary and finish_over.has("shows") and finish_over.shows is Dictionary:
				finish.apply_show(finish_over.shows, str(options.get("show", "")))
		else:
			town.materials = _plain_town_materials()
		if not town.open(town_dir):
			push_error("mounted.gd: failed to open town in '%s'" % town_dir)
			return false
		if finish != null:
			finish.furnish(town.footing)
			if rig != null and _owns_rig:
				finish.sky(rig, _assets.path_join("skies/decks"))
				if not facts.has("air"):
					rig.profile.land = finish.land()
		_parts["town"] = town
	else:
		# Fallback flat ground for places without a town (or with town switched off).
		fallback_ground = Ground.new()
		fallback_ground.floors = facts.get("floors", []).duplicate(true)
		var blocks: Dictionary = facts.get("blocks", {})
		for bname in blocks:
			var b: Dictionary = blocks[bname]
			fallback_ground.blocks[bname] = {"at": _vec3(b.at), "size": _vec3(b.size)}
		_parts["ground"] = fallback_ground

	# Apply any non-stand-in explicit floors/blocks from place.json on top of ground().
	var g := ground()
	if g != null and g != fallback_ground:
		for f in facts.get("floors", []):
			if f is Dictionary and str(f.get("from", "")) != "stand-in":
				g.floors.append(f)
		var blocks: Dictionary = facts.get("blocks", {})
		for bname in blocks:
			var b: Dictionary = blocks[bname]
			if b is Dictionary and str(b.get("from", "")) != "stand-in":
				g.blocks[bname] = {"at": _vec3(b.at), "size": _vec3(b.size)}
	return true


func _mount_replacement(pname: String) -> void:
	var rep = _replacements[pname]
	if rep is Callable:
		rep = rep.call(self)
	if rep is Node and rep.get_parent() == null:
		add_child(rep)
	if rep != null:
		_parts[pname] = rep


func _plain_town_materials() -> Dictionary:
	var make_plain := func(col: Color, how: Dictionary) -> Material:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.roughness = 0.9
		return wet.over(mat, how) if wet != null else mat
	return {
		"road": make_plain.call(Color(0.2, 0.2, 0.21), {"level": true}),
		"pavement": make_plain.call(Color(0.42, 0.41, 0.39), {"level": true}),
		"wall": make_plain.call(Color(0.66, 0.6, 0.5), {"puddles": 0.0}),
	}


func _load_places_catalog() -> void:
	_views.clear()
	_named_places.clear()
	var views_raw = _load_place_json("data/views.json", "views")
	if views_raw is Array:
		_views = views_raw
	elif views_raw is Dictionary and views_raw.get("views") is Array:
		_views = views_raw.views
	for v in _views:
		if v is Dictionary and v.has("id") and v.has("at"):
			_named_places[str(v.id)] = {"kind": "view", "at": _vec3(v.at), "raw": v}
	var stops_raw = _load_place_json("data/stops.json", "stops")
	if stops_raw is Dictionary and stops_raw.get("stops") is Array:
		for s in stops_raw.stops:
			if s is Dictionary and s.has("at"):
				var key := str(s.get("id", s.get("name", "stop_%d" % _named_places.size())))
				_named_places[key] = {"kind": "stop", "at": _vec2_or_3(s.at), "raw": s}
	var bays_raw = _load_place_json("data/bays.json", "bays")
	if bays_raw is Dictionary and bays_raw.get("bays") is Array:
		for b in bays_raw.bays:
			if b is Dictionary and b.has("at"):
				var key := str(b.get("id", b.get("name", "bay_%d" % _named_places.size())))
				_named_places[key] = {"kind": "bay", "at": _vec2_or_3(b.at), "raw": b}
	var services_raw = _load_place_json("data/services.json", "services")
	if services_raw is Array:
		for s in services_raw:
			if s is Dictionary and s.has("id") and s.has("at"):
				_named_places[str(s.id)] = {"kind": "service", "at": _vec2_or_3(s.at), "raw": s}
	if facts.has("start") and facts.start is Dictionary and facts.start.has("at"):
		_named_places["start"] = {"kind": "start", "at": _vec3(facts.start.at), "yaw": float(facts.start.get("yaw", 0.0)), "raw": facts.start}


## Advance streaming, weather, lighting and staged work for one frame at world position `eye`.
func step(dt: float, eye: Vector3) -> void:
	if not _stood: return
	var local_eye := to_local(eye)
	if clock != null and _owns_rig:
		clock.step(dt)
	if rig != null and _owns_rig:
		rig.time += dt
		if camera != null: rig.toward = -camera.global_basis.z
		_sky_accum += dt
		var redraw := _sky_accum > 0.25
		if redraw: _sky_accum = 0.0
		light(redraw)
	if wet != null and _owns_wet:
		wet.step(dt, _rain)
	if town != null:
		town.follow(eye)
	if finish != null:
		finish.follow(local_eye)
		if wet != null: finish.weather(wet)
	_last_eye = eye


## Synchronously load and settle all visible parts around `eye` (for captures, cuts and tests).
func fill(eye: Vector3) -> void:
	if not _stood and id.is_empty(): return
	var local_eye := to_local(eye)
	if town != null:
		town.fill(eye)
	if finish != null:
		finish.fill(local_eye)
		if wet != null: finish.weather(wet)
	_stages_done = _stages_total
	_stage_label = "ready"
	_last_eye = eye


## Update sun, sky and all active place parts for the current hour (or `force_hour` if >= 0).
func light(redraw_sky := false, force_hour := -1.0) -> void:
	if clock != null and force_hour >= 0.0:
		clock.hour = force_hour
	var cur_hour := clock.hour if clock != null else 12.0
	if rig != null:
		if _owns_rig and clock != null:
			rig.sun_direction = clock.sun()
			rig.cover = minf(_rain * 2.0, 1.0)
			rig.update_light()
			if redraw_sky:
				rig.update_sky()
		if finish != null and not finish.how.is_empty():
			finish.light(rig, cur_hour)
			finish.set_trading(cur_hour, rig)
	_last_hour = cur_hour


## Set rain intensity (0..1) and optional immediate surface wetness when `Mounted` owns `wet`.
func set_weather(rain_amount: float, wet_amount := -1.0) -> void:
	_rain = clampf(rain_amount, 0.0, 1.0)
	if wet != null and wet_amount >= 0.0:
		wet.step(1.0, clampf(wet_amount, 0.0, 1.0), true)


## Progress in [0.0, 1.0] for loading curtains.
func progress() -> float:
	if not _stood:
		return float(_stages_done) / float(maxi(_stages_total, 1))
	return 1.0


## Short human-readable stage name during setup/streaming.
func stage() -> String:
	return _stage_label


## True once all required initial stages are standing.
func ready_to_show() -> bool:
	return _stood and progress() >= 1.0


## Ground / footing object for walkers and vehicles.
func ground() -> RefCounted:
	if town != null and town.footing != null:
		return town.footing
	return fallback_ground


## Static obstacle summary (`boxes`, `rounds`, `walls`, `blocks`) for bodies and collision builders.
func hulls() -> Dictionary:
	var g := ground()
	if g == null:
		return {"blocks": {}, "floors": [], "walls": []}
	var out := {"blocks": g.blocks, "floors": g.floors, "walls": []}
	if "outlines" in g: out["outlines"] = g.outlines
	return out


## Named places (views, stops, bays, services, start) in local/world coordinates.
func places() -> Dictionary:
	return _named_places


## Lookup one named place by id, or {} if unknown.
func place_at(place_name: String) -> Dictionary:
	return _named_places.get(place_name, {})


## Fixed camera views from `data/views.json`.
func views() -> Array:
	return _views


## Starting pose (`{"at": Vector3, "yaw": float}`), snapped to ground when standing in a town.
func start_pose() -> Dictionary:
	var raw: Dictionary = facts.get("start", {}) if facts.get("start") is Dictionary else {}
	var at := _vec3(raw.get("at", [0, 0, 0]))
	var yaw := float(raw.get("yaw", 0.0))
	if town != null and town.footing != null:
		var snapped: Vector3 = town.footing.standing(at)
		if snapped.is_finite():
			at = snapped
	return {"at": at + position, "yaw": yaw}


## Retrieve a live part node/object by name, or null if absent/disabled.
func part(pname: String) -> Variant:
	return _parts.get(pname, null)


## Names of all parts that are currently standing.
func active_parts() -> PackedStringArray:
	var names := PackedStringArray()
	for k in _parts:
		names.append(str(k))
	names.sort()
	return names


## Tear down every owned node, thread task and reference cleanly without leaks.
func teardown() -> void:
	Threads.settle()
	_stood = false
	_stage_label = "idle"
	_stages_done = 0
	if town != null:
		town.close()
	for pname in _parts.keys():
		var item = _parts[pname]
		if item is Node and is_instance_valid(item) and item.get_parent() == self:
			if item == rig and not _owns_rig:
				continue
			remove_child(item)
			item.free()
	if _owns_world_env and is_instance_valid(_world_env):
		if _world_env.get_parent() == self:
			remove_child(_world_env)
		_world_env.free()
	_world_env = null
	_owns_world_env = false
	if _owns_rig and is_instance_valid(rig):
		if rig.get_parent() == self:
			remove_child(rig)
		rig.free()
	rig = null
	_owns_rig = false
	if _owns_wet:
		wet = null
	_owns_wet = false
	town = null
	finish = null
	fallback_ground = null
	clock = null
	camera = null
	_parts.clear()
	_views.clear()
	_named_places.clear()
	facts.clear()
	manifest.clear()
	_layout.clear()
	id = ""


static func _num_field(raw: Variant, fallback: float) -> float:
	if raw is Dictionary: return float(raw.get("value", fallback))
	if raw is int or raw is float: return float(raw)
	return fallback


static func _vec3(raw: Variant, fallback := Vector3.ZERO) -> Vector3:
	if raw is Vector3: return raw
	if raw is Array and raw.size() >= 3: return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	return fallback


static func _vec2_or_3(raw: Variant, fallback := Vector3.ZERO) -> Vector3:
	if raw is Vector3: return raw
	if raw is Array:
		if raw.size() >= 3: return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
		if raw.size() == 2: return Vector3(float(raw[0]), 0.0, float(raw[1]))
	return fallback


static func _vec3_field(raw: Variant, fallback := Vector3.ZERO) -> Vector3:
	if raw is Dictionary and raw.has("value"): return _vec3(raw.value, fallback)
	return _vec3(raw, fallback)
