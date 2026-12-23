extends "res://tests/warehouse_item_forms_main_test.gd"
## Exercise a single disposable character using the original definitions and UI.
const TOWN := preload("res://scripts/npc/source523_town_npcs.gd")
const WAREHOUSE_NPC_ID := 51
const SWORD := 27
const NO_STORAGE := 289062

func run() -> void:
	if preload("res://tests/pack_presence.gd").absent(self,"WAREHOUSE_OWN_STOCK_MAIN_RESULT","original items and warehouse window"):return
	root.size = Vector2i(1280, 574)
	if check(not FileAccess.file_exists("user://twilight_v20_save.json"), "disposable single-character profile"):
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		world.set_process(false)
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		world.save_timer = -100000
		if check(QA.enter_game(world, "기사") and SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA, "normal Main entry with verified original tables"):
			await frames()
			await _check_transfers()
		world.queue_free()
		await frames()
	print("WAREHOUSE_OWN_STOCK_MAIN_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence}))
	quit(0 if failures.is_empty() else 1)

func _open_by_npc() -> bool:
	if world.field_map == null:
		# Only a test position when the terrain pack is absent. The NPC class,
		# dispatch, proximity, viewport gesture and UI remain the real paths.
		var npc: Dictionary = SOURCE.row("EarthObjectClass", WAREHOUSE_NPC_ID)
		var label: Dictionary = SOURCE.row("DescData_Korean", int(npc.get("DescID", 0)))
		var actions: Array = TOWN.actions_for_class(WAREHOUSE_NPC_ID)
		if not check("warehouse" in actions and not label.is_empty(), "original town warehouse keeper action"): return false
		var field := PlayableField.new()
		var at: Vector2 = world.player.global_position + Vector2(40, 0)
		field.data = {"npc_spawn": [{
			"id": "m523npc:%d" % WAREHOUSE_NPC_ID,
			"name": TOWN.display_name(str(label.get("Description", ""))).name,
			"position": [at.x, at.y],
			"source523_earth_object_class_id": WAREHOUSE_NPC_ID,
			"source523_actions": actions,
		}]}
		world.field_map = field
		evidence["npc_on_test_terrain"] = true
	return await super._open_by_npc()

func _tab(storage: RefCounted, side: String, tab: String) -> bool:
	if storage.tab(side) == tab: return true
	if not await _hit(_button_for(storage._scene, "_set_tab", [side, tab]), "%s %s tab" % [side, tab]): return false
	return check(storage.tab(side) == tab, "%s changes to %s after a real touch" % [side, tab])

func _check_transfers() -> void:
	var hud: Node = world.hud
	var potion: Dictionary = world.source_item_definition(POTION).get("native_record", {})
	var sword: Dictionary = world.source_item_definition(SWORD).get("native_record", {})
	var excluded: Dictionary = world.source_item_definition(NO_STORAGE).get("native_record", {})
	if not check(not potion.is_empty() and not sword.is_empty() and not excluded.is_empty(), "known source items on Main"): return
	for original: Dictionary in [potion, sword, excluded]:
		if world._catalog_item_from_source_id(str(original.sourceId)).is_empty(): world.catalog_db["아이템"].append(original)
	world._index_catalog_item_sources()
	var name_value: String = str(potion.name)
	var sword_name: String = str(sword.name)
	var legacy_bag: int = _count("bag", name_value) + 5
	world.inventory[name_value] = legacy_bag
	world.warehouse.stacks[name_value] = 2
	world.mark_ownership_changed()
	if not check(world._save_game(true) == OK, "create a durable older plain bag and warehouse balance"): return
	world._load_game(true)
	await frames()
	if not check(_count("bag", name_value) == legacy_bag and _count("store", name_value) == 2, "older balance is restored untouched"): return
	if not check(SUPPLY.commit(world, [
		{"item_class_id": POTION, "amount": 4, "bless_raw": 1, "enchant": 0},
		{"item_class_id": SWORD, "amount": 1, "bless_raw": 2, "enchant": 3},
		{"item_class_id": NO_STORAGE, "amount": 1, "bless_raw": 1, "enchant": 0},
	], {"kind": "twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero", "warehouse_test":true}), "genuine stock received after the old save"): return
	if not check(SOURCE.row("ItemClass", SWORD).get("IsStorable") == true and SOURCE.row("ItemClass", NO_STORAGE).get("IsStorable") == false, "known original allow and deny storage rules"): return
	var sword_uid: String = str(_ids("bag", sword_name)[0])
	var sword_before: Dictionary = world.item_instances[sword_uid].duplicate(true)
	var potion_uid: String = str(_ids("bag", name_value)[0])
	if not await _open_by_npc(): return
	var controller: Node = hud.original_main_ui_controller
	var storage: RefCounted = controller.storage_window()
	if not await _tab(storage, "bag", "consume") or not await _tab(storage, "store", "etc"): return
	var bag_total: int = _count("bag", name_value)
	var gold_before: int = world.gold
	evidence["initial_total"] = [bag_total, _count("store", name_value)]
	var plain_ref: String = name_value
	var bag_rows: Array = storage.rows("bag").filter(func(row: Dictionary) -> bool: return row.name == name_value)
	evidence["mixed_bag_row_counts"] = bag_rows.map(func(row: Dictionary) -> int: return int(row.count))
	var moved_exact: String = await _move("bag", name_value, potion_uid, 2)
	if not check(moved_exact.begins_with("ok") and _count("bag", name_value) == bag_total - 2 and _count("store", name_value) == 4, "partial exact potion stack moves by touch: " + moved_exact): return
	var child_uid: String = str(_ids("store", name_value)[0])
	var exact_before: Dictionary = world.warehouse.instances[child_uid].duplicate(true)
	var store_rows: Array = storage.rows("store").filter(func(row: Dictionary) -> bool: return row.name == name_value)
	evidence["mixed_warehouse_row_counts"] = store_rows.map(func(row: Dictionary) -> int: return int(row.count))
	var disk_before_limits: String = FileAccess.get_sha256(world.save_path())
	hud.warehouse_transfer_requested.emit(name_value, 6, "deposit", "")
	hud.warehouse_transfer_requested.emit(name_value, 3, "withdraw", "")
	check([_count("bag", name_value), _count("store", name_value)] == [bag_total - 2, 4] and FileAccess.get_sha256(world.save_path()) == disk_before_limits, "requests above the unclaimed amount cannot touch either receipt or write")
	if await _hit(_slot(storage, "bag", plain_ref), "older stack beside the exact potion"):
		world.background_transactions_enabled = true
		if await _answer(controller, "deposit", 2):
			check(world.background_save_pending(), "the Android-configured transaction writer was used")
			world._finish_background_save(true)
			var after: Array = [_count("bag", name_value), _count("store", name_value)]
			evidence["after_plain_deposit"] = after
			check(after == [bag_total - 4, 6] and world.warehouse.instances[child_uid] == exact_before and FileAccess.get_sha256(world.save_path()) != disk_before_limits, "only plain units are deposited / %s / %s" % [after, hud.message_label.text])
		world.background_transactions_enabled = false
	if await _hit(_slot(storage, "store", plain_ref), "older warehouse balance beside the exact potion"):
		if await _answer(controller, "withdraw", 2):
			var after: Array = [_count("bag", name_value), _count("store", name_value)]
			evidence["after_plain_withdraw"] = after
			check(after == [bag_total - 2,4] and world.warehouse.instances[child_uid] == exact_before and hud.message_label.text.contains("창고 이용 완료"), "only plain units are withdrawn / %s / %s" % [after,hud.message_label.text])
	if await _hit(_slot(storage, "store", name_value + "@@@" + child_uid), "exact remainder in the warehouse"):
		if await _answer(controller, "withdraw", 2):
			check(_count("bag", name_value) == bag_total and _count("store", name_value) == 2, "withdraw the full selected exact stack")
	check(_slot(storage, "bag", plain_ref) != null and _count("bag", name_value) == bag_total, "ordinary potions remain selectable after return")
	if not await _tab(storage, "bag", "equip") or not await _tab(storage, "store", "equip"): return
	var forbidden: String = str(excluded.name)
	var forbidden_uid: String = str(_ids("bag", forbidden)[0])
	check(_row(storage, "bag", forbidden).is_empty(), "the source-restricted item is absent from the equipment tab")
	var before_rejected: String = FileAccess.get_sha256(world.save_path())
	hud.warehouse_transfer_requested.emit(forbidden, 1, "deposit", forbidden_uid)
	check(world.item_instances.has(forbidden_uid) and not world.warehouse.instances.has(forbidden_uid) and FileAccess.get_sha256(world.save_path()) == before_rejected, "the transaction also refuses the restricted physical ID")
	var sword_reference: String = sword_name + "@@@" + sword_uid
	world._set_item_locked(sword_reference, true)
	var locked: String = await _move("bag", sword_name, sword_uid, 1)
	check(locked.contains("잠긴") and world.item_instances.has(sword_uid) and not world.warehouse.instances.has(sword_uid), "locked original sword is refused without movement: " + locked)
	world._set_item_locked(sword_reference, false)
	var deposited: String = await _move("bag", sword_name, sword_uid, 1)
	if not check(deposited.begins_with("ok") and not world.item_instances.has(sword_uid) and world.warehouse.instances.get(sword_uid) == sword_before, "deposit stores the same +3 blessed engraved UID: " + deposited): return
	var disk: String = FileAccess.get_sha256(world.save_path())
	world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
	var failed: String = await _move("store", sword_name, sword_uid, 1)
	world.equipment_collections.test_save_writer = Callable()
	check(failed.contains("저장 실패") and not world.item_instances.has(sword_uid) and world.warehouse.instances.get(sword_uid) == sword_before and FileAccess.get_sha256(world.save_path()) == disk, "failed write keeps both records and prior save: " + failed)
	world._load_game(true)
	await frames()
	if not await _open_by_npc(): return
	if not await _tab(storage, "store", "equip"): return
	if not check(_same(world.warehouse.instances.get(sword_uid, {}), sword_before, "stored sword after reconnect"), "exact sword and its enchant/bless survive reload"): return
	var found: String = await _move("store", sword_name, sword_uid, 1)
	check(found.begins_with("ok") and not world.warehouse.instances.has(sword_uid) and _same(world.item_instances.get(sword_uid, {}), sword_before, "found sword"), "explicit retry withdraws the same +3 engraved sword exactly once: " + found)
	world._load_game(true)
	await frames()
	check(_same(world.item_instances.get(sword_uid, {}), sword_before, "final sword") and not world.warehouse.instances.has(sword_uid), "withdrawn physical equipment survives reconnect")
	check(_count("bag", name_value) == bag_total and _count("store", name_value) == 2 and world.gold == gold_before, "ordinary stock and currency are conserved after two-way moves and reconnect")
