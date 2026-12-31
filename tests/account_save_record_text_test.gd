extends SceneTree
## A character of an account saved every bag record as new text each time: the
## account writer copied the rows a save already keeps, so save_json never met
## the same record twice. The rows are now handed through. This compares every
## file, byte for byte, with the file the same state gives when nothing is
## kept from an earlier save, after each kind of change a bag goes through, on
## the main thread and on the save worker, across characters and a reload.
## Needs a fresh XDG profile.
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const SAVE_JSON = preload("res://scripts/save/save_json.gd")
const SNAPSHOT = preload("res://scripts/save/owned_snapshot.gd")
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const DELETE = preload("res://scripts/loot/inventory_item_delete.gd")
const HANDOFF = preload("res://tests/save_worker_shared_record_test.gd")
const WAREHOUSE = preload("res://tests/warehouse_busy_retry_test.gd")
const ITEMS := 24
var checks: int = 0
var failures: Array[String] = []
var world: Node
var store: RefCounted
var worker: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	label = ("worker: " if worker else "main thread: ") + label
	if not ok:
		failures.append(label)
		printerr("ACCOUNT_RECORD_TEXT_FAIL ", label)
	return ok

func finish() -> void:
	ACCOUNT.session.clear(); ACCOUNT.forget_durable()
	print("ACCOUNT_RECORD_TEXT_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)

func title(id: String, index: int) -> String: return "기록 시험 반지 %s-%d" % [id, index]

func open_character(id: String) -> void:
	check(store.open().get("ok", false) and store.select_character(id).get("ok", false), "character selected")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	var fixture := WAREHOUSE.new()
	fixture.prepare(world)
	fixture.free()
	world.background_transactions_enabled = worker
	check(world.save_path() == store.path, "Main uses the account file")

func leave() -> void:
	world._finish_background_save(true)
	world.free()
	await process_frame

func bytes() -> PackedByteArray:
	world._finish_background_save(true)
	return FileAccess.get_file_as_bytes(store.path)

func save(changes: Dictionary = {}) -> void:
	# A save equal to the last one is not written. Only a transaction goes to
	# the worker.
	world.gold += 1
	var staged: Dictionary = changes if not changes.is_empty() or not worker else {"gold":world.gold}
	check(world._save_game(true, staged) == OK, "saved")
	check(world.background_save_pending() == worker, "written where expected")

func kept(on: bool) -> void:
	TRIM.keep_rows_enabled = on
	SNAPSHOT.keep_slots_enabled = on

## `file` against the file of the same state with nothing kept.
func same(label: String, reused: int = -1) -> Dictionary:
	var file: PackedByteArray = bytes()
	if reused >= 0: check(SAVE_JSON.record_hits - hits_before >= reused, "%s: at least %d records are reused (%d)" % [label, reused, SAVE_JSON.record_hits - hits_before])
	var texts: Dictionary = SAVE_JSON._record_text.duplicate()
	var hits: int = SAVE_JSON.record_hits
	SAVE_JSON._record_text.clear()
	kept(false)
	world.equipment_collections._last_payload_snapshot = {}
	var builds: int = world.equipment_collections.payload_json_builds
	check(world._save_game(true, {"gold":world.gold}) == OK, label + ": plain save")
	var plain: PackedByteArray = bytes()
	check(SAVE_JSON.record_hits == hits and (worker or world.equipment_collections.payload_json_builds > builds), label + ": the plain save writes every record again")
	kept(true)
	SAVE_JSON._record_text.clear()
	SAVE_JSON._record_text.merge(texts)
	if not check(file == plain, label + ": the same bytes"): differs(file.get_string_from_utf8(), plain.get_string_from_utf8())
	var disk: Variant = JSON.parse_string(file.get_string_from_utf8())
	hits_before = SAVE_JSON.record_hits
	return disk if disk is Dictionary else {}
var hits_before: int = 0

func differs(left: String, right: String) -> void:
	for at: int in mini(left.length(), right.length()):
		if left[at] != right[at]:
			printerr("  at ", at, ": ", left.substr(maxi(0, at - 60), 120), " | ", right.substr(maxi(0, at - 60), 120))
			return

func add_items(id: String) -> void:
	world.mark_ownership_changed()
	for index: int in ITEMS:
		world.inventory[title(id, index)] = 1
		world.item_instances["%s-%d" % [id, index]] = {"name":title(id, index), "level":0,
			"record":{"name":title(id, index), "category":"장비", "type":"ring", "slot":"ring", "description":"“따옴표” \\ \n 탭\t é 漢 😀 %d" % index, "list":[index, 1.5, {"x":1, "y":1.0}], "weight":1}}

func edits(id: String) -> void:
	var uid: String = id + "-1"
	var name: String = title(id, 1)
	add_items(id)
	hits_before = SAVE_JSON.record_hits
	save(); same("new items")
	save(); same("nothing changed", ITEMS)
	# Enhancement: the rolled entry is a copy, the others and the record are not.
	var staged: Dictionary = world.item_instances.duplicate(false)
	staged[uid] = SNAPSHOT.copy_sharing_locked(staged[uid])
	staged[uid].level = 3
	save({"item_instances":staged})
	world.item_instances = staged
	check(int(same("enhanced", ITEMS - 1).item_instances[uid].level) == 3, "the new rank is on disk")
	# The same in place, unannounced, and back again.
	for level: int in [4, 3, 4]:
		world.item_instances[uid].level = level
		save()
		check(int(same("rank %d in place" % level, ITEMS - 1).item_instances[uid].level) == level, "rank %d is on disk" % level)
	world._set_item_locked(name + "@@@" + uid, true)
	save()
	check(same("locked", ITEMS - 1).ui_preferences.item_locks.get(name + "@@@" + uid) == true, "the lock is on disk")
	world._set_item_locked(name + "@@@" + uid, false)
	save()
	check(not same("unlocked", ITEMS - 1).ui_preferences.item_locks.has(name + "@@@" + uid), "the lock is gone")
	# Engraving and blessing: on the entry, and as a record of its own.
	world.item_instances[uid]["is_engraved"] = true
	world.item_instances[uid]["bless_state"] = "blessed"
	save()
	check(same("engraved", ITEMS - 1).item_instances[uid].is_engraved == true, "the engraving is on disk")
	var record: Dictionary = world.item_instances[uid].record.duplicate(true)
	record["is_engraved"] = true
	record.list[2].x = 9
	world.item_instances[uid].record = record
	save()
	var disk: Dictionary = same("a replaced record", ITEMS - 1)
	check(disk.item_instances[uid].record.is_engraved == true and int(disk.item_instances[uid].record.list[2].x) == 9, "the new record is on disk, not the old text")
	world.item_instances[uid].erase("bless_state")
	save()
	check(not same("a removed field", ITEMS - 1).item_instances[uid].has("bless_state"), "the removed field is gone")
	# Two items trade records: the text goes by the record, not by the ID alone.
	var other: String = id + "-2"
	var mine: Dictionary = world.item_instances[uid]
	world.item_instances[uid] = world.item_instances[other]
	world.item_instances[other] = mine
	save()
	check(same("two entries swapped", ITEMS - 2).item_instances[uid].record.name == title(id, 2), "each entry has its own record")
	world.item_instances[other] = world.item_instances[uid]
	world.item_instances[uid] = mine
	save(); same("and swapped back", ITEMS - 2)
	# Warehouse and back, by the window's own request.
	world._warehouse_transfer(name, 1, "deposit", uid)
	check(world.warehouse.instances.has(uid) and not world.item_instances.has(uid), "stored")
	disk = same("stored", ITEMS - 1)
	check(disk.warehouse.instances.has(uid) and not disk.item_instances.has(uid) and disk[ACCOUNT.KEY].shared.warehouse.instances.has(uid), "the item moved on disk")
	save(); same("stored and saved again", ITEMS - 1)
	world.warehouse.instances[uid]["is_engraved"] = false
	save()
	check(same("a stored item edited", ITEMS - 1).warehouse.instances[uid].is_engraved == false, "the stored edit is on disk")
	world._warehouse_transfer(name, 1, "withdraw", uid)
	disk = same("taken back", ITEMS - 1)
	check(disk.item_instances.has(uid) and not disk.warehouse.instances.has(uid), "the item came back on disk")
	# Deleted, by the bag's own request.
	var quote: Dictionary = DELETE.quote(world, name + "@@@" + uid)
	check(quote.get("ok", false) and DELETE.commit(world, quote, 1).get("ok", false), "deleted")
	disk = same("deleted", ITEMS - 1)
	check(not disk.item_instances.has(uid) and not disk.inventory.has(name), "the deleted item is gone from the file")
	# Its ID with another item in it.
	world.inventory[name] = 1
	world.item_instances[uid] = {"name":name, "level":0, "record":{"name":name, "category":"장비", "type":"ring", "slot":"ring", "again":true}}
	save()
	check(same("another item under an old ID", ITEMS - 1).item_instances[uid].record == {"name":name, "category":"장비", "type":"ring", "slot":"ring", "again":true}, "nothing of the old text")

func bag_ids() -> Array:
	var ids: Array = world.item_instances.keys()
	ids.sort()
	return ids

## What the writer keeps is never part of the live game.
func detached() -> void:
	save(); bytes()
	var held: Dictionary = ACCOUNT.selected_record({ACCOUNT.KEY:ACCOUNT._durable.envelope}).state
	check(HANDOFF.shared(world.item_instances, held.item_instances).is_empty() and HANDOFF.shared(world.warehouse.instances, ACCOUNT._durable.envelope.shared.warehouse.instances).is_empty(), "the retained account shares nothing with the live bag and warehouse")

func run() -> void:
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with("twilight_v20_save"):
			printerr("ACCOUNT_RECORD_TEXT_FAIL fresh XDG profile required")
			quit(2)
			return
	# As in the exported game: a wrong text would be written, not replaced.
	SAVE_JSON.verify = false
	store = ACCOUNT.new()
	if not check(store.open().get("ok", false), "new account"): finish(); return
	var catalog := WAREHOUSE.Catalog.new()
	var first: Dictionary = store.create_character("기록기사", 1, 1, catalog)
	var second: Dictionary = store.create_character("기록요정", 2, 2, catalog)
	if not check(first.get("ok", false) and second.get("ok", false), "two characters"): finish(); return
	var bags: Dictionary = {}
	for on_worker: bool in [false, true]:
		worker = on_worker
		for record: Dictionary in [first, second]:
			var id: String = str(record.id)
			open_character(id)
			edits(("w" if worker else "m") + id.left(6))
			detached()
			bags[id] = bag_ids()
			await leave()
		# Back to each: the cache holds the other character's text.
		for record: Dictionary in [first, second, first]:
			var id: String = str(record.id)
			open_character(id)
			check(bag_ids() == bags[id], "the character has its own bag again")
			hits_before = SAVE_JSON.record_hits
			save(); same("entered again")
			save(); same("entered again, saved twice", ITEMS)
			await leave()
	check(SAVE_JSON._record_text.values().all(func(row: Array) -> bool: return row[0].is_read_only()), "only locked records are kept as text")
	finish()
