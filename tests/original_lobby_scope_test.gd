extends SceneTree
## The account lobby's scoped original-UI cache (source_lobby_scope.gd,
## producer "original_ui_lobby_scope") and its safe fallback:
##   godot --headless --path . --script res://tests/original_lobby_scope_test.gd -- --pack=<pack>/source523/ui
## (run with a fresh XDG_DATA_HOME: it writes the bake cache).
## - the key is the bake producer key over the full bake key; the producer
##   has no preloads (its inputs are only itself);
## - no scope: the lobby opens nothing and keeps its own screen;
## - the world's rebuild_from() writes it from the verified full pack; the
##   lobby then shows the original screens from the scope alone (no full
##   bake, texture reads limited to the scope);
## - a damaged scope, a stale scope (scene SHA mismatch, a missing root
##   scene) or a scene that does not mount: the lobby keeps its own screen.
const PACK := preload("res://scripts/ui/original_ui/source_pack.gd")
const BAKE := preload("res://scripts/resources/current523_bake_cache.gd")
const SCOPE := preload("res://scripts/ui/original_ui/source_lobby_scope.gd")
const PRODUCER := preload("res://scripts/ui/original_ui/source_lobby_scope_producer.gd")
const LOBBY_PACK := preload("res://scripts/characters/original_lobby_pack.gd")
const PRESENCE := preload("res://tests/pack_presence.gd")
const CATALOG := preload("res://scripts/characters/class_catalog.gd")
const LOBBY := preload("res://scripts/characters/character_lobby.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

class MemoryStore extends RefCounted:
	var characters: Array[Dictionary] = [{"id": "c0", "name": "기사하나", "class_id": 1, "gender_id": 1, "level": 5}]
	func open() -> Dictionary: return {"ok": true, "characters": characters.duplicate(true), "selected": "c0", "legacy": false, "upgrade": false}
	func select_character(_id: String) -> Dictionary: return {"ok": true}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_LOBBY_SCOPE_FAIL ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func catalog() -> RefCounted:
	var classes: Array = []
	var assets: Array = []
	for id: int in CATALOG.JOB_NAMES:
		var row: Dictionary = {"ID": id, "Name": "fixture", "CanCreateClient": true, "MaleSpriteID": 101, "FemaleSpriteID": 102}
		for field: String in CATALOG.STAT_FIELDS.values(): row[field] = 10
		classes.append(row)
		assets.append({"ClassID": id, "GenderID": 1, "LobbySpineID": 100})
		assets.append({"ClassID": id, "GenderID": 2, "LobbySpineID": 101})
	var value = CATALOG.new()
	value._configure_rows({"Class": classes, "ClassAssets": assets, "Gender": [{"ID": 1}, {"ID": 2}], "AccountSlot": [{"ID": 1, "AccountSlotTypeID": 1, "Value": 13}],
		"BuffCardDeck": [{"ID": 1, "CharacterBased": false}, {"ID": 2, "CharacterBased": false}, {"ID": 98, "CharacterBased": false}, {"ID": 41, "CharacterBased": true}]})
	return value

## The real lobby, with the pack it opens by itself (original_lobby_pack.gd).
func lobby() -> Control:
	var value = LOBBY.new()
	value.catalog = catalog()
	value.store = MemoryStore.new()
	root.add_child(value)
	await process_frame
	await process_frame
	return value

func own_screen(label: String) -> void:
	var shown: Control = await lobby()
	check(not (is_instance_valid(shown.original_skin) and shown.original_skin.active()) and shown._panel_margin.visible, label + " · reason " + str(LOBBY_PACK.last_status))
	shown.queue_free()
	await process_frame

func run() -> void:
	root.size = Vector2i(1200, 675)
	var producer_source: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_lobby_scope_producer.gd")
	check(not producer_source.contains("preload(") and not producer_source.contains("class_name"), "the producer has no preloads (its key inputs are itself)")
	var dir: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--pack="): dir = argument.trim_prefix("--pack=")
	var sha: String = ""
	if not dir.is_empty() and FileAccess.file_exists(dir.path_join("receipt.json")):
		var receipt: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("receipt.json")))
		if receipt is Dictionary: sha = str(receipt.get("manifest_sha256", ""))
	# No selection at all: nothing is opened.
	OS.set_environment("TWILIGHT_SOURCE_UI", "")
	OS.set_environment("TWILIGHT_SOURCE_UI_SHA256", "")
	check(LOBBY_PACK.open() == null and LOBBY_PACK.last_status.get("reason") == "not_selected", "no UI selection: no pack")
	var full = PACK.new() if sha.length() == 64 else null
	var ran: bool = full != null and full.open(dir, sha).get("ok", false) and full.manifest.get("scenes", {}).has("UI/CharacterSelectScene.csb")
	evidence["ui51"] = ran
	if ran: await scoped(full, dir, sha)
	print("ORIGINAL_LOBBY_SCOPE_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, ran, "the lobby scope over the ui51 pack")))
	quit(0 if failures.is_empty() else 1)

func scoped(full: RefCounted, dir: String, sha: String) -> void:
	OS.set_environment("TWILIGHT_SOURCE_UI", dir)
	OS.set_environment("TWILIGHT_SOURCE_UI_SHA256", sha)
	check(SCOPE.key_for(sha) == BAKE.producer_key(SCOPE.name_for(sha), "original_ui_lobby_scope", "lobby_scope.v1", PACK.bake_key_for(sha)), "scope key for the pin")
	check(SCOPE.name_for(sha) == "original_ui_lobby_" + sha.left(16), "scope name (seeded by build_startup_bakes.py)")
	# 1. Missing.
	check(not SCOPE.present(sha) and SCOPE.open(dir, sha).get("reason") == "missing", "a fresh device has no lobby scope")
	await own_screen("no scope: the lobby keeps its own screen")
	# 2. Written from the verified full pack, then the lobby shows the original screens from it alone.
	var written: Dictionary = SCOPE.rebuild_from(full)
	evidence["written"] = written
	check(written.get("ok", false) and written.get("written", false) and SCOPE.present(sha), "rebuild_from writes the scope: " + str(written))
	check(SCOPE.rebuild_from(full).get("reason") == "present", "a present scope is not written again")
	var opened: Dictionary = SCOPE.open(dir, sha)
	var pack: Variant = opened.get("pack")
	check(opened.get("ok", false) and pack != null and pack.get("_records") == null and pack.get("_scoped_loading_fx") == true, "the scope opens without the full bake, reads limited to it")
	if pack != null:
		var scenes: Dictionary = pack.manifest.get("scenes", {})
		evidence["scope_scenes"] = scenes.size()
		evidence["scope_files"] = pack.manifest.get("files", {}).size()
		check(scenes.size() < full.manifest.scenes.size() / 10 and scenes.has("UI/CharacterSelect/CharacterLayout.csb") and scenes.has("UI/CharacterSelect/CharacterCreateLayout.csb") and scenes.has("UI/CharacterSelect/ChracterAppear.csb"), "the scope holds the lobby scenes and what they name (%d scenes)" % scenes.size())
	var shown: Control = await lobby()
	var skin: Variant = shown.original_skin
	check(is_instance_valid(skin) and skin.active() and skin.mode == "roster" and not shown._panel_margin.visible, "with the scope the lobby shows the original 캐릭터 선택 · " + str(LOBBY_PACK.last_status))
	if is_instance_valid(skin) and skin.active():
		shown._show_creation()
		await process_frame
		check(skin.mode == "creation" and skin.last_result.get("ok", false), "the original 캐릭터 생성 mounts from the scope")
	shown.queue_free()
	await process_frame
	# 3. Damaged: the stored meta is not the manifest's.
	var name: String = SCOPE.name_for(sha)
	var key: String = SCOPE.key_for(sha)
	var good: Dictionary = PRODUCER.produce(dir, full.get("_records"), PACK._files_intact)
	check(BAKE.write_records(name, key, PackedStringArray(["meta"]), [{"schema": "broken"}]), "damaged scope written")
	check(str(SCOPE.open(dir, sha).get("reason")) == "damaged", "a damaged scope is refused")
	await own_screen("a damaged scope: the lobby keeps its own screen")
	# 4. Stale: a scene whose source SHA no longer matches.
	var stale: Dictionary = good.duplicate(true)
	stale.scenes["UI/CharacterSelect/CharacterLayout.csb"]["_source_sha256"] = "0".repeat(64)
	var stale_records: Dictionary = PRODUCER.records(stale)
	BAKE.write_records(name, key, stale_records.ids, stale_records.values)
	check(str(SCOPE.open(dir, sha).get("reason")).begins_with("stale:scene_source_mismatch"), "a stale scene is refused: " + str(SCOPE.open(dir, sha).get("reason")))
	await own_screen("a stale scope: the lobby keeps its own screen")
	# 5. A root scene missing from the scope.
	var partial: Dictionary = good.duplicate(true)
	partial.scenes.erase("UI/CharacterSelect/CharacterCreateLayout.csb")
	var partial_records: Dictionary = PRODUCER.records(partial)
	BAKE.write_records(name, key, partial_records.ids, partial_records.values)
	check(str(SCOPE.open(dir, sha).get("reason")).begins_with("stale:lobby_scene_missing"), "a scope without a root scene is refused")
	await own_screen("a scope without a root scene: the lobby keeps its own screen")
	# 6. A scene that verifies but does not mount (its tree is not a scene).
	var broken: Dictionary = good.duplicate(true)
	var layout: Dictionary = broken.scenes["UI/CharacterSelect/CharacterLayout.csb"]
	layout["nodeTree"] = {"_type": "NodeTree", "classname": "Node", "children": [], "options": {}}
	var broken_records: Dictionary = PRODUCER.records(broken)
	BAKE.write_records(name, key, broken_records.ids, broken_records.values)
	check(SCOPE.open(dir, sha).get("ok", false), "a scene with a matching SHA but no tree still opens (mounting decides)")
	await own_screen("a scene that does not mount: the lobby keeps its own screen")
	# Restore the good scope (the cache is the test's own XDG directory).
	var restored: Dictionary = PRODUCER.records(good)
	BAKE.write_records(name, key, restored.ids, restored.values)
	check(SCOPE.open(dir, sha).get("ok", false), "the good scope opens again")
