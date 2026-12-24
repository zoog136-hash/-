extends "res://tests/original_trade_actions_main_audit.gd"
## Automatic sale and deposit of what monsters drop: 523 stacks held by
## receipts, on their own and mixed with older units kept by count alone, and
## 523 gear by its ID. Actual Main with the 523 pack: real floor drops, whole
## plans through one save each, what is kept, a locked stack, a refused write
## and a reload. The part a rule keeps is split off by the stack owner.
const NEARBY := preload("res://tests/hud_pickup_nearby_test.gd")
const DROPS := preload("res://scripts/loot/patch523_monster_drops.gd")
const SHARD := 111573 # [재료] 영혼석 파편 (각인): BuyList, storable
const STONE := 323353
const ORIGIN := {"kind":"auto_native_stacks_test", "initial_level_origin":"twilight_debug_default_zero"}
var pack_ran: bool = false
var auto: RefCounted
var shard: String = ""
var boots: String = ""
var unit: int = 0

func run() -> void:
	root.size = Vector2i(1280, 720)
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
	await _refused_write()
	await _worn_stone()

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
		var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
		if mode == "deposit":
			check(done.ok and _sides(plain) == [0, 0, 30, 0] and _sides(shard) == [0, 0, shards[2] + 40, shards[3] + 40], "one plan stores 30 count-only and 40 receipted units: %s %s %s" % [done, _sides(plain), _sides(shard)])
			check(int(file.warehouse.stacks.get(plain, 0)) == 30 and int(file.warehouse.stacks.get(shard, 0)) == shards[2] + 40 and not file.inventory.has(plain) and not file.inventory.has(shard), "both are in the saved warehouse")
		else:
			check(done.ok and worth > 0 and _count(plain) == 0 and _count(shard) == 0 and world.gold == gold + 30 * worth + 40 * unit and int(file.gold) == world.gold, "one plan sells both: %s, gold +%d of %d" % [done, world.gold - gold, 30 * worth + 40 * unit])
		check(_proven().is_empty(), mode + ": the stack owner accepts what is held: " + _proven())
		_clear(mode)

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
