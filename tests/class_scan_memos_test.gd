extends SceneTree
## Scans that walked everything now walk only what can match (user
## 2026-12-01: "직업관련해서 또 전체 다보는거 ... 필요없는 연산 다줄여"):
## - 가호 records_for(): only physical stacks marked source_pending_use, the
##   list rebuilt on the bag's ownership revision;
## - skill_catalog.equipment_spells(): spells per worn item ID, recomputed
##   only when the worn IDs change;
## - local_skill_runtime stat()/on-hit: only the current job's local rows.
const PROTECTION = preload("res://scripts/protection/protection523_runtime.gd")
const CATALOG = preload("res://scripts/skills/skill_catalog.gd")
const LOCAL = preload("res://scripts/skills/local_skill_runtime.gd")
var checks: int = 0
var failures: Array[String] = []

class Host extends Node:
	var job_class: String = "기사"
	var item_instances: Dictionary = {}
	var equipped_items: Dictionary = {}
	var ownership_revision: int = 0

class Service extends RefCounted:
	var catalog: RefCounted

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr(message)

func run() -> void:
	var host := Host.new()
	root.add_child(host)
	# 가호: pending-use list.
	var protection = PROTECTION.new()
	protection.world = host
	for i: int in 300: host.item_instances["n%d" % i] = {"name":"잡화 %d" % i, "record":{"name":"잡화"}}
	host.item_instances["p1"] = {"name":"보상 재료", "record":{"source_pending_use":true, "name":"보상 재료"}}
	host.item_instances["p2"] = {"name":"보상 재료2", "record":{"source_pending_use":false}}
	var first: Array = protection._pending_use_instances()
	check(first.size() == 1 and first[0] == host.item_instances["p1"], "only pending-use stacks are listed: %d" % first.size())
	check(is_same(first, protection._pending_use_instances()), "the list is reused while the bag is unchanged")
	host.item_instances["p3"] = {"name":"보상 재료3", "record":{"source_pending_use":true}}
	check(protection._pending_use_instances().size() == 2, "a new stack (size change) rebuilds the list")
	host.item_instances["p1"].record.source_pending_use = false
	host.ownership_revision += 1
	check(protection._pending_use_instances().size() == 1, "an in-place edit marked by the revision rebuilds the list")
	host.item_instances = host.item_instances.duplicate()
	check(protection._pending_use_instances().size() == 1 and not is_same(first, protection._pending_use_instances()), "a replaced bag dictionary rebuilds the list")
	var source: String = FileAccess.get_file_as_string("res://scripts/protection/protection523_runtime.gd")
	var at: int = source.find("func records_for(item_id: int) -> Array:")
	check(source.find("for physical: Dictionary in _pending_use_instances():", at) > at and source.find("for physical: Dictionary in world.item_instances.values():", at) > source.find("func record_for_key", at), "records_for reads the pending-use list")

	# Equipment-granted spells per worn item IDs.
	var catalog = CATALOG.new()
	catalog.world = host
	catalog.source523.equip_spell_items = {501:{9001:true, 9002:true}, 502:{9003:true}}
	host.item_instances = {"w":{"record":{"source_item_class_id":9001}}, "a":{"record":{"source_item_class_id":9003}}, "x":{"record":{"source_item_class_id":1}}}
	host.equipped_items = {"weapon":{"instance_id":"w"}}
	check(catalog.equipment_spells() == {501:true}, "worn 9001 grants spell 501: %s" % [catalog.equipment_spells()])
	var answer: Dictionary = catalog.equipment_spells()
	check(is_same(answer, catalog.equipment_spells()), "unchanged worn items reuse the answer")
	host.equipped_items["armor"] = {"instance_id":"a"}
	check(catalog.equipment_spells() == {501:true, 502:true}, "a new worn item is seen at once: %s" % [catalog.equipment_spells()])
	host.equipped_items.erase("weapon")
	check(catalog.equipment_spells() == {502:true}, "a removed item is seen at once: %s" % [catalog.equipment_spells()])
	host.equipped_items = {"ring":{"instance_id":"x"}}
	check(catalog.equipment_spells().is_empty(), "an item without a spell grants none")
	host.equipped_items = {"weapon":{"source_item_class_id":9002}}
	check(catalog.equipment_spells() == {501:true}, "a slot without an instance uses its own source ID")

	# Local rows per job.
	catalog.records = []
	var local = LOCAL.new()
	var service := Service.new()
	service.catalog = catalog
	local.owner_ref = weakref(service)
	local.runtime_rows = [{"id":"a","classes":["기사"]},{"id":"b","classes":["요정"]},{"id":"c","class":"기사"}]
	host.job_class = "기사"
	check(local.job_rows().map(func(r): return r.id) == ["a","c"], "기사 local rows: %s" % [local.job_rows()])
	check(is_same(local.job_rows(), local.job_rows()), "local rows cached")
	host.job_class = "요정"
	check(local.job_rows().map(func(r): return r.id) == ["b"], "요정 local rows follow the job")
	check(local.rows().size() == 3, "rows() still lists every row (save restore, suspend)")
	var local_source: String = FileAccess.get_file_as_string("res://scripts/skills/local_skill_runtime.gd")
	check(local_source.contains("for row: Dictionary in job_rows():") and local_source.contains("for base: Dictionary in job_rows():"), "stat() and on-hit use the job rows")

	host.queue_free()
	print("CLASS_SCAN_MEMOS_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
