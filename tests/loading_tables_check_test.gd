extends SceneTree
## Loading emits a startup stage around the same definition checks and skips
## them once if the previous run died inside that stage.
const LOADER := preload("res://scripts/boot/loading_screen.gd")
const DEFINITIONS := preload("res://scripts/resources/current523_definition_rows.gd")
var failures: Array[String] = []
var checks := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		printerr("LOADING_TABLES_CHECK_FAIL: ", label)

func _initialize() -> void:
	var screen: Control = LOADER.new()
	check(screen._tables_to_prepare() == DEFINITIONS.tables_to_prepare(), "the logged check returns what tables_to_prepare() returns")
	screen._previous = "loading_tables_check"
	check(screen._tables_to_prepare().is_empty(), "a start after one that died in the check skips it")
	screen._previous = "loading_pending"
	check(screen._tables_to_prepare() == DEFINITIONS.tables_to_prepare(), "another unfinished stage does not skip the check")
	var source := FileAccess.get_file_as_string("res://scripts/resources/current523_bake_producers.gd")
	check(not source.contains("loading_screen.gd") and not source.contains("source523_prebake.gd"), "neither file is a sealed startup-model input")
	screen.free()
	print("LOADING_TABLES_CHECK_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
