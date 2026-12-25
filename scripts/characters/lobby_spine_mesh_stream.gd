extends RefCounted
## Reads a baked lobby Spine mesh (lobby_spine_mesh_factory.gd) one frame at a
## time. The files are 20-123 MB of JSON; reading and parsing one whole needed
## about 660 MB for the 59 MB knight. Here only one frame exists as text and
## as parsed values at any time.
##
## scan() hashes the whole file and returns everything except the frames;
## each clip's "frames" is then a Frames object that parses its frames from
## the file, in file order, as the player asks for them. finish() hashes the
## second reading as well. A file that is not written in the baker's compact
## form gives {"unsupported": true} and is read whole by the factory.
const CHUNK := 1024 * 1024
const FRAME := "{\"time\":"
const LAST_FRAME_END := "}]}]}"
var path: String
var sha256: String
## Shared with the owner, who may set it while a worker is reading.
var cancel: Cancel
var _file: FileAccess
var _hash: HashingContext
var _pieces: PackedStringArray
var _next: int = 0
var _carry: String = ""
var _ascii: bool = true

class Cancel extends RefCounted:
	var requested: bool = false

class Frames extends RefCounted:
	var stream: RefCounted
	var count: int = 0
	var _at: int = 0
	func size() -> int: return count
	func is_empty() -> bool: return count == 0
	func _iter_init(_state: Array) -> bool:
		_at = 0
		return count > 0
	func _iter_next(_state: Array) -> bool:
		_at += 1
		return _at < count and not stream.cancel.requested
	func _iter_get(_state: Variant) -> Variant:
		return stream.next_frame()

func _init(file_path: String, file_sha256: String, owner_cancel: Cancel = null) -> void:
	cancel = owner_cancel if owner_cancel != null else Cancel.new()
	path = file_path
	sha256 = file_sha256

func _begin() -> bool:
	_file = FileAccess.open(path, FileAccess.READ)
	_hash = HashingContext.new()
	_hash.start(HashingContext.HASH_SHA256)
	_pieces = PackedStringArray()
	_next = 0
	_carry = ""
	return _file != null

## The text up to the next frame start; null after the last piece.
func _piece() -> Variant:
	while _next >= _pieces.size():
		if _file == null: return null
		var bytes: PackedByteArray = _file.get_buffer(CHUNK)
		if not bytes.is_empty(): _hash.update(bytes)
		var last: bool = bytes.size() < CHUNK
		var text: String = bytes.get_string_from_ascii()
		if text.to_utf8_buffer() != bytes: _ascii = false
		_pieces = (_carry + text).split(FRAME)
		_next = 0
		_carry = ""
		if last: _file = null
		else:
			# The last piece may continue in the next chunk.
			_carry = _pieces[_pieces.size() - 1]
			_pieces.resize(_pieces.size() - 1)
	_next += 1
	return _pieces[_next - 1]

func scan() -> Dictionary:
	if not _begin(): return {"ok": false, "error": "mesh_bake_file_missing"}
	var skeleton: String = str(_piece())
	var counts: Array[int] = []
	var count: int = 0
	var supported: bool = true
	while not cancel.requested:
		var piece: Variant = _piece()
		if piece == null: break
		if not supported: continue
		count += 1
		if (piece as String).ends_with("},"): continue
		var end: int = (piece as String).find(LAST_FRAME_END)
		if end < 0:
			supported = false
			continue
		skeleton += (piece as String).substr(end + 3)
		counts.append(count)
		count = 0
	if cancel.requested: return {"ok": false, "error": "mesh_bake_cancelled"}
	if _hash.finish().hex_encode() != sha256: return {"ok": false, "error": "mesh_bake_hash_mismatch"}
	if not supported or not _ascii or count != 0: return {"ok": false, "unsupported": true}
	var json := JSON.new()
	if json.parse(skeleton) != OK or not json.data is Dictionary or not json.data.get("clips") is Dictionary: return {"ok": false, "unsupported": true}
	var clips: Dictionary = json.data.clips
	if clips.size() != counts.size(): return {"ok": false, "unsupported": true}
	var index: int = 0
	for name: Variant in clips:
		if not clips[name] is Dictionary or not clips[name].get("frames") is Array or not clips[name].frames.is_empty(): return {"ok": false, "unsupported": true}
		var frames := Frames.new()
		frames.stream = self
		frames.count = counts[index]
		clips[name].frames = frames
		index += 1
	if not _begin(): return {"ok": false, "error": "mesh_bake_file_missing"}
	_piece()
	return {"ok": true, "data": json.data}

## The next frame of the second reading, or null.
func next_frame() -> Variant:
	var piece: Variant = _piece()
	if piece == null: return null
	var text: String = piece
	if text.ends_with("},"): text = text.left(-1)
	else:
		var end: int = text.find(LAST_FRAME_END)
		if end < 0: return null
		text = text.left(end + 3)
	return JSON.parse_string(FRAME + text)

## True when the frames came from the same bytes scan() checked.
func finish() -> bool:
	while not cancel.requested and _piece() != null: pass
	return not cancel.requested and _hash.finish().hex_encode() == sha256
