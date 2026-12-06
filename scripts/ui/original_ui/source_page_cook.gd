extends RefCounted
## Device-local cooked original UI atlas pages ("쿠킹 페이지").
##
## Opening a menu decoded its original atlas PNGs on the main thread: read,
## SHA-256 of the PNG bytes, PNG inflate/unfilter and RGBA8 conversion. The
## phone recorded ui.page_verified_decode 976 ms over 27 pages (max 91 ms,
## build 523.1238), every session, because the verification memo is
## in-process only.
##
## Integrity (docs/RESOURCE_INTEGRITY_POLICY.md, "변환 시 1회 검증 + 변환물 SHA
## 고정"): a page is cooked only from pixels source_pack.gd has just decoded
## from bytes it verified against the member's pinned SHA-256. The cooked
## file records that original SHA-256, the original file's size and
## modification time at verification, and the SHA-256 of its own payload,
## computed when it is written. It is used only when
##   - the manifest still pins the same original SHA-256 for the member,
##   - the original file still has the recorded size and time (a changed or
##     replaced original goes through the normal verify path, which fails
##     closed on a bad hash), and
##   - its payload hashes to the recorded SHA-256 (checked once per process
##     per file and stamp, verified_file_memo.gd; any mismatch deletes it).
## Anything else (absent, other FORMAT, malformed, oversized) returns null and
## the caller keeps its original read/verify/decode path unchanged.
##
## Payload: the page's RGBA8 straight-alpha pixels (exactly what the original
## path returns) Zstd-compressed, plus the "cocos_png_pma" flag of the PNG.
## Cooking runs on WorkerThreadPool tasks (compress, hash, write to a temp file
## then rename): a worker touches only its own PackedByteArray, FileAccess and
## DirAccess. Main-thread reads decompress with a known output size.
## Original-derived pixels live only in user://, never in the repository.
const VERIFIED = preload("res://scripts/resources/verified_file_memo.gd")
const MAGIC: int = 0x50555754 # "TWUP" little-endian
const VERSION: int = 1
const FORMAT_TAG: String = "twup1"
const ROOT: String = "user://original_ui_pages"
const HEADER_BYTES: int = 4 + 4 + 4 + 4 + 4 + 4 + 4 + 8 + 8 + 32 + 32
const FLAG_PMA: int = 1
const MAX_EDGE: int = 8192
const MAX_RAW_BYTES: int = 64 * 1024 * 1024
const MAX_INFLIGHT: int = 2

## false = never read or write cooked pages (the original path only).
static var enabled: bool = OS.get_environment("TWILIGHT_UI_PAGE_COOK") != "0" and not "--twilight-ui-page-cook-off" in OS.get_cmdline_user_args()
## Tests: another folder instead of ROOT.
static var root_override: String = ""
static var _tasks: Dictionary = {} # original sha -> WorkerThreadPool task id
static var counters: Dictionary = {}

static func _count(name: String) -> void:
	counters[name] = int(counters.get(name, 0)) + 1

static func folder() -> String:
	return (root_override if not root_override.is_empty() else ROOT).path_join(FORMAT_TAG)

static func _valid_sha(value: String) -> bool:
	if value.length() != 64: return false
	for character: String in value:
		if not character in "0123456789abcdef": return false
	return true

## The cooked file of one original member content, or "" for an unusable SHA.
static func path_for(original_sha: String) -> String:
	return folder().path_join(original_sha + ".twup") if _valid_sha(original_sha) else ""

static func _stamp(path: String) -> Array:
	if path.is_empty() or not FileAccess.file_exists(path): return []
	return [int(FileAccess.get_size(path)), int(FileAccess.get_modified_time(path))]

