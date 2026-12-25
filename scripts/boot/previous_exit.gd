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
const LINE_CHARS: int = 320
## The fields of a boot/heartbeat line that the report keeps first: a cut
## line kept the static and engine counters and lost the process memory
## (vmhwm/vmrss/memavailable are appended last by boot_progress_log).
const KEY_FIELDS: Array[String] = ["seq", "t", "ev", "stage", "cur", "vmhwm_kb", "vmrss_kb", "rssanon_kb", "memavailable_kb", "available_kb", "run"]
const ERROR_LINES: int = 20
const ERROR_CHARS: int = 300

## The last MAX_REASONS process exits the system recorded for this app, newest
## first ([] off Android, below API 30, or when the bridge refuses).
## Why the last android_exit_reasons() call returned what it did (phone
## 523.1433 reported an empty list with no way to tell an old Android from a
## refused bridge): not_android, no_bridge, no_build_version, sdk_<n> (below
## API 30), no_context, no_activity_manager, no_list, limit_0,
## array_unavailable, partial, or ok_<count>.
static var last_android_status: String = ""
static var last_android_counts: Dictionary = {}

static func android_exit_reasons(limit: int = MAX_REASONS) -> Array:
	last_android_counts = {}
	var out: Array = []
	if not OS.has_feature("android"):
		last_android_status = "not_android"; return out
	if limit <= 0:
		last_android_status = "limit_0"; return out
	if not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):
		last_android_status = "no_bridge"; return out
	var java: Object = Engine.get_singleton("JavaClassWrapper")
	var version: Variant = java.wrap("android.os.Build$VERSION")
	if version == null:
		last_android_status = "no_build_version"; return out
	if int(version.SDK_INT) < 30:
		last_android_status = "sdk_%d" % int(version.SDK_INT); return out
	var runtime: Object = Engine.get_singleton("AndroidRuntime")
	var context: Variant = runtime.getApplicationContext()
	if context == null:
		last_android_status = "no_context"; return out
	var manager: Variant = context.getSystemService("activity")
	if manager == null:
		last_android_status = "no_activity_manager"; return out
	var list: Variant = manager.getHistoricalProcessExitReasons(str(context.getPackageName()), 0, limit)
	if list == null:
		last_android_status = "no_list"; return out
	return _rows_from_list(list, limit)

## JavaObject resolves Godot's Object.get before Java's List.get in a release
## template. The zero-argument toArray returns a Godot Array of wrapped items.
static func _rows_from_list(list: Variant, limit: int) -> Array:
	var returned: int = int(list.size())
	var items: Variant = list.toArray()
	var rows: Array = []
	last_android_counts = {"returned":returned, "converted":0}
	if not items is Array:
		last_android_status = "array_unavailable"
		return rows
	last_android_counts.array_size = items.size()
	for info: Variant in items.slice(0, maxi(0, limit)):
		if not info is Object: continue
		var reason: Variant = info.getReason()
		var stamp: Variant = info.getTimestamp()
		if not reason is int or not stamp is int: continue
		var row := exit_row(reason, info.getDescription(), stamp,
			int(info.getPss()), int(info.getRss()), int(info.getImportance()), int(info.getStatus()))
		row["pid"] = int(info.getPid())
		var process: Variant = info.getProcessName()
		if process is String and process.length() <= 48:
			row["process_name"] = process
		rows.append(row)
	last_android_counts.converted = rows.size()
	last_android_status = "ok_%d" % returned if items.size() == returned and rows.size() == mini(returned, maxi(0, limit)) else "partial"
	return rows

## One sanitized row (also used by tests).
static func exit_row(reason: int, description: Variant, timestamp_ms: int, pss_kb: int, rss_kb: int, importance: int, status: int) -> Dictionary:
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
		out.append(ascii(key_fields_first(line), LINE_CHARS))
	return out

## One boot/heartbeat line with KEY_FIELDS first (in that order), then the
## other fields as written. The disk writer starts at run=, stdout adds a
## BOOT_PROGRESS prefix. Keep the run identity for timestamp/PID correlation.
static func key_fields_first(line: String) -> String:
	if not line.begins_with("run=") and not line.begins_with("BOOT_PROGRESS "): return line
	var first: Dictionary = {}
	var rest: PackedStringArray = []
	for token: String in line.split(" ", false):
		if token == "BOOT_PROGRESS": continue
		var key: String = token.get_slice("=", 0)
		if token.ends_with("_kb=-1"): continue
		if key in KEY_FIELDS and not first.has(key): first[key] = token
		else: rest.append(token)
	var ordered: PackedStringArray = []
	for key: String in KEY_FIELDS:
		if first.has(key): ordered.append(first[key])
	ordered.append_array(rest)
	return " ".join(ordered)

## Everything the report needs about the previous run, gathered once.
static func collect() -> Dictionary:
	var rows := android_exit_reasons()
	var result := {"android_exits":rows, "android_exits_status":last_android_status, "previous_log_tail":previous_log_tail(),
		"previous_unfinished":ascii(BOOT_LOG.previous_unfinished(), 48), "errors":previous_errors(),
		"errors_run":load("res://scripts/diag/error_logger.gd").previous_run()}
	if not last_android_counts.is_empty(): result["android_exits_counts"] = last_android_counts.duplicate()
	return result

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
