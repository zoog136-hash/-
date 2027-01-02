extends SceneTree
## Items are saved without the fields their original definition gives
## (save_provenance_trim.gd). A load puts those fields back for every character of
## the account, but only the entered one was shortened again: playing one
## character wrote the items of all others out in full, and each later save
## copied and wrote them again. Now the others stay as short as they were left.
## - rules on a definition made here: only equal fields go, the input is not
##   edited, without a definition nothing is shortened;
## - with the 523 pack, actual Main and two characters: the other character's
##   items are written byte for byte as that character left them; a file that
##   holds them in full is read as before and shortened by the next save; read
##   back, every record of every character is the same, whoever played.
## `-- --items=N` takes a larger bag and prints sizes and times.
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const FORM = preload("res://scripts/save/account_file_form.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const WAREHOUSE = preload("res://tests/warehouse_busy_retry_test.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SAVE := "user://twilight_v20_save.json"
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var world: Node

class Definitions extends Object:
	var rows: Dictionary = {}
	func record(id: String) -> Variant: return rows.get(id)

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DORMANT_RECORDS_SLIM_FAIL: ", label)
	return ok

func text(value: Variant) -> String: return JSON.stringify(value, "", true, true)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	rules()
	var ran: bool = PRESENCE.definitions()
	if ran: await play()
	ACCOUNT.session.clear()
	ACCOUNT.forget_durable()
	print("DORMANT_RECORDS_SLIM_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, ran, "two characters with original items on actual Main")))
	quit(0 if failures.is_empty() else 1)

## The steps of a load.
func form(account: Dictionary) -> Dictionary:
	var held: Dictionary = FORM.take(account)
	TRIM.loaded_save({ACCOUNT.KEY: account})
	return FORM.give(account, held)

func rules() -> void:
	var before: Variant = FIELDS._store
	var store := Definitions.new()
	store.rows["366"] = {"name": "가죽", "source_item_class_id": 366, "source_original_item": {"ID": 366.0, "Name": "가죽"}, "source_use_spec": {"kind": "none"}, "source_class_ids": [1, 2]}
	FIELDS.bind(store)
	var record: Dictionary = {"name": "가죽", "source_m_native_item": true, "source_item_class_id": 366, "source_original_item": {"ID": 366.0, "Name": "가죽"}, "source_use_spec": {"kind": "none"}, "source_class_ids": [1, 2], "note": "x"}
	var edited: Dictionary = record.duplicate(true)
	edited.source_use_spec = {"kind": "edited"}
	var state: Dictionary = {"level": 3, "item_instances": {"a": {"name": "가죽", "level": 2, "record": record}, "b": {"name": "가죽", "level": 0, "record": edited}, "c": {"name": "옛 물건", "level": 1}},
		"ground_drops": [{"item_record": record.duplicate(true), "physical_item": {"id": "g", "data": {"name": "가죽", "record": record.duplicate(true)}}}]}
	var account: Dictionary = {"schema": 2, "selected": "1", "shared": {"gold": 5, "warehouse": {"stacks": {}, "instances": {"w": {"name": "가죽", "record": record.duplicate(true)}}}},
		"characters": [{"id": "1", "state": {"level": 9}}, {"id": "2", "state": state}]}
	state.item_instances["s"] = {"name": "가죽", STACK.RECEIPT: {"schema": 1}, "record": record.duplicate(true)}
	var full: String = text(account)
	var short: Dictionary = form(account)
	check(text(account) == full, "the envelope of the load is not edited")
	var kept: Dictionary = short.characters[1].state
	for uid: String in ["a", "s"]:
		var row: Dictionary = kept.item_instances[uid].record
		check(row.get(TRIM.SAVED_TEMPLATE) == true and not row.has("source_original_item") and row.note == "x", "fields of the definition are left out, the rest stays: " + uid)
	check(kept.item_instances.a.level == 2 and kept.item_instances.b.record.source_use_spec == {"kind": "edited"} and kept.item_instances.c == state.item_instances.c, "a value of its own is kept")
	check(kept.ground_drops[0].item_record.has(TRIM.SAVED_TEMPLATE) and kept.ground_drops[0].physical_item.data.record.has(TRIM.SAVED_TEMPLATE), "on the floor too")
	check(is_same(short.characters[0], account.characters[0]) and is_same(short.shared, account.shared) and short.selected == "1", "the entered character and the shared state are not touched")
	var held: Dictionary = ACCOUNT.dormant_items({ACCOUNT.KEY: {"selected": "1", "characters": [{"id": "1", "state": state}, {"id": "2", "state": {"item_instances": {"a": state.item_instances.a, "s": {"name": "물약", STACK.RECEIPT: {"schema": 1}}}, "ground_drops": state.ground_drops}}]}})
	check(held == {"a": {}, "s": {"name": "물약", STACK.RECEIPT: {"schema": 1}}, "g": {}}, "of another character only receipted stacks are held whole")
	# A file with short records: its equipment waits as it is, stacks are completed.
	var read: Dictionary = JSON.parse_string(JSON.stringify(short))
	var as_read: String = text(read)
	var again: Dictionary = form(read)
	var items: Dictionary = read.characters[1].state.item_instances
	check(text(again) == as_read and items.keys() == JSON.parse_string(as_read).characters[1].state.item_instances.keys(), "short records are written as they were read, in their order")
	check(items.a.record.has(TRIM.SAVED_TEMPLATE) and items.s.record.get("source_use_spec") == {"kind": "none"}, "a stack is whole for its ownership proof")
	var whole_again: Dictionary = {ACCOUNT.KEY: JSON.parse_string(as_read)}
	TRIM.loaded_save(whole_again)
	check(read_text(whole_again[ACCOUNT.KEY]) == text(JSON.parse_string(full)), "read back, it is the whole envelope")
	var older: Dictionary = JSON.parse_string(full)
	older.characters[1].state.item_instances.b.record.source_class_ids = [1.0, 3.0]
	var healed: Dictionary = form(older).characters[1].state.item_instances
	check(healed.a.record.keys().size() == kept.item_instances.a.record.keys().size() and healed.b.record.source_class_ids == [1.0, 3.0] and healed.b.record.source_use_spec == {"kind": "edited"}, "1 and 1.0 are the same value of an earlier file, 2 and 3.0 are not")
	FIELDS.bind(null)
	check(text(form(account)) == full and text(form(JSON.parse_string(as_read))) == as_read, "without a definition nothing is shortened or lost")
	FIELDS.bind(before)
	store.free()

func option(name: String, fallback: int) -> int:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--%s=" % name): return int(value.get_slice("=", 1))
	return fallback

func enter(id: String) -> void:
	var store := ACCOUNT.new()
	check(store.open().get("ok", false) and store.select_character(id).get("ok", false), "the character is selected")
	store = null
	world = load("res://Main.tscn").instantiate()
	world.save_timer = -1e9
	root.add_child(world)
	current_scene = world
	world.set_process(false)
	for i: int in 30: await process_frame

func leave() -> void:
	world._finish_background_save(true)
	current_scene = null
	world.queue_free()
	world = null
	for i: int in 4: await process_frame

func save(worker: bool) -> void:
	world.gold += 1
	world.background_save_enabled = worker
	world.background_transactions_enabled = worker
	check((world._save_game(true, {"gold": world.gold}) if worker else world._save_game_durable(true)) == OK, "saved")
	world._finish_background_save(true)

func file() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SAVE))

