extends "res://tests/item_use523_ui_grant_matrix_test.gd"
## 보관용 회복 영약 (2026-12-01, store488): original fixed HP potions with a
## ClassUsageInterval row (마녀의 삼계탕, 송편, 생명의 물, 쿠작·슬라임의 영약)
## were refused as storage stacks. They now heal the original HPRestoration and
## wait their original interval (TWILIGHT 근사: kept per ItemClass).
## Runtime (pack + --runtime): the catalog grant button, two real touches on
## the original bag slot, then the quick slot.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
## ItemClassID: [HPRestoration, ClassUsageInterval seconds].
const CONNECTED := {192292:[1000, 10], 194673:[3000, 10], 196433:[1000, 10], 234884:[3000, 1800], 305238:[3000, 1800]}

func interval_rules() -> void:
	var text: String = FileAccess.get_file_as_string("res://scripts/loot/patch523_monster_drops.gd")
	check(text.contains('allowed["ClassUsageInterval"]="Seconds"\n'), "every fixed HP potion may carry one ClassUsageInterval")
	check(text.contains('metadata["source_reuse_delay_seconds"]=int(bonus.Value)'), "the original interval becomes the reuse wait")
	check(text.contains('if manual_elixir and bonus.get("Value")!=900:return {"ok":false}'), "the manual elixir keeps its exact 900-second check")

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
		w.hp = 1
		var used: Dictionary = await use_from_bag(name)
		var healed: int = w.hp - 1
		var bag_ok: bool = check(used.get("marker") == "사용" and used.get("used") == 1 and healed == mini(int(CONNECTED[id][0]), w._effective_max_hp() - 1) \
			and float(w.item_use_cooldowns.get("m523:item:%d" % id, 0.0)) == float(CONNECTED[id][1]), "#%d bag touch twice heals the original amount and waits: %s" % [id, used])
		w.hp = 1
		var quick: Dictionary = await use_from_quick(name)
		var quick_ok: bool = check(quick.get("used") == 1 and w.hp > 1 and int(w.inventory.get(name, 0)) == 0, "#%d quick slot uses the second unit: %s" % [id, quick])
		table[str(id)] = {"bag":bag_ok, "quick":quick_ok, "healed":healed}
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
