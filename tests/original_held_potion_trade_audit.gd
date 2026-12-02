extends "res://tests/original_trade_actions_main_audit.gd"
## Same installed-pack profile and viewport as original_trade_actions_main_audit.
## This fixture creates older held quest records from actual joined 523 rows.
const OWN := preload("res://scripts/quests/quest_reward_ownership.gd")
const DROPS := preload("res://scripts/loot/patch523_monster_drops.gd")
const BRAVE := 335
const GREEN := 380
const CASTLE := 19423
const MATERIAL := 9011
const LEATHER := 732
const REUSABLE := 295544
const LEGACY_BOX := "각인 장비 상자"
const LEGACY_BOX_ID := 6161
var held: String
var brave: String
var material: String
var leather: String
var boots: String
var reusable: String

func _exercise_trade() -> void:
	var names: Dictionary = {}
	for item_id: int in [BRAVE, GREEN, CASTLE, MATERIAL, LEATHER, BOOTS]:
		var item: Dictionary = world.source_item_definition(item_id).get("native_record", {})
		if not check(not item.is_empty(), "original item #" + str(item_id)): return
		names[item_id] = str(item.name)
		if world._catalog_item_from_source_id(str(item.sourceId)).is_empty(): world.catalog_db["아이템"].append(item)
	world._index_catalog_item_sources()
	brave = names[BRAVE]
	material = "날이 빠진 무기(각인)"
	leather = "땅의 피혁"
	boots = names[BOOTS]
	held = "[원본 보상] " + str(SOURCE.row("ItemClass", BRAVE).Name)
	if not check(SOURCE.row("ItemClass", BRAVE).IsStorable and SOURCE.row("ItemClass", CASTLE).IsStorable and world.source_shop.buy_row(BRAVE).ID == 9511 and world.source_shop.buy_row(CASTLE).is_empty(), "normal and castle ItemClasses keep their own original storage and BuyList rows"): return
	if not _seed_hold(BRAVE, "59942", 2402, 6) or not _seed_hold(BRAVE, "401", 22111, 5) or not _seed_hold(BRAVE, "451", 22191, 5) or not _seed_hold(BRAVE, "511", 22281, 5): return
	if not _seed_hold(GREEN, "241", 1323, 5) or not _seed_hold(GREEN, "264", 1330, 5): return
	if not _seed_hold(REUSABLE, "85174", 311084, 1): return
	reusable = "[원본 보상] " + str(SOURCE.row("ItemClass", REUSABLE).Name)
	if not check(_count(held) == 21 and _ids(held).size() == 4, "older save has 21 brave potions in four original reward lots"): return
	if not check(str(world._find_catalog_item_record(material).get("sourceId")) == str(MATERIAL) and str(world._find_catalog_item_record(leather).get("sourceId")) == str(LEATHER), "legacy catalog records have the original material IDs"): return
	world.inventory[material] = 5
	world.inventory[leather] = 1
	world.inventory[LEGACY_BOX] = 1
	world.warehouse.stacks[LEGACY_BOX] = 1
	world.gold = 100000
	world.mark_ownership_changed()
	if not check(world._save_game(true) == OK, "write old profile with actual held reward shapes"): return
	world._load_game(true)
	await frames(6)
	for uid: String in _ids(held):
		var proof: Dictionary = OWN.proof(world, uid)
		if not check(proof.ok, "reloaded held lot has its original quest proof: " + str(proof.get("reason", ""))): return
	if not check(SUPPLY.commit(world, [
		{"item_class_id": BRAVE, "amount": 21, "bless_raw": 1, "enchant": 0},
		{"item_class_id": CASTLE, "amount": 2, "bless_raw": 1, "enchant": 0},
		{"item_class_id": BOOTS, "amount": 2, "bless_raw": 1, "enchant": 0},
	], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}), "issue exact comparison stacks"): return
	await _save_worker()
	if await _open_storage():
		await _probe_video_storage()
	if await _open_trade():
		await _probe_video_store(names)
	await _probe_purchase()
	var prior: Array = [_stock_pair(brave), _stock_pair(material), _stock_pair(leather), _stock_pair(LEGACY_BOX), world.gold, _count("[원본 보상] " + str(SOURCE.row("ItemClass", GREEN).Name))]
	world.queue_free()
	await frames()
	if await _enter_main():
		check(prior == [_stock_pair(brave), _stock_pair(material), _stock_pair(leather), _stock_pair(LEGACY_BOX), world.gold, _count("[원본 보상] " + str(SOURCE.row("ItemClass", GREEN).Name))], "fresh Main restores transactions for the same character")

