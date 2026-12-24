extends "res://tests/original_trade_actions_main_audit.gd"
## User requests of 2026-12-24: the warehouse shows the bag's worn mark (E) on
## exactly the worn copy, and a merchant lists only what it really buys. Actual
## Main with the 523 pack at 2000x897, by touch: two copies of one item with
## one worn, a locked and an enhanced copy, a blessed stack, an item off the
## original BuyList, and nothing to sell (UIErrorText 5201). The list is held
## against the sale itself in both directions, and automatic sale refuses what
## the list hides. `--shots=<absolute dir>` keeps pictures (GL only).
const SELLABLE := preload("res://scripts/shop/sellable523.gd")
const SALE_OWNER := preload("res://scripts/shop/local_buyback.gd")
const DROP := preload("res://scripts/loot/patch523_monster_drops.gd")
var pack_ran: bool = false
var boots: String = ""
var stone: String = ""
const STONE := 323353
const SHARD := 111573 # [재료] 영혼석 파편 (각인): BuyList, storable, weightless

func run() -> void:
	root.size = Vector2i(2000, 897)
	snapshot_user("user://")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	await frames(10)
	if check(QA.enter_game(world, "기사"), "normal Main entry") and PRESENCE.definitions() and is_instance_valid(world.hud.original_main_ui_controller):
		await QA.wait_for_aden_source(self, world)
		await frames(10)
		ui = world.hud.original_main_ui_controller
		await _exercise()
	print("SELLABLE_LIST_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "worn mark in the warehouse and the sellable-only list by touch")))
	world.queue_free()
	await frames()
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func shot(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with("--shots="): continue
		await frames(6)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(arg.trim_prefix("--shots=").path_join(label + ".png"))

func _exercise() -> void:
	for item_id: int in [BOOTS, POTION, UNSALEABLE_SCROLL, STONE, SHARD]:
		var rec: Dictionary = world.source_item_definition(item_id).get("native_record", {})
		if world._catalog_item_from_source_id(str(rec.get("sourceId", ""))).is_empty(): world.catalog_db["아이템"].append(rec)
	world._index_catalog_item_sources()
	boots = str(world.source_item_definition(BOOTS).native_record.name)
	if not check(SUPPLY.commit(world, [
		{"item_class_id":BOOTS, "amount":4, "bless_raw":1, "enchant":0},
		{"item_class_id":BOOTS, "amount":1, "bless_raw":1, "enchant":1},
		{"item_class_id":POTION, "amount":20, "bless_raw":1, "enchant":0},
		{"item_class_id":POTION, "amount":3, "bless_raw":2, "enchant":0},
		{"item_class_id":UNSALEABLE_SCROLL, "amount":2, "bless_raw":1, "enchant":0},
		{"item_class_id":STONE, "amount":2, "bless_raw":1, "enchant":0},
		{"item_class_id":SHARD, "amount":100, "bless_raw":1, "enchant":0},
	], {"kind":"sellable_list_test", "initial_level_origin":"twilight_debug_default_zero"}), "stock: " + str(world.hud.message_label.text)): return
	await _save_worker()
	var copies: Array = _ids(boots).filter(func(id: String) -> bool: return int(world.item_instances[id].get("level", 0)) == 0)
	var worn: String = copies[0]
	world._on_inventory_item_activated(boots + "@@@" + worn)
	await frames(10)
	await _save_worker()
	if not check(copies.size() == 4 and world._is_instance_equipped(worn) and copies.slice(1).all(func(id: String) -> bool: return not world._is_instance_equipped(id)), "one of four equal copies is worn: " + str(world.hud.message_label.text)): return
	# A stone in the second domination slot is worn outside equipped_items.
	world.level = 85
	var stones: Array = world.domination_stones.bag_stones()
	if not check(stones.size() == 2 and world.domination_stones.equip(str(stones[0].instance_id), 1).ok, "one of two domination stones is worn in slot 2"): return
	stone = str(stones[0].instance_id)
	await _save_worker()
	await _warehouse(worn, copies)
	world.hud._close_workspace()
	await frames()
	await _merchant(worn, copies)
	await _purchase_screen()
	pack_ran = true

func _marked(reference: String) -> bool:
	var node: Node = _slot(ui.storage_window(), "bag", reference)
	while node != null and not (node.get("source_nodes") is Dictionary and node.source_nodes.has(8328)): node = node.get_parent()
	return node != null and node.source_nodes[8328].is_visible_in_tree()

func _warehouse(worn: String, copies: Array) -> void:
	if not await _open_storage(): return
	var window: RefCounted = ui.storage_window()
	var rows: Array = window.rows("bag")
	var references: Array = rows.map(func(row: Dictionary) -> String: return STORAGE.reference_of(row))
	check(copies.all(func(id: String) -> bool: return boots + "@@@" + id in references), "all four copies are listed on the bag side")
	var marks: Array = references.filter(func(reference: String) -> bool: return _marked(reference))
	evidence["marks"] = marks
	evidence["bag marks a stone in slot 2"] = world.hud.lineage_inventory_ui._is_item_equipped(str(world.item_instances[stone].name) + "@@@" + stone)
	check(marks == references.filter(func(reference: String) -> bool: return world._is_instance_equipped(reference.get_slice("@@@", 1))) and boots + "@@@" + worn in marks and copies.slice(1).all(func(id: String) -> bool: return not boots + "@@@" + id in marks), "the mark is on exactly the worn copy: %s" % [marks])
	check(marks.any(func(reference: String) -> bool: return reference.ends_with(stone)) and marks.size() == 2, "and on the stone of slot 2, not on its twin")
	await shot("warehouse-worn")
	var before: Array = [world.inventory.duplicate(), world.warehouse.stacks.duplicate(), FileAccess.get_sha256(world.save_path())]
	if await _hit(_slot(window, "bag", boots + "@@@" + worn), "worn copy"):
		check(not ui.drop_confirm_is_open() and str(world.hud.message_label.text) == "장착을 해제한 뒤 보관하세요" and [world.inventory, world.warehouse.stacks, FileAccess.get_sha256(world.save_path())] == before, "the worn copy stays and the reason is shown: " + str(world.hud.message_label.text))
	if await _hit(_slot(window, "bag", boots + "@@@" + str(copies[1])), "free copy"):
		check(ui.drop_confirm_is_open() and await _warehouse_confirm() and world.warehouse.instances.has(copies[1]), "a copy that is not worn is stored")
		await _save_worker()
	if not await _hit(_button_for(window._scene, "_batch_requested", ["bag"]), "모두 맡기기"): return
	var review: Node = world.hud.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(review), "모두 맡기기 asks"): return
	var free: int = window.rows("bag").filter(func(row: Dictionary) -> bool: return not row.get("worn", false)).size()
	check(str(review._pages[0]).begins_with("%d개" % free), "it counts what moves (%d): %s" % [free, review._pages[0]])
	await _hit(review.confirm_button, "confirm 모두 맡기기")
	await frames(8)
	await _save_worker()
	check(world._is_instance_equipped(worn) and world.item_instances.has(worn) and window.rows("bag").all(func(row: Dictionary) -> bool: return row.get("worn", false)), "only worn gear is left on the bag side")
	if await _hit(_button_for(window._scene, "_batch_requested", ["store"]), "모두 찾기"):
		await _hit(world.hud.get_node("Root/TwilightConfirmation").confirm_button, "confirm 모두 찾기")
		await frames(8)
		await _save_worker()
	check(copies.all(func(id: String) -> bool: return world.item_instances.has(id)), "every copy is back in the bag")

func _open_trade() -> bool:
	for npc: Dictionary in world.field_map.data.get("npc_spawn", []):
		if not "buyback" in npc.get("source523_actions", []): continue
		world.player.global_position = Vector2(float(npc.position[0]) + 40.0, float(npc.position[1]))
		world._open_town_npc_function(npc)
		await frames()
		return check(ui.store_window_is_open() and ui._store_window.sells(), "the original merchant window opens and buys")
	return check(false, "the start town places a buyer")

## A merchant with goods (audit trade-11, trade-13): the bundle count and the
## owned count never share their place, and a 소지품 tab keeps Max 49.9/82.9%.
func _purchase_screen() -> void:
	for npc: Dictionary in world.field_map.data.get("npc_spawn", []):
		if not "shop" in npc.get("source523_actions", []) or str(npc.get("name", "")).contains("잡화상인"): continue
		world.player.global_position = Vector2(float(npc.position[0]) + 40.0, float(npc.position[1]))
		world._open_town_npc_function(npc)
		await frames()
		var window: RefCounted = ui._store_window
		if window == null or not window.is_open() or not window._goods.any(func(entry: Dictionary) -> bool: return int(entry.bundle) > 1): continue
		evidence["bundle merchant"] = npc.name
		var both: int = 0
		for entry: Dictionary in window._goods:
			for owned: int in [0, 7]:
				var label: Dictionary = window._owned_label(entry, owned)
				if label.get("visible", true) and (int(entry.bundle) > 1 or owned == 0): both += 1
		check(both == 0, "no row shows two numbers in one place or a bare 0")
		await shot("bundle-merchant")
		var max_shown: Callable = func() -> bool: return is_instance_valid(window.weight_max.scene) and window.weight_max.scene.is_visible_in_tree()
		check(max_shown.call(), "Max 49.9 / 82.9% are there")
		if await _hit(_button_for(window._scene, "_set_tab", ["all"]), "소지품 tab at a merchant with goods"):
			check(max_shown.call() and window._tab == "all" and not window.bag_rows().is_empty(), "they stay after a 소지품 tab is chosen")
			window.refresh()
			check(max_shown.call(), "and after the window redraws")
		window.close()
		return
	check(false, "a merchant in the start town sells bundles")

## The list and the sale agree in both directions.
func _agrees(window: RefCounted, label: String) -> void:
	var shown: Array = window.bag_rows().map(func(row: Dictionary) -> String: return STORAGE.reference_of(row))
	var wrong: Array = []
	var hidden: Dictionary = {}
	for row: Dictionary in STORE.rows_of(world.inventory, world.item_instances, world):
		var reference: String = STORAGE.reference_of(row)
		var sale: Dictionary = SELLABLE.decide(world, row, window._diamonds)
		if sale.ok != (reference in shown): wrong.append([reference, sale.reason])
		if not sale.ok:
			hidden[reference.get_slice(" · ", 0) + "@" + str(row.get("level", ""))] = sale.reason
			check(not world.inventory_automation.sale_refusal(str(row.name), str(row.instance_id)).is_empty(), "automatic sale refuses it too: " + reference)
	evidence["hidden " + label] = hidden
	check(wrong.is_empty() and not hidden.is_empty(), "list and sale agree (%s): %s" % [label, wrong])

func _merchant(worn: String, copies: Array) -> void:
	var locked: String = str(copies[2])
	var free: String = str(copies[3])
	world._set_item_locked(boots + "@@@" + locked, true)
	# 축복 부여 on a normal piece: only the owned copy's own state says so.
	if not SUPPLY.commit(world, [{"item_class_id":BOOTS, "amount":1, "bless_raw":1, "enchant":0}], {"kind":"sellable_list_test", "initial_level_origin":"twilight_debug_default_zero"}): return
	await _save_worker()
	var blessed: String = _ids(boots).filter(func(id: String) -> bool: return not id in copies and int(world.item_instances[id].get("level", 0)) == 0)[0]
	check(world.source_shop.sale_quote(boots, 1, blessed).ok, "the extra copy sells while it is normal")
	world.item_instances[blessed]["bless_state"] = "blessed"
	world.mark_ownership_changed()
	check(int(world.item_instances[blessed].record.get("source_bless_raw", 1)) == 1 and not world.source_shop.sale_quote(boots, 1, blessed).ok and not world.inventory_automation.sale_quote(boots, 1, blessed, world.inventory, world.item_instances, 0, false).ok, "a piece blessed only on its own state is refused: " + str(world.source_shop.sale_quote(boots, 1, blessed).get("reason", "")))
	if not await _open_trade(): return
	var window: RefCounted = ui._store_window
	_agrees(window, "stock")
	var shown: Array = window.bag_rows().map(func(row: Dictionary) -> String: return STORAGE.reference_of(row))
	check(boots + "@@@" + free in shown and not boots + "@@@" + worn in shown and not boots + "@@@" + locked in shown, "of equal copies only the free one is listed")
	check(not shown.any(func(reference: String) -> bool: return reference.contains("축복") or reference.contains("원본#%d" % UNSALEABLE_SCROLL)) and not _ids(boots).any(func(id: String) -> bool: return int(world.item_instances[id].get("level", 0)) > 0 and boots + "@@@" + id in shown), "blessed, enhanced and unlisted items are hidden: %s" % [shown])
	await shot("sell-list")
	var gold: int = world.gold
	if await _trade_tab(window, "equip") and await _sell_from_slot(window, boots, free, -1, 1):
		await _save_worker()
		check(not world.item_instances.has(free) and world.gold > gold and world.item_instances.has(worn) and world.item_instances.has(locked), "the listed copy sells, the worn and the locked one stay")
	# Everything left is locked: nothing to sell.
	for row: Dictionary in STORE.rows_of(world.inventory, world.item_instances, world): world._set_item_locked(STORAGE.reference_of(row), true)
	window.close()
	world.hud.message_label.text = ""
	if await _open_trade():
		check(window.bag_rows().is_empty() and str(world.hud.message_label.text) == str(SOURCE.row("UIErrorTextData_Korean", 5201).Description), "an empty list says so in the original words: " + str(world.hud.message_label.text))
		await shot("sell-empty")
	window.close()
	world.ui_preferences.item_locks.clear()
	await _automatic()
	await _cost(window)

## Automatic sale and deposit by name take only units without a receipt; the
## receipted rest is skipped with a reason and never fails the whole plan.
func _automatic() -> void:
	var shard: String = str(world.source_item_definition(SHARD).native_record.name)
	var potion: String = str(world.source_item_definition(POTION).native_record.name)
	var auto: RefCounted = world.inventory_automation
	for name: String in [shard, potion]: world.loot_catalog.by_name[name] = world._find_catalog_item_record(name)
	check(_count(shard) == 100 and _ids(shard).size() == 1, "100 receipted shards")
	evidence["owner on a debit by name"] = _name_debit(auto, shard)
	check(not str(evidence["owner on a debit by name"]).ends_with(": "), "a debit by name alone is what the stack owner refuses")
	for mode: String in ["sell", "deposit"]:
		var added: Dictionary = auto.set_target(mode, shard, "", true)
		if not check(added.ok, mode + " rule for shards: " + str(added.get("reason", ""))): return
		var plan: Dictionary = auto.preview(mode)
		check(plan.ok and plan.cart.is_empty() and plan.skipped.size() == 1 and str(plan.skipped[0]).contains("직접"), mode + ": a fully receipted stack is skipped with a reason: %s" % [plan.get("skipped", plan.get("reason", ""))])
		world.inventory[shard] = _count(shard) + 30
		world.mark_ownership_changed()
		var gold: int = world.gold
		plan = auto.preview(mode)
		var done: Dictionary = auto.execute(mode, str(plan.get("stamp", "")))
		await _save_worker()
		check(done.ok and _count(shard) == 100 and _rest_of(shard) == 100 and (world.gold > gold if mode == "sell" else int(world.warehouse.stacks.get(shard, 0)) == 30), mode + ": the 30 older units move, the 100 receipted ones stay: %s" % [done.get("reason", plan.get("cart", []))])
		auto.set_target(mode, shard, "", false)

func _rest_of(item: String) -> int:
	return _ids(item).reduce(func(sum: int, id: String) -> int: return sum + int(world.item_instances[id].get(STACK.QUANTITY, 0)), 0)

func _name_debit(auto: RefCounted, item: String) -> String:
	var bag: Dictionary = world.inventory.duplicate(true)
	var things: Dictionary = world.item_instances.duplicate(true)
	var quote: Dictionary = auto.sale_quote(item, 5, "", bag, things, 0, false)
	if not quote.ok: return "quote: " + str(quote.reason)
	SALE_OWNER.apply(quote, bag, things, 0)
	return "owner: " + STACK.state_error(bag, things, world.consumable_service.export_state(), world.warehouse.snapshot(), world._ground_drops_snapshot(), world.dormant_character_items())

## 312 different rows (ConstantData 851, the largest original bag) in the real
## window: every tab with the filter and, as a merchant that does not buy,
## without it. A second pass and later tabs reuse the answers of equal items.
func _cost(window: RefCounted) -> void:
	for id: int in range(233, 40000):
		if world.inventory.size() >= 312: break
		var record: Dictionary = world.source_item_definition(id).get("native_record", {})
		if record.is_empty() or world._needs_physical_item(record) or not STORE.RETIRED_ITEMS.record(record) == false or world.inventory.has(str(record.name)): continue
		if world._catalog_item_from_source_id(str(record.sourceId)).is_empty(): world.catalog_db["아이템"].append(record)
		world.inventory[str(record.name)] = 5
	world._index_catalog_item_sources()
	world.mark_ownership_changed()
	if not await _open_trade(): return
	var npc: Array = [window._npc_buyback, window.npc_name]
	var times: Dictionary = {}
	for round_index: int in 3:
		for filtered: bool in [false, true]:
			window._npc_buyback = filtered and npc[0]
			window.npc_name = npc[1] if filtered else ""
			for tab: String in ["all", "equip", "consume", "etc"]:
				if filtered and tab == "all" and round_index == 0: window._sellable.clear()
				var started: int = Time.get_ticks_usec()
				window._load_bag_rows(world) if window._tab == tab else window._set_tab(tab)
				(times.get_or_add("%s %s" % [tab, "sellable" if filtered else "all rows"], []) as Array).append(Time.get_ticks_usec() - started)
	evidence["tab_us"] = {"rows":STORE.rows_of(world.inventory, world.item_instances, world).size(), "answers":window._sellable.size(), "times":times}
	window._npc_buyback = npc[0]
	window.npc_name = npc[1]
	window._set_tab("all")
	_agrees(window, "312 rows")
