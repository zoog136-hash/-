extends SceneTree
## A shop trade adds or removes one entry of the bag. Its staged table shares
## every untouched physical entry with the live bag instead of deep-copying
## all records. Same goods, same saved bag, and a refused or failed trade
## leaves the live bag as it was. Needs the original pack.
const PRESENCE = preload("res://tests/pack_presence.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const POTION_OFFER := 1930 # 잡화 상인 · 체력 회복제
var checks: int = 0
var failures: Array[String] = []
var world: Node

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SHOP_SHARED_BAG_FAIL: ", label)

func _initialize() -> void: _run.call_deferred()

func _finish(ran: bool) -> void:
	print("SHOP_SHARED_BAG_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures}, ran, "NPC trades on actual Main")))
	quit(0 if failures.is_empty() else 1)

func text(value: Variant) -> String: return var_to_str(value)

func same_but_new(before: Dictionary, untouched: String) -> Array:
	# IDs added since, after checking that everything else is exactly as before.
	var added: Array = []
	var gone: Array = []
	for uid: String in world.item_instances:
		if not before.has(uid): added.append(uid)
		elif text(world.item_instances[uid]) != before[uid]: gone.append("changed "+uid)
	for uid: String in before:
		if not world.item_instances.has(uid): gone.append(uid)
	check(gone.is_empty(), untouched + str(gone))
	return added

func contents() -> Dictionary:
	var result: Dictionary = {}
	for uid: String in world.item_instances: result[uid] = text(world.item_instances[uid])
	return result

func saved_instances() -> Dictionary:
	world._finish_background_save(true)
	var account: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	var found: Array = []
	_find(account, found)
	return found[0] if not found.is_empty() else {}

func _find(value: Variant, found: Array) -> void:
	if not value is Dictionary: return
	if value.get("item_instances") is Dictionary and not value.item_instances.is_empty(): found.append(value.item_instances)
	for child: Variant in value.values(): _find(child, found)

func _run() -> void:
	if not PRESENCE.definitions(): _finish(false); return
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for frame: int in 5: await process_frame
	world.set_process(false)
	world.save_timer = -100000
	var shop: RefCounted = world.source_shop
	world.gold = 10000000
	check(world._save_game(true) == OK, "the fresh character is saved")
	check(shop.buy_merchant(POTION_OFFER, 3, 1).get("ok", false), "a first purchase")
	var gear: Dictionary = {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}
	check(preload("res://scripts/loot/patch523_item_inventory.gd").commit(world, [{"item_class_id":702, "amount":2, "bless_raw":1, "enchant":0}], gear), "two original swords")
	world._finish_background_save(true)

	var before: Dictionary = contents()
	var live: Dictionary = world.item_instances
	var gold: int = world.gold
	var bought: Dictionary = shop.buy_merchant(POTION_OFFER, 2, 1)
	check(bought.get("ok", false), "a purchase: " + str(bought.get("reason", "")))
	check(contents().size() == before.size() + 1 and world.gold < gold, "it adds one stack for gold")
	var added: Array = same_but_new(before, "every other entry is exactly as before ")
	check(added.size() == 1 and int(world.item_instances[added[0]][STACK.QUANTITY]) == 2, "the new stack holds the two potions")
	check(not live.has(added[0]) and live.size() == before.size(), "the table before the purchase did not change")
	var shared: bool = true
	for uid: String in before: shared = shared and is_same(world.item_instances[uid], live[uid])
	check(shared, "untouched entries are shared, not copied")
	var saved: Dictionary = saved_instances()
	check(saved.size() == world.item_instances.size() and saved.has(added[0]) and int(saved[added[0]][STACK.QUANTITY]) == 2, "the save holds the same bag")

	# The staged grant equals the one made from a deep copy of the bag.
	var goods: Array = shop._quote_merchant_ready(POTION_OFFER, 1).goods
	var one: Dictionary = shop._grant(goods, world.inventory.duplicate(true), world.gold, shop._staged_table(), world.next_item_instance_id)
	var two: Dictionary = shop._grant(goods, world.inventory.duplicate(true), world.gold, world.item_instances.duplicate(true), world.next_item_instance_id)
	check(one.ok and two.ok and text(one.inventory) == text(two.inventory) and one.gold == two.gold and one.weight_units == two.weight_units and one.instances.size() == two.instances.size(), "same balances and weight as from a deep copy")
	var kept: bool = true
	for uid: String in world.item_instances: kept = kept and text(one.instances.get(uid)) == text(two.instances.get(uid))
	check(kept, "same entries as from a deep copy")

	# Refused and failed trades.
	before = contents()
	var bag: String = text(world.inventory)
	gold = world.gold
	world.gold = 0
	check(not shop.buy_merchant(POTION_OFFER, 1, 1).get("ok", true), "without gold nothing is sold")
	world.gold = gold
	world.source_save_blocked = true
	check(not shop.buy_merchant(POTION_OFFER, 1, 1).get("ok", true), "a save that is refused refuses the purchase")
	world.source_save_blocked = false
	shop.save_blocked = false
	check(same_but_new(before, "a refused purchase leaves every entry ").is_empty() and text(world.inventory) == bag and world.gold == gold, "the bag and gold are as before")

	# Selling one sword removes exactly that one.
	var sword: String = ""
	var sword_name: String = ""
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == 702: sword = uid; sword_name = world.item_instances[uid].name
	var swords: int = int(world.inventory.get(sword_name, 0))
	var sold: Dictionary = shop.sell_to_merchant(sword_name, 1, sword)
	check(sold.get("ok", false), "one sword is sold: " + str(sold.get("reason", "")))
	check(not world.item_instances.has(sword) and world.item_instances.size() == before.size() - 1 and int(world.inventory.get(sword_name, 0)) == swords - 1, "only that sword left the bag")
	before.erase(sword)
	same_but_new(before, "the other entries are as before the sale ")
	saved = saved_instances()
	check(not saved.has(sword) and saved.size() == world.item_instances.size(), "the save has the same bag after the sale")
	check(world._save_game(true) == OK, "the next ordinary save is accepted")
	world.queue_free()
	await process_frame
	_finish(true)
