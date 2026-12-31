extends SceneTree
## An account save wrote every bag record as text again although save_json keeps
## the text of unchanged ones: the account writer deep-copied the locked records
## first, so none was ever recognized (0 hits in 40 saves). Actual Main with a
## two-character account, saved by the worker and on the main thread:
## - unchanged records are reused, a changed one is written new;
## - after every kind of change the file equals one written with nothing kept;
## - neither the worker nor the kept envelope holds a container of the live game;
## - saves go on while the main thread copies and writes the live records
##   (the crash of 2026-12-25, save_worker_shared_record_test).
## `-- --seconds=N` runs the last part longer, `-- --stored=N` with more items.
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const TEXT = preload("res://scripts/save/save_json.gd")
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const SNAPSHOT = preload("res://scripts/save/owned_snapshot.gd")
const HANDOFF = preload("res://tests/save_worker_shared_record_test.gd")
const WAREHOUSE = preload("res://tests/warehouse_busy_retry_test.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SIZES = preload("res://scripts/boot/kept_data_sizes.gd")
const BAG: int = 60
var world: Node
var store: RefCounted
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ACCOUNT_SAVE_REUSE_FAIL: ", label)
	return ok

func option(name: String, fallback: int) -> int:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--%s=" % name): return int(value.get_slice("=", 1))
	return fallback

func text(value: Variant) -> String: return JSON.stringify(value, "", true, true)

func row(index: int, title: String) -> Dictionary:
	return {"name": title, "level": index % 7, "element": "", "element_level": 0,
		"record": {"name": title, "category": "장비", "type": "ring", "list": [index, 1.5, {"x": [1, 2.0]}], "source_document_id": "test-%d" % index}}

func open(id: String) -> void:
	check(store.open().get("ok", false) and store.select_character(id).get("ok", false), "the character is selected")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	var fixture := WAREHOUSE.new()
	fixture.prepare(world)
	fixture.free()
	world.set_process(false)
	world.save_timer = -1000000.0
	world.background_save_enabled = true
	world.background_transactions_enabled = true

func leave() -> void:
	world._finish_background_save(true)
	current_scene = null
	world.queue_free()
	world = null
	for i: int in 4: await process_frame

func save(way: String) -> Dictionary:
	world.gold += 1
	var error: Error = world._save_game(true, {"gold": world.gold}) if way == "worker" else world._save_game_durable(true)
	check(error == OK, way + " save")
	world._finish_background_save(true)
	return JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))

func forget() -> void:
	TEXT._record_text.clear()
	TRIM._kept_rows.clear(); TRIM._slim_memo.clear(); TRIM._locked_slim.clear()
	SNAPSHOT._slots.clear()
	ACCOUNT.forget_durable()

## The items made here: a load completes the character's own original ones.
func made_here(file: Dictionary) -> String:
	var rows: Dictionary = {}
	for uid: String in file.item_instances:
		if uid.begins_with("reuse-"): rows[uid] = file.item_instances[uid]
	return text(rows)

## The bag, the warehouse and the other character as the file has them.
func parts(file: Dictionary) -> Array:
	return [text(file.item_instances), text(file.warehouse), text(file.equipped_items), text(file[ACCOUNT.KEY].characters.map(func(c: Dictionary) -> Variant: return c.state))]

func same(label: String) -> void:
	for way: String in ["worker", "main"]:
		var kept: Dictionary = save(way)
		forget()
		check(parts(kept) == parts(save(way)), "%s, %s save: the bytes of a save that keeps nothing" % [label, way])
		save(way)
	check(TEXT.mismatches == 0, label + ": no text differs from JSON.stringify")
	var held: Array = HANDOFF.shared(world.item_instances, ACCOUNT._durable.envelope.characters.filter(func(c: Dictionary) -> bool: return c.id == ACCOUNT.session.id)[0].state.item_instances)
	held.append_array(HANDOFF.shared(world.warehouse.instances, ACCOUNT._durable.envelope.shared.warehouse.instances))
	check(held.is_empty(), "%s: the kept envelope holds no container of the live game: %s" % [label, held.slice(0, 4)])

