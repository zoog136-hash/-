extends SceneTree
## verified_stamps.gd: a file that hashed to its pinned SHA-256 is not hashed
## again on a later run while its size and modification time are unchanged;
## a changed file, another expected digest or a file written in the current
## second is always hashed, and a mismatch is never remembered.
const STAMPED = preload("res://scripts/io/verified_stamps.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("VERIFIED_STAMPS_FAIL ", label)

func _initialize() -> void: call_deferred("run")

func _sha(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()

func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()

func _next_second() -> void:
	var start: int = int(Time.get_unix_time_from_system())
	while int(Time.get_unix_time_from_system()) <= start: await create_timer(0.1).timeout

func run() -> void:
	STAMPED.clear()
	var directory: String = "user://verified_stamps_test/%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(directory)
	var path: String = directory.path_join("pinned.bin")
	var original: PackedByteArray = "original pinned bytes".to_utf8_buffer()
	var sha: String = _sha(original)
	_write(path, original)
	# Written in this second: hashed every time, never remembered yet.
	check(STAMPED.matches(path, sha) and STAMPED.matches(path, sha) and STAMPED.hashed == 2 and STAMPED.skipped == 0, "a file from the current second is always hashed")
	await _next_second()
	check(STAMPED.matches(path, sha) and STAMPED.hashed == 3, "first check of a settled file hashes it")
	check(STAMPED.matches(path, sha) and STAMPED.hashed == 3 and STAMPED.skipped == 1, "unchanged stamp: not hashed again")
	check(not STAMPED.matches(path, "0".repeat(64)) and STAMPED.hashed == 4, "another expected digest is hashed and refused")
	check(STAMPED.matches(path, sha) and STAMPED.hashed == 5, "a refused digest drops the record; the next check hashes again")
	check(STAMPED.flush(), "record written")
	# A new process: only the file on user:// remains.
	STAMPED._entries.clear()
	STAMPED._loaded = false
	STAMPED.hashed = 0
	STAMPED.skipped = 0
	check(STAMPED.matches(path, sha) and STAMPED.hashed == 0 and STAMPED.skipped == 1, "after a restart the unchanged file is not hashed again")
	# Same size, other bytes, a later second: the stamp differs, so it is hashed.
	await _next_second()
	var changed: PackedByteArray = original.duplicate()
	changed[0] = changed[0] ^ 1
	_write(path, changed)
	await _next_second()
	check(not STAMPED.matches(path, sha) and STAMPED.hashed == 1, "changed bytes of the same size are hashed and refused")
	check(not STAMPED.matches(path, sha) and STAMPED.hashed == 2, "a refused file is never trusted from its stamp")
	_write(path, original)
	await _next_second()
	check(STAMPED.matches(path, sha) and STAMPED.hashed == 3, "restored bytes hash correctly again")
	DirAccess.remove_absolute(path)
	check(not STAMPED.matches(path, sha), "a missing file never matches")
	STAMPED.clear()
	print("VERIFIED_STAMPS_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