func _seed_hold(item_id: int, quest_id: String, reward_id: int, amount: int) -> bool:
	var key: String = "m523:quest:" + quest_id
	var quest: Dictionary = world.quest_service.full(world.quest_service.index.get(key, {}))
	if not check(not quest.is_empty() and quest.blockers.is_empty() and quest.excluded_reasons.is_empty(), "admitted original quest " + key): return false
	# The pre-native supplier held these rewards under the original internal name.
	var plan: Dictionary = world.quest_service.source.reward_plan(quest, {"class_id": 1})
	if not check(plan.get("ok", false), "actual reward planner " + key + " " + str(plan.get("error", ""))): return false
	for entry: Dictionary in plan.items:
		if entry.source_reward_id != reward_id or entry.record.get("source_item_class_id") != item_id or not entry.record.get("source_pending_use", false): continue
		var name: String = entry.record.name
		var uid := str(world.next_item_instance_id)
		world.next_item_instance_id += 1
		world.quest_service.claimed[key] = true
		world.inventory[name] = _count(name) + amount
		world.item_instances[uid] = {"name": name, "level": 0, "record": entry.record,
			"source_reward_quantity": amount, "quest_reward_receipt":
			{"schema": 1, "quest_id": key, "reward_id": reward_id, "item_class_id": item_id,
				"bless_code_id": 1, "source_sha256": SOURCE.SOURCE_SHA, "quantity": entry.quantity}}
		if amount < int(entry.quantity):
			world.quest_service.item_grants[key] = [{"schema": 1, "origin": "held_use", "source_sha256": SOURCE.SOURCE_SHA,
				"reward_id": reward_id, "item_class_id": item_id, "quantity": entry.quantity, "bless_raw": 1,
				"inventory_key": name, "pack_sha256": SOURCE.SOURCE_SHA, "used_quantity": int(entry.quantity) - amount}]
		return true
	return check(false, "actual older reward for " + key + " and ID " + str(reward_id))

