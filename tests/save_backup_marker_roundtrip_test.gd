extends SceneTree
## The pre-523-input save backup (world._prepare_patch523_item_save_backup)
## must be written once, when the saved source_item_catalog marker differs
## from the installed input, not on every start. A marker read back from the
## save file has every number as a float (JSON); its integer form must equal
## the live identity so an unchanged input writes no new backup copy.
## Synthetic identity of the same shape as PATCH523_DROPS.pack_identity().
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func _initialize() -> void:
	var live: Dictionary = {"schema":4,"source_snapshot":"patch523","kind":"current523_original_definition_projection","sha256":"d5192c3c735ff95c6b181bf2d4d77448d8b562fdb28dbd43f897fa4eae1f4832",
		"source_definition_archive":{"kind":"twilight.current523.original-definitions.v1","source_snapshot":"patch523","source_sha256":"d5192c3c735ff95c6b181bf2d4d77448d8b562fdb28dbd43f897fa4eae1f4832","source_bytes":25031173},
		"projection":"current523_original_typed_game_dto_v1","registered_count":18638,"full_native_effects_complete":false}
	var saved: Variant = JSON.parse_string(JSON.stringify({"source_item_catalog":live})).get("source_item_catalog")
	check(saved != live, "a JSON round trip alone does not compare equal (the old per-start backup)")
	check(ROWS.normalize_loaded_integers(saved) == live, "the integer form of the saved marker equals the unchanged live identity")
	var changed: Dictionary = live.duplicate(true); changed.registered_count = 18639
	var saved_changed: Variant = JSON.parse_string(JSON.stringify(changed))
	check(ROWS.normalize_loaded_integers(saved_changed) != live, "a different input still differs (backup still taken once)")
	print("SAVE_BACKUP_MARKER_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
