extends SceneTree
## 원본 지역 권장 설정 (source_optimization) reads its four tables from the
## pinned 25 MB original ZIP. Loading it must not re-hash those 25 MB on the
## main thread (a frame stall) when the original definitions already opened and
## verified the same file in this process; a different file of the same size
## is still hashed and refused.
##   godot --headless --path . --script res://tests/source_optimization_zip_rehash_test.gd -- --source523-pack=<root>
const RULES = preload("res://scripts/animation/source_optimization.gd")
const DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
const STAMPS = preload("res://scripts/io/verified_stamps.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SOURCE_OPTIMIZATION_ZIP_REHASH_FAIL ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var rules = RULES.new()
	# Without an original ZIP nothing loads and nothing is hashed.
	check(not bool(rules.load_zip("user://not-an-original-source.zip").ok) and rules.territories.is_empty(), "a missing ZIP is refused and installs nothing")
	var path: String = DEFINITIONS.archive_path()
	var ran: bool = not path.is_empty()
	if ran:
		STAMPS.clear()
		var hashed_before: int = STAMPS.hashed
		var started: int = Time.get_ticks_usec()
		var loaded: Dictionary = rules.load_zip(path)
		var usec: int = Time.get_ticks_usec() - started
		evidence["installed_load"] = {"ok": loaded.get("ok"), "hashed": STAMPS.hashed - hashed_before, "usec": usec}
		check(bool(loaded.get("ok", false)) and rules.territories.size() == 195 and rules.by_land.size() == 99, "the installed original ZIP loads the four source tables (%s)" % JSON.stringify(loaded))
		check(STAMPS.hashed == hashed_before, "the ZIP the definitions already verified is not hashed again (%d hashes)" % (STAMPS.hashed - hashed_before))
		# A file of the same size that is not the original is still hashed and refused.
		var fake_path: String = "user://source_optimization_fake.zip"
		var fake := FileAccess.open(fake_path, FileAccess.WRITE)
		var block := PackedByteArray(); block.resize(1 << 20)
		var left: int = RULES.ZIP_BYTES
		while left > 0:
			var size: int = mini(left, block.size())
			fake.store_buffer(block.slice(0, size))
			left -= size
		fake.close()
		var kept: String = JSON.stringify(rules.territories)
		var before_fake: int = STAMPS.hashed
		var refused: Dictionary = rules.load_zip(fake_path)
		evidence["same_size_other_file"] = {"ok": refused.get("ok"), "hashed": STAMPS.hashed - before_fake, "error": refused.get("error", "")}
		check(not bool(refused.get("ok", true)) and STAMPS.hashed == before_fake + 1, "a same-size file that is not the original is hashed and refused")
		check(JSON.stringify(rules.territories) == kept, "a refused file keeps the loaded tables")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(fake_path))
	print("SOURCE_OPTIMIZATION_ZIP_REHASH_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, ran, "installed original ZIP load")))
	quit(0 if failures.is_empty() else 1)
