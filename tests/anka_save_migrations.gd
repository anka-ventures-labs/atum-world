extends SceneTree
## Headless proof for Part 6 (interface/keep.gd + story/saves.gd numbered save migrations &
## read-only legacy import) across two unlike invented settings:
## 1. Mountain inn story (4 schema versions: v1 -> v2 -> v3 -> v4, 3 versions behind):
##    - reads a v1 save through numbered steps 2, 3, 4 in ascending order
##    - proves source v1 file bytes (SHA-256) are 100% UNCHANGED on disk
##    - broken/corrupt save file is rejected cleanly without mutating the file
##    - broken migration step (returns null on corrupt payload) refuses cleanly, bars overwrite with Keep.SHUT
##    - newer save (v5) is refused without touching the file
## 2. Ferry quay story:
##    - strictly read-only legacy import (raw store_var v0 + older ATUMKEEP v1) via Keep.import_legacy / Saves.import_legacy
##    - proves every legacy source byte (SHA-256) stays untouched and no sidecar files are created beside it
##    - verifies StoryGame `register_save_steps()` hook brings a 3-version-old save live cleanly.

const Keep := preload("res://addons/anka_world/interface/keep.gd")
const Saves := preload("res://addons/anka_world/story/saves.gd")
const StoryGame := preload("res://addons/anka_world/story/story_game.gd")

