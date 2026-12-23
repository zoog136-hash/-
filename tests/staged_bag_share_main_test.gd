extends SceneTree
## A transaction stages a deep copy of the whole bag to change one item. The
## save takes the live, locked record wherever the copy is still exactly equal
## (save_provenance_trim.gd share_unchanged), so only the changed item is
## trimmed, copied and locked again. Actual Main and its real saves: the file
## must hold the same text as without sharing, and nothing the transaction
## changed may be lost.
const QA = preload("res://tests/qa_class_selection.gd")
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const DIGEST = preload("res://scripts/loot/bag_digest.gd")
const BAG := 60
var checks: int = 0
var failures: Array[String] = []
var world: Node

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("STAGED_BAG_SHARE_FAIL: ", label)
	return ok

func item(index: int) -> Dictionary:
	return {"name": "시험 물건 %d" % index, "level": index % 3, "element": "", "record": {"name": "시험 물건 %d" % index, "slot": "ring", "type": "반지", "atk": index,
		"rate": 1.5 * index, "nested": {"rows": [{"ID": index, "Value": 1.0}, {"ID": 2}], "empty": {}}, "flags": [true, false]}}

func bag() -> Dictionary:
	var result: Dictionary = {}
	for index: int in BAG: result["share-%d" % index] = item(index)
	return result

func carry(instances: Dictionary) -> void:
	world.inventory = {}
	for uid: String in instances: world.inventory[instances[uid].name] = int(world.inventory.get(instances[uid].name, 0)) + 1
	world.item_instances = instances

func rules() -> void:
	var live: Dictionary = bag()
	TRIM.lock_records(live)
	var staged: Dictionary = live.duplicate(true)
	check(not staged["share-1"].record.is_read_only() and TRIM.share_unchanged(staged, live) == BAG, "every unchanged copy takes the live record")
	check(is_same(staged["share-1"].record, live["share-1"].record) and not is_same(staged["share-1"], live["share-1"]), "the record itself, in the entry that was staged")
	check(TRIM.share_unchanged(live, live) == 0 and TRIM.share_unchanged(null, live) == 0 and TRIM.share_unchanged(staged, null) == 0, "nothing to do for the live bag or without one")
	var edits: Dictionary = {
		"a value": func(r: Dictionary) -> void: r.atk = 99,
		"a number's type": func(r: Dictionary) -> void: r.atk = float(r.atk),
		"a nested value": func(r: Dictionary) -> void: r.nested.rows[1].ID = 3,
		"a nested type": func(r: Dictionary) -> void: r.nested.rows[0].Value = 1,
		"a new key": func(r: Dictionary) -> void: r.extra = null,
		"a removed key": func(r: Dictionary) -> void: r.erase("slot"),
		"a longer list": func(r: Dictionary) -> void: r.flags.append(true),
		"a text's type": func(r: Dictionary) -> void: r.slot = StringName(r.slot),
		"a list's type": func(r: Dictionary) -> void: r.flags = PackedInt32Array([1, 0]),
		"a value for nothing": func(r: Dictionary) -> void: r.type = null,
	}
	for label: String in edits:
		staged = live.duplicate(true)
		edits[label].call(staged["share-5"].record)
		var before: String = var_to_str(staged["share-5"].record)
		check(TRIM.share_unchanged(staged, live) == BAG - 1 and not is_same(staged["share-5"].record, live["share-5"].record) and var_to_str(staged["share-5"].record) == before, label + " keeps the staged record")
	staged = live.duplicate(true)
	staged["share-7"].level = 9
	staged["added"] = item(3)
	staged.erase("share-8")
	TRIM.share_unchanged(staged, live)
	check(staged["share-7"].level == 9 and live["share-7"].level == 7 % 3 and not staged["added"].record.is_read_only() and not staged.has("share-8") and staged.size() == BAG, "ranks, new and removed items stay as staged")
	# A shallow copy shares its entries with the live bag: they are not touched.
	staged = live.duplicate()
	staged["share-7"] = live["share-7"].duplicate(true)
	var entry: Dictionary = live["share-1"]
	check(TRIM.share_unchanged(staged, live) == 1 and is_same(staged["share-1"], entry) and is_same(live["share-1"], entry), "a shallow copy keeps the live entries")
	# The same record object with another rank or count is another bag content.
	staged = live.duplicate(true)
	TRIM.share_unchanged(staged, live)
	var before_digest: int = DIGEST.entry_hash("share-1", staged["share-1"])
	staged["share-1"].level = 12
	check(DIGEST.entry_hash("share-1", staged["share-1"]) != before_digest, "the bag digest sees a rank over a shared record")
	var open: Dictionary = bag()
	staged = open.duplicate(true)
	check(TRIM.share_unchanged(staged, open) == 0, "a live record that can still change is never shared")

