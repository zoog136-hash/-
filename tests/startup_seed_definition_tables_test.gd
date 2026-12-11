extends SceneTree
## The startup seed build stores the feature-only original tables (523.1690
## diag: 7 bakes converted on the phone after every update). Each must be
## absent on a fresh profile and stored after the build step.
const BOOT = preload("res://tools/boot/benchmark_full_startup.gd")
func _initialize() -> void:
	var rows := load("res://scripts/resources/current523_definition_rows.gd") as Script
	var ok := true
	for table: String in BOOT.SEED_DEFINITION_TABLES:
		var before: bool = rows.stored_current(table)
		var t := Time.get_ticks_usec()
		rows.prepare_table(table)
		var after: bool = rows.stored_current(table)
		print("STARTUP_SEED_DEFINITION_TABLE ", table, " before=", before, " after=", after, " us=", Time.get_ticks_usec()-t, " problem=", rows.problem())
		ok = ok and after and not before
	print("STARTUP_SEED_DEFINITION_TABLES_RESULT ", ok)
	quit(0 if ok else 1)
