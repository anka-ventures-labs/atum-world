extends SceneTree
## Tests room-aware inside/outside acoustics (`audio/acoustics.gd`) and multi-bank venue soundscapes (`audio/place_sound.gd`)
## across two unlike invented settings:
##   1. Mountain Inn (two storeys, linked to `interior/rooms.gd`, doors opening/shutting, line + point beds, origin carry_over)
##   2. Ferry Quay Terminal (rotated quay, deferred extra sound bank arriving later, outside->inside muffling)
## Run: ~/tools/wait-memory.sh godot --headless --path . --script tests/anka_room_sound.gd

const Acoustics := preload("res://addons/anka_world/audio/acoustics.gd")
const Bank := preload("res://addons/anka_world/audio/bank.gd")
const Outdoors := preload("res://addons/anka_world/audio/outdoors.gd")
const PlaceSound := preload("res://addons/anka_world/audio/place_sound.gd")
const Voices := preload("res://addons/anka_world/audio/voices.gd")
const Rooms := preload("res://addons/anka_world/interior/rooms.gd")
const Ground := preload("res://addons/anka_world/walking/ground.gd")

var _failed := 0
var _checks := 0


func check(ok: bool, msg: String) -> void:
	_checks += 1
	if ok:
		return
	_failed += 1
	printerr("FAIL: " + msg)


func _initialize() -> void:
	_run.call_deferred()


func _make_bank(folder: String, stem: String, clips: Array) -> Bank:
	DirAccess.make_dir_recursive_absolute(folder)
	var index := {"name": stem, "clips": {}, "credits": {}}
	var bin_path := folder.path_join(stem + ".bin")
	var json_path := folder.path_join(stem + ".json")
	var data := FileAccess.open(bin_path, FileAccess.WRITE)
	var at := 0
	var rate := 22050
	for spec: Array in clips:
		var cname: String = spec[0]
		var dur: float = spec[1]
		var is_loop: bool = spec[2]
		var freq: float = spec[3]
		var body := int(rate * dur)
		var lead := 1024 if is_loop else 0
		var size := body + lead
		var pcm := PackedByteArray()
		pcm.resize((size + 64) * 2)
		for i in size + 64:
			var t := float(i - lead) / float(rate)
			var s := 0.3 * sin(TAU * freq * t)
			pcm.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = rate
		wav.data = pcm
		var tmp_wav := folder.path_join(cname + ".wav")
		wav.save_to_wav(tmp_wav)
		var clip := AudioStreamWAV.load_from_file(tmp_wav, {"compress/mode": 2})
		index.clips[cname] = [{
			"at": at, "bytes": clip.data.size(), "frames": size, "rate": rate,
			"stereo": false, "loop": is_loop, "lead": lead, "peak": 0.05, "from": "synthetic",
		}]
		data.store_buffer(clip.data)
		at += clip.data.size()
	data.close()
	FileAccess.open(json_path, FileAccess.WRITE).store_string(JSON.stringify(index))
	return Bank.open(json_path, bin_path)


