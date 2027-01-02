extends SceneTree
## Headless tests for addons/anka_world/audio/acoustics.gd integrated through
## audio/voices.gd, audio/bed.gd, audio/bank.gd and shared with stealth/senses.gd.
##
## Two unlike invented settings:
## A. Tight stone lane with an arch, an enclosed side room, an open field and a far thunderclap.
## B. Open dock with timber sheds, a courtyard quay, a continuous ship's horn and a moving listener.
##
## Verifies:
## - All acoustic behaviour off by default (existing callers unchanged).
## - Temperature-dependent speed of sound, far bang delay, no near delay, no drift for long sounds.
## - Wall occlusion (quieter & duller), partial cover, openings (arch), smooth corner walks.
## - Per-frame ray budget shared across 32 voices, nearest and loudest first.
## - Listener environment probing and smooth 5-space reverb blending (field/yard/street/arcade/room),
##   surface hardness, slow predelay slew (no pumping), plus native Area3D reverb helper.
## - Close blast ducking and dullness with comfort switch off.
## - Guard/player wall agreement with stealth/senses.gd.
## - Web Sample-mode quiet degradation and Stream-mode opt-in.
## - Frame-rate independence at 20, 60 and 144 Hz.
## - Real offline audio mixes via AudioEffectCapture measuring RMS, peak and Goertzel band spectra.
## - 32-voice per-frame cost measurement.

const Bank := preload("res://addons/anka_world/audio/bank.gd")
const Bed := preload("res://addons/anka_world/audio/bed.gd")
const Voices := preload("res://addons/anka_world/audio/voices.gd")
const Acoustics := preload("res://addons/anka_world/audio/acoustics.gd")
const Senses := preload("res://addons/anka_world/stealth/senses.gd")

var failed := 0
var checks := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok:
		return
	failed += 1
	push_error("ACOUSTICS TEST FAIL: " + what)


# ----------------------------------------------------------- synthetic bank

func _make_bank(folder: String) -> Bank:
	var index := {"name": "acoustics_test", "clips": {}, "credits": {}}
	var bin_path := folder.path_join("acoustics_test.bin")
	var json_path := folder.path_join("acoustics_test.json")
	var data := FileAccess.open(bin_path, FileAccess.WRITE)
	var at := 0
	# [name, seconds, loop, f_lo, f_hi]
	var specs := [
		["thunder", 0.45, false, 160.0, 3800.0],
		["horn", 1.0, true, 220.0, 4400.0],
		["bell", 0.25, false, 300.0, 5200.0],
		["blast", 0.30, false, 140.0, 4600.0],
		["hum", 1.0, true, 260.0, 5400.0],
	]
	for spec: Array in specs:
		var cname: String = spec[0]
		var dur: float = spec[1]
		var is_loop: bool = spec[2]
		var f_lo: float = spec[3]
		var f_hi: float = spec[4]
		var rate := 22050
		var body := int(rate * dur)
		var lead := 5120 if is_loop else 0
		var tail := 64 if is_loop else 0
		var size := body + lead
		var pcm := PackedByteArray()
		pcm.resize((size + tail) * 2)
		for i in size + tail:
			var t := float(i - lead) / float(rate)
			var env := 1.0
			if not is_loop:
				var u := float(i) / float(maxi(size - 1, 1))
				env = minf(1.0, u * 40.0) * maxf(0.0, 1.0 - maxf(0.0, (u - 0.75) / 0.25))
			var s := env * (0.36 * sin(TAU * f_lo * t) + 0.36 * sin(TAU * f_hi * t))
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


# -------------------------------------------------------- analytical 3D ray world

## Segment vs AABB intersection returning t in [0, 1] or -1.0 if missed.
static func _ray_box(a: Vector3, b: Vector3, bmin: Vector3, bmax: Vector3) -> float:
	var d := b - a
	var tmin := 0.0
	var tmax := 1.0
	for axis in 3:
		var o := a[axis]
		var dir := d[axis]
		if absf(dir) < 1e-8:
			if o < bmin[axis] or o > bmax[axis]:
				return -1.0
		else:
			var inv := 1.0 / dir
			var t1 := (bmin[axis] - o) * inv
			var t2 := (bmax[axis] - o) * inv
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return -1.0
	return tmin if tmin >= 0.0 and tmin <= 1.0 else -1.0


static func _make_world_ray(boxes: Array, counter: Array) -> Callable:
	return func(from: Vector3, to: Vector3) -> Dictionary:
		counter[0] = int(counter[0]) + 1
		var best_t := 2.0
		var best_box: Dictionary = {}
		for bx: Dictionary in boxes:
			var t := _ray_box(from, to, bx.min, bx.max)
			if t >= 0.0 and t < best_t:
				best_t = t
				best_box = bx
		if best_box.is_empty():
			return {}
		var hit := {
			"position": from.lerp(to, best_t),
			"material": best_box.get("material", "stone"),
		}
		if best_box.has("transmission"):
			hit["transmission"] = float(best_box.transmission)
		if best_box.has("hardness"):
			hit["hardness"] = float(best_box.hardness)
		return hit


static func _stone_lane_boxes() -> Array:
	return [
		# Tight stone lane side walls (x = -2.3 and +2.3, z in [-40, 12], height 9 m)
		{"min": Vector3(-3.5, 0.0, -40.0), "max": Vector3(-2.3, 9.0, 12.0), "material": "stone"},
		{"min": Vector3(2.3, 0.0, -40.0), "max": Vector3(3.5, 9.0, 12.0), "material": "stone"},
		# Stone arch across lane at z in [-8.6, -7.4] with 2.2 m wide x 3.2 m high opening
		{"min": Vector3(-2.3, 0.0, -8.6), "max": Vector3(-1.1, 9.0, -7.4), "material": "stone"},
		{"min": Vector3(1.1, 0.0, -8.6), "max": Vector3(2.3, 9.0, -7.4), "material": "stone"},
		{"min": Vector3(-2.3, 3.2, -9.8), "max": Vector3(2.3, 9.0, -6.2), "material": "stone"},
		# Enclosed stone room beside the lane: x in [6, 12], z in [-5, 1], y in [0, 3.2]
		{"min": Vector3(5.6, 0.0, -5.4), "max": Vector3(6.0, 3.5, 1.4), "material": "stone"},
		{"min": Vector3(12.0, 0.0, -5.4), "max": Vector3(12.4, 3.5, 1.4), "material": "stone"},
		{"min": Vector3(5.6, 0.0, -5.4), "max": Vector3(12.4, 3.5, -5.0), "material": "stone"},
		{"min": Vector3(5.6, 0.0, 1.0), "max": Vector3(12.4, 3.5, 1.4), "material": "stone"},
		{"min": Vector3(5.6, 3.2, -5.4), "max": Vector3(12.4, 3.6, 1.4), "material": "stone"},
		# Soft foliage/carpeted room for hardness contrast: x in [20, 26], z in [-5, 1], y in [0, 3.2]
		{"min": Vector3(19.6, 0.0, -5.4), "max": Vector3(20.0, 3.5, 1.4), "material": "carpet"},
		{"min": Vector3(26.0, 0.0, -5.4), "max": Vector3(26.4, 3.5, 1.4), "material": "carpet"},
		{"min": Vector3(19.6, 0.0, -5.4), "max": Vector3(26.4, 3.5, -5.0), "material": "carpet"},
		{"min": Vector3(19.6, 0.0, 1.0), "max": Vector3(26.4, 3.5, 1.4), "material": "carpet"},
		{"min": Vector3(19.6, 3.2, -5.4), "max": Vector3(26.4, 3.6, 1.4), "material": "carpet"},
	]


