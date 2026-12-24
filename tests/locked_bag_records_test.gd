extends SceneTree
## Bag records are locked once saved or loaded; saves then work per changed record:
## - lock_records makes every record (deep) read-only, entries stay editable;
## - an unchanged locked record reuses its earlier on-disk form (same object);
## - a replaced record is trimmed again;
## - the worker copy shares locked containers and copies everything else.
##   godot --headless --path <repo> --script res://tests/locked_bag_records_test.gd
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const SNAPSHOT = preload("res://scripts/save/owned_snapshot.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("LOCKED_BAG_RECORDS_FAIL: " + label)

class TemplateStore extends RefCounted:
	var reads: int = 0
	var template: Dictionary = {}
	func record(_id: String) -> Variant:
		reads += 1
		return template

func _initialize() -> void:
	var store := TemplateStore.new()
	var heavy: Dictionary = {}
	for key: String in NATIVE_FIELDS.HEAVY: heavy[key] = [key]
	var template: Dictionary = heavy.duplicate(true)
	template["source_item_class_id"] = 7
	store.template = template
	var saved_store: Object = NATIVE_FIELDS._store
	NATIVE_FIELDS.bind(store)
	var record: Dictionary = heavy.duplicate(true)
	record.merge({"source_m_native_item": true, "source_item_class_id": 7, "name": "b", "nested": {"x": 1}})
	var instances: Dictionary = {"u1": {"name": "b", "level": 0, "record": record}}
	TRIM.lock_records(instances)
	check(record.is_read_only() and (record.nested as Dictionary).is_read_only() and (record[NATIVE_FIELDS.HEAVY[0]] as Array).is_read_only(), "a record is locked deep")
	check(not (instances.u1 as Dictionary).is_read_only(), "the bag entry itself stays editable")
	TRIM._slim_memo.clear()
	TRIM._locked_slim.clear()
	var first: Dictionary = TRIM.for_file({"item_instances": instances})
	var reads: int = store.reads
	var second: Dictionary = TRIM.for_file({"item_instances": instances})
	check(is_same(first.item_instances.u1.record, second.item_instances.u1.record), "an unchanged locked record reuses its on-disk form")
	check(store.reads == reads, "no template read for the unchanged record")
	check(second.item_instances.u1.record.get(TRIM.SAVED_TEMPLATE) == true and not second.item_instances.u1.record.has(NATIVE_FIELDS.HEAVY[0]), "the on-disk form drops template fields")
	check((second.item_instances.u1.record as Dictionary).is_read_only(), "the shared on-disk form is locked too")
	var replaced: Dictionary = record.duplicate(true)
	replaced["name"] = "b"
	replaced["enhance_level"] = 3
	instances.u1 = {"name": "b", "level": 0, "record": replaced}
	TRIM.lock_records(instances)
	var third: Dictionary = TRIM.for_file({"item_instances": instances})
	check(not is_same(third.item_instances.u1.record, second.item_instances.u1.record) and int(third.item_instances.u1.record.enhance_level) == 3, "a replaced record is trimmed again with its new value")
	var payload: Dictionary = {"item_instances": third.item_instances, "plain": {"a": [1, 2]}}
	var copy: Variant = SNAPSHOT.copy_sharing_locked(payload)
	check(is_same(copy.item_instances.u1.record, third.item_instances.u1.record), "the worker copy shares a locked record")
	check(not is_same(copy.item_instances.u1, third.item_instances.u1) and not is_same(copy.plain, payload.plain) and not is_same(copy.plain.a, payload.plain.a), "everything not locked is copied")
	payload.plain.a.append(3)
	check(copy.plain.a == [1, 2], "the copy does not follow later edits")
	var mixed: Dictionary = {"b": 1, "a": 2.5, "n": null, "list": [1, {"x": [2]}, "s"], "packed": PackedInt32Array([1, 2]), "c": {"z": true, "y": {}}}
	var twin: Dictionary = SNAPSHOT.copy_sharing_locked(mixed)
	check(var_to_str(twin) == var_to_str(mixed) and twin.keys() == mixed.keys(), "a copy has the same values, types and key order")
	mixed.packed.append(3)
	mixed.list[1].x.append(3)
	mixed.c.y["new"] = 1
	check(twin.packed.size() == 2 and twin.list[1].x == [2] and twin.c.y.is_empty(), "nested arrays, packed arrays and dictionaries are its own")
	# A whole save payload: worn items and entries around a locked record are
	# copied by the engine, in the same key order, with nothing shared but the
	# locked records.
	var sealed: Dictionary = {"name": "검", "options": {"1": [1, 2.0]}}
	sealed.options["1"].make_read_only(); sealed.options.make_read_only(); sealed.make_read_only()
	var save: Dictionary = {
		"equipped_items": {"weapon": {"name": "검", "options": {"1": [1, 2.0]}, "level": 3}, "ring1": {}},
		"item_instances": {"a": {"name": "검", "record": sealed, "level": 3, "receipt": {"id": 1, "origin": {"kind": "x"}}}, "b": {"level": 0, "record": {"name": "반지"}, "name": "반지"}},
		"warehouse": {"stacks": {"c": 2}, "instances": {"d": {"record": sealed, "name": "검"}}}, "gold": 5, "position": [1.5, 2]}
	var frozen: Dictionary = SNAPSHOT.freeze(save, {})
	var before: String = var_to_str(save)
	check(var_to_str(frozen) == before and JSON.stringify(frozen, "", false, true) == JSON.stringify(save, "", false, true), "the frozen save has the same text")
	check(is_same(frozen.item_instances.a.record, sealed) and is_same(frozen.warehouse.instances.d.record, sealed), "the locked records are shared")
	save.equipped_items.weapon.options["1"].append(9)
	save.item_instances.a.receipt.origin.kind = "y"
	save.item_instances.a.level = 4
	save.item_instances.b.record.name = "목걸이"
	save.warehouse.instances.d["level"] = 1
	check(var_to_str(frozen) == before, "later edits do not reach the frozen save")
	var loaded: Dictionary = {"item_instances": {"u2": {"name": "b", "record": {"source_m_native_item": true, "source_item_class_id": 7, "name": "b", TRIM.SAVED_TEMPLATE: true}}}}
	TRIM.loaded_save(loaded)
	check((loaded.item_instances.u2.record as Dictionary).is_read_only(), "a loaded record is locked")
	NATIVE_FIELDS.bind(saved_store)
	var world_source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(world_source.find("SAVE_TRIM.lock_records(item_instances)") >= 0 and world_source.find("SAVE_TRIM.lock_records(warehouse.get(\"instances\"))") >= 0, "every save locks the bag and warehouse records")
	print("LOCKED_BAG_RECORDS_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
