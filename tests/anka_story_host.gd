extends SceneTree
# Proof of addons/anka_world/story/ on a second, completely unlike story:
# - Winter glacier relay station in French (fr) and German (de) (zero shared IDs or words with starter/story)
# - 3 cast members (astrid, henrik, claire), 3 missions (one losable with fallback step)
# - No opening hours, no wait spot
# - Non-walker player (tracked snow rover overriding player_* hooks + save_extra)
# - Custom step kind (kind:calibrate), custom conditions/results, extra key/setting/menu page, frame hook
# - Verifies lab/walker.gd across straight, ways, lose, save_restore, branches (0 skips)
# - Verifies dialogue mood & act (Face + Gestures) ended on hurry, skip and abort
# - Verifies journal (missions, people with standing, papers, map, lessons, dynamic card replay, save/restore)
# - Verifies touch controls in fr & de (zero faults, wait button away, synthetic phone touch play)
# - Verifies versioned saves, v1 migration, partial/junk recovery, newer-version refusal,
#   mid-conversation save refusal, and safe continue/load/new while screens or cinema are open.
#
# Optional display capture:
#   GODOT=$GODOT python3 tools/play/draw.py --path . --script tests/anka_story_host.gd -- --pictures OUT [--phone]

const StoryGame := preload("res://addons/anka_world/story/story_game.gd")
const Walker := preload("res://addons/anka_world/lab/walker.gd")
const Look := preload("res://addons/anka_world/interface/look.gd")
const Touch := preload("res://addons/anka_world/interface/touch.gd")
const Screen := preload("res://addons/anka_world/interface/screen.gd")
const Keep := preload("res://addons/anka_world/interface/keep.gd")

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	ok = false
	push_error("STORY HOST TEST FAIL: " + what)


