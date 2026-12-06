extends SceneTree
## 사용자 보고 2026-12-06 "거래소에서 구매직후 지연이 제일 심하고, 소모품(드래곤
## 다이아) 상자류들 사용시 지연이 심해". A ~600-entry bag paid for every
## purchase, box and diamond use with whole-bag work on the main thread:
## - a staged save (box, trade, cash package) re-trimmed every record and
##   forgot every earlier trim decision;
## - the stack fold after an opening deep-copied the whole bag, so every
##   locked record was replaced and the next save decided all of them again;
## - every ownership proof deep-compared each bag record with its cached copy;
## - a purchase rebuilt the whole item weight index (2.4-2.9 s);
## - a box use built the full events-window account context first (~300 ms);
## - a cash package deep-copied the whole bag.
## These checks pin the cheaper forms and the FRAME_HITCH.detail marks that
## attribute each step on the next phone log, without the private pack.
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")

class FakeStore:
	var templates: Dictionary = {}
	func record(id: String) -> Variant: return templates.get(id, {})

var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("TRADE_BOX_HITCH_BUDGET_FAIL: ", label)

func _record(id: int) -> Dictionary:
	return {"name": "아이템%d" % id, "source_m_native_item": true, "source_item_class_id": id, "source_icon_id": 5, "source_use_spec": {"kind": "hp", "amount": [1, 2]}, "slot": "consumable"}

func _source(path: String) -> String:
	return FileAccess.get_file_as_string(path)

