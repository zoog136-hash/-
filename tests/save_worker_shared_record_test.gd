extends SceneTree
## JSON.stringify writes into every read-only dictionary it reads, so the save
## worker and the main thread crashed the game when both wrote the same locked
## item record as text (a save beside an automatic sale's preview, 2026-12-24).
## save_json and account_store._same must write locked records from copies of
## their own when they run on a worker, with the same bytes as JSON.stringify.
## With the former code the engine aborts here and the marker never prints.
## A copy was not enough (CI, 2026-12-25): a shallow copy of an array shares its
## buffer, and the main thread's next JSON.stringify moves the original's while
## the worker reads it. The world save hands over no container of the live game
## (save_provenance_trim._private, owned_snapshot.freeze); the main thread may
## then do both to its records all the time.
const TEXT := preload("res://scripts/save/save_json.gd")
const ACCOUNT := preload("res://scripts/characters/account_store.gd")
const TRIM := preload("res://scripts/loot/save_provenance_trim.gd")
const SNAPSHOT := preload("res://scripts/save/owned_snapshot.gd")
const ROUNDS: int = 400
const HANDOFF_MSEC: int = 4000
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
	_array_part()
	_handoff_part()
	check(TEXT.mismatches == 0, "composed text equals the full text")
	print("SAVE_WORKER_SHARED_RECORD_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)

## _own() rebuilds an array beside JSON.stringify of the same one.
func _array_part() -> void:
	var drops: Array = _payload().ground_drops
	for i: int in 20: drops.append({"id":"g%d" % i, "item_record":drops[0].item_record})
	var stop: Array = [false]
	var worker := Thread.new()
	worker.start(func() -> void: while not stop[0]: TEXT._own(drops))
	var end: int = Time.get_ticks_msec() + HANDOFF_MSEC
	while Time.get_ticks_msec() < end: JSON.stringify(drops, "", true, true)
	stop[0] = true
	worker.wait_to_finish()
	check(TEXT._own(drops) == drops and not is_same(TEXT._own(drops), drops), "an array with locked parts is copied")

## What world._save_game hands to the worker, while the main thread copies the
## arrays of the live records shallow and writes the records as text.
func _handoff_part() -> void:
	var data: Dictionary = _payload()
	data.extra = data.item_instances.uid4.record
	var plain: String = JSON.stringify(data, "", true, true)
	var job: Dictionary = SNAPSHOT.freeze(TRIM.for_file(data, {}, true, true), {})
	check(JSON.stringify(job, "", true, true) == plain, "the worker gets the same content")
	check(shared(data, job).is_empty(), "and no container of the live game: %s" % [shared(data, job).slice(0, 5)])
	check(is_same(SNAPSHOT.freeze(TRIM.for_file(data, {}, true, true), {}).item_instances.uid1, job.item_instances.uid1), "an unchanged row is not copied again")
	var stop: Array = [false]
	var bad: Array = [0, 0]
	var worker := Thread.new()
	worker.start(func() -> void:
		while not stop[0]:
			TEXT._record_text.clear()
			bad[1] += 1
			if TEXT.stringify(job) != plain or not ACCOUNT._same(job.duplicate(true), job): bad[0] += 1)
	var end: int = Time.get_ticks_msec() + HANDOFF_MSEC
	while Time.get_ticks_msec() < end:
		for uid: String in data.item_instances:
			var record: Dictionary = data.item_instances[uid].record
			var copies: Array = [record.bonus.duplicate(false), record.native.tags.duplicate(false)]
			JSON.stringify(record, "", true, true)
			copies.clear()
	stop[0] = true
	worker.wait_to_finish()
	check(bad[0] == 0 and bad[1] > 0, "%d of %d worker texts are wrong" % bad)

## Paths where `job` holds the very container `live` holds.
static func shared(live: Variant, job: Variant, path: String = "") -> Array:
	var found: Array = []
	if typeof(live) != typeof(job) or not (live is Dictionary or live is Array): return found
	if is_same(live, job): return [path]
	for key: Variant in (live.keys() if live is Dictionary else range(mini(live.size(), job.size()))):
		if live is Array or job.has(key): found.append_array(shared(live[key], job[key], path + "/" + str(key)))
	return found

func _work(kind: String, data: Dictionary, plain: String) -> void:
	for i: int in ROUNDS:
		if kind == "save":
			# Every record new to the text cache, as after a purchase or a load.
			TEXT._record_text.clear()
			if TEXT.stringify(data) != plain: wrong += 1
		elif not ACCOUNT._same(data, data): wrong += 1
