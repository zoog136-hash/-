extends RefCounted
## Startup data for an unsealed development OTA.
##
## A main build whose startup ticket is stale publishes the ordinary OTA
## (update.json "sealed": false, tools/android/replay_published_startup.py
## verify-unsealed). Its startup receipt is "{}" (startup_data_export.gd), so
## startup_bake_pack.gd authorizes none of the startup ZIPs this device
## installed for an earlier build, and every startup bake would be rebuilt.
##
## Their entries stay usable where the current producer key is exactly the
## installed key: the same key the device cache trusts for the bakes it builds
## itself, so a changed producer simply misses and is rebuilt on the device.
## The installer publishes an index only after the whole archive matched its
## pin, and every read verifies the entry bytes again. Nothing is installed,
## downloaded or removed here, and saves are never touched.
##
## Kept out of startup_bake_pack.gd on purpose: that file is an input of the
## narrow producer keys (current523_bake_producers.gd), so changing it would
## change the very keys these entries are matched by.
const STARTUP_BAKES := preload("res://scripts/boot/startup_bake_pack.gd")

## True when the running build carries no startup receipt at all.
static func plain_receipt() -> bool:
	var bytes: PackedByteArray = STARTUP_BAKES._bounded_bytes(STARTUP_BAKES.BUILD_PIN_PATH, 4096)
	if bytes.is_empty(): return false
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	return parsed is Dictionary and parsed.is_empty()

## Call right after STARTUP_BAKES.select(). Returns the number of entries
## offered for exact-key reads (0 for a build with a startup receipt).
static func carry(base: String) -> int:
	if base.is_empty() or not plain_receipt(): return 0
	var folder := base.path_join(STARTUP_BAKES.FOLDER)
	var dir := DirAccess.open(folder)
	if dir == null: return 0
	# Newest installation first: one entry per name, as for a build pin.
	var indexes: Array = []
	for index: String in dir.get_directories():
		if not STARTUP_BAKES._sha(index): continue
		var marker := folder.path_join(index).path_join(STARTUP_BAKES.INDEX)
		if FileAccess.file_exists(marker): indexes.append([FileAccess.get_modified_time(marker), index])
	indexes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var prepared: Dictionary = STARTUP_BAKES._prepared_files
	var count := 0
	for row: Array in indexes.slice(0, STARTUP_BAKES.MAX_BUILD_PINS):
		var directory := folder.path_join(row[1])
		var installed: Dictionary = STARTUP_BAKES._read_index(directory, row[1])
		for name: String in installed:
			if prepared.has(name): continue
			prepared[name] = {"meta": installed[name], "path": directory.path_join(name + ".bin"), "carried": true}
			count += 1
	return count