func _probe_video_storage() -> void:
	var view: RefCounted = ui.storage_window()
	if not await _storage_tab(view, "bag", "consume"): return
	var rows: Array = view.rows("bag").filter(func(row: Dictionary) -> bool: return row.name == held)
	evidence["held_warehouse_before"] = rows.map(func(row: Dictionary) -> Array: return [row.count, row.instance_id])
	if check(rows.size() == 1 and rows[0].count == 21, "the video row presents 21 potions"):
		var before: Array = _ledger(held)
		if await _warehouse_pop_up("bag", STORAGE.reference_of(rows[0]), -1):
			world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
			var rejected: bool = await _warehouse_confirm()
			world.equipment_collections.test_save_writer = Callable()
			check(rejected and _ledger(held) == before and _message_on_screen().contains("저장 실패"), "blocked write keeps all 21 units and the previous save")
		if await _warehouse_pop_up("bag", STORAGE.reference_of(rows[0]), -1) and await _warehouse_confirm():
			await _save_worker()
			evidence["held_transfer"] = [_count(held), world.warehouse.stacks.get(brave, 0), _message_on_screen()]
			check(_count(held) == 0 and world.warehouse.stacks.get(brave, 0) == 21, "all 21 held potions go to the warehouse")
			var stored_lots: Array = view.rows("store").filter(func(row: Dictionary) -> bool: return row.name == brave)
			if check(stored_lots.size() == 1 and stored_lots[0].count == 21, "one original storage receipt owns the 21 deposited units"):
				if await _warehouse_pop_up("store", STORAGE.reference_of(stored_lots[0]), 2) and await _warehouse_confirm():
					await _save_worker()
					check(_stock_pair(brave) == [23, 19], "partial retrieval returns the same original ID without duplicating held stock")
				if await _warehouse_pop_up("store", STORAGE.reference_of(stored_lots[0]), -1) and await _warehouse_confirm():
					await _save_worker()
					check(_stock_pair(brave) == [42, 0] and _count(held) == 0, "MAX returns the remaining 19")
	var native_id: String = str(_ids(brave)[0])
	if await _warehouse_pop_up("bag", brave + "@@@" + native_id, 2) and await _warehouse_confirm():
		await _save_worker()
		check(int(world.warehouse.stacks.get(brave, 0)) >= 2, "native comparison stack accepts a partial deposit")
	if not await _storage_tab(view, "bag", "etc"): return
	var materials: Array = view.rows("bag").filter(func(row: Dictionary) -> bool: return row.name == material)
	if check(materials.size() == 1 and materials[0].count == 5, "normal comparison material 5"):
		if await _warehouse_pop_up("bag", STORAGE.reference_of(materials[0]), -1):
			check(ui.drop_confirm_popup().last_result.get("picture", false), "worn weapon material review shows its original icon")
		if ui.drop_confirm_is_open() and await _warehouse_confirm():
			await _save_worker()
			var stored: Array = view.rows("store").filter(func(row: Dictionary) -> bool: return row.name == material)
			if check(_count(material) == 0 and stored.size() == 1 and stored[0].count == 5, "normal comparison material deposits 5"):
				if await _warehouse_pop_up("store", STORAGE.reference_of(stored[0]), -1) and await _warehouse_confirm():
					await _save_worker()
					check(_count(material) == 5 and int(world.warehouse.stacks.get(material, 0)) == 0, "normal comparison material returns 5")
	var hides: Array = view.rows("bag").filter(func(row: Dictionary) -> bool: return row.name == leather)
	if check(hides.size() == 1, "original leather appears in the material tab") and await _warehouse_pop_up("bag", STORAGE.reference_of(hides[0]), -1):
		check(ui.drop_confirm_popup().last_result.get("picture", false), "leather review shows its original icon")
		if await _warehouse_confirm(): await _save_worker()
		check(_stock_pair(leather) == [0, 1], "leather single unit deposits")
	var box_record: Dictionary = world._find_catalog_item_record(LEGACY_BOX)
	check(str(box_record.get("sourceId", "")) == str(LEGACY_BOX_ID) and SOURCE.row("ItemClass", LEGACY_BOX_ID).IsStorable == false, "the old plain catalog box has an exact storage-restricted ItemClass")
	check(not view.rows("bag").any(func(row: Dictionary) -> bool: return row.name == LEGACY_BOX), "the box is omitted from the warehouse deposit grid")
	if await _warehouse_pop_up("store", LEGACY_BOX, 1) and await _warehouse_confirm():
		await _save_worker()
		check(_stock_pair(LEGACY_BOX) == [2, 0], "a restricted old box already in storage can still be retrieved")
	var reusable_id: String = str(_ids(reusable)[0])
	if await _hit(_slot(view, "bag", reusable + "@@@" + reusable_id), "original quest reusable scroll"):
		check(not ui.drop_confirm_is_open() and _message_on_screen().contains("사용 조건") and _count(reusable) == 1, "reusable scroll keeps its historical ownership and refuses conversion to storage")
	if await _storage_tab(view, "bag", "equip") and await _storage_tab(view, "store", "equip"):
		await _bulk(view, "bag")
		check(_stock_pair(boots) == [0, 2], "bulk deposit moves both physical boots")
		await _bulk(view, "store")
		check(_stock_pair(boots) == [2, 0], "bulk retrieval returns both physical boots")
	check(await _hit(_button_for(view._scene, "_close_requested", []), "close the authored warehouse"), "warehouse closes")

func _bulk(view: RefCounted, side: String) -> void:
	var rebuilds: Array = []
	var watch: Callable = func(node: Node) -> void:
		if node.get("source_member") == STORAGE.ROOT: rebuilds.append(node.get_instance_id())
	var coordinates: Node = ui._coordinates
	coordinates.child_entered_tree.connect(watch)
	if await _hit(_button_for(view._scene, "_batch_requested", [side]), "authored bulk button " + side):
		var review: Node = world.hud.get_node_or_null("Root/TwilightConfirmation")
		if check(is_instance_valid(review), "authored bulk review") and await _hit(review.confirm_button, "authored bulk confirmation"):
			await _save_worker()
			evidence["bulk_rebuilds_" + side] = rebuilds.size()
			check(rebuilds.size() == 1, "a batch presents the updated grids once")
	coordinates.child_entered_tree.disconnect(watch)

