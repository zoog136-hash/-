extends RefCounted
## The 13 classes' original sentences (Class.SummaryDescID in DescData_Korean).
## The ordinary lookup, current523_definition_rows.gd row(), first checks the
## 87 MB stored form of that 298,319-row table, or builds it on a new phone,
## on the main thread. Here a worker reads the table's original member once,
## checks it against its pinned SHA-256 and parses only these 13 rows; the
## 55 MB are released again when it ends and only the sentences are kept.
const DEFINITIONS := preload("res://scripts/resources/current523_definition_rows.gd")
const FACTORY := preload("res://scripts/characters/lobby_spine_mesh_factory.gd")
const MEMBER := "content/DescData_Korean.json"
const SHA := "af6a4bb11358bfeb2adeed63f27ec7f353770a07f36474481cec87ce0a2bfb9c"
const BYTES := 55498936
## Byte positions only, [start, end] of one row each; the ID and the sentence
## are read from the installed archive. Regenerate with
## tools/build_current523_boot_row_spans.py <ZIP> --class-sentences.
const SPANS := [2043051,2043164,2043238,2043354,2043457,2043550,2043653,2043756,2276597,2276704,2302308,2302402,2302470,2302584,
	3058643,3058749,5184248,5184350,7269952,7270058,14538962,14539063,21197082,21197199,33842896,33842994]

## SummaryDescID -> sentence, once read.
var sentences: Dictionary = {}
var _task: int = -1
var _found: Dictionary = {}
var _problem: String = ""

## Starts the read unless it was done or is running. A failed one (too little
## memory at that moment) is tried again when the creation opens next.
func start() -> void:
	if _task >= 0 or not sentences.is_empty(): return
	var path: String = DEFINITIONS.archive_path()
	if path.is_empty(): return
	_task = WorkerThreadPool.add_task(_read.bind(path), true, "lobby class sentences")

func reading() -> bool:
	return _task >= 0

## True once, when the read has ended.
func finished() -> bool:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task): return false
	close()
	sentences = _found
	if not _problem.is_empty(): print("LOBBY_CLASS_SENTENCES unavailable ", _problem)
	return true

## Waits for the worker; its owner calls it before letting go.
func close() -> void:
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1

func _read(path: String) -> void:
	_found = {}
	var available: int = FACTORY.available_bytes()
	if available >= 0 and available < BYTES + FACTORY.RESERVE_BYTES:
		_problem = "low_memory available_mb_%d" % (available / 1048576)
		return
	var archive := ZIPReader.new()
	if archive.open(path) != OK:
		_problem = "archive_unreadable"
		return
	var bytes: PackedByteArray = archive.read_file(MEMBER) if archive.file_exists(MEMBER) else PackedByteArray()
	archive.close()
	_problem = "table_differs"
	if bytes.size() != BYTES: return
	var digest := HashingContext.new()
	if digest.start(HashingContext.HASH_SHA256) != OK or digest.update(bytes) != OK or digest.finish().hex_encode() != SHA: return
	var found: Dictionary = {}
	for index: int in range(0, SPANS.size(), 2):
		var row: Variant = JSON.parse_string(bytes.slice(SPANS[index], SPANS[index + 1]).get_string_from_utf8())
		if not row is Dictionary or not row.get("ID") is float or not row.get("Description") is String: return
		found[int(row.ID)] = str(row.Description).strip_edges()
	_found = found
	_problem = ""
