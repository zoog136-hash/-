extends SceneTree
## Entering a character was one 2.8-5.8 s frame on the phone (523.2576,
## boot.load_game). Actual Main with a two-character account, entered under the
## paused Loading and by a plain load:
## - the stages that only read and check the save end frames of their own, and
##   the loaded state saves the same as a plain load gives;
## - the save is not written out as text or copied as a whole on the way: what
##   the shortcuts give equals what the whole way gives.
## With the 523 pack also: the registered item templates are the records the
## ownership proofs build from the whole definitions.
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const MAPS = preload("res://scripts/maps/source_map_runtime.gd")
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const WAREHOUSE = preload("res://tests/warehouse_busy_retry_test.gd")
const FRAMES = preload("res://tests/world_load_game_frames_test.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const MARK := "LOAD_GAME_STAGES_RESULT"
## Besides FRAMES.VOLATILE: names AI users are ranked with are drawn anew.
const VOLATILE: Array[String] = ["ai_users", "hp_recovery_elapsed", "mp_recovery_elapsed"]
const STEPS: Array[String] = ["load_game", "load_game_parse", "load_game_account", "load_game_trim", "load_game_keep", "load_game_check", "load_game_items", "load_game_owners", "load_game_seal", "load_game_import", "load_game_map"]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var store: RefCounted
var world: Node

class Steps extends Node:
	var ended: Dictionary = {}
	var last: int = 0
	## Steps of the load that held the whole dungeon model (64 MB).
	var model_held: Dictionary = {}
	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		add_to_group("twilight_loading")
	func _process(_delta: float) -> void:
		var now: int = Time.get_ticks_usec()
		var step: String = str(BOOT_LOG._step_name).trim_prefix("world_")
		if last > 0 and not step.is_empty(): ended[step] = maxi(int(ended.get(step, 0)), (now - last) / 1000)
		last = now
		var at: Node = get_tree().current_scene
		if step.begins_with("load_game") and at != null and at.get("source_dungeons") != null and not at.source_dungeons._data.is_empty(): model_held[step] = true

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("LOAD_GAME_STAGES_FAIL: ", label)
	return ok

func text(value: Variant) -> String: return JSON.stringify(value, "", true, true)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	store = ACCOUNT.new()
	check(store.open().get("ok", false), "an empty account")
	var catalog := WAREHOUSE.Catalog.new()
	var other: Dictionary = store.create_character("다른캐릭터", 3, 2, catalog)
	var made: Dictionary = store.create_character("접속캐릭터", 1, 1, catalog)
	if check(other.get("ok", false) and made.get("ok", false), "two characters"):
		for id: String in [str(other.id), str(made.id)]: await play(id)
		whole_save()
		awakening()
		await entered(str(made.id))
		if PRESENCE.definitions(): templates()
	ACCOUNT.session.clear()
	ACCOUNT.forget_durable()
	print(MARK, " ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, evidence.has("templates"), "the templates of the original items")))
	quit(0 if failures.is_empty() else 1)

func open(id: String, recorder: Steps = null) -> void:
	store = ACCOUNT.new()
	check(store.open().get("ok", false) and store.select_character(id).get("ok", false), "the character is selected")
	if recorder != null:
		root.add_child(recorder)
		await process_frame
		paused = true
	world = load("res://Main.tscn").instantiate()
	world.save_timer = -1000000.0
	root.add_child(world)
	current_scene = world
	while recorder != null and not world._boot_loading_finished: await process_frame
	paused = false
	world.set_process(false)
	for i: int in 30: await process_frame # The saved spot is opened after the load.

func leave() -> void:
	world._finish_background_save(true)
	current_scene = null
	world.queue_free()
	world = null
	for i: int in 4: await process_frame

## A bag of the original items (with the pack) and a few plain ones.
func play(id: String) -> void:
	await open(id)
	world.level = 80
	world.gold = 7654321
	for index: int in 30:
		var uid: String = "load-%s-%d" % [id.left(6), index]
		world.inventory["시험 반지 %d" % index] = 1
		world.item_instances[uid] = {"name": "시험 반지 %d" % index, "level": index % 7, "element": "", "element_level": 0,
			"record": {"name": "시험 반지 %d" % index, "category": "장비", "type": "ring", "list": [index, 1.5, {"x": [1, 2.0]}], "source_document_id": "test-%d" % index}}
	if PRESENCE.definitions():
		var wanted: Array = []
		for row: Dictionary in ROWS.rows("ItemClass"):
			if wanted.size() >= 120: break
			if row.get("TestItem") == true or int(row.ID) % 3 != 0: continue
			if not world.source_item_definition(int(row.ID)).get("native_record", {}).is_empty(): wanted.append({"item_class_id": int(row.ID), "amount": 2, "bless_raw": 1, "enchant": 0})
		for one: Dictionary in wanted: INV.commit(world, [one], {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero"})
	world.mark_ownership_changed()
	check(world._save_game_durable(true) == OK, "the character is saved")
	await leave()

func file() -> Dictionary:
	var value: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://twilight_v20_save.json"))
	ACCOUNT.expand(value)
	TRIM.loaded_save(value)
	return value

func whole_save() -> void:
	var value: Dictionary = file()
	var body: Dictionary = value.duplicate(false)
	body.erase(ACCOUNT.KEY)
	var before: String = text(body)
	var moved: Dictionary = MAPS.prepare_migrations(value, "")
	check(moved.ok and not moved.changed and is_same(moved.data, value), "a save with no map to move is not copied")
	var bag: Dictionary = value.item_instances
	var quick: Dictionary = ACCOUNT.seal_loaded(value)
	check(quick.get("ok", false) and text(body) == before, "sealing leaves the body of the parsed save as it was: %s" % str(quick.get("problem", "")))
	var slow: Dictionary = ACCOUNT.seal_payload(file())
	check(text(quick.payload) == text(slow.payload), "the sealed save is the one the whole copies give")
	# catalog_grade_policy and refresh_derived_options repair records in place.
	check(bag.values().any(func(row: Dictionary) -> bool: return row.record.is_read_only()) and quick.payload.item_instances.values().all(func(row: Dictionary) -> bool: return not row.record.is_read_only()), "the records a load takes are copies it may still repair")
	check(quick.payload.item_instances.keys().all(func(uid: String) -> bool: return not is_same(quick.payload.item_instances[uid], bag[uid])), "none is the parsed file's own")
	evidence["rows"] = bag.size()
	# A file the account refuses is refused here as well.
	var broken: Dictionary = file()
	broken[ACCOUNT.KEY].characters[0].state["warehouse"] = {}
	check(not ACCOUNT.seal_loaded(broken).ok, "a save the account refuses is still refused")

func awakening() -> void:
	var runtime = preload("res://scripts/cards/option_awakening_runtime.gd").new()
	var key: String = runtime.SAVE_KEY
	var data: Dictionary = {key: {"a": 1}, "card_draw_fusion": {"b": [1]}, "gold": 1}
	var mark: String = runtime._load_fingerprint(data)
	check(runtime._load_fingerprint(data.merged({"gold": 2, "item_instances": {"x": 1}}, true)) == mark, "other parts of the save are not read for the awakening")
	for change: Dictionary in [{key: {"a": 2}}, {"card_draw_fusion": {"b": [2]}}]:
		check(runtime._load_fingerprint(data.merged(change, true)) != mark, "a changed %s is checked again" % str(change.keys()))

func digest() -> Dictionary:
	check(world._save_game_durable(true) == OK, "saved after the load")
	var value: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	var out: Dictionary = {}
	for key: String in value:
		if not key in VOLATILE and not key in FRAMES.VOLATILE and key != ACCOUNT.KEY: out[key] = text(value[key]).sha256_text()
	return out

func entered(id: String) -> void:
	await open(id)
	var plain: Dictionary = digest()
	await leave()
	var recorder := Steps.new()
	await open(id, recorder)
	check(world._boot_overlay_active, "entered under the paused Loading")
	var missing: Array = STEPS.filter(func(step: String) -> bool: return not recorder.ended.has(step))
	check(missing.is_empty(), "each stage of the load ends a frame of its own: %s missing" % str(missing))
	evidence["frames_ms"] = recorder.ended.duplicate()
	for step: String in recorder.ended.keys(): if not step.begins_with("load_game"): evidence.frames_ms.erase(step)
	check(recorder.model_held.is_empty(), "the dungeon model does not stand in memory through the load: %s" % str(recorder.model_held.keys()))
	recorder.queue_free()
	if PRESENCE.definitions():
		var special: int = world.source_dungeon_entries("special").size()
		check(special > 0 and world.source_dungeons._data.is_empty(), "the dungeon page lists its entries without the model")
		check(not world.source_dungeons.data.is_empty() and world.source_dungeon_entries("special").size() == special, "the model is read again when asked for")
	check(world.gold == 7654321 and world.level == 80, "the character is loaded")
	var split: Dictionary = digest()
	var differing: Array = plain.keys().filter(func(key: String) -> bool: return split.get(key) != plain[key])
	check(plain.size() > 50 and differing.is_empty() and split.size() == plain.size(), "it saves the same as a plain load: %s" % str(differing))
	await leave()

func templates() -> void:
	var drops: Script = STACK.D
	var fields: Script = STACK.NATIVE_FIELDS
	var compared: int = 0
	var wrong: Array = []
	var ids: Array = ROWS.rows("ItemClass")
	for at: int in range(0, ids.size(), 23):
		var id: String = str(int(ids[at].ID))
		if fields._template(id).is_empty(): continue
		drops._definition_lru.erase(id)
		var quick: String = var_to_str(drops._native_record(id))
		if quick != var_to_str(drops.definition_id(id).get("native_record", {})): wrong.append(id)
		compared += 1
	check(compared > 500 and wrong.is_empty(), "the template of an item is its whole definition's record: %s" % str(wrong.slice(0, 5)))
	evidence["templates"] = compared
	# A carried 지배 부적 is still found without reading every definition.
	var owner = preload("res://scripts/loot/item_possession523.gd").new()
	owner._class_lands.clear()
	check(owner._class_has_lands(122444) and not owner._class_has_lands(2), "only an item whose rows name a Land is one of a Land")
