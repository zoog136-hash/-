extends SceneTree
## The cook tool admits NPC sprites with exactly the core roles the runtime
## selection uses: a sprite whose bank declares no damaged action (2), such as
## 질풍의 거대 드레이크 16248, is cooked instead of being filtered out as
## "npc_core_action_absent_in_bank" (2026-11-29: the re-cook still lacked all
## 38 such sprites). Synthetic bank manifest, no private pack.
const SELECTION = preload("res://scripts/monsters/current523_source_bank_selection.gd")
const COOK_TOOL := "res://tools/cook/cook_actors.gd"
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COOK_NPC_HIT_ABSENT_FILTER_FAIL: ", label)

func _entry(actor: int, action: int) -> Dictionary:
	return {"path":"actors/%d/action-%d.json" % [actor, action], "sha256":"a".repeat(64)}

func _sorted(values: Array) -> Array:
	var out: Array = values.duplicate()
	out.sort()
	return out

func _initialize() -> void:
	var dir: String = "user://cook_npc_hit_absent_filter_test"
	DirAccess.make_dir_recursive_absolute(dir)
	var with_hit: Dictionary = {}
	var without_hit: Dictionary = {}
	var without_walk: Dictionary = {}
	for action: int in [0, 1, 2, 3, 8]: with_hit[str(action)] = _entry(9, action)
	for action: int in [0, 1, 3, 4, 8, 18, 19, 45, 95, 147]: without_hit[str(action)] = _entry(16248, action)
	for action: int in [1, 2, 3, 8]: without_walk[str(action)] = _entry(11, action)
	var manifest: Dictionary = {"schema":1, "kind":"current523_reference_sp2_action_bank", "source_snapshot":"patch523", "actors":{"sprite:9":with_hit, "sprite:16248":without_hit, "sprite:11":without_walk}}
	var path: String = dir.path_join("manifest.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
	var sha: String = FileAccess.get_sha256(path)
	check(_sorted(SELECTION.cook_core_actions(9, path, sha)) == [0, 1, 2, 3, 8], "a sprite with a damaged action needs all five core actions")
	var drake: Array = _sorted(SELECTION.cook_core_actions(16248, path, sha))
	check(drake == [0, 1, 3, 8], "a sprite without action 2 needs idle/walk/attack/death only")
	var usable := func(actions: Array, required: Array) -> bool:
		for action: Variant in required:
			if not actions.has(str(int(action))): return false
		return true
	check(usable.call(without_hit.keys(), SELECTION.cook_core_actions(16248, path, sha)), "the drake's declared actions pass the cook filter")
	check(usable.call(without_walk.keys(), SELECTION.cook_core_actions(11, path, sha)), "a walkless sprite with an idle (3) is cooked in its idle pose (2026-12-09)")
	check(_sorted(SELECTION.cook_core_actions(11, path, sha)) == _sorted(SELECTION.core_roles_for(11, path, sha)[0].values()), "the walkless cook roles are the runtime core roles")
	check(not SELECTION.cook_core_actions(11, path, sha).has(0), "a walkless body is not required to have walk (0)")
	check(_sorted(SELECTION.cook_core_actions(16248, path, sha)) == _sorted(SELECTION.core_roles_for(16248, path, sha)[0].values()), "the cook filter uses the runtime core roles")
	var tool: String = FileAccess.get_file_as_string(COOK_TOOL)
	check(tool.contains("_actor_usable(sprite, SELECTION.cook_core_actions(sprite, str(options.manifest_path), str(options.manifest_sha256)))"), "the cook tool's NPC filter uses cook_core_actions")
	check(not tool.contains("_actor_usable(sprite, SELECTION.CORE_ACTIONS.values())"), "the cook tool no longer requires the damaged action")
	# 2026-12-09: 오림 NPCs/heroes and clan raid bosses (orim523_actor_view.gd,
	# fixed core action family) are cooked from their own tables too.
	check(tool.contains("for orim: Dictionary in orim_selections(context):"), "the cook tool adds the Orim/raid selections")
	check(tool.contains("ORIM_VIEW._sprite_selection(supplied"), "Orim jobs use the runtime Orim selection")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)
	print("COOK_NPC_HIT_ABSENT_FILTER_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
