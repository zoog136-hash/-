extends SceneTree
## Floor drop and pickup frames with a full bag (~900 physical items). Actual
## Main; the bag is filled with numbered test-only fixture records
## (tests/support/original_item_fixture.gd): catalog_v19 and game_db_v17 were
## deleted 2026-12-09 and the measured walk does not depend on item contents.
## The original SP2 floor body is not measured here (phone FRAME_HITCH detail
## drop.ground_* attributes it).
## - A pickup's HUD refresh walks only the picked names' physical items
##   (item.sync_by_name), never the whole bag, with the same result as the
##   full walk for every kind of bag/physical change.
## - The first floor drop no longer loads older-pack art that is never drawn.
## - The drop/pickup detail stages are recorded for the phone perf log.
##   godot --headless --path <repo> --script res://tests/ground_drop_frame_budget_test.gd
const QA = preload("res://tests/qa_class_selection.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const RESOLVER = preload("res://scripts/ui/item_visual_resolver.gd")
const FIXTURE = preload("res://tests/support/original_item_fixture.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("GROUND_DROP_FRAME_BUDGET_FAIL ", label)

func _initialize() -> void: run.call_deferred()

func median(values: Array) -> float:
	if values.is_empty(): return 0.0
	var sorted: Array = values.duplicate()
	sorted.sort()
	return float(sorted[sorted.size() / 2])

func state(w: Node) -> Array:
	return [w.inventory.duplicate(true), w.item_instances.duplicate(true), w.next_item_instance_id, w.patch523_owner_state_problem]

func adopt(w: Node, saved: Array) -> void:
	w.inventory = saved[0].duplicate(true)
	w.item_instances = saved[1].duplicate(true)
	w.next_item_instance_id = saved[2]
	w.patch523_owner_state_problem = saved[3]

## Sync the current (changed) state by name, then the same input with the full
## walk; both must leave the same bag, physical table, next ID and problem.
func compare(w: Node, label: String, by_name_expected: bool) -> void:
	var input: Array = state(w)
	HITCH._counters.clear()
	w._sync_item_instances()
	var by_name: Array = state(w)
	var used: bool = int(HITCH._counters.get("item.sync_by_name", 0)) == 1
	check(used == by_name_expected, "%s: by-name walk used=%s" % [label, used])
	adopt(w, input)
	w._instance_sync_based = false
	w._instance_sync_key = 0
	w._sync_item_instances()
	check(by_name == state(w), label + ": by-name walk equals the full walk")
	check(w._instance_sync_key == w._instance_sync_signature(), label + ": sync key records the state it left")

func run() -> void:
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer = -100000
	check(QA.enter_game(w), "actual Main entry")
	await process_frame
	w.field_population.set_process(false); w.player.set_physics_process(false); w.player.auto_enabled = false
	w._clear_monsters(); w._clear_drops()
	w.field_map = null; w.astar = AStarGrid2D.new(); w.astar.region = Rect2i(-40, -40, 80, 80); w.astar.update()
	w.player.global_position = Vector2.ZERO
	var names: Array = FIXTURE.install_bulk(w, "sword", 900)
	names.append_array(FIXTURE.install_bulk(w, "potion", 60))
	check(names.size() > 200, "fixture bag names available: %d" % names.size())
	var physical_names: Array = []
	var plain_names: Array = []
	for index: int in names.size():
		var name_value: String = names[index]
		if w._needs_physical_item(w._find_catalog_item_record(name_value)): physical_names.append(name_value)
		else: plain_names.append(name_value)
	check(physical_names.size() > 20 and plain_names.size() > 2, "fixture has physical and plain names")

	# 1. The first floor drop of a session (cold): older-pack art is not loaded
	# only to be discarded (was ~66 ms of the drop frame on PC).
	var legacy_name: String = physical_names[0]
	var legacy: Dictionary = w._find_catalog_item_record(legacy_name)
	check(RESOLVER.describe_source523(legacy, legacy_name) == {} and RESOLVER.texture(legacy, legacy_name, {}, true) == null, "a non-original item has no floor or fallback picture")
	HITCH._details.clear()
	var started: int = Time.get_ticks_usec()
	var first: Button = w._spawn_ground_drop(legacy_name, Vector2(-200, -200))
	evidence["first_drop_usec"] = Time.get_ticks_usec() - started
	check(is_instance_valid(first), "first drop spawned")
	check(int(evidence.first_drop_usec) < 30000, "first floor drop under 30 ms on PC: %d us" % int(evidence.first_drop_usec))
	for stage: String in ["drop.position", "drop.stage", "drop.commit", "drop.view", "drop.visual_request", "drop.view_configure", "drop.view_attach", "drop.audio"]:
		check(HITCH._details.has(stage), "drop detail stage recorded: " + stage)
	w._clear_drops()

	# 2. A full bag: every catalog name, ~900 physical items.
	for index: int in names.size(): w.inventory[names[index]] = 1 + index % 3
	w._sync_item_instances()
	check(w.item_instances.size() > 600, "populated physical table: %d" % w.item_instances.size())
	w._refresh_inventory_hud(true)
	await process_frame

	# 3. By-name walk equals the full walk for each kind of change.
	var a: String = physical_names[3]; var b: String = physical_names[4]; var c: String = physical_names[5]
	w.inventory[a] = int(w.inventory[a]) + 2
	compare(w, "count up", true)
	w.inventory[b] = 0
	compare(w, "count to zero", true)
	w.inventory.erase(c)
	compare(w, "name removed", true)
	w.inventory[c] = 2
	compare(w, "name added", true)
	w.item_instances["9900001"] = {"name":"진단용 바닥 시험 물품", "level":0, "element":"", "element_level":0}
	compare(w, "orphan physical item", true)
	for uid: Variant in w.item_instances:
		if str(w.item_instances[uid].get("name", "")) == a:
			w.item_instances[uid]["level"] = 3
			break
	compare(w, "physical row edit", true)
	w.inventory[plain_names[0]] = int(w.inventory.get(plain_names[0], 0)) + 5
	w.inventory[physical_names[6]] = int(w.inventory[physical_names[6]]) + 1
	w.inventory.erase(physical_names[7])
	compare(w, "several names", true)
	for index: int in range(40): w.inventory[physical_names[8 + index]] = int(w.inventory[physical_names[8 + index]]) + 1
	compare(w, "many names use the full walk", false)
	w.enhancement_levels["진단용 레거시 강화"] = 1
	w.inventory[a] = int(w.inventory[a]) + 1
	compare(w, "other walk input uses the full walk", false)
	w.enhancement_levels.erase("진단용 레거시 강화")
	w._sync_item_instances()

	# 4. Full walk cost on this machine, for the relative budget below.
	var full_usec: Array = []
	for round: int in 5:
		w.inventory[a] = int(w.inventory[a]) + 1
		w._instance_sync_based = false
		started = Time.get_ticks_usec()
		w._sync_item_instances()
		full_usec.append(Time.get_ticks_usec() - started)
	w._refresh_inventory_hud(true)
	await process_frame

	# 5. Kill-style drops and pickups (physical and plain items).
	var drops: Array = []
	var spawn_usec: Array = []
	for index: int in 16:
		var name_value: String = physical_names[20 + index] if index % 2 == 0 else plain_names[index % plain_names.size()]
		started = Time.get_ticks_usec()
		var view: Button = w._spawn_ground_drop(name_value, Vector2(float(index % 4) * 40.0, float(index / 4) * 40.0), 1, "budget")
		spawn_usec.append(Time.get_ticks_usec() - started)
		check(is_instance_valid(view), "drop spawned: " + name_value)
		if is_instance_valid(view):
			view.set("visible_since", Time.get_ticks_msec() - 2000)
			drops.append(view)
	await process_frame
	var pickup_usec: Array = []
	var flush_sync_usec: Array = []
	var flush_usec: Array = []
	var full_walks: int = 0
	var by_name_walks: int = 0
	var stages: Dictionary = {}
	for view: Button in drops:
		var name_value: String = str(view.get_meta("item_name"))
		var before: int = int(w.inventory.get(name_value, 0))
		w.player.global_position = view.get_meta("world_position")
		HITCH._details.clear(); HITCH._counters.clear()
		started = Time.get_ticks_usec()
		check(w._collect_ground_drop(view), "pickup: " + name_value)
		pickup_usec.append(Time.get_ticks_usec() - started)
		for key: String in HITCH._details: stages[key] = true
		check(int(w.inventory.get(name_value, 0)) == before + 1, "picked item counted: " + name_value)
		HITCH._details.clear()
		started = Time.get_ticks_usec()
		w._flush_inventory_hud()
		flush_usec.append(Time.get_ticks_usec() - started)
		flush_sync_usec.append(int(HITCH._details.get("loot.hud_sync", [0])[0]))
		for key: String in HITCH._details: stages[key] = true
		full_walks += int(HITCH._counters.get("item.sync_full", 0))
		by_name_walks += int(HITCH._counters.get("item.sync_by_name", 0))
		await process_frame
	check(full_walks == 0, "no pickup HUD refresh walks the whole bag (%d full walks)" % full_walks)
	check(by_name_walks == drops.size(), "every pickup walks only its own names (%d/%d)" % [by_name_walks, drops.size()])
	for stage: String in ["loot.pickup", "loot.pickup_acquire", "loot.pickup_grant", "loot.pickup_records", "loot.pickup_log", "loot.hud_sync", "loot.hud_quickslots"]:
		check(stages.has(stage), "pickup detail stage recorded: " + stage)
	# The state the by-name pickups left is the full walk's fixed point.
	var after: Array = state(w)
	w._instance_sync_based = false
	w._instance_sync_key = 0
	w._sync_item_instances()
	check(after == state(w), "pickups leave the same physical table as a full walk")
	evidence["full_walk_median_usec"] = median(full_usec)
	evidence["pickup_hud_sync_median_usec"] = median(flush_sync_usec)
	evidence["pickup_hud_flush_median_usec"] = median(flush_usec)
	evidence["pickup_median_usec"] = median(pickup_usec)
	evidence["drop_median_usec"] = median(spawn_usec)
	evidence["physical_items"] = w.item_instances.size()
	evidence["bag_names"] = w.inventory.size()
	check(median(flush_sync_usec) <= median(full_usec) * 0.6, "pickup HUD sync at most 60%% of a full walk: %d vs %d us" % [median(flush_sync_usec), median(full_usec)])
	check(median(spawn_usec) < 8000.0, "warm floor drop under 8 ms on PC: %d us" % median(spawn_usec))
	check(median(pickup_usec) < 8000.0, "pickup frame under 8 ms on PC: %d us" % median(pickup_usec))
	w.queue_free()
	await process_frame
	print("GROUND_DROP_FRAME_BUDGET_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence, "scope":"Linux headless actual Main, test-only fixture floor items; not Android or SP2 floor bodies"}))
	quit(0 if failures.is_empty() else 1)
