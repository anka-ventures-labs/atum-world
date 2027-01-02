extends RefCounted
## Saved games that survive a crash, a full disk and the next version of the game.
##
##   var keep := Keep.new("user://my-place", 2, func(from, data): if from < 2: data.coins = 0; return data)
##   var data := keep.read("auto", snapshot())  # {} if there is none
##   keep.write("auto", {"car": car.transform, "hour": clock.hour})
##   func _process(dt): keep.tick(dt, snapshot) # every `every` seconds into "auto"
##   func _notification(what): if what == NOTIFICATION_WM_CLOSE_REQUEST: keep.write("auto", snapshot())
##   for save in keep.all(["auto", "manual"]):      # at the start
##       if go_on(save.data): break
##       keep.aside(save)
##
## A file is written beside the old one, read back, and only then takes its name. The one before stays as .old and is read if the newest is damaged. A save from a
## newer version of the game is never read and never written over.

const MARK := "ATUMKEEP"
# When it was saved, to the millionth of a second. Files have whole seconds.
const WHEN := "keep saved at"
const SHUT := "The last save cannot be opened. It is left as it is, and nothing is saved over it"
const NEWER := "This save belongs to a newer version of the game"
const STORAGE_BLOCKED := "This browser blocked saving"
const _WEB_PREFIX := "atum-keep:"

const _WEB_HELPER_JS := """(() => {
if (window.__atumKeep) return;
const st = { requested: 0, completed: 0, syncing: false, dirty: false, lastError: '', lastDoneMs: 0, idbOk: true };
let forceCb = null, errCb = null, hooked = false;
function hookIDB() {
  if (hooked || typeof IDBDatabase === 'undefined') return;
  hooked = true;
  const origTx = IDBDatabase.prototype.transaction;
  IDBDatabase.prototype.transaction = function(names, mode, ...rest) {
    const list = Array.isArray(names) ? names : [names];
    const isIdbfsWrite = mode === 'readwrite' && list.includes('FILE_DATA');
    let tx;
    try {
      tx = origTx.call(this, names, mode, ...rest);
    } catch (e) {
      if (isIdbfsWrite) {
        st.syncing = false;
        const msg = String(e?.name || e?.message || 'IDBTransactionFailed');
        st.lastError = msg;
        st.idbOk = false;
        if (errCb) { try { errCb(msg); } catch {} }
      }
      throw e;
    }
    try {
      if (isIdbfsWrite) {
        const gen = st.requested;
        st.syncing = true;
        tx.addEventListener('complete', () => {
          st.syncing = false;
          st.completed = Math.max(st.completed, gen);
          st.lastError = '';
          st.lastDoneMs = Date.now();
          st.idbOk = true;
          if (errCb) { try { errCb(''); } catch {} }
          if (st.requested > st.completed || st.dirty) { st.dirty = false; followUp(); }
        });
        const onFail = () => {
          st.syncing = false;
          const msg = String(tx.error?.name || tx.error?.message || 'IDBTransactionFailed');
          st.lastError = msg;
          if (msg === 'QuotaExceededError' || msg === 'SecurityError' || msg === 'InvalidStateError') st.idbOk = false;
          if (errCb) { try { errCb(msg); } catch {} }
        };
        tx.addEventListener('abort', onFail);
        tx.addEventListener('error', onFail);
      }
    } catch {}
    return tx;
  };
}
function runAtum() {
  st.syncing = true;
  const gen = st.requested;
  Promise.resolve(window.atumSyncFS()).then((err) => {
    st.syncing = false;
    if (err) {
      const msg = String(err?.name || err?.message || err);
      st.lastError = msg;
      if (msg.includes('Quota') || msg.includes('Security')) st.idbOk = false;
      if (errCb) { try { errCb(msg); } catch {} }
    } else {
      st.completed = Math.max(st.completed, gen);
      st.lastError = '';
      st.lastDoneMs = Date.now();
      st.idbOk = true;
      if (errCb) { try { errCb(''); } catch {} }
      if (st.requested > st.completed || st.dirty) { st.dirty = false; runAtum(); }
    }
  });
}
function followUp() {
  if (typeof window.atumSyncFS === 'function') runAtum();
  else if (forceCb) setTimeout(() => { try { forceCb(); } catch {} }, 0);
}
function triggerSync() {
  st.requested++;
  if (typeof window.atumSyncFS === 'function') {
    if (st.syncing) { st.dirty = true; return 'queued'; }
    runAtum();
    return 'started';
  }
  if (st.syncing) { st.dirty = true; return 'queued'; }
  if (forceCb) { try { forceCb(); } catch {} }
  return 'requested';
}
hookIDB();
try { navigator.storage?.persist?.().catch(() => {}); } catch {}
window.__atumKeep = {
  setCallbacks(f, e) { forceCb = f; errCb = e; },
  readItem(k) { try { return localStorage.getItem(k) || ''; } catch { return ''; } },
  writeItem(k, v) { try { localStorage.setItem(k, v); return true; } catch { return false; } },
  removeItem(k) { try { localStorage.removeItem(k); return true; } catch { return false; } },
  saveAndSync(k, v, persistent) {
    let lsOk = false;
    try { localStorage.setItem(k, v); lsOk = true; } catch {
      try { localStorage.removeItem(k); } catch {}
    }
    const idbOk = Boolean(persistent) && st.idbOk && !st.lastError;
    if (idbOk) triggerSync();
    return lsOk ? 1 : (idbOk ? 2 : 0);
  },
  requestSync() { return triggerSync(); },
  statusJson() {
    return JSON.stringify({
      requested: st.requested, completed: st.completed, syncing: st.syncing,
      dirty: st.dirty, synced: st.requested <= st.completed && !st.syncing && !st.dirty,
      lastError: st.lastError, lastDoneMs: st.lastDoneMs, idbOk: st.idbOk,
    });
  },
};
})()"""