static func _dock_shed_boxes() -> Array:
	return [
		# Shed A on the open dock: x in [-8, -1], z in [-12, -5], y in [0, 4.5]
		{"min": Vector3(-8.0, 0.0, -12.0), "max": Vector3(-1.0, 4.5, -5.0), "material": "wood"},
		# Shed B across the gap: x in [6, 14], z in [-14, -7], y in [0, 4.5]
		{"min": Vector3(6.0, 0.0, -14.0), "max": Vector3(14.0, 4.5, -7.0), "material": "wood"},
		# Courtyard quay enclosure far west: walls at +/-15 m around (-80, 0, 0), open sky
		{"min": Vector3(-95.5, 0.0, -15.5), "max": Vector3(-95.0, 7.0, 15.5), "material": "brick"},
		{"min": Vector3(-65.0, 0.0, -15.5), "max": Vector3(-64.5, 7.0, 15.5), "material": "brick"},
		{"min": Vector3(-95.5, 0.0, -15.5), "max": Vector3(-64.5, 7.0, -15.0), "material": "brick"},
		{"min": Vector3(-95.5, 0.0, 15.0), "max": Vector3(-64.5, 7.0, 15.5), "material": "brick"},
	]


# ------------------------------------------------ spectral & level capture

static func _goertzel_power(samples: PackedVector2Array, target_hz: float, sample_rate: float) -> float:
	var n := samples.size()
	if n == 0:
		return 0.0
	var omega := TAU * target_hz / sample_rate
	var coeff := 2.0 * cos(omega)
	var s0 := 0.0
	var s1 := 0.0
	var s2 := 0.0
	for i in n:
		var x := 0.5 * (samples[i].x + samples[i].y)
		s0 = x + coeff * s1 - s2
		s2 = s1
		s1 = s0
	var power := s1 * s1 + s2 * s2 - coeff * s1 * s2
	return maxf(power / maxf(float(n) * float(n), 1.0), 1e-18)


func _capture_mix(capture: AudioEffectCapture, seconds: float, step_cb: Callable,
		f_lo := 300.0, f_hi := 5200.0) -> Dictionary:
	capture.clear_buffer()
	var t0 := Time.get_ticks_usec()
	var last := t0
	var until := t0 + int(seconds * 1e6)
	while last < until:
		OS.delay_msec(10)
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := clampf(float(now - last) / 1e6, 0.001, 0.05)
		last = now
		if step_cb.is_valid():
			step_cb.call(dt)
	var buf := capture.get_buffer(capture.get_frames_available())
	var power := 1e-16
	var quick := 0.0
	var peak := 1e-9
	var prev := Vector2.ZERO
	for v: Vector2 in buf:
		power += v.length_squared()
		quick += (v - prev).length_squared()
		prev = v
		peak = maxf(peak, maxf(absf(v.x), absf(v.y)))
	var sr := AudioServer.get_mix_rate()
	var p_lo := _goertzel_power(buf, f_lo, sr)
	var p_hi := _goertzel_power(buf, f_hi, sr)
	return {
		"frames": buf.size(),
		"rms_db": 10.0 * log(power / maxf(float(buf.size()) * 2.0, 1.0)) / log(10.0),
		"peak_db": linear_to_db(peak),
		"treble": sqrt(quick / power),
		"hi_lo_db": 10.0 * log(p_hi / p_lo) / log(10.0),
	}


# ------------------------------------------------------------------ main

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else OS.get_cache_dir()
	var bank := _make_bank(folder)
	check(bank != null, "synthetic bank opens")

	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()

	_test_off_by_default(bank)
	_test_taken_over(bank)
	_test_setting_a_stone_lane(bank)
	_test_setting_b_open_dock(bank)
	await _test_offline_mixes(bank, cam)
	_test_cost_32_voices(bank)

	cam.queue_free()
	await process_frame
	bank.sweep(0.0, 0.0, 0)
	print("Acoustics checks: %d passed, %d failed" % [checks - failed, failed])
	if failed == 0:
		print("ANKA ACOUSTICS OK")
	quit(mini(failed, 1))


# ------------------------------------------------------- 0. Opt-in / Off check

func _test_off_by_default(bank: Bank) -> void:
	var bus_before := AudioServer.bus_count
	var voices := Voices.new()
	root.add_child(voices)
	voices.setup(bank, 4)
	check(voices.acoustics == null, "Voices.acoustics is null by default")
	voices.listener = Vector3.ZERO
	var far_p := voices.play("thunder", 115.0, Vector3(0, 1.6, -250))
	check(far_p != null and far_p.playing, "without acoustics, far bang plays immediately")
	check(far_p.bus == &"Master", "without acoustics, bus is unchanged")
	check(AudioServer.bus_count == bus_before, "without acoustics, no extra buses are added")
	voices.silence(true)
	voices.release_idle()
	voices.queue_free()


# ---------------------------- 1. Setting A: Tight stone lane, arch, far thunder

