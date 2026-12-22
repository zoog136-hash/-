extends RefCounted
## Same-process reuse of the loading screen's per-table bake check.
##
## Every launch runs the check twice (the roster pass and the Main pass); the
## second pass repeated each table's bake lookup in full (metadata read and
## parsed, data file opened), 346-382 ms on desktop with all 287 tables
## stored. A table is reused only when:
## - the first pass of this process found its bake stored (a missing table is
##   always checked in full: preparation writes it between the passes);
## - this process wrote, committed or failed to publish nothing for that bake
##   since (BOOT_LOG.io_count, reported by every current523_bake_cache.gd
##   write path), so a rewrite within the same second and the same size is
##   still checked again;
## - its metadata and data files still exist with the same size and mtime
##   (catches a removal, e.g. BAKE.clear(), which reports no io event);
## - the definitions ZIP, its path, size, mtime and measured SHA-256, and the
##   table's current bake key are unchanged (a changed ZIP drops every record).
## An mtime that reads 0 (missing or unreadable) never matches: the table is
## checked in full as before.
## Both passes also ask a member list read once per pass whether the ZIP holds
## the table, instead of ZIPReader.file_exists() per table: strace on 284
## stored tables counted 294,368 syscalls for a pass as before (282,368 of
## them seeks through the central directory), 16,124 for the first pass here
## and 4,480 for a reusing second pass.
const DEFINITIONS := preload("res://scripts/resources/current523_definition_rows.gd")
const BAKE := preload("res://scripts/resources/current523_bake_cache.gd")
const BOOT_LOG := preload("res://scripts/boot/boot_progress_log.gd")

static var _entries: Dictionary = {}
static var _archive_state: String = ""
static var _members: Dictionary = {}

## Forgets every recorded table (tests; the next check of each is full).
static func reset() -> void:
	_entries.clear()
	_archive_state = ""
	_members.clear()

## Starts a pass, once after DEFINITIONS._open() succeeded: a changed (or
## unreadable) definitions ZIP drops every record.
static func begin_pass() -> void:
	var state: String = _archive_identity()
	if state.is_empty() or state != _archive_state: _entries.clear()
	_archive_state = state
	# ZIPReader.file_exists() walks the central directory on every call (strace:
	# 100-5000 seeks per table); one listing per pass answers the same question.
	_members.clear()
	if DEFINITIONS._archive != null:
		for member: String in DEFINITIONS._archive.get_files(): _members[member] = true

## {"stored": bool, "reused": bool}: what DEFINITIONS.stored_current(table)
## returns, from the first pass's record when nothing it depends on changed.
static func check(table: String) -> Dictionary:
	if DEFINITIONS._archive == null: return {"stored": DEFINITIONS.stored_current(table), "reused": false}
	var state: String = _archive_state
	# A record exists only for the ZIP identity begin_pass() just confirmed, so
	# the table's member and row count (its bake name) are the recorded ones;
	# looking them up in the ZIP again was most of a reused check's file
	# accesses (hundreds of seeks per table through the central directory).
	var recorded: Variant = _entries.get(table)
	if recorded is Dictionary and _unchanged(recorded, str(recorded.name), DEFINITIONS._bake_key(table)): return {"stored": true, "reused": true}
	_entries.erase(table)
	if not _members.has("content/" + table + ".json"):
		return {"stored": true, "reused": false}
	var on_disk: bool = int(DEFINITIONS.table_metadata(table).get("row_count", 0)) >= DEFINITIONS.DISK_ROWS
	var name: String = ("disk_" if on_disk else "definitions_") + table
	var current: String = DEFINITIONS._bake_key(table)
	var writes: int = BOOT_LOG.io_count(name)
	var stored: bool = not DEFINITIONS._existing_store_key(name, table, current).is_empty()
	if stored and not state.is_empty(): _record(table, name, current, writes)
	return {"stored": stored, "reused": false}

static func _record(table: String, name: String, current: String, writes: int) -> void:
	var meta_path: String = BAKE._meta(name)
	var meta_stat: Array = _stat(meta_path)
	if meta_stat.is_empty(): return
	# One read of the metadata (BAKE._meta_value() would stat it again).
	var data_path: String = BAKE._data_for(name, JSON.parse_string(FileAccess.get_file_as_string(meta_path)))
	var data_stat: Array = _stat(data_path)
	if data_stat.is_empty(): return
	_entries[table] = {"name": name, "key": current, "writes": writes, "meta": meta_path, "meta_stat": meta_stat, "data": data_path, "data_stat": data_stat}

static func _unchanged(entry: Dictionary, name: String, current: String) -> bool:
	if _archive_state.is_empty() or entry.get("name") != name or entry.get("key") != current: return false
	if BOOT_LOG.io_count(name) != int(entry.get("writes", -1)): return false
	var meta_stat: Array = _stat(str(entry.get("meta", "")))
	if meta_stat.is_empty() or meta_stat != entry.get("meta_stat"): return false
	var data_stat: Array = _stat(str(entry.get("data", "")))
	return not data_stat.is_empty() and data_stat == entry.get("data_stat")

static func _archive_identity() -> String:
	if DEFINITIONS._archive == null: return ""
	var path: String = DEFINITIONS._archive_path
	var stat: Array = _stat(path)
	if stat.is_empty(): return ""
	return "%s|%d|%d|%s" % [path, stat[0], stat[1], DEFINITIONS._verified_sha]

## [size, mtime]; [] when the file is missing, unreadable or its mtime is 0.
## get_modified_time() is 0 for a missing file (no separate exists check).
static func _stat(path: String) -> Array:
	if path.is_empty(): return []
	var modified: int = FileAccess.get_modified_time(path)
	if modified <= 0: return []
	var size: int = FileAccess.get_size(path)
	if size < 0: return []
	return [size, modified]
