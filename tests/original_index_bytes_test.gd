extends SceneTree
## The index of the original tables is kept as bytes: every entry a caller gets
## is the parsed one, with the same types and key order, and is the caller's own.
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const SOURCE = preload("res://scripts/unconfirmed523/source523.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, text: String) -> void:
	checks += 1
	if ok: return
	failures.append(text)
	print("ORIGINAL_INDEX_BYTES_FAIL: ", text)

func _initialize() -> void:
	# Without the archive both forms answer with an empty Dictionary.
	check(DEF.table_metadata("no such table").is_empty() and DEF.table_metadata("").is_empty(), "no entry, no metadata")
	var entry: Dictionary = {"version": 523.0, "path": "content/Made.json", "fields": ["ID", "Name"], "utf8_bom": false, "row_count": 3.0}
	check(var_to_bytes(bytes_to_var(var_to_bytes(entry))) == var_to_bytes(entry), "an entry keeps its types and order")
	var result: Dictionary = {"checks": checks, "failures": failures}
	var present: bool = PRESENCE.definitions()
	if present: original()
	result.checks = checks
	result = PRESENCE.partial(result, present, "the original index")
	print("ORIGINAL_INDEX_BYTES_RESULT ", JSON.stringify(result))
	quit(mini(failures.size(), 1))

func original() -> void:
	var zip := ZIPReader.new()
	check(zip.open(ProjectSettings.globalize_path(DEF.archive_path())) == OK, "the archive opens")
	var index: Array = JSON.parse_string(zip.read_file("index.json").get_string_from_utf8())
	zip.close()
	var wrong: Array = []
	var source: RefCounted = SOURCE.new()
	check(source.load_zip(DEF.archive_path()).get("ok", false), "the second reader opens: " + str(source.last_error))
	for entry: Dictionary in index:
		var table: String = str(entry.path).trim_prefix("content/").trim_suffix(".json")
		var got: Dictionary = DEF.table_metadata(table)
		if table in DEF.EXCLUDED_TABLES:
			if not got.is_empty(): wrong.append(table)
		elif var_to_bytes(got) != var_to_bytes(entry): wrong.append(table)
		var kept: Dictionary = source._metadata.get(table, {})
		for field: String in ["bytes", "sha256", "row_count"]:
			if typeof(kept.get(field)) != typeof(entry.get(field)) or kept.get(field) != entry.get(field): wrong.append(table + ":" + field)
	check(wrong.is_empty() and index.size() > 1000, "all %d entries are the same: %s" % [index.size(), wrong.slice(0, 5)])
	var first: Dictionary = DEF.table_metadata("Bonus")
	first.clear()
	check(not DEF.table_metadata("Bonus").is_empty(), "a caller's copy is its own")