func _test_mountain_inn_acoustics(work: String) -> void:
	var everyday := _make_bank(work.path_join("everyday"), "everyday", [
		["wind", 0.5, true, 180.0],
		["fridge", 0.5, true, 120.0],
		["pass", 0.25, false, 320.0],
		["cup", 0.20, false, 880.0],
	])
	var inn := Rooms.new()
	root.add_child(inn)
	var spec := {
		"id": "mountain_inn",
		"at": [10.0, 0.0, -4.0],
		"yaw": 0.4,
		"anchors": {
			"porch": [0.0, 0.0, -2.5],
			"lobby": [0.0, 0.0, 2.5],
			"counter": [-1.5, 1.0, 4.0],
			"upper": [0.0, 3.4, 2.0],
		},
		"doors": [
			{"id": "front", "at": [0.0, 1.0, 0.0], "size": [1.4, 2.0, 0.14], "open": false, "outside": true, "storey": [-0.2, 2.6]},
		],
		"rooms": [
			{"id": "lobby", "ring": [[-4.0, 0.0], [4.0, 0.0], [4.0, 8.0], [-4.0, 8.0]], "storey": [-0.5, 2.6], "step": "step_wood", "shut": 26.0, "open": 12.0, "doors": ["front"]},
			{"id": "upper_suite", "ring": [[-4.0, 0.0], [4.0, 0.0], [4.0, 4.0], [-4.0, 4.0]], "storey": [2.6, 6.2], "step": "step_carpet", "shut": 28.0, "open": 22.0, "doors": []},
		],
		"heard": [
			{"clip": "wind", "at": [[-12.0, 1.5, -5.0], [12.0, 1.5, -5.0]], "level": 64.0, "reach": 40.0},
			{"clip": "fridge", "at": [-2.5, 1.0, 5.5], "level": 46.0, "reach": 12.0, "inside": true},
			{"clip": "cup", "at": ["counter", [1.0, 1.0, 3.0]], "level": 56.0, "reach": 14.0, "every": [0.08, 0.12], "inside": true},
			{"clip": "pass", "at": [[-18.0, 1.0, -8.0], [18.0, 1.0, -8.0]], "level": 76.0, "reach": 55.0, "every": [0.10, 0.14]},
		],
	}
	check(inn.open(spec), "inn opens for acoustics test")
	var ground := Ground.new()
	inn.attach_to(ground)

	var acoustics := Acoustics.new()
	acoustics.probe_reverb = false
	acoustics.setup()
	acoustics.add_building(inn)

	var voices := Voices.new()
	root.add_child(voices)
	voices.setup(everyday)
	voices.acoustics = acoustics

	var ps := PlaceSound.new()
	root.add_child(ps)
	ps.setup_venue(inn.data, inn.frame, inn.anchors, everyday, voices)
	check(ps.bed_count() == 2, "two continuous beds created (wind line + fridge point)")
	check(ps.single_count() == 2, "two intermittent emitters created (cup + pass line)")

	var porch := inn.anchor("porch") + Vector3.UP * 1.5
	var lobby := inn.anchor("lobby") + Vector3.UP * 1.5
	var upper := inn.anchor("upper") + Vector3.UP * 1.5
	var road_pt := inn.to_world_point(Vector3(0.0, 1.5, -5.0))
	var fridge_pt := inn.to_world_point(Vector3(-2.5, 1.0, 5.5))

	# 1. Listener outside on porch: 0 room loss, outdoor clear, indoor muffled.
	acoustics.sync(0.0, porch)
	check(acoustics.current_room.is_empty(), "porch is outside all rooms")
	check(is_equal_approx(acoustics.room_loss_db, 0.0), "zero room loss outdoors")
	check(acoustics.room_step(porch, "step_gravel") == "step_gravel", "outdoor footstep uses fallback")
	check(is_equal_approx(acoustics.room_loss_between(porch, road_pt, false), 0.0), "outdoor-to-outdoor has 0 room loss")
	check(acoustics.room_loss_between(porch, fridge_pt, true) >= 25.5, "outside listener hears shut-room fridge muffled by ~26 dB")

	# 2. Listener steps into shut lobby: room loss ramps to 26 dB, Outdoors bus muffles, indoor fridge is clear.
	for _i in 40:
		acoustics.sync(0.05, lobby)
		ps.sync(0.05, lobby)
	check(acoustics.current_room.get("id", "") == "lobby", "lobby room detected")
	check(absf(acoustics.room_loss_db - 26.0) < 0.2, "shut lobby muffles outside by 26 dB (got %.2f)" % acoustics.room_loss_db)
	check(acoustics.room_step(lobby) == "step_wood", "lobby footstep is step_wood")
	check(is_equal_approx(acoustics.room_loss_between(lobby, fridge_pt, true), 0.0), "same-room fridge has 0 loss")
	check(absf(acoustics.room_loss_between(lobby, road_pt, false) - 26.0) < 0.2, "outdoor road muffled by 26 dB from shut lobby")
	var out_idx := AudioServer.get_bus_index(Outdoors.BUS)
	check(out_idx >= 0, "Outdoors bus initialized")
	if out_idx >= 0:
		var flt := AudioServer.get_bus_effect(out_idx, 0) as AudioEffectLowPassFilter
		check(flt != null and flt.cutoff_hz < 2500.0, "Outdoors low-pass filter closed behind shut room (cutoff=%.0f Hz)" % (flt.cutoff_hz if flt else -1.0))

	# Verify tracked outdoor voice gets room loss and filter band even without ray callback!
	var ext_player := AudioStreamPlayer3D.new()
	root.add_child(ext_player)
	acoustics.track(ext_player, road_pt, 74.0, &"Master", false, 0.0, false)
	acoustics.sync(0.05, lobby)
	check(acoustics.loss_of(ext_player) >= 25.0, "tracked outdoor voice receives shut room loss (got %.1f)" % acoustics.loss_of(ext_player))
	var shut_bus := ext_player.bus
	check(shut_bus != &"AcousticsOcc0" and shut_bus != &"Master", "tracked outdoor voice routed to muffled occlusion band (%s)" % String(shut_bus))

	# The wall counts once, for what goes on and for what is heard now and then.
	var wind: Dictionary = ps._beds.filter(func(one): return one.row.clip == "wind")[0]
	for _i in 60:
		acoustics.sync(0.05, lobby)
		ps.sync(0.05, lobby)
	var once := db_to_linear(Bank.gain(PlaceSound.heard(wind.row, wind.at.distance_to(lobby), 26.0)))
	check(once > 0.001 and absf(wind.bed.level - once) < once * 0.06, "The wall is taken off the wind once (%.4f, not %.4f)" % [once, wind.bed.level])
	var passing := {}
	voices.arrived.connect(func(clip, at, player): if clip == "pass": passing.merge({"at": at, "db": player.volume_db}, true))
	for _i in 60:
		acoustics.sync(0.05, lobby)
		ps.sync(0.05, lobby)
		if passing: break
	var car_once: float = Bank.gain(76.0 - Bank.spread(passing.at.distance_to(lobby)) - 26.0) if passing else INF
	check(passing and absf(passing.db - car_once) < 1.5, "and off a car that goes by (%s, not %.1f dB)" % [passing, car_once])
	var steps: Node = voices.play("cup", 56.0, road_pt, &"Master", 0.0, 0.0, {"inside": true})
	check(steps != null and absf(acoustics.loss_of(steps)) < 0.1, "What is said to be inside is not behind the wall")

	# In a car at the kerb its glass lies before everything, whatever rooms there are.
	var bed: Dictionary = ps._beds.filter(func(one): return one.row.clip == "fridge")[0]
	for _i in 60: ps.sync(0.05, lobby)
	var bare: float = bed.bed.level
	for _i in 60: ps.sync(0.05, lobby, NAN, 20.0)
	check(bare > 0.0 and bed.bed.level < bare * 0.3, "glass takes from every row (%.4f to %.4f)" % [bare, bed.bed.level])
	for _i in 60: ps.sync(0.05, lobby)

	# 3. Open front door: muffling drops smoothly from 26 dB -> 12 dB!
	inn.set_door_open("front", true, ground, true)
	inn.arrive(lobby, lobby, 1.0)
	for _i in 40:
		acoustics.sync(0.05, lobby)
		ps.sync(0.05, lobby)
	check(absf(acoustics.room_loss_db - 12.0) < 0.2, "open lobby reduces muffling to 12 dB (got %.2f)" % acoustics.room_loss_db)
	check(acoustics.loss_of(ext_player) < 13.0, "tracked outdoor voice loss drops when door opens (got %.1f)" % acoustics.loss_of(ext_player))

	# 4. Climb to upper storey: distinct room polygon & footstep.
	for _i in 40:
		acoustics.sync(0.05, upper)
	check(acoustics.current_room.get("id", "") == "upper_suite", "upper storey room separated by Y storey band")
	check(acoustics.room_step(upper) == "step_carpet", "upper room footstep is step_carpet")
	check(acoustics.room_loss_db >= 21.5, "upper suite applies its own muffling (got %.1f)" % acoustics.room_loss_db)

	# 5. Origin carry_over shifts rooms and PlaceSound emitters together.
	var shift := Vector3(192.0, 0.0, -192.0)
	acoustics.carry_over(shift)
	ps.carry_over(shift)
	acoustics.sync(0.05, lobby + shift)
	check(acoustics.current_room.get("id", "") == "lobby", "room_at survives floating-origin carry_over")

	ext_player.free()
	ps.stop()
	ps.free()
	voices.free()
	acoustics.dispose()
	var released := AudioServer.get_bus_effect(out_idx, 0) as AudioEffectLowPassFilter
	check(is_equal_approx(released.cutoff_hz, Outdoors.OPEN), "The next game inherits no room filter")
	inn.close()
	inn.free()