class RoverStory extends StoryGame:
	var rover: Node3D
	var rover_pos := Vector3(0.0, 0.0, 8.0)
	var rover_yaw := 0.0
	var rover_vel := Vector3.ZERO
	var battery := 100.0
	var beacon_spin := 0.0
	var logbook_clicks := 0
	var glare := 0.5
	var calibrate_done := false
	var extra_ticks := 0
	var _beacon_mesh: MeshInstance3D

	func build_place() -> void:
		super.build_place()
		_beacon_mesh = make_box(Vector3(0.0, 3.2, -6.5), Vector3(0.5, 0.5, 0.5), Color("#ff7b3a"))

	func build_player() -> void:
		rover = Node3D.new()
		rover.name = "SnowRover"
		var hull := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.4, 0.9, 2.2)
		hull.mesh = mesh
		hull.position = Vector3(0.0, 0.55, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#d1492f")
		mat.roughness = 0.72
		hull.material_override = mat
		rover.add_child(hull)
		add_child(rover)
		reset_player(vec3(place.get("start", {}).get("at"), Vector3(0, 0, 8)), float(place.get("start", {}).get("yaw", 0.0)))

	func reset_player(at: Vector3, yaw: float) -> void:
		rover_pos = at
		rover_yaw = yaw
		rover_vel = Vector3.ZERO
		battery = 100.0
		if rover != null:
			rover.position = rover_pos
			rover.rotation.y = rover_yaw

	func step_player(dt: float) -> void:
		view.turn_from_keys(keys, "look", "play", dt)
		var wish := keys.way("move", "play")
		if wish.length_squared() > 0.01: moved = true
		rover_yaw -= wish.x * dt * 1.9
		var fwd := Vector3(-sin(rover_yaw), 0.0, -cos(rover_yaw))
		var speed_cmd := wish.y * (5.5 if keys.held("run", "play") else 3.2)
		rover_vel = fwd * speed_cmd
		var cand := rover_pos + rover_vel * dt
		cand.x = clampf(cand.x, -14.0, 14.0)
		cand.z = clampf(cand.z, -12.0, 12.0)
		rover_pos = cand
		if rover != null:
			rover.position = rover_pos
			rover.rotation.y = rover_yaw

	func player_position() -> Vector3: return rover_pos
	func player_eyes() -> Vector3: return rover_pos + Vector3.UP * 1.45
	func player_velocity() -> Vector3: return rover_vel
	func player_yaw() -> float: return rover_yaw
	func player_subject() -> Node3D: return rover
	func player_seated() -> bool: return true

	func snapshot_player() -> Dictionary:
		return {"at": [rover_pos.x, rover_pos.y, rover_pos.z], "yaw": rover_yaw}

	func restore_player(data: Dictionary) -> void:
		var at := vec3(data.get("at"), Vector3(0, 0, 8))
		reset_player(at, float(data.get("yaw", 0.0)))

	func register_steps() -> void:
		register_step("kind:calibrate", _run_calibrate)

	func _run_calibrate(run: int) -> void:
		var step := host.current_step()
		var mark: Dictionary = step.get("mark", {})
		var target := place_point(mark.get("place", ""))
		while host.is_live(run):
			if not await host.press(run, str(step.id), target, 3.0, str(step.get("label", "spot.calibrate")), {}, {"car": "also"}): return
			calibrate_done = true
			var fid := str(step.get("fact", ""))
			if fid != "": line.set_fact(fid)
			line.tick(0.0)
			save_slot("auto")
			return

	func ask_extra(w: PackedStringArray) -> bool:
		if w.size() == 1 and w[0] == "battery_ok": return battery >= 10.0
		return false

	func perform_extra(w: PackedStringArray) -> bool:
		if w.size() >= 2 and w[0] == "drain":
			battery = maxf(0.0, battery - float(w[1]))
			return true
		if w.size() >= 2 and w[0] == "charge":
			battery = minf(100.0, battery + float(w[1]))
			return true
		return false

	func extra_keys() -> Array:
		return [{"id": "ping", "keys": [KEY_G], "pad": [JOY_BUTTON_RIGHT_SHOULDER],
			"says": "key.ping", "short": "key.ping.short", "group": "key.group.story", "in": ["play"], "touch": {"play": "near"}}]

	func extra_settings() -> Array:
		return [{"id": "snow_glare", "page": "picture", "kind": "slide", "from": 0.0, "to": 1.0, "step": 0.1, "value": 0.5,
			"says": "set.glare", "apply": func(v: float) -> void: glare = v}]

	func extra_menu_pages() -> Dictionary:
		return {"logbook": {"rows": [{"id": "ping_log", "says": "menu.log_ping"}, "back"]}}

	func customize_menu(pages: Dictionary) -> void:
		pages.pause.rows.insert(2, {"id": "logbook", "says": "menu.logbook"})

	func on_menu_action(page: String, id: String) -> bool:
		if page == "logbook" and id == "ping_log":
			logbook_clicks += 1
			return true
		return false

	func on_action(action: String) -> bool:
		if action == "ping":
			notice(ui.say("hud.ping_ok"))
			return true
		return false

	func save_extra() -> Dictionary:
		return {"battery": battery, "beacon_spin": beacon_spin}

	func restore_extra(data: Dictionary) -> void:
		var b: Variant = data.get("battery", 100.0)
		battery = clampf(float(b), 0.0, 100.0) if (b is int or b is float) and is_finite(float(b)) else 100.0
		var s: Variant = data.get("beacon_spin", 0.0)
		beacon_spin = float(s) if (s is int or s is float) and is_finite(float(s)) else 0.0

	func step_extra(dt: float) -> void:
		extra_ticks += 1
		beacon_spin = fmod(beacon_spin + dt * 1.5, TAU)
		if is_instance_valid(_beacon_mesh): _beacon_mesh.rotation.y = beacon_spin


func _initialize() -> void: run.call_deferred()


static func _write_json(path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


static func _build_fixture_data(dir: String) -> void:
	_write_json(dir.path_join("manifest.json"), {
		"root": ".",
		"hours_per_day": 24,
		"title": "station.title",
		"subtitle": "station.subtitle",
		"end_title": "ending.head",
		"languages": ["fr", "de"],
		"language_names": {"fr": "Français", "de": "Deutsch"},
		"placeholders": ["n", "of", "what", "cap", "other", "hour", "move", "use", "ping"],
		"credits": [{"head": "station.credits_h", "text": "station.credits_b"}],
		"cast": ["player", "astrid", "henrik", "claire"],
		"places": ["depot", "radio_hut", "mast_south", "helipad", "ice_ridge"],
		"conditions": ["moved", "closed", "battery_ok", "bond", "feeling", "standing", "chapter", "knows", "at", "available", "can_do", "claimed", "meeting"],
		"results": ["drain", "charge", "bond", "feeling", "remember", "forget", "tell", "spread", "claim", "release", "meet", "cancel_meeting"],
		"external_facts": ["astrid.briefed", "mast.tuned", "crate.caught", "crate.missed", "crate.salvaged", "henrik.debriefed", "beacon.sent"],
		"output_facts": ["relay.online"],
		"files": {
			"stops": "missions.json",
			"dialogues": ["dialogues.json"],
			"choices": "choices.json",
			"place": "place.json",
			"people": "people.json",
			"regard": "regard.json",
			"schedules": "schedules.json",
			"texts": {"fr": "words/fr.json", "de": "words/de.json"},
		},
	})
	_write_json(dir.path_join("place.json"), {
		"latitude": {"value": 68.0, "from": "stand-in"},
		"declination": {"value": -18.0, "from": "stand-in"},
		"aerosol_depth": {"value": 0.08, "from": "stand-in"},
		"hour": 11.0,
		"acoustics": false,
		"start": {"at": [0.0, 0.0, 8.0], "yaw": 0.0},
		"floors": [{"min_x": -16.0, "max_x": 16.0, "min_z": -14.0, "max_z": 14.0, "y": 0.0, "color": "#d5dde5"}],
		"blocks": {
			"hut_body": {"at": [-9.0, 1.8, -4.0], "size": [4.0, 3.6, 5.0], "color": "#4f6478"},
			"mast_base": {"at": [8.5, 2.2, -5.0], "size": [1.4, 4.4, 1.4], "color": "#7b8a99"},
			"ice_wall": {"at": [0.0, 1.5, -12.0], "size": [28.0, 3.0, 1.2], "color": "#b9cad8"},
			"ridge_rock": {"at": [11.0, 1.2, 5.0], "size": [2.4, 2.4, 3.0], "color": "#647280"},
		},
		"places": {
			"depot": {"at": [0.0, 0.0, 8.0], "yaw": 0.0},
			"radio_hut": {"at": [-5.2, 0.0, -3.5], "yaw": 0.7},
			"mast_south": {"at": [6.0, 0.0, -4.8], "yaw": -0.8},
			"helipad": {"at": [0.0, 0.0, -5.5], "yaw": 0.0},
			"ice_ridge": {"at": [8.2, 0.0, 4.8], "yaw": -1.2},
		},
		"map": {
			"credit": "map.glacier_credit",
			"zoom": 12.0,
			"pins": [
				{"id": "signal_check", "place": "radio_hut", "letter": "R", "says": "pin.hut", "colour": "#4f6478"},
				{"id": "mast_south", "place": "mast_south", "letter": "M", "says": "pin.mast", "colour": "#d1492f"},
				{"id": "flare_drop", "place": "helipad", "letter": "H", "says": "pin.pad", "colour": "#2f7d6e"},
				{"id": "ice_ridge", "place": "ice_ridge", "letter": "G", "says": "pin.ridge", "colour": "#647280"},
			],
		},
	})
	_write_json(dir.path_join("people.json"), {
		"library": "",
		"player": {"id": "player", "name": "crew.driver", "height": 1.74, "eye": 1.62, "top": "#c7482d", "legs": "#232a32"},
		"cast": {
			"astrid": {
				"name": "crew.astrid", "note": "crew.astrid.note",
				"knows": ["crew.astrid.k1", {"text": "crew.astrid.k2", "when": ["fact freq.low"]}],
				"height": 1.68, "eye": 1.58, "top": "#2f5f7f", "legs": "#1e2730",
			},
			"henrik": {
				"name": "crew.henrik", "note": "crew.henrik.note",
				"knows": ["crew.henrik.k1"],
				"height": 1.82, "eye": 1.71, "top": "#7c5132", "legs": "#26282b",
			},
			"claire": {
				"name": "crew.claire", "note": "crew.claire.note",
				"knows": ["crew.claire.k1"],
				"height": 1.65, "eye": 1.55, "top": "#3d7a5e", "legs": "#22292f",
			},
		},
	})
	_write_json(dir.path_join("regard.json"), {
		"astrid": {"min": -3, "max": 8, "steps": [{"id": "cold", "from": -3}, {"id": "steady", "from": 0}, {"id": "ally", "from": 2}]},
		"henrik": {"min": -3, "max": 8, "steps": [{"id": "cold", "from": -3}, {"id": "steady", "from": 0}, {"id": "ally", "from": 2}]},
		"claire": {"min": -3, "max": 8, "steps": [{"id": "cold", "from": -3}, {"id": "steady", "from": 0}, {"id": "ally", "from": 2}]},
	})
	_write_json(dir.path_join("schedules.json"), {
		"hours_per_day": 24,
		"people": {
			"astrid": {"schedule": [{"from": 0, "to": 24, "place": "radio_hut", "do": ["talk"]}]},
			"henrik": {"schedule": [{"from": 0, "to": 24, "place": "mast_south", "do": ["talk"]}]},
			"claire": {"schedule": [{"from": 0, "to": 24, "place": "helipad", "do": ["talk"]}]},
		},
	})
	_write_json(dir.path_join("choices.json"), {
		"freq_pick": {
			"over": "crew.astrid",
			"ask": "pick.freq.ask",
			"note": "pick.freq.note",
			"options": [
				{"id": "low", "text": "pick.freq.low", "then": ["fact freq.low", "bond astrid 2 picked_low", "drain 15"]},
				{"id": "high", "text": "pick.freq.high", "then": ["fact freq.high", "bond henrik 2 picked_high", "drain 10"]},
			],
		},
	})
	_write_json(dir.path_join("dialogues.json"), {
		"briefing_talk": [
			{"who": "astrid", "place": "radio_hut", "text": "line.brief.1", "mood": "worried", "act": "point"},
			{"who": "player", "place": "radio_hut", "text": "line.brief.2"},
			{"who": "astrid", "place": "radio_hut", "text": "line.brief.3", "mood": "smile", "act": "nod"},
		],
		"drop_missed": [
			{"who": "claire", "place": "helipad", "text": "line.missed.1", "mood": "angry", "act": "shrug"},
			{"who": "player", "place": "helipad", "text": "line.missed.2"},
		],
		"dispatch_done": [
			{"who": "claire", "place": "radio_hut", "text": "line.done.1", "mood": "grin", "act": "wave"},
			{"who": "henrik", "place": "radio_hut", "text": "line.done.2", "mood": "smile", "act": "nod"},
		],
	})
	_write_json(dir.path_join("missions.json"), {
		"stops": [
			{
				"id": "signal_check",
				"name": "op1.name",
				"note": "op1.note",
				"beats": [
					{"at": "start", "kind": "card", "id": "op1_intro", "data": {"kicker": "tag.op", "title": "op1.name", "short": true}},
					{"after": "greet_astrid", "kind": "scene", "id": "briefing_talk"},
					{"after": "tune_mast", "kind": "paper", "id": "station_log", "data": {
						"title": "doc.log.title", "note": "doc.log.note",
						"pages": [{"heading": "doc.log.head", "rows": [["doc.log.k1", "doc.log.v1"]], "text": "doc.log.body", "sign": "doc.log.sign"}],
					}},
					{"at": "end", "kind": "card", "id": "op1_end", "data": {
						"kicker": "tag.done", "title": "op1.name",
						"rows": [
							["tag.band", {"first": [[["fact freq.low"], "val.low"], [["fact freq.high"], "val.high"]], "else": "val.none"}],
							["tag.astrid", {"standing": "astrid"}],
						],
					}},
				],
				"steps": [
					{"id": "greet_astrid", "kind": "talk", "text": "act.greet", "label": "act.greet",
						"mark": {"who": "astrid", "place": "radio_hut"}, "fact": "astrid.briefed", "done": ["fact astrid.briefed"]},
					{"id": "choose_freq", "kind": "choice", "text": "act.choose", "choice": "freq_pick",
						"when": ["step signal_check/greet_astrid"],
						"any": [["fact freq.low"], ["fact freq.high"]],
						"then": ["in 1 unless fact beacon.sent: fact storm.warning"]},
					{"id": "tune_mast", "kind": "calibrate", "text": "act.tune", "label": "spot.calibrate",
						"mark": {"place": "mast_south"}, "fact": "mast.tuned",
						"when": ["step signal_check/choose_freq", "battery_ok"], "done": ["fact mast.tuned"]},
				],
			},
			{
				"id": "flare_drop",
				"name": "op2.name",
				"note": "op2.note",
				"when": ["done signal_check"],
				"beats": [
					{"after_lost": "catch_drop", "kind": "scene", "id": "drop_missed"},
				],
				"steps": [
					{"id": "catch_drop", "kind": "use", "text": "act.catch", "label": "act.catch",
						"mark": {"who": "claire", "place": "helipad"}, "fact": "crate.caught",
						"done": ["fact crate.caught"], "lost": ["fact crate.missed"],
						"else": ["fact need.salvage"], "then": ["bond claire 2 clean_catch"]},
					{"id": "salvage_ridge", "kind": "use", "text": "act.salvage", "label": "act.salvage",
						"requires": ["fact need.salvage"], "mark": {"place": "ice_ridge"},
						"fact": "crate.salvaged", "done": ["fact crate.salvaged"]},
					{"id": "debrief_henrik", "kind": "talk", "text": "act.debrief", "label": "act.debrief",
						"when": ["past flare_drop/catch_drop"], "mark": {"who": "henrik", "place": "mast_south"},
						"fact": "henrik.debriefed", "done": ["fact henrik.debriefed"], "then": ["charge 20"]},
				],
			},
			{
				"id": "dispatch_call",
				"name": "op3.name",
				"note": "op3.note",
				"when": ["done flare_drop"],
				"beats": [
					{"after": "send_beacon", "kind": "scene", "id": "dispatch_done"},
					{"at": "end", "kind": "card", "id": "glacier_finale", "data": {
						"kicker": "ending.kicker", "title": "ending.head", "note": "ending.note", "grand": true, "ends": true,
						"rows": [
							["tag.supply", {"first": [[["step flare_drop/catch_drop"], "val.caught"], [["lost flare_drop/catch_drop"], "val.salvaged"]], "else": "val.none"}],
							["tag.claire", {"standing": "claire"}],
						],
					}},
				],
				"steps": [
					{"id": "send_beacon", "kind": "calibrate", "text": "act.beacon", "label": "spot.calibrate",
						"mark": {"place": "radio_hut"}, "fact": "beacon.sent",
						"done": ["fact beacon.sent"], "then": ["fact relay.online", "drop fact storm.warning"]},
				],
			},
		],
		"notices": [{"id": "storm_alert", "fact": "storm.warning", "text": "alert.storm"}],
		"lessons": [
			{"id": "drive_rover", "action": "move", "at": ["signal_check/greet_astrid"], "text": "tip.drive", "done": ["moved"], "priority": 10},
			{"id": "ping_radio", "action": "ping", "at": ["signal_check/tune_mast"], "text": "tip.ping", "done": ["fact mast.tuned"], "priority": 5},
		],
	})
	var fr := {
		"station.title": "Relais Glaciaire",
		"station.subtitle": "Trois missions sur la crête enneigée",
		"station.credits_h": "Station Polaire",
		"station.credits_b": "Scénario d'essai sur le socle narratif.",
		"crew.driver": "Pilote",
		"crew.astrid": "Astrid",
		"crew.astrid.note": "Cheffe météo au poste radio.",
		"crew.astrid.k1": "Surveille le baromètre jour et nuit.",
		"crew.astrid.k2": "A validé la bande basse.",
		"crew.henrik": "Henrik",
		"crew.henrik.note": "Technicien d'antenne au mât sud.",
		"crew.henrik.k1": "Entretient le mât sous la glace.",
		"crew.claire": "Claire",
		"crew.claire.note": "Pilote de ravitaillement à l'hélisurface.",
		"crew.claire.k1": "Assure le largage des caisses.",
		"op1.name": "Contrôle radio",
		"op1.note": "Rejoindre Astrid, choisir la bande et régler le mât.",
		"op2.name": "Largage de vivres",
		"op2.note": "Réceptionner la caisse ou la récupérer sur la crête.",
		"op3.name": "Appel général",
		"op3.note": "Émettre la balise finale depuis le poste radio.",
		"act.greet": "Parler à Astrid",
		"act.choose": "Choisir la fréquence",
		"act.tune": "Régler le mât sud",
		"act.catch": "Recevoir le largage",
		"act.salvage": "Récupérer la caisse sur la crête",
		"act.debrief": "Faire le point avec Henrik",
		"act.beacon": "Émettre la balise",
		"spot.calibrate": "Calibrer",
		"pick.freq.ask": "Quelle bande ouvrir avant la tempête ?",
		"pick.freq.note": "Les deux portent jusqu'au fjord.",
		"pick.freq.low": "Bande basse (portée longue)",
		"pick.freq.high": "Bande haute (signal clair)",
		"line.brief.1": "La rafale monte vite. Le mât sud décroche déjà.",
		"line.brief.2": "La chenillette est prête, je pars régler l'antenne.",
		"line.brief.3": "Choisis ta fréquence, puis règle le mât.",
		"line.missed.1": "Le vent a poussé la caisse vers la crête de glace !",
		"line.missed.2": "Je file la récupérer avec la chenillette.",
		"line.done.1": "Balise captée sur toute la vallée. Beau travail !",
		"line.done.2": "Le relais tient bon pour toute la semaine.",
		"doc.log.title": "Journal d'antenne",
		"doc.log.note": "Relevé du mât sud.",
		"doc.log.head": "Mesures",
		"doc.log.k1": "Vent",
		"doc.log.v1": "64 km/h",
		"doc.log.body": "Tension stable après réglage manuel.",
		"doc.log.sign": "— Henrik",
		"tag.op": "Opération",
		"tag.done": "Terminé",
		"tag.band": "Bande",
		"tag.astrid": "Astrid",
		"tag.supply": "Caisse",
		"tag.claire": "Claire",
		"ending.kicker": "Relais actif",
		"ending.head": "Station sécurisée",
		"ending.note": "Le signal porte de nouveau sur la vallée.",
		"val.low": "Bande basse",
		"val.high": "Bande haute",
		"val.caught": "Reçue au sol",
		"val.salvaged": "Récupérée sur la crête",
		"val.none": "Aucune",
		"standing.cold": "Froid",
		"standing.steady": "Fiable",
		"standing.ally": "Allié",
		"alert.storm": "Avis de rafale sur la crête.",
		"hud.ping_ok": "Impulsion radio envoyée",
		"tip.drive": "Conduis la chenillette avec {move}.",
		"tip.ping": "Appuie sur {ping} pour tester la radio.",
		"key.ping": "Impulsion radio",
		"key.ping.short": "Bip",
		"key.use.short": "Agir",
		"key.wait.short": "Pause",
		"key.journal.short": "Carnet",
		"key.hurry.short": "Suite",
		"key.skip.short": "Passer",
		"set.glare": "Éclat neige",
		"menu.logbook": "Journal de bord",
		"menu.log_ping": "Noter la position",
		"map.glacier_credit": "Croquis du glacier (essai)",
		"pin.hut": "Poste radio",
		"pin.mast": "Mât sud",
		"pin.pad": "Hélisurface",
		"pin.ridge": "Crête de glace",
	}
	var de := {
		"station.title": "Gletscherfunk",
		"station.subtitle": "Drei Einsätze auf dem verschneiten Grat",
		"station.credits_h": "Polarstation",
		"station.credits_b": "Testszenario auf dem gemeinsamen Story-Modul.",
		"crew.driver": "Fahrer",
		"crew.astrid": "Astrid",
		"crew.astrid.note": "Wetterleiterin in der Funkhütte.",
		"crew.astrid.k1": "Überwacht das Barometer rund um die Uhr.",
		"crew.astrid.k2": "Hat das tiefe Band freigegeben.",
		"crew.henrik": "Henrik",
		"crew.henrik.note": "Antennentechniker am Südmast.",
		"crew.henrik.k1": "Hält den Mast im Eis betriebsbereit.",
		"crew.claire": "Claire",
		"crew.claire.note": "Versorgungspilotin am Landeplatz.",
		"crew.claire.k1": "Fliegt die Kisten bei jedem Wetter ein.",
		"op1.name": "Funkprüfung",
		"op1.note": "Astrid treffen, Frequenz wählen und den Mast abstimmen.",
		"op2.name": "Abwurf sichern",
		"op2.note": "Die Kiste auffangen oder am Eisgrat bergen.",
		"op3.name": "Notruf senden",
		"op3.note": "Das Schlussfeuer aus der Funkhütte absetzen.",
		"act.greet": "Mit Astrid sprechen",
		"act.choose": "Frequenz wählen",
		"act.tune": "Südmast abstimmen",
		"act.catch": "Abwurf sichern",
		"act.salvage": "Kiste am Grat bergen",
		"act.debrief": "Mit Henrik abgleichen",
		"act.beacon": "Bake senden",
		"spot.calibrate": "Abstimmen",
		"pick.freq.ask": "Welches Band soll vor dem Sturm öffnen?",
		"pick.freq.note": "Beide erreichen das Tal.",
		"pick.freq.low": "Tiefband (weite Reichweite)",
		"pick.freq.high": "Hochband (klares Signal)",
		"line.brief.1": "Die Böen nehmen zu. Der Südmast verliert schon Takt.",
		"line.brief.2": "Die Raupe läuft, ich fahre gleich zum Mast.",
		"line.brief.3": "Wähl das Band und stimme dann die Antenne ab.",
		"line.missed.1": "Der Wind hat die Kiste auf den Eisgrat getrieben!",
		"line.missed.2": "Ich hole sie sofort mit der Raupe zurück.",
		"line.done.1": "Bake im ganzen Tal empfangen. Starke Leistung!",
		"line.done.2": "Das Relais hält die ganze Woche durch.",
		"doc.log.title": "Antennenprotokoll",
		"doc.log.note": "Messwerte vom Südmast.",
		"doc.log.head": "Messung",
		"doc.log.k1": "Wind",
		"doc.log.v1": "64 km/h",
		"doc.log.body": "Spannung nach Abgleich stabil.",
		"doc.log.sign": "— Henrik",
		"tag.op": "Einsatz",
		"tag.done": "Erledigt",
		"tag.band": "Band",
		"tag.astrid": "Astrid",
		"tag.supply": "Kiste",
		"tag.claire": "Claire",
		"ending.kicker": "Relais aktiv",
		"ending.head": "Station gesichert",
		"ending.note": "Das Signal trägt wieder bis ins Tal.",
		"val.low": "Tiefband",
		"val.high": "Hochband",
		"val.caught": "Direkt gesichert",
		"val.salvaged": "Am Grat geborgen",
		"val.none": "Keine",
		"standing.cold": "Kühl",
		"standing.steady": "Verlässlich",
		"standing.ally": "Vertraut",
		"alert.storm": "Sturmwarnung über dem Grat.",
		"hud.ping_ok": "Funkimpuls gesendet",
		"tip.drive": "Steuere die Raupe mit {move}.",
		"tip.ping": "Drücke {ping} für einen Funktest.",
		"key.ping": "Funkimpuls",
		"key.ping.short": "Funk",
		"key.use.short": "Aktion",
		"key.wait.short": "Warten",
		"key.journal.short": "Buch",
		"key.hurry.short": "Weiter",
		"key.skip.short": "Skip",
		"set.glare": "Schneeglanz",
		"menu.logbook": "Logbuch",
		"menu.log_ping": "Position eintragen",
		"map.glacier_credit": "Gletscherskizze (Test)",
		"pin.hut": "Funkhütte",
		"pin.mast": "Südmast",
		"pin.pad": "Landeplatz",
		"pin.ridge": "Eisgrat",
	}
	_write_json(dir.path_join("words/fr.json"), fr)
	_write_json(dir.path_join("words/de.json"), de)


func _open_station(data_dir: String, saves_path: String, auto := false) -> RoverStory:
	var scene := RoverStory.new()
	scene.data_dir = data_dir
	scene.saves = saves_path
	scene.auto_start = auto
	root.add_child(scene)
	return scene


func _close_scene(scene: Node) -> void:
	for i in 3: await process_frame
	if is_instance_valid(scene): scene.free()
	await process_frame


func _key(code: Key, pressed := true) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	return e


func _touch_ev(index: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	return e


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var tmp := OS.get_cache_dir().path_join("atum-story-host-%d" % OS.get_process_id())
	var data_dir := tmp.path_join("data")
	_build_fixture_data(data_dir)

	if args.has("--dump-data"):
		var dst := args[args.find("--dump-data") + 1]
		_build_fixture_data(dst)
		quit(0)
		return
	if args.has("--pictures"):
		var out_dir := args[args.find("--pictures") + 1]
		await _capture_pictures(data_dir, tmp.path_join("cap_saves"), out_dir, args.has("--phone"))
		quit(0)
		return

	root.size = Vector2i(1280, 720)
	# Only the shapes, for whoever works on the layout: -- --shapes
	if args.has("--shapes"):
		await _test_every_shape(data_dir, tmp.path_join("shape_saves"))
		print("ANKA STORY HOST SHAPES %s, %d checks" % ["OK" if ok else "FAILED", checks])
		quit(0 if ok else 1)
		return
	if args.has("--storeys"):
		await _test_stacked_storey_blocks(tmp.path_join("storey_test"))
		print("ANKA STORY HOST STOREYS %s, %d checks" % ["OK" if ok else "FAILED", checks])
		quit(0 if ok else 1)
		return
	await _test_stacked_storey_blocks(tmp.path_join("storey_test"))
	await _test_story_gaps(tmp.path_join("gaps_test"))
	await _test_walker_every_branch(data_dir, tmp)
	await _test_mood_act_and_cinema_lifecycle(data_dir, tmp.path_join("cinema_saves"))
	await _test_rover_extensions_journal_and_touch(data_dir, tmp.path_join("ext_saves"))
	await _test_question_left_and_late(data_dir, tmp.path_join("left_saves"))
	await _test_saves_versioning_junk_and_safe_transitions(data_dir, tmp.path_join("save_tests"))
	await _test_every_shape(data_dir, tmp.path_join("shape_saves"))

	await create_timer(0.1).timeout
	if ok and checks > 0:
		print("ANKA STORY HOST OK, %d checks" % checks)
	quit(0 if (ok and checks > 0) else 1)


func _test_walker_every_branch(data_dir: String, tmp: String) -> void:
	var seq := [0]
	var to_free := []
	var make_world := func() -> Dictionary:
		seq[0] += 1
		var scene := _open_station(data_dir, tmp.path_join("w_%d" % seq[0]), true)
		return {
			"scene": scene,
			"line": scene.line,
			"step_host": scene.host,
			"advance_hours": func(h: float) -> void:
				scene.clock.advance_hours(h)
				scene.regard.advance()
				scene.schedule.tick(),
			"snapshot": func() -> Dictionary: return scene.snapshot(),
			"restore": func(d: Dictionary) -> void: scene.restore(d),
			"dispose": func() -> void:
				if is_instance_valid(scene):
					scene.set_process(false)
					scene.visible = false
					to_free.append(scene),
		}
	var do_spot := func(ctx: Dictionary) -> bool:
		var scene: RoverStory = ctx.world.scene
		if bool(ctx.get("lose", false)):
			scene.line.set_fact("crate.missed")
			scene.step_world(0.05)
			return true
		var step: Dictionary = ctx.step
		var mark: Dictionary = step.get("mark", {})
		var at: Vector3 = scene.cast_nodes[mark.who].global_position if mark.has("who") and scene.cast_nodes.has(mark.who) else scene.place_point(mark.get("place", ""))
		scene.rover_pos = at
		scene.rover.position = at
		scene.step_world(0.05)
		scene.spots.use(scene.player_position(), scene.player_seated())
		scene.step_world(0.05)
		return true
	var do_choice := func(ctx: Dictionary) -> bool:
		var scene: RoverStory = ctx.world.scene
		scene.step_world(0.05)
		var cid := "low" if int(ctx.way_index) == 0 else "high"
		if scene.choice.is_open(): scene.choice.answer(cid)
		scene.step_world(0.05)
		return true
	var handle_present := func(item: Dictionary, ctx: Dictionary) -> bool:
		var scene: RoverStory = ctx.world.scene
		if item.kind == "scene":
			for row in scene.dialogues.get(str(item.id), []): ctx.say.call(str(row.text))
			if scene.cinema.playing(): scene.cinema.skip()
		elif item.kind == "paper" and scene.paper.is_open():
			scene.paper.shut()
		elif item.kind == "card" and not scene.card.showing().is_empty():
			scene.card.dismiss()
		if scene.line.blocked() and scene.line.presentation().get("token", "") == item.token:
			scene.line.finish(item.token)
		return true
	var ledger := func(world: Dictionary) -> Dictionary:
		var sc: RoverStory = world.scene
		return {
			"low": world.line.has_fact("freq.low"),
			"high": world.line.has_fact("freq.high"),
			"caught": world.line.has_fact("crate.caught"),
			"salvaged": world.line.has_fact("crate.salvaged"),
			"relay": world.line.has_fact("relay.online"),
			"astrid": sc.regard.person("astrid").bond(),
			"henrik": sc.regard.person("henrik").bond(),
			"claire": sc.regard.person("claire").bond(),
			"battery": int(round(sc.battery)),
		}
	var walker := Walker.new({
		"make_world": make_world,
		"handlers": {"talk": do_spot, "use": do_spot, "calibrate": do_spot, "choice": do_choice},
		"present": handle_present,
		"ledger": ledger,
	})
	var report := walker.run_all(["straight", "ways", "lose", "save_restore", "branches"])
	check(report.ok, "Second story walker failed:\n" + Walker.format_report(report))
	check(report.skip_count == 0, "Second story walker had %d skips:\n%s" % [report.skip_count, Walker.format_report(report)])
	check("flare_drop/catch_drop" in report.lost_tested, "Walker exercised losable catch_drop step")
	check("flare_drop/salvage_ridge" in report.reached_steps, "Walker reached fallback salvage_ridge step")
	check("signal_check/tune_mast" in report.reached_steps and "dispatch_call/send_beacon" in report.reached_steps,
		"Walker executed custom kind:calibrate steps")
	check(report.save_points >= 4, "Walker verified save/restore (%d points)" % report.save_points)
	for i in 3: await process_frame
	for s in to_free:
		if is_instance_valid(s): s.free()
	await process_frame


func _test_mood_act_and_cinema_lifecycle(data_dir: String, saves_path: String) -> void:
	var scene := _open_station(data_dir, saves_path, true)
	await process_frame
	scene.card.dismiss()
	await process_frame
	# Trigger briefing_talk (line 0: astrid mood="worried", act="point"; line 1: player; line 2: astrid mood="smile", act="nod")
	scene.line.set_fact("astrid.briefed")
	scene.line.tick(0.0)
	await process_frame
	check(scene.cinema.playing(), "Briefing scene started")
	check(not scene.cast_nodes["astrid"].visible, "World Astrid hidden during cinema")
	# Step past initial lead (0.35 s) so line 0 starts
	for i in 12: scene.step_world(0.05)
	var c_astrid = scene.cast_host.cinema_actor("astrid")
	check(c_astrid != null, "Cinema Astrid actor is a full Controller")
	check(c_astrid.talking, "Cinema Astrid is talking on line 0")
	check(c_astrid.feels() == "worried", "Line 0 applied mood 'worried' (got '%s')" % c_astrid.feels())
	check(c_astrid.doing() == "point", "Line 0 applied gesture 'point' (got '%s')" % c_astrid.doing())
	# Hurry past line 0 -> shot 1 (player): Astrid's gesture and talking MUST end cleanly!
	scene.cinema.hurry_guard = 0.0
	check(scene.cinema.hurry(), "Hurry advanced from line 0 to shot 1")
	check(not c_astrid.talking, "Hurry ended Astrid talking")
	check(c_astrid.doing() == "", "Hurry ended Astrid gesture (got '%s')" % c_astrid.doing())
	# Advance into shot 1 line 0 (player), then hurry to shot 2 (astrid smile + nod)
	for i in 6: scene.step_world(0.05)
	var c_player = scene.cast_host.cinema_actor("player")
	check(c_player != null and c_player.talking and not c_astrid.talking, "Shot 1 switched talking to player")
	check(scene.cinema.hurry(), "Hurry advanced to shot 2")
	for i in 6: scene.step_world(0.05)
	check(c_astrid.feels() == "smile" and c_astrid.doing() == "nod",
		"Shot 2 applied mood 'smile' & act 'nod' (got %s / %s)" % [c_astrid.feels(), c_astrid.doing()])
	# Skip scene -> actors stop talking/acting/mood reset and world cast restored
	scene.cinema.skip()
	await process_frame
	check(not scene.cinema.playing() and scene.cast_nodes["astrid"].visible, "Skip restored world cast")
	check(scene.cast_host.cinema_actor("astrid") == null, "Cinema actors cleaned up after skip")

	# Test abort() directly while playing a dialogue
	var aborted := [false]
	scene.cast_host.play_dialogue(scene.dialogues["dispatch_done"], "radio_hut", scene.place_frame,
		func(tok): return scene.ui.say(tok), scene.sight, {"claire": scene.cast_nodes["claire"]}, func(): aborted[0] = true)
	for i in 12: scene.step_world(0.05)
	var c_claire = scene.cast_host.cinema_actor("claire")
	check(c_claire != null and c_claire.feels() == "grin" and c_claire.doing() == "wave", "Dispatch scene drives grin + wave")
	scene.cast_host.abort_scene()
	check(not scene.cinema.playing() and not aborted[0], "Abort stopped scene without invoking done")
	check(scene.cast_nodes["claire"].visible, "Abort unhid world cast")
	await _close_scene(scene)


func _test_rover_extensions_journal_and_touch(data_dir: String, saves_path: String) -> void:
	var scene := _open_station(data_dir, saves_path)
	await process_frame
	# Languages fr/de parity & glyph coverage
	var fr: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data_dir.path_join("words/fr.json")))
	var de: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data_dir.path_join("words/de.json")))
	var fk := fr.keys(); fk.sort()
	var dk := de.keys(); dk.sort()
	check(fk == dk and fk.size() > 50, "fr/de tables have identical keys")
	check(scene.loc.languages == ["fr", "de"], "Manifest languages loaded (fr, de)")
	# Touch table checks in both languages
	check(Touch.faults_in(scene.keys.rows).is_empty(), "Touch.faults_in clean: %s" % [Touch.faults_in(scene.keys.rows)])
	scene.start_new()
	await process_frame
	scene.card.dismiss()
	await process_frame
	scene.step_world(0.05)
	await process_frame
	for lang in ["fr", "de"]:
		scene.loc.set_language(lang)
		scene.step_world(0.05)
		await process_frame
		var tf := scene.touch.faults(true)
		check(tf.is_empty(), "Touch labels fit in %s: %s" % [lang, tf])
	# Also verify touch labels fit on an upright phone screen (390x844)!
	root.size = Vector2i(390, 844)
	await process_frame
	scene.touch.refresh()
	for lang in ["fr", "de"]:
		scene.loc.set_language(lang)
		scene.step_world(0.05)
		await process_frame
		var ptf := scene.touch.faults(true)
		check(ptf.is_empty(), "Phone touch labels fit in %s: %s" % [lang, ptf])
	root.size = Vector2i(1280, 720)
	await process_frame
	scene.touch.refresh()
	scene.loc.set_language("fr")
	# Lesson action token {move} must resolve via keys.cap, never stay literal "{move}"
	var tip_fr := scene.ui.say("tip.drive", {}, scene.keys.cap)
	check(not tip_fr.contains("{move}") and tip_fr.contains("WASD"), "Lesson action placeholder resolved ('%s')" % tip_fr)
	# No opening hours -> wait button is hidden in touch state
	scene.step_world(0.05)
	var wait_btn := scene.touch.buttons.filter(func(b): return b.id == "wait")
	check(wait_btn.is_empty(), "Wait touch button hidden when story has no opening hours")
	# Non-walker rover moves, frame hook ticks, extra setting & menu page & extra key work
	var p0 := scene.player_position()
	Input.parse_input_event(_key(KEY_W, true))
	Input.flush_buffered_events()
	for i in 12: scene.step_world(1.0 / 30.0)
	Input.parse_input_event(_key(KEY_W, false))
	Input.flush_buffered_events()
	check(scene.player_position().distance_to(p0) > 0.5 and scene.moved, "Custom rover player drives without walker")
	check(scene.extra_ticks >= 12 and scene.beacon_spin > 0.0, "Frame hook step_extra ticked")
	check(scene.settings.put("snow_glare", 0.9) and is_equal_approx(scene.glare, 0.9), "Extra setting applied")
	scene._unhandled_input(_key(KEY_G, true))
	check(scene.notice_label.text == fr["hud.ping_ok"], "Extra key G handled by on_action")
	# Pause menu has journal + custom logbook page
	scene._unhandled_input(_key(KEY_ESCAPE, true))
	await process_frame
	check(scene.menu.is_open() and scene.menu.showing() == "pause", "Pause menu opens")
	scene.menu.go("logbook")
	check(scene.menu.showing() == "logbook", "Custom menu page opens")
	scene.menu._pick("ping_log", "ping_log")
	check(scene.logbook_clicks == 1, "Custom menu action fired")
	scene.menu.shut()
	await process_frame

	# Progress through mission 1 to populate journal: missions, people met with standing, papers, lessons, map
	scene.rover_pos = scene.cast_nodes["astrid"].global_position
	scene.step_world(0.05)
	scene._unhandled_input(_key(KEY_E, true))
	scene.step_world(0.05)
	await process_frame
	scene.cinema.skip()
	await process_frame
	scene.step_world(0.05)
	scene.choice.answer("low")
	await process_frame
	check(is_equal_approx(scene.battery, 85.0), "Custom perform_extra 'drain 15' ran")
	# Delayed storm notice fires after 1.1 hours
	scene.clock.advance_hours(1.1)
	scene.step_world(0.05)
	check(scene.notice_label.text == fr["alert.storm"], "Fact notice from missions.json fired")
	# Custom kind:calibrate step completes mission 1 -> paper -> mission 1 card
	scene.rover_pos = scene.place_point("mast_south")
	scene.step_world(0.05)
	scene._unhandled_input(_key(KEY_E, true))
	scene.step_world(0.05)
	await process_frame
	check(scene.calibrate_done and scene.paper.is_open(), "Custom kind:calibrate finished and opened station_log paper")
	scene.paper.shut()
	await process_frame
	check(not scene.card.showing().is_empty(), "Mission 1 card appeared")
	check(scene.card.text.contains(fr["val.low"]) and scene.card.text.contains(fr["standing.ally"]),
		"Dynamic card rows evaluated first & standing: %s" % scene.card.text)
	scene.card.dismiss()
	await process_frame

	# Open journal with J key and verify all 5 sections!
	scene._unhandled_input(_key(KEY_J, true))
	await process_frame
	check(scene.journal.is_open(), "J key opens journal")
	scene.journal.open("missions")
	await process_frame
	check(scene.journal.text.contains(fr["op1.name"]), "Journal missions lists completed op1")
	scene.journal.open("people", "astrid")
	await process_frame
	check(scene.journal.text.contains(fr["crew.astrid"]) and scene.journal.text.contains(fr["standing.ally"]),
		"Journal people shows met Astrid with standing")
	check(not scene.journal.text.contains(fr["crew.claire"]), "Unmet Claire not spoiled in journal people")
	scene.journal.open("papers", "station_log")
	await process_frame
	check(scene.journal.text.contains(fr["doc.log.title"]), "Journal papers lists found station_log")
	scene.journal.open("lessons")
	await process_frame
	check(scene.journal.text.contains(fr["tip.drive"].split("{")[0]), "Journal lessons lists learnt lesson")
	scene.journal.open("map")
	await process_frame
	check(scene.journal.text.contains(fr["map.glacier_credit"]), "Journal map shows place map")
	# Dynamic card replay from Journal works!
	scene.journal.open("missions", "signal_check")
	await process_frame
	check(scene.journal.card_prepare.is_valid(), "Journal card_prepare wired")
	var prepared: Dictionary = scene.journal.card_prepare.call(scene.missions.stops[0].beats[3].data) if scene.journal.card_prepare.is_valid() else {}
	check(not prepared.is_empty() and prepared.rows[0][1].call() == fr["val.low"] and prepared.rows[1][1].call() == fr["standing.ally"],
		"Journal card_prepare resolves dynamic standing & first rows")
	# Press J again closes journal
	scene.journal._take(_key(KEY_J, true))
	await process_frame
	check(not scene.journal.is_open(), "J key closes journal")

	# Synthetic phone touch activates touch overlay and opens journal via touch button
	root.push_input(_touch_ev(0, Vector2(100, 100), true))
	root.push_input(_touch_ev(0, Vector2(100, 100), false))
	await process_frame
	scene.step_world(0.05)
	await process_frame
	check(scene.keys.device == "touch", "Synthetic touch switches keys to touch device")
	var jbtn := scene.touch.buttons.filter(func(b): return b.id == "journal")
	check(not jbtn.is_empty(), "Touch journal button present")
	if not jbtn.is_empty():
		var c: Vector2 = jbtn[0].rect.get_center()
		root.push_input(_touch_ev(1, c, true))
		root.push_input(_touch_ev(1, c, false))
		await process_frame
		check(scene.journal.is_open(), "Tapping touch journal button opens journal")
		scene.journal.shut()
		await process_frame

	await _close_scene(scene)


