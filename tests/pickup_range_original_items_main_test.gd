extends "res://tests/hud_pickup_nearby_test.gd"
## 뇌신's 마그네틱 핸드 widens the pickup distance (60 -> 130 px). Every pickup
## must use that one distance: original drops and stacks put down by the player
## were checked against a fixed 60 px, so a drop between 60 and 130 px was
## refused, and AUTO, standing in its wider range, never walked closer.
## Actual Main, real floor records and pickup handlers on a small open grid.
const SOURCE_ITEMS = preload("res://scripts/loot/patch523_item_inventory.gd")
const SKILL := "마그네틱 핸드"
const NEAR: float = 100.0 # between the two ranges
var origin: Vector2

func run() -> void:
	snapshot_user("user://")
	root.size = Vector2i(2000, 897)
	var world: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	await frames(10)
	var ran: bool = false
	if check(QA.enter_game(world, "뇌신"), "real Main entry"):
		await QA.wait_for_aden_source(self, world)
		if world.current523_aden_play_active: world.close_current523_aden_play(false)
		ran = _ranges(world)
	world.queue_free()
	await frames(4)
	restore_user("user://")
	print("PICKUP_RANGE_ORIGINAL_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "proven original drops and original stacks from the bag")))
	quit(0 if failures.is_empty() else 1)

func _id(view: Button) -> String:
	if not is_instance_valid(view): return ""
	view.set("visible_since", Time.get_ticks_msec() - 900)
	return str(view.get_meta("id"))

func _open_grid(world: TwilightWorld) -> void:
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world._clear_monsters()
	world._clear_drops()
	world.field_map = null
	world.astar = AStarGrid2D.new()
	world.astar.region = Rect2i(0, 0, 16, 16)
	world.astar.cell_size = Vector2.ONE * world.tile_size
	world.astar.update()
	world.ground_loot.activate("m523_land_918274")
	origin = world._cell_to_world(Vector2i(7, 7))
	world.player.global_position = origin
	world.player.movement_locked = false

## One drop at `distance`, taken by the pickup button or by AUTO standing still.
func _take(world: TwilightWorld, entry: Dictionary, distance: float, automatic: bool) -> bool:
	var loot: TwilightLootPickupController = world.loot_pickup
	loot.map_changed()
	world._clear_drops()
	world.player.global_position = origin
	world.player.clear_click_path()
	world.player.auto_enabled = automatic
	var id: String = _id(world._spawn_ground_drop(str(entry.item_name), origin + Vector2(distance, 0), 1, "", entry.metadata))
	if not check(not id.is_empty(), "drop placed"): return false
	var had: int = int(world.inventory.get(entry.item_name, 0))
	if automatic:
		loot.tick(0.3)
		loot.run_auto()
	else: loot.request_nearby()
	var gone: bool = not world.ground_loot.records.has(id)
	check(gone == (int(world.inventory.get(entry.item_name, 0)) == had + 1), "the drop leaves the floor exactly when the bag gains it")
	loot.cancel()
	world.player.auto_enabled = false
	return gone

func _ranges(world: TwilightWorld) -> bool:
	_open_grid(world)
	var original: bool = not DEF.not_installed()
	var entry: Dictionary = {}
	if original:
		for id: int in FLOOR_CANDIDATES:
			entry = proven_entry(id)
			if not entry.is_empty(): break
		if not check(not entry.is_empty(), "the original pack proves a drop"): return true
		entry["metadata"] = D.ground_metadata(entry)
	else: entry = {"item_name":"pickup range", "metadata":{"item_record":{"name":"pickup range", "grade":"일반", "slot":"material"}}}
	check(is_equal_approx(world._ground_pickup_radius(), 60.0), "60 px without the skill")
	for automatic: bool in [false, true]: check(not _take(world, entry, NEAR, automatic), "without the skill a drop at 100 px is not taken from here (AUTO %s)" % automatic)
	var catalog: Object = world.original_skills.catalog
	var skill: Dictionary = catalog.record_for(SKILL)
	if not check(not skill.is_empty(), "the skill has a record"): return original
	catalog.learned[str(skill.id)] = 1
	catalog.revision += 1
	world._rebuild_skill_record_index()
	var radius: float = world._ground_pickup_radius()
	evidence["radius"] = radius
	if not check(radius > NEAR, "the skill widens the range (%.0f px)" % radius): return original
	for automatic: bool in [false, true]:
		var taken: bool = _take(world, entry, NEAR, automatic)
		evidence["auto" if automatic else "button"] = {"taken":taken, "message":str(world.hud.message_label.text)}
		check(taken, "with the skill the drop at 100 px is taken from here (AUTO %s): %s" % [automatic, str(world.hud.message_label.text)])
		check(not _take(world, entry, radius + 10.0, automatic), "beyond the range nothing is taken from here (AUTO %s)" % automatic)
	# The source acquisition's own distance check, without a proven drop.
	world.loot_pickup.map_changed()
	world._clear_drops()
	var native: Dictionary = {"name":"range probe", "grade":"일반", "slot":"material", "source_m_native_item":true, "source_snapshot":"patch523", "source_m_item_id":-1}
	for row: Array in [[NEAR, false], [radius + 10.0, true]]:
		var view: Button = world.ground_loot.spawn("range probe", origin + Vector2(row[0], 0), 1, "", {"item_record":native})
		if not check(not _id(view).is_empty(), "probe placed"): continue
		var answer: Dictionary = world.source_ground_acquisitions.collect(world, view, world.ground_loot.records[_id(view)])
		check(answer.get("ok") == false and str(answer.get("reason")).contains("거리") == row[1], "source acquisition at %.0f px: %s" % [row[0], str(answer.get("reason"))])
	world._clear_drops()
	if original: _own_stack(world)
	return original

## An original stack the player put down goes through its own pickup.
func _own_stack(world: TwilightWorld) -> void:
	var award: Dictionary = SOURCE_ITEMS.stage(world, [{"item_class_id":137, "amount":1, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not check(award.get("ok", false), "an original item can be granted"): return
	var uid: String = ""
	for id: String in award.overrides.item_instances:
		if not world.item_instances.has(id): uid = id; break
	if not check(not uid.is_empty(), "the grant has a new physical item"): return
	world.inventory = award.overrides.inventory
	world.item_instances = award.overrides.item_instances
	var item_name: String = str(world.item_instances[uid].name)
	world.player.global_position = origin
	if not check(world._drop_inventory_reference(item_name + "@@@" + uid, origin) and world.ground_loot.records.size() == 1, "the bag puts it on the floor"): return
	var id: String = world.ground_loot.records.keys()[0]
	var at: Vector2 = world.loot_pickup._destination(id)
	for row: Array in [[world._ground_pickup_radius() + 10.0, false], [NEAR, true]]:
		_id(world.ground_loot.views[id])
		world.player.global_position = at - Vector2(row[0], 0)
		var taken: bool = world._collect_ground_drop(world.ground_loot.views[id])
		check(taken == row[1] and world.item_instances.has(uid) == row[1], "own stack at %.0f px: %s" % [row[0], str(world.hud.message_label.text)])
	evidence["own_stack"] = world.item_instances.has(uid)