var every := 12.0
## Reads a file from before the game used this: takes its path and gives a Dictionary, or null if it is no such file. What it gives counts as version 0.
var foreign := Callable()
## Numbered migration steps: target_version (int) -> Callable(data: Dictionary) -> Dictionary (or null to refuse).
var steps := {}
## Record of the last migration run on read()/all(): {from, to, applied, ok}.
var last_migration := {}
## Why the last read or write did not do what was asked, for the player to read. Empty if all is well.
var trouble := ""
var _path: String
var _version: int
var _upgrade: Callable
var _since := 0.0
# Slots with something in them that this game has not got to see, and why.
var _shut := {}
var _reconciled := {}
var _warned_blocked := false
# Optional browser-store override for headless tests; on Web, defaults to window.__atumKeep.
var _web_store: Variant = null
static var _web_helper: JavaScriptObject = null
static var _web_force_cb: Variant = null
static var _web_err_cb: Variant = null
static var _web_idb_error := ""
static var _last := 0.0


func _init(path: String, version := 1, upgrade := Callable()) -> void:
	_path = path
	_version = version
	_upgrade = upgrade
	if OS.has_feature("web"): _bridge()


## Registers a numbered migration step bringing a save into `to_version`.
## Steps run in ascending version order (`from_version < v <= version`) on a deep copy without touching the source file.
func add_step(to_version: int, fn: Callable) -> void:
	if to_version > 0 and fn.is_valid():
		steps[to_version] = fn


## Runs numbered migration steps (then any legacy `upgrade` callback) on a deep copy of `data`.
## Returns the migrated Dictionary, or `{}` with `last_migration.ok == false` if a step refuses/returns non-Dictionary.
func migrate(from_version: int, data: Dictionary) -> Dictionary:
	var out: Dictionary = data.duplicate(true)
	var applied: Array[int] = []
	if from_version < _version:
		var versions: Array[int] = []
		for k in steps:
			var v := int(k)
			if v > from_version and v <= _version:
				versions.append(v)
		versions.sort()
		for v in versions:
			var fn: Callable = steps[v]
			var next: Variant = fn.call(out) if fn.is_valid() else null
			if not next is Dictionary:
				last_migration = {"from": from_version, "to": _version, "applied": applied, "ok": false}
				return {}
			out = {}.merged(next)
			applied.append(v)
		if _upgrade.is_valid():
			var up: Variant = _upgrade.call(from_version, out)
			if not up is Dictionary:
				last_migration = {"from": from_version, "to": _version, "applied": applied, "ok": false}
				return {}
			out = {}.merged(up)
	last_migration = {"from": from_version, "to": _version, "applied": applied, "ok": true}
	return out


