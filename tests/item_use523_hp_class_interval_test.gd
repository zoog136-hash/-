extends "res://tests/item_use523_ui_grant_matrix_test.gd"
## 보관용 회복 영약 (2026-12-01, store488): original fixed HP potions with a
## ClassUsageInterval row (마녀의 삼계탕, 송편, 생명의 물, 쿠작·슬라임의 영약)
## were refused as storage stacks. They now heal the original HPRestoration and
## wait their original interval (TWILIGHT 근사: kept per ItemClass).
## Runtime (pack + --runtime): the catalog grant button, two real touches on
## the original bag slot, then the quick slot.
## Those five carry the "(이벤트)" label the user retired
## (item_label_exclusions523, base list retired_enhancement_items523): they are
## checked as refused, and their original rows still give the heal and interval.
## 쿠작의 영약 (각인) #263901 is the only ClassUsageInterval HP potion left, so it
## is the one drunk; its wait also refuses an early second dose.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const ITEM_USE = preload("res://scripts/loot/patch523_item_use.gd")
## ItemClassID: [HPRestoration, ClassUsageInterval seconds].
const CONNECTED := {263901:[6000, 900]}
const REMOVED := {192292:[1000, 10], 194673:[3000, 10], 196433:[1000, 10], 234884:[3000, 1800], 305238:[3000, 1800]}

func interval_rules() -> void:
	var text: String = FileAccess.get_file_as_string("res://scripts/loot/patch523_monster_drops.gd")
	check(text.contains('allowed["ClassUsageInterval"]="Seconds"\n'), "every fixed HP potion may carry one ClassUsageInterval")
	check(text.contains('metadata["source_reuse_delay_seconds"]=int(bonus.Value)'), "the original interval becomes the reuse wait")
	check(text.contains('if manual_elixir and bonus.get("Value")!=900:return {"ok":false}'), "the manual elixir keeps its exact 900-second check")

func original_record(id: int) -> Dictionary:
	return DROPS.variant_item(DROPS.definition_id(str(id)).get("native_record", {}), 1)

## A removed item: its original label names the reason, the catalog has no row
## for the grant button, no supplier issues it and a held copy is not used.
func check_removed(id: int) -> void:
	reset()
	var row: Dictionary = SOURCE.row("ItemClass", id)
	var label: String = str(SOURCE.row("DescData_Korean", int(row.get("IdentifiedDescID", 0))).get("Description", "")).strip_edges()
	var event: bool = RETIRED.DISPLAY_IDS.item(id) and label.ends_with("(이벤트)")
	var deleted: bool = RETIRED.removed(id) and str(row.get("Name", "")).contains("삭제")
	check(event or deleted, "#%d the original label names the removal: %s" % [id, label])
	check(w._catalog_item_from_source_id("m523:item:%d" % id).is_empty(), "#%d has no catalog row to grant" % id)
	var staged: Dictionary = SUPPLY.stage(w, [{"item_class_id":id,"amount":2,"bless_raw":1,"enchant":0}], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	check(not staged.get("ok", true) and staged.get("error") == RETIRED.REASON and w.inventory.is_empty(), "#%d no supplier issues it: %s" % [id, staged.get("error", "")])
	check(ITEM_USE.eligibility(w, original_record(id)) == RETIRED.REASON, "#%d a held copy is not used" % id)

func interval_runtime() -> void:
	snapshot_user("user://")
	root.size = Vector2i(2048, 919)
	w = load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer = -100000
	if not check(QA.enter_game(w, "기사"), "actual Main map entry"): return
	hud = w.hud; bag = hud.lineage_inventory_ui
	w.field_population.set_process(false); w.player.set_physics_process(false)
	w._clear_monsters(); w._clear_drops()
	w.level = 85; w.gold = 100000000
	base = {"consumable":w.consumable_service.export_state().duplicate(true),"cards":w.card_draw_fusion.export_state().duplicate(true),"growth":w.growth.state.duplicate(true)}
	await frames(20)
	if not check(is_instance_valid(hud.get("original_main_ui_controller")) and await open_bag(), "the original bag opens"): return
	var table: Dictionary = {}
	for id: int in CONNECTED:
		reset()
		var name: String = grant_button(id, 2)
		if not check(not name.is_empty() and int(w.inventory.get(name, 0)) == 2, "#%d grant button puts two in the bag" % id): continue
		var record: Dictionary = w.item_instances.get(reference(name).get_slice("@@@", 1), {}).get("record", {})
		var meta: Dictionary = STACK.profile(record).get("metadata", {})
		check(STACK.profile(record).get("kind") == "hp" and int(meta.get("source_reuse_delay_seconds", 0)) == int(CONNECTED[id][1]), "#%d original HP rule and interval: %s" % [id, meta])
		w.max_hp = 9000; w.hp = 1
		check(w._effective_max_hp() > int(CONNECTED[id][0]), "#%d the whole heal fits below max HP" % id)
		var used: Dictionary = await use_from_bag(name)
		var healed: int = w.hp - 1
		var bag_ok: bool = check(used.get("marker") == "사용" and used.get("used") == 1 and healed == mini(int(CONNECTED[id][0]), w._effective_max_hp() - 1) \
			and float(w.item_use_cooldowns.get("m523:item:%d" % id, 0.0)) == float(CONNECTED[id][1]), "#%d bag touch twice heals the original amount and waits: %s" % [id, used])
		w.hp = 1
		w._on_inventory_item_activated(name)
		check(w.hp == 1 and int(w.inventory.get(name, 0)) == 1, "#%d an early second dose is refused and kept: %s" % [id, hud.message_label.text])
		w.hp = 1
		var quick: Dictionary = await use_from_quick(name)
		var quick_ok: bool = check(quick.get("used") == 1 and w.hp > 1 and int(w.inventory.get(name, 0)) == 0, "#%d quick slot uses the second unit: %s" % [id, quick])
		table[str(id)] = {"bag":bag_ok, "quick":quick_ok, "healed":healed}
	for id: int in REMOVED:
		check_removed(id)
		var rule: Dictionary = STACK.profile(original_record(id))
		check(rule.get("kind") == "hp" and int(rule.get("metadata", {}).get("source_reuse_delay_seconds", 0)) == int(REMOVED[id][1]) \
			and int(DROPS.definition_id(str(id)).get("native_record", {}).get("heal_spec", {}).get("HPRestoration", 0)) == int(REMOVED[id][0]), "#%d the original heal and interval are still read: %s" % [id, rule])
	check(table.size() == CONNECTED.size(), "every available interval potion was drunk: %d" % table.size())
	evidence["cases"] = table
	reset()
	w.queue_free()
	await frames(4)
	restore_user("user://")

func run() -> void:
	interval_rules()
	if not SOURCE.not_installed() and "--runtime" in OS.get_cmdline_user_args(): await interval_runtime()
	print("ITEM_USE523_HP_CLASS_INTERVAL_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed() and "--runtime" in OS.get_cmdline_user_args(), "original HP potion class intervals on actual Main", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)
