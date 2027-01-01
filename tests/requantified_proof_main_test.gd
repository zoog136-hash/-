extends SceneTree
## A potion drunk or a scroll used changes the counts of its stack alone, and
## each change proved the stack's record against its whole original row again
## (current523_native_stack.gd _requantified, restoration_metadata). Kept or
## not, the verdict and every proven value must be those of the full proof,
## whatever else was changed in the entry.
const QA = preload("res://tests/qa_class_selection.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const USED := "source_native_stack_used_quantity"
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("REQUANTIFIED_PROOF_FAIL: ", label)
	return ok

func _initialize() -> void:
	run.call_deferred()

## Every way an entry can differ from the one proven.
func edits() -> Dictionary:
	return {
		"one used":func(e: Dictionary) -> void:
			e[STACK.QUANTITY] -= 1
			e[USED] += 1,
		"two used":func(e: Dictionary) -> void:
			e[STACK.QUANTITY] -= 2
			e[USED] += 2,
		"one more, not accounted":func(e: Dictionary) -> void: e[STACK.QUANTITY] += 1,
		"one less, not accounted":func(e: Dictionary) -> void: e[STACK.QUANTITY] -= 1,
		"used below zero":func(e: Dictionary) -> void:
			e[STACK.QUANTITY] += 1
			e[USED] -= 1,
		"all used":func(e: Dictionary) -> void:
			e[USED] += e[STACK.QUANTITY]
			e[STACK.QUANTITY] = 0,
		"handed over":func(e: Dictionary) -> void:
			e[STACK.QUANTITY] -= 1
			e[STACK.TRANSFERRED] = int(e.get(STACK.TRANSFERRED, 0)) + 1,
		"a count as a decimal number":func(e: Dictionary) -> void:
			e[STACK.QUANTITY] = float(e[STACK.QUANTITY]) - 1.0
			e[USED] = float(e[USED]) + 1.0,
		"no count":func(e: Dictionary) -> void: e.erase(USED),
		"another name":func(e: Dictionary) -> void:
			e.name = "다른 물건"
			e[STACK.QUANTITY] -= 1
			e[USED] += 1,
		"a rank":func(e: Dictionary) -> void:
			e.level = 1
			e[STACK.QUANTITY] -= 1
			e[USED] += 1,
		"a token rank":func(e: Dictionary) -> void:
			e[STACK.TOKEN_RANK] = 2
			e[USED] += int(e[STACK.QUANTITY]) - 1
			e[STACK.QUANTITY] = 1,
		"a larger grant":func(e: Dictionary) -> void:
			e[STACK.RECEIPT] = (e[STACK.RECEIPT] as Dictionary).duplicate(true)
			e[STACK.RECEIPT].granted_quantity = int(e[STACK.RECEIPT].granted_quantity) + 5
			e[STACK.QUANTITY] += 5,
		"another receipt owner":func(e: Dictionary) -> void:
			e[STACK.RECEIPT] = (e[STACK.RECEIPT] as Dictionary).duplicate(true)
			e[STACK.RECEIPT].issued_physical_id = "someone-else"
			e[STACK.QUANTITY] -= 1
			e[USED] += 1,
		"no receipt":func(e: Dictionary) -> void: e.erase(STACK.RECEIPT),
		"another item's record":func(e: Dictionary) -> void:
			e.record = (e.record as Dictionary).duplicate(true)
			e.record.source_item_class_id = 1
			e[STACK.QUANTITY] -= 1
			e[USED] += 1,
		"a changed record":func(e: Dictionary) -> void:
			e.record = (e.record as Dictionary).duplicate(true)
			e.record.slot = "weapon"
			e[STACK.QUANTITY] -= 1
			e[USED] += 1,
		"no record":func(e: Dictionary) -> void: e.erase("record"),
	}

func full(entry: Dictionary, uid: String) -> Dictionary:
	return STACK._proof_entry(entry, uid)

## The kept proof of a synthetic stack; without an original a full proof
## refuses it, so what is accepted here is accepted for its counts alone.
func synthetic() -> void:
	STACK.clear_proof_cache()
	STACK._select_proof_archive()
	var record: Dictionary = {"name":"시험 물약", "slot":"consumable", "sourceId":"test:1"}
	record.make_read_only()
	var receipt: Dictionary = {"schema":1, "granted_quantity":10, "item_class_id":0}
	var entry: Dictionary = {"name":"시험 물약", "level":0, "record":record, STACK.RECEIPT:receipt, STACK.QUANTITY:8, USED:2}
	var proven: Dictionary = {"record":record, "remaining":8, "used":2, "transferred":0, "receipt":receipt, "first_grant_receipt":receipt.duplicate(), "allocated_quantity":10}
	var accepted: Dictionary = {}
	for name: String in edits():
		for locked: bool in [true, false]:
			STACK._proof_cache["s"] = [STACK.SNAPSHOT.copy_sharing_locked(entry), proven.duplicate(), record, STACK.SOURCE.cache_generation()]
			var changed: Dictionary = entry.duplicate()
			if not locked: changed.record = record.duplicate(true)
			edits()[name].call(changed)
			var answer: Dictionary = STACK.proof_entry(changed, "s")
			if not answer.is_empty():
				accepted[name] = [answer.remaining, answer.used, answer.transferred]
				check(answer.allocated_quantity == 10 and answer.record == record and answer.receipt == receipt, name + ": the rest is what was proven")
			check(proven.remaining == 8 and proven.used == 2, name + ": the earlier proof keeps its counts")
	check(accepted == {"one used":[7, 3, 0], "two used":[6, 4, 0], "used below zero":[9, 1, 0], "handed over":[7, 2, 1], "a count as a decimal number":[7, 3, 0]}, "only counts that add up to the grant are accepted: %s" % str(accepted))
	STACK._proof_cache["s"] = [entry.duplicate(true), {"remaining":8, "used":2}, null]
	var less: Dictionary = entry.duplicate()
	edits()["one used"].call(less)
	check(STACK.proof_entry(less, "s").is_empty(), "a kept row without its record proves nothing")
	# The same original opened anew: what was proven before is not used.
	STACK._proof_cache["s"] = [STACK.SNAPSHOT.copy_sharing_locked(entry), proven.duplicate(), record, STACK.SOURCE.cache_generation()]
	check(not STACK.proof_entry(less, "s").is_empty(), "the proof is kept for this original")
	STACK._proof_cache["s"] = [STACK.SNAPSHOT.copy_sharing_locked(entry), proven.duplicate(), record, STACK.SOURCE.cache_generation() - 1]
	check(STACK.proof_entry(less, "s").is_empty(), "and not for one opened after it")
	STACK.clear_proof_cache()

func originals() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -1e9
	check(QA.enter_game(world), "actual Main started")
	for i: int in 4: await process_frame
	var given: int = 0
	for id: int in [237, 236, 366, 313, 226992]:
		var staged: Dictionary = INVENTORY.stage(world, [{"item_class_id":id, "amount":6, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
		if not staged.get("ok", false) or world._save_game(true, staged.overrides) != OK: continue
		world.inventory = staged.overrides.inventory
		world.item_instances = staged.overrides.item_instances
		given += 1
	check(given >= 4, "original stacks are owned: %d" % given)
	world._save_game(true)
	var reused: int = 0
	var stacks: int = 0
	for uid: String in world.item_instances:
		var entry: Dictionary = world.item_instances[uid]
		if not entry.has(STACK.RECEIPT) or int(entry[STACK.QUANTITY]) < 3: continue
		stacks += 1
		var record: Dictionary = STACK.D.current_owned_record(entry.record)
		for turn: int in 2:
			var asked: Dictionary = STACK.restoration_metadata(record)
			check(asked == STACK._restoration_metadata(record) or int(record.source_item_class_id) not in [236, 237] and asked == {"ok":false}, "%s: the same restoration row" % entry.name)
			asked["ok"] = "edited by the caller"
		for name: String in edits():
			for copied: bool in [false, true]:
				STACK.clear_proof_cache()
				check(STACK.proof_entry(entry, uid) == full(entry, uid) and not full(entry, uid).is_empty(), "%s: proven" % entry.name)
				var changed: Dictionary = entry.duplicate(copied)
				edits()[name].call(changed)
				var before: int = STACK.requantified_count
				var quick: Dictionary = STACK.proof_entry(changed, uid)
				var slow: Dictionary = full(changed, uid)
				check(quick == slow, "%s, %s, %s: as proven in full" % [entry.name, name, "copied" if copied else "shared"])
				check(STACK.proof_entry(changed, uid) == slow and STACK.proof_entry(entry, uid) == full(entry, uid), "%s, %s: also asked again, and for the first entry" % [entry.name, name])
				if name == "one used":
					check(STACK.requantified_count > before, "%s: a use proves no record again" % entry.name)
					reused += 1
	check(stacks >= 4 and reused == stacks * 2, "every stack was used once: %d of %d" % [reused, stacks])
	world.queue_free()
	await process_frame

func run() -> void:
	synthetic()
	if not STACK.SOURCE.identity().is_empty(): await originals()
	print("REQUANTIFIED_PROOF_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
