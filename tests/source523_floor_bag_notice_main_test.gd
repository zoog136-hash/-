extends "res://tests/item_stacking523_test.gd"
## Run with TWILIGHT_FLOOR_NOTICE_QA=1, verified 523 definitions and a fresh
## XDG_DATA_HOME. The two original swords share a label but have distinct IDs.

const EXISTING := 436
const ACQUIRED := 246798
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")

func run() -> void:
	if OS.get_environment("TWILIGHT_FLOOR_NOTICE_QA") != "1" or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	var data_dir := DirAccess.open("user://")
	if data_dir != null:
		for file_name: String in data_dir.get_files():
			if file_name.begins_with("twilight_") or file_name.ends_with(".source-map-current.json"):
				printerr("Use a new XDG data directory for the floor notice test.")
				quit(2)
				return
	if not check(SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA, "verified original definitions"):
		finish()
		return
	var world: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000.0
	world.background_save_enabled = false
	world.background_transactions_enabled = false
	if check(QA.enter_game(world), "normal selected Knight entry"):
		world.set_process(false)
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		for frame: int in 6:
			await process_frame
		await exercise(world)
	world.queue_free()
	await process_frame
	finish()

func finish() -> void:
	print("FLOOR_ACQUISITION_NOTICE_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func quantity(world: TwilightWorld, item_name: String) -> int:
	return int(world.inventory.get(item_name, 0))

func physical_id(world: TwilightWorld, item_class: int, exclude: String = "") -> String:
	for uid: String in world.item_instances:
		var record_value: Dictionary = world.item_instances[uid].get("record", {})
		if uid != exclude and int(record_value.get("source_item_class_id",0)) == item_class:
			return uid
	return ""

func exercise(world: TwilightWorld) -> void:
	# Only navigation is a fixture. Main owns the floor controls, source
	# pickup proof, bag publications and save.
	var terrain := WalkableTestArea.new()
	terrain.area = Rect2(world.player.global_position - Vector2(300,300), Vector2(600,600))
	world.field_map = terrain
	world._clear_monsters()
	world._clear_drops()
	world.inventory = {}
	world.item_instances = {}
	world.equipped_items = {}

	var initial_record: Dictionary = record(EXISTING)
	var acquired_record: Dictionary = record(ACQUIRED)
	var initial_name: String = str(initial_record.get("name", ""))
	var acquired_name: String = str(acquired_record.get("name", ""))
	if not check(not initial_record.is_empty() and not acquired_record.is_empty() and initial_name != acquired_name
		and IDENTITY.display_name(initial_record, initial_name) == IDENTITY.display_name(acquired_record, acquired_name),
		"two original ItemClasses share the same displayed sword name"):
		return
	var entry: Dictionary = floor_entry(ACQUIRED)
	if not check(not entry.is_empty(), "the exact acquired ItemClass has an unconditional original drop row"):
		return
	if not check(grant(world,EXISTING,1) and grant(world,ACQUIRED,1) and grant(world,LEATHER,2),
		"seed both original swords and warehouse material"):
		return

	world._update_hud()
	for frame: int in 5:
		await process_frame
	var bag: Control = world.hud.lineage_inventory_ui
	var initial_uid: String = physical_id(world,EXISTING)
	var existing_acquired_uid: String = physical_id(world,ACQUIRED)
	bag.acknowledge_new_items()
	bag._acknowledge_item_notice(initial_name + "@@@" + initial_uid)
	bag._acknowledge_item_notice(acquired_name + "@@@" + existing_acquired_uid)

	var original_floor: Button = world._spawn_ground_drop(acquired_name, world.player.global_position, 1, "", D.ground_metadata(entry))
	if not check(is_instance_valid(original_floor), "original drop is presented through the game floor view"):
		return
	var target_id: String = str(original_floor.get_meta("id"))
	await create_timer(float(world.ground_loot.MIN_VISIBLE_MS) / 1000.0 + 0.15).timeout

	if not check(quantity(world,initial_name) + quantity(world,acquired_name) == 2, "initial combined displayed-name quantity is two"):
		return
	# Dropping the first sword schedules its own notice refresh. Picking up
	# the second from the floor in the same frame must await its publication.
	if not check(world._drop_inventory_reference(initial_name + "@@@" + initial_uid, world.player.global_position),
		"drop the first exact sword through the real inventory transaction"):
		return
	var before: int = int(world.hud_publish_counts.items)
	var observed: Array[Dictionary] = []
	var notice_probe := func() -> void:
		observed.append({"items_publications":int(world.hud_publish_counts.items)-before,
			"new_qty":int(bag.inventory.get(acquired_name,0))})
	original_floor = world.ground_loot.views.get(target_id)
	if not check(is_instance_valid(original_floor), "the drop still has a live input owner"):
		return
	original_floor.pressed.emit()
	if not check(world.loot_pickup.selected_id == target_id, "the actual floor button selects the exact target"):
		return
	bag.new_items_notice_changed.connect(notice_probe)
	var started: int = Time.get_ticks_usec()
	world.loot_pickup.pickup_button.pressed.emit()
	evidence["pickup_callback_ms"] = float(Time.get_ticks_usec() - started) / 1000.0
	check(not world.ground_loot.records.has(target_id) and quantity(world,initial_name) == 0 and quantity(world,acquired_name) == 2,
		"pickup changes the exact IDs without changing the combined displayed-name quantity")
	check(world._inventory_hud_queued and int(world.hud_publish_counts.items) == before,
		"pickup still uses the existing next-frame inventory publication")
	await process_frame
	await process_frame
	bag.new_items_notice_changed.disconnect(notice_probe)
	evidence["first_badge"] = observed
	check(observed == [{"items_publications":1,"new_qty":2}], "the badge appears once with the first publication of the new count")
	var acquired_uid: String = physical_id(world,ACQUIRED,existing_acquired_uid)
	check(not acquired_uid.is_empty() and bag.is_bag_item_new(acquired_name + "@@@" + acquired_uid)
		and not bag.is_bag_item_new(initial_name + "@@@" + initial_uid)
		and not bag.is_bag_item_new(acquired_name + "@@@" + existing_acquired_uid),
		"only the newly received physical instance has a row badge")
	bag.acknowledge_new_items()
	bag._acknowledge_item_notice(acquired_name + "@@@" + acquired_uid)

	var own_floor: String = ""
	for floor_id: String in world.ground_loot.records:
		var row: Dictionary = world.ground_loot.records[floor_id]
		if row.get("player_dropped",false) and row.get("item_name") == initial_name:
			own_floor = floor_id
			break
	check(not own_floor.is_empty() and await collect_id(world,own_floor), "the actual floor controls recover one's own sword")
	await process_frame
	await process_frame
	check(quantity(world,initial_name) == 1 and not bag.new_items_pending
		and not bag.is_bag_item_new(initial_name + "@@@" + initial_uid), "recovering the same sword does not light either badge")

	var leather: String = str(record(LEATHER).name)
	world._warehouse_transfer(leather, 1, "deposit", physical_id(world,LEATHER))
	await process_frame
	await process_frame
	check(quantity(world,leather) == 1 and not bag.new_items_pending, "an actual warehouse deposit keeps the badge clear")
	var stored_uid: String = ""
	for uid: String in world.warehouse.instances:
		if world.warehouse.instances[uid].get("name") == leather:
			stored_uid = uid
			break
	if not check(not stored_uid.is_empty(), "the exact partial stack is stored in the warehouse"):
		return
	world._warehouse_transfer(leather, 1, "withdraw", stored_uid)
	await process_frame
	await process_frame
	check(quantity(world,leather) == 2 and not bag.new_items_pending, "withdrawing existing stock does not create a badge")

	check(world._save_game(true) == OK, "save the accepted floor and warehouse transactions")
	world._load_game(true)
	await process_frame
	await process_frame
	check(quantity(world,acquired_name) == 2 and not bag.new_items_pending, "reload retains both swords without repeating the badge")