func run() -> void:
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with("twilight_v20_save"):
			check(false, "the user directory must hold no save")
			return finish()
	store = ACCOUNT.new()
	check(store.open().get("ok", false), "an empty account")
	var catalog := WAREHOUSE.Catalog.new()
	var other: Dictionary = store.create_character("다른캐릭터", 3, 2, catalog)
	var made: Dictionary = store.create_character("저장캐릭터", 1, 1, catalog)
	if not check(made.get("ok", false) and other.get("ok", false), "two characters"): return finish()
	await play(str(made.id), str(other.id))
	await leave()
	finish()

func finish() -> void:
	ACCOUNT.session.clear()
	ACCOUNT.forget_durable()
	print("ACCOUNT_SAVE_REUSE_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence}))
	quit(0 if failures.is_empty() else 1)

func play(id: String, other: String) -> void:
	open(id)
	var stored: int = option("stored", 20)
	for index: int in BAG:
		world.inventory["시험 물건 %d" % index] = 1
		world.item_instances["reuse-%d" % index] = row(index, "시험 물건 %d" % index)
	for index: int in stored:
		world.warehouse.stacks["맡긴 물건 %d" % index] = 1
		world.warehouse.instances["stored-%d" % index] = row(index, "맡긴 물건 %d" % index)
	# Rows of old items without a record are not kept between saves: the writer
	# must copy them (they would be the live game's own).
	world.inventory["옛 물건"] = 1; world.warehouse.stacks["옛 맡긴 물건"] = 1
	world.item_instances["reuse-old"] = {"name": "옛 물건", "level": 1, "element": "", "element_level": 0, "marks": {"list": [1, 2.0]}}
	world.warehouse.instances["stored-old"] = {"name": "옛 맡긴 물건", "level": 2, "element": "", "element_level": 0, "marks": {"list": [3]}}
	world.mark_ownership_changed()
	save("main")
	for way: String in ["worker", "main"]:
		save(way)
		TEXT.record_hits = 0; TEXT.record_misses = 0
		for i: int in 3: save(way)
		check(TEXT.record_misses == 0 and TEXT.record_hits >= 3 * (BAG + stored), "%s saves reuse the unchanged records: %d hits, %d misses" % [way, TEXT.record_hits, TEXT.record_misses])
	evidence["records"] = TEXT._record_text.size()
	evidence["texts_kb"] = int(SIZES.estimate(TEXT._record_text, 0, 100000) / 1024.0)
	same("unchanged")
	check(world.item_instances.has("reuse-old") and world.warehouse.instances.has("stored-old") and not TRIM._kept_rows.item_instances.has("reuse-old"), "old items without a record are in both, and not kept")
	world.item_instances["reuse-old"].marks.list.append(9)
	same("기록 없는 아이템")
	check(save("main").item_instances["reuse-old"].marks.list.size() == 3, "its edit is in the file")
	# Edits in place, with no change mark; the record stays locked.
	var one: Dictionary = world.item_instances["reuse-1"]
	one.level = 12
	same("강화")
	check(int(save("worker").item_instances["reuse-1"].level) == 12, "the new rank is in the file")
	one["is_locked"] = true
	world.ui_preferences.item_locks["reuse-1"] = true
	same("잠금")
	# 각인 and options replace the record.
	var record: Dictionary = one.record.duplicate(true)
	record["source_bless_raw"] = 128
	record.list[2].x.append(3)
	one.record = record
	TEXT.record_misses = 0
	var file: Dictionary = save("main")
	check(TEXT.record_misses == 1 and text(file.item_instances["reuse-1"].record.list) == text(JSON.parse_string(text(record.list))), "one replaced record is written new: %d" % TEXT.record_misses)
	same("각인")
	# To the warehouse, back, and away.
	var moved: Dictionary = world.item_instances["reuse-2"]
	world.item_instances.erase("reuse-2"); world.inventory.erase("시험 물건 2")
	world.warehouse.instances["reuse-2"] = moved; world.warehouse.stacks["시험 물건 2"] = 1
	world.mark_ownership_changed()
	same("맡기기")
	file = save("worker")
	check(not file.item_instances.has("reuse-2") and file.warehouse.instances.has("reuse-2"), "the item is only in the warehouse")
	world.warehouse.instances.erase("reuse-2"); world.warehouse.stacks.erase("시험 물건 2")
	world.item_instances["reuse-2"] = moved; world.inventory["시험 물건 2"] = 1
	world.mark_ownership_changed()
	same("찾기")
	world.item_instances.erase("reuse-3"); world.inventory.erase("시험 물건 3")
	world.mark_ownership_changed()
	same("삭제")
	check(not save("worker").item_instances.has("reuse-3"), "the deleted item is gone from the file")
	# The same ID again with other content.
	world.item_instances["reuse-3"] = row(99, "새 물건"); world.inventory["새 물건"] = 1
	world.mark_ownership_changed()
	same("같은 번호의 새 아이템")
	check(save("main").item_instances["reuse-3"].record.name == "새 물건", "the new item is in the file")
	# Another character, and back.
	var bag: String = made_here(save("worker"))
	await leave()
	open(other)
	# With the original pack a first load drops stored items of unknown names.
	check(not world.item_instances.has("reuse-1") and (PRESENCE.definitions() or world.warehouse.instances.has("stored-0")), "the other character has its own bag and the shared warehouse")
	world.item_instances["other-1"] = row(5, "남의 물건"); world.inventory["남의 물건"] = 1
	world.mark_ownership_changed()
	same("다른 캐릭터")
	check(save("worker").item_instances.keys().filter(func(uid: String) -> bool: return uid.begins_with("reuse-")).is_empty(), "nothing of the first bag is in the other's")
	await leave()
	open(id)
	check(made_here(save("main")) == bag, "back on the first character: the same items")
	same("재접속")
	world._load_game(true)
	same("불러오기")
	beside(option("seconds", 4))

## The main thread copies the live records shallow and writes them as text, all
## the time, while the worker saves; every tenth save is on the main thread.
func beside(seconds: int) -> void:
	var saves: int = 0
	var rounds: int = 0
	var live: Array = world.item_instances.values() + world.warehouse.instances.values()
	var end: int = Time.get_ticks_msec() + seconds * 1000
	while Time.get_ticks_msec() < end:
		saves += 1
		world.gold += 1
		world.item_instances["reuse-1"].level = saves % 15
		if saves % 7 == 0:
			var changed: Dictionary = world.item_instances["reuse-4"].record.duplicate(true)
			changed.list[0] = saves
			world.item_instances["reuse-4"].record = changed
			live = world.item_instances.values() + world.warehouse.instances.values()
		if saves % 50 == 0: TEXT._record_text.clear()
		if world._save_game(true, {} if saves % 10 == 0 else {"gold": world.gold}) != OK: check(false, "save %d" % saves)
		while world.background_save_pending() and not WorkerThreadPool.is_task_completed(world._background_save_task):
			for entry: Dictionary in live:
				rounds += 1
				var copies: Array = [entry.record.list.duplicate(false)] if entry.get("record") is Dictionary and entry.record.get("list") is Array else []
				text(entry)
				copies.clear()
			# The phone report measures the kept texts meanwhile.
			for name: String in SIZES.KEPT: SIZES.step()
	world._finish_background_save(true)
	check(SIZES._sizes.has("save_texts"), "the kept texts were measured beside the saves")
	evidence["beside"] = {"saves": saves, "records_written_beside": rounds}
	check(saves > 5 and rounds > 0, "%d saves beside %d written records" % [saves, rounds])
	same("after them")
