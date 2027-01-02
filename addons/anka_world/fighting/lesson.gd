extends RefCounted
## Data-driven sparring & move-teaching drill over Host.
## Generalized from Novino feat/living-town-7 (402b32f) game/place/lesson.gd.
## Drives one sparring partner without dealing damage and tracks timed slips,
## deflections, blocks, grabs, disarms, or specific target forms.

signal cue(kind: String, info: Dictionary)
signal progress(passed: int, required: int)
signal completed(won: bool)

const FLAT := Vector3(1, 0, 1)

var host
var spec := {}
var partner: Node3D
var active := false
var passed := 0
var required := 1
var _next_at := 0.0
var _contact_at := INF
var _swung := false
var _current_clip := ""
var _current_red := false
var _history_start := 0
var _prev_ai := true
var _prev_sparring := false


func start(owner_host, config: Dictionary) -> bool:
	stop(false)
	host = owner_host
	spec = config.duplicate(true)
	partner = spec.get("partner")
	if not is_instance_valid(partner) and host.rivals.size() > 0:
		partner = host.rivals[0]
	if not is_instance_valid(partner):
		return false
	required = maxi(1, int(spec.get("required", 1)))
	passed = 0
	_prev_ai = host.ai
	_prev_sparring = host.sparring
	host.ai = false
	host.sparring = bool(spec.get("sparring", true))
	if spec.has("style"):
		host.set_style(str(spec.style))
	if spec.has("teach") and spec.teach is Array:
		for id in spec.teach:
			host.learn(str(id))
	_history_start = host.history.size()
	_next_at = host.now() + float(spec.get("lead_in_s", 0.5))
	_contact_at = INF
	_swung = false
	active = true
	return true


func stop(emit_done := false, won := false) -> void:
	if not active: return
	active = false
	if is_instance_valid(host):
		host.ai = _prev_ai
		host.sparring = _prev_sparring
		host.fight.cancel_threat()
	if emit_done:
		completed.emit(won)


func step(dt: float) -> void:
	if not active or not is_instance_valid(host) or not is_instance_valid(partner):
		stop(true, false)
		return
	if host.is_screen_open(): return
	var kind := str(spec.get("kind", "form"))
	if bool(spec.get("fill_flow", false)):
		host.fight.combo.flow = host.fight.FULL
		host.fight.combo.last = host.now()
	match kind:
		"form":
			_check_form()
			if bool(spec.get("needs_threat", false)):
				_step_telegraph(dt, false)
		"slip":
			_step_telegraph(dt, true)
		"counter":
			_step_telegraph(dt, false)
		"mixed":
			_step_telegraph(dt, passed % 2 == 0)
		"grab":
			if host.grab.holding(host.player) and host.grab.held == partner:
				_credit({"kind": "grab"})
		"disarm":
			if host.fighter_prop(partner) == null and host.history.size() > _history_start:
				_credit({"kind": "disarm"})


func _check_form() -> void:
	var target_form := str(spec.get("target_form", ""))
	if target_form == "": return
	while _history_start < host.history.size():
		var row: Dictionary = host.history[_history_start]
		_history_start += 1
		if str(row.get("form", "")) == target_form and row.get("by") == host.player:
			_credit(row)
			if not active: return


func _step_telegraph(dt: float, red: bool) -> void:
	var now: float = host.now()
	if not is_finite(_contact_at):
		if now < _next_at or not host.eligible(partner): return
		var delta: Vector3 = (host.player.global_position - partner.global_position) * FLAT
		host.face_towards(partner, host.player.global_position)
		if delta.length() > 1.55:
			host.walk(partner, delta.normalized() * 3.0, dt)
			return
		var windup := float(spec.get("windup_s", 0.85))
		var clips: Array = spec.get("attack_clips", ["cross" if red else "jab"])
		_current_clip = str(clips[passed % clips.size()])
		_current_red = red
		_contact_at = now + windup
		_swung = false
		host.fight.warn(partner, _current_clip, windup, red)
		cue.emit("red" if red else "counter", {"clip": _current_clip, "windup": windup})
		return
	if not _swung and now >= _contact_at - float(host.book.contact.get(_current_clip, 0.2)):
		_swung = true
		partner.act(_current_clip)
	if now < _contact_at: return
	var success: bool = host.fight.reply_active() if _current_red else (not host.fight.threat_active())
	_contact_at = INF
	_next_at = now + float(spec.get("pause_s", 1.3))
	host.fight.cancel_threat()
	if success:
		cue.emit("good", {"passed": passed + 1, "required": required})
		_credit({"clip": _current_clip, "red": _current_red})
	else:
		cue.emit("miss", {"passed": passed, "required": required})


func _credit(info: Dictionary) -> void:
	passed += 1
	progress.emit(passed, required)
	if passed >= required:
		stop(true, true)
