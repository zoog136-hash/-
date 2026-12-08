extends "res://tests/item_use523_ui_grant_matrix_test.gd"
## 보관용 경험치 물약 (2026-12-01, store488): original Potion rows whose only
## effect is one ItemBonus Experience were refused as storage stacks. They now
## grant that original EXP through the shared exact-experience owner.
## Runtime (pack + --runtime): the catalog grant button, two real touches on
## the original bag slot, then the quick slot, as the player does. A row whose
## own name/story names another EXP amount stays a storage stack.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
## ItemClassID: original Experience value (ItemBonus).
const CONNECTED := {171184:300000000, 187172:175000, 187412:356454638, 200002:356454638, 266968:6000000}
## 경험의 열매 (4위): story 1,000,000 vs value 500000; 아인하사드의 축복 (EXP 10만).
const CONTRADICTED := [170214, 3062]

func stored_rules() -> void:
	var text: String = FileAccess.get_file_as_string("res://scripts/loot/current523_native_stack.gd")
	check(text.contains("return stored_experience_rule(record,definition)"), "unlisted Experience potions reach the stored-experience rule")
	check(text.contains("if text.contains(\"EXP\") and digits and not text.replace(\",\",\"\").contains(str(amount)):return {}"), "a contradicting EXP amount in the text keeps the item stored")
	check(STACK.stored_experience_rule({}, {}).is_empty(), "an empty record has no rule")

func level_for(id: int) -> int:
	return 85 if id != 187172 else 60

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
	# Below LevelLimitMin (60) the original level gate refuses and keeps it.
	reset()
	w.level = 59; w.experience = 0
	var gated: String = grant_button(266968, 1)
	var low: Dictionary = await use_from_bag(gated)
	table["266968_lv59"] = check(low.get("used") == 0 and w.experience == 0 and w.level == 59, "LevelLimitMin 60 refuses Lv.59: %s" % low)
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