# A player that is taken over by another sound must not go on with the wall of the last one.
func _test_taken_over(bank: Bank) -> void:
	var voices := Voices.new()
	root.add_child(voices)
	voices.setup(bank, 1)
	voices.acoustics = Acoustics.new()
	voices.acoustics.ray = func(_from: Vector3, _to: Vector3) -> bool: return false
	voices.acoustics.sync(0.016, Vector3.ZERO)
	var behind: AudioStreamPlayer3D = voices.play("bell", 80.0, Vector3(0, 0, -10))
	check(voices.acoustics.occlusion_of(behind) > 0.9, "a bell behind a wall is muffled")
	var open: AudioStreamPlayer3D = voices.play("bell", 80.0, Vector3(0, 0, -10), &"Master", 0.0, 0.0, {"occlude": false})
	check(open == behind, "the only player is taken over")
	var was := open.volume_db
	for i in 30: voices.acoustics.sync(0.016, Vector3.ZERO)
	check(open.bus == &"Master" and is_equal_approx(open.volume_db, was), "the next sound is free of the wall: bus %s, %.1f dB, was %.1f" % [open.bus, open.volume_db, was])
	voices.acoustics.dispose()
	voices.free()


func _test_setting_a_stone_lane(bank: Bank) -> void:
	var rays := [0]
	var lane_ray := _make_world_ray(_stone_lane_boxes(), rays)

	# 1a. Speed of sound from air temperature
	var c_cold := Acoustics.speed_of_sound(0.0)
	var c_std := Acoustics.speed_of_sound(15.0)
	var c_warm := Acoustics.speed_of_sound(30.0)
	check(absf(c_cold - 331.31) < 0.15, "speed of sound at 0 C is ~331.3 m/s (got %.2f)" % c_cold)
	check(absf(c_std - 340.29) < 0.15, "speed of sound at 15 C is ~340.3 m/s (got %.2f)" % c_std)
	check(absf(c_warm - 349.02) < 0.15, "speed of sound at 30 C is ~349.0 m/s (got %.2f)" % c_warm)
	check(c_cold < c_std and c_std < c_warm, "warmer air carries sound faster")

	# 1b. Far thunderclap delay at 20, 60 and 144 Hz; near sound immediate; long sound no delay/drift
	var arrival_times := []
	for hz in [20, 60, 144]:
		var ac := Acoustics.new()
		ac.ray = lane_ray
		ac.temperature_c = 15.0
		ac.setup()
		var voices := Voices.new()
		root.add_child(voices)
		voices.setup(bank, 6)
		voices.acoustics = ac
		var ear := Vector3(0, 1.6, 0)
		ac.sync(0.0, ear)

		# Close sound (10 m < 25 m threshold): immediate, zero pending
		var near_p := voices.play("bell", 80.0, Vector3(0, 1.6, -10))
		check(near_p != null and near_p.playing and ac.pending_count() == 0,
			"%d Hz: close sound arrives immediately" % hz)

		# Long looping sound (100 m): no delay queue, no pitch drift
		var horn_p := voices.play("horn", 105.0, Vector3(0, 1.6, -100), &"Master", 0.0)
		check(horn_p != null and horn_p.playing and ac.pending_count() == 0,
			"%d Hz: looping long sound is not delay-queued" % hz)
		var horn_pitch: float = horn_p.pitch_scale

		# Far thunderclap 340 m away: expected delay = 340 / 340.287 = 0.999 s
		var arrived_at := [-1.0]
		voices.arrived.connect(func(n: String, _at: Vector3, _p: Node) -> void:
			if n == "thunder":
				arrived_at[0] = ac._clock)
		var delayed := voices.play("thunder", 125.0, Vector3(0, 1.6, -340))
		check(delayed == null and ac.pending_count() == 1, "%d Hz: far thunderclap is queued" % hz)

		var dt := 1.0 / float(hz)
		var steps := int(ceil(1.25 * float(hz)))
		var before_ok := true
		for s in steps:
			# Move listener slightly while stepping to prove long sound does not drift pitch
			ear.z = -float(s) * dt * 1.5
			ac.sync(dt, ear)
			if ac._clock < 0.94 and arrived_at[0] >= 0.0:
				before_ok = false
		check(before_ok, "%d Hz: far thunderclap does not arrive early" % hz)
		check(arrived_at[0] >= 0.99 and arrived_at[0] <= 1.06,
			"%d Hz: far thunderclap arrives at ~1.00 s (got %.3f)" % [hz, arrived_at[0]])
		check(is_equal_approx(horn_p.pitch_scale, horn_pitch),
			"%d Hz: long sound pitch does not drift while listener moves" % hz)
		arrival_times.append(arrived_at[0])
		voices.silence(true)
		voices.release_idle()
		voices.queue_free()
		ac.dispose()
	check(absf(arrival_times[0] - arrival_times[1]) <= 0.055 and absf(arrival_times[1] - arrival_times[2]) <= 0.025,
		"far bang delay matches across 20/60/144 Hz: %s" % [arrival_times])

	# Cold air arrives measurably later than warm air for a 340 m thunderclap
	var t_cold := Acoustics.travel_time(Vector3.ZERO, Vector3(0, 0, -340), 0.0, 25.0)
	var t_warm := Acoustics.travel_time(Vector3.ZERO, Vector3(0, 0, -340), 30.0, 25.0)
	check(t_cold - t_warm > 0.05, "cold air thunderclap arrives later than warm air (%.3f vs %.3f s)" % [t_cold, t_warm])

	# 1c. Walls, arch opening, solid room, and guard/player agreement via stealth/senses.gd
	var ac_w := Acoustics.new()
	ac_w.ray = lane_ray
	ac_w.temperature_c = 15.0
	ac_w.setup()
	var cfg := ac_w.occlusion_cfg()

	var ear_open := Vector3(0, 1.6, 0)
	var src_open := Vector3(0, 1.6, -15)
	var occ_open := float(Acoustics.probe_occlusion(ear_open, src_open, lane_ray, 6, cfg).occlusion)

	# Behind left arch jamb (-1.8), direct line hits stone jamb, arch opening at [-1.1, 1.1] lets sound through
	var ear_arch := Vector3(-1.8, 1.6, -2.0)
	var src_arch := Vector3(-1.8, 1.6, -14.0)
	var occ_arch := float(Acoustics.probe_occlusion(ear_arch, src_arch, lane_ray, 6, cfg).occlusion)

	# Inside sealed stone room (9, 1.6, -2), source outside at (0, 1.6, -15): fully blocked
	var ear_room := Vector3(9.0, 1.6, -2.0)
	var occ_solid := float(Acoustics.probe_occlusion(ear_room, src_open, lane_ray, 6, cfg).occlusion)

	check(occ_open < 0.01, "straight through arch is open (occ=%.2f)" % occ_open)
	check(occ_arch > 0.15 and occ_arch < 0.85, "arch opening lets sound through partially (occ=%.2f)" % occ_arch)
	check(occ_solid >= 0.99, "sealed stone room fully blocks sound (occ=%.2f)" % occ_solid)

	var cut_open := Acoustics.cutoff_for(occ_open)
	var cut_arch := Acoustics.cutoff_for(occ_arch)
	var cut_solid := Acoustics.cutoff_for(occ_solid)
	check(cut_open > 20000.0 and cut_arch > 1200.0 and cut_arch < 12000.0 and cut_solid < 700.0,
		"cutoffs ordered open > arch > solid (%.0f > %.0f > %.0f Hz)" % [cut_open, cut_arch, cut_solid])

	# Guard ear in stealth/senses.gd agrees with player ear across open, arch, solid and delay
	var guard_open := Senses.hear_ray(ear_open, src_open, 35.0, lane_ray, 0.0, cfg)
	var guard_arch := Senses.hear_ray(ear_arch, src_arch, 35.0, lane_ray, 0.0, cfg)
	var guard_solid := Senses.hear_ray(ear_room, Vector3(9.0, 1.6, -14.0), 35.0, lane_ray, 0.0, cfg)
	check(guard_open > guard_arch and guard_arch > guard_solid,
		"guard ear agrees with player: open (%.2f) > arch (%.2f) > solid (%.2f)" % [guard_open, guard_arch, guard_solid])
	var g_delay := Senses.sound_delay(Vector3.ZERO, Vector3(0, 0, -200), cfg)
	var p_delay := Acoustics.travel_time(Vector3.ZERO, Vector3(0, 0, -200), ac_w.temperature_c)
	check(absf(g_delay - p_delay) < 1e-5, "guard and player agree on air-temperature sound delay")

	# 1d. Environment echo across field, street, arcade, room + hardness contrast + smooth walk (no pumping)
	ac_w.probe_environment_now(Vector3(200, 1.6, 0))
	check(float(ac_w.weights.field) > 0.90 and float(ac_w.reverb_state.wet) < 0.01,
		"open field has dry field reverb (w=%.2f wet=%.3f)" % [ac_w.weights.field, ac_w.reverb_state.wet])
	var air_idx := AudioServer.get_bus_index(ac_w.air_bus)
	check(not AudioServer.is_bus_effect_enabled(air_idx, 0), "reverb effect disabled in dry field")

	ac_w.probe_environment_now(Vector3(0, 1.6, 0))
	var street_wet := float(ac_w.reverb_state.wet)
	check(float(ac_w.weights.street) > 0.65 and street_wet > 0.08,
		"tight stone lane resolves as street (w=%.2f wet=%.3f)" % [ac_w.weights.street, street_wet])

	ac_w.probe_environment_now(Vector3(0, 1.6, -8.0))
	var arcade_wet := float(ac_w.reverb_state.wet)
	check(float(ac_w.weights.arcade) > 0.50 and arcade_wet > street_wet,
		"under stone arch resolves as arcade (w=%.2f wet=%.3f)" % [ac_w.weights.arcade, arcade_wet])

	ac_w.probe_environment_now(Vector3(9.0, 1.6, -2.0))
	var stone_room_damp := float(ac_w.reverb_state.damping)
	var stone_room_wet := float(ac_w.reverb_state.wet)
	check(float(ac_w.weights.room) > 0.85 and stone_room_wet > 0.15,
		"enclosed stone room resolves as room (w=%.2f wet=%.3f)" % [ac_w.weights.room, stone_room_wet])

	ac_w.probe_environment_now(Vector3(23.0, 1.6, -2.0))
	var soft_room_damp := float(ac_w.reverb_state.damping)
	var soft_room_wet := float(ac_w.reverb_state.wet)
	check(soft_room_damp > stone_room_damp + 0.15 and soft_room_wet < stone_room_wet * 0.75,
		"hard stone room is brighter and wetter than soft carpeted room (damp %.2f vs %.2f, wet %.2f vs %.2f)" % [
			stone_room_damp, soft_room_damp, stone_room_wet, soft_room_wet])

	# Smooth walk through arch into open lane at 20, 60 and 144 Hz: slow, no pumping, frame-rate independent
	var end_wets := []
	for hz in [20, 60, 144]:
		var ac_r := Acoustics.new()
		ac_r.ray = lane_ray
		ac_r.setup()
		ac_r.probe_environment_now(Vector3(9.0, 1.6, -2.0)) # start in enclosed room (predelay ~20 ms)
		var dt := 1.0 / float(hz)
		var max_wet_jump := 0.0
		var max_pre_slew := 0.0
		for s in int(round(3.0 * float(hz))):
			var prev_wet := float(ac_r.reverb_state.wet)
			var prev_pre := float(ac_r.reverb_state.predelay_msec)
			# Step out of room into open field so predelay slew cap is actively exercised
			var p := Vector3(200.0, 1.6, 0.0) if s >= 1 else Vector3(9.0, 1.6, -2.0)
			ac_r.sync(dt, p)
			max_wet_jump = maxf(max_wet_jump, absf(float(ac_r.reverb_state.wet) - prev_wet))
			max_pre_slew = maxf(max_pre_slew, absf(float(ac_r.reverb_state.predelay_msec) - prev_pre) / dt)
		check(max_wet_jump < 0.04, "%d Hz: reverb wet changes smoothly without pumping (max jump %.4f)" % [hz, max_wet_jump])
		check(max_pre_slew <= ac_r.reverb_predelay_slew + 0.2,
			"%d Hz: reverb predelay slew capped (%.2f ms/s)" % [hz, max_pre_slew])
		end_wets.append(float(ac_r.reverb_state.wet))
		ac_r.dispose()
	check(absf(end_wets[0] - end_wets[1]) < 0.03 and absf(end_wets[1] - end_wets[2]) < 0.02,
		"reverb blend agrees across 20/60/144 Hz: %s" % [end_wets])

	# Direct slew-cap check: even with fast reverb_rate, predelay slew never exceeds reverb_predelay_slew
	var ac_slew := Acoustics.new()
	ac_slew.ray = lane_ray
	ac_slew.reverb_rate = 4.0
	ac_slew.reverb_probe_interval = 0.005
	ac_slew.setup()
	ac_slew.probe_environment_now(Vector3(9.0, 1.6, -2.0)) # ~20 ms
	var peak_slew := 0.0
	for _s in 12:
		var prev_p := float(ac_slew.reverb_state.predelay_msec)
		ac_slew.sync(0.05, Vector3(200.0, 1.6, 0.0)) # jump to field (~45 ms)
		peak_slew = maxf(peak_slew, absf(float(ac_slew.reverb_state.predelay_msec) - prev_p) / 0.05)
	check(peak_slew <= ac_slew.reverb_predelay_slew + 0.2,
		"fast room-to-field transition still caps predelay slew (%.2f <= %.1f ms/s)" % [peak_slew, ac_slew.reverb_predelay_slew])
	ac_slew.dispose()

	# 1e. Close blast ducking & dullness + frame-rate independent recovery + comfort toggle
	var blast_after := []
	for hz in [20, 60, 144]:
		var ac_b := Acoustics.new()
		ac_b.ray = lane_ray
		ac_b.setup()
		ac_b.sync(0.0, Vector3(0, 1.6, 0))
		var st := ac_b.blast(Vector3(0, 1.6, -2.0), 118.0)
		check(st > 0.5 and ac_b.duck_db > 7.0 and ac_b.blast_cutoff_hz < 3500.0,
			"%d Hz: close blast ducks (%.1f dB) and dulls (%.0f Hz)" % [hz, ac_b.duck_db, ac_b.blast_cutoff_hz])
		var dt := 1.0 / float(hz)
		for _s in int(round(1.0 * float(hz))):
			ac_b.sync(dt, Vector3(0, 1.6, 0))
		blast_after.append(ac_b.duck_db)
		for _s in int(round(4.0 * float(hz))):
			ac_b.sync(dt, Vector3(0, 1.6, 0))
		check(ac_b.stun == 0.0 and ac_b.duck_db == 0.0 and ac_b.blast_cutoff_hz > 20000.0,
			"%d Hz: blast recovers completely" % hz)
		ac_b.dispose()
	check(absf(blast_after[0] - blast_after[1]) < 0.05 and absf(blast_after[1] - blast_after[2]) < 0.05,
		"blast recovery identical across 20/60/144 Hz: %s" % [blast_after])

	# Comfort toggle disables blast ducking and dullness immediately and blocks new blasts (both blast() and voices.play())
	ac_w.sync(0.0, Vector3(0, 1.6, 0))
	ac_w.blast(Vector3(0, 1.6, -2.0), 118.0)
	check(ac_w.duck_db > 5.0 and ac_w.blast_cutoff_hz < 4000.0, "blast active before comfort switch")
	ac_w.blast_effect = false
	check(ac_w.stun == 0.0 and ac_w.duck_db == 0.0 and ac_w.blast_cutoff_hz > 20000.0,
		"comfort switch clears active blast immediately")
	ac_w.blast(Vector3(0, 1.6, -1.5), 124.0)
	ac_w.trigger_arrived_blast(124.0)
	check(ac_w.stun == 0.0 and ac_w.duck_db == 0.0 and ac_w.blast_cutoff_hz > 20000.0,
		"comfort switch prevents new blast ducking and dullness")

	ac_w.dispose()


