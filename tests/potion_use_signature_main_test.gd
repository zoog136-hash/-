extends SceneTree
## One potion debits one count of one stack. The bag's sync signature is then
## made from that change instead of three walks over the whole bag, and the
## worn items are checked once for the use. After every use the kept signature
## must be the one a full walk gives, and a change nobody announced must still
## be found. Actual Main; needs the original pack.
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const POTION := 233
const ORIGIN := {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}
var checks: int = 0
var failures: Array[String] = []
var world: Node
var key: String

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("POTION_USE_SIGNATURE_FAIL: ", label)

func _initialize() -> void: _run.call_deferred()

func _finish(ran: bool) -> void:
	print("POTION_USE_SIGNATURE_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures}, ran, "original potions on actual Main")))
	quit(0 if failures.is_empty() else 1)

func grant(id: int, amount: int) -> void:
	check(INV.commit(world, [{"item_class_id":id, "amount":amount, "bless_raw":1, "enchant":0}], ORIGIN), "granted #%d x%d" % [id, amount])

func stacks() -> Array:
	return world.item_instances.keys().filter(func(uid: String) -> bool: return world.item_instances[uid].get("name") == key)

func drink(uid: String) -> bool:
	world.hp = maxi(1, world.hp / 4)
	world.item_use_cooldowns.clear()
	var before: int = world.hp
	world._on_inventory_item_activated(key + "@@@" + uid)
	return world.hp > before

## The published state equals what a full walk over the bag gives.
func exact(label: String) -> void:
	var instances: String = var_to_str(world.item_instances)
	check(world._instance_sync_key == world._instance_sync_signature(), label + ": the kept signature is the bag's")
	world._sync_item_instances_now()
	check(var_to_str(world.item_instances) == instances, label + ": a full walk finds nothing left to do")
	var state: Dictionary = world.hud.character_state
	check(int(state.get("inventory_weight", -1)) == world._inventory_total_weight() and is_same(state.get("item_instances"), world.item_instances), label + ": the bag shown is the bag")
	check(world._worn_hold_depth == 0 and world._worn_held.is_empty(), label + ": nothing is held after the use")

func _run() -> void:
	if not PRESENCE.definitions(): _finish(false); return
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world), "actual Main started")
	for frame: int in 5: await process_frame
	world.set_process(false)
	world.save_timer = -100000
	world.player.set_physics_process(false)
	world.deferred_save_enabled = true
	key = str(world._catalog_item_from_source_id("m523:item:%d" % POTION).get("name", ""))
	grant(702, 2)
	grant(POTION, 4)
	world._update_hud()
	var uid: String = stacks()[0]
	var count: int = int(world.inventory[key])
	var left: int = int(world.item_instances[uid][STACK.QUANTITY])
	while left > 1:
		check(drink(uid), "a potion heals")
		left -= 1
		count -= 1
		check(int(world.inventory[key]) == count and int(world.item_instances[uid][STACK.QUANTITY]) == left, "one unit is spent: %d left" % left)
		exact("%d left" % left)
	# The last unit removes the stack: no count-only change.
	check(drink(uid), "the last potion heals")
	check(not world.item_instances.has(uid) and int(world.inventory.get(key, 0)) == count - 1, "the empty stack is gone")
	exact("last unit")

	grant(POTION, 5)
	world._update_hud()
	uid = stacks()[0]
	# Changes between uses that nothing marked are still walked.
	check(drink(uid), "a potion before the change")
	world.item_instances["999999"] = {"name":"없는 물품", "level":0, "element":"", "element_level":0}
	check(drink(uid), "a potion after an unannounced entry")
	check(not world.item_instances.has("999999"), "an entry without a bag count is still pruned")
	exact("after an unannounced entry")
	var sword: String = ""
	for id: String in world.item_instances:
		if int(world.item_instances[id].get("record", {}).get("source_item_class_id", 0)) == 702: sword = id
	world.item_instances[sword].level = 7
	check(drink(uid), "a potion after an unannounced rank")
	exact("after an unannounced rank")
	# The use reads the worn items as they are now.
	world._on_inventory_item_activated(str(world.item_instances[sword].name) + "@@@" + sword)
	check(world.equipped_items.weapon.get("instance_id") == sword, "the sword is worn between two potions")
	check(drink(uid), "a potion with the new weapon")
	exact("after a weapon change")
	check(world._save_game(true) == OK, "the next ordinary save is accepted")
	world.queue_free()
	await process_frame
	_finish(true)