# A question that somebody may leave, and one whose time runs out without an answer: the mission goes on waiting where it was asked, and nobody is trapped in it.
func _test_question_left_and_late(data_dir: String, saves_path: String) -> void:
	var scene := _open_station(data_dir, saves_path, true)
	await process_frame
	scene.card.dismiss()
	await process_frame
	# A tip speaks of the stick only to somebody who has one under the thumb.
	scene.missions.lessons[0].fingers = "tip.ping"
	for one in scene.line.lessons: if one.id == "drive_rover": one.fingers = "tip.ping"
	scene.step_world(0.05)
	var keyed: String = scene.lesson_card.text
	root.push_input(_touch_ev(0, Vector2(100, 100), true))
	root.push_input(_touch_ev(0, Vector2(100, 100), false))
	await process_frame
	scene.step_world(0.05)
	check(keyed.begins_with("Conduis") and scene.lesson_card.text.begins_with("Appuie"), "A tip for fingers: “%s” and “%s”" % [keyed, scene.lesson_card.text])
	scene._unhandled_input(_key(KEY_E, true))
	scene.choices["freq_pick"].merge({"way_out": {"text": "pick.freq.low", "then": ["drain 1"]}, "seconds": 30.0, "otherwise": "", "late": ["drain 7"]})
	scene.line.set_fact("astrid.briefed")
	scene.line.tick(0.0)
	await process_frame
	scene.cinema.skip()
	await process_frame
	scene.step_world(0.05)
	await process_frame
	var full: float = scene.battery
	check(scene.choice.is_open(), "The question is asked")
	scene.choice.guard = 0.0
	check(scene.choice.go_away(), "It can be left")
	await process_frame
	check(not scene.choice.is_open() and is_equal_approx(scene.battery, full - 1.0), "Left, with what that does (%.1f of %.1f)" % [scene.battery, full])
	check(not scene.line.has_fact("freq.low") and not scene.line.has_fact("freq.high") and not paused, "No answer was given by leaving")
	for i in 4:
		scene.step_world(0.05)
		await process_frame
	check(not scene.choice.is_open(), "It does not open again by itself")
	var again := func() -> void:
		scene._unhandled_input(_key(KEY_E, true))
		scene.step_world(0.05)
		await process_frame
		scene._unhandled_input(_key(KEY_E, false))
		scene.step_world(0.05)
		await process_frame
	await again.call()
	check(scene.choice.is_open(), "It is found again where it was asked")
	scene.choice._tick(31.0)
	await process_frame
	check(not scene.choice.is_open() and is_equal_approx(scene.battery, full - 8.0), "Too late is told from leaving (%.1f of %.1f)" % [scene.battery, full])
	scene.step_world(0.05)
	await process_frame
	await again.call()
	check(scene.choice.is_open() and scene.choice.answer("low"), "And it can still be answered")
	await process_frame
	check(scene.line.has_fact("freq.low"), "The answer counts")
	# The cards behind a card have their rows filled like the first.
	var rows := [["tag.band", {"first": [[["fact freq.low"], "val.low"]], "else": "val.none"}]]
	var made: Dictionary = scene._prepare_card_data({"title": "op1.name", "rows": rows, "then": [{"title": "op2.name", "rows": rows, "then": {"title": "op3.name", "rows": rows}}]})
	check(made.then[0].rows[0][1] is Callable and made.then[0].then.rows[0][1] is Callable, "Rows of the cards that follow are filled")
	await _close_scene(scene)