var ok := true
var checks := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if good: return
	ok = false
	push_error("ANKA SAVE MIGRATIONS FAIL: " + what)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var work := OS.get_temp_dir().path_join("atum_mig_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(work)
	_test_mountain_three_versions_and_broken(work)
	_test_browser_mirror_and_erase(work)
	await _test_ferry_legacy_import_and_story_hook(work)
	if ok:
		print("ANKA SAVE MIGRATIONS OK, %d checks" % checks)
	quit(0 if ok else 1)


# Setting 1: Mountain inn v1 -> v2 -> v3 -> v4 (3 versions ago), corrupt file, broken migration step, newer save.
func _test_mountain_three_versions_and_broken(work: String) -> void:
	var prefix := work.path_join("mountain_inn")
	# Write a genuine v1 save to disk.
	var k_v1 := Keep.new(prefix, 1)
	check(k_v1.write("auto", {"inn_name": "Pine Pass", "coins": 120, "hour": 9.5, "keys_found": ["cellar"]}),
		"Mountain: wrote v1 save")
	var v1_path := k_v1.file("auto")
	var sha_before := FileAccess.get_sha256(v1_path)
	check(sha_before.length() == 64, "Mountain: recorded v1 SHA-256")

	# Open with v4 Keep and numbered steps 2, 3, 4 (registered out of order to test sorting!).
	var k_v4 := Keep.new(prefix, 4)
	var order: Array[int] = []
	k_v4.add_step(4, func(d: Dictionary) -> Dictionary:
		order.append(4)
		d["ledger_v4"] = "%s:%d" % [str(d.get("region", "")), int(d.get("pence", 0))]
		return d)
	k_v4.add_step(2, func(d: Dictionary) -> Dictionary:
		order.append(2)
		d["pence"] = int(d.get("coins", 0)) * 10
		d.erase("coins")
		return d)
	k_v4.add_step(3, func(d: Dictionary) -> Dictionary:
		order.append(3)
		d["region"] = "highland"
		return d)

	var migrated := k_v4.read("auto", {"inn_name": "", "pence": 0, "region": "", "ledger_v4": "", "hour": 8.0})
	check(order == [2, 3, 4], "Mountain: numbered steps ran in ascending order [2, 3, 4] (got %s)" % [order])
	check(int(migrated.get("pence", 0)) == 1200 and str(migrated.get("ledger_v4", "")) == "highland:1200",
		"Mountain: v1 -> v4 chained values preserved (%s)" % [migrated])
	check(k_v4.last_migration.get("from", -1) == 1 and k_v4.last_migration.get("to", -1) == 4 and k_v4.last_migration.get("applied", []) == [2, 3, 4],
		"Mountain: last_migration recorded full step chain")
	check(FileAccess.get_sha256(v1_path) == sha_before,
		"Mountain: source v1 save file on disk is 100% UNCHANGED after read")
	check(not FileAccess.file_exists(v1_path + ".old") and not FileAccess.file_exists(v1_path + ".damaged"),
		"Mountain: no sidecar created for clean v1 migration")

	# Broken migration step: save payload fails step 3 validation (returns null) -> refuses cleanly, bars overwrite, keeps file untouched!
	var bad_prefix := work.path_join("mountain_bad_step")
	var kb1 := Keep.new(bad_prefix, 1)
	check(kb1.write("auto", {"broken_tag": true}), "Mountain: wrote v1 save with invalid schema")
	var bad_file := kb1.file("auto")
	var bad_sha := FileAccess.get_sha256(bad_file)
	var kb4 := Keep.new(bad_prefix, 4)
	kb4.add_step(2, func(d: Dictionary) -> Dictionary: return d)
	kb4.add_step(3, func(d: Dictionary) -> Variant: return null if bool(d.get("broken_tag", false)) else d)
	var refused := kb4.read("auto", {"hour": 8.0})
	check(refused.is_empty() and kb4.trouble == Keep.SHUT and not bool(kb4.last_migration.get("ok", true)),
		"Mountain: failing migration step refuses cleanly with Keep.SHUT")
	check(not kb4.write("auto", {"hour": 10.0}), "Mountain: refused slot bars overwriting original save")
	check(FileAccess.get_sha256(bad_file) == bad_sha, "Mountain: refused save file bytes untouched")
	var listing := Keep.new(bad_prefix, 4)
	listing.add_step(3, func(_d): return null)
	check(listing.all(["auto"]).is_empty(), "Mountain: the menu omits a refused slot")
	for i in 2:
		check(not listing.write("auto", {"new": i}) and listing.trouble == Keep.SHUT,
			"Mountain: listing a failed migration protects it from subsequent autosaves")
	check(FileAccess.get_sha256(bad_file) == bad_sha, "Mountain: listing cannot lose the only copy")
	var owner := _StepOwner.new()
	var expired := Keep.new(bad_prefix, 4)
	expired.add_step(3, owner.upgrade)
	owner.free()
	check(expired.read("auto").is_empty() and not expired.write("auto", {"new": true}),
		"Mountain: a freed migration owner cannot silently skip a required step")

	# Physically corrupt/truncated save file -> rejected cleanly without crash, trouble reported.
	var cor_prefix := work.path_join("mountain_corrupt")
	var cor_path := cor_prefix + ".auto"
	var cf := FileAccess.open(cor_path, FileAccess.WRITE)
	var cor_bytes := PackedByteArray("ATUMKEEP".to_utf8_buffer())
	cor_bytes.append_array(PackedByteArray([1, 0, 0, 0]))
	cor_bytes.append_array("CORRUPTED_GARBAGE_BYTES_0123456789ABCDEF".to_utf8_buffer())
	cf.store_buffer(cor_bytes)
	cf.close()
	var cor_sha := FileAccess.get_sha256(cor_path)
	var k_cor := Keep.new(cor_prefix, 4)
	k_cor.add_step(2, func(d: Dictionary) -> Dictionary: return d)
	var cor_out := k_cor.read("auto", {"hour": 8.0})
	check(cor_out.is_empty() and k_cor.trouble != "", "Mountain: physically corrupt save rejected with trouble message")
	check(FileAccess.get_sha256(cor_path) == cor_sha, "Mountain: corrupt original file bytes left untouched")

	# Save from a NEWER version (v5 read by v4) -> refused without touching file.
	var new_prefix := work.path_join("mountain_newer")
	var k5 := Keep.new(new_prefix, 5)
	check(k5.write("auto", {"hour": 14.0}), "Mountain: wrote v5 save")
	var n_sha := FileAccess.get_sha256(k5.file("auto"))
	var k4_new := Keep.new(new_prefix, 4)
	check(k4_new.read("auto", {"hour": 8.0}).is_empty() and k4_new.trouble == Keep.NEWER,
		"Mountain: v5 save refused by v4 Keep with Keep.NEWER")
	check(not k4_new.write("auto", {"hour": 9.0}), "Mountain: v5 slot barred from overwrite")
	check(FileAccess.get_sha256(k5.file("auto")) == n_sha, "Mountain: v5 save file bytes untouched")


class _LockedKeep extends Keep:
	func _look(path: String) -> Dictionary:
		if path.ends_with(".old"): return {"locked": true}
		return super._look(path)


class _FakeWebStore extends RefCounted:
	var items := {}
	var syncs := 0
	var blocked := false
	func readItem(k: String) -> String: return str(items.get(k, ""))
	func removeItem(k: String) -> bool:
		items.erase(k)
		return true
	func saveAndSync(k: String, v: String, persistent: bool) -> int:
		if blocked: return 0
		items[k] = v
		if persistent: syncs += 1
		return 1
	func requestSync() -> String:
		syncs += 1
		return "started"
	func statusJson() -> String:
		return JSON.stringify({"requested": syncs, "completed": syncs, "syncing": false, "dirty": false, "synced": true, "lastError": ""})


func _test_browser_mirror_and_erase(work: String) -> void:
	var store := _FakeWebStore.new()
	var prefix := work.path_join("web_harbor")
	var k1 := Keep.new(prefix, 2)
	k1._web_store = store
	check(k1.sync_status().get("supported", false), "WebKeep: sync_status reports supported")
	check(k1.write("auto", {"coins": 42, "place": "pier"}), "WebKeep: write mirrors to web store")
	check(store.syncs == 1 and str(store.items.get("atum-keep:" + k1.file("auto"), "")).begins_with("b64:"),
		"WebKeep: saveAndSync wrote base64 ATUMKEEP payload and requested sync")

	# Simulate browser reload where IDBFS dropped the last write (missing disk file): web mirror restores it.
	DirAccess.remove_absolute(k1.file("auto"))
	var k2 := Keep.new(prefix, 2)
	k2._web_store = store
	var restored := k2.read("auto", {"coins": 0, "place": ""})
	check(int(restored.get("coins", 0)) == 42 and str(restored.get("place", "")) == "pier",
		"WebKeep: fresh Keep reconciles missing disk file from web store (%s)" % [restored])
	check(FileAccess.file_exists(k2.file("auto")), "WebKeep: reconciled save installed to disk")

	# Corrupted bytes in web store are ignored and never overwrite a valid disk save.
	var good_sha := FileAccess.get_sha256(k2.file("auto"))
	store.items["atum-keep:" + k2.file("auto")] = "b64:" + Marshalls.raw_to_base64("GARBAGE".to_utf8_buffer())
	var k3 := Keep.new(prefix, 2)
	k3._web_store = store
	check(int(k3.read("auto", {"coins": 0}).get("coins", 0)) == 42 and FileAccess.get_sha256(k3.file("auto")) == good_sha,
		"WebKeep: corrupt web store payload ignored safely")

	# Erase removes disk + .old and writes a deletion tombstone that suppresses resurrected disk files on reload.
	check(k3.write("auto", {"coins": 77}), "WebKeep: second write creates .old backup")
	check(FileAccess.file_exists(k3.file("auto") + ".old"), "WebKeep: .old exists before erase")
	var pre_erase_bytes := FileAccess.get_file_as_bytes(k3.file("auto"))
	check(k3.erase("auto"), "WebKeep: erase succeeds")
	check(not k3.has("auto") and str(store.items.get("atum-keep:" + k3.file("auto"), "")).begins_with("del:"),
		"WebKeep: erase removed disk files and wrote tombstone")
	# Resurrect stale pre-erase file as if IDBFS had not flushed delete before reload.
	var f := FileAccess.open(k3.file("auto"), FileAccess.WRITE)
	f.store_buffer(pre_erase_bytes)
	f.close()
	var k4 := Keep.new(prefix, 2)
	k4._web_store = store
	check(not k4.has("auto") and k4.read("auto").is_empty(),
		"WebKeep: deletion tombstone prevents stale disk save from resurrecting")

	# Newer-version save mirrored in web store is preserved and refused with Keep.NEWER (never overwritten or erased).
	var future_prefix := work.path_join("web_future")
	var f_store := _FakeWebStore.new()
	var k_v5 := Keep.new(future_prefix, 5)
	k_v5._web_store = f_store
	check(k_v5.write("auto", {"chapter": 9}), "WebKeep: wrote v5 save")
	DirAccess.remove_absolute(k_v5.file("auto"))
	var k_v2 := Keep.new(future_prefix, 2)
	k_v2._web_store = f_store
	check(k_v2.read("auto").is_empty() and k_v2.trouble == Keep.NEWER,
		"WebKeep: reconciled v5 save refused with Keep.NEWER")
	check(not k_v2.erase("auto") and k_v2.trouble == Keep.NEWER,
		"WebKeep: erase refuses to delete newer-version save")
	check(k_v2.has("auto") and k_v2.has("auto"), "WebKeep: future mirror vanished from the slot list")

	# Storage blocked: write() fails with STORAGE_BLOCKED, tick() warns once then stays quiet.
	var b_store := _FakeWebStore.new()
	b_store.blocked = true
	var kb := Keep.new(work.path_join("web_blocked"), 2)
	kb._web_store = b_store
	kb.every = 1.0
	check(not kb.write("auto", {"x": 1}) and kb.trouble == Keep.STORAGE_BLOCKED,
		"WebKeep: blocked storage reports Keep.STORAGE_BLOCKED")
	check(not kb.tick(2.0, func(): return {"x": 2}) and kb.trouble == Keep.STORAGE_BLOCKED,
		"WebKeep: first blocked tick reports STORAGE_BLOCKED")
	check(kb.tick(2.0, func(): return {"x": 3}) and kb.trouble == "",
		"WebKeep: subsequent blocked ticks suppress repeated warning")
	b_store.blocked = false
	check(kb.tick(2.0, func(): return {}), "WebKeep: storage recovered")
	b_store.blocked = true
	check(not kb.tick(2.0, func(): return {}), "WebKeep: a new outage warns again")

	# An older primary and a newer reserve must both survive reconciliation.
	var disk := Keep.new(work.path_join("reserve"), 2)
	var path := disk.file("auto")
	var key := "atum-keep:" + path
	check(disk.write("auto", {"coins": 1}), "create primary")
	var first := FileAccess.get_file_as_bytes(path)
	var mirror := Keep.new(work.path_join("mirror"), 2)
	check(mirror.write("auto", {"coins": 2}), "create mirror")
	var second := FileAccess.get_file_as_bytes(mirror.file("auto"))
	store.items[key] = "b64:" + Marshalls.raw_to_base64(second)
	var locked := _LockedKeep.new(work.path_join("reserve"), 2)
	locked._web_store = store
	check(not locked.erase("auto") and locked.trouble == Keep.SHUT and FileAccess.get_file_as_bytes(path) == first,
		"WebKeep: locked reserve allowed rotation before erase")
	FileAccess.open(path, FileAccess.WRITE).store_buffer(first)
	var reserve := Keep.new(path, 5)
	check(reserve.write("old", {"coins": 3}), "create future reserve")
	var future := FileAccess.get_file_as_bytes(path + ".old")
	store.items[key] = "b64:" + Marshalls.raw_to_base64(second)
	disk._web_store = store
	disk.has("auto")
	check(FileAccess.get_file_as_bytes(path) == first and FileAccess.get_file_as_bytes(path + ".old") == future,
		"WebKeep: reconciliation overwrote a future reserve")
	check(not disk.erase("auto") and disk.trouble == Keep.NEWER, "WebKeep: protected reserve blocks erase")

	# A stale mirror cannot undo a more recent save recovered from .old.
	DirAccess.remove_absolute(path)
	FileAccess.open(path + ".old", FileAccess.WRITE).store_buffer(second)
	store.items[key] = "b64:" + Marshalls.raw_to_base64(first)
	var reload := Keep.new(work.path_join("reserve"), 2)
	reload._web_store = store
	check(reload.read("auto").get("coins") == 2, "WebKeep: an older mirror hid the newer backup")
	store.items[key] = "del:%.6f" % (float(mirror._inspect_bytes(first).when))
	reload = Keep.new(work.path_join("reserve"), 2)
	reload._web_store = store
	check(reload.read("auto").get("coins") == 2, "WebKeep: stale deletion removed newer backup")
	FileAccess.open(path, FileAccess.WRITE).store_buffer(second)
	FileAccess.open(path + ".old", FileAccess.WRITE).store_buffer(first)
	store.items[key] = "del:%.6f" % (float(mirror._inspect_bytes(first).when) + 0.000001)
	reload = Keep.new(work.path_join("reserve"), 2)
	reload._web_store = store
	check(reload.read("auto").get("coins") == 2 and FileAccess.file_exists(path + ".old") and not store.items.has(key),
		"WebKeep: stale tombstone disturbed a newer slot's rotation")

	# The refusal must apply before any file mutation, even on first access.
	FileAccess.open(path, FileAccess.WRITE).store_buffer(first)
	store.items[key] = "del:9999999999"
	reload = Keep.new(work.path_join("reserve"), 2)
	reload._web_store = store
	reload.refuse("auto", Keep.SHUT)
	check(not reload.erase("auto") and FileAccess.file_exists(path), "WebKeep: refused erase still applied tombstone")
	store.items[key] = "b64:" + Marshalls.raw_to_base64(future)
	DirAccess.make_dir_absolute(path + ".tmp")
	reload = Keep.new(work.path_join("reserve"), 2)
	reload._web_store = store
	check(not reload.erase("auto") and reload.trouble == Keep.NEWER and str(store.items[key]).begins_with("b64:"),
		"WebKeep: failed installation let erase replace a future mirror")
	DirAccess.remove_absolute(path + ".tmp")
	store.items[key] = "b64:" + Marshalls.raw_to_base64(second)
	DirAccess.remove_absolute(path + ".old")
	DirAccess.make_dir_absolute(path + ".tmp")
	reload = Keep.new(work.path_join("reserve"), 2)
	reload._web_store = store
	check(reload.read("auto").is_empty() and reload.trouble == Keep.SHUT and not reload.erase("auto"),
		"WebKeep: failed install of current save exposed stale data")
	DirAccess.remove_absolute(path + ".tmp")
	check(reload.read("auto").get("coins") == 2, "WebKeep: retry after a failed install")
	store.items[key] = "b64:" + Marshalls.raw_to_base64(future)
	check(not reload.write("auto", {"coins": 4}) and reload.trouble == Keep.NEWER,
		"WebKeep: an older open tab overwrote a newer release")
	store.items[key] = "del:9999999999"
	var legacy := Keep.new(work.path_join("reserve"), 2)
	legacy._web_store = store
	check(not legacy._list(["auto"], false).is_empty() and FileAccess.file_exists(path),
		"WebKeep: read-only legacy scan applied a tombstone")
	var local := Keep.new(work.path_join("local"), 2)
	check(local.write("auto", {"coins": 1}) and local.write("auto", {"coins": 2}), "Desktop: write and rotate")
	local.refuse("auto", Keep.SHUT)
	check(not local.erase("auto") and local.has("auto"), "Desktop: refused erase")
	check(local.read("auto").get("coins") == 2 and local.erase("auto") and not local.has("auto"), "Desktop: explicit read reopens slot for deletion")
	check(not Keep.new(path).sync_status().supported or OS.has_feature("web"), "Desktop has no browser store")


class _StepOwner extends Node:
	func upgrade(data: Dictionary) -> Dictionary: return data


class _FerryStory extends StoryGame:
	var saw_steps: Array[int] = []
	func upgrade_save(from_version: int, data: Dictionary) -> Dictionary:
		saw_steps.append(-from_version)
		return data
	func register_save_steps() -> void:
		save_version = 4
		register_save_step(3, func(d: Dictionary) -> Dictionary:
			saw_steps.append(3)
			var ex: Dictionary = d.get("extra", {}).duplicate(true)
			ex["ferry_ticket"] = "tier_" + str(ex.get("old_pass", "none"))
			d["extra"] = ex
			return d)
		register_save_step(4, func(d: Dictionary) -> Dictionary:
			saw_steps.append(4)
			var ex: Dictionary = d.get("extra", {}).duplicate(true)
			ex["upgraded_v4"] = true
			d["extra"] = ex
			return d)
	func restore_extra(data: Dictionary) -> void:
		set_meta("restored_extra", data.duplicate(true))


static func _write_json(path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


# Setting 2: Ferry quay strictly read-only legacy import + StoryGame numbered steps (v1 -> v2 -> v3 -> v4).
func _test_ferry_legacy_import_and_story_hook(work: String) -> void:
	# 2a. Create a raw v0 store_var legacy save on disk (like Wanderlust's older Malibu v0 save).
	var legacy_dir := work.path_join("legacy_ferry")
	DirAccess.make_dir_recursive_absolute(legacy_dir)
	var legacy_prefix := legacy_dir.path_join("quay_old")
	var legacy_file := legacy_prefix + ".auto"
	var lf := FileAccess.open(legacy_file, FileAccess.WRITE)
	lf.store_var({"old_hour": 16.25, "old_coins": 450, "dock": "north_slip"})
	lf.close()
	var legacy_sha := FileAccess.get_sha256(legacy_file)

	var saves := Saves.new()
	saves.register_step(3, func(d: Dictionary) -> Dictionary:
		d["extra"] = d.get("extra", {}).merged({"v3_stamp": true}, true)
		return d)
	saves.register_step(4, func(d: Dictionary) -> Dictionary:
		d["extra"] = d.get("extra", {}).merged({"v4_stamp": true}, true)
		return d)
	saves.register_legacy({
		"id": "quay_v0",
		"path": legacy_prefix,
		"version": 1,
		"slots": ["auto"],
		"foreign": Keep.stored_var,
		"match": func(d: Dictionary) -> bool: return d.has("old_hour") and d.has("dock"),
		"convert": func(d: Dictionary) -> Dictionary:
			return {
				"version": 1,
				"clock": {"day": 1, "hour": float(d.old_hour)},
				"extra": {"dock": str(d.dock), "coins": int(d.old_coins)},
			},
	})
	saves.setup(work.path_join("new_ferry_saves"), 4)

	var imp := saves.import_legacy(Saves.template(8.0, {"at": [0.0, 0.0, 0.0], "yaw": 0.0}))
	check(imp.get("ok", false) and str(imp.source) == "quay_v0", "Ferry: read-only legacy v0 import succeeded")
	check(absf(float(imp.data.clock.hour) - 16.25) < 0.01 and str(imp.data.extra.dock) == "north_slip",
		"Ferry: legacy payload converted cleanly")
	check(bool(imp.data.extra.get("v3_stamp", false)) and bool(imp.data.extra.get("v4_stamp", false)) and int(imp.data.version) == 4,
		"Ferry: imported v1 payload ran numbered steps 2 -> 3 -> 4 up to v4")
	check(FileAccess.get_sha256(legacy_file) == legacy_sha,
		"Ferry: legacy file SHA-256 is 100% UNCHANGED after import")
	check(DirAccess.get_files_at(legacy_dir).size() == 1,
		"Ferry: zero extra files created in legacy save directory")
	var future := Saves.new()
	future.setup(work.path_join("older_game"), 2)
	future.register_legacy({"path": legacy_prefix, "foreign": Keep.stored_var,
		"convert": func(_d): return {"version": 3, "extra": {"ticket": "future"}}})
	check(future.import_legacy().is_empty(), "Ferry: don't relabel a newer payload as an older save")
	var quay := Keep.new(work.path_join("quay_keep"), 1)
	check(quay.write("auto", {"coins": 10}), "Ferry: first legacy source")
	var boat := Keep.new(work.path_join("boat_keep"), 1)
	check(boat.write("auto", {"coins": 50}), "Ferry: newer legacy source")
	var same := func(d): return d
	var newest := Keep.import_legacy([{"path": quay._path, "convert": same}, {"path": boat._path, "convert": same}])
	check(newest.data.coins == 50, "Ferry: latest matching save wins across legacy prefixes")

	# 2b. StoryGame subclass with register_save_steps() loading a 3-version-old v1 save!
	var data_dir := work.path_join("ferry_story/data")
	_write_json(data_dir.path_join("manifest.json"), {
		"root": ".", "hours_per_day": 24, "title": "t", "subtitle": "s", "end_title": "e",
		"languages": ["en"], "language_names": {"en": "English"},
		"cast": ["player"], "places": ["start"], "conditions": ["moved", "closed"], "results": [], "external_facts": [],
		"files": {
			"stops": "missions.json", "dialogues": [], "choices": "choices.json",
			"place": "place.json", "people": "people.json", "regard": "regard.json",
			"schedules": "schedules.json", "texts": {"en": "words/en.json"},
		},
	})
	_write_json(data_dir.path_join("place.json"), {
		"latitude": {"value": 51.0, "from": "stand-in"}, "hour": 8.0,
		"start": {"at": [0.0, 0.0, 0.0], "yaw": 0.0},
		"floors": [{"min_x": -10.0, "max_x": 10.0, "min_z": -10.0, "max_z": 10.0, "y": 0.0, "color": "#777777"}],
		"blocks": {}, "places": {"start": {"at": [0.0, 0.0, 0.0], "yaw": 0.0}},
	})
	_write_json(data_dir.path_join("people.json"), {"library": "", "player": {"id": "player", "name": "p"}, "cast": {}})
	_write_json(data_dir.path_join("regard.json"), {})
	_write_json(data_dir.path_join("schedules.json"), {})
	_write_json(data_dir.path_join("choices.json"), {})
	_write_json(data_dir.path_join("missions.json"), {"stops": [], "lessons": []})
	_write_json(data_dir.path_join("words/en.json"), {"t": "Ferry", "s": "S", "e": "E", "p": "P"})

	var story_save_prefix := work.path_join("ferry_story/saves")
	var old_k := Keep.new(story_save_prefix, 1)
	check(old_k.write("1", {
		"version": 1,
		"line": {"facts": {"arrived": true}},
		"clock": {"day": 2, "hour": 13.5},
		"player": {"at": [1.0, 0.0, -2.0], "yaw": 0.5},
		"extra": {"old_pass": "gold"},
	}), "Ferry story: wrote v1 slot 1")
	var old_slot_sha := FileAccess.get_sha256(old_k.file("1"))
	check(old_k.write("settings", {}), "Ferry story: old game also wrote settings")

	var game := _FerryStory.new()
	game.data_dir = data_dir
	game.saves = story_save_prefix
	game.auto_start = true
	root.add_child(game)
	await process_frame
	check(game.load_slot("1"), "Ferry story: v4 StoryGame loaded v1 save through steps 2 -> 3 -> 4")
	check(game.saw_steps == [3, 4, -1], "Ferry story: steps then upgrade_save once, never on settings (got %s)" % [game.saw_steps])
	var rex: Dictionary = game.get_meta("restored_extra", {})
	check(str(rex.get("ferry_ticket", "")) == "tier_gold" and bool(rex.get("upgraded_v4", false)),
		"Ferry story: restored migrated extra fields (%s)" % [rex])
	check(FileAccess.get_sha256(old_k.file("1")) == old_slot_sha,
		"Ferry story: v1 slot 1 file bytes 100% UNCHANGED on disk after load_slot")
	game.free()
	await process_frame
