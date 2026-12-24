extends "res://tests/original_trade_actions_main_audit.gd"
## Automatic sale and deposit of what a player really holds: 523 stacks with
## receipts from the floor, a merchant, a craft, a box, on their own and mixed
## with units kept by count alone, and 523 gear by its ID. Actual Main with the 523 pack: real floor drops, whole
## plans through one save each, what is kept, a locked stack, a refused write
## and a reload. The part a rule keeps is split off by the stack owner.
const NEARBY := preload("res://tests/hud_pickup_nearby_test.gd")
const DROPS := preload("res://scripts/loot/patch523_monster_drops.gd")
const SHARD := 111573 # [재료] 영혼석 파편 (각인): BuyList, storable
const STONE := 323353
const QUESTION := preload("res://scripts/ui/auto_sale_question.gd")
const BACK := preload("res://scripts/ui/back_key.gd")
const HIDE := 366 # 가죽
const BOX := 146004 # 아인하사드의 성장 물약 상자: 전투 강화의 주문서 #859 ×6
const ORIGIN := {"kind":"auto_native_stacks_test", "initial_level_origin":"twilight_debug_default_zero"}
var pack_ran: bool = false
var auto: RefCounted
var shard: String = ""
var boots: String = ""
var unit: int = 0

func run() -> void:
	root.size = Vector2i(2000, 897) if "--shots=" in "".join(OS.get_cmdline_user_args()) else Vector2i(1280, 720)
	snapshot_user("user://")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	await frames(10)
	if check(QA.enter_game(world, "기사"), "normal Main entry") and PRESENCE.definitions():
		await QA.wait_for_aden_source(self, world)
		await frames(10)
		await _exercise()
		pack_ran = true
	print("AUTO_NATIVE_STACKS_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "automatic sale and deposit of receipted 523 stacks")))
	world.queue_free()
	await frames()
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

## One unit from an original monster's own drop row, picked up from the floor.
func _loot(id: int) -> bool:
	var helper: SceneTree = NEARBY.new()
	var entry: Dictionary = helper.proven_entry(id)
	helper.free()
	if not check(not entry.is_empty(), "%d has an original drop row" % id): return false
	var view: Button = world._spawn_ground_drop(str(entry.item_name), world.player.global_position, 1, "", DROPS.ground_metadata(entry))
	if not check(is_instance_valid(view), "%d lies on the floor" % id): return false
	view.visible_since = Time.get_ticks_msec() - 1000
	var taken: bool = world._collect_ground_drop(view)
	await _save_worker()
	return check(taken, "%d is picked up: %s" % [id, world.hud.message_label.text])

func _give(id: int, amount: int) -> bool:
	var ok: bool = SUPPLY.commit(world, [{"item_class_id":id, "amount":amount, "bless_raw":1, "enchant":0}], ORIGIN)
	world._refresh_inventory_hud()
	await _save_worker()
	return ok

## Units the receipts of one side hold.
func _receipted(side: Dictionary, item: String) -> int:
	return side.values().reduce(func(sum: int, entry: Dictionary) -> int: return sum + (int(entry.get(STACK.QUANTITY, 0)) if entry.get("name") == item and entry.has(STACK.RECEIPT) else 0), 0)

## [bag count, of it receipted, warehouse count, of it receipted]
func _sides(item: String) -> Array:
	return [_count(item), _receipted(world.item_instances, item), int(world.warehouse.stacks.get(item, 0)), _receipted(world.warehouse.instances, item)]

## The same four numbers as the save file holds them.
func _filed(item: String) -> Array:
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	return [int(file.inventory.get(item, 0)), _receipted(file.item_instances, item), int(file.warehouse.stacks.get(item, 0)), _receipted(file.warehouse.instances, item)]

func _proven() -> String:
	return STACK.state_error(world.inventory, world.item_instances, world.consumable_service.export_state(), world.warehouse.snapshot(), world._ground_drops_snapshot(), world.dormant_character_items())

func _run_plan(mode: String) -> Dictionary:
	var plan: Dictionary = auto.preview(mode)
	var done: Dictionary = auto.execute(mode, str(plan.get("stamp", "")))
	await _save_worker()
	return done.merged({"plan":plan.get("reason", plan.get("cart", [])), "skipped":plan.get("skipped", [])})

func _reload(expected: Array, label: String) -> void:
	check(_proven().is_empty(), label + ": the stack owner accepts what is held: " + _proven())
	check(world._save_game(true) == OK, label + ": save")
	world._load_game(true)
	await frames(6)
	check(_sides(shard) == expected and _proven().is_empty(), "%s: the same after a reload: %s, wanted %s %s" % [label, _sides(shard), expected, _proven()])

func _clear(mode: String) -> void:
	check(auto.clear(mode).ok, "clear the %s rules" % mode)

func _exercise() -> void:
	auto = world.inventory_automation
	shard = str(world.source_item_definition(SHARD).native_record.name)
	boots = str(world.source_item_definition(BOOTS).native_record.name)
	unit = int(world.source_shop.buy_list_price(SHARD, 1).get("unit", 0))
	if not await _loot(SHARD) or not await _give(SHARD, 99) or not check(_sides(shard) == [100, 100, 0, 0] and unit > 0, "100 receipted shards at %d adena: %s" % [unit, _sides(shard)]): return
	await _by_touch()
	evidence["boots in the older loot table"] = world.loot_catalog.by_name.has(boots)
	await _whole_plan()
	await _sale()
	await _deposit()
	await _together()
	await _mixed_kinds()
	await _every_source()
	await _two_receipts()
	await _left_alone()
	await _refused_write()
	await _worn_stone()
	await _asked_once()

func _dialog() -> Control:
	var open: Node = world.hud.get_node_or_null("Root/TwilightConfirmation")
	return open if is_instance_valid(open) and not open.is_queued_for_deletion() else null

## Real taps where a player registers a dropped stack: the settings window, and
## the 자동 row of the warehouse screen shown without the original UI. That list
## carries the receipted stack's ID; the rule is made for the name, or the next
## pickup's stack would be left out.
func _by_touch() -> void:
	var hud: Node = world.hud
	hud.open_inventory_automation_settings("sell")
	await frames(8)
	var window: Control = hud.transaction_view
	var at: int = window.source_rows.map(func(row: Dictionary) -> int: return int(row.ItemClassID)).find(SHARD)
	if check(at >= 0, "the settings window offers the shard for sale"):
		window.list.select(at)
		window._select(at)
		await frames(3)
		for scroll: Node in window.find_children("*", "ScrollContainer", true, false): if scroll.is_ancestor_of(window.register): scroll.ensure_control_visible(window.register)
		await frames(3)
		if await _hit(window.register, "등록"):
			var saved: Array = JSON.parse_string(FileAccess.get_file_as_string(world.save_path())).inventory_automation.sell
			check(auto.contains("sell", shard, "") and saved.size() == 1 and saved[0].name == shard, "등록 saves a rule for the dropped stack: " + str(hud.message_label.text))
	_clear("sell")
	hud._close_workspace()
	await frames(5)
	hud._open_window("warehouse", "확인", "확인")
	var screen: Control = preload("res://scripts/ui/renewal_warehouse.gd").new()
	hud.workspace.mount(screen)
	screen.configure(hud)
	hud.transaction_view = screen
	await frames(8)
	var index: int = -1
	for line: int in screen.entries.size(): if screen.entries[line].name == shard: index = line
	if not check(index >= 0 and not str(screen.entries[index].get("instance_id", "")).is_empty(), "the list shows the receipted stack"): return
	screen.listing.select(index)
	screen._selected(index)
	var row: Control = screen.auto_controls
	row.keep.value = 90
	await frames(3)
	if not await _hit(row.select_button, "자동 처리 등록"): return
	check(row.keep.editable and auto.state.deposit.size() == 1 and auto.state.deposit[0].id == "" and int(auto.state.deposit[0].keep) == 90 and row.selected_label.text.contains("자동 처리 중"), "자동 처리 등록 makes a rule for its name: %s %s" % [auto.state.deposit, hud.message_label.text])
	if await _hit(row.get_node("AutoActions/AutoFill"), "자동 담기") and check(_dialog() != null and "\n".join(_dialog()._pages).contains("×10"), "the cart asks for the 10 units above the 90 kept"):
		await _hit(_dialog().confirm_button, "모두 맡기기")
		await frames(8)
		await _save_worker()
		check(_sides(shard) == [90, 90, 10, 10], "and stores them: %s" % [_sides(shard)])
	_clear("deposit")
	hud._close_workspace()
	await frames(5)
	for id: String in world.warehouse.instances.keys(): world._warehouse_transfer(shard, 10, "withdraw", id)
	world._refresh_inventory_hud()
	await _save_worker()
	check(_sides(shard) == [100, 100, 0, 0], "100 in the bag again: %s" % [_sides(shard)])

## Gear by ID and a receipted stack in one plan.
func _whole_plan() -> void:
	if not await _loot(BOOTS) or not await _loot(BOOTS): return
	var ids: Array = _ids(boots)
	if not check(ids.size() == 2, "two dropped boots"): return
	var gear: Dictionary = auto.set_target("sell", boots, ids[0], true)
	check(gear.ok, "a dropped 523 piece can be registered: " + str(gear.get("reason", "")))
	var stack: Dictionary = auto.set_target("sell", shard, "", true, 40)
	check(stack.ok, "a dropped 523 stack can be registered: " + str(stack.get("reason", "")))
	var price: int = int(world.source_shop.buy_list_price(BOOTS, 1).unit)
	var gold: int = world.gold
	var done: Dictionary = await _run_plan("sell")
	evidence["whole plan"] = [done, world.gold - gold, _sides(shard)]
	check(done.ok and world.gold == gold + price + 60 * unit and not world.item_instances.has(ids[0]) and world.item_instances.has(ids[1]) and _sides(shard) == [40, 40, 0, 0], "both sell in one plan, 40 shards are kept: %s, gold +%d of %d, %s" % [done, world.gold - gold, price + 60 * unit, _sides(shard)])
	await _reload([40, 40, 0, 0], "sale")
	_clear("sell")

func _sale() -> void:
	# 30 older units beside the 40 receipted ones.
	world.inventory[shard] = _count(shard) + 30
	world.mark_ownership_changed()
	check(auto.set_target("sell", shard, "", true, 25).ok, "sell all but 25")
	var gold: int = world.gold
	var done: Dictionary = await _run_plan("sell")
	if not check(done.ok and world.gold == gold + 45 * unit and _sides(shard) == [25, 25, 0, 0], "30 older and 15 receipted units sell: %s %s" % [done, _sides(shard)]): return
	check(auto.set_target("sell", shard, "", true, 0).ok, "sell all")
	# A locked stack stays.
	world._set_item_locked(shard + "@@@" + str(_ids(shard)[0]), true)
	gold = world.gold
	done = await _run_plan("sell")
	check(not done.ok and world.gold == gold and _sides(shard) == [25, 25, 0, 0] and not done.skipped.is_empty(), "a locked stack stays, with a reason: %s" % [done.skipped])
	world.ui_preferences.item_locks.clear()
	done = await _run_plan("sell")
	check(done.ok and world.gold == gold + 25 * unit and _sides(shard) == [0, 0, 0, 0], "the last units sell: %s" % [_sides(shard)])
	await _reload([0, 0, 0, 0], "sold out")
	_clear("sell")

func _deposit() -> void:
	if not check(await _give(SHARD, 100), "100 shards again"): return
	check(auto.set_target("deposit", shard, "", true, 0).ok, "store all")
	var done: Dictionary = await _run_plan("deposit")
	check(done.ok and _sides(shard) == [0, 0, 100, 100], "a whole receipted stack is stored: %s %s" % [done, _sides(shard)])
	await _reload([0, 0, 100, 100], "stored")
	if not check(await _give(SHARD, 80), "80 more"): return
	world.inventory[shard] = _count(shard) + 30
	world.mark_ownership_changed()
	check(auto.set_target("deposit", shard, "", true, 50).ok, "store all but 50")
	done = await _run_plan("deposit")
	check(done.ok and done.get("cart", []).size() == 1 and int(done.cart[0].quantity) == 60 and _sides(shard) == [50, 50, 160, 130], "30 older and 30 receipted units are stored, 50 kept: %s %s" % [done, _sides(shard)])
	await _reload([50, 50, 160, 130], "split")
	_clear("deposit")

func _schedule(store: bool, sell: bool) -> Dictionary:
	var done: Dictionary = auto.maintenance.schedule_stock(store, sell, auto.maintenance.schedule_settings())
	await _save_worker()
	return done

## Maintenance and schedule: deposit and sale share one save.
func _together() -> void:
	if not await _loot(BOOTS): return
	var piece: String = _ids(boots)[0]
	check(auto.set_target("deposit", shard, "", true, 0).ok and auto.set_target("sell", boots, piece, true).ok, "store shards, sell a piece")
	var gold: int = world.gold
	var held: Array = _sides(shard)
	var done: Dictionary = await _schedule(true, true)
	check(done.ok and _sides(shard) == [0, 0, held[2] + held[0], held[3] + held[1]] and not world.item_instances.has(piece) and world.gold > gold, "the schedule stores the stack and sells the piece at once: %s %s" % [done, _sides(shard)])
	# The same name in both lists: what the deposit splits is not sold as well.
	if not check(await _give(SHARD, 60), "60 more"): return
	held = _sides(shard)
	check(auto.set_target("deposit", shard, "", true, 20).ok and auto.set_target("sell", shard, "", true, 0).ok, "store all but 20, sell the rest")
	gold = world.gold
	done = await _schedule(true, true)
	check(done.ok and _sides(shard) == [20, 20, held[2] + 40, held[3] + 40] and world.gold == gold, "40 are stored, the 20 left wait for the next run: %s %s" % [done, _sides(shard)])
	done = await _schedule(false, true)
	check(done.ok and _count(shard) == 0 and world.gold == gold + 20 * unit, "which sells them: %s" % [done])
	await _reload([0, 0, held[2] + 40, held[3] + 40], "both")
	_clear("deposit")
	_clear("sell")

## Items kept by count alone beside a receipted stack: until 2026-12-24 the
## stack made the save, and with it the whole plan, fail.
func _mixed_kinds() -> void:
	for sample: Array in [["deposit", 6411], ["sell", 767]]:
		var mode: String = sample[0]
		var record: Dictionary = world.source_item_definition(sample[1]).get("native_record", {})
		if world._catalog_item_from_source_id(str(record.get("sourceId", ""))).is_empty():
			world.catalog_db["아이템"].append(record)
			world._index_catalog_item_sources()
		var plain: String = str(record.name)
		if not check(await _give(SHARD, 40) and _sides(plain) == [0, 0, 0, 0], mode + ": 40 receipted shards"): return
		world.inventory[plain] = 30
		world.mark_ownership_changed()
		var shards: Array = _sides(shard)
		var count_only: Dictionary = auto.set_target(mode, plain, "", true)
		if not check(count_only.ok and auto.set_target(mode, shard, "", true).ok, "%s: both are registered: %s" % [mode, count_only.get("reason", "")]): return
		var gold: int = world.gold
		var worth: int = int(world.source_shop.buy_list_price(sample[1], 1).get("unit", 0))
		var done: Dictionary = await _run_plan(mode)
		if mode == "deposit":
			check(done.ok and _sides(plain) == [0, 0, 30, 0] and _sides(shard) == [0, 0, shards[2] + 40, shards[3] + 40], "one plan stores 30 count-only and 40 receipted units: %s %s %s" % [done, _sides(plain), _sides(shard)])
		else:
			check(done.ok and worth > 0 and _count(plain) == 0 and _count(shard) == 0 and world.gold == gold + 30 * worth + 40 * unit, "one plan sells both: %s, gold +%d of %d" % [done, world.gold - gold, 30 * worth + 40 * unit])
		check(_filed(plain) == _sides(plain) and _filed(shard) == _sides(shard), "%s: the save file holds the same: %s %s" % [mode, _filed(plain), _filed(shard)])
		check(_proven().is_empty(), mode + ": the stack owner accepts what is held: " + _proven())
		_clear(mode)

func _name_of(id: int) -> String:
	return str(world.source_item_definition(id).get("native_record", {}).get("name", ""))

## Registers `item`, keeps `keep` and carries the plan out; the live state and
## the save file must both hold exactly the rest on the other side.
func _carry(item: String, mode: String, keep: int, label: String) -> void:
	var before: Array = _sides(item)
	if not check(before[0] > keep and before[1] == before[0], "%s: %d receipted in the bag: %s" % [label, before[0], before]): return
	var added: Dictionary = auto.set_target(mode, item, "", true, keep)
	if not check(added.ok, "%s: can be registered (%s): %s" % [label, mode, added.get("reason", "")]): return
	var gold: int = world.gold
	var moved: int = before[0] - keep
	var done: Dictionary = await _run_plan(mode)
	var wanted: Array = [keep, keep, before[2] + (moved if mode == "deposit" else 0), before[3] + (moved if mode == "deposit" else 0)]
	check(done.ok and _sides(item) == wanted and (mode == "deposit" or world.gold > gold), "%s: %s moves %d and keeps %d: %s %s, wanted %s" % [label, mode, moved, keep, done.get("reason", ""), _sides(item), wanted])
	check(_filed(item) == wanted and _proven().is_empty(), "%s: the save file holds the same: %s %s" % [label, _filed(item), _proven()])
	_clear(mode)

## Stacks from the floor, a shop, a craft, a box and the diamond shop.
func _every_source() -> void:
	world.level = 85
	world.gold = 100000000
	var picked: String = _name_of(HIDE)
	for unit_index: int in 3: if not await _loot(HIDE): return
	world._refresh_inventory_hud()
	await _carry(picked, "deposit", 1, "picked up")
	var before: Dictionary = world.inventory.duplicate()
	var bought: Dictionary = world.source_shop.buy_merchant(16884, 5, 1)
	await _save_worker()
	var goods: Array = world.inventory.keys().filter(func(item: String) -> bool: return int(world.inventory[item]) > int(before.get(item, 0)))
	if check(bought.ok and goods.size() == 1, "five are bought from a merchant: %s %s" % [bought.get("reason", ""), goods]): await _carry(goods[0], "deposit", 2, "bought")
	# 철 ×10 → 고급 철: ten each, three times.
	if check(await _give(379, 30), "30 철"):
		for craft: int in 3:
			world._patch523_craft_requested("patch523:1772", 1)
			await frames(4)
			await _save_worker()
		check(_count(_name_of(379)) == 0, "three crafts use them: " + str(world.hud.message_label.text))
		await _carry(_name_of(3662), "deposit", 1, "crafted")
	if check(await _give(BOX, 1), "a box"):
		await world._activate_inventory_input(_name_of(BOX))
		await frames(6)
		await _save_worker()
		check(_count(_name_of(BOX)) == 0, "it is opened: " + str(world.hud.message_label.text))
		await _carry(_name_of(859), "deposit", 2, "from a box")
	if check(await _give(767, 20), "20 할파스의 집념"): await _carry(_name_of(767), "sell", 5, "sold")
	# Sold stock is gone for good: the same item comes in again as a new stack.
	if check(await _give(767, 10), "ten more"): await _carry(_name_of(767), "sell", 0, "sold again")

## What automatic sale and deposit must not touch: locked goods, a quest
## reward, and goods paid with diamonds, which no merchant buys.
func _left_alone() -> void:
	world.inventory["다이아"] = 1000
	world.mark_ownership_changed()
	var stone: String = _name_of(549)
	var bought: Dictionary = world.source_shop.buy(1381, 1, 1)
	await _save_worker()
	if check(bought.ok and _count(stone) == 10, "ten 드래곤의 다이아몬드 for diamonds: " + str(bought.get("reason", ""))):
		var refused: Dictionary = auto.set_target("sell", stone, "", true)
		check(not refused.ok and not str(refused.reason).is_empty(), "they can not be registered for sale: " + str(refused.get("reason", "")))
	if not check(await _give(SHARD, 20), "20 shards"): return
	world._set_item_locked(shard, true)
	for mode: String in ["sell", "deposit"]: check(not auto.set_target(mode, shard, "", true).ok, mode + ": a locked item can not be registered")
	world.ui_preferences.item_locks.clear()
	# Rules saved earlier, for the diamond goods and a locked stack.
	var next: Dictionary = auto.state.duplicate(true)
	for item: String in [stone, shard]: next.sell.append({"name":item, "id":"", "keep":0, "identity":auto._identity(item, "")})
	next.deposit.append({"name":shard, "id":"", "keep":0, "identity":auto._identity(shard, "")})
	check(auto.save_settings(next).ok, "older rules")
	world._set_item_locked(shard, true)
	var before: Array = [_sides(stone), _sides(shard), world.gold]
	for mode: String in ["sell", "deposit"]:
		var done: Dictionary = await _run_plan(mode)
		check(not done.ok and not done.skipped.is_empty() and [_sides(stone), _sides(shard), world.gold] == before, "%s leaves them: %s" % [mode, done.skipped])
	check(_filed(stone) == _sides(stone) and _filed(shard) == _sides(shard), "and so does the save file")
	world.ui_preferences.item_locks.clear()
	_clear("sell")
	_clear("deposit")
	await _quest_reward()
	auto.set_target("sell", shard, "", true)
	var sold: Dictionary = await _run_plan("sell")
	check(sold.ok and _count(shard) == 0, "unlocked, the shards sell")
	_clear("sell")

## Every stack a quest pays as "[원본 보상] …" (no use or supplier bound to its
## ItemClass): [quest id, item name, amount].
func _held_rewards() -> Array:
	var service: Variant = world.quest_service
	var found: Array = []
	for row: Dictionary in service.source.quests:
		var quest: Dictionary = service.full(row, false)
		if not quest.get("source_rewards", []).any(func(reward: Dictionary) -> bool: return reward.get("type_name") == "Item" and int(reward.get("Amount", 0)) > 1): continue
		var plan: Dictionary = service.source.reward_plan(quest, world.quest_auto.context)
		if not plan.get("ok", false): continue
		for item: Dictionary in plan.items:
			if item.record.get("source_pending_use", false) and int(item.quantity) > 1: found.append([str(quest.id), str(item.record.name), int(item.quantity)])
	return found

## A stack the quest owner itself pays, held as "[원본 보상] …".
func _quest_reward() -> void:
	var service: Variant = world.quest_service
	var held: Callable = func() -> Array: return world.item_instances.keys().filter(func(id: String) -> bool: return world.item_instances[id].has("quest_reward_receipt") and int(world.item_instances[id].get("source_reward_quantity", 0)) > 1)
	world.quest_auto.refresh_context(world)
	var paid: Array = _held_rewards()
	evidence["held quest stacks"] = [paid.size(), paid.slice(0, 5)]
	for row: Array in paid.slice(0, 60):
		var quest_id: String = row[0]
		var quest: Dictionary = service.index.get(quest_id, {})
		var claims: Dictionary = service.claimed.duplicate(true)
		service.claimed.erase(quest_id)
		var gate: String = ""
		for step: int in 64:
			gate = str(service.source.gate(quest, world.quest_auto.context, service.claimed, int(Time.get_unix_time_from_system())))
			var need: RegExMatch = RegEx.create_from_string("선행 퀘스트 (\\d+) 필요").search(gate)
			if need == null: break
			service.claimed["m523:quest:" + need.get_string(1)] = true
		world.quest_auto.complete(world, [quest_id] as Array[String])
		if not held.call().is_empty(): break
		service.claimed = claims
		evidence["not paid"] = [row, gate, str(world.quest_auto.failures.get(quest_id, ""))]
	await _save_worker()
	if not check(not held.call().is_empty(), "the quest owner pays a held stack: %s %s" % [evidence["held quest stacks"], evidence.get("not paid", "")]): return
	var id: String = held.call()[0]
	var item: String = str(world.item_instances[id].name)
	evidence["quest stack"] = [item, _count(item)]
	check(item.begins_with("[원본 보상] "), "it is held as a reward: " + item)
	for mode: String in ["sell", "deposit"]:
		check(not auto.set_target(mode, item, "", true).ok and not auto.set_target(mode, item, id, true).ok, mode + ": a held quest stack can not be registered")
		var next: Dictionary = auto.state.duplicate(true)
		next[mode] = [{"name":item, "id":"", "keep":0, "identity":auto._identity(item, "")}]
		check(auto.save_settings(next).ok, mode + ": an older rule")
		var before: Array = [_count(item), world.item_instances[id].duplicate(true), world.gold, world.warehouse.snapshot()]
		var done: Dictionary = await _run_plan(mode)
		check(not done.ok and not done.skipped.is_empty() and [_count(item), world.item_instances.get(id, {}), world.gold, world.warehouse.snapshot()] == before and _filed(item)[0] == before[0], "%s leaves it: %s" % [mode, done.skipped])
		_clear(mode)

## Two receipts of one item (more than its MaxStackAmount of 10,000): the
## smaller goes whole, the other is split.
func _two_receipts() -> void:
	var item: String = _name_of(767)
	if not check(await _give(767, 7000) and await _give(767, 5000), "7,000 and 5,000 할파스의 집념: " + str(world.hud.message_label.text)): return
	if not check(_ids(item).size() == 2 and _sides(item)[1] == 12000, "two receipts hold them: %s" % [_ids(item).map(func(id: String) -> int: return int(world.item_instances[id].get(STACK.QUANTITY, 0)))]): return
	await _carry(item, "deposit", 5000, "two receipts")
	check(_ids(item).size() == 1, "one receipt is left in the bag")
	if not check(await _give(767, 7000) and _ids(item).size() == 2, "two receipts again: %s" % [_sides(item)]): return
	await _carry(item, "sell", 4500, "two receipts")
	await _carry(item, "sell", 0, "what is left")

func _refused_write() -> void:
	if not check(await _give(SHARD, 100), "100 shards for the refused write"): return
	check(auto.set_target("sell", shard, "", true, 10).ok and auto.set_target("deposit", shard, "", true, 0).ok, "both rules")
	for mode: String in ["sell", "deposit"]:
		var before: Array = [_sides(shard), world.gold, world.consumable_service.export_state().get(STACK.USES, {}).duplicate(true), FileAccess.get_sha256(world.save_path()), auto.state.duplicate(true)]
		world.equipment_collections.test_save_writer = func(_path: String, _value: Dictionary) -> Error: return ERR_CANT_CREATE
		var plan: Dictionary = auto.preview(mode)
		var done: Dictionary = auto.execute(mode, str(plan.get("stamp", "")))
		world.equipment_collections.test_save_writer = Callable()
		check(plan.ok and plan.cart.size() == 1 and not done.ok and [_sides(shard), world.gold, world.consumable_service.export_state().get(STACK.USES, {}), FileAccess.get_sha256(world.save_path()), auto.state] == before and not STACK.busy and _proven().is_empty(), mode + ": a refused write changes nothing: " + str(done.get("reason", "")))
	var stored: int = _sides(shard)[2]
	var gold: int = world.gold
	var again: Dictionary = await _run_plan("sell")
	check(again.ok and world.gold == gold + 90 * unit and _sides(shard)[1] == 10, "the next try sells 90: %s" % [again])
	again = await _run_plan("deposit")
	check(again.ok and _sides(shard)[0] == 0 and _sides(shard)[2] == stored + 10, "and stores the 10 left: %s" % [again])
	# A part its owner refuses stays in the bag and leaves the report.
	var cart: Array = [{"mode":"deposit", "name":shard, "quantity":30}, {"mode":"deposit", "name":boots, "quantity":1}]
	var held: Array = _sides(shard)
	var problem: String = auto._move_parts([{"name":shard, "id":"gone", "quantity":30}], cart)
	check(not problem.is_empty() and cart.size() == 1 and cart[0].name == boots and _sides(shard) == held, "a refused part is not reported as stored: " + problem)

## A 지배석 worn in slot 2 is outside equipped_items.
func _worn_stone() -> void:
	world.level = 85
	if not check(await _give(STONE, 1), "a domination stone"): return
	var stones: Array = world.domination_stones.bag_stones()
	if not check(stones.size() == 1 and world.domination_stones.equip(str(stones[0].instance_id), 1).ok, "worn in slot 2"): return
	var id: String = str(stones[0].instance_id)
	var item: String = str(world.item_instances[id].name)
	check(not auto.set_target("deposit", item, id, true).ok and auto._protected(item, id, "deposit"), "automatic deposit leaves the worn stone")
	check(world.domination_stones.unequip(1).ok and not auto._protected(item, id, "deposit"), "and takes it once it is off")

## Rules saved by a version that did not sell these items by them: the player
## is asked once before they do.
func _asked_once() -> void:
	var hud: Node = world.hud
	hud._close_workspace()
	_clear("sell")
	_clear("deposit")
	if not await _loot(BOOTS): return
	world._warehouse_transfer(shard, _count(shard), "deposit", "") if _count(shard) > 0 else null
	if not check(await _give(SHARD, 100 - _count(shard)), "shards for the question"): return
	world.inventory[shard] = _count(shard) + 30
	world.mark_ownership_changed()
	var piece: String = _ids(boots)[0]
	check(not auto.valid({"sell_confirmed":1}) and auto.valid({"sell_confirmed":true}) and auto.valid({}), "the answer is a boolean or absent")
	check(auto.set_target("sell", shard, "", true, 10).ok and _consent() == true, "the first rule on an empty list is the consent: %s" % [_consent()])
	check(auto.set_target("sell", boots, piece, true).ok, "a second rule")
	# As the earlier version left it.
	auto._asked[world.save_path()] = true
	auto.state.erase("sell_confirmed")
	check(world._save_game(true) == OK, "the older save")
	world._load_game(true)
	await frames(6)
	check(_consent() == null and not auto.sale_confirmed() and auto.state.sell.size() == 2, "it loads unchanged, without an answer: %s" % [auto.state.keys()])
	var gold: int = world.gold
	var done: Dictionary = await _run_plan("sell")
	evidence["before the answer"] = [done.skipped, done.plan]
	check(done.ok and world.gold == gold + 30 * unit and _sides(shard)[0] == 100 and _sides(shard)[1] == 100 and world.item_instances.has(piece), "the 30 units kept by count sell, the stack and the piece stay: %s %s" % [done, _sides(shard)])
	check(done.skipped.size() == 2 and done.skipped.all(func(line: String) -> bool: return line.ends_with(auto.UNCONFIRMED)) and _consent() == null, "with the reason, and nothing is confirmed: %s" % [done.skipped])
	world.inventory[shard] = _count(shard) + 5
	world.mark_ownership_changed()
	done = await _schedule(true, true)
	check(done.ok and done.sell.size() == 1 and int(done.sell[0].quantity) == 5 and _count(shard) == 100, "the schedule sells 5 such units: %s" % [done])
	done = await _schedule(true, true)
	check(done.ok and done.sell.is_empty() and _consent() == null and _dialog() == null, "and goes on with nothing to sell: %s" % [done])
	# Its windows ask, each time they open.
	var price: int = int(world.source_shop.buy_list_price(BOOTS, 1).unit)
	hud.open_schedule()
	await frames(8)
	if not check(_dialog() != null, "the schedule window asks"): return
	var text: String = "\n".join(_dialog()._pages).replace("\n", " ")
	var plain := func(item: String) -> String: return QUESTION.IDENTITY.plain_text(item)
	evidence["question"] = text
	check(text.contains("합계 %s 아데나" % hud.UI.number_text(90 * unit + price)) and text.contains(plain.call(shard)) and text.contains(plain.call(boots)) and text.contains("가방 100개 중 90개 · "), "names, bag counts, units and the sum: " + text)
	for word: String in ["영수증", "원본", "@@@", "#", piece]: check(not text.contains(word), "no internal word in it: " + word)
	await _shot("question")
	await _hit(_dialog().cancel_button, "목록 보기")
	await frames(8)
	var window: Control = hud.transaction_view
	check(_dialog() == null and hud.active_section == "inventory_automation" and window.mode == "sell" and window.registered.item_count == 2 and window.sale_question.visible and _consent() == null, "목록 보기 shows the two rules and confirms nothing")
	await _shot("list")
	world.player.auto_enabled = true
	hud.open_inventory_automation_settings("sell")
	world.player.auto_enabled = false
	await frames(4)
	check(_dialog() == null, "never while hunting")
	hud.open_inventory_automation_settings("sell")
	await frames(8)
	check(_dialog() != null, "the settings window asks")
	if _dialog() != null: BACK.press_escape(root)
	await frames(6)
	check(_dialog() == null and hud.active_section == "inventory_automation" and hud.workspace.visible and _consent() == null, "the back key closes only the question")
	hud._close_workspace()
	await frames(6)
	var buyers: Array = world.field_map.data.get("npc_spawn", []).filter(func(npc: Dictionary) -> bool: return npc.has("source523_earth_object_class_id") and ("buyback" in npc.get("source523_actions", []) or str(npc.get("name", "")).contains("잡화상인")))
	if not check(not buyers.is_empty(), "a merchant who buys stands on this map"): return
	hud.open_npc_shop(str(buyers[0].id))
	await frames(12)
	if check(_dialog() != null and hud.original_main_ui_controller.store_window_is_open(), "the merchant who buys asks"):
		await _shot("merchant")
		BACK.press_escape(root)
		await frames(6)
		check(_dialog() == null and hud.original_main_ui_controller.store_window_is_open() and _consent() == null, "closing it leaves his window")
	hud._close_workspace()
	await frames(6)
	# In town: once, with nothing open.
	check(world.field_map.is_safe(world.player.global_position), "the test stands in town")
	auto._asked.clear()
	world.toggle_inventory() if world.has_method("toggle_inventory") else hud.toggle_inventory()
	await create_timer(2.2).timeout
	check(_dialog() == null, "not over the open bag")
	hud._close_workspace()
	hud.original_main_ui_controller.close_inventory()
	if not check(await _wait_for_question(), "the town asks"): return
	BACK.press_escape(root)
	await create_timer(2.5).timeout
	check(_dialog() == null and _consent() == null, "and not again")
	# Another character with older rules has its own answer.
	var first: String = world.save_path()
	world.migrated_save_path = first.get_basename() + "_second.json"
	check(world._save_game(true) == OK, "a second character")
	world._load_game(true)
	await frames(6)
	if check(world.save_path() != first and await _wait_for_question(), "is asked separately"):
		await _agree()
		check(_consent() == true, "판매 시작 is saved for the second character")
	world.migrated_save_path = first
	world._load_game(true)
	await frames(6)
	check(_consent() == null and not auto.sale_confirmed(), "the first one has not answered")
	# A long list is paged, never cut.
	var rules: Array = auto.state.sell.duplicate(true)
	for index: int in 40: auto.state.sell.append({"name":"확인용 아이템 %d" % index, "id":"", "keep":0, "identity":"0".repeat(64)})
	var long: Control = QUESTION.ask(hud)
	if check(long != null and long._pages.size() > 3, "42 rules take several pages"):
		var all: String = "\n".join(long._pages)
		check(range(40).all(func(index: int) -> bool: return all.contains("확인용 아이템 %d 가방" % index)), "with every rule on them")
		for page: int in long._pages.size() - 1:
			await _hit(long.confirm_button, "다음")
			check(_consent() == null and _dialog() == long, "page %d confirms nothing" % (page + 2))
		await _shot("last_page")
		BACK.press_escape(root)
		await frames(4)
	auto.state.sell = rules
	# A rule beside unanswered ones is no answer.
	check(auto.set_target("sell", shard, "", true, 20).ok and _consent() == null and not auto.sale_confirmed(), "changing a rule confirms nothing")
	hud.open_inventory_automation_settings("sell")
	await frames(8)
	if not check(_dialog() != null, "asked again on the window"): return
	await _agree()
	check(_consent() == true and not hud.transaction_view.sale_question.visible, "판매 시작 is saved")
	hud._close_workspace()
	gold = world.gold
	done = await _run_plan("sell")
	check(done.ok and world.gold == gold + 80 * unit + price and _count(shard) == 20 and not world.item_instances.has(piece), "then both sell: %s" % [done])
	world._load_game(true)
	await frames(6)
	check(_consent() == true and auto.sale_confirmed() and QUESTION.ask(hud) == null, "still answered after a reload")
	_clear("sell")
	auto.state.erase("sell_confirmed")
	check(world._save_game(true) == OK and _consent() == null and QUESTION.ask(hud) == null, "an empty list asks nothing")
	check(auto.set_target("sell", shard, "", true).ok and _consent() == true, "its next rule is the consent")
	_clear("sell")

## The saved answer (null: none).
func _consent() -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(world.save_path())).inventory_automation.get("sell_confirmed")

func _wait_for_question() -> bool:
	for turn: int in 40:
		if _dialog() != null: return true
		await create_timer(0.1).timeout
	return false

func _agree() -> void:
	var dialog: Control = _dialog()
	for page: int in dialog._pages.size(): await _hit(dialog.confirm_button, "판매 시작")
	await frames(6)
	await _save_worker()

func _shot(label: String) -> void:
	for arg: String in OS.get_cmdline_user_args(): if arg.begins_with("--shots="):
		await frames(12)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(arg.trim_prefix("--shots=").path_join(label + ".png"))