func _probe_video_store(names: Dictionary) -> void:
	var view: RefCounted = ui._store_window
	for item_id: int in [BRAVE, GREEN, CASTLE]:
		var row_name: String = names[item_id]
		var raw_name: String = "[원본 보상] " + str(SOURCE.row("ItemClass", item_id).Name)
		var all_rows: Array = view.bag_rows().filter(func(row: Dictionary) -> bool: return row.name in [row_name,raw_name])
		evidence["store_rows_" + str(item_id)] = all_rows.map(func(row: Dictionary) -> Array: return [row.name, row.count, row.instance_id])
	var green: Array = evidence.store_rows_380
	if check(green.size() == 1 and green[0][1] == 10, "shop groups the two equal older green potion lots into the real quantity"):
		var item: String = green[0][0]
		var id: String = green[0][2]
		var other_id: String = str(_ids(item)[1])
		world._set_item_locked(item + "@@@" + other_id, true)
		view.refresh()
		await frames()
		if await _hit(await _bag_slot(view, _exact_bag_index(view, item, other_id)), "locked green reward lot"):
			check(not view.calculator.is_open() and _message_on_screen().contains("잠긴"), "a locked original lot stays separate and refuses sale")
		world._set_item_locked(item + "@@@" + other_id, false)
		view.refresh()
		await frames()
		var prior: Array = _ledger(item)
		world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
		var submitted: bool = await _sell_from_slot(view, item, id, 3, 10)
		world.equipment_collections.test_save_writer = Callable()
		check(submitted and not view.last_sale.get("ok", false) and _ledger(item) == prior and _message_on_screen().contains("저장"), "failed reward sale preserves quantities, adena and the durable save")
		if not await _hit(_button_for(view._scene, "_close_requested", []), "close buyer after rejected save"): return
		world._load_game(true)
		await frames()
		check(_ledger(item) == prior and not world.source_shop.save_blocked, "reloading the same character clears the interrupted sale without changing stock")
		if not await _open_trade(): return
		view = ui._store_window
		var gold: int = world.gold
		if await _sell_from_slot(view, item, id, 3, 10, true):
			await _save_worker()
			check(_count(item) == 7 and world.gold == gold + 60, "sell three grouped green potions at original BuyList #9361")
		if await _sell_from_slot(view, item, id, -1, 7):
			await _save_worker()
			check(_count(item) == 0 and world.gold == gold + 200, "MAX sells all seven remaining green potions once")
	var castle: Array = evidence.store_rows_19423
	if check(castle.size() == 1 and castle[0][1] == 2, "castle potion #19423 remains separate") and await _hit(await _bag_slot(view, _exact_bag_index(view, castle[0][0], castle[0][2])), "castle potion of the same display name"):
		check(not view.calculator.is_open() and _message_on_screen().contains("매입 대상") and _count(names[CASTLE]) == 2, "the separate castle ItemClass has no BuyList sale")
	await _hit(_button_for(view._scene, "_close_requested", []), "close authored buyer")

func _probe_purchase() -> void:
	var npc: Dictionary = {}
	for placed: Dictionary in world.field_map.data.get("npc_spawn", []):
		if "shop" in placed.get("source523_actions", []) and str(placed.get("name", "")).contains("잡화상인"):
			npc = placed
			break
	if not check(not npc.is_empty(), "installed Giran has an original general merchant"): return
	world.hud.open_npc_shop(str(npc.id))
	await frames()
	var window: RefCounted = ui._store_window
	if not check(window.is_open() and not window.goods().is_empty(), "general merchant exposes purchase rows"): return
	for index: int in mini(4, window.goods().size()):
		var quote: Dictionary = world.source_shop.quote_merchant(int(window.goods()[index].id), 2)
		if not quote.get("ok", false): continue
		var button: Control = _button_for(window._scene, "_buy_requested", [index])
		if button == null or not root.get_visible_rect().has_point(center(button)): continue
		var gold: int = world.gold
		var before: int = _count(str(quote.name))
		if not await _hit(button, "original purchase entry"): return
		var calc: RefCounted = window.calculator
		if not check(calc.is_open(), "purchase opens the authored keypad"): return
		if not await _hit(_calc_button(calc, "Nd_Keypad/Btn_No_2"), "purchase quantity two"): return
		if await _hit(_calc_button(calc, "Btn_Select"), "original purchase confirm"):
			await _save_worker()
			check(_count(str(quote.name)) == before + 2 and world.gold == gold - int(quote.payment.amount), "the actual two-unit purchase pays its displayed quote")
		return
	check(false, "a visible original purchase row can price and supply two units")
