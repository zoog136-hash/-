extends SceneTree
## Actual Main at 2000x897 with the original pack, by touch in the original
## 강화 window and bag:
## - 축복 부여 showed the piece's internal 32-character ID, and gear blessed
##   with a scroll was refused by 용해 and 연마 as "다른 가공·보상 기록"
## - 제련 showed five empty "제련 효과" lines instead of the effects it gave
## - after one item was selected, 일괄 용해 was out of reach until a restart
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const REFINE = preload("res://scripts/refine523/bless_refine523_service.gd")
const SWORD := 248
const BLESS_SCROLL := 3581
const EMBLEM := 289062
const STONE := 289162
var world: Node
var hud: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ENHANCE_RESULTS_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		hud = world.hud
		await frames(6)
		if check(QA.enter_game(world), "character ready") and is_instance_valid(hud.original_main_ui_controller):
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			pack_ran = true
			await blessed()
			await smelt()
			await multi_dissolve()
			blessing_publishes()
		world.queue_free()
		await frames()
	print("ENHANCE_RESULTS_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "축복, 제련 and 일괄 용해 by touch in the original windows")))
	quit(0 if failures.is_empty() else 1)

func grant(id: int, amount: int) -> bool:
	var ok: bool = INV.commit(world, [{"item_class_id":id, "amount":amount, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	return check(ok, "#%d x%d held: %s" % [id, amount, hud.message_label.text])

func owned(id: int) -> Array:
	return world.item_instances.keys().filter(func(uid: String) -> bool: return int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == id)

func source_buttons(node: Node, method: String, argument: String, out: Array) -> Array:
	if node is CanvasItem and not node.is_visible_in_tree(): return out
	var key: String = "source_button" if node.has_meta("source_button") else "source_checkbox"
	if node.has_meta(key):
		var source: Variant = node.get_meta(key)
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method()) == method and (argument.is_empty() or argument in str(source._activation.get_bound_arguments())) and source._input_available():
			var area: Control = source._input_area
			var at: Vector2 = area.get_global_transform_with_canvas() * (area.size * 0.5)
			if source._hit_viewport(at): out.append(at)
	for child: Node in node.get_children(): source_buttons(child, method, argument, out)
	return out

func press(method: String, argument: String = "") -> bool:
	var found: Array = source_buttons(hud, method, argument, [])
	if not check(not found.is_empty(), "%s %s is on the screen" % [method, argument]): return false
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.position = found[-1]
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(8)
	return true

func texts(node: Node, out: Array) -> Array:
	if node is CanvasItem and not node.is_visible_in_tree(): return out
	var label: Variant = node.get_meta("source_text") if node.has_meta("source_text") else null
	if is_instance_valid(label): out.append(str(label.original_options.get("text", "")))
	for child: Node in node.get_children(): texts(child, out)
	return out

func blessed() -> void:
	world.gold = 1000000000
	if not grant(SWORD, 1) or not grant(BLESS_SCROLL, 1): return
	var uid: String = owned(SWORD)[0]
	var target: String = str(world.item_instances[uid].name) + "@@@" + uid
	var scroll: String = owned(BLESS_SCROLL)[0]
	check(world.consumable_service.apply_bless_scroll(str(world.item_instances[scroll].name) + "@@@" + scroll, target, 0.0), "the 축복 부여 scroll succeeds: " + str(hud.message_label.text))
	evidence["bless"] = str(hud.message_label.text)
	check(str(hud.message_label.text).contains("축복 부여 성공") and not str(hud.message_label.text).contains(uid), "its message has no internal ID: " + str(hud.message_label.text))
	check(owned(SWORD) == [uid] and int(world.item_instances[uid].record.source_bless_raw) == 2, "the same piece is blessed")
	var quote: Dictionary = REFINE.dissolve_quote(world, [uid])
	check(quote.get("ok", false), "it can be dissolved: " + str(quote.get("reason", "")))
	world.item_instances[uid]["honing"] = {"level":1}
	quote = REFINE.dissolve_quote(world, [uid])
	check(not quote.get("ok", false) and not str(quote.reason).contains("honing"), "processed gear is still refused, in player words: " + str(quote.get("reason", "")))
	world.item_instances[uid].erase("honing")

## The forge's blessing publishes the HUD once: as a bag change for a piece that
## is not worn, in full for the worn one. Both show what a full publish shows.
func blessing_publishes() -> void:
	if not grant(SWORD, 2) or not grant(BLESS_SCROLL, 60): return
	var swords: Array = owned(SWORD).filter(func(uid: String) -> bool: return int(world.item_instances[uid].record.get("source_bless_raw", 1)) != 2)
	if not check(swords.size() == 2, "two swords that are not blessed"): return
	var worn: Dictionary = world.item_instances[swords[0]].record.duplicate(true)
	worn["instance_id"] = swords[0]
	world.equipped_items["weapon"] = worn
	world._invalidate_equipment_static()
	for uid: String in swords:
		var is_worn: bool = world._is_instance_equipped(uid)
		check(is_worn == (uid == swords[0]), "one of them is worn")
		var paid: int = 0
		while paid < 25 and int(world.item_instances[uid].record.get("source_bless_raw", 1)) != 2:
			world._update_hud()
			var before: Dictionary = world.hud_publish_counts.duplicate()
			var scroll: String = owned(BLESS_SCROLL)[0]
			world._on_blessing_target_requested(str(world.item_instances[scroll].name) + "@@@" + scroll, str(world.item_instances[uid].name) + "@@@" + uid)
			paid += 1
			var full: int = world.hud_publish_counts.full - before.full
			var light: int = world.hud_publish_counts.bag_changes - before.bag_changes
			check(full == int(is_worn) and light == int(not is_worn), "one publish (worn: %s): %d in full, %d as a bag change" % [is_worn, full, light])
			var shown: String = JSON.stringify(hud.character_state, "", true, true)
			world._update_hud()
			check(shown == JSON.stringify(hud.character_state, "", true, true), "the same state as from a full publish (worn: %s)" % is_worn)
		check(int(world.item_instances[uid].record.get("source_bless_raw", 1)) == 2, "blessed after %d scrolls (worn: %s)" % [paid, is_worn])
	world.equipped_items["weapon"] = {}
	world._invalidate_equipment_static()

func smelt() -> void:
	if not grant(EMBLEM, 1) or not grant(STONE, 2): return
	hud._close_workspace()
	await frames(4)
	if not hud.original_inventory_is_open(): hud.toggle_inventory()
	await frames(8)
	await press("select_category", "소모품")
	if not await press("select_reference", "원본#%d" % STONE) or not await press("select_reference", "원본#%d" % STONE): return
	if not source_buttons(hud, "_tooltip_use", "", []).is_empty(): await press("_tooltip_use")
	var window: Object = hud.original_main_ui_controller._enchant_window
	if not check(window != null and window.is_open() and not window._smelt.is_empty(), "the 생명의 돌 opens 제련"): return
	if not await press("_slot_pressed", owned(EMBLEM)[0]): return
	check(not texts(hud, []).any(func(text: String) -> bool: return text.begins_with("제련 효과")), "no sample line before 제련")
	if not await press("_smelt_execute"): return
	var given: Array = window._smelt_effects.duplicate()
	evidence["smelt"] = given
	var shown: Array = texts(hud, [])
	check(not given.is_empty() and given.all(func(line: String) -> bool: return line in shown and not line.contains("_")), "the effects it gave are shown: " + str(given))
	var bonuses: Dictionary = world.equipment523._smelt_pack().get("bonuses", {})
	check(bonuses.size() > 100, "the original 제련 effects are read: %d" % bonuses.size())
	for id: String in bonuses:
		var bonus: Dictionary = bonuses[id]
		if bonus.get("supported", false) and not bonus.get("record", {}).is_empty(): check(window.smelt_effect_lines([bonus.record]).size() == bonus.record.size(), "every 제련 effect has player wording: " + str(bonus.record))
	check(not shown.any(func(text: String) -> bool: return text.begins_with("제련 효과")), "and no sample line stays")

func multi_dissolve() -> void:
	hud._close_workspace()
	await frames(4)
	if not hud.original_inventory_is_open(): hud.toggle_inventory()
	await frames(8)
	await press("select_category", "전체")
	check(not source_buttons(hud, "start_multi", "", []).is_empty(), "일괄 용해 is offered with nothing selected")
	if not await press("select_reference", owned(SWORD)[0]): return
	check(source_buttons(hud, "start_multi", "", []).is_empty(), "a selected item offers its own buttons")
	if not source_buttons(hud, "_close_pressed", "", []).is_empty(): await press("_close_pressed")
	await press("select_category", "장비")
	check(hud.lineage_inventory_ui.selected_item.is_empty() and not source_buttons(hud, "start_multi", "", []).is_empty(), "a category tab lets go of it and 일괄 용해 is back")
	# Nothing is checked for the player, and the confirmation names blessed gear.
	if not await press("start_multi"): return
	if not await press("select_reference", owned(SWORD)[0]) or not await press("dissolve_checked"): return
	var shown: Array = texts(hud, [])
	evidence["confirm"] = shown.filter(func(text: String) -> bool: return text.contains("용해하시겠습니까") or text.contains("축복받은 장비"))
	check("1개의 아이템을 용해하시겠습니까?" in shown and "축복받은 장비 1개 포함" in shown, "the confirmation lists only the tapped blessed sword and says so: " + str(evidence.confirm))
	check(owned(SWORD).size() == 1, "nothing is dissolved before 확인")