func _initialize() -> void:
	_trim_reuses_locked_records_in_staged_saves()
	_proof_cache_skips_locked_record_compare()
	_whole_bag_copies_stay_shallow()
	_hitch_marks_present()
	print("TRADE_BOX_HITCH_BUDGET_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)

func _trim_reuses_locked_records_in_staged_saves() -> void:
	var store := FakeStore.new()
	var bag: Dictionary = {}
	for index: int in 600:
		var id: int = 1000 + index
		store.templates[str(id)] = {"source_icon_id": 5, "source_use_spec": {"kind": "hp", "amount": [1, 2]}}
		bag["u%d" % index] = {"name": "아이템%d" % id, "record": _record(id)}
	NATIVE_FIELDS.bind(store)
	TRIM.lock_records(bag)
	var first: Dictionary = TRIM.for_file({"item_instances": bag}).item_instances
	check(TRIM._locked_slim.size() == 600, "the live save remembers each locked record's on-disk form")
	# A staged bag (box/trade/cash save) shares the live bag's locked records
	# and adds one new, unlocked record.
	var staged: Dictionary = bag.duplicate(false)
	var fresh: Dictionary = _record(9999)
	store.templates["9999"] = {"source_icon_id": 5, "source_use_spec": {"kind": "hp", "amount": [1, 2]}}
	NATIVE_FIELDS.bind(store)
	TRIM.lock_records(bag)
	first = TRIM.for_file({"item_instances": bag}).item_instances
	staged["new"] = {"name": "아이템9999", "record": fresh}
	var started: int = Time.get_ticks_usec()
	var out: Dictionary = TRIM.for_file({"item_instances": staged}, {}, false).item_instances
	var elapsed_ms: float = (Time.get_ticks_usec() - started) / 1000.0
	var reused: int = 0
	for uid: String in bag:
		if is_same(out[uid].record, first[uid].record): reused += 1
	check(reused == 600, "a staged save reuses every unchanged locked record's on-disk form (%d/600)" % reused)
	check(out.new.record == TRIM.slim_record(fresh), "a staged new record is decided from its current contents")
	check(TRIM._locked_slim.size() == 600, "a staged save keeps the live decisions of its shared locked records")
	check(elapsed_ms < 250.0, "staged trim of a 600-entry bag stays cheap (%.1f ms)" % elapsed_ms)
	# A staged record that is not locked is still trimmed from its contents
	# (an in-place edit of a borrowed field is kept exactly).
	var loose: Dictionary = _record(1000)
	staged["u0"] = {"name": "아이템1000", "record": loose}
	(loose.source_use_spec.amount as Array)[0] = 8
	var edited: Dictionary = TRIM.for_file({"item_instances": staged}, {}, false).item_instances.u0.record
	check(edited.has("source_use_spec") and edited.source_use_spec.amount == [8, 2], "an unlocked staged record edited in place is kept exactly")
	NATIVE_FIELDS.bind(null)

func _proof_cache_skips_locked_record_compare() -> void:
	var record: Dictionary = _record(7)
	var entry: Dictionary = {"name": "아이템7", "level": 0, "record": record, STACK.QUANTITY: 3, "source_native_stack_used_quantity": 0}
	var locked_entry: Dictionary = entry.duplicate(false)
	var locked_record: Dictionary = record.duplicate(true)
	locked_record.make_read_only()
	locked_entry.record = locked_record
	var cached: Array = [locked_entry.duplicate(true), {"remaining": 3}, locked_record]
	check(STACK._same_proof_input(cached, locked_entry), "the same locked record with the same entry fields reuses the proof")
	var spent: Dictionary = locked_entry.duplicate(false)
	spent[STACK.QUANTITY] = 2
	check(not STACK._same_proof_input(cached, spent), "a changed quantity is proven again")
	var replaced: Dictionary = locked_entry.duplicate(false)
	var other: Dictionary = record.duplicate(true)
	other["name"] = "다른 아이템"
	other.make_read_only()
	replaced.record = other
	check(not STACK._same_proof_input(cached, replaced), "a replaced record is compared in full")
	var unlocked: Array = [entry.duplicate(true), {"remaining": 3}, null]
	check(STACK._same_proof_input(unlocked, entry), "an unlocked cached input still compares equal by value")
	record["name"] = "변경"
	check(not STACK._same_proof_input(unlocked, entry), "an unlocked record edited in place is proven again")

func _whole_bag_copies_stay_shallow() -> void:
	var merge: String = _source("res://scripts/loot/native_stack_merge.gd")
	check(merge.contains("var next_instances: Dictionary=instances.duplicate(false)"), "the stack fold shares untouched bag entries")
	var stack: String = _source("res://scripts/loot/current523_native_stack.gd")
	check(stack.contains("else:paid=stage_debit(world,[request],true)"), "a box debit shares untouched bag entries")
	check(stack.contains("if shared_entries:instances[uid]=(instances[uid] as Dictionary).duplicate(true)"), "a shared debit copies the one entry it changes")
	check(stack.contains("_candidate=payload") and stack.contains("is_same(_candidate,payload)"), "the box save candidate is matched by identity")
	var supply: String = _source("res://scripts/loot/patch523_item_inventory.gd")
	check(supply.contains("world.item_instances.duplicate(not shared_entries)"), "staged grants may share the bag's entries")
	var cash: String = _source("res://scripts/shop/source523_cash_packages.gd")
	check(cash.contains("var instances: Dictionary = world.item_instances.duplicate(false)"), "a cash package opening copies only the bag's top level")
	var market: String = _source("res://scripts/exchange/trade523_market.gd")
	check(market.contains("_index_item_weights_appended"), "a purchase indexes only the appended item weights")
	var world: String = _source("res://scripts/world.gd")
	check(world.contains("SAVE_SNAPSHOT.copy_sharing_locked(data.item_instances)"), "a staged save's worker copy shares locked records")
	var events: String = _source("res://scripts/unconfirmed523/runtime.gd")
	check(events.contains("_box_opens_elsewhere(item_name,catalog)"), "a native box leaves the events window before its account context is built")
	var titles: String = _source("res://scripts/titles/item_appellation523.gd")
	check(titles.contains("hash(record)"), "the appellation memo survives an equal copied bag")

func _hitch_marks_present() -> void:
	var expected: Dictionary = {
		"res://scripts/exchange/trade523_market.gd": ["trade.quote", "trade.stage", "trade.commit", "trade.after_weights", "trade.after_hud"],
		"res://scripts/ui/original_ui/source_main_trade_window.gd": ["trade.buy", "trade.window_stage"],
		"res://scripts/loot/current523_native_stack.gd": ["item.use_owner", "item.box_debit", "item.box_supply", "item.box_save", "item.box_adopt"],
		"res://scripts/shop/source523_cash_packages.gd": ["cash.copy", "cash.rewards", "cash.weights", "cash.save", "cash.reveal"],
		"res://scripts/world.gd": ["item.use_route", "item.route_unconfirmed", "item.use_native", "save.trim_lock", "save.trim_file", "save.trim_copy", "hud.titles_badge"],
		"res://scripts/loot/save_provenance_trim.gd": ["save.trim_payload", "save.trim_records"],
	}
	for path: String in expected:
		var text: String = _source(path)
		for mark: String in expected[path]:
			check(text.contains("\"%s\"" % mark), "%s has FRAME_HITCH mark %s" % [path.get_file(), mark])
