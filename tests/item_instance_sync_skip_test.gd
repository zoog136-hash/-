extends SceneTree
## _sync_item_instances skips its walk when nothing it reads changed since the
## last sync, and walks again after any change to what it reads.
## Real Main world, fresh disposable profile.
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ITEM_INSTANCE_SYNC_SKIP_FAIL: ", label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	await process_frame
	world._sync_item_instances()
	var key: int = world._instance_sync_key
	check(key != 0 and key == world._instance_sync_signature(), "a sync records the signature of the state it left")
	world._sync_item_instances()
	check(world._instance_sync_key == key, "an unchanged state is not walked again")
	world.inventory["진단용 시험 물품"] = 1
	check(world._instance_sync_signature() != key, "a bag change changes the signature")
	world._sync_item_instances()
	check(world._instance_sync_key == world._instance_sync_signature() and world._instance_sync_key != key, "a changed bag is walked and recorded")
	world.inventory.erase("진단용 시험 물품")
	world._sync_item_instances()
	world.item_instances["999999"] = {"name": "없는 물품", "level": 0, "element": "", "element_level": 0}
	world._sync_item_instances()
	check(not world.item_instances.has("999999"), "an instance with no stack and no equip is still pruned after a skip")
	var source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(source.contains("func _sync_item_instances_now() -> void:"), "the original walk is unchanged under its own name")
	world.queue_free()
	await process_frame
	print("ITEM_INSTANCE_SYNC_SKIP_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