func _test_ferry_quay_deferred_bank(work: String) -> void:
	var everyday := _make_bank(work.path_join("quay_ev"), "everyday", [
		["gull", 0.2, false, 1200.0],
	])
	var cafe_bank := _make_bank(work.path_join("quay_cafe"), "cafe", [
		["murmur", 0.5, true, 260.0],
		["steam", 0.2, false, 2400.0],
	])
	var st := {"bank_ready": false, "open": false}
	var open_fn := func(bname: String):
		return cafe_bank if (st.bank_ready and bname == "cafe") else null

	var frame := Transform3D(Basis(Vector3.UP, -1.1), Vector3(-15.0, 1.0, 20.0))
	var anchors := {"court": frame * Vector3(0.0, 1.0, 2.0), "bar": frame * Vector3(1.5, 1.2, 4.0)}
	var venue := {
		"rooms": [{"id": "hall", "ring": [[-3.0, 0.0], [3.0, 0.0], [3.0, 6.0], [-3.0, 6.0]], "shut": 24.0, "open": 8.0, "step": "step_stone"}],
		"heard": [
			{"clip": "gull", "at": [[-8.0, 6.0, -6.0], [8.0, 6.0, -6.0]], "level": 68.0, "reach": 80.0, "every": [0.1, 0.2]},
			{"clip": "murmur", "bank": "cafe", "at": "court", "level": 54.0, "reach": 16.0, "inside": true},
			{"clip": "steam", "bank": "cafe", "at": "bar", "level": 62.0, "reach": 12.0, "every": [0.1, 0.2], "inside": true},
		],
	}
	var ac := Acoustics.new()
	ac.probe_reverb = false
	ac.setup()
	ac.add_rooms("ferry_quay", venue.rooms, frame, func(_r): return 1.0 if st.open else 0.0)

	var voices := Voices.new()
	root.add_child(voices)
	voices.setup(everyday)
	voices.acoustics = ac

	var ps := PlaceSound.new()
	ps.retry_interval = 0.2
	root.add_child(ps)
	ps.setup_venue(venue, frame, anchors, everyday, voices, open_fn)
	check(ps.pending_bank_count() == 1, "unavailable extra bank waits in pending queue")
	check(ps.bed_count() == 0 and ps.single_count() == 1, "everyday clip active while cafe bank pending")

	# Extra bank arrives later: sync retries and wires murmur bed + steam one-shot!
	st.bank_ready = true
	var ear := frame * Vector3(0.0, 1.5, 2.0)
	for _i in 20:
		ac.sync(0.05, ear)
		ps.sync(0.05, ear)
	check(ps.pending_bank_count() == 0, "deferred cafe bank loaded on retry")
	check(ps.bed_count() == 1 and ps.single_count() == 2, "cafe bed and one-shot attached after bank arrival")
	check(absf(ac.room_loss_db - 24.0) < 0.3, "rotated quay hall muffles by 24 dB shut (got %.2f)" % ac.room_loss_db)
	st.open = true
	for _i in 20:
		ac.sync(0.05, ear)
	check(absf(ac.room_loss_db - 8.0) < 0.3, "rotated quay hall drops to 8 dB open (got %.2f)" % ac.room_loss_db)

	ps.stop()
	ps.free()
	voices.free()
	ac.dispose()


static func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var n := dir.get_next()
	while n != "":
		if n != "." and n != "..":
			var sub := path.path_join(n)
			if dir.current_is_dir():
				_remove_dir(sub)
			else:
				DirAccess.remove_absolute(sub)
		n = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


func _run() -> void:
	var work := OS.get_user_data_dir().path_join("test_room_sound_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(work)
	_test_mountain_inn_acoustics(work)
	_test_ferry_quay_deferred_bank(work)
	_remove_dir(work)
	if _failed == 0:
		print("ANKA ROOM SOUND OK, %d checks" % _checks)
	quit(1 if _failed > 0 else 0)
