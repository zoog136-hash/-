extends SceneTree
## Build a seekable FileAccessCompressed stream one block at a time, with
## larger blocks than open_compressed(WRITE) and without its full-file buffer.
## Layout: Godot 4.7.2 FileAccessCompressed and FileAccess::_open_compressed.
const FORMAT := FileAccess.COMPRESSION_ZSTD
const BLOCK_SIZE := 64 * 1024
const MAGIC := "GCPF"
const HEADER_BYTES := 16

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		quit(2)
		return
	var jobs: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not jobs is Dictionary:
		quit(2)
		return
	for name: String in jobs:
		if not name.is_valid_identifier() or not _compact(jobs[name], args[1].path_join(name + ".bin")):
			printerr("Failed to round-trip startup bake " + name)
			quit(1)
			return
	quit()

func _compact(job: Dictionary, path: String) -> bool:
	var source := FileAccess.open(str(job.path), FileAccess.READ)
	var length := int(job.bytes)
	if source == null or source.get_length() != length or length <= 0 or length > 1536 * 1024 * 1024:
		return false
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null: return false
	# Keep the tail nonempty even when the logical length is block-aligned.
	var block := BLOCK_SIZE - 1 if length % BLOCK_SIZE == 0 else BLOCK_SIZE
	var count := length / block + 1
	var table := PackedByteArray()
	table.resize(count * 4)
	var magic := MAGIC.to_ascii_buffer()
	if not output.store_buffer(magic) or not output.store_32(FORMAT) or not output.store_32(block) \
		or not output.store_32(length) or not output.store_buffer(table):
		return false
	for index: int in range(count):
		var size := mini(block, length - index * block)
		var chunk := source.get_buffer(size)
		if chunk.size() != size: return false
		var packed := chunk.compress(FORMAT)
		if packed.is_empty() or not output.store_buffer(packed): return false
		table.encode_u32(index * 4, packed.size())
	if not output.store_buffer(magic): return false
	output.seek(HEADER_BYTES)
	if not output.store_buffer(table) or output.get_error() != OK: return false
	output.close()
	source.close()
	return _decoded_sha(path, length) == str(job.sha256)

func _decoded_sha(path: String, length: int) -> String:
	var file := FileAccess.open_compressed(path, FileAccess.READ, FORMAT)
	if file == null or file.get_length() != length: return ""
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK: return ""
	var remaining := length
	while remaining > 0:
		var size := mini(BLOCK_SIZE * 16, remaining)
		var chunk := file.get_buffer(size)
		if chunk.size() != size or hash.update(chunk) != OK: return ""
		remaining -= size
	return hash.finish().hex_encode()
