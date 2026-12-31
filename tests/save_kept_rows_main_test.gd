extends SceneTree
## A save writes the bag, the warehouse and the worn items again although most
## of them are what the last save wrote. The rows that did not change are now
## the read-only rows of that save (save_provenance_trim._kept_bag,
## owned_snapshot._kept_slots). This compares the written files with the ones
## the ordinary path writes, after edits nobody announced, and checks that no
## later edit reaches a save already handed to the worker.
##   godot --headless --path <repo> --script res://tests/save_kept_rows_main_test.gd
const QA = preload("res://tests/qa_class_selection.gd")
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const SNAPSHOT = preload("res://scripts/save/owned_snapshot.gd")
const HANDOFF = preload("res://tests/save_worker_shared_record_test.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("SAVE_KEPT_ROWS_FAIL: " + label)

class TemplateStore extends RefCounted:
	var template: Dictionary = {}
	func record(_id: String) -> Variant: return template

func _initialize() -> void: run.call_deferred()

func switch(on: bool) -> void:
	TRIM.keep_rows_enabled = on
	SNAPSHOT.keep_slots_enabled = on

func text(value: Variant) -> String: return JSON.stringify(value, "", true, true)

## The same data through the kept and the ordinary path.
func same(data: Dictionary, label: String, reuse: bool = true) -> Dictionary:
	TRIM.lock_records(data.item_instances)
	TRIM.lock_records(data.warehouse.instances)
	switch(false)
	var plain: String = text(SNAPSHOT.freeze(TRIM.for_file(data, {}, reuse, true), {}))
	switch(true)
	var before: String = var_to_str(data)
	var kept: Dictionary = SNAPSHOT.freeze(TRIM.for_file(data, {}, reuse, true), {})
	check(text(kept) == plain, label + ": the same text")
	check(var_to_str(data) == before, label + ": the live data is untouched")
	check(HANDOFF.shared(data, kept).is_empty(), label + ": the worker holds nothing of the live game: %s" % [HANDOFF.shared(data, kept).slice(0, 5)])
	return kept

func rows() -> void:
	var store := TemplateStore.new()
	for key: String in NATIVE_FIELDS.HEAVY: store.template[key] = [key]
	var template: Dictionary = store.template.duplicate(true)
	var saved_store: Object = NATIVE_FIELDS._store
	NATIVE_FIELDS.bind(store)
	NATIVE_FIELDS._cache.clear()
	var native := func(id: int, title: String) -> Dictionary:
		var record: Dictionary = template.duplicate(true)
		record.merge({"source_m_native_item": true, "source_item_class_id": id, "name": title, "list": [1, 2.0, {"x": 1}]})
		return record
	var receipt: Dictionary = {"schema": 1, "item_class_id": 7, "source_original_item": {"MaxStackAmount": 9}, "origin": {"kind": "drop", "floor": 3}, "quantity": 4}
	var data: Dictionary = {"gold": 1, "equipped_items": {"weapon": {"name": "검", "options": {"1": [1, 2.0]}}, "ring1": {}, "ring2": null},
		"item_instances": {
			"b": {"name": "나", "level": 0, "record": native.call(7, "나"), TRIM.RECEIPT: receipt.duplicate(true)},
			"a": {"name": "가", "level": 1, "record": native.call(8, "가"), TRIM.DROP: {"monster": 1}},
			"light": {"name": "라이트", "level": 1, "record": NATIVE_FIELDS.slim(native.call(10, "라이트")), TRIM.RECEIPT: receipt.duplicate(true)},
			"plain": {"name": "옛 검", "level": 2, "element": "", "element_level": 0},
			"custom": {"name": "다", "record": {"name": "다", TRIM.DROP: {"monster": 2}}}},
		"warehouse": {"stacks": {"나": 1}, "instances": {"w": {"name": "나", "level": 3, "record": native.call(7, "나"), TRIM.RECEIPT: receipt.duplicate(true)}}}}
	same(data, "first save")
	var hits: int = TRIM.kept_row_hits
	var slot_hits: int = SNAPSHOT.kept_slot_hits
	var first: Dictionary = same(data, "unchanged")
	check(TRIM.kept_row_hits == hits + 5 and SNAPSHOT.kept_slot_hits > slot_hits, "every unchanged entry with a locked record and every worn slot is kept")
	check(first.item_instances.keys() == data.item_instances.keys(), "the entries keep their order")
	check(not first.item_instances.a.has(TRIM.DROP) and not first.item_instances.b[TRIM.RECEIPT].has("source_original_item") and first.item_instances.b.record.get(TRIM.SAVED_TEMPLATE) == true, "the kept rows are the trimmed ones")
	var again: Dictionary = same(data, "unchanged again")
	check(is_same(first.item_instances.light, again.item_instances.light) and NATIVE_FIELDS.lazy(first.item_instances.light.record) and not first.item_instances.light.record.has(TRIM.SAVED_TEMPLATE), "a light record is written as it is, and handed over again")
	# So it is in a transaction's save, which decides nothing anew.
	TRIM._kept_rows.clear()
	var staged_light: Dictionary = same(data, "a transaction's save", false)
	check(is_same(staged_light.item_instances.light, same(data, "the next transaction's save", false).item_instances.light), "a light record needs no earlier decision")
	data.item_instances.light.level = 6
	check(same(data, "a light item's level edited in place", false).item_instances.light.level == 6, "its edited rank is written")
	first = same(data, "unchanged once more")
	again = same(data, "and again")
	check(is_same(first.item_instances.b, again.item_instances.b) and is_same(first.equipped_items.weapon, again.equipped_items.weapon), "an unchanged row is handed over, not copied")
	check(first.item_instances.b.is_read_only() and first.item_instances.b[TRIM.RECEIPT].origin.is_read_only() and first.equipped_items.weapon.options["1"].is_read_only(), "a kept row cannot be edited")
	check(not is_same(first.item_instances.b[TRIM.RECEIPT], data.item_instances.b[TRIM.RECEIPT]) and not data.item_instances.b.is_read_only() and not data.item_instances.b[TRIM.RECEIPT].is_read_only() and not data.equipped_items.weapon.options.is_read_only(), "the live entries stay editable and share nothing but the locked record")
	var held: String = text(again)
	# Edits nobody announces, at every depth; each must be in the next save and
	# in none that was handed over before.
	data.item_instances.b.level = 5
	check(same(data, "a field edited in place").item_instances.b.level == 5, "the edited rank is written")
	data.item_instances.b[TRIM.RECEIPT].quantity = 3
	check(same(data, "a receipt edited in place").item_instances.b[TRIM.RECEIPT].quantity == 3, "the edited quantity is written")
	data.item_instances.b.level = 5.0
	check(text(same(data, "a count that became a float").item_instances.b.level) == "5.0", "the type is written")
	# Equal values of another type are another value.
	for pair: Array in [[1, 1.0], [true, 1], ["x", &"x"], [0, false], [[1], [1.0]], [{"n": 2}, {"n": 2.0}]]:
		for order: Array in [pair, [pair[1], pair[0]]]:
			data.item_instances.b["probe"] = order[0]
			data.equipped_items.weapon["probe"] = order[0]
			same(data, "before a change of type only")
			data.item_instances.b["probe"] = order[1]
			data.equipped_items.weapon["probe"] = order[1]
			var typed: Dictionary = same(data, "a change of type only")
			check(var_to_str(typed.item_instances.b.probe) == var_to_str(order[1]) and var_to_str(typed.equipped_items.weapon.probe) == var_to_str(order[1]), "%s became %s: the new type is written" % [var_to_str(order[0]), var_to_str(order[1])])
	data.item_instances.b.erase("probe"); data.equipped_items.weapon.erase("probe")
	data.item_instances.b["is_locked"] = true
	check(same(data, "a new field").item_instances.b.is_locked == true, "a new field is written")
	data.item_instances.b.erase("is_locked")
	check(not same(data, "a removed field").item_instances.b.has("is_locked"), "a removed field is gone")
	data.equipped_items.weapon.options["1"].append(3)
	check(same(data, "a worn list edited in place").equipped_items.weapon.options["1"] == [1, 2.0, 3], "the worn edit is written")
	data.warehouse.instances.w.level = 4
	check(same(data, "a stored item edited in place").warehouse.instances.w.level == 4, "the stored edit is written")
	var record: Dictionary = data.item_instances.a.record.duplicate(true)
	record.name = "가+"
	data.item_instances.a.record = record
	check(same(data, "a replaced record").item_instances.a.record.name == "가+", "the replaced record is written")
	data.item_instances.a.record = record.duplicate(true)
	same(data, "an equal record that is another object")
	data.item_instances.erase("a")
	data.equipped_items.erase("ring1")
	check(not same(data, "a removed entry").item_instances.has("a") and not TRIM._kept_rows.item_instances.has("a") and not SNAPSHOT._slots.has("ring1"), "a removed entry is forgotten")
	data.item_instances["c"] = {"name": "라", "level": 0, "record": native.call(9, "라")}
	same(data, "a new entry")
	check(text(again) == held, "an earlier save never follows a later edit")
	# Another character with the same IDs and slots, and back again.
	var other: Dictionary = data.duplicate(true)
	other.item_instances = {"b": {"name": "남", "level": 9, "record": native.call(7, "남")}, "z": {"name": "하", "level": 1, "record": native.call(8, "하")}}
	other.warehouse = {"stacks": {}, "instances": {}}
	other.equipped_items = {"weapon": {"name": "다른 검"}}
	for turn: int in 2:
		var theirs: Dictionary = same(other, "another character, turn %d" % turn)
		check(theirs.item_instances.b.name == "남" and theirs.equipped_items.weapon.name == "다른 검", "the other character's own items")
		check(TRIM._kept_rows.item_instances.keys() == ["b", "z"] and TRIM._kept_rows.warehouse.is_empty() and SNAPSHOT._slots.keys() == ["weapon"], "nothing of the first character is kept: %s" % [TRIM._kept_rows.item_instances.keys()])
		var ours: Dictionary = same(data, "the first character again, turn %d" % turn)
		check(ours.item_instances.b.name == "나" and not TRIM._kept_rows.item_instances.has("z"), "and back: its own items")
	# A staged bag: its new records are not locked yet and are decided from
	# their own values, not remembered.
	var staged: Dictionary = data.duplicate(true)
	staged.item_instances.b.record = data.item_instances.b.record
	switch(false)
	var plain: String = text(TRIM.for_file(staged, {}, false, true))
	switch(true)
	check(text(TRIM.for_file(staged, {}, false, true)) == plain, "a staged bag has the same text")
	staged.item_instances.c.record.name = "마"
	check(TRIM.for_file(staged, {}, false, true).item_instances.c.record.name == "마", "an unlocked record is read again")
	# A definition that cannot be read now is not remembered as "nothing to
	# shorten".
	TRIM._kept_rows.clear(); TRIM._slim_memo.clear(); TRIM._locked_slim.clear()
	NATIVE_FIELDS._cache.clear()
	var full: Dictionary = store.template
	store.template = {}
	check(not same(data, "no definition").item_instances.b.record.has(TRIM.SAVED_TEMPLATE), "without its definition a record is written whole")
	store.template = full
	NATIVE_FIELDS._cache.clear()
	check(same(data, "the definition is back").item_instances.b.record.get(TRIM.SAVED_TEMPLATE) == true, "and shortened again once it can be read")
	var mine: Dictionary = TRIM.for_file(data)
	mine.item_instances.b.level = 77
	check(TRIM.for_file(data, {}, true, true).item_instances.b.level != 77, "every other caller gets entries of its own")
	NATIVE_FIELDS.bind(saved_store)
	NATIVE_FIELDS._cache.clear()
	TRIM._kept_rows.clear(); TRIM._slim_memo.clear(); TRIM._locked_slim.clear(); SNAPSHOT._slots.clear()

var _prior_files: Dictionary = {}
func remember_user_files() -> void:
	var directory: String = ProjectSettings.globalize_path("user://")
	for name: String in DirAccess.get_files_at(directory):
		if name.begins_with("twilight_v20_save"): _prior_files[name] = FileAccess.get_file_as_bytes(directory.path_join(name))

func restore_user_files() -> void:
	var directory: String = ProjectSettings.globalize_path("user://")
	for name: String in DirAccess.get_files_at(directory):
		if name.begins_with("twilight_v20_save") and not _prior_files.has(name): DirAccess.remove_absolute(directory.path_join(name))
	for name: String in _prior_files:
		var file := FileAccess.open(directory.path_join(name), FileAccess.WRITE)
		file.store_buffer(_prior_files[name]); file.close()

func written(world: Node) -> Dictionary:
	world._finish_background_save(true)
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	return value if value is Dictionary else {}

func saves() -> void:
	remember_user_files()
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main entry")
	world.field_population.set_process(false); world.player.set_physics_process(false); world.player.auto_enabled = false
	world.background_save_enabled = true; world.background_transactions_enabled = true
	for index: int in 5:
		var title: String = "시험 물건 %d" % index
		world.inventory[title] = 1
		world.item_instances["kept-%d" % index] = {"name": title, "level": 0, "record": {"name": title, "category": "장비", "type": "ring", "list": [index, 1.5, {"x": 1}], "source_document_id": index}}
	check(world._save_game(true) == OK, "first save")
	var uid: String = "kept-1"
	check(world.item_instances.has(uid) and world.item_instances[uid].record.is_read_only(), "the character owns a physical item with a locked record")
	var slot: String = ""
	for name: String in world.equipped_items:
		if world.equipped_items[name] is Dictionary and not world.equipped_items[name].is_empty(): slot = name
	if slot.is_empty():
		slot = "weapon"
		world.equipped_items[slot] = {"name": "시험 검", "options": {"a": [1]}}
	for round: int in 4:
		# In place, with no change mark.
		world.item_instances[uid]["kept_rows_probe"] = {"n": [round]}
		if round > 0: world.item_instances[uid].kept_rows_probe.n.append(round)
		world.equipped_items[slot]["kept_rows_probe"] = [round, {"n": round}]
		world.gold += 1
		check(world._save_game(true, {}, {}, false, true) == OK, "background save %d" % round)
		# Already with the worker: these must wait for the next save.
		world.item_instances[uid].kept_rows_probe.n.append("later")
		world.equipped_items[slot].kept_rows_probe[1].n = "later"
		var disk: Dictionary = written(world)
		check(text(disk.item_instances[uid].kept_rows_probe.n) == text(JSON.parse_string(text([round, round] if round > 0 else [round]))), "the bag edit of save %d and nothing later" % round)
		check(int(disk.equipped_items[slot].kept_rows_probe[1].n) == round and disk.equipped_items[slot].kept_rows_probe[1].n is float, "the worn edit of save %d and nothing later" % round)
		check(int(disk.gold) == world.gold, "gold of save %d" % round)
	world.item_instances[uid].erase("kept_rows_probe"); world.equipped_items[slot].erase("kept_rows_probe")
	for way: String in ["background", "synchronous", "transaction"]:
		var files: Array = []
		for on: bool in [true, false, true]:
			switch(on)
			var error: Error
			match way:
				"background": error = world._save_game(true, {}, {}, false, true)
				"synchronous": error = world._save_game(true)
				_: error = world._save_game(true, {"gold": world.gold, "item_instances": world.item_instances.duplicate(true)})
			check(error == OK, way + " save")
			files.append(written(world))
		for key: String in ["item_instances", "equipped_items", "warehouse", "growth", "ai_users", "original_skill_state", "card_draw_fusion", "title523", "gold"]:
			check(files[0].has(key) == files[1].has(key) and text(files[0].get(key)) == text(files[1].get(key)) and text(files[2].get(key)) == text(files[1].get(key)), "%s: %s is written the same" % [way, key])
	switch(true)
	# The worker reads beside the main thread: a container that is in two jobs
	# belongs to somebody who stays, and only the save's own rows may.
	var jobs: Array = []
	var ranked: Dictionary = world.ai_users.state.rank_users.users.duplicate()
	world.ai_users.state.rank_users.users["r1"] = {"name":"시험", "class_id":"elf", "level":80, "clan":"", "kills":1, "deaths":0}
	for round: int in 2:
		check(world._save_game(true, {}, {}, false, true) == OK, "save for the worker's data")
		jobs.append(world._background_save_job.data)
		written(world)
	check(HANDOFF.shared(world.item_instances, jobs[1].item_instances).is_empty() and HANDOFF.shared(world.warehouse.instances, jobs[1].warehouse.instances).is_empty() \
		and HANDOFF.shared(world.equipped_items, jobs[1].equipped_items).is_empty(), "the worker gets no container of the live bag, warehouse or worn items")
	for key: Variant in jobs[1]:
		if key in ["item_instances", "warehouse", "equipped_items"]: continue
		var held: Array = HANDOFF.shared(jobs[0].get(key), jobs[1][key], str(key))
		check(held.is_empty(), "the worker gets its own copy of %s: %s" % [key, held.slice(0, 4)])
	check(jobs[1].ai_users.has("rank_users"), "the locked ranking list is among them")
	world.ai_users.state.rank_users.users = ranked
	# Exports handed over without a second copy must be the save's own.
	check(world._save_game(true, {}, {}, false, true) == OK, "save before live edits")
	var before: Dictionary = {}
	for owner: Array in [["growth", world.growth.state], ["growth96", world.growth96.state], ["half_elixir523", world.half_elixir.state], ["source_dungeon523", world.source_dungeon_runs.state], ["title523", world.titles.state], ["inventory_automation", world.inventory_automation.state],
			[world.CLAN523.SAVE_KEY, world.clan523.state], [world.CONTENT523.SAVE_KEY, world.content523.state], [world.ITEM_LIFE523.SAVE_KEY, world.item_life523.state], [world.ITEM_BOOK523.SAVE_KEY, world.item_book523.state], [world.ITEM_INVOKE523.SAVE_KEY, world.item_invoke523.state],
			[world.DUNGEON_EXTRAS523.SAVE_KEY, world.dungeon_extras523.state], ["card_draw_fusion", world.card_draw_fusion.owned], ["original_skill_state", world.original_skills.catalog.learned], [world.AI_USER_STATE.SAVE_KEY, world.ai_users.state.state]]:
		before[owner[0]] = owner[1]
		mark(owner[1], true)
	var disk: Dictionary = written(world)
	for key: String in before:
		check(not text(disk.get(key)).contains("kept_rows_later"), "%s: an edit after the save is not in it" % key)
		mark(before[key], false)
	world.queue_free(); await process_frame
	restore_user_files()

## Adds or removes a key at every depth of a live state.
func mark(value: Variant, on: bool) -> void:
	if value is Dictionary:
		if value.is_read_only(): return
		for child: Variant in value.values(): mark(child, on)
		if value.is_typed(): return
		if on: value["kept_rows_later"] = 1
		else: value.erase("kept_rows_later")
	elif value is Array:
		for child: Variant in value: mark(child, on)

func run() -> void:
	rows()
	await saves()
	print("SAVE_KEPT_ROWS_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
