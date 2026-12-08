extends SceneTree
## Exercise the same file selection callback used by the title and settings.
const STARTUP := preload("res://scripts/boot/startup_bake_pack.gd")

func _initialize() -> void:
	_install.call_deferred()

func _fail(reason: String) -> void:
	printerr("PRIVATE_STARTUP_INSTALL_FAIL ", reason)
	quit(1)

func _install() -> void:
	var start := Time.get_ticks_msec()
	var paths: Variant = JSON.parse_string(OS.get_environment("TWILIGHT_PREPARED_ARCHIVES"))
	var source := OS.get_environment("TWILIGHT_PREPARED_SOURCE_KEY")
	var pins: Array = STARTUP.build_pins(source)
	var pack: Node = root.get_node_or_null("Source523Pack")
	if not paths is Array or paths.is_empty() or paths.size() != pins.size() 			or pack == null or not pack.configured or pack.startup_source_key != source:
		_fail("compiled pins or installed source selection mismatch")
		return
	# Match the host build's explicit pack selection without installing into
	# the original producer input directory.
	pack.root = pack._base
	if not pack.open_addon_installer():
		_fail("resource chooser did not open")
		return
	pack._picker.files_selected.emit(PackedStringArray(paths))
	while pack._choose.disabled:
		await process_frame
	if pack._later.visible:
		_fail("resource chooser rejected the prepared bundle")
		return
	STARTUP.select(pack.root, "", source)
	var models: Array = STARTUP._prepared_files.keys()
	models.sort()
	if models.is_empty():
		_fail("no prepared indexes were installed")
		return
	var result := FileAccess.open(OS.get_environment("TWILIGHT_ENTRY_RESULT"), FileAccess.WRITE)
	if result == null:
		_fail("cannot write the installer verification receipt")
		return
	result.store_string(JSON.stringify({
		"ok": true, "archives": paths.size(), "models": models, "elapsed_ms": Time.get_ticks_msec() - start,
	}))
	result.close()
	pack._choose.pressed.emit()