func saved(label: String) -> Dictionary:
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(disk is Dictionary and disk.get("item_instances") is Dictionary, label + ": the file is written")
	return disk if disk is Dictionary else {}

## The same transaction with and without sharing, from the same live bag.
func transaction(label: String, change: Callable) -> void:
	var texts: Array = []
	for share: bool in [false, true]:
		TRIM.share_enabled = share
		carry(bag())
		check(world._save_game(true) == OK, label + ": the bag is saved first")
		var staged: Dictionary = world.item_instances.duplicate(true)
		change.call(staged)
		var wanted: Dictionary = staged.duplicate(true)
		check(world._save_game(true, {"item_instances": staged, "gold": int(world.gold)}) == OK, label + ": the transaction is saved")
		check(staged == wanted, label + ": the staged bag still says the same")
		var disk: Dictionary = saved(label)
		texts.append(JSON.stringify(disk.get("item_instances"), "", false, true))
		check(disk.get("item_instances", {}).size() == staged.size(), label + ": every item is in the file")
		carry(staged)
		check(world._save_game(true) == OK, label + ": and the next save works")
		texts.append(JSON.stringify(saved(label).get("item_instances"), "", false, true))
	TRIM.share_enabled = true
	check(texts[0] == texts[2] and texts[1] == texts[3] and texts[0].length() > 5000, label + ": the file holds the same text as without sharing")

func saves() -> void:
	transaction("nothing changed", func(_staged: Dictionary) -> void: pass)
	transaction("one item changed", func(staged: Dictionary) -> void:
		staged["share-4"].level = 5
		staged["share-4"].record.atk = 77)
	transaction("one item added", func(staged: Dictionary) -> void: staged["new-1"] = item(200))
	transaction("one item gone", func(staged: Dictionary) -> void: staged.erase("share-9"))
	transaction("keys in another order", func(staged: Dictionary) -> void:
		var record: Dictionary = {}
		var keys: Array = staged["share-11"].record.keys()
		keys.reverse()
		for key: Variant in keys: record[key] = staged["share-11"].record[key]
		staged["share-11"].record = record)
	transaction("types that compare alike elsewhere", func(staged: Dictionary) -> void:
		staged["share-12"].record.atk = float(staged["share-12"].record.atk)
		staged["share-13"].record.slot = StringName("ring")
		staged["share-14"].record.flags = PackedInt32Array([1, 0]))
	refused()
	again()
	# The background worker reads the shared records while play goes on.
	carry(bag())
	world.background_save_enabled = true
	world.background_transactions_enabled = true
	world._save_game(true)
	var staged: Dictionary = world.item_instances.duplicate(true)
	staged["share-2"].record.atk = 555
	check(world._save_game(true, {"item_instances": staged}) == OK and world.background_save_pending(), "a background transaction")
	carry(staged)
	staged["share-3"].level = 44
	world.item_instances.erase("share-6")
	var disk: Dictionary = saved("background")
	check(int(disk.item_instances["share-2"].record.atk) == 555 and int(disk.item_instances["share-3"].level) == 0 and disk.item_instances.has("share-6"), "writes the bag of its moment, not later changes")
	check(is_same(staged["share-3"].record, world.item_instances["share-3"].record) and staged["share-3"].record.is_read_only() and staged["share-10"].record.is_read_only(), "unchanged records stay locked")

