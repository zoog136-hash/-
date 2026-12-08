extends SceneTree
## save_provenance_trim.for_file() remembers, per physical ID, which HEAVY
## fields it dropped while every HEAVY value and the template are the same;
## its output equals slim_record() on every pass, a replaced HEAVY value or
## template is decided again, and IDs no longer saved are forgotten.
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")

class FakeStore:
	var templates: Dictionary = {}
	func record(id: String) -> Variant: return templates.get(id, {})

var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SAVE_TRIM_MEMO_FAIL: ", label)

func _record(spec: Dictionary) -> Dictionary:
	return {"name": "아이템", "source_m_native_item": true, "source_item_class_id": 7, "source_icon_id": 5, "source_use_spec": spec, "slot": "consumable"}

func _slim_of(data: Dictionary, uid: String) -> Dictionary:
	return (TRIM.for_file(data).item_instances[uid] as Dictionary).record

func _initialize() -> void:
	var store := FakeStore.new()
	store.templates["7"] = {"source_icon_id": 5, "source_use_spec": {"kind": "hp", "amount": [1, 2]}}
	NATIVE_FIELDS.bind(store)
	var spec: Dictionary = {"kind": "hp", "amount": [1, 2]}
	var record: Dictionary = _record(spec)
	var data: Dictionary = {"item_instances": {"u1": {"name": "아이템", "record": record}}}
	var first: Dictionary = _slim_of(data, "u1")
	check(first == TRIM.slim_record(record) and not first.has("source_use_spec") and not first.has("source_icon_id") and first.has(TRIM.SAVED_TEMPLATE), "first pass drops the template-equal HEAVY fields")
	check(TRIM._slim_memo.has("u1"), "the decision is remembered by physical ID")
	var again: Dictionary = _slim_of(data, "u1")
	check(again == first, "the remembered decision gives the same record")
	# A staged candidate can share a nested field with the preceding save.
	# Decide from its current contents while it is borrowed by the trimmer.
	spec.amount[0] = 8
	var staged: Dictionary = TRIM.for_file(data, {}, false).item_instances.u1.record
	check(staged == TRIM.slim_record(record) and staged.source_use_spec.amount == [8, 2], "a staged field edited in place is retained exactly")
	check(not TRIM._slim_memo.has("u1"), "staged item contents do not populate the live trim memo")
	spec.amount[0] = 1
	record["source_use_spec"] = {"kind": "hp", "amount": [9]}
	var changed: Dictionary = _slim_of(data, "u1")
	check(changed == TRIM.slim_record(record) and changed.has("source_use_spec") and changed.source_use_spec.amount == [9], "a replaced HEAVY value is decided again and kept")
	record["source_use_spec"] = spec
	store.templates["7"] = {"source_icon_id": 6, "source_use_spec": {"kind": "hp", "amount": [1, 2]}}
	NATIVE_FIELDS.bind(store)
	var retemplated: Dictionary = _slim_of(data, "u1")
	check(retemplated == TRIM.slim_record(record) and retemplated.has("source_icon_id"), "a new template is decided again")
	record.erase("source_icon_id")
	var missing: Dictionary = _slim_of(data, "u1")
	check(missing == record, "a record missing a template HEAVY field is kept whole, as slim_record does")
	(data.item_instances as Dictionary).erase("u1")
	TRIM.for_file(data)
	check(not TRIM._slim_memo.has("u1"), "an ID no longer saved is forgotten")
	NATIVE_FIELDS.bind(null)
	print("SAVE_TRIM_MEMO_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
