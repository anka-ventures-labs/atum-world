extends SceneTree
# Packs a small bank from generated tones, then checks what a game relies on:
# seamless loops, no repeats, level by distance, the outdoor bus, a passing
# car timed to its nearest moment and steps timed to the shoes.
const Bank := preload("res://addons/anka_world/audio/bank.gd")
const Bed := preload("res://addons/anka_world/audio/bed.gd")
const Voices := preload("res://addons/anka_world/audio/voices.gd")
const Outdoors := preload("res://addons/anka_world/audio/outdoors.gd")
const Passes := preload("res://addons/anka_world/audio/passes.gd")
const PlaceSound := preload("res://addons/anka_world/audio/place_sound.gd")
const Footfall := preload("res://addons/anka_world/audio/footfall.gd")

var failed := 0


func check(ok: bool, what: String) -> void:
	if ok: return
	failed += 1
	push_error("Failed: " + what)


# The same file tools/sound_pack.gd writes, made here without Python.
func fixture(folder: String) -> RefCounted:
	var index := {"name": "test", "clips": {}, "credits": {}}
	var data := FileAccess.open(folder.path_join("test.bin"), FileAccess.WRITE)
	var at := 0
	for row in [["bed", 1.0, true], ["pass", 4.0, false], ["pass", 4.0, false], ["pass", 4.0, false], ["knock", 0.2, false]]:
		var size := int(22050 * row[1])
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = 22050
		var pcm := PackedByteArray()
		pcm.resize(size * 2)
		# A loop runs up to its beginning by a frame of QOA and a little past its end, as sound_bank.py lays it.
		var lead := 5120 if row[2] else 0
		size += lead
		var tail := 64 if row[2] else 0
		pcm.resize((size + tail) * 2)
		for i in size + tail: pcm.encode_s16(i * 2, int(8000 * sin(TAU * 220.0 * (i - lead) / 22050.0)))
		wav.data = pcm
		var path := folder.path_join("clip.wav")
		wav.save_to_wav(path)
		var clip := AudioStreamWAV.load_from_file(path, {"compress/mode": 2})
		if not index.clips.has(row[0]): index.clips[row[0]] = []
		index.clips[row[0]].append({"at": at, "bytes": clip.data.size(), "frames": size, "rate": 22050,
			"stereo": false, "loop": row[2], "lead": lead, "peak": 2.0 if row[0] == "pass" else 0.0, "from": "x"})
		data.store_buffer(clip.data)
		at += clip.data.size()
	data.close()
	FileAccess.open(folder.path_join("test.json"), FileAccess.WRITE).store_string(JSON.stringify(index))
	return Bank.open(folder.path_join("test.json"), folder.path_join("test.bin"))


func _initialize() -> void:
	run.call_deferred()


func idle(bank: Bank) -> void:
	var source := AudioStreamPlayer3D.new()
	root.add_child(source)
	var bed := Bed.new(bank, "bed", source, true)
	bed.set_level(-100.0, 1.0)
	bed.set_level(62.0, 1.0, 7.0, 1.0, true)
	check(not bank.has_loaded("bed") and source.stream == null, "silent and muted beds stay cold")
	bed.set_level(62.0, 1.0)
	var live := source.stream.get_instance_id()
	check(source.playing and bank.has_loaded("bed"), "first audible frame")
	var bytes := bank.stream("pass").data
	bank.stream("knock")
	check(bank.sweep(0.5, 1.0, bytes.size()) == 0 and bank.has_loaded("pass"), "between sweeps")
	check(bank.sweep(0.5, 1.0, bytes.size()) == 1 and not bank.has_loaded("pass"), "idle take evicted")
	check(bank.has_loaded("knock") and bank.stream("pass").data == bytes, "small clip retained and large clip reloads exactly")
	bank.sweep(1.0, 1.0, 0)
	check(source.playing and bank.stream("bed").get_instance_id() == live, "live loop stays shared")
	bed.set_level(62.0, 1.0, 7.0, 1.0, true)
	check(not source.playing and source.stream == null, "mute releases the loop")
	bed.set_level(62.0, 1.0)
	check(source.playing, "unmute resumes")
	bed.set_level(-100.0, 5.0)
	check(source.stream == null, "faded bed lets go")
	source.free()