func _test_saves_versioning_junk_and_safe_transitions(data_dir: String, saves_path: String) -> void:
	var scene := _open_station(data_dir, saves_path, true)
	await process_frame
	scene.card.dismiss()
	await process_frame
	# Advance to choice + battery drain + journal seen state
	scene.line.set_fact("astrid.briefed")
	scene.line.tick(0.0)
	await process_frame
	# 1. Mid-conversation save MUST be refused!
	check(scene.cinema.playing() and not scene.can_save(), "can_save is false during cinema")
	check(not scene.save_slot("1"), "save_slot refused mid-conversation")
	check(not scene.keep.has("1"), "Refused mid-conversation save wrote no file")

	# 2. Safe load / new while cinema is playing!
	scene.cinema.skip()
	await process_frame
	scene.step_world(0.05)
	scene.choice.answer("low")
	await process_frame
	scene.journal.open("missions")
	scene.journal.shut()
	await process_frame
	check(scene.can_save() and scene.save_slot("1"), "Save succeeds outside conversation")
	check(scene.save_slot("auto"), "Autosave succeeds outside conversation")
	var snap := scene.snapshot()
	check(int(snap.get("version", 0)) == 2 and is_equal_approx(float(snap.extra.battery), 85.0), "Save carries version 2 and extra battery")

	# Re-enter a cinema AND open pause menu on top, then load_slot("1") -> safe!
	scene.cast_host.play_dialogue(scene.dialogues["briefing_talk"], "radio_hut", scene.place_frame,
		func(tok): return scene.ui.say(tok), scene.sight, {"astrid": scene.cast_nodes["astrid"]}, Callable())
	scene.menu.open("pause")
	await process_frame
	check(scene.cinema.playing() and scene.menu.is_open(), "Both cinema and pause menu open")
	check(scene.load_slot("1"), "load_slot succeeds safely while cinema & menu open")
	await process_frame
	check(not scene.cinema.playing() and not Screen.any_open() and scene.cast_nodes["astrid"].visible,
		"After load during cinema+menu: cinema stopped, screens shut, cast visible")
	check(scene.line.has_fact("freq.low") and is_equal_approx(scene.battery, 85.0), "Reloaded choice and rover extra state")

	# Open paper & start_new() -> safe (must NOT double-finish old paper token or leave screen open!)
	scene.paper.hold({"id": "tmp_doc", "title": "doc.log.title", "pages": [{"text": "doc.log.body"}]})
	await process_frame
	check(scene.paper.is_open(), "Paper open before start_new")
	scene.start_new()
	await process_frame
	check(not scene.paper.is_open() and not scene.line.has_fact("freq.low") and is_equal_approx(scene.battery, 100.0),
		"start_new while paper open resets cleanly")

	# Continue from title menu while journal is open -> safe!
	scene.card.dismiss()
	scene.journal.open("missions")
	await process_frame
	scene._on_menu_picked("title", "continue")
	await process_frame
	check(not scene.journal.is_open() and scene.line.has_fact("freq.low"), "continue while journal open restores cleanly")

	# 3. Older v1 save (written with Keep version 1, missing journal/met/notices/extra) migrates cleanly!
	var legacy_keep := Keep.new(saves_path, 1)
	var v1_data := {
		"line": snap.line.duplicate(true),
		"regard": snap.regard.duplicate(true),
		"schedule": snap.schedule.duplicate(true),
		"clock": {"day": 1, "hour": 14.25},
		"clock_text": "14:15",
		"stop_name": "op1.name",
		"player": {"at": [2.0, 0.0, -1.0], "yaw": 0.5},
		"moved": true,
		"finished": false,
	}
	check(legacy_keep.write("legacy", v1_data), "Wrote v1 legacy save")
	check(scene.load_slot("legacy"), "Loaded v1 legacy save into v2 host")
	check(scene.line.has_fact("freq.low") and scene.clock.day == 1 and scene.player_position().is_equal_approx(Vector3(2.0, 0.0, -1.0)),
		"v1 migration preserved line, clock and player position")
	check(scene.journal.news() == 0, "v1 migration called journal.see_all() so old progress is not flooded as new")

	# 4. Partial / junk save keeps valid line & regard while discarding corrupted fields,
	#    while empty-line or non-finite/truncated player.at slots are refused untouched!
	var junk_keep := Keep.new(saves_path, 2)
	var bad_at := snap.duplicate(true)
	bad_at.player.at = [NAN, 0.0, 0.0]
	check(junk_keep.write("bad_at", bad_at) and not scene.load_slot("bad_at"), "Non-finite player position refused before touching live state")
	var short_at := snap.duplicate(true)
	short_at.player.at = [1.0]
	check(junk_keep.write("short_at", short_at) and not scene.load_slot("short_at"), "Truncated player position refused before touching live state")
	for broken in ["missing", "wrong_type"]:
		var invalid := snap.duplicate(true)
		if broken == "missing": invalid.player.erase("at")
		else: invalid.player.at = "lost"
		check(junk_keep.write(broken, invalid) and not scene.load_slot(broken) and scene.clock.day == 1 and not scene.save_slot(broken),
			"Refuse and protect a slot with %s position before filling in defaults" % broken)
	check(junk_keep.write("no_line", {"clock": {"day": 99, "hour": 8.0}}) and not scene.load_slot("no_line") and scene.clock.day == 1,
		"Slot without campaign refused without overwriting live clock")
	var partial_junk := {
		"version": 2,
		"line": snap.line.duplicate(true),
		"regard": snap.regard.duplicate(true),
		"schedule": "not_a_dict",
		"clock": {"day": -5, "hour": NAN},
		"player": {"at": [1.0, 0.0, 2.0], "yaw": INF},
		"moved": "yes",
		"extra": {"battery": "broken"},
	}
	check(junk_keep.write("junk", partial_junk), "Wrote partial-junk save")
	check(scene.load_slot("junk"), "Loaded partial-junk save without crashing")
	check(scene.line.has_fact("freq.low") and scene.regard.person("astrid").bond() == 2,
		"Partial-junk save kept valid line and regard progress")
	check(scene.clock.day >= 0 and is_finite(scene.clock.hour) and scene.player_position().is_equal_approx(Vector3(1.0, 0.0, 2.0)) and is_equal_approx(scene.battery, 100.0),
		"Partial-junk save replaced corrupt clock/yaw/battery with safe defaults")

	# 5. Completely unreadable garbage file returns false and leaves current state intact!
	var bad_file := FileAccess.open(scene.keep.file("garb"), FileAccess.WRITE)
	bad_file.store_string("NOT A SAVE AT ALL $$$$")
	bad_file.close()
	check(not scene.load_slot("garb"), "Garbage save file refused cleanly")
	check(scene.line.has_fact("freq.low"), "Current state untouched after garbage save refusal")

	# 6. Newer-version save (v99) is refused and never overwritten!
	var future_keep := Keep.new(saves_path, 99)
	check(future_keep.write("future", {"version": 99, "line": {}}), "Wrote future v99 save")
	check(not scene.load_slot("future"), "Future v99 save refused")
	check(not scene.save_slot("future"), "Future v99 save protected from overwrite")

	await _close_scene(scene)


