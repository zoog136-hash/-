extends SceneTree
## combinations/source_catalog.gd from_zip() takes the definitions archive's
## SHA-256 from the shared definitions reader, which measured it when it
## opened the archive in this process, instead of hashing the 25 MB again
## (every warm launch without a private catalog). Same path and size only; an
## install (fresh) and any other path hash the bytes as before, and a reset
## reader (the next process after an install or update) measures again.
const Catalog := preload("res://scripts/combinations/source_catalog.gd")
const SHARED := preload("res://scripts/resources/current523_definition_rows.gd")
var failures: Array[String] = []
var checks := 0
var skip := ""

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("COMBINATION_ARCHIVE_SHA_FAIL: ", label)
	return condition

func _initialize() -> void:
	# Without the pack: another path is hashed here and nothing is reused.
	var other := "user://combination_archive_sha_test/other.bin"
	DirAccess.make_dir_recursive_absolute(other.get_base_dir())
	var file := FileAccess.open(other, FileAccess.WRITE)
	file.store_string("combination archive sha test")
	file = null
	var reused: int = Catalog.shared_sha_reused
	check(Catalog.archive_sha256(other) == FileAccess.get_sha256(other) and Catalog.shared_sha_reused == reused, "another path is hashed and not taken from the shared reader")
	DirAccess.remove_absolute(other)
	var path: String = SHARED.archive_path()
	if path.is_empty():
		skip = "partial: needs the installed 523 definitions ZIP (" + SHARED.problem() + ")"
		return finish()
	var measured: String = FileAccess.get_sha256(path)
	reused = Catalog.shared_sha_reused
	var reuse_started: int = Time.get_ticks_usec()
	var shared: Dictionary = Catalog.from_zip(path)
	var reuse_ms: float = (Time.get_ticks_usec() - reuse_started) / 1000.0
	check(shared.get("ok", false) and Catalog.shared_sha_reused == reused + 1, "from_zip on the shared archive reuses its measured SHA: " + str(shared.get("error", "")))
	check(str(shared.get("catalog", {}).get("source_archive_sha256", "")) == measured, "the reused SHA equals the archive's bytes")
	reused = Catalog.shared_sha_reused
	var installed: Dictionary = Catalog.from_zip(path, true)
	check(installed.get("ok", false) and Catalog.shared_sha_reused == reused, "an install hashes the file itself")
	check(installed.get("catalog") == shared.get("catalog"), "the catalog is the same either way")
	# Timing only, after the first call has loaded the shared tables.
	var times: Dictionary = {"first_ms": reuse_ms}
	for fresh: bool in [false, true, false, true]:
		var started: int = Time.get_ticks_usec()
		Catalog.from_zip(path, fresh)
		var key: String = "hashed_ms" if fresh else "reused_ms"
		times[key] = minf(float(times.get(key, INF)), (Time.get_ticks_usec() - started) / 1000.0)
	print("COMBINATION_ARCHIVE_SHA_TIMES ", JSON.stringify(times))
	# A size that does not match the measured archive is hashed again.
	var kept_bytes: int = SHARED._verified_bytes
	SHARED._verified_bytes = kept_bytes + 1
	reused = Catalog.shared_sha_reused
	check(Catalog.archive_sha256(path) == measured and Catalog.shared_sha_reused == reused, "a size other than the measured one is hashed")
	SHARED._verified_bytes = kept_bytes
	# The next process (after an install or update) measures the archive again.
	SHARED.reset()
	check(SHARED._archive == null and SHARED._verified_sha.is_empty(), "the reset reader holds no measured SHA")
	reused = Catalog.shared_sha_reused
	check(Catalog.archive_sha256(path) == measured and Catalog.shared_sha_reused == reused + 1 and SHARED._verified_sha == measured, "the reopened reader measures the archive again before it is reused")
	finish()

func finish() -> void:
	var result: Dictionary = {"checks": checks, "failures": failures}
	if not skip.is_empty(): result.merge({"skipped": true, "skip_reason": skip})
	print("COMBINATION_ARCHIVE_SHA_RESULT ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
