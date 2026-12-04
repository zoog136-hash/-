extends "res://tests/warehouse_own_stock_main_test.gd"
## Same original potion deposited twice. Use the original warehouse touch,
## quantity, and confirmation at every step in a disposable source profile.
const REPEAT_POTION := 237
const NPC_OFFER := 1931
const NPC_KEY := "고급 체력 회복제 (각인)"
const STACK_OWNER = preload("res://scripts/loot/current523_native_stack.gd")

func _store_amounts(storage: RefCounted, key: String) -> Array:
	var stocks: Array = []
	for row: Dictionary in storage.rows("store"):
		if row.name == key: stocks.append(int(row.count))
	stocks.sort()
	return stocks

func _check_transfers() -> void:
	# This character is already on the current save format before its new
	# purchases. The normal first reload runs the legacy item migration.
	if not check(world._save_game(true) == OK, "save the fresh character before its purchases"): return
	world._load_game(true)
	await frames()
	var base: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % REPEAT_POTION)
	if not check(not base.is_empty() and SOURCE.row("ItemClass", REPEAT_POTION).get("IsStorable") == true,
			"the storable original potion is registered at boot"): return
	var key: String = str(base.name)
	var prefs: Dictionary = {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
	var inherited: Array = [{"item_class_id":REPEAT_POTION,"amount":2,"bless_raw":1,"enchant":0}]
	if not check(SUPPLY.commit(world,inherited,prefs), "original supplier seeds the stock owned before the NPC purchase"): return
	if not await _open_by_npc(): return
	var controller: Node = world.hud.original_main_ui_controller
	var zone: RefCounted = controller.storage_window()
	var first: String = str(_ids("bag",key)[0])
	if not check((await _move("bag",key,first,2)).begins_with("ok") and _store_amounts(zone,key) == [2],
			"the first two ordinary potions are stored through the original window"): return
	world.gold = 100000
	var npc_before: int = _count("bag",NPC_KEY)
	var quote: Dictionary = world.source_shop.quote_merchant(NPC_OFFER,3)
	var shop_uses_receipt: bool = str(quote.get("name","")) == key
	var bought: Dictionary = world.source_shop.buy_merchant(NPC_OFFER,3,world.source_shop.Delivery.BAG)
	if not check(bought.get("ok",false), "the real NPC purchase is delivered: " + str(bought.get("reason",""))): return
	var npc_count: int = npc_before if shop_uses_receipt else npc_before + 3
	if not shop_uses_receipt:
		# Until the NPC uses the physical supplier, separately stage the
		# receipt needed for this test and leave the plain balance alone.
		var reward: Array = [{"item_class_id":REPEAT_POTION,"amount":3,"bless_raw":1,"enchant":0}]
		if not check(SUPPLY.commit(world,reward,prefs), "the verified supplier creates the second exact receipt"): return
	if not check(_count("bag",key) == 3 and _count("bag",NPC_KEY) == npc_count,
			"the second deposit starts with exactly three physical units"): return
	if not await _open_by_npc(): return
	var incoming: String = str(_ids("bag",key)[0])
	var previous_disk: String = FileAccess.get_sha256(world.save_path())
	world.equipment_collections.test_save_writer = func(_path: String,_data: Dictionary) -> Error: return ERR_CANT_CREATE
	await _move("bag",key,incoming,3)
	world.equipment_collections.test_save_writer = Callable()
	check(_count("bag",key) == 3 and _store_amounts(zone,key) == [2]
		and world.item_instances.has(incoming) and FileAccess.get_sha256(world.save_path()) == previous_disk,
		"a failed deposit preserves the bag receipt, depot and durable stock")
	world._load_game(true)
	await frames()
	if not await _open_by_npc(): return
	zone = controller.storage_window()
	var remaining_before: int = _count("bag",key)
	var result: String = await _move("bag",key,incoming,3)
	if not check(remaining_before == 3 and result.begins_with("ok") and _count("bag",key) == 0,
			"the retried second deposit moves exactly three units: %s (%d → %d)" % [result,remaining_before,_count("bag",key)]): return
	evidence["after_two_deposits"] = _store_amounts(zone,key)
	if not check(evidence.after_two_deposits == [5], "two exact receipts of the same original stock occupy one depot stack"): return
	if not check(world._save_game(true) == OK, "merged depot stock saves with its journal"): return
	world._load_game(true)
	await frames()
	if not await _open_by_npc(): return
	zone = controller.storage_window()
	if not check(_store_amounts(zone,key) == [5], "the single stack persists after reloading"): return
	var merged: String = str(_row(zone,"store",key).instance_id)
	if not check((await _move("store",key,merged,2)).begins_with("ok") and _count("bag",key) == 2
			and _store_amounts(zone,key) == [3], "partial withdrawal divides the exact depot stack"): return
	check((await _move("store",key,merged,3)).begins_with("ok") and _count("bag",key) == 5
		and _store_amounts(zone,key).is_empty(), "the full remaining quantity returns to the bag")
	check(STACK_OWNER.state_error(world.inventory,world.item_instances,world.consumable_service.export_state(),
		world.warehouse.snapshot(),world._ground_drops_snapshot()).is_empty(), "the complete ownership journal still validates")
	check(_count("bag",NPC_KEY) == npc_count, "the depot fold has never touched the plain shop balance")
	evidence["final_bag"] = _count("bag",key)
	await _separate_locked_stock(controller, key)

func _separate_locked_stock(controller: Node, key: String) -> void:
	var zone: RefCounted = controller.storage_window()
	var initial: Dictionary = _row(zone,"bag",key)
	if not check(int(initial.get("count",0)) == 5, "the returned quantities coalesce into the bag's existing exact stack"): return
	if not check((await _move("bag",key,str(initial.instance_id),2)).begins_with("ok"), "another partial deposit makes a two-unit shelf receipt"): return
	var locked_uid: String = str(_row(zone,"store",key).instance_id)
	var locked_ref: String = key + "@@@" + locked_uid
	# Model a lock carried in an older saved shelf. Normal deposit already
	# refuses an item whose bag reference is locked.
	world.ui_preferences.item_locks[locked_ref] = true
	var locked_entry: Dictionary = world.warehouse.instances[locked_uid].duplicate(true)
	var remainder: String = str(_row(zone,"bag",key).instance_id)
	if not check((await _move("bag",key,remainder,3)).begins_with("ok"), "the independent unlocked portion can be deposited"): return
	check(_store_amounts(zone,key) == [2,3] and world.warehouse.instances.get(locked_uid) == locked_entry,
		"separate lock keeps the exact old shelf receipt out of the fold")
	check(world._save_game(true) == OK, "the separate old shelf stock saves")
	world._load_game(true)
	await frames()
	if not await _open_by_npc(): return
	zone = controller.storage_window()
	check(_store_amounts(zone,key) == [2,3] and world._item_locked(key,locked_uid), "the shelf lock and partition survive reopening")
	world.ui_preferences.item_locks.erase(locked_ref)
	if not await _open_by_npc(): return
	check(_store_amounts(controller.storage_window(),key) == [5], "opening with previously separate unlocked receipts folds their existing totals")
