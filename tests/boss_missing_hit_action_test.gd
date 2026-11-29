extends SceneTree
## A sprite whose bank registers no damaged action (ListSprAction 2) keeps the
## other core roles instead of failing its whole view; sprites that declare it
## keep the unchanged core role set. Synthetic bank manifest, no private pack.
const BANK = preload("res://scripts/resources/reference_sp2_bank.gd")
const SELECTION = preload("res://scripts/monsters/current523_source_bank_selection.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("BOSS_MISSING_HIT_ACTION_FAIL: ", label)

func _entry(actor: int, action: int) -> Dictionary:
	return {"path":"actors/%d/action-%d.json" % [actor, action], "sha256":"a".repeat(64)}

func _initialize() -> void:
	var dir: String = "user://boss_missing_hit_action_test"
	DirAccess.make_dir_recursive_absolute(dir)
	var with_hit: Dictionary = {}
	var without_hit: Dictionary = {}
	for action: int in [0, 1, 2, 3, 8]: with_hit[str(action)] = _entry(9, action)
	for action: int in [0, 1, 3, 4, 8, 18]: without_hit[str(action)] = _entry(16248, action)
	var manifest: Dictionary = {"schema":1, "kind":"current523_reference_sp2_action_bank", "source_snapshot":"patch523", "actors":{"sprite:9":with_hit, "sprite:16248":without_hit}}
	var path: String = dir.path_join("manifest.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
	var sha: String = FileAccess.get_sha256(path)
	check(BANK.declared_action(path, sha, 9, 2) == 1, "a declared damaged action is found")
	check(BANK.declared_action(path, sha, 16248, 2) == 0, "a registered sprite without action 2 reports it absent")
	check(BANK.declared_action(path, sha, 16248, 3) == 1, "its idle action is still declared")
	check(BANK.declared_action(path, sha, 77, 2) == -1, "an unregistered sprite is unknown, not absent")
	check(BANK.declared_action(path, "b".repeat(64), 9, 2) == -1, "a manifest of another SHA is unknown")
	var kept: Array = SELECTION.core_roles_for(9, path, sha)
	check(kept[0] == SELECTION.CORE_ACTIONS and kept[1] == SELECTION.LOOPS and kept[2] == "core_actions_declared", "a sprite with every core action keeps the unchanged role set")
	var dropped: Array = SELECTION.core_roles_for(16248, path, sha)
	var expected: Dictionary = SELECTION.CORE_ACTIONS.duplicate()
	expected.erase("hit")
	check(dropped[0] == expected and not dropped[1].has("hit") and dropped[2] == "source_hit_action_absent_movement_pose_used", "a sprite without action 2 keeps idle/walk/attack/death")
	check(SELECTION.core_roles_for(77, path, sha)[0] == SELECTION.CORE_ACTIONS, "an unknown sprite keeps the full role set (the bank still decides)")
	var view: String = FileAccess.get_file_as_string("res://scripts/monsters/current523_source_bank_view.gd")
	check(view.contains("(\"hit\" if state == \"hit\" and _tracks.has(\"hit\") else movement_role)"), "a view without a hit track draws its movement pose while hit")
	DirAccess.remove_absolute(path)
	print("BOSS_MISSING_HIT_ACTION_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
