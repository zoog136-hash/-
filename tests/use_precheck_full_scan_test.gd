extends SceneTree
## Using a bag item no longer builds whole-account state for owners that do
## not handle it: unconfirmed523.try_use() answers false for an item whose
## possible IDs are none of its categories without building context(), and
## native-stack validation compares the sealed candidate at most once.
const RUNTIME = preload("res://scripts/unconfirmed523/runtime.gd")

class FakeSource:
	var rows: Dictionary = {}
	func ready() -> bool: return true
	func row(_table: String, id: int) -> Dictionary: return rows.get(id, {})

class FakeWorld:
	var item_instances: Dictionary = {}
	var catalog: Dictionary = {}
	func _find_catalog_item_record(item_name: String) -> Dictionary: return catalog.get(item_name, {})

class CountingRuntime extends "res://scripts/unconfirmed523/runtime.gd":
	var contexts: int = 0
	func context() -> Dictionary:
		contexts += 1
		return {"owned":{}, "instances":{}, "stacks":{}}

var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("USE_PRECHECK_FULL_SCAN_FAIL: ", label)

func _initialize() -> void:
	var runtime := CountingRuntime.new()
	var source := FakeSource.new()
	source.rows = {101: {"CategoryID": 3}, 202: {"CategoryID": 10381}, 303: {"CategoryID": 10291}}
	runtime.source = source
	var world := FakeWorld.new()
	world.catalog = {"물약": {"source_item_class_id": 101, "sourceId": "m523:item:101"}, "상자": {"source_item_class_id": 202, "sourceId": "m523:item:202"}}
	world.item_instances = {"u1": {"name": "물약", "record": {"source_item_class_id": 101, "sourceId": "m523:item:101"}}, "u2": {"name": "보상", "record": {"source_item_class_id": 303, "sourceId": "m523:item:303"}}}
	runtime.world = world
	check(not runtime.try_use("물약") and runtime.contexts == 0, "an item of other categories answers false without the account context")
	check(not runtime.try_use("없는 아이템") and runtime.contexts == 0, "an unknown name answers false without the account context")
	runtime.try_use("상자")
	check(runtime.contexts == 1, "a box-category stack still builds the full context")
	runtime.try_use("보상")
	check(runtime.contexts == 2, "a physical copy of a handled category still builds the full context")
	check(runtime._may_own_use("상자") and runtime._may_own_use("보상") and not runtime._may_own_use("물약"), "category precheck")
	var stack: String = FileAccess.get_file_as_string("res://scripts/loot/current523_native_stack.gd")
	var start: int = stack.find("static func override_error(")
	var body: String = stack.substr(start, stack.find("\nstatic func stage_debit(", start) - start)
	# 15: the bag deletion seal (inventory_delete, ranked token) is the 15th
	# authorized candidate check; it goes through the same memo.
	check(body.count("authorizes(overrides)") == 0 and body.count("_authorized_once(auth,overrides)") == 15, "override_error compares the candidate through the per-validation memo")
	var world_source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var potion_at: int = world_source.find("func hud_potion_name() -> String:")
	var potion_body: String = world_source.substr(potion_at, world_source.find("\nfunc select_hud_potion(", potion_at) - potion_at)
	check(potion_body.find("_hud_potion_row(chosen)") < potion_body.find("var starter: Dictionary = _hud_potion_row(name_value)") and potion_body.find("var starter: Dictionary = _hud_potion_row(name_value)") < potion_body.find("hud_potion_candidates()"), "the HUD potion checks the chosen and starter potions before resolving the whole bag")
	var memo: Array = []
	var native := load("res://scripts/loot/current523_native_stack.gd")
	check(native._authorized_once(memo, {"a": 1}) == native.authorizes({"a": 1}) and memo.size() == 1, "memo holds the first answer")
	print("USE_PRECHECK_FULL_SCAN_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
