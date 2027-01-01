extends SceneTree
## A bag with every slot taken still takes more of a stack it already holds:
## the merchant, the order box, the scheduled purchase and the exchange's
## staging, on actual Main with the original items. New units are their own
## physical receipt until the bag folds them, which counted as one slot more.
## Only the capacity memo is narrowed to the rows held. A purchase that needs
## a further slot is still refused and costs nothing.
const QA = preload("res://tests/qa_class_selection.gd")
const FRESH = preload("res://tests/support/fresh_start.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SLOTS = preload("res://scripts/ui/lineage_inventory_ui.gd")
const SHOP = preload("res://scripts/shop/source523_shop_runtime.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const POTION: int = 380 # 초록 물약
const FILLER: Array[int] = [656, 629, 113032]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var w: Node

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FULL_BAG_FAIL ", label)
	return ok

func frames(count: int) -> void:
	for i: int in count: await process_frame

func run() -> void:
	var ran: bool = PRESENCE.definitions()
	if ran:
		var aside: Dictionary = FRESH.set_aside()
		w = load("res://Main.tscn").instantiate()
		root.add_child(w)
		current_scene = w
		w.save_timer = -100000
		if check(QA.enter_game(w, "기사"), "actual Main entry"):
			await QA.wait_for_aden_source(self, w)
			w.field_population.set_process(false)
			w.player.set_physics_process(false)
			w._clear_monsters()
			var capacity: int = SLOTS._slot_capacity_memo
			await full_bag()
			SLOTS._slot_capacity_memo = capacity
		w.queue_free()
		await frames(4)
		FRESH.restore(aside)
	print("FULL_BAG_HELD_STACK_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, ran, "original merchant goods on actual Main")))
	quit(0 if failures.is_empty() else 1)

func rows() -> int:
	return w.hud.lineage_inventory_ui._project_entries(w.inventory, w.item_instances, w.ui_preferences.get("item_locks", {}), {}, {}).size()

func give(id: int, amount: int) -> bool:
	return SUPPLY.commit(w, [{"item_class_id":id, "amount":amount, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})

func stacks(key: String) -> Array:
	return w.item_instances.keys().filter(func(uid: String) -> bool: return str(w.item_instances[uid].name) == key)

## One purchase: what it answers, the units and the gold it moved.
func moved(key: String, act: Callable) -> Dictionary:
	var had: int = int(w.inventory.get(key, 0))
	var gold: int = int(w.gold)
	var result: Dictionary = act.call()
	w._merge_native_stacks()
	await frames(2)
	return {"ok":result.get("ok", false) and result.get("delivered", true), "reason":str(result.get("reason", "")), "units":int(w.inventory.get(key, 0)) - had, "gold":int(w.gold) - gold, "rows":rows(), "order":str(result.get("order_id", ""))}

func full_bag() -> void:
	w.level = 85
	w.gold = 100000000
	w.con_stat = 200
	w._invalidate_equipment_static()
	var shop: RefCounted = w.source_shop
	var plan: Object = w.inventory_automation.maintenance
	var offer: Dictionary = plan.schedule_buy_offer(POTION)
	if not check(offer.get("ok", false), "a merchant sells the potion"): return
	var id: int = int(offer.offer_id)
	var key: String = str(offer.key)
	var buy: Callable = func() -> Dictionary: return shop.buy_merchant(id, 10, SHOP.Delivery.BAG)
	if not check((await moved(key, buy)).units == 10 * int(offer.bundle), "the first stack"): return
	for item: int in FILLER: check(give(item, 1), "issue %d" % item)
	w._merge_native_stacks()
	w._update_hud()
	var full: int = rows()
	SLOTS._slot_capacity_memo = full
	var bought: Dictionary = await moved(key, buy)
	evidence["bought"] = bought
	check(bought.ok and bought.units == 10 * int(offer.bundle) and bought.gold < 0 and bought.rows == full, "a full bag takes more of the held stack: " + str(bought))
	check(stacks(key).size() == 1, "as one stack")
	# The order box keeps an order until it is claimed into the bag.
	var order: Dictionary = shop.buy_merchant(id, 3)
	var claimed: Dictionary = await moved(key, func() -> Dictionary: return shop.claim(str(order.get("order_id", ""))))
	check(order.get("ok", false) and claimed.ok and claimed.units == 3 * int(offer.bundle) and claimed.rows == full, "the order box gives onto the held stack: " + str(claimed))
	var entry: Dictionary = {"key":key, "item_class_id":POTION, "offer_id":id, "count":int(w.inventory[key]) + 5 * int(offer.bundle)}
	# AUTO's next check reads the slots before anything else folds the bag.
	var read: Array = [plan.schedule_occupied_slots(true)]
	var scheduled: Dictionary = await moved(key, func() -> Dictionary:
		var answer: Dictionary = plan.schedule_buy(entry, 5 * int(offer.bundle))
		read.append_array([plan.schedule_occupied_slots(true), stacks(key).size()])
		return answer)
	check(read[1] == read[0] and read[2] == 1, "the schedule reads no further slot after its purchase: " + str(read))
	check(scheduled.ok and scheduled.units == 5 * int(offer.bundle) and scheduled.rows == full, "the scheduled purchase too: " + str(scheduled))
	# The exchange stages its lot through Main and asks the same room.
	w.inventory["다이아"] = 100
	var lot: Callable = func(item: int) -> Dictionary: return w.stage_source_item_grants([{"item_class_id":item, "amount":2, "bless_raw":1, "enchant":0}], {"kind":"trade523_local", "listing_key":"test", "bundle_size":2, "bundle_price":10, "price_basis":"test", "bless_raw":1}, true)
	var onto: Dictionary = lot.call(FILLER[2])
	check(onto.get("ok", false), "an exchange lot of a held stack fits: " + str(onto.get("error", "")))
	check(not lot.call(FILLER[1]).get("ok", true), "an exchange lot of equipment needs slots")
	# Past the limit (pickups are not refused for slots).
	SLOTS._slot_capacity_memo = full - 2
	var over: Dictionary = await moved(key, buy)
	check(over.ok and over.rows == full, "a bag past the limit still takes it: " + str(over))
	check(lot.call(FILLER[2]).get("ok", false), "and so does the exchange")
	# What needs a slot is refused as before, free of cost.
	SLOTS._slot_capacity_memo = full
	var reference: String = key + "@@@" + str(stacks(key)[0])
	w._set_item_locked(reference, true)
	var locked: Dictionary = await moved(key, buy)
	check(not locked.ok and locked.units == 0 and locked.gold == 0 and locked.rows == full and locked.reason.contains("공간"), "a locked stack takes nothing: " + str(locked))
	w._set_item_locked(reference, false)
	var other: Dictionary = {}
	for row: Dictionary in plan.schedule_buy_candidates():
		if int(w.inventory.get(str(row.key), 0)) == 0: other = row; break
	if check(not other.is_empty(), "another item of the merchants"):
		var refused: Dictionary = await moved(str(other.key), func() -> Dictionary: return shop.buy_merchant(int(other.offer_id), 1, SHOP.Delivery.BAG))
		check(not refused.ok and refused.units == 0 and refused.gold == 0 and refused.reason.contains("공간"), "a new item needs a slot: " + str(refused))
	# A stack at its original limit cannot take more.
	var cap: int = int(preload("res://scripts/resources/current523_definition_rows.gd").row("ItemClass", POTION).MaxStackAmount)
	if check(give(POTION, cap - int(w.inventory[key])), "fill the stack"):
		w._merge_native_stacks()
		var at_cap: Dictionary = await moved(key, buy)
		check(rows() == full and not at_cap.ok and at_cap.units == 0 and at_cap.gold == 0, "a stack at its limit needs a further slot: " + str(at_cap))
	check(w._save_game(true) == OK, "save")
	var bag: Dictionary = w.inventory.duplicate()
	w._load_game(true)
	await frames(5)
	check(w.inventory == bag and stacks(key).size() == 1, "the same bag after a reload")
