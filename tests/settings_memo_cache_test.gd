extends SceneTree
## Land-entry reads of saved selections: an unchanged file is parsed once per
## process (scripts/io/file_stamp.gd); a changed one, or one modified in the
## current second, is read again.
const STAMP = preload("res://scripts/io/file_stamp.gd")
const BANK = preload("res://scripts/resources/current523_source_bank.gd")
const DEFINITIONS = preload("res://scripts/maps/current523_source_definition_preferences.gd")
var checks: int = 0
var failures: Array[String] = []

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label)

func _initialize() -> void:
	var probe: String = "user://settings_memo_probe.txt"
	_write(probe, "a")
	check(STAMP.of(probe).is_empty(), "a file modified in the current second has no stamp")
	check(STAMP.of("user://settings_memo_missing.txt").is_empty(), "a missing file has no stamp")
	OS.delay_msec(1100)
	var stamp: Array = STAMP.of(probe)
	check(stamp.size() == 2 and int(stamp[0]) == 1, "a settled file is stamped by size and time")
	check(STAMP.of(probe) == stamp, "the stamp is stable while the file is unchanged")

	# Source bank selection: parsed once, re-read after any change.
	var bank: Dictionary = {"schema":1,"enabled":true,"source_snapshot":"patch523","tables_zip":"/t/a.zip","manifest_path":"/b/manifest.json","manifest_sha256":"ab".repeat(32)}
	_write(BANK.SETTINGS, JSON.stringify(bank))
	check(BANK.options().get("options",{}).get("tables_zip") == "/t/a.zip", "the saved bank selection is read")
	bank.tables_zip = "/t/b.zip"
	_write(BANK.SETTINGS, JSON.stringify(bank))
	check(BANK.options().get("options",{}).get("tables_zip") == "/t/b.zip", "a rewrite in the same second is read again")
	OS.delay_msec(1100)
	var first: Dictionary = BANK.options()
	check(first.get("options",{}).get("tables_zip") == "/t/b.zip" and BANK._settings_stamp == STAMP.of(BANK.SETTINGS), "a settled selection is cached with its stamp")
	first.options.tables_zip = "/changed/by/caller.zip"
	check(BANK.options().options.tables_zip == "/t/b.zip", "callers get copies, never the cached value")
	BANK._settings_value = {"schema":1,"enabled":false}
	check(BANK.options().get("reason", BANK.options().get("error","")) != "" and not BANK.options().get("ok", true), "an unchanged stamp serves the cached value without reading")
	bank.tables_zip = "/t/c.zip.long"
	_write(BANK.SETTINGS, JSON.stringify(bank))
	check(BANK.options().get("options",{}).get("tables_zip") == "/t/c.zip.long", "a changed file is read again")
	DirAccess.remove_absolute(BANK.SETTINGS)
	check(not BANK.options().get("ok", true) and BANK.options().get("enabled", true) == false, "a removed selection disables the bank")

	# Source definition selection: write() then read() always agree.
	check(DEFINITIONS.write("/defs/one", DEFINITIONS.PIN) == OK and DEFINITIONS.read().get("directory") == "/defs/one", "the saved definitions folder is read")
	check(DEFINITIONS.write("/defs/two", DEFINITIONS.PIN) == OK and DEFINITIONS.read().get("directory") == "/defs/two", "a rewrite in the same second is read again")
	OS.delay_msec(1100)
	var read: Dictionary = DEFINITIONS.read()
	check(read.get("directory") == "/defs/two" and DEFINITIONS._stamp == STAMP.of(DEFINITIONS.PATH), "a settled definitions selection is cached")
	read.directory = "/mutated"
	check(DEFINITIONS.read().get("directory") == "/defs/two", "definition callers get copies")
	check(DEFINITIONS.disable() == OK and DEFINITIONS.read().get("configured") == false, "disabling is read at once")
	DirAccess.remove_absolute(DEFINITIONS.PATH)
	DirAccess.remove_absolute(probe)
	print("SETTINGS_MEMO_CACHE_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
