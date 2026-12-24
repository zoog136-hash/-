extends SceneTree
## An NpcClass whose sprite the original bank declares no actor for (nor its
## reviewed BODY_ALTERNATES body) is not spawned: it would be an invisible,
## attackable enemy (2026-12-08: 53571 / 53094 / 53114 on 잊혀진 섬). The
## check is "known absent" only: an unknown or uninstalled bank never holds a
## spawn. Synthetic bank manifest, no private pack.
const SELECTION = preload("res://scripts/monsters/current523_source_bank_selection.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("BODILESS_NPC_SPAWN_FAIL: ", label)

func _entry(actor: int, action: int) -> Dictionary:
	return {"path":"actors/%d/action-%d.json" % [actor, action], "sha256":"a".repeat(64)}

func _manifest(dir: String, name: String, sprites: Array) -> Dictionary:
	var actors: Dictionary = {}
	for sprite: int in sprites:
		var actions: Dictionary = {}
		for action: int in [0, 1, 2, 3, 8]: actions[str(action)] = _entry(sprite, action)
		actors["sprite:%d" % sprite] = actions
	var path: String = dir.path_join(name)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema":1, "kind":"current523_reference_sp2_action_bank", "source_snapshot":"patch523", "actors":actors}))
	file.close()
	return {"current523_source_bank":{"enabled":true, "schema":1, "source_snapshot":"patch523", "tables_zip":dir.path_join("absent.zip"),
		"manifest_path":path, "manifest_sha256":FileAccess.get_sha256(path)}}

func _initialize() -> void:
	var dir: String = ProjectSettings.globalize_path("user://bodiless_npc_spawn_test")
	DirAccess.make_dir_recursive_absolute(dir)
	var full: Dictionary = _manifest(dir, "with_alternate.json", [9, 20936, 13424, 19651])
	var bare: Dictionary = _manifest(dir, "without_alternate.json", [9])
	check(not SELECTION.body_absent_in_bank(9, full), "a sprite the bank declares is spawned")
	check(SELECTION.body_absent_in_bank(12870, full), "a sprite the bank does not declare (하피 퀸 12870) is held")
	check(not SELECTION.body_absent_in_bank(17561, full), "에이션트 가디언 fake 17561 keeps the real guardian's original body 13424")
	check(SELECTION.body_absent_in_bank(17561, bare), "without 13424 the fake guardian is held")
	check(SELECTION.body_absent_in_bank(14084, full), "드레이크 킹 14084 (no original body in any pack) is held")
	check(SELECTION.bodiless_spawn_held(12870, full), "하피 퀸 53114 (12870) is not spawned")
	# Quest goal NPCs are held too: their quests complete on acquisition
	# (bodiless_quest_goals_complete_test).
	check(not "QUEST_GOAL_BODILESS_KEEP" in FileAccess.get_file_as_string("res://scripts/monsters/current523_source_bank_selection.gd"), "no NPC is kept spawned without a body")
	check(not SELECTION.body_absent_in_bank(19339, full), "이계의 발록 19339 keeps its reviewed alternate body 20936")
	check(SELECTION.body_absent_in_bank(19339, bare), "without the alternate body 19339 is held too")
	check(not SELECTION.body_absent_in_bank(13073, full), "오만 정상 머미 로드 13073 is drawn with the 지배의 탑 머미 로드 body 19651")
	check(SELECTION.body_absent_in_bank(13073, bare), "without 19651 the 오만 정상 머미 로드 is held")
	check(not SELECTION.body_absent_in_bank(12870, {"current523_source_bank":{}}), "an uninstalled bank never holds a spawn")
	var wrong: Dictionary = full.duplicate(true)
	wrong.current523_source_bank.manifest_sha256 = "b".repeat(64)
	check(not SELECTION.body_absent_in_bank(12870, wrong), "a manifest that does not open never holds a spawn")
	var policy: String = FileAccess.get_file_as_string("res://scripts/monsters/patch523_spawn_policy.gd")
	check(policy.contains('if SELECTION.bodiless_spawn_held(int(record.source_m_sprite_id)): return hold("patch523_original_body_absent_in_bank")'), "the spawn admission holds a bodiless NPC")
	var spawns: String = FileAccess.get_file_as_string("res://scripts/maps/current523_source_spawns.gd")
	check(spawns.contains("SELECTION.bodiless_spawn_held(") and spawns.contains('"original_body_absent_in_bank"'), "current523 fields build no region for a bodiless NPC")
	for name: String in ["with_alternate.json", "without_alternate.json"]: DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
	print("BODILESS_NPC_SPAWN_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