func file(slot: String) -> String: return "%s.%s" % [_path, slot]


func write(slot: String, data: Dictionary) -> bool:
	_reconcile(slot)
	trouble = ""
	var path := file(slot)
	# Nothing is put in the place of what this game could not read, not even once it could: whoever plays began without it. Read it first.
	if _shut.has(slot): return _fail(_shut[slot])
	for name in [path, path + ".old"]:
		var there := _look(name)
		if there.get("locked", false): return _bar(slot, SHUT)
		if there.get("version", 0) > _version: return _bar(slot, NEWER)
	_last = maxf(Time.get_unix_time_from_system(), _last + 1e-5)
	var whole := {}.merged(data)
	whole[WHEN] = _last
	var body := var_to_bytes(whole)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var out := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not out: return _fail()
	out.store_buffer(MARK.to_ascii_buffer())
	out.store_32(_version)
	out.store_buffer(_sum(body))
	out.store_buffer(body)
	out.flush()
	var fine := out.get_error() == OK
	out.close()
	if not fine or _look(path + ".tmp").get("data") == null: return _fail()
	# A damaged one is no reserve, but somebody may still get something out of it.
	if FileAccess.file_exists(path) and DirAccess.rename_absolute(path, path + (".old" if _look(path).get("data") != null else ".damaged")) != OK: return _fail()
	if DirAccess.rename_absolute(path + ".tmp", path) != OK: return _fail()
	return _mirror_web(path, "b64:" + Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(path)))


## Deletes a slot and its .old backup. On Web, records a tombstone in localStorage and flushes IDBFS so a reload cannot resurrect it.
func erase(slot: String) -> bool:
	_reconcile(slot)
	trouble = ""
	if _shut.has(slot): return _fail(_shut[slot])
	var path := file(slot)
	for name in [path, path + ".old"]:
		var there := _look(name)
		if there.get("locked", false): return _bar(slot, SHUT)
		if there.get("version", 0) > _version: return _bar(slot, NEWER)
	for name in [path, path + ".old", path + ".tmp"]:
		if FileAccess.file_exists(name) and DirAccess.remove_absolute(name) != OK:
			return _fail()
	if _store() == null and not OS.has_feature("web"): return true
	_last = maxf(Time.get_unix_time_from_system(), _last + 1e-5)
	return _mirror_web(path, "del:%.6f" % _last)


## Browser persistence status ({supported, persistent, synced, syncing, requested, completed, lastError, ...}).
func sync_status() -> Dictionary:
	var h: Variant = _store()
	if h == null:
		return {"supported": false, "persistent": OS.is_userfs_persistent() if OS.has_feature("web") else false}
	var parsed = JSON.parse_string(str(h.statusJson()))
	var out: Dictionary = parsed if parsed is Dictionary else {}
	out["supported"] = true
	out["persistent"] = OS.is_userfs_persistent() if OS.has_feature("web") else true
	return out


## The game cannot use what it has read, such as a place that is not there today. Nothing is saved over it until somebody reads it again.
func refuse(slot: String, why: String) -> void: _bar(slot, why)


func _bar(slot: String, why: String) -> bool:
	_shut[slot] = why
	return _fail(why)


func _fail(why := "Could not save") -> bool:
	trouble = why
	return false


## What was saved, or {}. `like` is what the game would save now: whatever the file lacks, or has as something else, is taken from there, so that a game which
## has learned to keep more still reads its old saves. What the file has besides is kept.
func read(slot: String, like := {}) -> Dictionary:
	_reconcile(slot)
	trouble = ""
	_shut.erase(slot)
	var path := file(slot)
	for name in [path, path + ".old"]:
		var found := _look(name)
		if found.get("version", 0) > _version:
			_bar(slot, NEWER)
			return {}
		if found.get("data") == null:
			if found.get("locked", false): _bar(slot, SHUT)
			elif FileAccess.file_exists(name) and name == path:
				trouble = "The last save was damaged"
				DirAccess.copy_absolute(name, path + ".damaged")
			continue
		# Without the types that a typed one insists on.
		var data := {}.merged(found.data)
		last_migration = {"from": found.version, "to": _version, "applied": [], "ok": true}
		if found.version < _version and (not steps.is_empty() or _upgrade.is_valid()):
			data = migrate(found.version, data)
			if not bool(last_migration.get("ok", false)):
				_bar(slot, SHUT)
				return {}
		if _odd(data, like):
			trouble = "Part of the last save could not be read"
			DirAccess.copy_absolute(name, path + ".damaged")
		return data
	return {}


