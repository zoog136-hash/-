extends SceneTree
## A staged transaction (pickup, potion, purchase) keeps what the full
## ownership proof accepted so the save of the same candidate does not prove it
## again. The kept copy holds what the proof reads, entry by entry, instead of
## a hash of every record of the bag. Any edit of something the proof reads is
## still proven again and still refused, also when it is made in place in the
## same dictionaries. With --source523-pack the same is checked on a real
## original stack.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const POTION_OFFER := 1930 # 잡화 상인 · 체력 회복제
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("STAGED_OWNERSHIP_PROOF_FAIL: ", label)

func _initialize() -> void: _run.call_deferred()

var world: Node
## [verdict, how many full proofs it took], twice the same as a fresh proof.
func proven(payload: Dictionary) -> Array:
	var before: int = STACK.ownership_proofs
	var verdict: String = STACK.override_error(world, payload)
	return [verdict, STACK.ownership_proofs - before]

func fresh(payload: Dictionary) -> String:
	STACK.clear_proof_cache()
	return STACK.override_error(world, payload)

func staged() -> Dictionary:
	return {"inventory":world.inventory.duplicate(true), "item_instances":world.item_instances.duplicate(false),
		"consumable_state":world.consumable_service.export_state()}

func _run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	await process_frame
	world.item_instances["gear"] = {"name":"시험 장비", "level":3, "element":"", "element_level":0, "record":{"name":"시험 장비", "options":{"a":1}}}
	world.inventory["시험 장비"] = 1
	world.mark_ownership_changed()
	STACK.clear_proof_cache()
	var payload: Dictionary = staged()
	check(proven(payload) == ["", 1], "a new staged payload is proven")
	check(proven(payload) == ["", 0], "the save of the same payload reuses the proof")
	payload.inventory["시험 물품"] = 1
	check(proven(payload) == ["", 1], "a bag count edited in place is proven again")
	payload.item_instances["gear2"] = {"name":"시험 장비", "level":0}
	check(proven(payload) == ["", 1], "a physical entry added in place is proven again")
	payload.item_instances["gear2"][STACK.RECEIPT] = {"schema":1}
	var refused: Array = proven(payload)
	check(not refused[0].is_empty() and refused[1] == 1, "a receipt put on equipment in place is proven and refused")
	check(refused[0] == fresh(payload), "with the reason a fresh proof gives")
	check(not proven(payload)[0].is_empty(), "a refused payload stays refused")
	payload.item_instances.erase("gear2")
	check(proven(payload) == ["", 1] and proven(payload) == ["", 0], "without it the payload is accepted and kept again")
	payload.consumable_state[STACK.USES] = {"gone":{"receipt":{}, "used_quantity":1, "remaining_quantity":0}}
	check(not proven(payload)[0].is_empty(), "a use ledger row without a source is refused")
	payload = staged()
	check(proven(payload) == ["", 1], "a clean payload")
	# The parts the payload does not stage are read live.
	world.warehouse.instances["stored"] = {"name":"시험 장비", "level":0}
	check(proven(payload) == ["", 1], "a new warehouse entry is proven again")
	world.warehouse.instances["stored"][STACK.RECEIPT] = {"schema":1}
	check(not proven(payload)[0].is_empty(), "a bad receipt in the warehouse is refused")
	world.warehouse.instances.erase("stored")
	check(proven(payload)[0].is_empty(), "and accepted once it is gone")
	world.ground_loot.records["plain"] = {"id":"plain", "item_name":"시험 물품", "quantity":1, "expires_at":Time.get_unix_time_from_system()+3600.0}
	check(proven(payload) == ["", 0], "a dropped monster item without a physical ID changes nothing the proof reads")
	world.ground_loot.records["owned"] = {"id":"owned", "item_name":"시험 물품", "quantity":1, "expires_at":Time.get_unix_time_from_system()+3600.0, "physical_item":{"id":"floor", "data":{"name":"시험 물품"}}}
	check(proven(payload) == ["", 1], "a physical item on the floor is proven")
	world.ground_loot.records["owned"].physical_item.data[STACK.RECEIPT] = {"schema":1}
	check(not proven(payload)[0].is_empty(), "a bad receipt on the floor is refused")
	world.ground_loot.records.erase("owned")
	world.ground_loot.records.erase("plain")
	# Another character's stored entries are read live too.
	world.character_dormant_physical["other"] = {"name":"시험 장비", "level":0}
	check(proven(payload) == ["", 1], "another character's new entry is proven again")
	world.character_dormant_physical["other"][STACK.RECEIPT] = {"schema":1}
	check(not proven(payload)[0].is_empty(), "a bad receipt put on it in place is refused")
	world.character_dormant_physical.erase("other")
	check(proven(payload)[0].is_empty(), "and accepted once it is gone")
	# Only the entry the selected quest ammunition names is read whole.
	var quest: Dictionary = {STACK.AMMO_EQUIPPED:{"ownership_kind":"quest", "physical_id":"arrow"}}
	var arrow: Dictionary = {"name":"시험 화살", "source_reward_quantity":5}
	var table: Dictionary = {"arrow":arrow, "sword":{"name":"시험 장비"}, "stack":{STACK.RECEIPT:{}}, "broken":3}
	var read: Dictionary = STACK._proof_inputs(table, quest)
	check(is_same(read.arrow, arrow) and read.sword == null and is_same(read.stack, table.stack) and read.broken == 3 and read.size() == 4, "the selected quest ammunition is kept whole, other gear as an ID")
	var kept: Dictionary = STACK._proven_copy(read)
	arrow.source_reward_quantity = 0
	check(kept != STACK._proof_inputs(table, quest) and kept.arrow.source_reward_quantity == 5, "its count edited in place no longer matches")
	check(STACK._proof_inputs(table, {}).arrow == null, "without that selection it is an ID like other gear")
	world.item_instances.erase("gear")
	world.inventory.erase("시험 장비")
	world.mark_ownership_changed()
	var real: bool = _original_stack()
	world.queue_free()
	await process_frame
	print("STAGED_OWNERSHIP_PROOF_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "original_stack":real}))
	quit(0 if failures.is_empty() else 1)

func _original_stack() -> bool:
	if world.source_shop == null or not Array(OS.get_cmdline_user_args()).any(func(arg: String) -> bool: return arg.begins_with("--source523-pack")): return false
	world.gold = 900000
	var bought: Dictionary = world.source_shop.buy_merchant(POTION_OFFER, 1, 1)
	check(bought.get("ok", false), "an original potion is bought: " + str(bought.get("reason", "")))
	var uid: String = ""
	for id: String in world.item_instances:
		if world.item_instances[id].has(STACK.RECEIPT): uid = id
	check(not uid.is_empty(), "it is an original stack with a receipt")
	if uid.is_empty(): return false
	STACK.clear_proof_cache()
	var payload: Dictionary = staged()
	payload.item_instances[uid] = payload.item_instances[uid].duplicate(true)
	check(proven(payload) == ["", 1] and proven(payload) == ["", 0], "the same original stack is proven once")
	payload.item_instances[uid][STACK.QUANTITY] = int(payload.item_instances[uid][STACK.QUANTITY]) + 1
	check(not proven(payload)[0].is_empty(), "one unit more, edited in place, is refused")
	payload.item_instances[uid][STACK.QUANTITY] = int(payload.item_instances[uid][STACK.QUANTITY]) - 1
	check(proven(payload)[0].is_empty(), "the exact quantity is accepted again")
	payload.item_instances[uid].record["source_item_class_id"] = 1
	check(not proven(payload)[0].is_empty(), "another item under the same receipt is refused")
	payload = staged()
	check(proven(payload)[0].is_empty(), "the live stack is accepted")
	payload.item_instances.erase(uid)
	check(not proven(payload)[0].is_empty(), "a stack that disappears without its ledger row is refused")
	return true
