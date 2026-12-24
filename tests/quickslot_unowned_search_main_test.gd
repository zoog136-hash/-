extends "res://tests/eva_auto_potion523_main_test.gd"

const VISIBLE_SLOT := 7

func run() -> void:
	if check(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/") and not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH), "isolated save required"):
		root.size = Vector2i(1280, 574)
		if await start_main():
			await exercise_unowned_search()
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	ACCOUNT.session.clear()
	print("QUICKSLOT_UNOWNED_SEARCH_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func press_at(point: Vector2) -> void:
	touch(point, true)
	await process_frame
	touch(point, false)
	for i: int in range(4):
		await process_frame

func exercise_unowned_search() -> void:
	var record: Dictionary = {}
	var key: String = ""
	for row: Dictionary in world.catalog_db.get("아이템", []):
		var candidate: String = world._quickslot_catalog_key(row)
		if candidate.is_empty() or int(world.inventory.get(row.name, 0)) > 0 or not world._quickslot_registration_error("catalog_item", candidate).is_empty():
			continue
		record = row
		key = candidate
		break
	if not check(not record.is_empty(), "catalogue contains a valid unowned item"): return
	var slot: int = hud.quickslot_index(VISIBLE_SLOT)
	world.quickslots[slot] = {}
	world.ui_preferences.edited_quickslots[world.job_class] = true
	world._publish_player_quickslot_hud()
	for i: int in range(4):
		await process_frame
	var slot_control: Control = hud.original_quickslot_control(VISIBLE_SLOT)
	if not check(is_instance_valid(slot_control) and slot_control.is_visible_in_tree(), "HUD has a visible empty slot"): return
	await press_at(center(slot_control))
	var picker: Control = hud.workspace.find_child("QuickslotItemSearch", true, false)
	if not check(is_instance_valid(picker) and picker.is_visible_in_tree(), "touching the vacant HUD slot opens item search"): return
	var search: LineEdit = picker.find_child("QuickslotSearchQuery", true, false)
	if not check(is_instance_valid(search), "item search field exists"): return
	search.text = record.name if key.begins_with("catalog-name:") else key
	var submit: Control = picker.find_child("QuickslotSearchSubmit", true, false)
	await press_at(center(submit))
	var row_button: Control = picker.find_child("QuickslotSearchResult0", true, false)
	if not check(is_instance_valid(row_button) and row_button.is_visible_in_tree(), "touching search shows a result"): return
	check(row_button.icon == load("res://scripts/ui/source523_image_assets.gd").describe_item(record).get("texture"), "the result shows the item's own picture")
	# Without the original quick slots (no pack) our own three buttons stay in use.
	var controller: Variant = hud.get("original_main_ui_controller")
	var original_slots: bool = is_instance_valid(controller) and controller._chrome_owned("quickslots")
	if PRESENCE.definitions(): check(original_slots, "the pack mounts the original quick slots")
	check(hud.v20_layer.get_node("SystemShortcuts").visible == not original_slots, "사냥 / 기록 / 설정 buttons show only without the original quick slots")
	await press_at(center(row_button))
	var entry: Dictionary = world.quickslots[slot]
	if not check(not hud.workspace.visible and entry.get("catalog_source") == key and world._quickslot_item_count(entry) == 0, "tapping the result binds its exact key at zero count"): return
	var before: Dictionary = world.inventory.duplicate(true)
	await press_at(center(hud.original_quickslot_control(VISIBLE_SLOT)))
	check(world.inventory == before and world.quickslots[slot] == entry and not hud.workspace.visible, "using an unowned binding never grants or spends")
	if not check(world._save_game(true) == OK, "save the unowned quickslot"): return
	world._load_game(true)
	await process_frame
	check(world.quickslots[slot].get("catalog_source") == key and world._quickslot_item_count(world.quickslots[slot]) == 0, "reload preserves the unowned item identity")
