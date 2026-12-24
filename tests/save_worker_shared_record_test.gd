extends SceneTree
## JSON.stringify writes into every read-only dictionary it reads, so the save
## worker and the main thread crashed the game when both wrote the same locked
## item record as text (a save beside an automatic sale's preview, 2026-12-24).
## save_json and account_store._same must write locked records from copies of
## their own when they run on a worker, with the same bytes as JSON.stringify.
## With the former code the engine aborts here and the marker never prints.
const TEXT := preload("res://scripts/save/save_json.gd")
const ACCOUNT := preload("res://scripts/characters/account_store.gd")
const ROUNDS: int = 400
var checks: int = 0
var failures: Array[String] = []
var wrong: int = 0

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SAVE_WORKER_SHARED_RECORD_FAIL: ", label)

func _lock(value: Variant) -> void:
	if value is Dictionary:
		for child: Variant in value.values(): _lock(child)
		value.make_read_only()
	elif value is Array:
		for child: Variant in value: _lock(child)
		value.make_read_only()

## A save whose bag, worn items, floor and warehouse hold locked records.
func _payload() -> Dictionary:
	var bag: Dictionary = {}
	for i: int in 30:
		var record: Dictionary = {"name":"검 %d" % i, "cost":i * 1.5, "bonus":[1, 2.0, {"stat":"힘", "values":[i, i + 1]}], "native":{"id":i, "tags":["a", "b"], "none":null, "yes":true}}
		_lock(record)
		bag["uid%d" % i] = {"name":record.name, "level":i, "record":record, "receipt":{"quantity":i, "origin":{"kind":"grant"}}}
	var worn: Dictionary = {"weapon":bag.uid1.duplicate(true), "armor":null}
	_lock(worn.weapon)
	return {"item_instances":bag, "warehouse":{"stacks":{"물약":3}, "instances":{"w1":bag.uid2}}, "equipped_items":worn,
		"ground_drops":[{"id":"g", "item_record":bag.uid3.record}], "level":70, "position":[1.5, 2], "consumable_state":{"ledger":{"a":{"used":1}}}}

func _run() -> void:
	var data: Dictionary = _payload()
	var plain: String = JSON.stringify(data, "", true, true)
	check(TEXT.stringify(data) == plain and TEXT.text_of(data) == plain, "the main thread writes the bytes of JSON.stringify")
	var held: Array = [data.item_instances.uid1.record, data.equipped_items.weapon, data.ground_drops[0].item_record]
	var before: int = hash(data)
	for kind: String in ["save", "compare"]:
		wrong = 0
		var worker := Thread.new()
		worker.start(_work.bind(kind, data, plain))
		for i: int in ROUNDS:
			if JSON.stringify(data, "", true, true) != plain: wrong += 1
		worker.wait_to_finish()
		check(wrong == 0, "%s on a worker beside JSON.stringify on the main thread: %d wrong texts" % [kind, wrong])
	check(hash(data) == before and held.all(func(value: Dictionary) -> bool: return value.is_read_only())
		and is_same(held[0], data.item_instances.uid1.record) and is_same(held[2], data.ground_drops[0].item_record), "the live records are the same locked objects")
	var free: Dictionary = {"a":[1, {"b":2}], "c":{"d":[]}}
	check(is_same(TEXT._own(free), free), "a value without locked parts is not copied")
	var mixed: Dictionary = {"open":free, "locked":held[0]}
	var own: Dictionary = TEXT._own(mixed)
	check(own == mixed and is_same(own.open, free) and not own.locked.is_read_only() and not own.locked.bonus[2].is_read_only() and mixed.locked.is_read_only(), "only the locked part is copied, all levels")
	check(TEXT.mismatches == 0, "composed text equals the full text")
	print("SAVE_WORKER_SHARED_RECORD_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _work(kind: String, data: Dictionary, plain: String) -> void:
	for i: int in ROUNDS:
		if kind == "save":
			# Every record new to the text cache, as after a purchase or a load.
			TEXT._record_text.clear()
			if TEXT.stringify(data) != plain: wrong += 1
		elif not ACCOUNT._same(data, data): wrong += 1