# -------------------- 2. Setting B: Open dock with sheds, ship's horn, mover

func _test_setting_b_open_dock(bank: Bank) -> void:
	var rays := [0]
	var dock_ray := _make_world_ray(_dock_shed_boxes(), rays)

	# 2a. Courtyard quay resolves as yard
	var ac_y := Acoustics.new()
	ac_y.ray = dock_ray
	ac_y.setup()
	ac_y.probe_environment_now(Vector3(-80.0, 1.6, 0.0))
	check(float(ac_y.weights.yard) > 0.60 and float(ac_y.reverb_state.wet) > 0.04,
		"quay courtyard resolves as yard (w=%.2f wet=%.3f)" % [ac_y.weights.yard, ac_y.reverb_state.wet])
	ac_y.dispose()

	# 2b. Moving listener walking round Shed A's corner toward ship's horn at 20, 60 and 144 Hz
	var horn_pos := Vector3(-4.5, 2.0, -22.0)
	var final_states := []
	for hz in [20, 60, 144]:
		var ac := Acoustics.new()
		ac.ray = dock_ray
		ac.setup()
		var horn_player := AudioStreamPlayer3D.new()
		horn_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		horn_player.attenuation_filter_cutoff_hz = 20500.0
		root.add_child(horn_player)
		horn_player.global_position = horn_pos
		var horn_bed := Bed.new(bank, "horn", horn_player)
		horn_bed.acoustics = ac

		var dt := 1.0 / float(hz)
		var start_ear := Vector3(-5.0, 1.6, 0.0) # behind Shed A
		var end_ear := Vector3(5.0, 1.6, 0.0) # open gap clearing Shed A's back corner
		ac.sync(0.0, start_ear)
		horn_bed.set_level(84.0 - Bank.spread(start_ear.distance_to(horn_pos)), dt)
		ac.sync(dt, start_ear)
		var occ_behind := ac.occlusion_of(horn_player)
		var cut_behind := float(ac.voice_info(horn_player).cutoff_hz)

		var total_s := 3.0
		var steps := int(round(total_s * float(hz)))
		var prev_occ := occ_behind
		var max_step := 0.0
		var saw_mid := false
		for s in steps:
			var u := float(s + 1) / float(steps)
			var ear := start_ear.lerp(end_ear, u)
			ac.sync(dt, ear)
			horn_bed.set_level(84.0 - Bank.spread(ear.distance_to(horn_pos)), dt, 12.0, 1.0)
			var cur_occ := ac.occlusion_of(horn_player)
			max_step = maxf(max_step, absf(cur_occ - prev_occ))
			if cur_occ > 0.12 and cur_occ < 0.65:
				saw_mid = true
			prev_occ = cur_occ

		var occ_open := ac.occlusion_of(horn_player)
		var cut_open := float(ac.voice_info(horn_player).cutoff_hz)
		var step_cap := 0.25 if hz == 20 else (0.12 if hz == 60 else 0.06)
		check(occ_behind > 0.45 and cut_behind < 4500.0,
			"%d Hz: ship horn behind shed is occluded (occ=%.2f cut=%.0f Hz)" % [hz, occ_behind, cut_behind])
		check(saw_mid, "%d Hz: walking round shed corner passes through partial cover" % hz)
		check(occ_open < 0.08 and cut_open > 15000.0,
			"%d Hz: ship horn in open gap is clear (occ=%.2f cut=%.0f Hz)" % [hz, occ_open, cut_open])
		check(max_step < step_cap,
			"%d Hz: corner walk occlusion is smooth (max step %.3f < %.3f)" % [hz, max_step, step_cap])
		check(horn_player.playing and is_equal_approx(horn_player.pitch_scale, 1.0),
			"%d Hz: continuous ship horn plays smoothly with zero pitch drift" % hz)
		final_states.append([occ_open, cut_open, horn_bed.level])

		horn_bed.stop()
		horn_player.queue_free()
		ac.dispose()

	check(absf(final_states[0][0] - final_states[1][0]) < 0.04 and absf(final_states[1][0] - final_states[2][0]) < 0.03,
		"corner walk final occlusion agrees across 20/60/144 Hz: %s" % [[final_states[0][0], final_states[1][0], final_states[2][0]]])
	check(absf(final_states[0][2] - final_states[1][2]) < 0.04 and absf(final_states[1][2] - final_states[2][2]) < 0.03,
		"corner walk final bed level agrees across 20/60/144 Hz")

	# 2c. Per-frame ray budget strictly enforced across 32 voices, nearest and loudest first
	var budget_rays := [0]
	var counted_ray := _make_world_ray(_dock_shed_boxes(), budget_rays)
	var ac_b := Acoustics.new()
	ac_b.ray = counted_ray
	ac_b.probe_reverb = false
	ac_b.ray_budget = 10
	ac_b.max_rays_per_voice = 4
	ac_b.setup()
	ac_b.sync(0.0, Vector3.ZERO)

	var players: Array[AudioStreamPlayer3D] = []
	for i in 32:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.stream = bank.stream("horn")
		root.add_child(p)
		# Place 0..3 near and loud, 4..31 progressively farther and quieter
		var d := 4.0 + float(i) * 3.0
		var lvl := 92.0 - float(i) * 1.1
		p.global_position = Vector3(-4.0 if i % 2 == 0 else 2.0, 1.6, -d)
		p.play()
		ac_b.track(p, p.global_position, lvl, &"Master", true, -1.0)
		players.append(p)

	budget_rays[0] = 0
	ac_b.sync(1.0 / 60.0, Vector3.ZERO)
	check(budget_rays[0] <= ac_b.ray_budget and ac_b.last_rays_used == budget_rays[0],
		"frame 1 strictly obeys ray_budget (%d <= %d)" % [budget_rays[0], ac_b.ray_budget])
	check(bool(ac_b.voice_info(players[0]).probed) and bool(ac_b.voice_info(players[1]).probed),
		"nearest and loudest voices probed first")
	check(not bool(ac_b.voice_info(players[31]).probed),
		"farthest quietest voice waits for later frame under tight budget")

	var max_frame_rays: int = int(budget_rays[0])
	for _f in 25:
		budget_rays[0] = 0
		ac_b.sync(1.0 / 60.0, Vector3.ZERO)
		max_frame_rays = maxi(max_frame_rays, budget_rays[0])
	check(max_frame_rays <= ac_b.ray_budget,
		"no frame ever exceeds ray_budget (%d <= %d)" % [max_frame_rays, ac_b.ray_budget])
	var probed_total := 0
	for p: AudioStreamPlayer3D in players:
		if bool(ac_b.voice_info(p).probed):
			probed_total += 1
	check(probed_total == 32, "all 32 voices eventually probed without starvation (%d/32)" % probed_total)
	for p: AudioStreamPlayer3D in players:
		p.stop()
		p.queue_free()
	ac_b.dispose()

	# 2d. Native Godot Area3D reverb bus helper
	var area := Area3D.new()
	root.add_child(area)
	var ac_a := Acoustics.new()
	var area_bus := ac_a.configure_reverb_area(area, "arcade", 0.75, 0.25)
	check(area.reverb_bus_enabled and area.reverb_bus_name == area_bus and is_equal_approx(area.reverb_bus_amount, 0.75),
		"configure_reverb_area wires Godot native Area3D reverb bus")
	var abi := AudioServer.get_bus_index(area_bus)
	check(abi > 0 and AudioServer.get_bus_effect_count(abi) >= 1 and AudioServer.get_bus_effect(abi, 0) is AudioEffectReverb,
		"Area3D reverb bus has AudioEffectReverb")
	area.queue_free()
	ac_a.dispose()

	# 2e. Web export Sample-mode quiet degradation & Stream opt-in
	var web_rays := [0]
	var web_ray := _make_world_ray(_dock_shed_boxes(), web_rays)
	var ac_web := Acoustics.new()
	ac_web.ray = web_ray
	ac_web.force_web_sample = true
	ac_web.web_use_stream = false
	ac_web.setup()
	var caps := ac_web.capabilities()
	check(caps.web_sample_degraded and caps.delay and caps.occlusion_level and caps.blast_duck,
		"web Sample mode keeps delay, occlusion level and blast ducking")
	check(not caps.occlusion_filter and not caps.reverb and not caps.blast_filter,
		"web Sample mode reports bypassed bus effects honestly")

	var v_web := Voices.new()
	root.add_child(v_web)
	v_web.setup(bank, 4)
	v_web.acoustics = ac_web
	ac_web.sync(0.05, Vector3(-4.5, 1.6, 0.0))
	check(ac_web.last_reverb_rays == 0, "web Sample mode skips reverb rays to save browser CPU")
	# Far bang still delayed on web Sample mode
	check(v_web.play("thunder", 120.0, Vector3(0, 1.6, -180)) == null and ac_web.pending_count() == 1,
		"web Sample mode still delays far bangs")
	# Wall occlusion still attenuates level on web Sample mode without switching to filter bus
	var p_open := v_web.play("bell", 85.0, Vector3(-4.5, 1.6, -2.0))
	var p_wall := v_web.play("bell", 85.0, Vector3(-4.5, 1.6, -18.0))
	check(p_open != null and p_wall != null and p_wall.volume_db < p_open.volume_db - 10.0,
		"web Sample mode still attenuates sound behind walls (%.1f vs %.1f dB)" % [p_wall.volume_db, p_open.volume_db])
	check(p_wall.bus == &"Master", "web Sample mode keeps player on base bus quietly")
	# Close blast still ducks via sample_duck_db
	ac_web.blast(Vector3(-4.5, 1.6, -1.5), 118.0)
	check(ac_web.sample_duck_db() > 10.0, "web Sample mode applies voice-level blast ducking")

	# The project's setting counts from Stream, the audio server from Default.
	check(Acoustics.setting_plays_samples(1) and not Acoustics.setting_plays_samples(0), "a page that streams its sound is not taken for one that plays samples")
	check(Acoustics.setting_plays_samples(ProjectSettings.get_setting("audio/general/default_playback_type.web")), "Godot's own setting for the web is Sample")
	# Web Stream opt-in restores full bus DSP and sets PLAYBACK_TYPE_STREAM
	ac_web.web_use_stream = true
	check(not ac_web.is_web_sample_mode() and ac_web.should_use_stream_playback(),
		"web_use_stream enables full bus DSP on web")
	var p_stream := v_web.play("bell", 85.0, Vector3(-4.5, 1.6, -18.0))
	check(p_stream != null and p_stream.playback_type == AudioServer.PLAYBACK_TYPE_STREAM,
		"web_use_stream sets PLAYBACK_TYPE_STREAM on acoustic voices")

	# 2f. Floating-origin carry_over shifts ear, pending delays and tracked voices together
	var shift := Vector3(500.0, 0.0, -300.0)
	var before_dist := ac_web.ear.distance_to(p_stream.global_position)
	ac_web.carry_over(shift)
	v_web.carry_over(shift)
	check(absf(ac_web.ear.distance_to(p_stream.global_position) - before_dist) < 0.01,
		"carry_over preserves ear-to-voice geometry")

	v_web.silence(true)
	v_web.release_idle()
	v_web.queue_free()
	ac_web.dispose()


