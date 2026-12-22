extends SceneTree
## Same-process reuse of the loading screen's table check (loading_tables_memo.gd).
## The second pass of a process reuses a table's first-pass result only while
## nothing it depends on changed; each case below changes one thing between
## the passes and requires that table to be checked in full again, with the
## same result DEFINITIONS.stored_current() gives:
## - its data or metadata file is missing;
## - its data file's size changed (mtime restored);
## - its data file's mtime changed (same bytes);
## - the definitions ZIP was replaced (same path, new mtime) or moved;
## - this process rewrote the bake between the passes (a real write), and a
##   failed rewrite that leaves the files exactly as they were (only the
##   write counter tells);
## - an mtime reads 0.
## Tables missing in the first pass are never reused.
const LOADER := preload("res://scripts/boot/loading_screen.gd")
const DEFINITIONS := preload("res://scripts/resources/current523_definition_rows.gd")
const BAKE := preload("res://scripts/resources/current523_bake_cache.gd")
const BOOT_LOG := preload("res://scripts/boot/boot_progress_log.gd")
const MEMO := preload("res://scripts/boot/loading_tables_memo.gd")
const USED: PackedStringArray = ["ItemClass", "Bonus", "BonusType", "Unit", "SpellClass", "BuffCard", "NpcClass", "BuffClass", "Reward", "ItemCategory", "Grade", "Currency"]
var failures: Array[String] = []
var checks := 0
var screen: Control
const COPY := "user://loading_tables_memo_test/source.zip"
const MOVED := "user://loading_tables_memo_test/moved.zip"
var _env_had: bool = false
var _skip: String = ""
var _env_was: String = ""

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("LOADING_TABLES_MEMO_FAIL: ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func _pass() -> Dictionary:
	var missing: PackedStringArray = screen._tables_to_prepare()
	var passes: Array = BOOT_LOG.summary().get("tables_check", [])
	var row: Dictionary = passes[passes.size() - 1] if not passes.is_empty() else {}
	return {"missing": missing, "row": row}

func _touch(path: String, args: PackedStringArray) -> bool:
	var argv: PackedStringArray = args.duplicate()
	argv.append(ProjectSettings.globalize_path(path))
	return OS.execute("touch", argv) == 0

## stored_current() as it is today, and the memo's answer, for one table.
func _both(table: String) -> Array:
	MEMO.begin_pass()
	var memo: Dictionary = MEMO.check(table)
	return [DEFINITIONS.stored_current(table), memo.stored, memo.reused]

func run() -> void:
	BOOT_LOG._cap = maxi(BOOT_LOG._cap, 16777216)
	screen = LOADER.new()
	_env_had = OS.has_environment("TWILIGHT_PATCH523_CONTENT")
	_env_was = OS.get_environment("TWILIGHT_PATCH523_CONTENT")
	_pack_free()
	if not DEFINITIONS._open():
		# Without the installed original definitions only the parts above run:
		# reported as skipped (tools/ci_source523_pack_checks.json runs it all).
		_skip = "partial: needs the installed 523 definitions ZIP (" + DEFINITIONS._problem + ")"
		return finish()
	# The ZIP cases change its mtime and path: use this profile's own copy.
	DirAccess.make_dir_recursive_absolute(COPY.get_base_dir())
	if not check(DirAccess.copy_absolute(DEFINITIONS._archive_path, COPY) == OK, "copied the ZIP"): return finish()
	OS.set_environment("TWILIGHT_PATCH523_CONTENT", ProjectSettings.globalize_path(COPY))
	if not check(DEFINITIONS._open() and DEFINITIONS._archive_path == ProjectSettings.globalize_path(COPY), "the copy opens: " + DEFINITIONS._problem): return finish()
	# A fresh profile has no list of used tables yet: use the tables the game
	# reads most (in memory only; the list file is not written).
	DEFINITIONS._load_used()
	for table: String in USED: DEFINITIONS._used_saved[table] = true
	# Store every used table first (a fresh profile has some only as seeds).
	for table: String in DEFINITIONS.tables_to_prepare(): DEFINITIONS.prepare_table(table)
	DEFINITIONS.release_caches()
	MEMO.reset()
	var first: Dictionary = _pass()
	check(first.missing == DEFINITIONS.tables_to_prepare(), "the first pass returns what tables_to_prepare() returns")
	check(int(first.row.get("reused", -1)) == 0, "the first pass reuses nothing: " + str(first.row))
	var recorded: Dictionary = MEMO._entries.duplicate(true)
	var second: Dictionary = _pass()
	check(second.missing == first.missing, "the second pass returns the same tables")
	check(int(second.row.get("reused", -1)) == recorded.size() and recorded.size() > 0, "the second pass reuses every recorded table: " + str(second.row) + " recorded " + str(recorded.size()))
	print("LOADING_TABLES_MEMO_PASSES ", JSON.stringify({"first": first.row, "second": second.row, "recorded": recorded.size()}))
	var target: String = ""
	for table: String in recorded:
		var table_meta: Variant = BAKE._meta_value(str(recorded[table].name))
		if str(recorded[table].name).begins_with("definitions_") and str(recorded[table].data).contains(".g") and table_meta is Dictionary and not table_meta.has("encoding"):
			target = table
			break
	if not check(not target.is_empty(), "a stored table with a generation file"): return finish()
	var entry: Dictionary = recorded[target]
	var data: String = str(entry.data)
	var meta: String = str(entry.meta)
	var other: String = ""
	for table: String in recorded:
		var other_meta: Variant = BAKE._meta_value(str(recorded[table].name))
		if table != target and str(recorded[table].name).begins_with("definitions_") and other_meta is Dictionary and not other_meta.has("encoding"):
			other = table
			break
	# Unchanged: reused.
	check(_both(target) == [true, true, true], "an unchanged table is reused")
	# Missing data file, then missing metadata.
	for path: String in [data, meta]:
		check(DirAccess.rename_absolute(path, path + ".away") == OK, "moved " + path.get_file())
		var result: Array = _both(target)
		# Without its metadata a pinned seed may still serve the table.
		check(result[2] == false and result[1] == result[0] and (path == meta or result[0] == false), "a missing " + path.get_file() + " is checked in full: " + str(result))
		check(DirAccess.rename_absolute(path + ".away", path) == OK, "restored " + path.get_file())
		result = _both(target)
		check(result == [true, true, false], "after a full check the restored file is stored again: " + str(result))
		check(_both(target) == [true, true, true], "and reused once recorded again")
	# Size changed, mtime restored.
	var reference: String = data + ".ref"
	check(DirAccess.copy_absolute(data, reference) == OK and _touch(reference, ["-r", ProjectSettings.globalize_path(data)]), "kept a reference copy")
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(data)
	var grown := FileAccess.open(data, FileAccess.READ_WRITE)
	grown.seek_end()
	grown.store_8(0)
	grown.close()
	check(_touch(data, ["-r", ProjectSettings.globalize_path(reference)]) and FileAccess.get_modified_time(data) == FileAccess.get_modified_time(reference), "the grown file keeps its mtime")
	var sized: Array = _both(target)
	check(sized[2] == false and sized[1] == sized[0], "a size change is checked in full: " + str(sized))
	check(DirAccess.rename_absolute(reference, data) == OK and FileAccess.get_file_as_bytes(data) == bytes, "restored the data bytes")
	check(_both(target) == [true, true, false], "the restored file is checked in full")
	# mtime changed, same bytes.
	check(_touch(data, ["-d", "@" + str(FileAccess.get_modified_time(data) + 7)]), "moved the mtime")
	check(_both(target) == [true, true, false], "an mtime change is checked in full")
	check(_both(target) == [true, true, true], "and reused once recorded again")
	# An mtime of 0 never matches (metadata, then data).
	for path: String in [meta, data]:
		var kept: int = FileAccess.get_modified_time(path)
		check(_touch(path, ["-d", "@0"]) and FileAccess.get_modified_time(path) == 0, "mtime 0 on " + path.get_file())
		check(_both(target) == [true, true, false], "mtime 0 on " + path.get_file() + " is checked in full")
		check(_both(target) == [true, true, false], "and stays a full check while it reads 0")
		check(_touch(path, ["-d", "@" + str(kept)]), "restored the mtime")
		_both(target)
	check(_both(target) == [true, true, true], "reused again after the mtimes are back")
	# A failed rewrite leaves both files exactly as they were: only the write
	# counter shows that this process wrote to the bake.
	var meta_text: String = FileAccess.get_file_as_string(meta)
	var data_stat: Array = MEMO._stat(data)
	var meta_stat: Array = MEMO._stat(meta)
	var name: String = str(entry.name)
	BAKE.fault = name + "|meta"
	check(not BAKE.write(name, "test-not-a-current-key", {"count": 0, "rows": []}), "the injected rewrite fails")
	BAKE.fault = ""
	check(FileAccess.get_file_as_string(meta) == meta_text and MEMO._stat(data) == data_stat and MEMO._stat(meta) == meta_stat, "the failed rewrite left both files unchanged")
	check(_both(target) == [true, true, false], "a rewrite between the passes is checked in full even with unchanged files")
	check(_both(target) == [true, true, true], "and reused once recorded again")
	# A real rewrite with the same value (same size).
	# The local generation's own value and key (BAKE.write's format).
	var key: String = str(BAKE._meta_value(name).get("key", ""))
	var value: Variant = bytes_to_var(FileAccess.get_file_as_bytes(data))
	var before_bytes: int = int(BAKE._meta_value(name).get("bytes", -1))
	check(value != null and BAKE.write(name, key, value), "rewrote the bake with the same value")
	check(int(BAKE._meta_value(name).get("bytes", -2)) == before_bytes, "the rewrite has the same size")
	check(_both(target) == [true, true, false], "a real rewrite between the passes is checked in full")
	check(_both(target) == [true, true, true], "and reused once recorded again")
	# A removal (BAKE.clear reports no io event).
	if not other.is_empty():
		var other_name: String = str(recorded[other].name)
		var other_key: String = str(BAKE._meta_value(other_name).get("key", ""))
		var other_value: Variant = bytes_to_var(FileAccess.get_file_as_bytes(str(recorded[other].data)))
		_both(other)
		check(_both(other) == [true, true, true], "the other table is reused")
		BAKE.clear(other_name)
		var cleared: Array = _both(other)
		check(cleared[2] == false and cleared[0] == cleared[1], "a cleared bake is checked in full: " + str(cleared))
		if other_value != null: BAKE.write(other_name, other_key, other_value)
	# The ZIP replaced in place (new mtime), then moved to another path.
	_both(target)
	check(_both(target) == [true, true, true], "reused before the ZIP changes")
	var zip: String = DEFINITIONS._archive_path
	if not check(zip == ProjectSettings.globalize_path(COPY), "the ZIP is this profile's own copy: " + zip): return finish()
	var zip_time: int = FileAccess.get_modified_time(zip)
	check(_touch(zip, ["-d", "@" + str(zip_time + 11)]), "replaced the ZIP's mtime")
	MEMO.begin_pass()
	check(MEMO._entries.is_empty(), "a replaced ZIP drops every record")
	check(_both(target) == [true, true, false], "and the table is checked in full")
	check(_both(target) == [true, true, true], "and is reused again once recorded with the new ZIP")
	check(DirAccess.rename_absolute(COPY, MOVED) == OK, "moved the ZIP")
	OS.set_environment("TWILIGHT_PATCH523_CONTENT", ProjectSettings.globalize_path(MOVED))
	check(DEFINITIONS._open() and DEFINITIONS._archive_path == ProjectSettings.globalize_path(MOVED), "the moved ZIP opens: " + DEFINITIONS._problem)
	MEMO.begin_pass()
	check(MEMO._entries.is_empty(), "another ZIP path drops every record")
	var after_move: Array = _both(target)
	check(after_move[2] == false and after_move[0] == after_move[1], "and the table is checked in full: " + str(after_move))
	# Tables missing in the first pass are never reused.
	var final_first: Dictionary = _pass()
	var final_second: Dictionary = _pass()
	check(final_second.missing == final_first.missing and final_second.missing == DEFINITIONS.tables_to_prepare(), "both passes still agree with tables_to_prepare()")
	for table: String in final_first.missing: check(not MEMO._entries.has(table), "a missing table is not recorded: " + table)
	var source := FileAccess.get_file_as_string("res://scripts/resources/current523_bake_producers.gd")
	check(not source.contains("loading_tables_memo.gd"), "the memo is not a sealed startup-model input")
	finish()

## Runs without the pack: the write counter, the file stamps (missing and
## mtime 0 never match) and a check without an open ZIP.
func _pack_free() -> void:
	var name: String = "loading_tables_memo_test_probe"
	var before: int = BOOT_LOG.io_count(name)
	check(BAKE.write(name, "loading-tables-memo-test-key", {"count": 0, "rows": []}), "a synthetic bake is written")
	check(BOOT_LOG.io_count(name) == before + 1, "a bake write counts one store event")
	BAKE.fault = name + "|meta"
	check(not BAKE.write(name, "loading-tables-memo-test-key", {"count": 1, "rows": [1]}), "an injected failed rewrite fails")
	BAKE.fault = ""
	check(BOOT_LOG.io_count(name) == before + 2, "a failed rewrite counts too")
	BAKE.clear(name)
	var path: String = "user://loading_tables_memo_test/stamp.bin"
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(PackedByteArray([1, 2, 3]))
	file.close()
	var stamp: Array = MEMO._stat(path)
	check(stamp.size() == 2 and int(stamp[0]) == 3 and int(stamp[1]) > 0, "a file's stamp is its size and mtime: " + str(stamp))
	check(_touch(path, ["-d", "@0"]) and MEMO._stat(path).is_empty(), "mtime 0 has no stamp")
	DirAccess.remove_absolute(path)
	check(MEMO._stat(path).is_empty() and MEMO._stat("").is_empty(), "a missing file has no stamp")

func finish() -> void:
	if screen != null: screen.free()
	if _env_had: OS.set_environment("TWILIGHT_PATCH523_CONTENT", _env_was)
	else: OS.unset_environment("TWILIGHT_PATCH523_CONTENT")
	DirAccess.remove_absolute(COPY)
	DirAccess.remove_absolute(MOVED)
	var result: Dictionary = {"checks": checks, "failures": failures}
	if not _skip.is_empty(): result.merge({"skipped": true, "skip_reason": _skip})
	print("LOADING_TABLES_MEMO_RESULT ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
