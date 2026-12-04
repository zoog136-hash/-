extends SceneTree
## SAVE_JSON.stringify == JSON.stringify(payload, "", true, true), reusing the
## text of unchanged locked bag records.
##   godot --headless --path <repo> --script res://tests/save_json_test.gd
const SAVE_JSON = preload("res://scripts/save/save_json.gd")
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("SAVE_JSON_FAIL: " + label)

func same(payload: Dictionary, label: String) -> void:
	var before: int = SAVE_JSON.mismatches
	var text: String = SAVE_JSON._compose(payload)
	check(text == JSON.stringify(payload, "", true, true) and SAVE_JSON.mismatches == before, label)

func _initialize() -> void:
	var bag: Dictionary = {}
	for i: int in 12:
		bag[str(100 + i * 7)] = {"name": "아이템%d" % i, "level": i % 3, "source_native_stack_quantity": i, "record": {"name": "아이템%d" % i, "source_item_class_id": i, "values": [1.5, 2, "x\"y"], "nested": {"b": null, "a": true}, "가": 0.1}}
	bag["9"] = {"name": "plain"}
	var payload: Dictionary = {"gold": 12345678901, "item_instances": bag, "warehouse": {"instances": {"w1": {"name": "w", "record": {"z": 1}}}, "stacks": {"w": 1}}, "ui_preferences": {"k": [1, 2]}, "가방": "한글"}
	same(payload, "unlocked records: same text as JSON.stringify")
	TRIM.lock_records(bag)
	TRIM.lock_records(payload.warehouse.instances)
	SAVE_JSON._record_text.clear()
	same(payload, "locked records: same text")
	var misses: int = SAVE_JSON.record_misses
	var hits: int = SAVE_JSON.record_hits
	payload.gold = 1
	bag["100"]["source_native_stack_quantity"] = 99
	same(payload, "entry field change: same text")
	check(SAVE_JSON.record_misses == misses and SAVE_JSON.record_hits == hits + 13, "unchanged locked records reuse their text (%d hits)" % (SAVE_JSON.record_hits - hits))
	var replaced: Dictionary = bag["107"].record.duplicate(true)
	replaced["name"] = "바뀜"
	bag["107"]["record"] = replaced
	TRIM.lock_records(bag)
	same(payload, "replaced record: same text")
	check(SAVE_JSON.record_misses == misses + 1, "only the replaced record is serialized again")
	same({1: "x", "a": {2: [3]}}, "non-String keys fall back")
	same({}, "empty payload")
	print("SAVE_JSON_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