func _capture_pictures(data_dir: String, saves_path: String, folder: String, phone: bool) -> void:
	if DisplayServer.get_name() == "headless" or not DirAccess.dir_exists_absolute(folder):
		push_error("Capture needs a display and an existing folder")
		return
	var scene := _open_station(data_dir, saves_path)
	await process_frame
	Look.calm = true
	var shot := func(id: String) -> void:
		for i in 4:
			RenderingServer.force_draw(false)
			await process_frame
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.save_png(folder.path_join(id + ".png"))
	scene.menu.open("title")
	scene.step_world(0.016)
	await shot.call("s2_01_title")
	scene.start_new()
	scene.card.dismiss()
	if phone:
		scene.touch._input(_touch_ev(0, Vector2(20, 20), true))
		scene.touch._input(_touch_ev(0, Vector2(20, 20), false))
	scene.step_world(0.05)
	await shot.call("s2_02_rover_fr")
	scene.loc.set_language("de")
	scene.step_world(0.05)
	await shot.call("s2_03_rover_de")
	scene.line.set_fact("astrid.briefed")
	scene.line.tick(0.0)
	await process_frame
	for i in 14: scene.step_world(0.05)
	await shot.call("s2_04_talk_mood_act")
	scene.cinema.skip()
	await process_frame
	scene.step_world(0.05)
	scene.choice.answer("low")
	await process_frame
	scene.journal.open("missions")
	await shot.call("s2_05_journal_missions")
	scene.journal.open("people", "astrid")
	await shot.call("s2_06_journal_people")
	scene.journal.open("map")
	await shot.call("s2_07_journal_map")
	scene.journal.shut()
	await _close_scene(scene)
	print("7 second-story views in %s" % folder)


