@tool
extends EditorExportPlugin

const DATA = preload("res://scripts/resources/built_in_startup_data.gd")
const SEED_PIN := "res://prepared_startup/source523_seed.json"
const SEED_ENV := "TWILIGHT_PRIVATE_STARTUP_SEED_PIN"

func _get_name() -> String:
	return "TwilightBuiltInStartupData"

func _export_begin(_features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
	var preset := get_export_preset()
	if preset == null or preset.get_preset_name() not in ["Android", "AndroidUpdatePack"]: return
	var count := 0
	var bytes := 0
	for path: String in DATA.PATHS:
		var prepared := DATA.compile_json(path)
		if prepared.is_empty(): continue
		add_file(DATA.companion_path(path), prepared, false)
		count += 1
		bytes += prepared.size()
	# Always export this member so a plain OTA also clears the APK's pin.
	# Only the optional index pin is embedded. The private ZIPs stay outside
	# the export and are handled by the existing source pack installer.
	var pin := "{}\n".to_utf8_buffer()
	var requested := OS.get_environment(SEED_ENV)
	if not requested.is_empty():
		var input := FileAccess.open(requested, FileAccess.READ)
		if input == null or input.get_length() < 2 or input.get_length() > 4096:
			push_error("Cannot read private startup seed pin")
		else:
			pin = input.get_buffer(input.get_length())
	add_file(SEED_PIN, pin, false)
	print("TWILIGHT_STARTUP_DATA_EXPORT files=%d bytes=%d" % [count, bytes])
