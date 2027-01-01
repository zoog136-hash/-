extends "res://tests/arrow_shot_publish_main_test.gd"
## A potion drunk between two shots walked and published the whole bag again:
## the arrows had moved the signature of the last walk, and a skill that costs MP
## alone had moved the revision of the published bag. Actual Main: such a use now
## publishes its one row, and what is shown, the physical items and the next ID
## are those of the walk and the full publish. Everything the walk would touch
## still asks for it.
const POTION := "시험 회복제"
const UID := "test-potion"

func drink(publish: Callable = world.publish_hud.bind(world.HUD_VITALS | world.HUD_ITEMS, true)) -> Dictionary:
	var bag: Dictionary = world.inventory.duplicate()
	var instances: Dictionary = world.item_instances.duplicate()
	bag[POTION] = int(bag[POTION]) - 1
	instances[UID] = (instances[UID] as Dictionary).duplicate()
	instances[UID].source_native_stack_quantity = int(instances[UID].source_native_stack_quantity) - 1
	instances[UID].source_native_stack_used_quantity = int(instances[UID].source_native_stack_used_quantity) + 1
	var rows: int = world.hud.lineage_inventory_ui.native_quantity_revision
	var key: int = world._instance_sync_key
	world._commit_native_play_use_items(bag, instances, true, POTION, UID)
	var counted: bool = not world._counted_bag_debit.is_empty()
	if not publish.get_method() == &"publish_ain_use_hud": world.hp += 3
	world._publish_item_use(publish)
	return {"counted":counted, "one_row":world.hud.lineage_inventory_ui.native_quantity_revision == rows + 1, "moved":key != world._instance_sync_key}

func ready_bag() -> void:
	world.inventory[POTION] = 60
	world.item_instances[UID] = {"name":POTION, "level":0, "element":"", "element_level":0, "record":{"name":POTION, "slot":"consumable", "sourceId":"test:potion"},
		"source_native_stack_receipt":{"item_class_id":0}, "source_native_stack_quantity":60, "source_native_stack_used_quantity":0}
	prepare()
	world._sync_item_instances()
	world._update_hud()
	await process_frame # The new stack's notice is read after the publish.

func ids() -> Array:
	return [JSON.stringify(world.item_instances, "", true, true), world.next_item_instance_id, world.patch523_owner_state_problem]

## A walk of everything from here changes nothing: the kept signature was true.
func walked(label: String) -> void:
	var before: Array = ids()
	var key: int = world._instance_sync_key
	check(key == world._instance_sync_signature(), label + ": the signature is this bag's")
	world._sync_item_instances_now()
	check(before == ids(), label + ": a full walk finds nothing to do")

