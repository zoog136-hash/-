extends "res://tests/item_use523_ui_grant_matrix_test.gd"
## 보관용 경험치 물약 (2026-12-01, store488): original Potion rows whose only
## effect is one ItemBonus Experience were refused as storage stacks. They now
## grant that original EXP through the shared exact-experience owner.
## Runtime (pack + --runtime): the catalog grant button, two real touches on
## the original bag slot, then the quick slot, as the player does. A row whose
## own name/story names another EXP amount stays a storage stack.
## #187172, #266968 ("(이벤트)" label, item_label_exclusions523) and #187412,
## #200002 ("(YY/MM/DD 삭제)" name, removed_items523, user decision 2026-12-08)
## are removed items: they are checked as refused, and their original rows still
## give the stored rule. The same doses still in the game are used instead:
## #216103 (356454638, Lv.70), #181273 (Lv.45) and #328188 (Lv.40), each at its
## own lowest level.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const ITEM_USE = preload("res://scripts/loot/patch523_item_use.gd")
## ItemClassID: original Experience value (ItemBonus).
const CONNECTED := {171184:300000000, 216103:356454638, 181273:2000000, 328188:4000000}
const LOWEST_LEVEL := {216103:70, 181273:45, 328188:40}
## ItemClassID: [original Experience value, LevelLimitMin].
const REMOVED := {187172:[175000, 45], 187412:[356454638, 70], 200002:[356454638, 70], 266968:[6000000, 60]}
## 경험의 열매 (4위): story 1,000,000 vs value 500000; 아인하사드의 축복 (EXP 10만).
const CONTRADICTED := [170214, 3062]

func stored_rules() -> void:
	var text: String = FileAccess.get_file_as_string("res://scripts/loot/current523_native_stack.gd")
	check(text.contains("return stored_experience_rule(record,definition)"), "unlisted Experience potions reach the stored-experience rule")
	check(text.contains("if text.contains(\"EXP\") and digits and not text.replace(\",\",\"\").contains(str(amount)):return {}"), "a contradicting EXP amount in the text keeps the item stored")
	check(STACK.stored_experience_rule({}, {}).is_empty(), "an empty record has no rule")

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

func level_for(id: int) -> int:
	return int(LOWEST_LEVEL.get(id, 85))

func stored_runtime() -> void:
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
		w.level = level_for(id); w.experience = 0
		var name: String = grant_button(id, 2)
		if not check(not name.is_empty() and int(w.inventory.get(name, 0)) == 2, "#%d grant button puts two in the bag" % id): continue
		var uid: String = reference(name).get_slice("@@@", 1)
		var rule: Dictionary = STACK.profile(w.item_instances.get(uid, {}).get("record", {}))
		check(rule.get("kind") == "exact_experience" and rule.get("spec", {}).get("source_exp") == CONNECTED[id], "#%d original Experience value: %s" % [id, rule])
		var gained: int = EFFECTS.twilight_experience(int(CONNECTED[id]))
		var before: Array = [w.level, w.experience]
		var used: Dictionary = await use_from_bag(name)
		var grew: bool = w.level > int(before[0]) or w.experience == int(before[1]) + gained
		var bag_ok: bool = check(used.get("marker") == "사용" and used.get("used") == 1 and grew and str(used.get("message", "")).begins_with("경험치 +%d" % gained),
			"#%d bag touch twice grants EXP once: %s" % [id, used])
		w.item_use_cooldowns = {}
		before = [w.level, w.experience]
		var quick: Dictionary = await use_from_quick(name)
		var quick_ok: bool = check(quick.get("used") == 1 and (w.level > int(before[0]) or w.experience == int(before[1]) + gained) and int(w.inventory.get(name, 0)) == 0,
			"#%d quick slot uses the second unit: %s" % [id, quick])
		table[str(id)] = {"bag":bag_ok, "quick":quick_ok, "exp":gained}
	for id: int in CONTRADICTED:
		reset()
		var name: String = grant_button(id, 1)
		if not check(not name.is_empty(), "#%d is still issued" % id): continue
		var record: Dictionary = w.item_instances.get(reference(name).get_slice("@@@", 1), {}).get("record", {})
		var before_exp: Array = [w.level, w.experience]
		var kept: Dictionary = await use_from_bag(name)
		table[str(id)] = {"kept":check(STACK.profile(record).is_empty() and STACK.supply_profile(record).get("kind") == "storage" and kept.get("used") == 0 \
			and [w.level, w.experience] == before_exp and not str(kept.get("message", "")).is_empty(), "#%d contradicting EXP text stays a storage stack: %s" % [id, kept])}
	for id: int in REMOVED:
		check_removed(id)
		var rule: Dictionary = STACK.stored_experience_rule(original_record(id), DROPS.item_definition(original_record(id)))
		check(rule.get("source_exp") == REMOVED[id][0] and rule.get("minimum_level") == REMOVED[id][1], "#%d the stored rule still reads its original EXP and level: %s" % [id, rule])
	# One level below LevelLimitMin the original level gate refuses and keeps it.
	for id: int in LOWEST_LEVEL:
		reset()
		w.level = level_for(id) - 1; w.experience = 0
		var gated: String = grant_button(id, 1)
		var low: Dictionary = await use_from_bag(gated)
		table["%d_low" % id] = check(low.get("used") == 0 and w.experience == 0 and w.level == level_for(id) - 1 and int(w.inventory.get(gated, 0)) == 1, "#%d LevelLimitMin %d refuses one level below: %s" % [id, level_for(id), low])
	evidence["cases"] = table
	reset()
	w.queue_free()
	await frames(4)
	restore_user("user://")

func run() -> void:
	stored_rules()
	if not SOURCE.not_installed() and "--runtime" in OS.get_cmdline_user_args(): await stored_runtime()
	print("ITEM_USE523_STORED_EXPERIENCE_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed() and "--runtime" in OS.get_cmdline_user_args(), "stored experience items on actual Main", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)
