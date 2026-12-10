extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		print("CONSUMABLE FAIL: " + message)

func _run() -> void:
	var scene: PackedScene = load("res://Main.tscn") as PackedScene
	if scene == null:
		_check(false, "Main.tscn did not load")
		_finish()
		return
	var world: Variant = scene.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var service: Node = world.get("consumable_service") as Node
	_check(service != null, "Consumable service missing")
	if service == null:
		world.queue_free()
		await process_frame
		_finish()
		return

	# Removal of non-original consumables: cleansers are pruned from saves.
	var inv: Dictionary = world.get("inventory") as Dictionary
	inv["해독제"] = 2
	inv["상태이상 해제 물약"] = 1
	service.call("prune_removed")
	_check(not inv.has("해독제") and not inv.has("상태이상 해제 물약"), "Removed cleanser survived save pruning")

	# The TWILIGHT name records were removed (2026-12-10): no catalog record and
	# no local effect. A held stack of such a name keeps its saved count (never
	# deleted) and activating it neither consumes it nor starts a buff.
	for removed_name: String in ["마나 회복 물약", "MP 회복 물약", "마녀의 마력 회복제", "힘센 한우 스테이크", "날쌘 연어 찜",
			"영리한 칠면조 구이", "전투 강화의 주문서", "순간이동 주문서", "엘릭서", "힘의 엘릭서", "하프 엘릭서 (근거리)"]:
		var found: Dictionary = world.call("_find_catalog_item_record", removed_name)
		_check((found.is_empty() or int(found.get("source_item_class_id", 0)) > 0) and preload("res://scripts/consumable_rules.gd").definition(removed_name).is_empty(), removed_name + " still has a TWILIGHT record or definition")
	inv["마나 회복 물약"] = 2
	world.set("mp", 0)
	world.call("_on_inventory_item_activated", "마나 회복 물약")
	_check(int(inv.get("마나 회복 물약", 0)) == 2, "A removed TWILIGHT potion stack was consumed or lost")
	_check(not (world.get("active_item_buffs") as Dictionary).has("마나 회복 물약"), "A removed TWILIGHT potion still starts a buff")
	inv["힘의 엘릭서"] = 1
	var before_str: int = int(world.get("str_stat"))
	world.set("level", 50)
	world.call("_on_inventory_item_activated", "힘의 엘릭서")
	_check(int(world.get("str_stat")) == before_str and int(inv.get("힘의 엘릭서", 0)) == 1, "A removed TWILIGHT elixir still raises a stat")
	inv.erase("마나 회복 물약")
	inv.erase("힘의 엘릭서")

	# Saved elixir counters (used by the original owned elixir) still round-trip.
	var saved_state: Dictionary = service.call("export_state")
	saved_state["elixirs_used"] = 1
	service.call("import_state", saved_state)
	_check(int((service.call("export_state") as Dictionary).get("elixirs_used", 0)) == 1, "Elixir counter restore failed")

	# Element scroll rolls are allowed to fail, but must never destroy weapon.
	inv["낡은 장검"] = 1
	inv["화령의 무기 강화 주문서"] = 1
	service.call("apply_element_scroll", "화령의 무기 강화 주문서", "낡은 장검", "fire")
	_check(int(inv.get("화령의 무기 강화 주문서", 0)) == 0, "Element scroll did not consume")
	_check(int(inv.get("낡은 장검", 0)) == 1, "Element scroll failure destroyed weapon")
	var physical_id: String = str(world.call("_chosen_instance", "낡은 장검"))
	var physical: Dictionary = (world.get("item_instances") as Dictionary).get(physical_id, {}) as Dictionary
	_check(int(physical.get("element_level", 0)) >= 0 and int(physical.get("element_level", 0)) <= 1, "Element enchant level invalid")
	_check(int(service.call("element_stage_cap", "낡은 장검", physical_id)) == 3, "Basic weapon elemental cap should be 3")
	physical["level"] = 10
	_check(int(service.call("element_stage_cap", "낡은 장검", physical_id)) == 4, "+10 weapon elemental cap should be 4")
	physical["level"] = 11
	_check(int(service.call("element_stage_cap", "낡은 장검", physical_id)) == 5, "+11 weapon elemental cap should be 5")
	physical["level"] = 0

	# Return from a dungeon is always to Aden; not to a dungeon 'safe' region.
	inv["귀환 주문서"] = 1
	world.call("_set_map", "oman_01", false)
	world.call("_on_inventory_item_activated", "귀환 주문서")
	_check(str(world.get("active_map_id")) == "aden_world", "Return scroll did not go to Aden town")
	_check(int(inv.get("귀환 주문서", 0)) == 0, "Return scroll did not consume")

	world.queue_free()
	await process_frame
	_finish()

func _finish() -> void:
	if failures.is_empty():
		print("CONSUMABLE_SMOKE_OK: removals, elixir counter, elemental scrolls, return scroll")
		quit(0)
	else:
		print("CONSUMABLE_SMOKE_FAILED: %d errors" % failures.size())
		quit(1)