# --- every shape of window, at every density ---------------------------------------------------------------------------------------------------------------------------------------

# Points across and down, and what a notch and the bar of the system take from the left, top, right and bottom, in points.
const SHAPES := {
	"laptop": [Vector2(1280, 720), Vector4.ZERO],
	"television": [Vector2(1920, 1080), Vector4.ZERO],
	"phone lying": [Vector2(844, 390), Vector4(47, 0, 47, 21)],
	"phone upright": [Vector2(390, 844), Vector4(0, 47, 0, 34)],
	"tablet upright": [Vector2(768, 1024), Vector4(0, 24, 0, 20)],
	"small window": [Vector2(195, 422), Vector4.ZERO],
}
var shape_faults := {}
var skipped_handovers := 0
var bars_seen := 0
var marks_seen := 0


# At six shapes of window, each with one, two and three pixels a point, in French and in long German, with fingers and with keys: what the story shows over the game stays inside what the notch
# leaves, nothing lies over anything that can be pressed, no letters are smaller than 11 points or cut off, every button is 44 points or more, subtitles stay in their box and clear of the buttons,
# and the one who speaks is in the picture of a talk.
func _test_every_shape(data_dir: String, saves_path: String) -> void:
	var scene := _open_station(data_dir, saves_path, true)
	await process_frame
	var tried := 0
	var args := OS.get_cmdline_user_args()
	# One shape can be named: -- --shapes upright
	var named := SHAPES.keys().filter(func(one): return Array(args).any(func(arg): return not arg.begins_with("--") and arg in one))
	for name: String in named if named else SHAPES.keys():
		for density in [1.0, 2.0, 3.0]:
			var points: Vector2 = SHAPES[name][0]
			Screen.density = density
			Screen.insets = SHAPES[name][1] * density
			root.size = Vector2i((points * density).round())
			Screen.refresh_all()
			for lang in ["fr", "de"]:
				# The largest letters that the settings offer, once for each shape, in the longer language.
				for letters in ([1.0, 1.5] if density == 1.0 and lang == "de" else [1.0]):
					tried += 1
					Look.text_scale = letters
					scene.loc.set_language(lang)
					Screen.refresh_all()
					await _shape_once(scene, "%s ×%d %s, letters %.1f" % [name, int(density), lang, letters])
			Look.text_scale = 1.0
	check(not named.is_empty() or bars_seen > 0 and marks_seen > 0, "bars of a film and marks were seen: %d, %d" % [bars_seen, marks_seen])
	for what in shape_faults: push_error("STORY HOST TEST FAIL: %s (%d times)" % [what, shape_faults[what]])
	check(shape_faults.is_empty(), "every shape: %d kinds of fault" % shape_faults.size())
	print("  every shape: %d windows, %d kinds of fault, %d pictures of a talk not judged while the camera was handed over" % [tried, shape_faults.size(), skipped_handovers])
	Screen.density = 0.0
	Screen.insets = null
	root.size = Vector2i(1280, 720)
	await _close_scene(scene)


