extends SceneTree
## 영수증 단순화 (user 2026-12-05): loading flattens every receipted stack to a
## first-grant receipt of its remaining count and drops the use ledger rows,
## merge journal and partition journal (scripts/loot/native_stack_compact.gd).
const COMPACT = preload("res://scripts/loot/native_stack_compact.gd")
const MARK := "twilight_lazy_native_fields"
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("NATIVE_STACK_COMPACT_FAIL: ", label)

func _initialize() -> void: call_deferred("run")

func grant(uid: String, item: int, quantity: int) -> Dictionary:
	return COMPACT.flat_receipt(uid, item, 1, quantity)

func run() -> void:
	var merged: Dictionary = {"schema":3,"issued_physical_id":"a","item_class_id":100,"bless_raw":1,"granted_quantity":7,MARK:true,"source_item_class_id":100,
		"origin":{"kind":"owned_quantity_merge","merge_id":"m","components":[{"physical_id":"a","quantity":4},{"physical_id":"x","quantity":3}]}}
	var child: Dictionary = {"schema":2,"issued_physical_id":"w","item_class_id":100,"bless_raw":1,"granted_quantity":2,MARK:true,"source_item_class_id":100,
		"origin":{"kind":"owned_quantity_partition","partition_id":"p","parent_physical_id":"b","parent_receipt":grant("b",100,9)}}
	var data: Dictionary = {
		"item_instances":{
			"a":{"name":"A","level":0,"source_native_stack_quantity":5,"source_native_stack_receipt":merged,"source_native_stack_used_quantity":2},
			"b":{"name":"A","level":0,"source_native_stack_quantity":4,"source_native_stack_receipt":grant("b",100,9),"source_native_stack_used_quantity":3,"source_native_stack_transferred_quantity":2},
			"c":{"name":"C","level":0,"source_native_stack_quantity":6,"source_native_stack_receipt":grant("c",200,6),"source_native_stack_used_quantity":0},
			"plain":{"name":"Sword","level":3}},
		"warehouse":{"stacks":{"A":2},"instances":{"w":{"name":"A","level":0,"source_native_stack_quantity":2,"source_native_stack_receipt":child,"source_native_stack_used_quantity":0}}},
		"ground_drops":[{"player_dropped":true,"quantity":1,"physical_item":{"id":"f","data":{"name":"C","level":0,"source_native_stack_quantity":1,"source_native_stack_receipt":grant("f",200,3),"source_native_stack_used_quantity":2}}}],
		"consumable_state":{
			"source_native_stack_uses":{"a":{"receipt":merged,"used_quantity":2,"remaining_quantity":5},"b":{},"f":{},"spent":{"receipt":grant("spent",300,1),"used_quantity":1,"remaining_quantity":0},"gone_ammo":{"receipt":grant("gone_ammo",400,5),"used_quantity":5,"remaining_quantity":0}},
			"source_native_stack_merges":{"m":{"schema":1}},
			"source_native_stack_partitions":{"p":{"schema":1}},
			"source_native_ammo_equipped":{"physical_id":"c","name":"C","receipt":grant("c",200,6)}},
		"character_account":{"shared":{"consumable_state":{"source_native_stack_uses":{"spent":{}},"source_native_stack_merges":{"m":{}}}},
			"characters":[{"state":{"item_instances":{"d":{"name":"A","level":0,"source_native_stack_quantity":1,"source_native_stack_receipt":grant("d",100,4),"source_native_stack_used_quantity":3}},
				"consumable_state":{"source_native_ammo_equipped":{"physical_id":"gone_ammo","name":"Arrow","receipt":grant("gone_ammo",400,5)}}}}]}}
	var flattened: int = COMPACT.loaded_save(data)
	check(flattened == 5, "every non-flat stack is flattened (a b w f d): %d" % flattened)
	var a: Dictionary = data.item_instances.a
	check(a.source_native_stack_receipt == grant("a",100,5) and a.source_native_stack_used_quantity == 0 and a.source_native_stack_quantity == 5, "merged stack -> first grant of its remaining")
	var b: Dictionary = data.item_instances.b
	check(b.source_native_stack_receipt == grant("b",100,4) and not b.has("source_native_stack_transferred_quantity") and b.source_native_stack_used_quantity == 0, "partition parent loses its transfer count")
	check(data.item_instances.c.source_native_stack_receipt == grant("c",200,6), "an already flat stack is unchanged")
	check(data.item_instances.plain == {"name":"Sword","level":3}, "an unreceipted item is untouched")
	check(data.warehouse.instances.w.source_native_stack_receipt == grant("w",100,2), "warehouse partition child is flattened")
	check(data.ground_drops[0].physical_item.data.source_native_stack_receipt == grant("f",200,1), "floor stack is flattened")
	check(data.character_account.characters[0].state.item_instances.d.source_native_stack_receipt == grant("d",100,1), "other character's stack is flattened")
	var state: Dictionary = data.consumable_state
	check(state.source_native_stack_merges.is_empty() and state.source_native_stack_partitions.is_empty(), "merge and partition journals are dropped")
	check(state.source_native_stack_uses.keys() == ["gone_ammo"], "only the worn, used-up ammo keeps its spent row: %s" % str(state.source_native_stack_uses.keys()))
	check(data.character_account.shared.consumable_state.source_native_stack_uses.keys() == [] and data.character_account.shared.consumable_state.source_native_stack_merges.is_empty(), "shared journals follow")
	check(state.source_native_ammo_equipped.receipt == data.item_instances.c.source_native_stack_receipt, "worn ammo selection keeps its stack's receipt")
	check(COMPACT.loaded_save(data) == 0, "a second load changes nothing")
	var halves: Array = COMPACT.split(data.item_instances.a, "a", "n", 2)
	check(halves[0].source_native_stack_quantity == 3 and halves[0].source_native_stack_receipt == grant("a",100,3), "split parent keeps the rest")
	check(halves[1].source_native_stack_quantity == 2 and halves[1].source_native_stack_receipt == grant("n",100,2), "split child holds its part")
	var merge_source: String = FileAccess.get_file_as_string("res://scripts/loot/native_stack_merge.gd")
	check(merge_source.contains("COMPACT.flat_receipt(survivor_id") and not merge_source.contains("next_merges[merge_id]="), "bag stacking writes no merge journal")
	var world_source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(world_source.contains("SAVE_TRIM.loaded_save(value)\n\t# Receipts hold only item ID, bless and count") and world_source.contains("native_stack_compact.gd\").loaded_save(value)"), "loading flattens receipts")
	print("NATIVE_STACK_COMPACT_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