# ----------------------------- 3. Real offline mixes via AudioEffectCapture

func _test_offline_mixes(bank: Bank, cam: Camera3D) -> void:
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 4.0
	AudioServer.add_bus_effect(0, capture)

	var rays := [0]
	var lane_ray := _make_world_ray(_stone_lane_boxes(), rays)
	var ac := Acoustics.new()
	ac.ray = lane_ray
	ac.reverb_enabled = false # isolate wall filter + level first
	ac.setup()
	var voices := Voices.new()
	root.add_child(voices)
	voices.setup(bank, 8)
	voices.acoustics = ac

	# 3a. Open vs arch opening (partial cover) vs solid wall: level and Goertzel 5400/260 Hz spectrum
	var hum_player := AudioStreamPlayer3D.new()
	hum_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	hum_player.attenuation_filter_cutoff_hz = 20500.0
	root.add_child(hum_player)
	var hum_bed := Bed.new(bank, "hum", hum_player)
	hum_bed.acoustics = ac

	var mix_results := {}
	var cases := [
		["open", Vector3(0.0, 1.6, 0.0), Vector3(0.0, 1.6, -12.0)],
		["arch", Vector3(-1.8, 1.6, -2.0), Vector3(-1.8, 1.6, -14.0)],
		["solid", Vector3(9.0, 1.6, -2.0), Vector3(9.0, 1.6, -14.0)],
	]
	for row: Array in cases:
		var label: String = row[0]
		var ear_pos: Vector3 = row[1]
		var src_pos: Vector3 = row[2]
		cam.global_position = ear_pos
		hum_player.global_position = src_pos
		ac.untrack(hum_player)
		ac.sync(0.016, ear_pos)
		# Settle bed & occlusion, then flush one mixer window so prior bus blocks cannot bleed in
		for _i in 20:
			ac.sync(0.05, ear_pos)
			hum_bed.set_level(88.0 - Bank.spread(ear_pos.distance_to(src_pos)), 0.05, 30.0)
		var step_hum := func(dt: float) -> void:
			ac.sync(dt, ear_pos)
			hum_bed.set_level(88.0 - Bank.spread(ear_pos.distance_to(src_pos)), dt, 30.0)
		await _capture_mix(capture, 0.12, step_hum, 260.0, 5400.0)
		var res := await _capture_mix(capture, 0.30, step_hum, 260.0, 5400.0)
		mix_results[label] = res
		print("  mix %-10s rms=%6.1f dB  peak=%6.1f dB  hi/lo=%+6.1f dB  treble=%.3f" % [
			label, res.rms_db, res.peak_db, res.hi_lo_db, res.treble])

	check(mix_results.open.frames > 2000, "AudioEffectCapture captured real mix frames")
	check(mix_results.solid.rms_db < mix_results.arch.rms_db - 1.5 and mix_results.arch.rms_db < mix_results.open.rms_db - 1.5,
		"offline mix level ordered solid < arch < open (%.1f < %.1f < %.1f dB)" % [
			mix_results.solid.rms_db, mix_results.arch.rms_db, mix_results.open.rms_db])
	check(mix_results.solid.hi_lo_db < mix_results.arch.hi_lo_db - 2.0 and mix_results.arch.hi_lo_db < mix_results.open.hi_lo_db - 2.0,
		"offline mix spectrum duller behind wall (hi/lo dB: solid %.1f < arch %.1f < open %.1f)" % [
			mix_results.solid.hi_lo_db, mix_results.arch.hi_lo_db, mix_results.open.hi_lo_db])

	# 3b. Close blast ducking & dullness in real mix, plus comfort off leaves mix bright
	var ear0 := Vector3(0.0, 1.6, 0.0)
	cam.global_position = ear0
	hum_player.global_position = Vector3(0.0, 1.6, -5.0)
	ac.untrack(hum_player)
	ac.sync(0.016, ear0)
	for _i in 15:
		ac.sync(0.05, ear0)
		hum_bed.set_level(84.0 - Bank.spread(5.0), 0.05, 30.0)
	var step_blast := func(dt: float) -> void:
		ac.sync(dt, ear0)
		hum_bed.set_level(84.0 - Bank.spread(5.0), dt, 30.0)
	await _capture_mix(capture, 0.12, step_blast, 260.0, 5400.0)
	var pre_blast := await _capture_mix(capture, 0.25, step_blast, 260.0, 5400.0)

	ac.blast_effect = true
	ac.blast_decay_rate = 0.25 # hold steady briefly for clean capture
	ac.blast(Vector3(0.0, 1.6, -2.0), 120.0)
	await _capture_mix(capture, 0.12, step_blast, 260.0, 5400.0)
	var during_blast := await _capture_mix(capture, 0.25, step_blast, 260.0, 5400.0)
	print("  mix %-10s rms=%6.1f dB  peak=%6.1f dB  hi/lo=%+6.1f dB  treble=%.3f" % [
		"blast_on", during_blast.rms_db, during_blast.peak_db, during_blast.hi_lo_db, during_blast.treble])
	check(during_blast.rms_db < pre_blast.rms_db - 6.0 and during_blast.hi_lo_db < pre_blast.hi_lo_db - 8.0,
		"offline mix after close blast is ducked (%.1f vs %.1f dB) and dulled (hi/lo %.1f vs %.1f dB)" % [
			during_blast.rms_db, pre_blast.rms_db, during_blast.hi_lo_db, pre_blast.hi_lo_db])

	# Comfort switch off: exact same blast leaves mix completely unchanged
	ac.blast_effect = false
	ac.blast(Vector3(0.0, 1.6, -2.0), 120.0)
	await _capture_mix(capture, 0.12, step_blast, 260.0, 5400.0)
	var comfort_off := await _capture_mix(capture, 0.25, step_blast, 260.0, 5400.0)
	print("  mix %-10s rms=%6.1f dB  peak=%6.1f dB  hi/lo=%+6.1f dB  treble=%.3f" % [
		"comfort", comfort_off.rms_db, comfort_off.peak_db, comfort_off.hi_lo_db, comfort_off.treble])
	check(absf(comfort_off.rms_db - pre_blast.rms_db) < 1.0 and absf(comfort_off.hi_lo_db - pre_blast.hi_lo_db) < 1.0,
		"comfort off leaves offline mix level and spectrum unchanged")

	hum_bed.stop()
	hum_player.queue_free()
	await _capture_mix(capture, 0.15, Callable())

	# 3c. Far bang arrival delay in real mix
	ac.blast_effect = false
	ac.sync(0.016, ear0)
	voices.play("thunder", 122.0, Vector3(0.0, 1.6, -170.0), &"Master", 0.0) # ~0.50 s delay at 15 C
	var early_mix := await _capture_mix(capture, 0.30, func(dt: float) -> void: ac.sync(dt, ear0))
	var late_mix := await _capture_mix(capture, 0.50, func(dt: float) -> void: ac.sync(dt, ear0))
	print("  mix %-10s early_peak=%6.1f dB  late_peak=%6.1f dB" % ["far_bang", early_mix.peak_db, late_mix.peak_db])
	check(early_mix.peak_db < -60.0 and late_mix.peak_db > -30.0,
		"offline mix far bang silent before travel time (%.1f dB) and audible after (%.1f dB)" % [
			early_mix.peak_db, late_mix.peak_db])

	# 3d. Place reverb tail in stone room vs dry open field
	ac.reverb_enabled = true
	voices.silence(true)
	voices.silence(false)
	await _capture_mix(capture, 0.25, Callable())

	var field_ear := Vector3(200.0, 1.6, 0.0)
	cam.global_position = field_ear
	ac.probe_environment_now(field_ear)
	voices.play("bell", 88.0, field_ear + Vector3(0, 0, -2.0), &"Master", 0.0)
	await _capture_mix(capture, 0.32, func(dt: float) -> void: ac.sync(dt, field_ear))
	var field_tail := await _capture_mix(capture, 0.35, func(dt: float) -> void: ac.sync(dt, field_ear))

	var room_ear := Vector3(9.0, 1.6, -2.0)
	cam.global_position = room_ear
	ac.probe_environment_now(room_ear)
	voices.play("bell", 88.0, room_ear + Vector3(0, 0, -1.5), &"Master", 0.0)
	await _capture_mix(capture, 0.32, func(dt: float) -> void: ac.sync(dt, room_ear))
	var room_tail := await _capture_mix(capture, 0.35, func(dt: float) -> void: ac.sync(dt, room_ear))
	print("  mix %-10s field_tail=%6.1f dB  room_tail=%6.1f dB" % ["reverb", field_tail.rms_db, room_tail.rms_db])
	check(room_tail.rms_db > field_tail.rms_db + 12.0,
		"stone room reverb tail is louder than dry open field (%.1f vs %.1f dB)" % [room_tail.rms_db, field_tail.rms_db])

	voices.silence(true)
	voices.release_idle()
	voices.queue_free()
	ac.dispose()
	for i in range(AudioServer.get_bus_effect_count(0) - 1, -1, -1):
		if AudioServer.get_bus_effect(0, i) == capture:
			AudioServer.remove_bus_effect(0, i)