## The items of `id` exactly as the file has them, whether selected or not.
func rows(data: Dictionary, id: String) -> Array:
	if data[ACCOUNT.KEY].selected == id: return [data.item_instances, data.ground_drops]
	for character: Dictionary in data[ACCOUNT.KEY].characters:
		if character.id == id: return [character.state.item_instances, character.state.ground_drops]
	return []

## `value` as a file gives it: whole numbers read back from JSON are 4.0.
func read_text(value: Variant) -> String: return text(JSON.parse_string(text(value)))

## The same with every field of the definitions put back.
func whole(data: Dictionary, id: String) -> String:
	var copy: Dictionary = data.duplicate(true)
	ACCOUNT.expand(copy)
	TRIM.loaded_save(copy)
	return read_text(rows(copy, id))

func marked(items: Dictionary) -> int:
	return items.values().filter(func(row: Dictionary) -> bool: return row.get("record") is Dictionary and row.record.has(TRIM.SAVED_TEMPLATE)).size()

func give(seed_value: int, amount: int) -> void:
	world.level = 80
	var wanted: Array = []
	var ids: Array = ROWS.rows("ItemClass")
	for at: int in ids.size():
		if wanted.size() >= amount: break
		var row: Dictionary = ids[(at * 7 + seed_value) % ids.size()]
		if row.get("TestItem") == true or world.source_item_definition(int(row.ID)).get("native_record", {}).is_empty(): continue
		wanted.append({"item_class_id": int(row.ID), "amount": 2, "bless_raw": 1, "enchant": 0})
	for one: Dictionary in wanted: INV.commit(world, [one], {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero"})
	for uid: String in world.item_instances.keys().slice(0, 9):
		if not world.item_instances[uid].has(STACK.RECEIPT): world.item_instances[uid].level = 3
	world.mark_ownership_changed()

func median(values: Array) -> float:
	values.sort()
	return values[values.size() / 2]

## Sizes and times while the other character rests.
func measure() -> void:
	var saves: Array = []
	var loads: Array = []
	for i: int in 15:
		var started: int = Time.get_ticks_usec()
		save(i % 2 == 1)
		saves.append((Time.get_ticks_usec() - started) / 1000.0)
	for i: int in 5:
		var started: int = Time.get_ticks_usec()
		world._load_game(true)
		loads.append((Time.get_ticks_usec() - started) / 1000.0)
	for i: int in 30: await process_frame
	save(false)
	var mark: Array = [OS.get_static_memory_usage() / 1024]
	ACCOUNT.forget_durable()
	mark.append(OS.get_static_memory_usage() / 1024)
	STACK.clear_proof_cache()
	mark.append(OS.get_static_memory_usage() / 1024)
	world.character_dormant_physical = {}
	mark.append(OS.get_static_memory_usage() / 1024)
	evidence["measured"] = {"file_kb": FileAccess.get_file_as_bytes(SAVE).size() / 1024, "save_ms": median(saves), "save_ms_max": saves[-1], "load_ms": median(loads), "load_ms_max": loads[-1],
		"static_kb": mark[0], "envelope_kb": mark[0] - mark[1], "proofs_kb": mark[1] - mark[2], "resting_items_kb": mark[2] - mark[3]}
	print("DORMANT_MEASURE ", evidence.measured)

func play() -> void:
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with("twilight_v20_save"):
			check(false, "the user directory must hold no save")
			return
	var store := ACCOUNT.new()
	store.open()
	var catalog := WAREHOUSE.Catalog.new()
	var left: String = str(store.create_character("쉬는캐릭터", 3, 2, catalog).get("id", ""))
	var played: String = str(store.create_character("노는캐릭터", 1, 1, catalog).get("id", ""))
	store = null
	var amount: int = option("items", 40)
	for id: String in [played, left]:
		await enter(id)
		give(11 if id == left else 3, amount)
		save(false)
		await leave()
	var as_left: Dictionary = file()
	var items: int = rows(as_left, left)[0].size()
	evidence["items"] = items
	check(items > 20 and marked(rows(as_left, left)[0]) > 20, "a character leaves its items shortened: %d of %d" % [marked(rows(as_left, left)[0]), items])
	var bytes: String = text(rows(as_left, left))
	var records: String = whole(as_left, left)
	# The other one plays.
	await enter(played)
	for worker: bool in [false, true, false]:
		save(worker)
		check(text(rows(file(), left)) == bytes, "the items of the other are written as it left them (worker %s)" % worker)
	check(whole(file(), left) == records, "and read back as the same records")
	check(ACCOUNT._durable.envelope.characters.any(func(c: Dictionary) -> bool: return c.id == left and marked(c.state.item_instances) > 20), "the kept envelope holds them short too")
	if option("items", 0) > 0: await measure()
	await leave()
	# A file of an earlier build: the other's items in full.
	var older: Dictionary = file()
	for character: Dictionary in older[ACCOUNT.KEY].characters:
		if character.id == left: TRIM._expand_in_place(character.state)
	check(marked(rows(older, left)[0]) == 0 and whole(older, left) == records, "an earlier build's file holds them in full")
	var out := FileAccess.open(SAVE, FileAccess.WRITE)
	out.store_string(JSON.stringify(older, "", true, true))
	out.close()
	ACCOUNT.forget_durable()
	await enter(played)
	check(world.patch523_owner_state_problem.is_empty() and not world.source_save_blocked, "it is entered as before")
	var resting: Dictionary = world.dormant_character_items()
	var others: Dictionary = rows(as_left, left)[0]
	check(resting.size() == items and others.keys().all(func(uid: String) -> bool: return resting.has(uid) and resting[uid].has(STACK.RECEIPT) == others[uid].has(STACK.RECEIPT)), "every ID of the other is known as taken")
	check(resting.values().all(func(row: Dictionary) -> bool: return row.is_empty() or row.has(STACK.RECEIPT)) and resting.values().any(func(row: Dictionary) -> bool: return row.is_empty()), "of its equipment the ID alone is held")
	var taken: String = resting.keys().filter(func(uid: String) -> bool: return resting[uid].is_empty())[0]
	check(not STACK.state_error({}, {taken: {"name": "겹친 물건"}}, {}, {}, [], resting).is_empty(), "an item here with the ID of one there is refused")
	save(true)
	check(text(rows(file(), left)) == bytes, "the next save shortens them")
	check(whole(file(), left) == records, "and no record changed")
	await leave()
	# Back to the one that rested.
	await enter(left)
	check(world.item_instances.size() == items and world.patch523_owner_state_problem.is_empty(), "it has all its items")
	check(world.item_instances.values().all(func(row: Dictionary) -> bool: return not (row.get("record") is Dictionary and row.record.has(TRIM.SAVED_TEMPLATE))), "whole in the game")
	save(false)
	check(whole(file(), left) == records, "its records are those it left")
	await leave()
