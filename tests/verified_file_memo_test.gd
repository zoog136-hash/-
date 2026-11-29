extends SceneTree
## A file already SHA-256 verified in this run is not hashed again while it is
## unchanged (size and modified time) and the same digest is expected; any
## change, a different digest or a forgotten entry hashes it again.
const MEMO = preload("res://scripts/resources/verified_file_memo.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("VERIFIED_FILE_MEMO_FAIL: ", label)

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _initialize() -> void:
	MEMO.clear()
	var dir: String = "user://verified_file_memo_test"
	DirAccess.make_dir_recursive_absolute(dir)
	var path: String = dir.path_join("page.png")
	_write(path, "original page bytes")
	var sha: String = FileAccess.get_sha256(path)
	check(not MEMO.known(path, sha), "an unseen file is not known")
	MEMO.remember(path, sha)
	check(MEMO.known(path, sha), "a verified unchanged file is known")
	check(not MEMO.known(path, "0".repeat(64)), "a different expected digest is not known")
	_write(path, "a different, longer page payload")
	check(not MEMO.known(path, sha), "a file whose size changed is hashed again")
	MEMO.remember(path, FileAccess.get_sha256(path))
	MEMO.forget(path)
	check(not MEMO.known(path, FileAccess.get_sha256(path)), "a forgotten file is hashed again")
	DirAccess.remove_absolute(path)
	check(not MEMO.known(path, sha), "a missing file is never known")
	var pack: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_pack.gd")
	check(pack.contains("if not VERIFIED.known(path,expected_sha):") and pack.contains("VERIFIED.forget(path)"), "the UI page reader hashes unless the same file was verified")
	print("VERIFIED_FILE_MEMO_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
