extends SceneTree
## 축복의 성수 is kept as a count (counted_waters523.gd), no longer as one
## physical entry per piece.
## Always (synthetic): which entries become the count and which stay, one form
## per name, the backup rules, and that running twice changes nothing.
## With the original pack, on actual Main: an older save with entries in the
## bag and the warehouse keeps every total; a locked
## entry stays; no backup means no change; a failed save loads again; pieces
## are used, stored, dropped, picked up, deleted and granted as a count.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const WATERS = preload("res://scripts/loot/counted_waters523.gd")
const SYMBOLS = preload("res://scripts/growth/symbol_source523.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const REFS = preload("res://scripts/loot/item_period_stock523.gd")
const BATCH = preload("res://scripts/warehouse/warehouse_batch.gd")
const DELETE = preload("res://scripts/loot/inventory_item_delete.gd")
const MARK = "COUNTED_WATERS_RESULT"
const LARGE = 117304
const BOUND = 197511
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var ran: bool = false
var w: Node
var symbols: RefCounted
var next_uid: int = 1

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("COUNTED_WATERS_FAIL ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func frames(count: int) -> void:
	for i: int in count: await process_frame

func finish() -> void:
	print(MARK, " ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, ran, "older saves with blessing waters on actual Main")))
	quit(0 if failures.is_empty() else 1)

func name_of(id: int) -> String: return str(symbols.item_record(id).name)

## `count` entries of water `id` as the supplier of older builds wrote them.
func old_entries(id: int, count: int, into: Dictionary) -> Array:
	var made: Array = []
	for i: int in count:
		var uid: String = "old%d" % next_uid
		next_uid += 1
		into[uid] = {"name":name_of(id),"level":0,"record":symbols.item_record(id)}
		made.append(uid)
	return made

func held(instances: Dictionary, id: int) -> int: return WATERS.entries(instances, name_of(id)).size()

## --- Rules ---------------------------------------------------------------------

class Vault extends RefCounted:
	var stacks: Dictionary = {}
	var instances: Dictionary = {}

class Host extends RefCounted:
	var inventory: Dictionary = {}
	var item_instances: Dictionary = {}
	var warehouse: Vault = Vault.new()
	var ui_preferences: Dictionary = {"item_locks":{}}
	var quickslots: Array = []
	var rows: Dictionary = {}
	func _catalog_item_from_source_id(key: String) -> Dictionary: return rows.get(key, {})
	func _item_locked(name: String, uid: String = "") -> bool: return bool(ui_preferences.item_locks.get(name + ("@@@" + uid if not uid.is_empty() else ""), false))

func host() -> Host:
	var made := Host.new()
	for id: int in WATERS.IDS: made.rows["m523:item:%d" % id] = symbols.item_record(id)
	return made

func path(name: String) -> String:
	var folder: String = "user://counted-waters-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(folder)
	return folder.path_join(name)

func copies(file: String) -> Array:
	return Array(DirAccess.get_files_at(file.get_base_dir())).filter(func(found: String) -> bool: return found.begins_with(file.get_file() + WATERS.BACKUP))

func rules() -> void:
	var bytes: PackedByteArray = "an older save".to_utf8_buffer()
	var name: String = name_of(LARGE)
	# Every water, in the bag and the warehouse, read back from JSON.
	var world: Host = host()
	for id: int in WATERS.IDS:
		old_entries(id, 3, world.item_instances); world.inventory[name_of(id)] = 3
		old_entries(id, 2, world.warehouse.instances); world.warehouse.stacks[name_of(id)] = 2
	world.item_instances = JSON.parse_string(JSON.stringify(world.item_instances))
	var totals: Array = [world.inventory.duplicate(), world.warehouse.stacks.duplicate()]
	world.quickslots = [{"kind":"item","id":name,"auto":false,"instance_id":WATERS.entries(world.item_instances, name)[0],"unit_source":"m523:item:117304","unit_bless":0}, null]
	var file: String = path("all.json")
	check(WATERS.fold(world, file, bytes, REFS) == {"converted":50,"problem":"","surplus":[]}, "50 entries of ten waters become counts")
	check(world.item_instances.is_empty() and world.warehouse.instances.is_empty() and [world.inventory, world.warehouse.stacks] == totals, "no entry is left and every count is the same")
	check(world.quickslots == [{"kind":"item","id":name,"auto":false}, null], "a quick slot of one entry names the stack (%s)" % str(world.quickslots))
	check(copies(file).size() == 1 and FileAccess.get_file_as_bytes(file.get_base_dir().path_join(copies(file)[0])) == bytes, "the older save is copied")
	check(WATERS.fold(world, file, "newer".to_utf8_buffer(), REFS).converted == 0 and [world.inventory, world.warehouse.stacks] == totals, "a second run changes nothing")
	# Again entries of an older app: the readable copy is enough.
	old_entries(LARGE, 1, world.item_instances); world.inventory[name] += 1
	check(WATERS.fold(world, file, "newer".to_utf8_buffer(), REFS).converted == 1 and copies(file).size() == 1 and int(world.inventory[name]) == 4, "entries of an older app join; no second copy")
	# A damaged copy is no copy; it is kept, and a new one is made.
	var damaged: FileAccess = FileAccess.open(file.get_base_dir().path_join(copies(file)[0]), FileAccess.WRITE)
	damaged.store_string("x"); damaged.close()
	old_entries(LARGE, 1, world.item_instances); world.inventory[name] += 1
	check(WATERS.fold(world, file, bytes, REFS).converted == 0 and held(world.item_instances, LARGE) == 1, "the damaged copy is not written again: nothing changes")
	check(WATERS.fold(world, file, "newer".to_utf8_buffer(), REFS).converted == 1 and copies(file).size() == 2, "another save gets its own copy")
	# What cannot be a count.
	for kind: String in ["locked","name locked","missing","dated","field","level","record"]:
		world = host()
		var uids: Array = old_entries(LARGE, 4, world.item_instances)
		world.inventory[name] = 4
		match kind:
			"locked": world.ui_preferences.item_locks[name + "@@@" + str(uids[1])] = true
			"name locked": world.ui_preferences.item_locks[name] = true
			"missing": world.inventory[name] = 3 # and none in the warehouse
			"dated":
				world.item_instances[uids[1]].record.sourceId = "m523:item:196513"
				world.item_instances[uids[1]].record.source_item_class_id = 196513
			"field": world.item_instances[uids[1]]["source_reward_quantity"] = 1
			"level": world.item_instances[uids[1]].level = 1
			"record": world.item_instances[uids[1]].record.source_original_item.Weight = 1.0
		var before: Array = [world.inventory.duplicate(), world.item_instances.duplicate(true)]
		var kept: String = path(kind + ".json")
		check(WATERS.fold(world, kept, bytes, REFS).converted == 0 and [world.inventory, world.item_instances] == before and copies(kept).is_empty(), "%s: the whole name keeps its entries, no copy is made" % kind)
		check(WATERS.needs_entry(symbols.item_record(LARGE), world.item_instances) and not WATERS.needs_entry(symbols.item_record(163744), world.item_instances), "%s: new pieces of this name get entries, of another name none" % kind)
	# Storing one piece left its entry behind: the count is what is held.
	world = host()
	old_entries(LARGE, 5, world.item_instances); world.inventory[name] = 2; world.warehouse.stacks[name] = 3
	var left: Dictionary = WATERS.fold(world, path("left.json"), bytes, REFS)
	check(left.converted == 5 and left.surplus.size() == 1 and str(left.surplus[0]).contains("수량 2 · 기록 5") and int(world.inventory[name]) == 2 and int(world.warehouse.stacks[name]) == 3 and world.item_instances.is_empty(), "entries left behind by a stored piece add nothing to the count")
	# Bound and unbound stay two names; an entry of one under the other's name stays.
	world = host()
	old_entries(LARGE, 2, world.item_instances); old_entries(BOUND, 3, world.item_instances)
	world.inventory = {name:2, name_of(BOUND):3}
	check(WATERS.fold(world, path("bound.json"), bytes, REFS).converted == 5 and world.inventory == {name:2, name_of(BOUND):3} and name != name_of(BOUND), "bound and unbound waters keep their own counts")
	world.item_instances = {"odd":{"name":name,"level":0,"record":symbols.item_record(BOUND)}}
	check(WATERS.fold(world, path("bound2.json"), bytes, REFS).converted == 0 and world.item_instances.size() == 1, "a bound record under the unbound name stays")
	# Nothing with data of its own is folded, whatever its count says.
	world = host()
	var special: Dictionary = {
		"sword7":{"name":"장검","level":7,"element":"불","element_level":2,"record":{"name":"장검","slot":"weapon"}},
		"sword0":{"name":"장검","level":0,"element":"","element_level":0,"record":{"name":"장검","slot":"weapon"}},
		"blessed":{"name":"축복의 성수 투구","level":4,"record":{"name":"축복의 성수 투구","slot":"helmet","bless_state":"blessed"}},
		"stack":{"name":"물약","level":0,"record":{"name":"물약"},"source_native_stack_quantity":30,"source_native_stack_receipt":{"item_class_id":233}},
		"look":{"name":"물약","level":0,"record":{"name":"물약"}},
		"field":{"name":name_of(117284),"level":0,"record":symbols.item_record(117284),"quest_reward_receipt":{"quest_id":"q"}},
		"level":{"name":name_of(117294),"level":2,"record":symbols.item_record(117294)},
	}
	for stored: bool in [false, true]:
		var into: Dictionary = world.warehouse.instances if stored else world.item_instances
		var beside: Dictionary = world.warehouse.stacks if stored else world.inventory
		for uid: String in special:
			into[uid + ("w" if stored else "")] = special[uid].duplicate(true)
			beside[special[uid].name] = 1 # fewer than its entries for 장검 and 물약
		old_entries(LARGE, 3, into); beside[name] = 3
	var unchanged: Array = [var_to_bytes(world.inventory), var_to_bytes(world.warehouse.stacks)]
	var answered: Dictionary = WATERS.fold(world, path("own.json"), bytes, REFS)
	check(answered.converted == 6 and special.keys().all(func(uid: String) -> bool: return var_to_bytes(world.item_instances.get(uid)) == var_to_bytes(special[uid]) and var_to_bytes(world.warehouse.instances.get(uid + "w")) == var_to_bytes(special[uid])) and world.item_instances.size() == special.size() and world.warehouse.instances.size() == special.size(), "entries with data of their own stay byte for byte (%d and %d of %d)" % [world.item_instances.size(), world.warehouse.instances.size(), special.size()])
	check([var_to_bytes(world.inventory), var_to_bytes(world.warehouse.stacks)] == unchanged, "and no count changes")
	# The reset scroll is not a counted water.
	check(not WATERS.counted(symbols.item_record(231772)) and WATERS.needs_entry(symbols.item_record(231772), {}), "문양 초기화 두루마리 keeps its entries")
	# No copy, no change.
	for bad: Array in [["user://no-such-folder-%d/x.json" % OS.get_process_id(), bytes], ["", bytes], [path("empty.json"), PackedByteArray()]]:
		world = host()
		old_entries(LARGE, 2, world.item_instances); world.inventory[name] = 2
		var answer: Dictionary = WATERS.fold(world, bad[0], bad[1], REFS)
		check(answer.converted == 0 and not answer.problem.is_empty() and held(world.item_instances, LARGE) == 2 and int(world.inventory[name]) == 2, "without a copy the entries stay (%s)" % str(bad[0]))
	# One form in a container that receives a piece.
	world = host()
	var counts: Dictionary = {name:6}
	var bag: Dictionary = {}
	var came: Array = old_entries(LARGE, 1, bag)
	WATERS.settle(world, name, counts, bag, came, 1)
	check(bag.is_empty() and counts == {name:6}, "a piece that comes to a count joins it")
	bag = {}
	var own: Array = old_entries(LARGE, 2, bag)
	WATERS.settle(world, name, counts, bag, [""], 4)
	check(held(bag, LARGE) == 6 and bag.has(own[0]) and bag.values().all(func(entry: Dictionary) -> bool: return WATERS.plain(entry, symbols.item_record(LARGE))), "a count that comes to entries gets entries")
	bag = {}
	old_entries(LARGE, 2, bag)
	WATERS.settle(world, name, {name:300}, bag, [""], 4)
	check(held(bag, LARGE) == 6, "of a larger count only the 4 new pieces get entries (%d)" % held(bag, LARGE))
	# A count larger than its entries is not filled up.
	world = host()
	var some: Array = old_entries(LARGE, 6, world.item_instances); world.inventory[name] = 296
	world.ui_preferences.item_locks[name + "@@@" + str(some[0])] = true
	check(WATERS.fold(world, path("larger.json"), bytes, REFS) == {"converted":0,"problem":"","surplus":[]} and held(world.item_instances, LARGE) == 6 and int(world.inventory[name]) == 296, "a larger count beside a locked entry stays")
	no_rows(bytes)

## Without the original ItemClass row a count cannot be used (plain_recharge).
func no_rows(bytes: PackedByteArray) -> void:
	var name: String = name_of(LARGE)
	var rows_of: Callable = WATERS.test_row
	for kind: String in ["missing","another version"]:
		WATERS.test_row = func(id: int) -> Dictionary: return {} if kind == "missing" else symbols.data.items[str(id)].merged({"Weight":5.0}, true)
		var world: Host = host()
		old_entries(LARGE, 4, world.item_instances); world.inventory[name] = 4
		old_entries(LARGE, 2, world.warehouse.instances); world.warehouse.stacks[name] = 2
		world.inventory[name_of(118143)] = 10 # a count saved with the rows
		var before: Array = [world.inventory.duplicate(), world.item_instances.duplicate(true), world.warehouse.instances.duplicate(true)]
		var file: String = path("rows-%s.json" % kind.left(3))
		check(WATERS.fold(world, file, bytes, REFS).converted == 0 and [world.inventory, world.item_instances, world.warehouse.instances] == before and copies(file).is_empty(), "original row %s: every entry stays, no copy" % kind)
		# A new piece is picked up beside the count: it gets an entry.
		var record: Dictionary = symbols.item_record(118143)
		world.item_instances = symbols.prepare_pickup({"item_name":record.name,"item_record":record,"quantity":1}, world.item_instances, 1).item_instances
		world.inventory[record.name] += 1
		check(held(world.item_instances, 118143) == 1 and WATERS.needs_entry(symbols.item_record(163744), {}), "original row %s: a new piece gets an entry" % kind)
		check(WATERS.complete(world, record.name, 11, world.item_instances, 1, 10) == 0 and WATERS.fold(world, file, bytes, REFS).converted == 0, "original row %s: the count is not filled up with entries" % kind)
		WATERS.test_row = rows_of
		check(WATERS.fold(world, file, bytes, REFS).converted == 7 and world.item_instances.is_empty() and world.warehouse.instances.is_empty() and int(world.inventory[name]) == 4 and int(world.warehouse.stacks[name]) == 2 and int(world.inventory[record.name]) == 11, "with the rows again all of them are counts, every piece is there")

## --- Actual Main ----------------------------------------------------------------

func enter() -> bool:
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene = w
	w.save_timer = -100000
	await frames(2)
	if not check(QA.enter_game(w, "기사"), "actual Main map entry"): return false
	return await settle_main()

func settle_main() -> bool:
	await QA.wait_for_aden_source(self, w)
	w.set_process(false)
	w.field_population.set_process(false)
	w._clear_monsters()
	w.level = 90
	await frames(3)
	return true

func leave() -> void:
	w._finish_background_save(true)
	w.queue_free()
	await frames(4)

func amounts(counts: Dictionary) -> Dictionary:
	var found: Dictionary = {}
	for id: int in WATERS.IDS:
		if int(counts.get(name_of(id), 0)) > 0: found[id] = int(counts[name_of(id)])
	return found

func none_left() -> bool:
	return WATERS.IDS.all(func(id: int) -> bool: return held(w.item_instances, id) == 0 and held(w.warehouse.instances, id) == 0)

## What an older build kept: the count and one entry for every piece.
func older(id: int, count: int, stored: bool = false) -> Array:
	var counts: Dictionary = w.warehouse.stacks if stored else w.inventory
	w.mark_ownership_changed()
	counts[name_of(id)] = int(counts.get(name_of(id), 0)) + count
	return old_entries(id, count, w.warehouse.instances if stored else w.item_instances)

func older_save() -> void:
	var large: String = name_of(LARGE)
	for id: int in WATERS.IDS: older(id, 4)
	for id: int in WATERS.IDS.slice(0, 7): older(id, 3, true)
	var bag: Dictionary = amounts(w.inventory)
	var vault: Dictionary = amounts(w.warehouse.stacks)
	w.quickslots[0] = preload("res://scripts/quickslots/item_binding.gd").create({"name":large,"id":WATERS.entries(w.item_instances, large)[2]}, w.item_instances[WATERS.entries(w.item_instances, large)[2]])
	check(w._save_game(true) == OK, "the older save is written")
	var file: String = w.save_path()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(file)
	await leave()
	if not await enter(): return
	check(none_left() and amounts(w.inventory) == bag and amounts(w.warehouse.stacks) == vault, "every count of the bag and the warehouse is the same (%s, %s)" % [str(amounts(w.inventory)), str(amounts(w.warehouse.stacks))])
	check(copies(file).size() == 1 and FileAccess.get_file_as_bytes(file.get_base_dir().path_join(copies(file)[0])) == bytes, "the loaded file is copied once")
	check(w.quickslots[0].get("id") == large and not w.quickslots[0].has("instance_id"), "the quick slot names the stack (%s)" % str(w.quickslots[0]))
	check(FileAccess.get_file_as_bytes(file) == bytes, "loading alone writes nothing")
	# The next save fails: the file is still the older one and loads the same.
	w.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_FILE_CANT_WRITE
	check(w._save_game(true) != OK and FileAccess.get_file_as_bytes(file) == bytes, "a failed save keeps the older file")
	w.equipment_collections.test_save_writer = Callable()
	w._load_game(true)
	await settle_main()
	check(none_left() and amounts(w.inventory) == bag and amounts(w.warehouse.stacks) == vault and copies(file).size() == 1, "loading the older file again gives the same")
	check(w._save_game(true) == OK, "the counts are saved")
	var small: int = FileAccess.get_file_as_bytes(file).size()
	evidence["file_bytes"] = [bytes.size(), small]
	check(small < bytes.size(), "the save is smaller (%d -> %d)" % [bytes.size(), small])
	await leave()
	if not await enter(): return
	check(none_left() and amounts(w.inventory) == bag and amounts(w.warehouse.stacks) == vault and copies(file).size() == 1, "a second load changes nothing")
	# No copy possible: the entries stay and the game goes on.
	for found: String in copies(file): DirAccess.remove_absolute(file.get_base_dir().path_join(found))
	older(LARGE, 2)
	for uid: String in WATERS.entries(w.item_instances, large): w.item_instances.erase(uid)
	old_entries(LARGE, int(w.inventory[large]), w.item_instances)
	var count: int = int(w.inventory[large])
	check(w._save_game(true) == OK, "a save with entries again")
	var blocked: String = file + WATERS.BACKUP + FileAccess.get_sha256(file) + ".part"
	DirAccess.make_dir_absolute(blocked)
	w._load_game(true)
	await settle_main()
	check(int(w.inventory[large]) == count and held(w.item_instances, LARGE) == count and copies(file).is_empty(), "without a copy the entries stay (%d)" % held(w.item_instances, LARGE))
	var points: int = int(w.growth.state.points)
	var used: Dictionary = w.growth.execute("recharge", WATERS.entries(w.item_instances, large)[0], 1, int(w.growth.state.revision))
	check(used.get("ok") == true and int(w.growth.state.points) == points + 1000 and int(w.inventory[large]) == count - 1 and held(w.item_instances, LARGE) == count - 1, "and an entry is still used")
	DirAccess.remove_absolute(blocked)
	w._load_game(true)
	await settle_main()
	check(int(w.inventory[large]) == count - 1 and none_left(), "with room again the next load converts them")

func use(reference: String) -> void:
	var bag: Control = w.hud.lineage_inventory_ui
	w.hud.refresh_inventory(w.inventory)
	if not w.hud.original_inventory_is_open(): w.hud.toggle_inventory()
	await frames(6)
	bag._select_item(reference)
	bag._activate_selected()
	await frames(6)

func rows(name: String) -> Array:
	return w.hud.lineage_inventory_ui._project_entries(w.inventory, w.item_instances, w.ui_preferences.item_locks, {}, {}).filter(func(entry: Dictionary) -> bool: return entry.name == name).map(func(entry: Dictionary) -> int: return int(entry.amount))

func floor_view(name: String) -> Button:
	for id: String in w.ground_loot.records:
		if w.ground_loot.records[id].item_name == name and is_instance_valid(w.ground_loot.views.get(id)): return w.ground_loot.views[id]
	return null

func pick_up(name: String) -> bool:
	# The floor holds a new drop for a moment (ground_loot MIN_VISIBLE_MS).
	await create_timer(1.0).timeout
	var view: Button = floor_view(name)
	return view != null and w._collect_ground_drop(view)

func play() -> void:
	var large: String = name_of(LARGE)
	var bound: String = name_of(BOUND)
	w.mark_ownership_changed()
	for id: int in WATERS.IDS: w.inventory.erase(name_of(id))
	w.warehouse.stacks.clear()
	# Granted by the supplier of boxes, books and the shop.
	check(INVENTORY.commit(w, [{"item_class_id":LARGE,"amount":10,"bless_raw":1,"enchant":0},{"item_class_id":BOUND,"amount":5,"bless_raw":1,"enchant":0}], {"kind":"counted_waters_test"}) and none_left() and amounts(w.inventory) == {LARGE:10, BOUND:5}, "a grant adds to the count (%s)" % str(amounts(w.inventory)))
	check(rows(large) == [10] and rows(bound) == [5], "one bag row each, bound apart (%s, %s)" % [str(rows(large)), str(rows(bound))])
	# Several in a row.
	var points: int = int(w.growth.state.points)
	for i: int in 3: await use(large)
	check(int(w.growth.state.points) == points + 3000 and int(w.inventory[large]) == 7 and rows(large) == [7], "three used from the bag: 3,000 points, 7 left (%s)" % str([int(w.growth.state.points) - points, w.inventory[large]]))
	await use(bound)
	check(int(w.growth.state.points) == points + 4000 and int(w.inventory[bound]) == 4 and int(w.inventory[large]) == 7, "a bound one is paid from its own count")
	# A lock on the stack blocks everything.
	w._set_item_locked(large, true)
	await use(large)
	w._warehouse_transfer(large, 1, "deposit", "")
	BATCH.move(w, [{"name":large,"count":1,"instance_id":""}], 0, "deposit")
	check(not w._drop_inventory_reference(large, w.player.global_position, 1) and DELETE.quote(w, large).get("ok") == false and int(w.inventory[large]) == 7 and w.warehouse.stacks.is_empty(), "a locked stack is not used, stored, dropped or deleted (%s)" % str(w.inventory.get(large)))
	w._set_item_locked(large, false)
	# The growth window offers the stack.
	w.hud.open_growth("emblems")
	await frames(3)
	# Warehouse, part by part.
	w._warehouse_transfer(large, 4, "deposit", "")
	check([w.inventory.get(large), w.warehouse.stacks.get(large)] == [3, 4] and none_left(), "4 of 7 are stored")
	w._warehouse_transfer(large, 1, "withdraw", "")
	check([w.inventory.get(large), w.warehouse.stacks.get(large)] == [4, 3], "1 comes back")
	# Floor, part by part.
	check(w._drop_inventory_reference(large, w.player.global_position, 3) and int(w.inventory[large]) == 1, "3 of 4 are dropped")
	check(await pick_up(large) and int(w.inventory[large]) == 4 and none_left(), "and picked up as a count (%s)" % str(w.inventory.get(large)))
	# An entry an older build left on the floor joins the count.
	var unit: Dictionary = {"name":large,"level":0,"record":symbols.item_record(LARGE)}
	w.ground_loot.spawn(large, w.player.global_position, 1, "", {"player_dropped":true,"item_record":unit.record,"physical_item":{"id":"floor1","data":unit}})
	check(await pick_up(large) and int(w.inventory[large]) == 5 and none_left(), "an entry from the floor joins the count (%s, %d)" % [str(w.inventory.get(large)), held(w.item_instances, LARGE)])
	# Part of a bound count is deleted.
	w.hud.refresh_inventory(w.inventory)
	var offered: Dictionary = DELETE.quote(w, bound)
	check(offered.get("maximum") == 4 and DELETE.commit(w, offered, 3).get("ok") == true and int(w.inventory[bound]) == 1 and int(w.inventory[large]) == 5, "3 of 4 bound ones are deleted (%s)" % str(offered))
	# A name with a locked entry keeps entries for all of its pieces.
	var uid: String = older(LARGE, 1)[0]
	w.item_instances.erase(uid)
	w.inventory[large] = 1
	w.item_instances["kept"] = {"name":large,"level":0,"record":symbols.item_record(LARGE)}
	w._set_item_locked(large + "@@@kept", true)
	check(INVENTORY.commit(w, [{"item_class_id":LARGE,"amount":2,"bless_raw":1,"enchant":0}], {"kind":"counted_waters_test"}) and int(w.inventory[large]) == 3 and held(w.item_instances, LARGE) == 3, "beside a locked entry a grant makes entries")
	w._warehouse_transfer(large, 2, "withdraw", "")
	check(int(w.inventory[large]) == 5 and held(w.item_instances, LARGE) == 5 and int(w.warehouse.stacks[large]) == 1, "a count from the warehouse gets entries there")
	# (A recipe that gives a water held as entries is refused: patch523_rules.)
	check(INVENTORY.commit(w, [{"item_class_id":LARGE,"amount":2,"bless_raw":1,"enchant":0}], {"kind":"counted_waters_test"}) and held(w.item_instances, LARGE) == 7 and rows(large).reduce(func(sum: int, amount: int) -> int: return sum + amount, 0) == 7, "the bag shows all 7 (%s)" % str(rows(large)))
	var free: String = WATERS.entries(w.item_instances, large).filter(func(id: String) -> bool: return id != "kept")[0]
	w._warehouse_transfer(large, 1, "deposit", free)
	check(int(w.warehouse.stacks[large]) == 2 and held(w.warehouse.instances, LARGE) == 0 and held(w.item_instances, LARGE) == 6, "an entry joins the count of the warehouse")
	for id: String in WATERS.entries(w.item_instances, large): w._set_item_locked(large + "@@@" + id, true)
	w._warehouse_transfer(large, 1, "deposit", "")
	check(int(w.inventory[large]) == 6 and int(w.warehouse.stacks[large]) == 2 and held(w.item_instances, LARGE) == 6, "locked entries are not stored through the count")
	for id: String in WATERS.entries(w.item_instances, large): if id != "kept": w._set_item_locked(large + "@@@" + id, false)
	check(w._save_game(true) == OK, "saved with a locked entry")
	w._load_game(true)
	await settle_main()
	check(int(w.inventory[large]) == 6 and held(w.item_instances, LARGE) == 6 and w._item_locked(large, "kept") and w.patch523_owner_state_problem.is_empty(), "the locked entry and its name stay as they are after loading")
	w._set_item_locked(large + "@@@kept", false)
	check(w._save_game(true) == OK, "saved unlocked")
	w._load_game(true)
	await settle_main()
	check(int(w.inventory[large]) == 6 and none_left() and int(w.warehouse.stacks[large]) == 2, "unlocked, they become the count at the next load")
	# One piece from the item book, then 모두 맡기기 and 모두 찾기.
	w._equip_or_acquire_item(symbols.item_record(LARGE))
	check(int(w.inventory[large]) == 7 and none_left(), "a single grant adds to the count")
	BATCH.move(w, [{"name":large,"count":7,"instance_id":""}], 0, "deposit")
	check(not w.inventory.has(large) and int(w.warehouse.stacks[large]) == 9 and none_left(), "모두 맡기기 stores the count (%s)" % str(w.warehouse.stacks.get(large)))
	w.mark_ownership_changed()
	w.inventory[large] = 1
	w.item_instances["kept"] = {"name":large,"level":0,"record":symbols.item_record(LARGE)}
	w._set_item_locked(large + "@@@kept", true)
	BATCH.move(w, [{"name":large,"count":9,"instance_id":""}], 0, "withdraw")
	check(int(w.inventory[large]) == 10 and not w.warehouse.stacks.has(large) and held(w.item_instances, LARGE) == 10 and w.item_instances.has("kept"), "모두 찾기 beside a locked entry gives entries (%s, %d)" % [str(w.inventory.get(large)), held(w.item_instances, LARGE)])
	var others: Array = WATERS.entries(w.item_instances, large).filter(func(id: String) -> bool: return id != "kept")
	w.warehouse.stacks[large] = 1
	w._warehouse_transfer(large, 1, "deposit", others[0])
	BATCH.move(w, [{"name":large,"count":1,"instance_id":others[1]}], 0, "deposit")
	check(int(w.warehouse.stacks[large]) == 3 and held(w.warehouse.instances, LARGE) == 0 and int(w.inventory[large]) == 8 and held(w.item_instances, LARGE) == 8, "모두 맡기기 of an entry joins the stored count (%d entries)" % held(w.warehouse.instances, LARGE))
	w._set_item_locked(large + "@@@kept", false)
	await left_behind()

func file_size() -> int: return FileAccess.get_file_as_bytes(w.save_path()).size()

func reload() -> void:
	check(w._save_game(true) == OK, "saved")
	w._load_game(true)
	await settle_main()

## A bag whose count is larger than its entries: nothing is made up for it.
func larger_count() -> void:
	var large: String = name_of(LARGE)
	for total: int in [296, 9999]:
		w.mark_ownership_changed()
		w.item_instances = {}; w.warehouse.instances = {}; w.warehouse.stacks = {}
		w.inventory = {large:total}
		old_entries(LARGE, 6, w.item_instances)
		# No copy can be made: an older copy is gone, the new one is blocked.
		var file: String = w.save_path()
		for found: String in copies(file): DirAccess.remove_absolute(file.get_base_dir().path_join(found))
		check(w._save_game(true) == OK, "saved with 6 entries of %d" % total)
		var size: int = file_size()
		for turn: int in 2:
			var blocked: String = file + WATERS.BACKUP + FileAccess.get_sha256(file) + ".part"
			DirAccess.make_dir_absolute(blocked)
			w._load_game(true)
			await settle_main()
			DirAccess.remove_absolute(blocked)
			w._update_hud()
			check(int(w.inventory[large]) == total and held(w.item_instances, LARGE) == 6 and copies(file).is_empty(), "no copy: still 6 entries of %d (%d)" % [total, held(w.item_instances, LARGE)])
			check(w._save_game(true) == OK and file_size() < size + 2000, "and the file does not grow (%d -> %d)" % [size, file_size()])
		check(rows(large) == [6], "the bag shows the 6 entries (%s)" % str(rows(large)))
		var points: int = int(w.growth.state.points)
		for uid: String in WATERS.entries(w.item_instances, large): w.growth.execute("recharge", uid, 1, int(w.growth.state.revision))
		w._update_hud()
		check(int(w.growth.state.points) == points + 6000 and rows(large) == [total - 6] and w.growth.execute("recharge_stack", large, 1, int(w.growth.state.revision)).get("ok") == true and int(w.inventory[large]) == total - 7, "after them the count is shown and used (%s)" % str(rows(large)))
		# The same with a copy: all of it is a count.
		w.mark_ownership_changed()
		old_entries(LARGE, 6, w.item_instances)
		await reload()
		check(none_left() and int(w.inventory[large]) == total - 7 and rows(large) == [total - 7], "with a copy they become the count")
	# One locked entry beside a larger count.
	w.mark_ownership_changed()
	w.item_instances = {"kept":{"name":large,"level":0,"record":symbols.item_record(LARGE)}}
	w.inventory = {large:296}
	w._set_item_locked(large + "@@@kept", true)
	check(w._save_game(true) == OK, "saved with a locked entry of 296")
	var before: int = file_size()
	for turn: int in 2: await reload()
	check(int(w.inventory[large]) == 296 and held(w.item_instances, LARGE) == 1 and file_size() < before + 2000, "a locked entry beside 296 stays one entry (%d, %d -> %d)" % [held(w.item_instances, LARGE), before, file_size()])
	check(INVENTORY.commit(w, [{"item_class_id":LARGE,"amount":2,"bless_raw":1,"enchant":0}], {"kind":"counted_waters_test"}) and int(w.inventory[large]) == 298 and held(w.item_instances, LARGE) == 3, "two new pieces get their own entries")
	w.warehouse.stacks[large] = 5
	w._warehouse_transfer(large, 5, "withdraw", "")
	check(int(w.inventory[large]) == 303 and held(w.item_instances, LARGE) == 8, "and so do five from the warehouse (%d)" % held(w.item_instances, LARGE))
	w._set_item_locked(large + "@@@kept", false)
	await reload()
	check(int(w.inventory[large]) == 303 and none_left(), "unlocked, all 303 are the count")
	# A save with counts, loaded where the original rows are missing.
	WATERS.test_row = func(_id: int) -> Dictionary: return {}
	before = file_size()
	await reload()
	check(int(w.inventory[large]) == 303 and none_left(), "without the rows a count stays a count")
	check(INVENTORY.commit(w, [{"item_class_id":LARGE,"amount":1,"bless_raw":1,"enchant":0}], {"kind":"counted_waters_test"}) and held(w.item_instances, LARGE) == 1, "a new piece gets an entry there")
	for turn: int in 2: await reload()
	check(int(w.inventory[large]) == 304 and held(w.item_instances, LARGE) == 1 and file_size() < before + 4000, "304 in all, still one entry (%d, %d -> %d)" % [held(w.item_instances, LARGE), before, file_size()])
	var had: int = int(w.growth.state.points)
	check(w.growth.execute("recharge", WATERS.entries(w.item_instances, large)[0], 1, int(w.growth.state.revision)).get("ok") == true and int(w.growth.state.points) == had + 1000 and int(w.inventory[large]) == 303, "and that piece is used")
	WATERS.test_row = Callable()
	await reload()
	check(int(w.inventory[large]) == 303 and none_left() and w.growth.execute("recharge_stack", large, 1, int(w.growth.state.revision)).get("ok") == true, "with the rows again the count is used")

## Main without the original pack: entries as before this change.
func main_without_rows() -> void:
	var large: String = name_of(LARGE)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "Main without the pack"): return
	await settle_main()
	var uids: Array = older(LARGE, 4)
	w.inventory[name_of(118143)] = 10 # a count saved with the pack
	var record: Dictionary = symbols.item_record(118143)
	w._equip_or_acquire_item(record)
	check(int(w.inventory[record.name]) == 11 and held(w.item_instances, 118143) == 1, "a new piece beside a count gets an entry")
	w._grant_playtest_catalog_variant("m523:item:117284", 2)
	check(held(w.item_instances, 117284) == 2 and int(w.inventory[name_of(117284)]) == 2, "granted pieces get entries (%d)" % held(w.item_instances, 117284))
	for turn: int in 2:
		check(w._save_game(true) == OK, "saved")
		w._load_game(true)
		await settle_main()
	check(held(w.item_instances, LARGE) == 4 and int(w.inventory[large]) == 4 and int(w.inventory[record.name]) == 11 and held(w.item_instances, 118143) == 1 and held(w.item_instances, 117284) == 2 and copies(w.save_path()).is_empty(), "saved and loaded twice: every entry and count is as it was, no copy is made")
	var points: int = int(w.growth.state.points)
	check(w.growth.execute("recharge", uids[0], 1, int(w.growth.state.revision)).get("ok") == true and int(w.growth.state.points) == points + 1000 and int(w.inventory[large]) == 3, "and an entry is used")
	w.queue_free()
	await frames(3)

## The entry as the save keeps it: numbers of JSON, the whole record.
static func canonical(entry: Dictionary) -> PackedByteArray:
	var whole: Dictionary = entry.duplicate()
	whole["record"] = WATERS.FIELDS.full(entry.get("record"))
	return var_to_bytes(JSON.parse_string(JSON.stringify(whole, "", true)))

## Every entry but the large waters: [its bytes, its bytes as saved].
func snapshot(stored: bool) -> Dictionary:
	var instances: Dictionary = w.warehouse.instances if stored else w.item_instances
	var found: Dictionary = {}
	for uid: String in instances:
		if instances[uid].name != name_of(LARGE): found[uid] = [var_to_bytes(instances[uid]), canonical(instances[uid])]
	return found

## Real equipment, a receipted stack and waters with data of their own beside
## counted and older waters: fold, save and reload leave their entries alone.
func own_data() -> void:
	var large: String = name_of(LARGE)
	w.mark_ownership_changed()
	w.item_instances = {}; w.warehouse.instances = {}; w.warehouse.stacks = {}
	w.inventory.clear()
	var grants: Array = [{"item_class_id":233,"amount":30,"bless_raw":1,"enchant":0}]
	for made: Array in [[1,3],[1,7],[2,5],[1,0]]: grants.append({"item_class_id":681,"amount":1,"bless_raw":made[0],"enchant":made[1]})
	if not check(INVENTORY.commit(w, grants, {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}), "a potion stack and four belts are granted"): return
	var gear: Array = w.item_instances.keys().filter(func(uid: String) -> bool: return not w.item_instances[uid].has("source_native_stack_receipt"))
	if not check(gear.size() == 4 and w.item_instances.size() == 5, "each with its own entry (%d)" % w.item_instances.size()): return
	w.item_instances[gear[1]]["element"] = "불"
	w.item_instances[gear[1]]["element_level"] = 2
	w._warehouse_transfer(str(w.item_instances[gear[3]].name), 1, "deposit", gear[3])
	check(w.warehouse.instances.has(gear[3]), "one belt is in the warehouse")
	w.mark_ownership_changed()
	# Waters that say more than the count: a field, a level.
	w.item_instances["field"] = {"name":name_of(117284),"level":0,"record":symbols.item_record(117284),"element":"불"}
	w.item_instances["level"] = {"name":name_of(117294),"level":2,"record":symbols.item_record(117294)}
	w.inventory[name_of(117284)] = 1; w.inventory[name_of(117294)] = 1
	w.inventory[name_of(118143)] = 12 # counted already
	older(LARGE, 4); older(LARGE, 2, true)
	w._sync_item_instances()
	# fold() alone, with one more entry of a belt than its count says.
	var live: Array = [w.item_instances, w.warehouse.instances, w.quickslots]
	w.item_instances = w.item_instances.duplicate()
	w.item_instances["surplus"] = w.item_instances[gear[0]].duplicate(true)
	var before: Array = [snapshot(false), snapshot(true), var_to_bytes(w.inventory), var_to_bytes(w.warehouse.stacks)]
	evidence["own_entries"] = [before[0].size(), before[1].size()]
	var answer: Dictionary = WATERS.fold(w, path("own-main.json"), "copy".to_utf8_buffer(), REFS)
	check(answer.converted == 6 and [snapshot(false), snapshot(true), var_to_bytes(w.inventory), var_to_bytes(w.warehouse.stacks)] == before, "fold: only the six plain entries go, every other entry is byte for byte the same (%s)" % str(answer))
	w.item_instances = live[0]; w.warehouse.instances = live[1]; w.quickslots = live[2]
	# Through the file: the older save, then the counted one.
	before = [snapshot(false), snapshot(true)]
	check(w._save_game(true) == OK, "saved with entries of an older build")
	w._load_game(true)
	await settle_main()
	var loaded: Array = [snapshot(false), snapshot(true)]
	check(held(w.item_instances, LARGE) + held(w.warehouse.instances, LARGE) == 0 and int(w.inventory[large]) == 4 and int(w.warehouse.stacks[large]) == 2 and int(w.inventory[name_of(118143)]) == 12, "loaded: the older waters are counts")
	for index: int in 2:
		var same: Array = before[index].keys().filter(func(uid: String) -> bool: return loaded[index].has(uid) and loaded[index][uid][1] == before[index][uid][1])
		check(same.size() == before[index].size() and loaded[index].size() == before[index].size(), "loaded: every other entry of the %s is the same (%d of %d)" % ["warehouse" if index == 1 else "bag", same.size(), before[index].size()])
	check(w._save_game(true) == OK, "saved with counts")
	w._load_game(true)
	await settle_main()
	check([snapshot(false), snapshot(true)] == loaded, "saved and loaded again: byte for byte the same")

## Pieces stored by an older build: the transfer moved the count alone.
func left_behind() -> void:
	var large: String = name_of(LARGE)
	w.mark_ownership_changed()
	w.item_instances = {}; w.warehouse.instances = {}; w.warehouse.stacks = {}
	w.inventory.erase(large)
	var uids: Array = older(LARGE, 5)
	# That path is LocalWarehouse.store() without the move of the entries.
	var store: Object = w.warehouse
	check(store.store(large, 3, uids[0], w.inventory, w.item_instances, w.equipped_items, false).get("ok") == true and [int(w.inventory[large]), held(w.item_instances, LARGE), int(store.stacks[large])] == [2, 5, 3], "3 of 5 stored the old way: 2 counted, 5 entries, 3 in the warehouse")
	check(w._save_game(true) == OK, "saved like that")
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(w.save_path())
	# Only the count can be used.
	var points: int = int(w.growth.state.points)
	var answers: Array = []
	for uid: String in uids: answers.append(w.growth.execute("recharge", uid, 1, int(w.growth.state.revision)).get("ok"))
	check(answers == [true, true, false, false, false] and int(w.growth.state.points) == points + 2000, "of the 5 entries only 2 can be used (%s)" % str(answers))
	w._finish_background_save(true)
	var file: FileAccess = FileAccess.open(w.save_path(), FileAccess.WRITE)
	file.store_buffer(bytes); file.close()
	w._load_game(true)
	await settle_main()
	check(none_left() and int(w.inventory[large]) == 2 and int(w.warehouse.stacks[large]) == 3, "loaded: 2 in the bag and 3 in the warehouse, as counted before (%s, %s)" % [str(w.inventory.get(large)), str(w.warehouse.stacks.get(large))])
	# The same with every piece stored: the bag counts none, 5 entries are left.
	# The bag shows nothing of them once it is refreshed (as before this change).
	for load_first: bool in [false, true]:
		w.mark_ownership_changed()
		w.item_instances = {}; w.warehouse.instances = {}; w.warehouse.stacks = {}
		w.inventory.erase(large)
		uids = older(LARGE, 5)
		check(w.warehouse.store(large, 5, uids[0], w.inventory, w.item_instances, w.equipped_items, false).get("ok") == true and int(w.inventory.get(large, 0)) == 0 and held(w.item_instances, LARGE) == 5, "all 5 stored the old way: none counted, 5 entries left")
		if load_first:
			check(w._save_game(true) == OK, "saved like that")
			w._load_game(true)
			await settle_main()
		else: w._update_hud()
		check(rows(large).is_empty() and held(w.item_instances, LARGE) == 0 and int(w.warehouse.stacks[large]) == 5 and int(w.inventory.get(large, 0)) == 0, "%s: the bag shows none, the warehouse has the 5 (%s)" % ["loaded" if load_first else "refreshed", str(rows(large))])

func run() -> void:
	symbols = SYMBOLS.new()
	WATERS.test_row = func(id: int) -> Dictionary: return symbols.data.items[str(id)]
	rules()
	WATERS.test_row = Callable()
	if not PRESENCE.definitions():
		await main_without_rows()
		finish()
		return
	if DisplayServer.get_name() == "headless": root.size = Vector2i(1280, 720)
	if not await enter():
		finish()
		return
	await older_save()
	await play()
	await own_data()
	await larger_count()
	ran = true
	finish()
