extends SceneTree
## Work proportional to what changed, with the same answers:
## - worker precheck uses the stamp, and synchronous save verifies the bytes;
## - a pure save check is not re-run on byte-identical accepted arguments,
##   and is re-run on any change, rejection or definitions generation;
## - the save trim reuses its per-item decision without reading the template;
## - per-frame status checks answer false at once when nothing is held.
##   godot --headless --path <repo> --script res://tests/incremental_checks_test.gd
const STAMP = preload("res://scripts/save/disk_stamp.gd")
const COLLECTIONS = preload("res://scripts/collections/equipment_collection_runtime.gd")
const ACCEPTED = preload("res://scripts/save/accepted_memo.gd")
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const DEBUFF = preload("res://scripts/equipment523/invoke_debuff.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("INCREMENTAL_CHECKS_FAIL: " + label)

class TemplateStore extends RefCounted:
	var reads: int = 0
	var template: Dictionary = {}
	func record(_id: String) -> Variant:
		reads += 1
		return template

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

class SaveHud extends RefCounted:
	func append_log(_message: String) -> void:
		pass

class SaveHost extends Node:
	var hud := SaveHud.new()

func _same_stamp_write_is_refused(next_count: int) -> bool:
	var host := SaveHost.new()
	# Retry if a wall-clock second rolls over between writing the two fixtures.
	for attempt: int in range(6):
		var path := "user://incremental_sync_%d_%d_%d.json" % [OS.get_process_id(),next_count,attempt]
		var runtime := COLLECTIONS.new()
		runtime.world = host
		var initial: Error = runtime.write_save(path,{"count":1})
		if initial != OK:
			host.free()
			return false
		var before: Array = STAMP.of(path)
		var external := "{\"count\":2}"
		_write(path,external)
		if STAMP.of(path) != before:
			DirAccess.remove_absolute(path)
			continue
		var result: Error = runtime.write_save(path,{"count":next_count})
		var preserved: bool = FileAccess.get_file_as_string(path) == external
		DirAccess.remove_absolute(path)
		host.free()
		return result == ERR_BUSY and runtime.save_blocked and preserved
	host.free()
	return false

func _initialize() -> void:
	# Disk stamp.
	var path: String = "user://incremental_stamp_test.json"
	_write(path, "{\"a\":1}")
	var hash: String = FileAccess.get_sha256(path)
	var stamp: Array = STAMP.of(path)
	check(stamp.size() == 2 and int(stamp[1]) == 7, "stamp is [mtime, length]")
	check(STAMP.current_hash(path, stamp, "recorded") == "recorded", "an unchanged stamp keeps the recorded hash without hashing")
	_write(path, "{\"a\":12}")
	check(STAMP.current_hash(path, stamp, hash) == FileAccess.get_sha256(path) and FileAccess.get_sha256(path) != hash, "a different length hashes the file again")
	check(STAMP.current_hash(path, [], hash) == FileAccess.get_sha256(path), "no stamp hashes the file")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(STAMP.current_hash(path, stamp, hash) == "" and STAMP.of(path).is_empty(), "a missing file has no hash")
	var runtime_source: String = FileAccess.get_file_as_string("res://scripts/collections/equipment_collection_runtime.gd")
	check(runtime_source.count("var current_hash: String = _current_disk_hash(path)") == 1, "only worker precheck uses the stamped disk hash")
	check(_same_stamp_write_is_refused(1), "an unchanged synchronous payload does not acknowledge externally replaced bytes")
	check(_same_stamp_write_is_refused(3), "a changed synchronous payload preserves a same-size external replacement")
	check(runtime_source.find("func commit_written(path: String, _data: Dictionary, payload_hash: String) -> Error:\n\tvar actual_hash: String=FileAccess.get_sha256(path)") >= 0, "publication still hashes the file (a competing write after the worker is caught)")
	var world_source: String = FileAccess.get_file_as_string("res://scripts/world.gd")

	# Accepted memo.
	ACCEPTED.clear()
	# A cheap check (measured under MEMO_FROM_USEC) is run again without hashing.
	var cheap_calls: Array = [0]
	var cheap: Callable = func() -> Variant:
		cheap_calls[0] += 1
		return ""
	ACCEPTED.problem("cheap", [{}], cheap)
	ACCEPTED.problem("cheap", [{}], cheap)
	check(cheap_calls[0] == 2 and not ACCEPTED._accepted.has("cheap"), "a cheap check just runs")
	var calls: Array = [0]
	var state: Dictionary = {"x": 1, "list": [1, 2]}
	var validator: Callable = func() -> Variant:
		calls[0] += 1
		OS.delay_usec(ACCEPTED.MEMO_FROM_USEC + 200)
		return "" if int(state.x) > 0 else "bad"
	check(ACCEPTED.problem("t", [state], validator) == "" and calls[0] == 1, "first check runs")
	check(ACCEPTED.problem("t", [state], validator) == "" and calls[0] == 1, "same accepted arguments do not run again")
	state.list.append(3)
	check(ACCEPTED.problem("t", [state], validator) == "" and calls[0] == 2, "a nested change runs again")
	state.x = 0
	check(ACCEPTED.problem("t", [state], validator) == "bad" and calls[0] == 3, "a rejection is returned")
	check(ACCEPTED.problem("t", [state], validator) == "bad" and calls[0] == 4, "a rejection is never remembered")
	state.x = 1
	ACCEPTED.problem("t", [state], validator)
	var before: int = calls[0]
	check(ACCEPTED.problem("t", [{"x": 1.0, "list": [1, 2, 3]}], validator) == "" and calls[0] == before + 1, "int and float spellings differ")
	check(ACCEPTED.problem("other", [state], validator) == "" and calls[0] == before + 2, "each check has its own memo")
	check(world_source.count("ACCEPTED_SAVE_CHECKS.problem(") == 6, "six save checks use the memo")
	check(world_source.find("ACCEPTED_SAVE_CHECKS.problem(\"death_recovery\"") < 0, "the death check (cheap, bag-sized argument) is not hashed")

	# Trim memo without a template read.
	var store := TemplateStore.new()
	store.template = {"source_item_class_id": 5, "heavy_probe": 1}
	var saved_store: Object = NATIVE_FIELDS._store
	NATIVE_FIELDS.bind(store)
	var heavy: Dictionary = {}
	for key: String in NATIVE_FIELDS.HEAVY: heavy[key] = [key]
	var template: Dictionary = heavy.duplicate()
	template["source_item_class_id"] = 5
	store.template = template
	var record: Dictionary = heavy.duplicate()
	record.merge({"source_m_native_item": true, "source_item_class_id": 5, "name": "a"})
	var data: Dictionary = {"item_instances": {"u1": {"name": "a", "record": record}}}
	TRIM._slim_memo.clear()
	var first: Dictionary = TRIM.for_file(data)
	var reads_after_first: int = store.reads
	NATIVE_FIELDS._cache.clear()
	NATIVE_FIELDS._order.clear()
	var second: Dictionary = TRIM.for_file(data)
	check(reads_after_first == 1, "first save reads the template once (%d)" % reads_after_first)
	check(store.reads == reads_after_first, "a later save with the same item reuses the decision without a template read")
	check(first.item_instances.u1.record == second.item_instances.u1.record and second.item_instances.u1.record.get(TRIM.SAVED_TEMPLATE) == true, "the same slimmed record")
	var changed: Dictionary = record.duplicate()
	changed[NATIVE_FIELDS.HEAVY[0]] = ["edited"]
	var third: Dictionary = TRIM.for_file({"item_instances": {"u1": {"name": "a", "record": changed}}})
	check(store.reads == reads_after_first + 1 and third.item_instances.u1.record.has(NATIVE_FIELDS.HEAVY[0]), "a replaced heavy value decides again and keeps the edited value")
	NATIVE_FIELDS.bind(saved_store)

	# Early exits.
	var probe := Node.new()
	check(DEBUFF._active.is_empty() and not DEBUFF.control_active(probe, "stun"), "nothing held: no stun")
	probe.free()
	var adapter_source: String = FileAccess.get_file_as_string("res://scripts/cards/halphas_combat_adapter.gd")
	check(adapter_source.find("func frozen(actor: Node) -> bool:return not states.is_empty() and") >= 0, "ice check answers at once with no states")
	var hud_source: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_hud.gd")
	check(hud_source.find("var window: Variant=_feature_windows.get(key)") >= 0, "a named feature window is looked up directly")
	print("INCREMENTAL_CHECKS_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
