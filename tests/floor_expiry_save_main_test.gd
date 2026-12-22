extends SceneTree
## An original stack the player dropped ran out of its floor time while nothing
## looked at the floor (the death screen, a pause): the next save found it inside
## its own ownership check and started a second write under the first. Saving then
## stopped for the session. Actual Main with the original pack and the phone's
## background writer: the save after the expiry, a revive and the saves after
## them all succeed, the stack is gone once, and the file reloads.
## A timed item (성장의 뿔피리) whose stack was partly used before its lifetime
## ended did the same: its use record named units that no longer existed.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const POTION := 233
const HORN := 350562
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false
var start: int = 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FLOOR_EXPIRY_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		await frames(6)
		if check(QA.enter_game(world), "character ready"):
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			pack_ran = true
			start = units()
			await expired("a purchase", func() -> int: return world._save_game(true, {"gold":world.gold}))
			await expired("a revive", revive)
			await timed()
			world._load_game(true)
			check(world.patch523_owner_state_problem.is_empty() and units() == start + 4, "the file reloads with the potions left in the bag: %d, %s" % [units(), world.patch523_owner_state_problem])
		world._finish_background_save(true)
		world.queue_free()
		await frames()
	print("FLOOR_EXPIRY_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "dropping an original stack on actual Main")))
	quit(0 if failures.is_empty() else 1)

func units() -> int:
	var sum: int = 0
	for name: Variant in world.inventory: if str(name).ends_with("원본#%d" % POTION): sum += int(world.inventory[name])
	return sum

func timed() -> void:
	if not check(INV.commit(world, [{"item_class_id":HORN, "amount":5, "bless_raw":1, "enchant":0}], {"kind":"floor_expiry_test"}), "성장의 뿔피리 held"): return
	var uid: String = ""
	for id: String in world.item_instances:
		if int(world.item_instances[id].get("record", {}).get("source_item_class_id", 0)) == HORN: uid = id
	var name: String = world.item_instances[uid].name
	var owned: Dictionary = STACK.proof(world, uid)
	var used: Dictionary = STACK.stage_debit(world, [{"physical_id":uid, "quantity":2, "expected_quantity":owned.remaining, "expected_remaining":int(owned.remaining) - 2, "source_native_stack_receipt":owned.receipt}])
	if not check(used.get("ok", false) and world._save_game(true, used.overrides) == OK, "two are used: " + str(used.get("reason", ""))): return
	world.inventory = used.overrides.inventory
	world.item_instances = used.overrides.item_instances
	world.consumable_service.import_state(used.overrides.consumable_state)
	world.item_life523.sync()
	check(world._save_game(true) == OK and world.inventory[name] == 3, "three are left")
	var removed: Array = world.item_life523.sweep(world.item_life523.now() + 259200)
	var result: int = world._save_game(true)
	evidence["timed"] = [removed, result]
	check(removed == [name] and result == OK and not world.inventory.has(name) and not world.item_instances.has(uid), "their time ends and the game still saves: " + str(evidence.timed))
	world.gold += 1000
	check(world._save_game(true) == OK, "and saves again")

func revive() -> int:
	world.hp = 0
	world.death_recovery.begin_death("검증")
	world._finish_background_save(true)
	return OK if world.death_recovery.resurrect().get("ok", false) else FAILED

func expired(label: String, save: Callable) -> void:
	world.background_transactions_enabled = false
	var before: int = units()
	if not check(INV.commit(world, [{"item_class_id":POTION, "amount":5, "bless_raw":1, "enchant":0}], {"kind":"floor_expiry_test"}), label + ": potions held"): return
	var reference: String = ""
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == POTION: reference = "%s@@@%s" % [world.item_instances[uid].name, uid]
	if not check(world._drop_inventory_reference(reference, world.player.global_position, 3) and units() == before + 2, label + ": three are dropped"): return
	var id: String = ""
	for key: String in world.ground_loot.records: if world.ground_loot._native_stack_record(world.ground_loot.records[key]): id = key
	check(world._save_game(true) == OK, label + ": saved with them on the floor")
	world.background_transactions_enabled = true
	world.ground_loot.records[id]["expires_at"] = Time.get_unix_time_from_system() - 1.0
	var result: int = save.call()
	world._finish_background_save(true)
	evidence[label] = [result, world.patch523_owner_state_problem, world.death_recovery.save_blocked]
	check(result == OK and world.patch523_owner_state_problem.is_empty(), label + ": it is saved after the floor stack ran out: " + str(evidence[label]))
	check(world.hp > 0, label + ": the character is alive")
	world.gold += 1000
	var next: int = world._save_game(true)
	world._finish_background_save(true)
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(next == OK and world.patch523_owner_state_problem.is_empty() and saved is Dictionary and str(saved).contains(str(world.gold)), label + ": later saves reach the file: %d, %s" % [next, world.patch523_owner_state_problem])
	world.ground_loot.prune()
	world._finish_background_save(true)
	check(not world.ground_loot.records.has(id), label + ": the stack left the floor")
	world.background_transactions_enabled = false
