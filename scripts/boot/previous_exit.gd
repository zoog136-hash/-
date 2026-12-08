extends RefCounted
## Why the previous run ended, for the performance report (phone 523.1380,
## 2026-12-08: "게임 중간에 꺼져버림"; the report only showed a recovered
## checkpoint at ~696 s with MemAvailable down to 69 MB, so a low-memory kill
## and a crash could not be told apart).
## - Android 11+ (API 30): ActivityManager.getHistoricalProcessExitReasons for
##   this package (the system's own record: LOW_MEMORY, CRASH, CRASH_NATIVE,
##   ANR, SIGNALED, USER_REQUESTED ...) with time, PSS/RSS and importance.
##   Read through the stock JavaClassWrapper/AndroidRuntime bridges (no
##   plugin), once per process at report start.
## - Every platform: the tail of the previous run's own boot/heartbeat record
##   (boot_progress.prev.log: last stages, alive heartbeats with memory and the
##   critical-effect counters, touches), ASCII only.
## - Every platform: the last ERROR_LINES engine/script errors the previous run
##   kept (error_log.gd, capped and rotated), ASCII only.
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const REASONS: Dictionary = {0:"unknown", 1:"exit_self", 2:"signaled", 3:"low_memory", 4:"crash", 5:"crash_native",
	6:"anr", 7:"initialization_failure", 8:"permission_change", 9:"excessive_resource_usage", 10:"user_requested",
	11:"user_stopped", 12:"dependency_died", 13:"other", 14:"freezer", 15:"package_state_change", 16:"package_updated"}
const IMPORTANCE: Dictionary = {100:"foreground", 125:"foreground_service", 200:"visible", 230:"perceptible",
	300:"service", 325:"top_sleeping", 350:"cant_save_state", 400:"cached", 1000:"gone"}
const MAX_REASONS: int = 3
const TAIL_LINES: int = 12
const LINE_CHARS: int = 220
const ERROR_LINES: int = 20
const ERROR_CHARS: int = 300

## The last MAX_REASONS process exits the system recorded for this app, newest
## first ([] off Android, below API 30, or when the bridge refuses).
static func android_exit_reasons(limit: int = MAX_REASONS) -> Array:
	var out: Array = []
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"): return out
	var java: Object = Engine.get_singleton("JavaClassWrapper")
	var version: Variant = java.wrap("android.os.Build$VERSION")
	if version == null or int(version.SDK_INT) < 30: return out
	var runtime: Object = Engine.get_singleton("AndroidRuntime")
	var context: Variant = runtime.getApplicationContext()
	if context == null: return out
	var manager: Variant = context.getSystemService("activity")
	if manager == null: return out
	var list: Variant = manager.getHistoricalProcessExitReasons(str(context.getPackageName()), 0, limit)
	if list == null: return out
	var count: int = int(list.size())
	for index: int in mini(count, limit):
		var info: Variant = list.get(index)
		if info == null: continue
		out.append(exit_row(int(info.getReason()), str(info.getDescription()), int(info.getTimestamp()),
			int(info.getPss()), int(info.getRss()), int(info.getImportance()), int(info.getStatus())))
	return out

## One sanitized row (also used by tests).
static func exit_row(reason: int, description: String, timestamp_ms: int, pss_kb: int, rss_kb: int, importance: int, status: int) -> Dictionary:
	return {"reason":reason, "reason_name":str(REASONS.get(reason, "other")), "description":ascii(description, 160),
		"timestamp_ms":timestamp_ms, "pss_kb":pss_kb, "rss_kb":rss_kb, "importance":importance,
		"importance_name":str(IMPORTANCE.get(importance, "other")), "status":status}

## The last TAIL_LINES lines of the previous run's boot/heartbeat record.
static func previous_log_tail(path: String = "", lines: int = TAIL_LINES) -> Array:
	var file_path: String = path if not path.is_empty() else BOOT_LOG.previous_path()
	if not FileAccess.file_exists(file_path): return []
	var text: String = FileAccess.get_file_as_string(file_path)
	var rows: PackedStringArray = text.split("\n", false)
	var out: Array = []
	for line: String in rows.slice(maxi(0, rows.size() - lines)):
		out.append(ascii(line, LINE_CHARS))
	return out

## Everything the report needs about the previous run, gathered once.
static func collect() -> Dictionary:
	return {"android_exits":android_exit_reasons(), "previous_log_tail":previous_log_tail(),
		"previous_unfinished":ascii(BOOT_LOG.previous_unfinished(), 48), "errors":previous_errors()}

## The last ERROR_LINES errors/warnings the previous run kept (error_logger.gd):
## engine and script error text with its first script frame, ASCII only.
static func previous_errors(directory: String = "") -> Array:
	var out: Array = []
	for line: Variant in load("res://scripts/diag/error_logger.gd").previous_lines(ERROR_LINES, directory):
		out.append(ascii(line, ERROR_CHARS))
	return out

## Printable ASCII only (other characters become '?'), at most `limit` long.
static func ascii(value: Variant, limit: int) -> String:
	if not value is String: return ""
	var out: String = ""
	for i: int in range(mini((value as String).length(), limit)):
		var code: int = (value as String).unicode_at(i)
		out += char(code) if code >= 32 and code < 127 else "?"
	return out
