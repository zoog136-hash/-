extends RefCounted
## One-time import of a delivered review save (user request 2026-12-10: the
## review runs on the 2026-12-08 phone save, delivered with the update; the
## review grant tools were removed).
##
## On the first app start that finds a pinned import file it has not applied
## yet, the current save is copied to a backup next to it, the import file
## (exact SHA-256) is written as the save, and the normal load runs. If the
## load is refused or the character does not match the file, the backup is
## put back (or the imported file removed when there was no save) and the
## reason is shown. Either way a marker records the outcome, so it is applied
## at most once.
##
## Tests and tools never trigger it: automatic import runs only under the
## app's own main loop (no script on the SceneTree; tests run as SceneTree
## scripts). Tests call stage()/finish() with their own entry.
const WRITER = preload("res://scripts/skills/save_writer.gd")
const MARKER_DIR := "user://qa_save_import"
const IMPORTS: Array[Dictionary] = [
	{"path":"res://data/qa/import_save_20261208.json",
	"sha256":"ce62f14ed162b3c822ed4007df9f765a6107a223fb264868d620091f3b9c8e8d",
	"label":"2026-12-08 검수 세이브"},
]

static func automatic_allowed() -> bool:
	var loop: MainLoop = Engine.get_main_loop()
	return loop != null and loop.get_script() == null

static func marker_path(sha: String) -> String:
	return MARKER_DIR + "/" + sha + ".json"

## The first pinned import whose file is present and not yet recorded.
static func pending(imports: Array[Dictionary] = IMPORTS) -> Dictionary:
	for entry: Dictionary in imports:
		if FileAccess.file_exists(str(entry.path)) and not FileAccess.file_exists(marker_path(str(entry.sha256))): return entry
	return {}

static func _record(entry: Dictionary, outcome: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MARKER_DIR))
	var row: Dictionary = outcome.duplicate(true)
	row["label"] = str(entry.get("label",""))
	row["sha256"] = str(entry.sha256)
	row["at"] = int(Time.get_unix_time_from_system())
	WRITER.write(marker_path(str(entry.sha256)), row)

## Writes the import as `target` after backing up the existing save.
## {"ok": true, ...} to be passed to finish() after the normal load, or
## {"ok": false, "reason": ...} with nothing changed.
static func stage(entry: Dictionary, target: String) -> Dictionary:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(str(entry.path))
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	var sha: String = context.finish().hex_encode()
	if bytes.is_empty() or sha != str(entry.sha256):
		return _refused(entry, "가져올 세이브의 SHA-256이 다릅니다")
	var text: String = bytes.get_string_from_utf8()
	var parser := JSON.new()
	if parser.parse(text) != OK or not parser.data is Dictionary:
		return _refused(entry, "가져올 세이브를 해석할 수 없습니다")
	var data: Dictionary = parser.data
	for key: String in ["level","job_class","inventory"]:
		if not data.has(key): return _refused(entry, "가져올 세이브에 %s 항목이 없습니다" % key)
	var backup: String = ""
	if FileAccess.file_exists(target):
		var current_sha: String = FileAccess.get_sha256(target)
		backup = target + ".pre-qa-import-" + current_sha.left(16)
		if not FileAccess.file_exists(backup) and DirAccess.copy_absolute(ProjectSettings.globalize_path(target), ProjectSettings.globalize_path(backup)) != OK:
			return _refused(entry, "현재 세이브를 백업하지 못했습니다")
		if FileAccess.get_sha256(backup) != current_sha:
			return _refused(entry, "현재 세이브 백업이 원본과 다릅니다")
	if WRITER.write_text(target, text) != OK or FileAccess.get_sha256(target) != sha:
		if not backup.is_empty(): DirAccess.copy_absolute(ProjectSettings.globalize_path(backup), ProjectSettings.globalize_path(target))
		return _refused(entry, "가져온 세이브를 쓰지 못했습니다")
	var result: Dictionary = {"ok":true,"entry":entry,"target":target,"backup":backup,"level":int(data.level),"job_class":str(data.job_class)}
	# Recorded at once: the character lobby stages it, the world's first load
	# of the selected character finishes it (an app restart in between still
	# finishes, and never stages twice).
	_record(entry, {"status":"staged","target":target,"backup":backup,"level":result.level,"job_class":result.job_class})
	return result

## The staged import waiting for the world's first load, or {}.
static func staged(imports: Array[Dictionary] = IMPORTS) -> Dictionary:
	for entry: Dictionary in imports:
		var path: String = marker_path(str(entry.sha256))
		if not FileAccess.file_exists(path): continue
		var row: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if row is Dictionary and row.get("status") == "staged":
			return {"ok":true,"entry":entry,"target":str(row.get("target","")),"backup":str(row.get("backup","")),"level":int(row.get("level",-1)),"job_class":str(row.get("job_class",""))}
	return {}

## Puts the previous save back (or removes the import when there was none).
static func restore(staged_import: Dictionary, reason: String) -> Dictionary:
	var target: String = str(staged_import.target)
	if str(staged_import.backup).is_empty(): DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
	else: DirAccess.copy_absolute(ProjectSettings.globalize_path(str(staged_import.backup)), ProjectSettings.globalize_path(target))
	_record(staged_import.entry, {"status":"restored","reason":reason,"backup":str(staged_import.backup)})
	return {"ok":false,"message":"%s 가져오기 실패: %s · 기존 세이브 유지" % [str(staged_import.entry.label), reason]}

static func _refused(entry: Dictionary, reason: String) -> Dictionary:
	_record(entry, {"status":"refused","reason":reason})
	return {"ok":false,"reason":reason,"entry":entry}

## After the normal load: keep the import, or restore the previous save.
## Returns {"ok": bool, "message": String}.
static func finish(world: Node, staged_import: Dictionary) -> Dictionary:
	# Only a refused load fails the import: the imported account may hold
	# other characters, and the player may enter one of them first.
	var reason: String = ""
	if world.equipment_collections.save_blocked or world.source_save_blocked: reason = "불러오기가 저장을 보호 상태로 막았습니다"
	elif not str(world.patch523_owner_state_problem).is_empty(): reason = str(world.patch523_owner_state_problem)
	else:
		# Every owner's own save check (nothing is written): the imported
		# character must be playable and savable.
		var checked: Error = world._save_game(true, {}, {}, true)
		if checked != OK: reason = "불러온 세이브의 저장 검사 실패 (오류 %d)" % checked
	var entry: Dictionary = staged_import.entry
	if reason.is_empty():
		_record(entry, {"status":"applied","backup":str(staged_import.backup),"loaded_level":int(world.level),"loaded_job_class":str(world.job_class)})
		return {"ok":true,"message":"%s를 가져왔습니다%s" % [str(entry.label), " · 이전 세이브 백업 보관" if not str(staged_import.backup).is_empty() else ""]}
	return restore(staged_import, reason)
