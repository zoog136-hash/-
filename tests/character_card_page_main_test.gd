extends "res://tests/native_secondary_summon_scroll_main_test.gd"
## The equipment window's 변신/마법인형/성물 page (CharacterInfo_EquipSlotSet_D)
## on actual Main: the only original way to the extra summon slot. Both slots
## are unlocked by the real 에바의 부름 / 에바의 계시 items from their level reward
## boxes; everything on the page and in the card window is a screen touch.
const SAVED_FILE = preload("res://tests/support/saved_file.gd")
const CARDS = preload("res://scripts/card_draw_fusion.gd")
const CARD_PAGE = "res://scripts/ui/original_ui/source_character_card_page.gd"
const LOCKED_DOLL = "\"에바의 부름\" 아이템 사용 시 이용 가능합니다."
const LOCKED_RELIC = "\"에바의 계시\" 아이템 사용 시 이용 가능합니다."
const SAME_DOLL = "해당 마법 인형이 이미 메인 슬롯에 등록 또는 소환되어 있습니다."
const SAME_GRADE_RELIC = "같은 등급의 성물이 이미 메인 슬롯에 등록 또는 소환되어 있습니다."
const SAME_GRADE_DOLL = "같은 등급의 마법인형이 이미 메인 슬롯에 등록 또는 소환되어 있습니다."
const NO_SCROLL_RELIC = "추가 성물을 등록했지만 소환되지 않았습니다. 특별한 성물 소환 주문서가 필요합니다."
const NOTICE = "카드를 등록해 주세요."
const WORN_DOLL := 1
const WORN_RELIC := 2
const EXTRA_DOLL := 3
const EXTRA_RELIC := 4
var view: RefCounted
var window: RefCounted


