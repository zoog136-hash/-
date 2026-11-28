extends SceneTree
## item_appellation523.active(): each bag instance's appellation answer is kept
## per instance key with its record object, record contents and the
## definition cache generation; any change is read again, and instances that
## left the bag are dropped. Runs without the private archive.
const APPELLATION = preload("res://scripts/titles/item_appellation523.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
var checks: int = 0
var failures: Array[String] = []

class Host extends Node:
	var item_instances: Dictionary = {}
	var inventory: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ITEM_APPELLATION_MEMO_FAIL: ", label)

func _refresh(service: Object) -> Dictionary:
	service.set("_checked_ms", -100000)
	return service.active()

func _initialize() -> void:
	var host := Host.new()
	var a: Dictionary = {"name": "검", "source_m_native_item": false}
	var b: Dictionary = {"name": "방패", "source_m_native_item": false}
	host.item_instances = {"u1": {"name": "검", "record": a}, "u2": {"name": "방패", "record": b}}
	host.inventory = {"검": 1, "방패": 1}
	var service = APPELLATION.new()
	service.configure(host)
	check(_refresh(service).is_empty(), "items without a held title give no active title")
	var memo: Dictionary = service.get("_appellation_memo")
	check(memo.size() == 2 and is_same(memo.u1[0], a) and memo.u1[2] == 0 and memo.u1[3] == hash(a), "each instance keeps its record, generation, answer and contents signature")
	var a2: Dictionary = a.duplicate()
	host.item_instances.u1.record = a2
	_refresh(service)
	check(is_same(service.get("_appellation_memo").u1[0], a2), "a replaced record is read again")
	a2["enchant"] = 3
	_refresh(service)
	check(service.get("_appellation_memo").u1[3] == hash(a2), "an edited record is read again")
	var before: int = int(service.get("_appellation_memo").u1[1])
	ROWS.reset()
	_refresh(service)
	check(int(service.get("_appellation_memo").u1[1]) == ROWS.cache_generation() and ROWS.cache_generation() != before, "a definition cache reset reads every instance again")
	host.item_instances.erase("u2")
	_refresh(service)
	check(not service.get("_appellation_memo").has("u2"), "instances that left the bag are dropped")
	host.free()
	print("ITEM_APPELLATION_MEMO_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