static func _sha256(bytes: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish()

## Pure: the complete cooked file for `pixels` (RGBA8, width x height).
## Worker-safe. Empty on unusable input.
static func encode(pixels: PackedByteArray, width: int, height: int, pma: bool, original_sha: String, original_stamp: Array) -> PackedByteArray:
	if not _valid_sha(original_sha) or original_stamp.size() != 2 or width <= 0 or height <= 0 or width > MAX_EDGE or height > MAX_EDGE: return PackedByteArray()
	if pixels.size() != width * height * 4 or pixels.size() > MAX_RAW_BYTES: return PackedByteArray()
	var payload: PackedByteArray = pixels.compress(FileAccess.COMPRESSION_ZSTD)
	if payload.is_empty(): return PackedByteArray()
	var out := PackedByteArray()
	out.resize(HEADER_BYTES)
	out.encode_u32(0, MAGIC)
	out.encode_u32(4, VERSION)
	out.encode_u32(8, width)
	out.encode_u32(12, height)
	out.encode_u32(16, FLAG_PMA if pma else 0)
	out.encode_u32(20, pixels.size())
	out.encode_u32(24, payload.size())
	out.encode_s64(28, int(original_stamp[0]))
	out.encode_s64(36, int(original_stamp[1]))
	var at: int = 44
	var original: PackedByteArray = original_sha.hex_decode()
	for index: int in 32: out[at + index] = original[index]
	at += 32
	var digest: PackedByteArray = _sha256(payload)
	for index: int in 32: out[at + index] = digest[index]
	out.append_array(payload)
	return out

## Worker-safe write: temp file, then rename (a torn write is never read).
static func write_file(path: String, bytes: PackedByteArray) -> bool:
	if path.is_empty() or bytes.size() <= HEADER_BYTES: return false
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var temp: String = path + ".tmp%d_%d" % [OS.get_process_id(), OS.get_thread_caller_id()]
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null: return false
	file.store_buffer(bytes)
	file.close()
	if FileAccess.get_size(temp) != bytes.size():
		DirAccess.remove_absolute(temp)
		return false
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	if DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		return false
	return true

## Worker-safe cook of one verified page (see the header for the contract).
static func cook_now(pixels: PackedByteArray, width: int, height: int, pma: bool, original_sha: String, original_stamp: Array) -> bool:
	var bytes: PackedByteArray = encode(pixels, width, height, pma, original_sha, original_stamp)
	return not bytes.is_empty() and write_file(path_for(original_sha), bytes)

## Main thread, after the original path returned `page` for bytes it verified
## as `original_sha` at `original_path`. Cooks it on a worker; never waits.
static func submit(page: Image, original_sha: String, original_path: String) -> void:
	_reap()
	if not enabled or page == null or page.is_empty() or page.get_format() != Image.FORMAT_RGBA8 or not _valid_sha(original_sha): return
	if _tasks.has(original_sha) or _tasks.size() >= MAX_INFLIGHT: return
	var stamp: Array = _stamp(original_path)
	if stamp.is_empty(): return
	var existing: String = path_for(original_sha)
	if FileAccess.file_exists(existing) and _header_matches(existing, original_sha, stamp): return
	var task: int = WorkerThreadPool.add_task(cook_now.bind(page.get_data(), page.get_width(), page.get_height(), bool(page.get_meta("cocos_png_pma", false)), original_sha, stamp), false, "Cook original UI page")
	if task >= 0:
		_tasks[original_sha] = task
		_count("submitted")

static func _reap() -> void:
	for sha: String in _tasks.keys():
		var task: int = _tasks[sha]
		if not WorkerThreadPool.is_task_completed(task): continue
		WorkerThreadPool.wait_for_task_completion(task)
		_tasks.erase(sha)

## Tests and teardown: waits for every cook in flight.
static func finish() -> void:
	for task: int in _tasks.values(): WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()

static func pending() -> int:
	_reap()
	return _tasks.size()

static func _read_header(file: FileAccess) -> Dictionary:
	if file == null or file.get_length() <= HEADER_BYTES: return {}
	var head: PackedByteArray = file.get_buffer(HEADER_BYTES)
	if head.size() != HEADER_BYTES or head.decode_u32(0) != MAGIC or head.decode_u32(4) != VERSION: return {}
	return {"width":head.decode_u32(8),"height":head.decode_u32(12),"flags":head.decode_u32(16),"raw":head.decode_u32(20),"payload":head.decode_u32(24),
		"stamp":[head.decode_s64(28),head.decode_s64(36)],"original_sha":head.slice(44,76).hex_encode(),"payload_sha":head.slice(76,108).hex_encode()}

static func _header_matches(path: String, original_sha: String, original_stamp: Array) -> bool:
	var header: Dictionary = _read_header(FileAccess.open(path, FileAccess.READ))
	return not header.is_empty() and header.original_sha == original_sha and header.stamp == original_stamp

## The cooked page of `original_sha`, or null (caller keeps its original path).
## `original_path` is the member's original file; `use_memo` false (workers)
## always hashes the payload.
static func read(original_sha: String, original_path: String, use_memo: bool = true) -> Image:
	if not enabled: return null
	var path: String = path_for(original_sha)
	if path.is_empty() or not FileAccess.file_exists(path): return null
	var original_stamp: Array = _stamp(original_path)
	if original_stamp.is_empty(): return null
	var file := FileAccess.open(path, FileAccess.READ)
	var header: Dictionary = _read_header(file)
	if header.is_empty() or header.original_sha != original_sha:
		return _reject(path, "cooked_ui_page_header", file)
	if header.stamp != original_stamp:
		# The original changed since it was verified: the normal path decides.
		_count("original_changed")
		return null
	var width: int = int(header.width)
	var height: int = int(header.height)
	var raw_size: int = int(header.raw)
	if width <= 0 or height <= 0 or width > MAX_EDGE or height > MAX_EDGE or raw_size != width * height * 4 or raw_size > MAX_RAW_BYTES \
		or int(header.payload) <= 0 or int(header.payload) != file.get_length() - HEADER_BYTES:
		return _reject(path, "cooked_ui_page_size", file)
	var payload: PackedByteArray = file.get_buffer(int(header.payload))
	file.close()
	if payload.size() != int(header.payload): return _reject(path, "cooked_ui_page_read", null)
	if not (use_memo and VERIFIED.known(path, str(header.payload_sha))):
		if _sha256(payload).hex_encode() != str(header.payload_sha):
			if use_memo: VERIFIED.forget(path)
			return _reject(path, "cooked_ui_page_sha", null)
		if use_memo: VERIFIED.remember(path, str(header.payload_sha))
	var pixels: PackedByteArray = payload.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if pixels.size() != raw_size: return _reject(path, "cooked_ui_page_decompress", null)
	var image := Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, pixels)
	if image == null or image.is_empty(): return _reject(path, "cooked_ui_page_image", null)
	image.set_meta("cocos_png_pma", (int(header.flags) & FLAG_PMA) != 0)
	_count("hit")
	return image

static func _reject(path: String, reason: String, file: FileAccess) -> Image:
	if file != null: file.close()
	DirAccess.remove_absolute(path)
	_count(reason)
	return null
