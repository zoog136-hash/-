extends RefCounted
## 설정 > 알림 warnings (Option_Tab_Notice: 체력 회복제 / 체력 / 무게): each row's
## slider sets the threshold, 진동 vibrates the phone, 알림음 plays the
## warning sound. A warning fires once when the value crosses its threshold
## and re-arms after it recovers (no repeats while it stays crossed), at most
## once per COOLDOWN_MSEC. Called from value changes only (no per-frame work).

const Prefs = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const COOLDOWN_MSEC: int = 10000
const VIBRATE_MSEC: int = 300

static var _armed: Dictionary = {}
static var _last_at: Dictionary = {}
## The last warning fired (tests and diagnostics).
static var last_warning: Dictionary = {}

## HP below the 체력 알림 percent.
static func hp(value: int, max_value: int, now_msec: int = -1) -> String:
	if max_value <= 0: return ""
	var limit: int = int(Prefs.warning(Prefs.WARN_HP_KEY).amount)
	return _cross(Prefs.WARN_HP_KEY, float(value) * 100.0 / float(max_value) < float(limit), "체력이 %d%% 미만입니다" % limit, now_msec)

## Carried weight above the 무게 알림 percent.
static func weight(value: int, capacity: int, now_msec: int = -1) -> String:
	if capacity <= 0: return ""
	var limit: int = int(Prefs.warning(Prefs.WARN_WEIGHT_KEY).amount)
	return _cross(Prefs.WARN_WEIGHT_KEY, float(value) * 100.0 / float(capacity) > float(limit), "무게가 %d%%를 초과했습니다" % limit, now_msec)

## HP potions left at or below the 체력 회복제 알림 count.
static func potions(left: int, now_msec: int = -1) -> String:
	var limit: int = int(Prefs.warning(Prefs.WARN_POTION_KEY).amount)
	return _cross(Prefs.WARN_POTION_KEY, left <= limit, "체력 회복제가 %d개 남았습니다" % maxi(0, left), now_msec)

static func reset() -> void:
	_armed.clear()
	_last_at.clear()
	last_warning = {}

static func _cross(key: String, crossed: bool, text: String, now_msec: int) -> String:
	if not crossed:
		_armed[key] = true
		return ""
	if not bool(_armed.get(key, true)): return ""
	var now: int = now_msec if now_msec >= 0 else Time.get_ticks_msec()
	if _last_at.has(key) and now - int(_last_at[key]) < COOLDOWN_MSEC: return ""
	_armed[key] = false
	_last_at[key] = now
	var row: Dictionary = Prefs.warning(key)
	var vibrated: bool = bool(row.vibrate) and OS.has_feature("mobile")
	if vibrated: Input.vibrate_handheld(VIBRATE_MSEC)
	last_warning = {"key": key, "text": text, "vibrate": bool(row.vibrate), "vibrated": vibrated, "sound": bool(row.sound), "at": now}
	return text