## A check without a save and a refused write change nothing for the caller.
func refused() -> void:
	carry(bag())
	world._save_game(true)
	var staged: Dictionary = world.item_instances.duplicate(true)
	staged["share-1"].record.atk = 321
	check(world._save_game(true, {"item_instances": staged}, {}, true) == OK and not staged["share-2"].record.is_read_only(), "a check without a save shares nothing")
	var path: String = world.save_path()
	var file: String = FileAccess.get_sha256(path)
	var wanted: Dictionary = staged.duplicate(true)
	world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_FILE_CANT_WRITE
	check(world._save_game(true, {"item_instances": staged}) != OK, "the write fails")
	world.equipment_collections.test_save_writer = Callable()
	check(staged == wanted and world.item_instances["share-1"].record.atk == 1 and FileAccess.get_sha256(path) == file, "the staged bag, the live bag and the file are as before")
	check(world._save_game(true, {"item_instances": staged}) == OK, "the same transaction is saved on the next try")
	carry(staged)
	var disk: Dictionary = saved("retry")
	check(int(disk.item_instances["share-1"].record.atk) == 321 and disk.item_instances.size() == BAG, "once")

## Right after a saved transaction the same items change again, by the ways
## the game changes them (a new record, or a field of the entry), and are read
## back from the file.
func again() -> void:
	carry(bag())
	world._save_game(true)
	var staged: Dictionary = world.item_instances.duplicate(true)
	staged["share-20"].level = 1
	check(world._save_game(true, {"item_instances": staged}) == OK, "first change")
	carry(staged)
	for uid: String in ["share-20", "share-21"]:
		var entry: Dictionary = world.item_instances[uid]
		var record: Dictionary = entry.record.duplicate(true)
		record.is_engraved = true
		record.bless_state = "blessed"
		entry.record = record
		entry.level = 7
		entry.element = "fire"
		entry.element_level = 2
	world.item_instances.erase("share-22")
	world.inventory.erase("시험 물건 22")
	world.mark_ownership_changed()
	var next: Dictionary = world.item_instances.duplicate(true)
	next["share-23"].record.nested.rows[1].ID = 99
	check(world._save_game(true, {"item_instances": next}) == OK, "second change")
	carry(next)
	var disk: Dictionary = saved("again").item_instances
	for uid: String in ["share-20", "share-21"]:
		check(disk[uid].record.is_engraved == true and disk[uid].record.bless_state == "blessed" and int(disk[uid].level) == 7 and disk[uid].element == "fire" and int(disk[uid].element_level) == 2, uid + ": every new value is in the file")
	check(not disk.has("share-22") and int(disk["share-23"].record.nested.rows[1].ID) == 99 and int(disk["share-24"].record.nested.rows[1].ID) == 2, "a removed item is gone, a nested change is kept")

func run() -> void:
	rules()
	var directory: String = ProjectSettings.globalize_path("user://")
	var prior: Dictionary = {}
	for name: String in DirAccess.get_files_at(directory):
		if name.begins_with("twilight_v20_save"): prior[name] = FileAccess.get_file_as_bytes(directory.path_join(name))
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	check(QA.enter_game(world), "actual Main started")
	saves()
	world._finish_background_save(true)
	world.queue_free()
	await process_frame
	for name: String in DirAccess.get_files_at(directory):
		if name.begins_with("twilight_v20_save") and not prior.has(name): DirAccess.remove_absolute(directory.path_join(name))
	for name: String in prior:
		var file := FileAccess.open(directory.path_join(name), FileAccess.WRITE)
		if file != null: file.store_buffer(prior[name]); file.close()
	print("STAGED_BAG_SHARE_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
