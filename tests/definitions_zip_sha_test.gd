extends SceneTree
## definitions_zip_sha.gd: readers of the original definitions archive
## (source_bank, titles, growth96, death) take its SHA-256 from the shared
## reader, which measured it when it opened that path in this process, and
## any other path is checked through verified_stamps.gd. A wrong digest, a
## missing file, another size or a reset reader are never answered from a
## remembered value.
const CHECK := preload("res://scripts/io/definitions_zip_sha.gd")
const DEFINITIONS := preload("res://scripts/resources/current523_definition_rows.gd")
const STAMPED := preload("res://scripts/io/verified_stamps.gd")
var failures: Array[String] = []
var checks := 0
var skip := ""

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("DEFINITIONS_ZIP_SHA_FAIL: ", label)
	return condition

func _initialize() -> void:
	# Pack-free: another path goes through verified_stamps.gd.
	var path := "user://definitions_zip_sha_test/other.zip"
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("definitions zip sha test")
	file = null
	OS.execute("touch", ["-d", "@1700000000", ProjectSettings.globalize_path(path)])
	var digest: String = FileAccess.get_sha256(path)
	STAMPED.forget(path)
	var hashed: int = STAMPED.hashed
	check(CHECK.matches(path, digest) and STAMPED.hashed == hashed + 1, "another path is hashed the first time")
	var skipped: int = STAMPED.skipped
	check(CHECK.matches(path, digest) and STAMPED.skipped == skipped + 1, "then its unchanged stamp is trusted")
	check(not CHECK.matches(path, "0".repeat(64)), "a wrong digest never matches")
	check(not CHECK.matches("user://definitions_zip_sha_test/missing.zip", digest), "a missing file never matches")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("definitions zip sha test, changed")
	file = null
	OS.execute("touch", ["-d", "@1700000100", ProjectSettings.globalize_path(path)])
	check(not CHECK.matches(path, digest), "a changed file is hashed again and fails")
	STAMPED.forget(path)
	STAMPED.flush()
	DirAccess.remove_absolute(path)
	var archive: String = DEFINITIONS.archive_path()
	if archive.is_empty():
		skip = "partial: needs the installed 523 definitions ZIP (" + DEFINITIONS.problem() + ")"
		return finish()
	var measured: String = FileAccess.get_sha256(archive)
	var reused: int = CHECK.shared_reused
	check(CHECK.matches(archive, DEFINITIONS.SOURCE_SHA) and CHECK.sha256(archive) == measured and CHECK.shared_reused == reused + 2, "the shared archive's measured SHA is reused")
	check(not CHECK.matches(archive, "0".repeat(64)), "the shared archive never matches another digest")
	var kept: int = DEFINITIONS._verified_bytes
	DEFINITIONS._verified_bytes = kept + 1
	check(CHECK.shared_sha256(archive).is_empty(), "another size is not answered from the shared reader")
	DEFINITIONS._verified_bytes = kept
	DEFINITIONS.reset()
	check(CHECK.shared_sha256(archive).is_empty(), "a reset reader holds no measured SHA")
	reused = CHECK.shared_reused
	check(CHECK.sha256(archive) == measured and CHECK.shared_reused == reused, "without the shared reader the bytes are hashed")
	finish()

func finish() -> void:
	var result: Dictionary = {"checks": checks, "failures": failures}
	if not skip.is_empty(): result.merge({"skipped": true, "skip_reason": skip})
	print("DEFINITIONS_ZIP_SHA_RESULT ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