# Completes `data`, and says whether anything in it was of the wrong kind.
static func _odd(data: Dictionary, like: Dictionary) -> bool:
	var odd := false
	for key in like:
		if not data.has(key): data[key] = like[key]
		elif like[key] is Dictionary and data[key] is Dictionary:
			data[key] = {}.merged(data[key])
			odd = _odd(data[key], like[key]) or odd
		elif not _same_kind(data[key], like[key]):
			data[key] = like[key]
			odd = true
	return odd


static func _same_kind(a, b) -> bool:
	if a is int and b is float: return true
	if typeof(a) != typeof(b): return false
	if a is float: return is_finite(a)
	return a.is_finite() if a is Vector2 or a is Vector3 or a is Transform3D or a is Basis or a is Quaternion else true


## All that can be read in these slots, [{"slot", "data", "file", "when"}, ...], the newest first, whether it is a slot's last one or the one before. For a game that finds out only when it tries
## whether a place is still there, and goes on with the first that will do. A failed migration of the current save bars overwriting it, just as in read().
func all(slots: Array) -> Array:
	for slot in slots: _reconcile(str(slot))
	var out := []
	for slot in slots:
		var read_current := false
		for more in ["", ".old"]:
			var found := _look(file(slot) + more)
			if found.get("version", 0) > _version or found.get("data") == null: continue
			var data := {}.merged(found.data)
			if found.version < _version and (not steps.is_empty() or _upgrade.is_valid()):
				data = migrate(found.version, data)
				if not bool(last_migration.get("ok", false)):
					if not read_current: _shut[slot] = SHUT
					continue
			read_current = true
			# Two files of one second from before the time was written down: the slot's last one is the newer.
			out.append({"slot": slot, "file": file(slot) + more, "when": found.when - (0.5 if more else 0.0) * float(found.when == floorf(found.when)),
				"version": found.version, "data": data})
	out.sort_custom(func(a, b): return a.when > b.when)
	return out


## One of `all` that the game cannot go on with, such as a trip to a place that is not there today. A copy of it stays under a name of its own, `auto.1a2b3c4d.aside`, and saving goes on.
func aside(save: Dictionary) -> bool:
	var to := "%s.%s.aside" % [file(save.slot), FileAccess.get_sha256(save.file).left(8)]
	var ok := FileAccess.file_exists(to) or DirAccess.copy_absolute(save.file, to) == OK
	if ok:
		_shut.erase(save.slot)
		trouble = ""
	return ok


func has(slot: String) -> bool:
	_reconcile(slot)
	return FileAccess.file_exists(file(slot)) or FileAccess.file_exists(file(slot) + ".old")


## Every frame. `make` is only called when it is time. False if a save was due and failed.
func tick(dt: float, make: Callable, slot := "auto") -> bool:
	_since += dt
	if _since < every: return true
	_since = 0.0
	var ok := write(slot, make.call())
	if not ok and trouble == STORAGE_BLOCKED:
		if _warned_blocked:
			trouble = ""
			return true
		_warned_blocked = true
	return ok