func cases() -> void:
	await ready_bag()
	var use: Dictionary = drink()
	check(use.counted and use.one_row, "a potion alone publishes one row")
	same("a potion")
	await ready_bag()
	for turn: int in 4:
		check(world.publish_arrow_shot(ARROW, shoot()), "shot %d" % turn)
		use = drink()
		check(use.counted and use.one_row, "the potion after it publishes one row %s" % use)
		walked("turn %d" % turn)
	check(int(world.hud.lineage_inventory_ui.inventory[POTION]) == 56 and int(world.hud.lineage_inventory_ui.inventory[ARROW]) == 488, "both counts are shown")
	same("shots and potions in turn")
	# A skill or a proc that costs MP alone.
	await ready_bag()
	var revision: int = world.ownership_revision
	check(skills.spend(around({"mp":5})), "MP is paid")
	check(world.ownership_revision == revision + 1, "what was refused is asked again, as before")
	use = drink()
	check(use.counted and use.one_row, "the potion after it publishes one row")
	same("MP, then a potion")
	await ready_bag()
	check(world.publish_arrow_shot(ARROW, shoot()) and skills.spend(around({"mp":5})), "a shot and MP")
	check(drink().one_row, "one row after both")
	same("a shot, MP and a potion")
	# An open bag follows.
	await ready_bag()
	world._open_inventory()
	for i: int in 3: await process_frame
	check(skills.spend(around({"mp":5})), "MP with the bag open")
	use = drink()
	for i: int in 3: await process_frame
	var opened: Array = bag_rows()
	world.hud.lineage_inventory_ui.inventory_grid_dirty = true
	world._update_hud()
	for i: int in 3: await process_frame
	var full: Array = bag_rows()
	var native: bool = is_instance_valid(world.hud.get("original_main_ui_controller")) and world.hud.original_main_ui_controller.inventory_is_open()
	if native: opened[1] = ""; full[1] = "" # Counts its rebuilds.
	check(use.counted and not opened.is_empty() and opened == full, "the open bag shows the rows of a full publish")
	world._open_inventory()
	for i: int in 3: await process_frame
	# A quick charge of the blessing after MP: the buffs' remaining time follows.
	await ready_bag()
	world.active_item_buffs["시험 버프"] = {"remaining":600.0, "duration":600.0}
	world._update_hud()
	await process_frame
	check(skills.spend(around({"mp":5})), "MP before a charge")
	world._refresh_combat_hud() # As its caster does.
	world.active_item_buffs["시험 버프"]["remaining"] = 431.0
	use = drink(world.publish_ain_use_hud.bind(false))
	check(use.one_row, "the charge publishes one row")
	same("a charge after MP")
	world.active_item_buffs.erase("시험 버프")
	# Ordinary shots draw no slot, and opening the bag publishes it alone.
	for opens: int in 3:
		await ready_bag()
		for shot: int in 3: check(world._consume_weapon_ammo(), "an ordinary shot")
		for turn: int in opens: world._open_inventory()
		check(skills.spend(around({"mp":5})), "MP after them")
		use = drink()
		check(not use.one_row and world.hud.quickslot_captions[1].text == str(world.inventory[ARROW]), "the slot counts the arrows again (bag %d): %s" % [opens, world.hud.quickslot_captions[1].text])
		if opens == 1: world._open_inventory()
		for i: int in 3: await process_frame
	same("ordinary shots, the bag and a potion")
	# What the walk or the bag must see.
	await ready_bag()
	shoot()
	world.inventory["시험 재료"] = 4
	MARK.touch(world)
	use = drink()
	check(not use.one_row, "another bag change publishes the bag")
	same("another bag change")
	await ready_bag()
	var gear: String = ""
	for record: Dictionary in world.catalog_db["아이템"]:
		if world._needs_physical_item(record) and not world.inventory.has(str(record.name)) and world._needs_physical_item(world._find_catalog_item_record(str(record.name))): gear = str(record.name); break
	check(not gear.is_empty() or world.CURRENT523_DEFINITION_ROWS.verified_key().is_empty(), "a piece of gear to add")
	if not gear.is_empty():
		world.inventory[gear] = 1
		MARK.touch(world)
		world.hud.set_quickslot_state(world.effective_quickslots(), world.inventory, world._combined_active_buffs(), world.self_mode_enabled)
		await process_frame
		use = drink()
		check(not use.counted and not use.one_row, "gear without its physical entry is walked")
		check(world.item_instances.values().any(func(entry: Dictionary) -> bool: return entry.name == gear), "and gets it")
		same("gear")
	await ready_bag()
	shoot()
	world.item_instances[UID]["element"] = "fire"
	check(not drink().counted, "a changed physical row is walked")
	await ready_bag()
	shoot()
	world.enhancement_levels["시험 강화"] = 3
	check(not drink().counted, "another input of the walk is")
	world.enhancement_levels.erase("시험 강화")
	# The same steps with every moved count walked.
	var ends: Array = []
	for on: bool in [true, false]:
		world.untouched_sync_enabled = on
		await ready_bag()
		for turn: int in 3:
			if not world.publish_arrow_shot(ARROW, shoot()): world._try_publish_skill_material_hud()
			skills.spend(around({"mp":2}))
			use = drink()
			check(use.one_row == on, "turn %d, walked %s" % [turn, not on])
		ends.append([shown(), ids(), world._instance_sync_signature(), world.hud.lineage_inventory_ui.inventory.duplicate(), world.hud.lineage_inventory_ui._unread_items.duplicate()])
	world.untouched_sync_enabled = true
	for part: int in ends[0].size(): check(ends[0][part] == ends[1][part], "both ways end alike (%d)" % part)
