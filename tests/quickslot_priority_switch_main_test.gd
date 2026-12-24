extends "res://tests/settings_quickpage_main_test.gd"
## 설정 > "퀵 슬롯 우선 순위 사용" (the original Option_Tab_Hunt Panel_7 and
## Option_Tab_Game Panel_Priority): stored by a touch, but AUTO never read it
## and always cast the first ready slot, while the untouched switch showed Off.
## Actual Main with the original pack, the switch by touch: untouched it reads
## On and nothing is stored by looking; On casts the first ready slot; Off
## casts the later slots too; potions and buff slots go on as they were.
const FIRST := "콜 라이트닝"
const LATER := "뱀파이어릭 터치"
const BUFF := "실드"
var evidence: Dictionary = {}

func run() -> void:
	if PRESENCE.definitions():
		PREFS._cache = {}
		PREFS._loaded = true
		root.size = Vector2i(2000, 897)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		hud = world.hud
		await frames(6)
		if check(QA.enter_game(world, "마법사"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.background_transactions_enabled = false
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			pack_ran = true
			await exercise()
		world.queue_free()
		await frames()
	print("QUICKSLOT_PRIORITY_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "AUTO slot order switch by touch")))
	quit(0 if failures.is_empty() else 1)

func stored() -> Variant:
	var file := ConfigFile.new()
	return file.get_value(PREFS.SECTION, PREFS.SLOT_ORDER_KEY, null) if file.load(PREFS.OPTION_PATH) == OK else null

func exercise() -> void:
	var before: Variant = stored()
	hud._navigate("settings")
	await frames(20)
	var window: Object = hud.original_main_ui_controller.feature_window("options")
	if not check(window != null and window.is_open(), "the original 설정 opens"): return
	for tab: String in ["game", "control", "game"]:
		window._tab_requested(tab)
		await frames(6)
		for control: Dictionary in window.controls(tab):
			if window._canonical(control.key) == PREFS.SLOT_ORDER_KEY:
				check(window.row_value(control.key, control.get("default", "")) == "on", "the untouched switch reads On on the %s page" % tab)
	check(not PREFS.has(PREFS.SLOT_ORDER_KEY) and stored() == before, "looking at the pages stores nothing")
	arrange()
	var plain: Array = range(world.quickslots.size())
	check(world._auto_quickslot_order() == plain, "untouched: slot order")
	var on: Dictionary = auto_casts(60)
	evidence["on"] = on
	check(int(on.get(FIRST, 0)) == 60 and not on.has(LATER), "On: the first ready slot is always the one: %s" % on)
	var buffs: int = buff_casts()
	var potions: String = JSON.stringify(world._auto_item_entries(world.get_consumable_auto_settings()))
	if not await press(window, "off"): return
	check(str(stored()) == "off" and not PREFS.quickslot_in_order(), "the touch stores Off")
	var orders: Dictionary = {}
	for i: int in 40:
		var order: Array = world._auto_quickslot_order()
		orders[str(order)] = true
		var sorted: Array = order.duplicate()
		sorted.sort()
		if sorted != plain: check(false, "every slot once per pass: %s" % [order])
	check(orders.size() > 10, "Off: a new order for each pass (%d of 40)" % orders.size())
	check(is_instance_valid(world.selected_monster), "the target on screen stays selected")
	var off: Dictionary = auto_casts(200)
	evidence["off"] = off
	check(int(off.get(FIRST, 0)) > 50 and int(off.get(LATER, 0)) > 50, "Off: the later slot is cast as well: %s" % off)
	check(buff_casts() == buffs and buffs == 1, "a buff slot is renewed the same way")
	check(JSON.stringify(world._auto_item_entries(world.get_consumable_auto_settings())) == potions, "potion and item slots keep their own order")
	PREFS.reload_saved()
	check(not PREFS.quickslot_in_order() and world._auto_quickslot_order().size() == plain.size(), "a new start keeps the stored Off")
	if not await press(window, "on"): return
	check(str(stored()) == "on" and world._auto_quickslot_order() == plain, "On again: slot order")

## Touches the switch on the 게임 page through its own button.
func press(window: Object, wanted: String) -> bool:
	window._tab_requested("game")
	await frames(20)
	var name: String = "Btn_Normal" if window.row_value(PREFS.SLOT_ORDER_KEY) == "on" else "Btn_Disabled"
	var located: Dictionary = window._locate(window._scene, window._out, "Option_Tab_Game/ListView/Panel_Priority/Btn_CheckBox/" + name)
	if not check(located.get("ok", false), "the switch button is drawn"): return false
	var area: Control = located.player.source_nodes[located.offset].get_meta("source_button")._input_area
	var at: Vector2 = area.get_global_transform_with_canvas() * (area.size * 0.5)
	await touch(at, at)
	return check(window.row_value(PREFS.SLOT_ORDER_KEY) == wanted, "a touch turns the switch " + wanted)

func arrange() -> void:
	world.level = 85
	var catalog = world.original_skills.catalog
	for name: String in [FIRST, LATER, BUFF]: catalog.learned[str(catalog.record_for(name).id)] = 1
	catalog.revision += 1
	world._rebuild_skill_record_index()
	world._invalidate_equipment_static()
	for i: int in world.quickslots.size(): world.quickslots[i] = {}
	for i: int in 3: world.quickslots[[0, 7, 9][i]] = {"kind":"skill", "id":str(catalog.record_for([FIRST, LATER, BUFF][i]).id), "auto":true}
	var ground: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(world, [Vector2(40, 0)])
	if ground.is_finite(): world.player.global_position = ground
	# As every jump of the game does. A camera still gliding here leaves the
	# target off screen, and off screen for 0.4 s it is let go.
	world.player.camera.reset_smoothing()
	world.player.camera.force_update_scroll()
	world._clear_monsters()
	var target = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"검증 대상", "lv":1, "hp":2000000000, "atk":0, "ac":0, "mr":0, "sprite_id":"", "exp":0}, world.player, world, null)
	target.set_physics_process(false)
	target.global_position = world.player.global_position + Vector2(40, 0)
	world.selected_monster = target

func ready_again() -> void:
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0.0
	world.hp = world._effective_max_hp()
	world.mp = world._effective_max_mp()

## What the AUTO combat pass casts when every slot is ready.
func auto_casts(count: int) -> Dictionary:
	var casts: Dictionary = {}
	for i: int in count:
		ready_again()
		if not world._run_auto_combat_quickslots(): continue
		var name: String = str(world.pending_attack.get("original_skill", {}).get("name", "?"))
		casts[name] = int(casts.get(name, 0)) + 1
	ready_again()
	return casts

func buff_casts() -> int:
	ready_again()
	world.active_skill_buffs.clear()
	world.auto_buff_check_timer = 0.0
	world._run_auto_buff_quickslots(1.0)
	return world.active_skill_buffs.size()