static func _sum(body: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	if not body.is_empty(): hash.update(body)
	return hash.finish()


## A file that Godot's own store_var wrote, for `foreign`. How long it is stands at its head, so half of one is known without a word from the engine.
static func stored_var(path: String) -> Variant:
	var from := FileAccess.open(path, FileAccess.READ)
	if from == null or from.get_length() <= 4 or from.get_32() != from.get_length() - 4: return null
	from.seek(0)
	return from.get_var(false)


## Strictly read-only import from legacy save prefixes without modifying or creating any file beside them.
## `sources`: Array of `{id, path, version?, slots?, foreign?, match?: Callable(data) -> bool, convert: Callable(data) -> Dictionary}`.
## Returns `{ok: true, source, file, when, data}` for the newest matching save, or `{}` when none matches.
static func import_legacy(sources: Array) -> Dictionary:
	var newest := {}
	for raw in sources:
		if not raw is Dictionary:
			continue
		var spath := str(raw.get("path", ""))
		var convert: Callable = raw.get("convert", Callable())
		if spath == "" or not convert.is_valid():
			continue
		var reader := new(spath, int(raw.get("version", 1)))
		var foreign_cb: Callable = raw.get("foreign", Callable())
		if foreign_cb.is_valid():
			reader.foreign = foreign_cb
		var slots: Array = raw.get("slots", ["auto", "manual"])
		var match_cb: Callable = raw.get("match", Callable())
		for row in reader.all(slots):
			if not newest.is_empty() and row.when <= newest.when: break
			if not row.get("data") is Dictionary:
				continue
			if match_cb.is_valid() and not bool(match_cb.call(row.data)):
				continue
			var converted: Variant = convert.call(row.data.duplicate(true))
			if converted is Dictionary and not converted.is_empty():
				newest = {
					"ok": true,
					"source": str(raw.get("id", spath)),
					"file": str(row.file),
					"when": float(row.when),
					"data": converted,
				}
				break
	return newest


# { version, data }, where data is null if the file is no whole save, or { locked } if it cannot be opened.
func _look(path: String) -> Dictionary:
	var from := FileAccess.open(path, FileAccess.READ)
	if not from: return {"locked": true} if FileAccess.file_exists(path) else {}
	if from.get_length() < MARK.length() + 36 or from.get_buffer(MARK.length()).get_string_from_ascii() != MARK:
		from.close()
		var before: Variant = foreign.call(path) if foreign.is_valid() else null
		return {"version": 0, "data": before, "when": float(FileAccess.get_modified_time(path))} if before is Dictionary else {}
	var out := {"version": from.get_32(), "data": null}
	var sum := from.get_buffer(32)
	var body := from.get_buffer(from.get_length() - from.get_position())
	if sum != _sum(body): return out
	# Never objects: a save is somebody else's file.
	var data = bytes_to_var(body)
	if data is Dictionary:
		var when: Variant = data.get(WHEN)
		out.when = when if when is float and is_finite(when) else float(FileAccess.get_modified_time(path))
		# Whatever is saved from now on is newer, even if the clock was wrong that day.
		_last = maxf(_last, out.when)
		data.erase(WHEN)
		out.data = data
	return out


static func _bridge() -> JavaScriptObject:
	if not OS.has_feature("web"): return null
	if _web_helper != null: return _web_helper
	JavaScriptBridge.eval(_WEB_HELPER_JS, true)
	_web_helper = JavaScriptBridge.get_interface("__atumKeep")
	if _web_helper:
		_web_force_cb = JavaScriptBridge.create_callback(func(_args): JavaScriptBridge.force_fs_sync())
		_web_err_cb = JavaScriptBridge.create_callback(func(args): _web_idb_error = str(args[0]) if args.size() > 0 else "IDBError")
		_web_helper.setCallbacks(_web_force_cb, _web_err_cb)
	return _web_helper


func _store() -> Variant:
	if _web_store != null: return _web_store
	return _bridge() if OS.has_feature("web") else null


static func _web_key(path: String) -> String:
	return _WEB_PREFIX + path


func _request_sync() -> void:
	var h: Variant = _store()
	if h != null:
		if not OS.has_feature("web") or OS.is_userfs_persistent(): h.requestSync()
	elif OS.has_feature("web") and OS.is_userfs_persistent():
		JavaScriptBridge.force_fs_sync()


func _mirror_web(path: String, value: String) -> bool:
	var h: Variant = _store()
	if h == null and not OS.has_feature("web"): return true
	var persistent := (OS.is_userfs_persistent() if OS.has_feature("web") else true) and _web_idb_error.is_empty()
	var saved := 0
	if h != null and not value.is_empty():
		saved = int(h.saveAndSync(_web_key(path), value, persistent))
	elif persistent and OS.has_feature("web"):
		JavaScriptBridge.force_fs_sync()
		saved = 2
	if saved > 0:
		_warned_blocked = false
		return true
	return _fail(STORAGE_BLOCKED)


func _reconcile(slot: String) -> void:
	if _reconciled.has(slot): return
	var h: Variant = _store()
	if h == null: return
	_reconciled[slot] = true
	var path := file(slot)
	var raw := str(h.readItem(_web_key(path)))
	if raw.is_empty(): return
	if raw.begins_with("del:"):
		_reconcile_delete(path, raw.substr(4), h)
	elif raw.begins_with("b64:"):
		_reconcile_bytes(path, raw.substr(4))


func _reconcile_delete(path: String, when_str: String, h: Variant) -> void:
	if not when_str.is_valid_float(): return
	var del_when := float(when_str)
	if not is_finite(del_when) or del_when <= 0.0: return
	_last = maxf(_last, del_when)
	var primary := _look(path)
	var backup := _look(path + ".old")
	if primary.get("locked", false) or backup.get("locked", false): return
	if primary.get("version", 0) > _version or backup.get("version", 0) > _version: return
	if primary.get("data") != null and float(primary.get("when", -INF)) > del_when:
		h.removeItem(_web_key(path))
		return
	var removed := false
	for name in [path, path + ".old"]:
		if FileAccess.file_exists(name):
			var info := primary if name == path else backup
			if info.get("data") == null or float(info.get("when", -INF)) <= del_when:
				if DirAccess.remove_absolute(name) == OK: removed = true
	if removed: _request_sync()


func _reconcile_bytes(path: String, b64: String) -> void:
	var bytes := Marshalls.base64_to_raw(b64)
	var ls_info := _inspect_bytes(bytes)
	if ls_info.is_empty(): return
	var file_info := _look(path)
	if file_info.get("locked", false): return
	if file_info.get("version", 0) > _version: return
	var ls_ver: int = int(ls_info.version)
	if ls_ver > _version:
		_install_bytes(path, bytes, file_info, ls_ver)
		return
	var ls_when: float = float(ls_info.when)
	_last = maxf(_last, ls_when)
	if file_info.get("data") != null and float(file_info.get("when", -INF)) >= ls_when:
		return
	_install_bytes(path, bytes, file_info, ls_ver)


func _install_bytes(path: String, bytes: PackedByteArray, file_info: Dictionary, expect_ver: int) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp := path + ".tmp"
	var out := FileAccess.open(tmp, FileAccess.WRITE)
	if not out: return
	out.store_buffer(bytes)
	out.flush()
	var fine := out.get_error() == OK
	out.close()
	if not fine:
		DirAccess.remove_absolute(tmp)
		return
	var check := _look(tmp)
	var valid := (int(check.get("version", 0)) == expect_ver) if expect_ver > _version else (check.get("data") != null)
	if not valid:
		DirAccess.remove_absolute(tmp)
		return
	if FileAccess.file_exists(path):
		var dest := path + (".old" if file_info.get("data") != null else ".damaged")
		if DirAccess.rename_absolute(path, dest) != OK:
			DirAccess.remove_absolute(tmp)
			return
	if DirAccess.rename_absolute(tmp, path) == OK:
		_request_sync()
	else:
		DirAccess.remove_absolute(tmp)


# Verify raw ATUMKEEP bytes in memory with the same magic, version, SHA-256 and WHEN checks as _look().
func _inspect_bytes(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < MARK.length() + 36: return {}
	if bytes.slice(0, MARK.length()).get_string_from_ascii() != MARK: return {}
	var ver: int = bytes.decode_u32(MARK.length())
	var sum := bytes.slice(MARK.length() + 4, MARK.length() + 36)
	var body := bytes.slice(MARK.length() + 36)
	if sum != _sum(body): return {}
	if ver > _version: return {"version": ver, "data": null, "when": INF}
	var data = bytes_to_var(body)
	if not data is Dictionary: return {}
	var when: Variant = data.get(WHEN)
	if not (when is float and is_finite(when)): return {}
	return {"version": ver, "data": data, "when": when}
