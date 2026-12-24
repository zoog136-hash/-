extends RefCounted
## The 13 classes' original sentences (Class.SummaryDescID in DescData_Korean).
## The ordinary lookup, current523_definition_rows.gd row(), first checks the
## 87 MB stored form of that 298,319-row table, or builds it on a new phone,
## on the main thread. Here a worker unpacks the table's original member (55 MB)
## once in small pieces, checks the whole of it against its pinned SHA-256 and
## keeps only the bytes of these 13 rows. ZIPReader cannot do that: it returns
## a member in one array, more than half of what a full phone had left.
const DEFINITIONS := preload("res://scripts/resources/current523_definition_rows.gd")
const MEMBER := "content/DescData_Korean.json"
const SHA := "af6a4bb11358bfeb2adeed63f27ec7f353770a07f36474481cec87ce0a2bfb9c"
const BYTES := 55498936
## Byte positions only, [start, end] of one row each; the ID and the sentence
## are read from the installed archive. Regenerate with
## tools/build_current523_boot_row_spans.py <ZIP> --class-sentences.
const SPANS := [2043051,2043164,2043238,2043354,2043457,2043550,2043653,2043756,2276597,2276704,2302308,2302402,2302470,2302584,
	3058643,3058749,5184248,5184350,7269952,7270058,14538962,14539063,21197082,21197199,33842896,33842994]
const PACKED_PIECE := 16 * 1024
## StreamPeerGZIP's own buffer; it must hold a whole piece.
const STREAM_BUFFER := 64 * 1024

## SummaryDescID -> sentence, once read.
var sentences: Dictionary = {}
var _task: int = -1
var _found: Dictionary = {}
var _problem: String = ""
## Bytes per unpacked piece (tests choose where the borders fall).
var _piece: int = 32 * 1024
## Unpacked bytes so far.
var _at: int = 0
var _cancelled: bool = false

## Starts the read unless it was done or is running. A failed one
## is tried again when the creation opens next.
func start() -> void:
	if _task >= 0 or not sentences.is_empty(): return
	var path: String = DEFINITIONS.archive_path()
	if path.is_empty(): return
	_cancelled = false
	_task = WorkerThreadPool.add_task(_read.bind(path), true, "lobby class sentences")

func reading() -> bool:
	return _task >= 0

## True once, when the read has ended.
func finished() -> bool:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task): return false
	_join()
	sentences = _found
	if not _problem.is_empty(): print("LOBBY_CLASS_SENTENCES unavailable ", _problem)
	return true

## Stops a running read, which looks at this after every piece, and waits for
## its worker; the owner calls it before letting go.
func close() -> void:
	_cancelled = true
	_join()

func _join() -> void:
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1

func _read(path: String) -> void:
	_found = {}
	_at = 0
	var rows: Array[PackedByteArray] = []
	_problem = _unpack(path, rows)
	if not _problem.is_empty(): return
	var found: Dictionary = {}
	for bytes: PackedByteArray in rows:
		var row: Variant = JSON.parse_string(bytes.get_string_from_utf8())
		if not row is Dictionary or not row.get("ID") is float or not row.get("Description") is String:
			_problem = "row_differs"
			return
		found[int(row.ID)] = str(row.Description).strip_edges()
	_found = found

## Fills `rows` with the bytes of SPANS; "" only when the whole member passed.
func _unpack(path: String, rows: Array[PackedByteArray]) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return "archive_unreadable"
	var left: int = _seek_member(file)
	if left <= 0: return "member_missing"
	rows.resize(SPANS.size() / 2)
	var stream := StreamPeerGZIP.new()
	var digest := HashingContext.new()
	# A ZIP member is bare deflate data; the stream wants zlib's two bytes first.
	# zlib's trailing checksum is never given to it: the SHA-256 decides.
	if stream.start_decompression(true, STREAM_BUFFER) != OK or stream.put_partial_data(PackedByteArray([0x78, 0x9C]))[0] != OK or digest.start(HashingContext.HASH_SHA256) != OK: return "stream_unavailable"
	while left > 0:
		var packed: PackedByteArray = file.get_buffer(mini(PACKED_PIECE, left))
		if packed.is_empty(): return "archive_truncated"
		left -= packed.size()
		while not packed.is_empty():
			if _cancelled: return "cancelled"
			var put: Array = stream.put_partial_data(packed)
			if put[0] != OK: return "member_damaged"
			# A stream that has ended takes nothing more and still answers OK.
			if put[1] == 0 and stream.get_available_bytes() < _piece: return "member_damaged"
			packed = packed.slice(put[1])
			while stream.get_available_bytes() >= _piece or (left == 0 and packed.is_empty() and stream.get_available_bytes() > 0):
				var got: Array = stream.get_partial_data(mini(_piece, stream.get_available_bytes()))
				if got[0] != OK or _at + got[1].size() > BYTES: return "table_differs"
				digest.update(got[1])
				_keep(got[1], _at, rows)
				_at += got[1].size()
	return "" if _at == BYTES and digest.finish().hex_encode() == SHA else "table_differs"

## Appends what `piece`, which starts at byte `at` of the member, holds of each row.
static func _keep(piece: PackedByteArray, at: int, rows: Array[PackedByteArray]) -> void:
	for index: int in rows.size():
		var from: int = maxi(SPANS[index * 2] - at, 0)
		var to: int = mini(SPANS[index * 2 + 1] - at, piece.size())
		if from < to: rows[index].append_array(piece.slice(from, to))

## Puts `file` at MEMBER's compressed data and returns its length, 0 when the
## archive has no such deflated member of BYTES bytes.
static func _seek_member(file: FileAccess) -> int:
	var length: int = file.get_length()
	var tail_at: int = maxi(length - 65557, 0)
	file.seek(tail_at)
	var tail: PackedByteArray = file.get_buffer(length - tail_at)
	var end: int = tail.size() - 22
	while end >= 0 and tail.decode_u32(end) != 0x06054b50: end -= 1
	if end < 0: return 0
	var size: int = tail.decode_u32(end + 12)
	var start: int = tail.decode_u32(end + 16)
	if start + size > tail_at + end: return 0
	file.seek(start)
	var directory: PackedByteArray = file.get_buffer(size)
	var name: PackedByteArray = MEMBER.to_utf8_buffer()
	var at: int = 0
	while at + 46 <= directory.size() and directory.decode_u32(at) == 0x02014b50:
		var name_size: int = directory.decode_u16(at + 28)
		if directory.slice(at + 46, at + 46 + name_size) == name:
			if directory.decode_u16(at + 10) != 8 or directory.decode_u32(at + 24) != BYTES: return 0
			var packed: int = directory.decode_u32(at + 20)
			var header: int = directory.decode_u32(at + 42)
			file.seek(header)
			if file.get_32() != 0x04034b50: return 0
			file.seek(header + 26)
			var data: int = header + 30 + file.get_16()
			data += file.get_16()
			if data + packed > start: return 0
			file.seek(data)
			return packed
		at += 46 + name_size + directory.decode_u16(at + 30) + directory.decode_u16(at + 32)
	return 0