func _fault(good: bool, kind: String, detail: String) -> void:
	checks += 1
	if good: return
	if not shape_faults.has(kind): print("    FAULT %s: %s" % [kind, detail])
	shape_faults[kind] = shape_faults.get(kind, 0) + 1


func _shape_once(scene: RoverStory, what: String) -> void:
	# Reckoned here, and not asked of what is being tested.
	var unit := maxf(Screen.density, minf(root.size.x / 1280.0, root.size.y / 720.0))
	var cut: Vector4 = Screen.insets
	var safe := Rect2(Vector2(cut.x, cut.y), Vector2(root.size) - Vector2(cut.x + cut.z, cut.y + cut.w)).grow(1.0)
	# A new mission, with its strip at the top, a tip and a notice, under fingers and then under keys.
	scene.start_new()
	scene.touch._input(_touch_ev(0, Vector2(2, 2), true))
	scene.touch._input(_touch_ev(0, Vector2(2, 2), false))
	scene.notice(scene.ui.say("alert.storm") + " " + scene.ui.say("op1.note"))
	for i in 3:
		scene.step_world(0.016)
		await process_frame
	_fault(scene.card.strip().has_area(), "the strip of a new mission is there", what)
	_hud_fine(scene, what + ", fingers, strip", unit, safe)
	scene.card.dismiss()
	scene.notice(scene.ui.say("alert.storm"))
	for i in 2:
		scene.step_world(0.016)
		await process_frame
	# The smallest window has room for one of the two.
	_fault(scene.lesson_card.visible or scene.notice_label.visible and what.begins_with("small"), "a tip is shown", what)
	_hud_fine(scene, what + ", fingers, tip", unit, safe)
	scene.keys.notice(_key(KEY_W))
	scene.keys.notice(_key(KEY_W, false))
	for i in 2:
		scene.step_world(0.016)
		await process_frame
	_hud_fine(scene, what + ", keys", unit, safe)
	# A talk, with fingers.
	scene.touch._input(_touch_ev(0, Vector2(2, 2), true))
	scene.touch._input(_touch_ev(0, Vector2(2, 2), false))
	scene.cast_host.play_dialogue(scene.dialogues["briefing_talk"], "radio_hut", scene.place_frame, func(tok): return scene.ui.say(tok), scene.sight, {"astrid": scene.cast_nodes["astrid"]}, Callable())
	var lines := 0
	var handed := 0
	for i in 60:
		scene.step_world(0.05)
		await process_frame
		if not scene.cinema.playing(): break
		if scene.cinema.speaker_tag == "": continue
		# While camera/view.gd hands the picture over from the game's camera it shows a move between the two, which nobody frames.
		if scene.view.in_cinema() and scene.view._handoff_progress < 1.0:
			handed += 1
			continue
		lines += 1
		_talk_fine(scene, what + ", talk", unit, safe)
		scene.cinema._hurry_wait = 0.0
		scene.cinema.hurry()
	_fault(lines >= 3, "every line of the talk was seen", "%s: %d" % [what, lines])
	skipped_handovers += handed
	if scene.cinema.playing(): scene.cinema.skip()
	await process_frame
	# The same talk with keys, whose legend stands below the subtitles.
	scene.keys.notice(_key(KEY_W))
	scene.keys.notice(_key(KEY_W, false))
	scene.cast_host.play_dialogue(scene.dialogues["briefing_talk"], "radio_hut", scene.place_frame, func(tok): return scene.ui.say(tok), scene.sight, {"astrid": scene.cast_nodes["astrid"]}, Callable())
	var read := 0
	for i in 60:
		scene.step_world(0.05)
		await process_frame
		if not scene.cinema.playing(): break
		if scene.cinema.speaker_tag == "" or scene.subtitle_box.get_child_count() == 0: continue
		read += 1
		_hud_fine(scene, what + ", talk with keys", unit, safe)
		for box in scene.ui.laid_out().filter(func(one): return one[0] == "subtitle"):
			_fault(not scene.hint.visible or not box[1].intersects(Rect2(scene.hint.position, scene.hint.size)), "a subtitle lies over the keys", "%s: %s %s" % [what, box[1], scene.hint.position])
			var bar: Rect2 = scene.cinema.lower_bar()
			bars_seen += 1 if bar.has_area() else 0
			_fault(not box[1].intersects(bar), "a subtitle lies on the bar below the picture", "%s: %s %s" % [what, box[1], bar])
		if read >= 3: break
		scene.cinema._hurry_wait = 0.0
		scene.cinema.hurry()
	_fault(read >= 2, "the talk was seen with keys", "%s: %d" % [what, read])
	if scene.cinema.playing(): scene.cinema.skip()
	await process_frame
	# Screens of the story, as they stand over it here.
	var opens := [
		["choice", func() -> void: scene.choice.ask(scene.choices["freq_pick"])],
		["paper", func() -> void: scene.paper.present({"id": "station_log", "data": scene.missions.stops[0].beats[2].data}, Callable())],
		["card", func() -> void: scene.card.show_card(scene._prepare_card_data(scene.missions.stops[0].beats[3].data))],
		["journal", func() -> void: scene.journal.open("missions")],
		["settings", func() -> void:
			scene.menu.open("pause")
			scene.menu.go("settings")
			scene.settings_page.show_page("controls")],
		["arranging", func() -> void: scene.touch.arrange()],
		["pause", func() -> void: scene.menu.open("pause")],
	]
	for pair in opens:
		pair[1].call()
		for i in 3: await process_frame
		var top := Screen.top()
		_fault(top != null, "%s opens" % pair[0], what)
		if top: _screen_fine(top, "%s, %s" % [what, pair[0]], unit, safe)
		scene.ui.clear_screens()
		if Screen.top(): Screen.top().shut()
		await process_frame


func _hud_fine(scene: RoverStory, what: String, unit: float, safe: Rect2) -> void:
	if scene.marks.is_visible_in_tree():
		for mark in scene.marks.marks:
			marks_seen += 1
			_fault(safe.grow(1.0).encloses(scene.marks.plate_of(mark)), "a mark lies outside what the notch leaves", "%s: %s %s" % [what, mark.label, scene.marks.plate_of(mark)])
	var all: Array = scene.ui.laid_out()
	for i in all.size():
		var a: Array = all[i]
		_fault(safe.encloses(a[1]), "%s lies outside what the notch leaves" % a[0].get_slice(" ", 0), "%s: %s %s" % [what, a[0], a[1]])
		for k in i:
			var b: Array = all[k]
			if not (a[2] or b[2]): continue
			_fault(not a[1].grow(-0.5).intersects(b[1].grow(-0.5)), "%s lies over %s" % [a[0].get_slice(" ", 0), b[0].get_slice(" ", 0)], "%s: %s %s, %s %s" % [what, a[0], a[1], b[0], b[1]])
		if a[2]: _fault(minf(a[1].size.x, a[1].size.y) >= 44.0 * unit - 0.5, "%s is smaller than 44 points" % a[0].get_slice(" ", 0), "%s: %s" % [what, a[1].size / unit])
	for lbl in [scene.clock_label, scene.notice_label]:
		if lbl.is_visible_in_tree(): _fault(lbl.get_theme_font_size("font_size") >= roundi(11.0 * unit), "the clock or a notice has letters under 11 points", what)
	if scene.hint.visible: _fault(scene.hint.letters() >= floori(11.0 * unit), "the keys have letters under 11 points", "%s: %d" % [what, scene.hint.letters()])
	if scene.lesson_card.visible: _fault(scene.lesson_card.fits() and scene.lesson_card.unit * 12.0 >= 11.0 * unit - 0.01, "a tip does not fit or is too small", what)
	for b in scene.touch.buttons:
		if not scene.touch.places().has(b.rect): continue
		_fault(b.fits and b.points >= roundi(11.0 * unit), "a word does not fit on its touch button", "%s: %s" % [what, b.word])


