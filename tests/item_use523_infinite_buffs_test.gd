extends "res://tests/item_use523_ui_grant_matrix_test.gd"
## 무한 사용 버프 (2026-12-01, store488): original timed-buff items whose only
## blocking reason was InfiniteAmount 1 were refused as storage stacks. They now
## take the native InfiniteAmount route (quest_reusable523.infinite_timed_buff):
## the original buff applies and the item stays in the bag.
## Runtime (pack + --runtime): the catalog grant button, two real touches on
## the original bag slot, then the quick slot.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
## ItemClassID: original BuffClassID.
const CONNECTED := {227778:71138, 282793:78583, 295524:80852, 299473:296, 328783:11111, 350483:237}

func infinite_rules() -> void:
	check(REUSABLE.infinite_timed_buff({}) == false, "an empty record is not an InfiniteAmount buff")
	check(REUSABLE.infinite_timed_buff({"source_item_class_id":196194}) == false, "the listed native buffs keep their own entry")
	var text: String = FileAccess.get_file_as_string("res://scripts/loot/current523_native_stack.gd")
	check(text.contains("REUSABLE.NATIVE_TIMED_BUFFS.has(item_id) or REUSABLE.infinite_timed_buff(record)"), "the native stack reads the shared InfiniteAmount rule")

func buff_of(id: int) -> Dictionary:
	for key: Variant in w.active_item_buffs:
		var value: Variant = w.active_item_buffs[key]
		if value is Dictionary and int(value.get("source_item_class_id", 0)) == id: return value
	return {}

func infinite_runtime() -> void:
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
		var name: String = grant_button(id, 1)
		if not check(not name.is_empty() and int(w.inventory.get(name, 0)) == 1, "#%d grant button puts it in the bag" % id): continue
		var uid: String = reference(name).get_slice("@@@", 1)
		var rule: Dictionary = STACK.profile(w.item_instances.get(uid, {}).get("record", {}))
		check(rule.get("kind") == "buff" and rule.get("reusable", false) and int(rule.get("spec", {}).get("buff_class_id", 0)) == int(CONNECTED[id]), "#%d reusable original buff %d: %s" % [id, CONNECTED[id], rule.get("kind")])
		var used: Dictionary = await use_from_bag(name)
		var applied: Dictionary = buff_of(id)
		var bag_ok: bool = check(used.get("marker") == "사용" and used.get("used") == 0 and int(w.inventory.get(name, 0)) == 1 \
			and int(applied.get("source_buff_class", {}).get("ID", 0)) == int(CONNECTED[id]) and float(applied.get("duration", 0)) > 0.0,
			"#%d bag touch twice applies the original buff and keeps the item: %s" % [id, used])
		w.active_item_buffs = {}; w._invalidate_equipment_static(); w._refresh_speed_modifiers()
		var quick: Dictionary = await use_from_quick(name)
		var quick_ok: bool = check(quick.get("used") == 0 and int(w.inventory.get(name, 0)) == 1 and not buff_of(id).is_empty(),
			"#%d quick slot applies it again: %s" % [id, quick])
		table[str(id)] = {"bag":bag_ok, "quick":quick_ok, "duration":applied.get("duration", 0)}
	evidence["cases"] = table
	reset()
	w.queue_free()
	await frames(4)
	restore_user("user://")

func run() -> void:
	infinite_rules()
	if not SOURCE.not_installed() and "--runtime" in OS.get_cmdline_user_args(): await infinite_runtime()
	print("ITEM_USE523_INFINITE_BUFFS_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed() and "--runtime" in OS.get_cmdline_user_args(), "original infinite buff items on actual Main", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)
