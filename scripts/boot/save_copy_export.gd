extends RefCounted
## 메뉴 → 세이브 내보내기 (진단용, 2026-12-08): a read-only copy of the
## committed save file into Download/TWILIGHT as TWILIGHT-save-<UTC>.json, the
## same scoped-storage route the performance report uses, so the player can
## hand it over for diagnosis (collection refusals, split bag stacks). The
## save file is only opened for reading; nothing is written to user://.
const DOWNLOADS = preload("res://scripts/boot/performance_report_downloads.gd")
const SAVE_PATH: String = "user://twilight_v20_save.json"
## Larger files are not exported (the copy is sent through one JNI string).
const MAX_BYTES: int = 64 * 1024 * 1024
const DONE: String = "다운로드/TWILIGHT 폴더에 저장했습니다"

## The exported file name for one moment (UTC, no characters MediaStore rejects).
static func file_name(unix_utc: int) -> String:
	return "TWILIGHT-save-%sZ.json" % Time.get_datetime_string_from_unix_time(unix_utc).replace(":", "").replace("-", "")

## The save's text, read-only, or "" when it is missing, too large, not UTF-8
## JSON. Never creates or changes the save.
static func read_copy(path: String = SAVE_PATH) -> String:
	if not FileAccess.file_exists(path): return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return ""
	if file.get_length() <= 0 or file.get_length() > MAX_BYTES:
		file.close()
		return ""
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	file.close()
	var text: String = bytes.get_string_from_utf8()
	if text.is_empty() or JSON.new().parse(text) != OK: return ""
	return text

## {"ok", "file", "message"}: the HUD shows the message either way.
static func export_copy(path: String = SAVE_PATH, publisher: Callable = Callable(DOWNLOADS, "publish"), android: bool = OS.has_feature("android")) -> Dictionary:
	if not android: return {"ok":false, "file":"", "message":"세이브 내보내기는 안드로이드에서만 할 수 있습니다"}
	var text: String = read_copy(path)
	if text.is_empty(): return {"ok":false, "file":"", "message":"세이브 내보내기 실패: 저장 파일을 읽을 수 없습니다"}
	var name_value: String = file_name(int(Time.get_unix_time_from_system()))
	if not bool(publisher.call(name_value, text)):
		return {"ok":false, "file":"", "message":"세이브 내보내기 실패: 다운로드 폴더에 쓸 수 없습니다"}
	return {"ok":true, "file":name_value, "message":"%s (%s)" % [DONE, name_value]}