func run() -> void:
	if PRESENCE.absent(self, "CHARACTER_CARD_PAGE_RESULT", "the original card page on actual Main"): return
	root.size = Vector2i(2000, 897)
	if await start_main(): await _exercise()
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	ACCOUNT.session.clear()
	print("CHARACTER_CARD_PAGE_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)


func _exercise() -> void:
	world.field_population.set_process(false)
	world._clear_monsters()
	world._clear_drops()
	view = hud.original_main_ui_controller._character_view
	world.level = 94
	world._publish_player_hud(false)
	check(world._save_game(true) == OK, "save before looking")
	var saved: String = SAVED_FILE.text(world.save_path())
	if not await _open_page(): return
	await _look(saved)
	await _shot("basic_empty")
	hud._close_workspace()
	await frames(4)
	world.quest_service.claimed["m523:quest:85598"] = true
	if not _earn(["m523:quest:92794"], 95, HALPHAS_BOX, 365984) or not await _open_box(HALPHAS_BOX, EVA_CALL, SCROLL.DOLL): return
	if not _earn(["m523:quest:96201"], 96, AURAKIA_BOX, 394871) or not await _open_box(AURAKIA_BOX, EVA_REVELATION, SCROLL.RELIC): return
	for item: int in [EVA_CALL, EVA_REVELATION]:
		await bag_use(_held(item))
		check(_held(item).is_empty(), "the real unlock item is used %d: %s" % [item, hud.message_label.text])
	if hud.original_inventory_is_open(): hud.toggle_inventory()
	await frames(4)
	await _dolls()
	await _relics()
	await _reopen_and_release()
	hud._close_workspace()
	await frames(4)
	var path: String = OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS", "")
	view._page_index = 0
	await _tap(center(_hud_level()))
	for turn: int in 4: await _swipe(-144)
	OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS", path)
	check(view._page_view._pages.size() == 2 and view._page_index == 1, "without the page's original record the window ends at the equipment pages")


## Everything a look touches: page, empty slots, both sides, help, locks.
func _look(saved: String) -> void:
	for slot: int in 3:
		check(_label(slot, "notice") == NOTICE and _label(slot, "name").is_empty() and _card(slot).source_member.ends_with("Change_Card_A_Empty.csb"), "empty worn slot %d" % slot)
	await _tap(_at(slot_node(0, "info")))
	check(hud.message_label.text == NOTICE, "no card, no detail")
	await _tap(_at(slot_node(0, "clear")))
	check(hud.message_label.text == NOTICE, "no card, no release")
	await _tap(_card_at(0))
	check(_window_open("변신", "") and _action() == "즉시 변신", "an empty 변신 slot opens its card window")
	await _close_window()
	await _swap(true)
	for pair: Array in [[EXTRA_DOLL, LOCKED_DOLL], [EXTRA_RELIC, LOCKED_RELIC]]:
		for part: String in ["", "info", "clear"]:
			hud.show_message("")
			await _tap(_card_at(pair[0]) if part.is_empty() else _at(slot_node(pair[0], part)))
			check(hud.message_label.text == pair[1] and view.is_open(), "locked slot %d %s: %s" % [pair[0], part, hud.message_label.text])
	var page: Node2D = view._cards.page
	await _tap(_at(9776))
	check(page.source_nodes[420].is_visible_in_tree() and page.source_nodes[2084].get_meta("source_text").original_options.text == "마법인형/성물 추가 소환 도움말" \
		and page.source_nodes[532].get_meta("source_text").original_options.text.contains("동일하거나 등급이 같은 마법인형/성물은"), "help with the client's final text")
	await _shot("help")
	await _tap(center(view._page_view.input_control()))
	check(not page.source_nodes[420].is_visible_in_tree() and view._page_index == 3, "a touch closes the help only")
	await _swap(false)
	await _swipe(-144)
	check(view._page_index == 3, "the card page is the last page")
	check(_lit_dots() == [3] and view._dots.size() == 4, "the fourth of four page dots is lit: %s" % str(_lit_dots()))
	await _swipe(144)
	check(view._page_index == 2 and _lit_dots() == [2], "back to the equipment pages, the third dot lit")
	var bangle: Dictionary = view._live_slots.get("bracelet", {})
	check(not bangle.is_empty() and bangle.row.source_name == "Slot_Bangle_2" and bangle.page.source_nodes[bangle.row.source_project_offset].visible, "the accessory page has the bracelet slot")
	for index: int in view.EQUIP_SETS.size():
		var info: Node = view._scene.project_player([view.PROJECT, view.EQUIP_PROJECT]).player
		check(info.source_nodes[view.EQUIP_SETS[index][0]].get_meta("source_button").current_state == "normal", "%dSET is drawn as a usable button" % (index + 1))
	await _swipe(-144)
	check(view._page_index == 3 and view._page_view._pages.size() == 4 and view._cards.page == page, "the page is built once per opening")
	check(world._save_game(true) == OK and SAVED_FILE.text(world.save_path()) == saved, "looking changes nothing a save holds")


func _lit_dots() -> Array:
	var lit: Array = []
	for index: int in view._dots.size():
		if view._dots[index].source_nodes[view.DOT_ON].is_visible_in_tree(): lit.append(index)
	return lit


func _dolls() -> void:
	var extra: String = _choose(false)
	var main: String = _worn("마법인형")
	if not check(not extra.is_empty() and extra != main, "a worn doll and another eligible one"): return
	world._update_hud()
	if not await _open_page(): return
	check(_label(WORN_DOLL, "name") == str(_catalog("마법인형", main).name) and _card(WORN_DOLL).get_meta("source_change_card").picture, "worn doll: name and original picture")
	await _shot("basic")
	await _tap(_at(slot_node(WORN_DOLL, "info")))
	check(_window_open("마법인형", main) and _action() == "즉시 소환", "worn doll's card detail, the window's own action")
	await _close_window()
	await _swap(true)
	await _tap(_card_at(EXTRA_DOLL))
	if not check(_window_open("마법인형", "") and _action() == "추가 소환", "empty extra slot opens the doll window: " + _action()): return
	await _shot("window")
	var sha: String = FileAccess.get_sha256(world.save_path())
	await _summon(main)
	check(hud.message_label.text == SAME_DOLL and FileAccess.get_sha256(world.save_path()) == sha and _slot_id(false).is_empty(), "the worn doll is refused: " + hud.message_label.text)
	var peer: String = _same_grade_doll(main, "")
	if not check(not peer.is_empty(), "another doll of the worn doll's grade"): return
	await _summon(peer)
	check(hud.message_label.text == SAME_GRADE_DOLL and FileAccess.get_sha256(world.save_path()) == sha and _slot_id(false).is_empty(), "a doll of the worn grade is refused: " + hud.message_label.text)
	await _summon(extra)
	check(_slot_id(false) == extra and _active(false) and _has_summon_bonus("subslot11:" + extra) and _worn("마법인형") == main, "extra doll summoned with its effects: " + hud.message_label.text)
	await _close_window()
	check(_label(EXTRA_DOLL, "name") == str(_catalog("마법인형", extra).name), "back on the page with the extra doll")
	await _doll_grades(main, extra)


## A worn doll changed to the extra doll's grade: the extra one stays registered
## with its time and rests, as a relic does. One summoned before the rule keeps
## its time and only a new summon is refused.
func _doll_grades(main: String, extra: String) -> void:
	var key: String = SCROLL.TIMERS[SCROLL.DOLL]
	var ends: int = int(world.option_awakening.progress[key].expires_utc)
	var twin: String = _same_grade_doll(extra, main)
	if not check(not twin.is_empty(), "a doll of the extra doll's grade to wear"): return
	world._equip_catalog("마법인형", _catalog("마법인형", twin))
	check(_worn("마법인형") == twin and not _active(false) and not _has_summon_bonus("subslot11:" + extra) and _slot_id(false) == extra \
		and int(world.option_awakening.progress[key].expires_utc) == ends, "worn doll of the same grade: the extra doll rests")
	world._equip_catalog("마법인형", _catalog("마법인형", main))
	check(_active(false) and _has_summon_bonus("subslot11:" + extra), "another grade again: the extra doll is back")
	# The save of a version without the rule.
	world._equip_catalog("마법인형", _catalog("마법인형", twin))
	world.option_awakening.progress[key].erase("grade_rule")
	world._invalidate_equipment_static()
	check(world._save_game(true) == OK, "save of the version without the rule")
	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world._update_hud()
	await frames(6)
	check(_worn("마법인형") == twin and _slot_id(false) == extra and _active(false) and _has_summon_bonus("subslot11:" + extra) \
		and int(world.option_awakening.progress[key].expires_utc) == ends, "a pair summoned before the rule keeps its time after reconnect")
	hud.show_message("")
	await world._activate_inventory_input(_held(SCROLL.DOLL))
	check(hud.message_label.text == SAME_GRADE_DOLL and _active(false) and int(world.option_awakening.progress[key].expires_utc) == ends, "its scroll starts no new summon: " + hud.message_label.text)
	world.option_awakening.progress[key].expires_utc = int(Time.get_unix_time_from_system()) - 1
	world._update_hud()
	world.hud._close_workspace()
	await frames(4)
	await _tap(center(_hud_level()))
	await frames(4)
	await _tap(_card_at(EXTRA_DOLL))
	if check(_window_open("마법인형", extra), "the registered doll's window after its time"):
		await _tap(center(window._detail.source_nodes[window.APPLY].get_meta("source_button")._input_area))
		check(hud.message_label.text == SAME_GRADE_DOLL and not _active(false) and _slot_id(false) == extra, "summoning it again follows the rule: " + hud.message_label.text)
		world._equip_catalog("마법인형", _catalog("마법인형", main))
		await _tap(center(window._detail.source_nodes[window.APPLY].get_meta("source_button")._input_area))
		check(_active(false) and world.option_awakening.progress[key].get("grade_rule") == true, "beside another grade it is summoned again: " + hud.message_label.text)
		await _close_window()


func _same_grade_doll(identity: String, other: String) -> String:
	for candidate: String in world.option_awakening.core.catalog["마법인형"]:
		if candidate in [identity, other] or str(_catalog("마법인형", candidate).grade) != str(_catalog("마법인형", identity).grade) or DOLL_SLOT.subslot_row(candidate).is_empty(): continue
		if int(_catalog("마법인형", candidate).get("source_card_id", 0)) == int(_catalog("마법인형", identity).get("source_card_id", 0)): continue
		world.card_draw_fusion.owned["마법인형"][candidate] = true
		return candidate
	return ""


func _relics() -> void:
	var extra: String = _choose(true)
	if not check(not extra.is_empty(), "eligible relic"): return
	var grade: String = str(_catalog("성물", extra).grade)
	var main: String = ""
	for identity: String in world.option_awakening.core.catalog["성물"]:
		if identity == extra or str(_catalog("성물", identity).grade) != grade: continue
		world.card_draw_fusion.owned["성물"][identity] = true
		world._equip_catalog("성물", _catalog("성물", identity))
		if _worn("성물") == identity and world.option_awakening.core.native_mode \
				and RELIC_SLOT.eligibility(world.option_awakening, extra, 96, {}).get("code") == "same_card_grade":
			main = identity
			break
	if not check(not main.is_empty(), "a worn relic of the same grade"): return
	await _tap(_card_at(EXTRA_RELIC))
	if not check(_window_open("성물", "") and _action() == "추가 소환", "empty extra slot opens the relic window"): return
	await _summon(extra)
	check(hud.message_label.text == SAME_GRADE_RELIC and _slot_id(true).is_empty(), "a relic of the worn grade is refused: " + hud.message_label.text)
	await _close_window()
	await _swap(false)
	check(_label(WORN_RELIC, "name") == str(_catalog("성물", main).name), "worn relic shown")
	await _tap(_at(slot_node(WORN_RELIC, "clear")))
	check(_worn("성물").is_empty() and _label(WORN_RELIC, "notice") == NOTICE, "해제 takes the worn relic off")
	await _swap(true)
	await _tap(_card_at(EXTRA_RELIC))
	var scroll: PackedStringArray = _held(SCROLL.RELIC).split("@@@")
	var bag: Dictionary = {"inventory": world.inventory, "item_instances": world.item_instances}
	world.inventory = world.inventory.duplicate()
	world.item_instances = world.item_instances.duplicate()
	world.inventory.erase(scroll[0])
	world.item_instances.erase(scroll[1])
	await _summon(extra)
	check(_slot_id(true) == extra and not _active(true) and hud.message_label.text == NO_SCROLL_RELIC, "without its scroll the relic is only registered, and the text says so: " + hud.message_label.text)
	world.inventory = bag.inventory
	world.item_instances = bag.item_instances
	await _tap(center(window._detail.source_nodes[window.APPLY].get_meta("source_button")._input_area))
	check(_slot_id(true) == extra and _active(true) and _has_summon_bonus("relic_subslot11:" + extra), "extra relic summoned with its held scroll: " + hud.message_label.text)
	await _close_window()
	await _shot("add")


func _reopen_and_release() -> void:
	var ids: Array[String] = [_slot_id(false), _slot_id(true)]
	hud._close_workspace()
	check(world._save_game(true) == OK, "save")
	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world._update_hud()
	await frames(6)
	check(_active(false) and _active(true) and [_slot_id(false), _slot_id(true)] == ids, "both extra cards after reconnect")
	await _tap(center(_hud_level()))
	await frames(4)
	if not check(view.is_open() and view._page_index == 3 and _label(EXTRA_DOLL, "name") == str(_catalog("마법인형", ids[0]).name) \
			and _label(EXTRA_RELIC, "name") == str(_catalog("성물", ids[1]).name), "the page opens again where it was left"): return
	var before: String = FileAccess.get_sha256(world.save_path())
	await _tap(_at(slot_node(EXTRA_DOLL, "info")))
	check(_window_open("마법인형", ids[0]), "the extra doll's card detail")
	await _close_window()
	check(FileAccess.get_sha256(world.save_path()) == before, "opening a card never saves")
	for relic: bool in [false, true]:
		var timer: String = SCROLL.TIMERS[SCROLL.RELIC if relic else SCROLL.DOLL]
		world.option_awakening.progress[timer].expires_utc = int(Time.get_unix_time_from_system()) - 1
		world._update_hud()
		check(not _active(relic) and _slot_id(relic) == ids[int(relic)], "the 30 minutes ended, the card stays registered")
		await _tap(_card_at(EXTRA_RELIC if relic else EXTRA_DOLL))
		check(_window_open("성물" if relic else "마법인형", ids[int(relic)]), "its card window")
		await _tap(center(window._detail.source_nodes[window.APPLY].get_meta("source_button")._input_area))
		check(_active(relic) and int(world.option_awakening.progress[timer].expires_utc) > Time.get_unix_time_from_system() + 1700, "추가 소환 summons the same card again: " + hud.message_label.text)
		await _close_window()
	for slot: int in [EXTRA_DOLL, EXTRA_RELIC]:
		var relic: bool = slot == EXTRA_RELIC
		await _tap(_at(slot_node(slot, "clear")))
		check(_slot_id(relic).is_empty() and not _active(relic) and not _has_summon_bonus(("relic_subslot11:" if relic else "subslot11:") + ids[int(relic)]) \
			and _label(slot, "notice") == NOTICE, "해제 removes the extra card and its effects %d" % slot)
	world._load_game(true)
	check(_slot_id(false).is_empty() and _slot_id(true).is_empty(), "the release is saved")
	world._update_hud()


## The parent's fixture without its declared server: a player has none.
func _choose(relic: bool) -> String:
	var category: String = "성물" if relic else "마법인형"
	var options: Dictionary = world.option_awakening.core.catalog[category]
	var rule: GDScript = RELIC_SLOT if relic else DOLL_SLOT
	if not relic:
		var primary: String = "source:m508:2:28"
		world.card_draw_fusion.owned[category][primary] = true
		world._equip_catalog(category, options[primary])
	for identity: String in options:
		if (RELIC_SLOT.definition(identity) if relic else DOLL_SLOT.subslot_row(identity)).is_empty(): continue
		var held: bool = world.card_draw_fusion.owned[category].has(identity)
		world.card_draw_fusion.owned[category][identity] = true
		if rule.eligibility(world.option_awakening, identity, world.level, {}).ok \
				and not rule.effects(world.option_awakening, identity).get("stats", {}).is_empty(): return identity
		if not held: world.card_draw_fusion.owned[category].erase(identity)
	return ""


## --- Touches and what the screen shows ---------------------------------------

func frames(count: int) -> void:
	for i: int in count: await process_frame


func _tap(point: Vector2) -> void:
	touch(point, true)
	await process_frame
	touch(point, false)
	await frames(6)


func _swipe(distance: float) -> void:
	await _drag(center(view._page_view.input_control()), Vector2(distance, 0))


func _drag(at: Vector2, by: Vector2) -> void:
	touch(at, true)
	for step: int in range(1, 5):
		var drag := InputEventScreenDrag.new()
		drag.index = 6
		drag.relative = by / 4.0
		drag.position = at + drag.relative * step
		root.push_input(drag, true)
		await process_frame
	touch(at + by, false)
	await frames(6)


func _hud_level() -> Control:
	return hud.original_main_ui_controller._char_scene.source_nodes[20060].get_meta("source_button")._input_area


func _open_page() -> bool:
	await _tap(center(_hud_level()))
	if not check(view.is_open(), "HUD level opens the equipment window"): return false
	for turn: int in 3: await _swipe(-144)
	return check(view._page_index == 3 and view._page_view._pages[3].renderer.source_member == "UI/FloatingUi/CharacterInfo_EquipSlotSet_D.csb", "swipe to the original card page")


func slot_node(slot: int, part: String) -> int:
	return load(CARD_PAGE).SLOTS[slot][part]


func _at(offset: int) -> Vector2:
	return center(view._cards.page.source_nodes[offset].get_meta("source_button")._input_area)


func _card(slot: int) -> Node2D:
	for child: Node in view._cards.page.source_nodes[slot_node(slot, "card")].get_children():
		if child.has_meta("source_card_slot"): return child
	return null


func _card_at(slot: int) -> Vector2:
	return view._cards.page.source_nodes[slot_node(slot, "card")].get_global_transform_with_canvas().origin


func _label(slot: int, part: String) -> String:
	var node: Node2D = view._cards.page.source_nodes[slot_node(slot, part)]
	return node.get_meta("source_text").original_options.text if node.is_visible_in_tree() else ""


func _swap(adding: bool) -> void:
	await _tap(_at(21552))
	for i: int in 90:
		if not view._cards.page.playback_status().get("playing", false): break
		await process_frame
	check(view._cards.page.source_nodes[352].is_visible_in_tree() == adding and view._cards.page.source_nodes[11420].is_visible_in_tree() != adding, "Btn_Swap shows " + ("the extra slot" if adding else "the worn cards"))


func _window_open(category: String, selected: String) -> bool:
	window = hud.original_main_ui_controller._change_window
	return hud.original_main_ui_controller.change_window_is_open() and window._category == category and (selected.is_empty() or window._selected == selected)


func _action() -> String:
	return window._detail.source_nodes[window.APPLY].get_meta("source_button")._title.original_options.text


func _close_window() -> void:
	await _tap(center(window._scene.source_nodes[window.CLOSE].get_meta("source_button")._input_area))
	check(not window.is_open() and view.is_open() and view._page_index == 3, "the card window returns to the page")


## The card's grade row, the card, then the window's action button.
func _summon(identity: String) -> void:
	var grade: String = str(_catalog(window._category, identity).grade)
	await _drag(center(_buttons(window._class_content)[4]._input_area), Vector2(0, -300))
	var rows: Array = _buttons(window._class_content).filter(func(button: Node2D) -> bool: return button._activation.get_bound_arguments() == [grade])
	if not check(rows.size() == 1, "grade row " + grade): return
	await _tap(center(rows[0]._input_area))
	var index: int = window._cards.map(func(record: Dictionary) -> String: return CARDS.card_id(record)).find(identity)
	if not check(window._card_scenes.has(index), "card drawn in the list " + identity): return
	await _tap(center(_buttons(window._card_scenes[index])[0]._input_area))
	if not check(window._selected == identity, "card touched in the list " + identity): return
	await _tap(center(window._detail.source_nodes[window.APPLY].get_meta("source_button")._input_area))


func _buttons(node: Node) -> Array:
	var found: Array = []
	hud.original_main_ui_controller._collect_native_buttons(node, found)
	return found.filter(func(button: Node2D) -> bool: return button.is_visible_in_tree())


func _catalog(category: String, identity: String) -> Dictionary:
	return world.option_awakening.core.catalog[category][identity]


func _worn(category: String) -> String:
	var record: Dictionary = world.equipped_catalog.get(category, {})
	return "" if record.is_empty() else CARDS.card_id(record)


func _slot_id(relic: bool) -> String:
	return str(world.option_awakening.progress.get(RELIC_SLOT.FIELD if relic else DOLL_SLOT.FIELD, ""))


func _shot(name_value: String) -> void:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--screenshot="):
			await frames(20)
			root.get_texture().get_image().save_png(value.trim_prefix("--screenshot=").path_join(name_value + ".png"))