# ------------------------------------------- 4. Cost benchmark for 32 voices

func _test_cost_32_voices(bank: Bank) -> void:
	var rays := [0]
	var dock_ray := _make_world_ray(_dock_shed_boxes(), rays)
	var ac := Acoustics.new()
	ac.ray = dock_ray
	ac.ray_budget = 16
	ac.setup()

	var players: Array[AudioStreamPlayer3D] = []
	for i in 32:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.stream = bank.stream("horn")
		root.add_child(p)
		var angle := TAU * float(i) / 32.0
		var dist := 6.0 + float(i % 8) * 5.0
		p.global_position = Vector3(cos(angle) * dist, 1.6, sin(angle) * dist - 8.0)
		p.play()
		ac.track(p, p.global_position, 78.0 + float(i % 5) * 3.0, &"Master", true, -1.0)
		players.append(p)

	# Warmup
	for w in 30:
		ac.sync(1.0 / 60.0, Vector3(sin(float(w) * 0.1) * 4.0, 1.6, 0.0))

	var times := PackedFloat64Array()
	times.resize(300)
	var total_us := 0.0
	for f in 300:
		var ear := Vector3(sin(float(f) * 0.07) * 6.0, 1.6, cos(float(f) * 0.05) * 3.0)
		var t0 := Time.get_ticks_usec()
		ac.sync(1.0 / 60.0, ear)
		var us := float(Time.get_ticks_usec() - t0)
		times[f] = us / 1000.0
		total_us += us
	var sorted := Array(times)
	sorted.sort()
	var mean_ms := (total_us / 300.0) / 1000.0
	var median_ms: float = sorted[150]
	var p95_ms: float = sorted[285]
	print("  cost 32 voices (ray_budget=16): median=%.3f ms  mean=%.3f ms  p95=%.3f ms" % [median_ms, mean_ms, p95_ms])
	check(p95_ms < 5.0, "32-voice acoustics tick stays well under frame budget (p95=%.3f ms)" % p95_ms)

	for p: AudioStreamPlayer3D in players:
		p.stop()
		p.queue_free()
	ac.dispose()
