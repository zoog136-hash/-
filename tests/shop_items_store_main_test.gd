extends "res://tests/bound_waters_store_main_test.gd"
## Items the shop makes a record for (cash packages and their items, skill
## books, draw tickets) carry the ID of their original item. The warehouse took
## all of them; it now answers as their original row (ItemClass.IsStorable) says.
## With the original pack, on actual Main: every such record of the catalog is
## asked; one of each kind is stored one by one, by 모두 맡기기 and by 자동 보관:
## refused with the usual message, nothing changes; one an older build stored
## still comes out, and the record is as usable as before; storable ones are
## stored as before. Without the pack nothing is refused, as before.
const GATE = preload("res://scripts/warehouse/original_storable_gate.gd")
const AWAKENING = preload("res://scripts/cards/source_awakening_items.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")

func finish() -> void:
	print("SHOP_ITEMS_STORE_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, ran, "the shop's items and the warehouse on actual Main")))
	quit(0 if failures.is_empty() else 1)

func shop_records() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for record: Dictionary in w.catalog_db.get("아이템", []):
		if str(record.get("source", "")) in GATE.SHOP_SOURCES: found.append(record)
	return found

func with_pack() -> void:
	check(w._save_game(true) == OK, "saved")
	var refused: Dictionary = {}
	var taken: Dictionary = {}
	var wrong: Array = []
	var nameless: Array = []
	var sample: Dictionary = {}
	var stored: Dictionary = {}
	for record: Dictionary in shop_records():
		var source: String = str(record.source)
		var id: int = int(record.get("source_item_class_id", 0))
		var row: Dictionary = ROWS.row("ItemClass", id)
		if row.is_empty():
			nameless.append([source, id, record.name])
			continue
		var name: String = str(record.name)
		var original: String = str(ROWS.row("DescData_Korean", int(row.get("DescID", 0))).get("Description", ""))
		if not name.begins_with(original): nameless.append([source, id, name, original])
		var expected: bool = row.get("IsStorable") == false and GATE.from_level(id) < 0
		if w._warehouse_record_deposit_blocked(record) != expected or (expected and w._warehouse_refusal(name, "deposit", "").is_empty()) or w._warehouse_refusal(name, "withdraw", "") != "": wrong.append([source, id, name, expected, w._warehouse_refusal(name, "deposit", ""), w._warehouse_refusal(name, "withdraw", "")])
		(refused if expected else taken)[source] = int((refused if expected else taken).get(source, 0)) + 1
		var kinds: Dictionary = sample if expected else stored
		if not kinds.has(source) and w._warehouse_refusal(name, "deposit", "") == (NO_STORE if expected else ""): kinds[source] = record
	evidence["refused"] = refused
	evidence["taken"] = taken
	evidence["samples"] = [sample.values().map(func(record: Dictionary) -> String: return record.name), stored.values().map(func(record: Dictionary) -> String: return record.name)]
	evidence["other names"] = nameless.slice(0, 12)
	check(wrong.is_empty(), "every record answers as its original row says: %d wrong %s" % [wrong.size(), str(wrong.slice(0, 6))])
	check(refused.get("twilight-cash-package", 0) > 0 and refused.get("twilight-shop523-book", 0) > 0 and refused.get("twilight-shop523-ticket", 0) > 0, "packages, books and tickets are asked: %s" % str(refused))
	# Nothing else in the catalog that names a refused original item is taken.
	var left: Array = []
	for record: Dictionary in w.catalog_db.get("아이템", []):
		var id: Variant = record.get("source_item_class_id")
		if not (id is int or id is float) or int(id) <= 0 or ROWS.row("ItemClass", int(id)).get("IsStorable") != false or GATE.from_level(int(id)) >= 0: continue
		if w._warehouse_refusal(str(record.name), "deposit", "").is_empty() and AWAKENING.storage_allowed(str(record.name), record, {}): left.append([record.get("source"), int(id), record.name])
	evidence["left"] = left.slice(0, 40)
	check(left.is_empty(), "no other record of a refused item is taken: %d %s" % [left.size(), str(left.slice(0, 10))])
	check(w._warehouse_refusal("에바의 부름", "deposit", "") == NO_STORE and w._warehouse_refusal("에바의 부름", "withdraw", "") == "", "에바의 부름 is not stored and may be taken out")
	w.hud.open_warehouse()
	await frames(4)
	var screen: Object = w.hud.transaction_view
	if not check(is_instance_valid(screen) and screen.has_method("rows_for"), "the 창고 opens"): return
	for source: String in sample:
		var name: String = str(sample[source].name)
		w.mark_ownership_changed()
		w.inventory[name] = 3
		var kind: String = w.hud.lineage_inventory_ui.item_action_kind(name)
		var before: PackedByteArray = state()
		said()
		w._warehouse_transfer(name, 1, "deposit", "")
		check(said() == NO_STORE and state() == before, name + ": one is not stored, with the reason")
		var moved: Dictionary = BATCH.move(w, [{"name":name,"count":3,"instance_id":""}], 0, "deposit")
		check(moved.moved == 0 and said() == NO_STORE and state() == before, name + ": nor by a batch " + str(moved))
		check(not screen.rows_for(true).any(func(row: Dictionary) -> bool: return row.name == name), name + ": 모두 맡기기 does not list it")
		check(w.inventory_automation.set_target("deposit", name, "", true).get("ok") == false and state() == before, name + ": 자동 보관 takes no new target of it")
		# What an older build stored.
		w.mark_ownership_changed()
		w.warehouse.stacks[name] = 4
		w._warehouse_transfer(name, 1, "withdraw", "")
		check(int(w.inventory[name]) == 4 and int(w.warehouse.stacks.get(name, 0)) == 3, name + ": one stored before comes back")
		said()
		BATCH.move(w, [{"name":name,"count":3,"instance_id":""}], 0, "withdraw")
		check(int(w.inventory[name]) == 7 and not w.warehouse.stacks.has(name), name + ": and the rest: %s" % said())
		check(w.hud.lineage_inventory_ui.item_action_kind(name) == kind, name + ": its use is as before (%s)" % kind)
		w.mark_ownership_changed()
		w.inventory.erase(name)
	for source: String in stored:
		var name: String = str(stored[source].name)
		w.mark_ownership_changed()
		w.inventory[name] = 2
		w._warehouse_transfer(name, 1, "deposit", "")
		check(int(w.inventory.get(name, 0)) == 1 and int(w.warehouse.stacks.get(name, 0)) == 1, name + ": a storable one is stored as before: %s" % said())
		w.mark_ownership_changed()
		w.inventory.erase(name)
		w.warehouse.stacks.erase(name)

func without_pack() -> void:
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "Main without the pack"): return
	await settle_main()
	for source: String in GATE.SHOP_SOURCES:
		check(not w._warehouse_record_deposit_blocked({"name":"상자","source":source,"source_item_class_id":176972}), source + ": without the original rows nothing is refused")
	for record: Dictionary in [{}, {"name":"이름뿐"}, {"name":"출처 없음","source":null}, {"name":"다른 출처","source":"다른 출처"}]:
		check(not w._warehouse_record_deposit_blocked(record), "a record without a named source is not refused: %s" % str(record))
	w.queue_free()
	await frames(3)