func run() -> void:
	var folder := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else OS.get_cache_dir()
	var bank := fixture(folder)
	check(bank != null, "bank opens")
	idle(bank)
	var loop: AudioStreamWAV = bank.stream("bed")
	check(loop.format == AudioStreamWAV.FORMAT_QOA and loop.loop_begin == 5120 and loop.loop_end - loop.loop_begin == 22050, "loop length survives packing")
	# Round and round without a step: a 220 Hz tone at this level never moves by more than 0.016 from one sample to the next.
	var play := loop.instantiate_playback()
	play.start(0.0)
	var most := 0.0
	var last := Vector2.ZERO
	for v in play.mix_audio(22050.0 / AudioServer.get_mix_rate(), int(AudioServer.get_mix_rate() * 3.0)).slice(1000):
		if last != Vector2.ZERO: most = maxf(most, absf(v.x - last.x))
		last = v
	check(most < 0.02 and most > 0.001, "a loop's seam steps by %.3f" % most)
	check(bank.stream("bed") == loop, "streams are shared")
	var before = null
	for i in 20:
		var clip = bank.take("pass").stream
		check(clip != before, "no recording twice in a row")
		before = clip
	check(is_equal_approx(Bank.gain(72.0), 0.0) and Bank.gain(60.0) < Bank.gain(61.0) and Bank.gain(-400.0) == -80.0, "gain")
	check(absf(Bank.spread(2.0) - 6.02) < 0.01, "six decibels a doubling")

	var bus := Outdoors.setup()
	check(Outdoors.setup() == bus and AudioServer.get_bus_index(bus) > 0, "one outdoor bus")
	var filter: AudioEffectLowPassFilter = AudioServer.get_bus_effect(AudioServer.get_bus_index(bus), 0)
	Outdoors.muffle(1.0, 10.0)
	check(filter.cutoff_hz < 640.0, "shut glass keeps the bass only")
	Outdoors.muffle(0.0, 10.0)
	check(filter.cutoff_hz > 20000.0, "open air")

	Bank.protect()
	Bank.protect()
	check(AudioServer.get_bus_effect_count(0) == 1, "one limiter")

	var flat := AudioStreamPlayer.new()
	root.add_child(flat)
	var bed := Bed.new(bank, "bed", flat)
	bed.set_level(60.0, 5.0)
	check(flat.playing and absf(linear_to_db(bed.level) - Bank.gain(60.0)) < 0.1, "a bed reaches its level")
	for i in 40: bed.set_level(-80.0, 0.1)
	check(not flat.playing, "an inaudible bed stops")

	var voices := Voices.new()
	root.add_child(voices)
	voices.setup(bank, 3)
	voices.listener = Vector3(0, 0, 10)
	var close = voices.play("knock", 60.0, Vector3(0, 0, 9))
	var far = voices.play("knock", 60.0, Vector3(0, 0, 0))
	check(absf(close.volume_db - far.volume_db - 20.0 * Bank.RATIO) < 0.01, "ten times the distance, 20 dB less")
	check(voices.play("knock", 20.0, Vector3(0, 0, -900)) == null, "nothing for what cannot be heard")
	for i in 9: voices.play("knock", 60.0)
	check(voices.get_child_count() == 6, "a burst builds nothing")
	voices.silence(true)
	voices.release_idle()
	check(close.stream == null and far.stream == null, "stopped pool releases its takes")
	check(voices.play("knock", 60.0) == null and not close.playing, "silence")

	# Two places: a kerb with cars crossing left to right, and a moving
	# listener meeting a slower one at another angle.
	check(Passes.meeting(Vector3(-30, 0, 4), Vector3(15, 0, 0)).is_equal_approx(Vector2(2, 4)), "nearest moment")
	for scene in [[Vector3.ZERO, Vector3(-90, 0, 4), Vector3(20, 0, 0)], [Vector3(9, 0, -12), Vector3(60, 0, -76), Vector3(-3, 0, 0)]]:
		var passes := Passes.new()
		root.add_child(passes)
		passes.setup(bank, bus)
		var ear := Vector3.ZERO
		var car: Vector3 = scene[1]
		var started := -1.0
		var nearest := INF
		var when := 0.0
		var pitch := 1.0
		var skipped := 0.0
		for i in 1200:
			var dt := 1.0 / 60.0
			ear += scene[0] * dt
			car += scene[2] * dt
			passes.update(dt, ear, {7: car})
			if started < 0.0 and passes._going.has(7):
				started = i * dt
				pitch = passes._going[7].player.pitch_scale
				skipped = maxf(0.0, 2.0 - passes._going[7].ends * pitch)
			if ear.distance_to(car) < nearest:
				nearest = ear.distance_to(car)
				when = i * dt
		check(started > 0.0, "the pass was heard")
		check(absf(started + (2.0 - skipped) / pitch - when) < 0.1, "loudest when nearest")
		passes.queue_free()
	var still := Passes.new()
	root.add_child(still)
	still.setup(bank, bus)
	for i in 300: still.update(1.0 / 60.0, Vector3(0, 0, i * 0.2), {1: Vector3(2, 0, 20 + i * 0.21)})
	check(still._going.is_empty(), "a car keeping pace makes no pass")
	# Names that come and go for good leave nothing behind, and a car cut off
	# by silence on its way in is heard again.
	for i in 300: still.update(1.0 / 60.0, Vector3.ZERO, {"car %d" % i: Vector3(-20, 0, 4)})
	for i in 2: still.update(1.0 / 60.0, Vector3.ZERO, {})
	check(still._seen.size() == 1 and still._next.is_empty() and still._done.is_empty(), "nobody is remembered")
	var again := 0
	for i in 200:
		still.update(1.0 / 60.0, Vector3.ZERO, {3: Vector3(-40 + i * 0.3, 0, 4)})
		if i in [100, 101]:
			check(still._going.has(3) == (i == 100), "heard, then silenced")
		if i == 100:
			still.silence(true)
			still.silence(false)
		if i > 101 and still._going.has(3): again += 1
	check(again > 0, "heard again after a silence")
	still.update(1.0 / 60.0, Vector3.ZERO, {})
	for i in 30:
		for k in 9: still.update(1.0 / 60.0, Vector3.ZERO, {"new %d" % i: Vector3(-60 + k * 0.2, 0, 4)})
		still.silence(true)
		still.silence(false)
	check(still._next.is_empty(), "nothing waits for a car that was silenced")
	check(Passes.loudness(27.8, 7.5) - Passes.loudness(13.9, 7.5) > 8.9, "nine decibels for twice the speed")

	var walk := Footfall.new()
	var steps := 0
	for i in 240:
		var side := signf(sin(i / 60.0 * TAU)) if absf(sin(i / 60.0 * TAU)) > 0.3 else 0.0
		if walk.landed(side, true, Vector3(0, 0, i * 0.025), 1.0 / 60.0): steps += 1
	check(steps == 7, "two steps a second, the first unheard")
	check(not walk.landed(-1.0, true, Vector3(500, 0, 0), 0.016), "no step on arriving elsewhere")
	# A tea house and a workshop, each from its list. What a bank lacks, and an anchor that is not there, are not heard.
	voices.silence(false)
	for name in ["tea house", "workshop"]:
		var far_off := Vector3(0, 0, 0) if name == "tea house" else Vector3(4000, 30, -900)
		var anchors := {"stove": far_off + Vector3(2, 1, 0), "bench": far_off + Vector3(5, 1, 0)}
		var here := PlaceSound.new()
		root.add_child(here)
		here.setup(bank, voices, [
			{"clip": "bed", "at": "stove", "level": 50, "reach": 8.0, "inside": true},
			{"clip": "bed", "at": [1.0, 2.0, 3.0], "level": 60, "reach": 12.0},
			{"clip": "knock", "at": ["stove", "bench"], "level": 60, "reach": 10.0, "every": [1, 2]},
			{"clip": "samovar", "at": "stove", "level": 60, "every": [1, 2]}],
			func(at): return far_off + Vector3(at[0], at[1], at[2]) if at is Array else anchors.get(at, Vector3.INF))
		check(here._beds.size() == 2 and here._single.size() == 1, name + ": what there is")
		for player in voices._placed: player.stop()
		var knocks := 0
		for i in 600:
			here.sync(1 / 60.0, far_off + Vector3(2, 1, 1), 24.0)
			for player in voices._placed:
				if player.playing:
					check(player.global_position in anchors.values(), name + ": it knocks where something stands")
					player.stop()
					knocks += 1
		check(knocks >= 5 and knocks <= 10, name + ": now and then, %d in 10 s" % knocks)
		check(absf(linear_to_db(here._beds[0].bed.level) - Bank.gain(50.0)) < 0.2, name + ": the stove, a metre away in the same room")
		check(here._beds[1].bed.level < here._beds[0].bed.level, name + ": walls take what is outside")
		for i in 120: here.sync(1 / 60.0, far_off + Vector3(40, 1, 0))
		check(not here._beds[0].bed.player.playing and not here._beds[1].bed.player.playing, name + ": out of reach is silence")
		here.queue_free()
	voices.queue_free()
	still.queue_free()
	flat.queue_free()

	# Deferred per-clip bank via Later (zero MEMFS sounds.bin): silent beds never fetch, active beds & voices stream on demand.
	var clips_dir := folder.path_join("clips")
	DirAccess.make_dir_recursive_absolute(clips_dir)
	var raw_bin := FileAccess.get_file_as_bytes(folder.path_join("test.bin"))
	var idx_json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("test.json")))
	for cname in idx_json.clips:
		for ci in idx_json.clips[cname].size():
			var row: Dictionary = idx_json.clips[cname][ci]
			var cf := FileAccess.open(clips_dir.path_join("%s_%d.bin" % [cname, ci]), FileAccess.WRITE)
			cf.store_buffer(raw_bin.slice(int(row.at), int(row.at + row.bytes)))
			cf.close()
	var mock_later := Node.new()
	mock_later.set_script(preload("res://addons/anka_world/onward/later.gd"))
	mock_later.from = clips_dir
	root.add_child(mock_later)
	var deferred := Bank.open_later(folder.path_join("test.json"), clips_dir, mock_later)
	check(deferred != null and deferred.is_deferred(), "deferred bank opens without sounds.bin")
	var lazy_player := AudioStreamPlayer.new()
	root.add_child(lazy_player)
	var lazy_bed := Bed.new(deferred, "bed", lazy_player)
	check(lazy_player.stream == null and not deferred.has_loaded("bed"), "silent deferred bed does not load clip in _init")
	lazy_bed.set_level(-80.0, 0.1)
	check(not deferred.has_loaded("bed") and not lazy_player.playing, "audible=0 keeps deferred bed unloaded")
	lazy_bed.set_level(60.0, 5.0)
	check(deferred.has_loaded("bed") and lazy_player.playing, "audible deferred bed loads clip on demand and plays")
	var dv := Voices.new()
	root.add_child(dv)
	dv.setup(deferred, 2)
	check(dv.play("knock", 60.0) != null and deferred.has_loaded("knock"), "deferred voices plays fetched clip")
	# Simulate an in-flight clip (not yet delivered): play() returns null cleanly without crashing.
	var hold_src := GDScript.new()
	hold_src.source_code = "extends RefCounted\nvar asked := []\nfunc ask(p: String, cb: Callable, _a := 0.0) -> void:\n\tasked.append([p, cb])\n"
	hold_src.reload()
	var holder = hold_src.new()
	var held_bank := Bank.open_later(folder.path_join("test.json"), "res://remote_clips", holder)
	var held_voices := Voices.new()
	root.add_child(held_voices)
	held_voices.setup(held_bank, 2)
	check(held_voices.play("knock", 60.0) == null and holder.asked.size() == 1, "in-flight remote clip returns null and queues ask()")
	var krow: Dictionary = idx_json.clips["knock"][0]
	check(holder.asked[0][1].call(raw_bin.slice(int(krow.at), int(krow.at + krow.bytes))) == true, "delivering clip bytes succeeds")
	holder.asked.clear()
	check(held_bank.has_loaded("knock") and held_voices.play("knock", 60.0) != null, "clip plays immediately after delivery")
	lazy_bed.stop()
	dv.silence(true)
	held_voices.silence(true)
	held_voices.queue_free()
	dv.queue_free()
	lazy_player.queue_free()
	mock_later.queue_free()

	await process_frame
	# Let the dummy mixer drain stopped playbacks after the players leave.
	await create_timer(1.2).timeout
	bank.sweep(0.0, 0.0, 0)
	check(not bank.has_loaded("knock"), "released one-shots leave the bank")
	if failed == 0: print("ANKA AUDIO OK")
	quit(mini(failed, 1))
