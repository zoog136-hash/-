extends RefCounted
## Startup data installed for an earlier build.
##
## A main build whose startup ticket is stale publishes the ordinary OTA
## (update.json "sealed": false, tools/android/replay_published_startup.py
## verify-unsealed). Its startup receipt is "{}" (startup_data_export.gd), so
## startup_bake_pack.gd authorizes none of the startup ZIPs this device
## installed for an earlier build, and every startup bake would be rebuilt.
##
## A sealed OTA authorizes only the startup data named by its receipt. It can
## start before the add-on with that data is installed (523.2064, 2026-12-23:
## 495 of the 530 entries were installed under their current key, none was
## read, and the lobby and loading screens fell back to the plain ones).
##
## In both cases the installed entries stay usable where the current producer
## key is exactly the installed key: the same key the device cache trusts for
## the bakes it builds itself, so a changed producer simply misses and is
## rebuilt on the device.
## The installer publishes an index only after the whole archive matched its
## pin, and every read verifies the entry bytes again. Nothing is installed,
## downloaded or removed here, and saves are never touched.
##
## Kept out of startup_bake_pack.gd on purpose: that file is an input of the
## narrow producer keys (current523_bake_producers.gd), so changing it would
## change the very keys these entries are matched by.
const STARTUP_BAKES := preload("res://scripts/boot/startup_bake_pack.gd")

## Shown on the loading screen while a sealed build lacks its own add-on.
const ADDON_NOTICE := "이 버전의 추가 팩이 설치되지 않아 시작이 느릴 수 있습니다. 최신 추가 팩을 설치하세요"
## True when this sealed build started without all of its own startup data.
static var awaiting_addon := false
## Release tag of a receipt this build carries but select() did not accept.
static var rejected_receipt := ""

static func _receipt() -> Dictionary:
	# A run without a build pin (tests, a source checkout) has nothing to read;
	# parsing the empty text logs an engine error.
	var bytes: PackedByteArray = STARTUP_BAKES._bounded_bytes(STARTUP_BAKES.BUILD_PIN_PATH, 4096)
	if bytes.is_empty(): return {}
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	return parsed if parsed is Dictionary else {}

## The notice with the add-on's name and file. A receipt sealed before the
## name was recorded (or a malformed one) gives the plain notice.
static func addon_notice() -> String:
	var addon: Variant = _receipt().get("addon")
	if not addon is Dictionary or not addon.get("name") is String or not addon.get("files") is Array: return ADDON_NOTICE
	var files: Array = addon.files
	if str(addon.name).is_empty() or files.is_empty() or not files.all(func(file: Variant) -> bool: return file is String and file.is_valid_filename()): return ADDON_NOTICE
	var shown: String = files[0] if files.size() == 1 else "%s 외 %d개" % [files[0], files.size() - 1]
	return "추가 팩 %s이 설치되지 않아 시작이 느릴 수 있습니다. %s 파일을 설치하세요" % [addon.name, shown]

## True when the running build carries no startup receipt at all.
static func plain_receipt() -> bool:
	var bytes: PackedByteArray = STARTUP_BAKES._bounded_bytes(STARTUP_BAKES.BUILD_PIN_PATH, 4096)
	if bytes.is_empty(): return false
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	return parsed is Dictionary and parsed.is_empty()

## True when this build's receipt was accepted and all its data is installed.
static func sealed_complete() -> bool:
	var indexes: Variant = STARTUP_BAKES._published.get("indexes")
	if not indexes is Dictionary: return false
	for index: String in indexes:
		for name: String in indexes[index]:
			if not STARTUP_BAKES._installed_reuse.has(name): return false
	return true

## The seeds of the add-on record (source523_pack.gd record_addon_sections).
static func _recorded(base: String) -> Array:
	var path: String = base.path_join("source523_addons.json")
	if not FileAccess.file_exists(path): return []
	var record: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return record.startup if record is Dictionary and record.get("startup") is Array else []

## Call right after STARTUP_BAKES.select(). Returns the number of entries
## offered for exact-key reads. A sealed build uses its own entries first and
## is offered only the names it lacks; with all of its own data, none.
static func carry(base: String) -> int:
	awaiting_addon = false
	rejected_receipt = ""
	if base.is_empty(): return 0
	if not plain_receipt():
		if STARTUP_BAKES._published.is_empty():
			rejected_receipt = str(_receipt().get("release_tag", ""))
			return 0
		if sealed_complete(): return 0
		awaiting_addon = true
	var folder := base.path_join(STARTUP_BAKES.FOLDER)
	var dir := DirAccess.open(folder)
	if dir == null: return 0
	# Newest first: one entry per name, as for a build pin. The add-on record
	# lists seeds in the order they were added, a seed's changes after the base
	# they replace. Folder times do not tell: one add-on can unpack its base
	# last. A folder without a record comes after those, youngest first.
	var recorded: Array = _recorded(base)
	var indexes: Array = []
	for index: String in dir.get_directories():
		if not STARTUP_BAKES._sha(index): continue
		var marker := folder.path_join(index).path_join(STARTUP_BAKES.INDEX)
		if FileAccess.file_exists(marker): indexes.append([FileAccess.get_modified_time(marker), index, recorded.find(index)])
	indexes.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2] or (a[2] == b[2] and (a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))))
	var prepared: Dictionary = STARTUP_BAKES._prepared_files
	var count := 0
	for row: Array in indexes.slice(0, STARTUP_BAKES.MAX_BUILD_PINS):
		var directory := folder.path_join(row[1])
		var installed: Dictionary = STARTUP_BAKES._read_index(directory, row[1])
		for name: String in installed:
			if prepared.has(name) or STARTUP_BAKES._installed_reuse.has(name): continue
			prepared[name] = {"meta": installed[name], "path": directory.path_join(name + ".bin"), "carried": true}
			count += 1
	return count