func _talk_fine(scene: RoverStory, what: String, unit: float, safe: Rect2) -> void:
	var tag: String = scene.cinema.speaker_tag
	var cam: Camera3D = scene.cinema.camera
	var face: Vector3 = scene.cinema._face(tag)
	var p := cam.unproject_position(face)
	_fault(not cam.is_position_behind(face) and Rect2(Vector2.ZERO, Vector2(root.size)).grow(-4.0).has_point(p), "the one who speaks is not in the picture", "%s: %s at %s, shot %d framed %s, camera %s, face %s, fitted %s, from %s to %s, t %.2f of %.2f" % [what, tag, p, scene.cinema._index, scene.cinema._fitted.get("how", "as made"), cam.global_position, face, scene.cinema._fitted, scene.cinema._point(scene.cinema._shot.cam.from), scene.cinema._point(scene.cinema._shot.cam.get("to", scene.cinema._shot.cam.from)), scene.cinema._time, scene.cinema._length])
	for node in scene.subtitle_box.get_children():
		if not node is PanelContainer: continue
		var box: Rect2 = node.get_global_rect()
		_fault(safe.encloses(box), "a subtitle lies outside what the notch leaves", "%s: %s" % [what, box])
		for r in scene.touch.places(): _fault(not box.intersects(r), "a subtitle lies over a touch button", "%s: %s %s" % [what, box, r])
		var words: Label = node.get_child(0)
		_fault(box.grow(0.5).encloses(words.get_global_rect()) and words.get_visible_line_count() == words.get_line_count(), "a subtitle leaves its box", "%s: %s in %s" % [what, words.get_global_rect(), box])
		_fault(words.get_theme_font_size("font_size") >= roundi(11.0 * unit), "a subtitle has letters under 11 points", what)


# What a screen of the story shows: inside, large enough, readable, nothing over another.
func _screen_fine(top: Control, what: String, unit: float, safe: Rect2) -> void:
	var pressed: Array = []
	for node in top.find_children("*", "Control", true, false):
		if not node.is_visible_in_tree(): continue
		var roll := _scrolled(node, top)
		var seen: Rect2 = node.get_global_rect()
		if roll: seen = seen.intersection(roll.get_global_rect())
		if node is BaseButton and node.focus_mode != Control.FOCUS_NONE:
			_fault(node.size.x >= 44.0 * unit - 0.5 and node.size.y >= 44.0 * unit - 0.5, "a button is smaller than 44 points", "%s: %s %s" % [what, node.get_meta("id", "?"), node.size / unit])
			_fault(not seen.has_area() or safe.encloses(seen), "a button lies outside what the notch leaves", "%s: %s %s" % [what, node.get_meta("id", "?"), seen])
			if seen.has_area(): pressed.append([str(node.get_meta("id", "?")), seen])
		if node is Label and node.text.strip_edges() != "":
			_fault(node.get_theme_font_size("font_size") >= roundi(11.0 * unit), "letters under 11 points", "%s: “%s” %d" % [what, node.text.left(24), node.get_theme_font_size("font_size")])
			if not roll: _fault(safe.encloses(seen), "words are cut off at an edge", "%s: “%s” %s" % [what, node.text.left(24), seen])
			_fault(node.get_visible_line_count() == node.get_line_count() or node.clip_text, "words have lines that are not drawn", "%s: “%s”" % [what, node.text.left(24)])
			var many: int = node.text.replace("\n", " ").split(" ", false).size() + node.text.count("\n")
			_fault(node.get_line_count() <= many, "words are broken inside a word", "%s: “%s” in %d lines" % [what, node.text.left(24), node.get_line_count()])
	for i in pressed.size():
		for k in i: _fault(not pressed[i][1].grow(-1.0).intersects(pressed[k][1].grow(-1.0)), "a button lies over another", "%s: %s %s" % [what, pressed[i][0], pressed[k][0]])


func _test_stacked_storey_blocks(base: String) -> void:
	var data_dir := base.path_join("data")
	_build_fixture_data(data_dir)
	var place_path := data_dir.path_join("place.json")
	var place_doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(place_path))
	place_doc["floors"] = [
		{"min_x": -10.0, "max_x": 10.0, "min_z": -10.0, "max_z": 10.0, "y": 0.0, "low": -1.0, "high": 1.8, "ceiling": 100.0},
		{"min_x": -3.0, "max_x": 3.0, "min_z": -3.0, "max_z": 3.0, "y": 3.2, "low": 2.0, "high": 6.0, "ceiling": 100.0},
	]
	place_doc["blocks"] = {
		"lower_base": {"at": [0.0, 1.55, 0.0], "size": [6.0, 3.1, 6.0], "low": -1.0, "high": 2.6, "rotation": 0.25, "kind": "wall"},
	}
	_write_json(place_path, place_doc)
	var scene := StoryGame.new()
	scene.data_dir = data_dir
	scene.saves = base.path_join("saves")
	scene.auto_start = true
	root.add_child(scene)
	await process_frame
	var blk: Dictionary = scene.ground.blocks.get("lower_base", {})
	check(blk.has("low") and blk.has("high") and is_equal_approx(float(blk.get("low", 0.0)), -1.0) and is_equal_approx(float(blk.get("high", 0.0)), 2.6),
		"StoryGame preserves low/high on place.json blocks: %s" % [blk])
	check(is_equal_approx(float(blk.get("rotation", 0.0)), 0.25) and str(blk.get("kind", "")) == "wall",
		"StoryGame preserves rotation and kind on place.json blocks: %s" % [blk])
	check(scene.ground.opens(Vector3(-1.5, 3.2, 0.0), Vector3(1.5, 3.2, 0.0), 0.28, 0.2),
		"Walker can cross upper deck above a lower-storey block")
	check(not scene.ground.opens(Vector3(-4.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), 0.28, 0.2),
		"Lower-storey block still blocks walking at ground level")
	await _close_scene(scene)


class _GapStory extends StoryGame:
	var can_signal := false
	func extra_keys() -> Array:
		return [{
			"id": "signal", "keys": [KEY_G], "pad": [JOY_BUTTON_RIGHT_SHOULDER],
			"says": "key.ping", "short": "key.ping.short", "group": "key.group.story",
			"in": ["play"], "touch": {"play": "near"},
			"when": func() -> bool: return can_signal,
		}]


func _test_story_gaps(base: String) -> void:
	var data_dir := base.path_join("data")
	_build_fixture_data(data_dir)
	var scene := _GapStory.new()
	scene.data_dir = data_dir
	scene.saves = base.path_join("saves")
	scene.auto_start = true
	root.add_child(scene)
	await process_frame
	scene.step_world(0.05)

	# Gap 2: arbitrary action touch button hidden when its `when` predicate is false, shown when true.
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = true
	ev.position = Vector2(20, 20)
	scene.touch._input(ev)
	ev.pressed = false
	scene.touch._input(ev)
	scene.can_signal = false
	scene.step_world(0.05)
	check(scene.touch.buttons.filter(func(b): return b.id == "signal").is_empty(),
		"Touch button for arbitrary action hidden when unavailable")
	scene.can_signal = true
	scene.step_world(0.05)
	check(scene.touch.buttons.filter(func(b): return b.id == "signal").size() == 1,
		"Touch button for arbitrary action shown when available")

	# Gap 3: view.close() turns player body shadow-only when camera pulls behind head, restores when far.
	scene.view.boom.length = 0.25
	scene.step_camera(0.016)
	var meshes := scene.player.find_children("*", "GeometryInstance3D", true, false)
	check(not meshes.is_empty() and scene.player.visible_only_as_shadow, "view.close() enables visible_only_as_shadow")
	check(meshes.all(func(m): return m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
		"view.close() sets player meshes to SHADOWS_ONLY")
	scene.view.boom.length = 3.0
	scene.step_camera(0.016)
	check(not scene.player.visible_only_as_shadow and meshes.any(func(m): return m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON),
		"Moving camera away restores player cast_shadow")

	# Gap 5: goal mark uses step custom action and waypoint on the way.
	var step: Dictionary = scene.line.current_step()
	step["action"] = "signal"
	step["way"] = {"place": "ice_ridge", "action": "journal", "label": "pin.ridge", "until": ["moved"]}
	scene.moved = false
	var gm_way := scene._step_goal_mark(step)
	check(gm_way.get("key") == scene.keys.cap("journal") and gm_way.get("at", Vector3.ZERO).distance_to(scene.place_point("ice_ridge") + Vector3.UP * 1.5) < 0.05,
		"Goal mark points at active waypoint with waypoint's own action: %s" % [gm_way])
	scene.moved = true
	var gm_final := scene._step_goal_mark(step)
	check(gm_final.get("key") == scene.keys.cap("signal") and gm_final.get("at", Vector3.ZERO).distance_to(scene.cast_nodes["astrid"].global_position + Vector3.UP * 1.85) < 0.1,
		"After waypoint finishes, goal mark uses step's own action at final mark: %s" % [gm_final])
	await _close_scene(scene)


func _scrolled(node: Node, top: Node) -> ScrollContainer:
	while node != top and node:
		node = node.get_parent()
		if node is ScrollContainer: return node
	return null
