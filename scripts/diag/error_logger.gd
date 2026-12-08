extends Logger
## Engine and script errors of this run, kept on the device for the next
## performance report (coordinator 2026-12-08: phone 523.1380 closed mid-game;
## the error text is needed to tell a script error from a kill). Godot's own
## file log is off on mobile and would grow without limit, so only errors and
## warnings are kept here: one line each with the first script frame,
## user://error_log.txt for this run (at most MAX_BYTES, later errors are
## only counted), moved to error_log.prev.txt when the next run starts.
## Installed once per process when the game scene enters the tree
## (world.gd). Kept out of the startup-model producers' input closure
## (tools/bake_producer_impact.py): a producer input change can re-bake on the
## phone even when the bytes are equal.
## Logger callbacks can come from any thread: one mutex, no printing.
const FILE_NAME := "error_log.txt"
const PREV_NAME := "error_log.prev.txt"
const MAX_BYTES: int = 2 * 1024 * 1024
const LINE_CHARS: int = 400
const TYPES: Array[String] = ["ERROR", "WARNING", "SCRIPT ERROR", "SHADER ERROR"]

static var _installed: Logger = null
static var _dir: String = "user://"

var _mutex := Mutex.new()
var _file: FileAccess = null
var _written: int = 0
var _dropped: int = 0
var _lines: int = 0

## Rotates the previous run's file and installs the logger (once).
static func install(directory: String = "user://") -> void:
	if _installed != null: return
	_dir = directory
	var current: String = directory.path_join(FILE_NAME)
	var previous: String = directory.path_join(PREV_NAME)
	if FileAccess.file_exists(current):
		if FileAccess.file_exists(previous): DirAccess.remove_absolute(previous)
		DirAccess.rename_absolute(current, previous)
	var logger: Logger = load("res://scripts/diag/error_logger.gd").new()
	_installed = logger
	OS.add_logger(logger)

static func installed() -> bool:
	return _installed != null

## The last `count` lines the previous run kept (newest last).
static func previous_lines(count: int = 20, directory: String = "") -> Array:
	var path: String = (directory if not directory.is_empty() else _dir).path_join(PREV_NAME)
	if not FileAccess.file_exists(path): return []
	var rows: PackedStringArray = FileAccess.get_file_as_string(path).split("\n", false)
	return Array(rows.slice(maxi(0, rows.size() - count)))

func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	var where: String = "%s:%d %s" % [file, line, function]
	for backtrace: ScriptBacktrace in script_backtraces:
		if backtrace != null and backtrace.get_frame_count() > 0:
			where = "%s:%d %s" % [backtrace.get_frame_file(0), backtrace.get_frame_line(0), backtrace.get_frame_function(0)]
			break
	var kind: String = TYPES[error_type] if error_type >= 0 and error_type < TYPES.size() else "ERROR"
	var text: String = rationale if not rationale.is_empty() else code
	_write("%d %s: %s @ %s" % [Time.get_ticks_msec(), kind, text, where])

func _log_message(message: String, error: bool) -> void:
	if error: _write("%d STDERR: %s" % [Time.get_ticks_msec(), message.strip_edges()])

func _write(line: String) -> void:
	var clean: String = line.replace("\n", " ").left(LINE_CHARS)
	_mutex.lock()
	if _file == null and _written == 0 and _dropped == 0:
		_file = FileAccess.open(_dir.path_join(FILE_NAME), FileAccess.WRITE)
	var size: int = clean.to_utf8_buffer().size() + 1
	if _file == null or _written + size > MAX_BYTES:
		_dropped += 1
	else:
		_file.store_line(clean)
		_file.flush()
		_written += size
		_lines += 1
	_mutex.unlock()
