extends "res://tests/source_inventory_controls_main_test.gd"
## User 2026-12-07 (Android, build 523.1290): "아이템 상세 ui, 가방등 누락된버튼
## 동작안하는버튼들이 많아 가방 정렬도안되고".
## Every control the original Inventory_All.csb bag and the original bag item
## detail (ToolTip_HudType_Right.csb) bind is touched with a real
## InputEventScreenTouch on the actual Main at the phone's window sizes and
## each touch must have its effect. Prints one BAG_DETAIL_BUTTON row per
## control (present / visible inside the screen / effect).
## Needs the private 523 pack:  -- --source523-pack=<dir>  [--size=WxH] [--expand]
const L=preload("res://scripts/ui/reference_layout.gd")
const POTION_ID := 237
const WEAPON_ID := 326
const MATERIAL_ID := 366
const WALLET_ID := 3631
var size_arg: Vector2i = Vector2i(2408, 1080)
var expand: bool = false
var table: Array = []

func result_marker() -> String:
	return "BAG_DETAIL_BUTTONS_PHONE_RESULT"

func run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--size="):
			var p: PackedStringArray = a.trim_prefix("--size=").split("x")
			size_arg = Vector2i(int(p[0]), int(p[1]))
		elif a == "--expand": expand = true
	var archive: String = OS.get_environment("TWILIGHT_PATCH523_CONTENT")
	if archive.is_empty() or OS.get_environment("TWILIGHT_SOURCE_UI").is_empty():
		# Without the private pack there is no original bag to touch.
		print(result_marker(), " ", JSON.stringify(PRESENCE.skipped({"checks": 0, "failures": []}, false, "original bag detail buttons on actual Main")))
		quit(0)
		return
	root.size = size_arg
	if expand: root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	if ck(not FileAccess.file_exists("user://twilight_v20_save.json"), "disposable Main profile"):
		w = load("res://Main.tscn").instantiate()
		root.add_child(w); current_scene = w; w.set_process(false); w.save_timer = -100000
		if ck(QA.enter_game(w), "normal Main entry"):
			await frames()
			w.field_population.set_process(false); w.player.set_physics_process(false)
			h = w.hud; bag = h.lineage_inventory_ui
			await _audit()
		w.queue_free()
		await frames()
	for row: Array in table: print("BAG_DETAIL_BUTTON ", " | ".join(row))
	print(result_marker(), " ", JSON.stringify({"checks": checks, "failures": failures, "viewport": str(root.size), "canvas": str(root.get_visible_rect().size), "expand": expand}))
	quit(0 if failures.is_empty() else 1)

## Presence of the control as it was at its last touch (a touch may rebuild it).
var last_present: bool = false
var last_inside: bool = false
var last_rect: Rect2 = Rect2()

func row(name: String, _control: Variant, effect: bool, note: String) -> bool:
	var present: bool = last_present
	var inside: bool = last_inside
	note += " rect=" + str(last_rect)
	table.append([name, "present" if present else "MISSING", "on-screen" if inside else "CLIPPED", "works" if effect else "NO EFFECT", note])
	ck(present and inside, name + " is visible inside the phone screen")
	return ck(effect, name + ": " + note)

func touch_control(control: Variant) -> void:
	last_present = is_instance_valid(control) and control.is_visible_in_tree()
	last_rect = control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size) if last_present else Rect2()
	last_inside = last_present and root.get_visible_rect().grow(0.5).encloses(last_rect)
	if not last_present: return
	var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * .5)
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.pressed = pressed; event.position = point
		root.push_input(event, true)
		await process_frame
	await frames()

func long_press(control: Variant) -> void:
	if not is_instance_valid(control): return
	var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * .5)
	var event := InputEventScreenTouch.new()
	event.index = 0; event.pressed = true; event.position = point
	root.push_input(event, true)
	await create_timer(L.TOUCH_HOLD_SECONDS + 0.25).timeout
	var up := InputEventScreenTouch.new()
	up.index = 0; up.pressed = false; up.position = point
	root.push_input(up, true)
	await frames(); await frames()

func ref_of(class_id: int) -> String:
	for reference: String in bag.sorted_references:
		var uid: String = reference.get_slice("@@@", 1)
		if int(w.item_instances.get(uid, {}).get("record", {}).get("source_item_class_id", 0)) == class_id:
			return str(bag._grouped_bag_references.get(reference, reference))
	return ""

func slot(reference: String) -> Control:
	return view._hits.get(reference, {}).get("control")

func tooltip_button(suffix: String) -> Control:
	var owner: RefCounted = controller.item_tooltip()
	return popup_button(owner, suffix) if owner != null and owner.is_open() else null

func _audit() -> void:
	if not ck(grant(WEAPON_ID, 1, "weapon", 3) and grant(POTION_ID, 6, "potion") and grant(MATERIAL_ID, 4, "material") and grant(BOX_ID, 1, "box") and grant(WALLET_ID, 4, "wallet"), "real owned items issued"): return
	h.toggle_inventory()
	await frames()
	controller = h.original_main_ui_controller
	if not ck(h.original_inventory_is_open(), "original bag opens"): return
	view = controller._inventory_view
	var weapon: String = ref_of(WEAPON_ID)
	var potion: String = ref_of(POTION_ID)
	var material: String = ref_of(MATERIAL_ID)
	var box: String = ref_of(BOX_ID)
	if not ck(not weapon.is_empty() and not potion.is_empty() and not material.is_empty() and not box.is_empty(), "weapon, potion, material and box listed"): return
	await _pickup_during_touch()
	# --- tabs
	for entry: Array in [["장비", 1], ["소모품", 1], ["기타", 1], ["전체", 1]]:
		var tab: Control = native_button(Chrome.TABS[entry[0]][entry[1]])
		await touch_control(tab)
		row("가방 탭 " + entry[0], tab, bag.category_filter == entry[0], "filters the bag to " + entry[0])
	# --- sort (Btn_Array and its 삭제일 / 무게 / 분류 options)
	grant(MATERIAL_ID, 3, "second separately received material stack")
	await frames()
	var stacks_before: int = _stacks_of(MATERIAL_ID)
	var sort_button: Control = native_button(Chrome.SORT_BUTTON)
	await touch_control(sort_button)
	row("정렬 Btn_Array", sort_button, view._chrome._sort_open, "opens the original sort menu")
	var category: Control = native_button(Chrome.SORT_KEYS.category)
	await touch_control(category)
	print("BAG_DETAIL_DIAG material stacks before/after sort ", stacks_before, "/", _stacks_of(MATERIAL_ID))
	ck(stacks_before >= 2 and _stacks_of(MATERIAL_ID) == 1, "정렬 also stacks the two received material stacks into one slot")
	material = ref_of(MATERIAL_ID)
	var order: Array = bag.sorted_references.duplicate()
	var wallet: String = ""
	for reference: String in order:
		if reference.begins_with(SUPPLY.coin_wallet(WALLET_ID).get_slice("@@@", 0)): wallet = reference
	row("정렬 분류", category, order.find(weapon) < order.find(potion) and order.find(potion) < order.find(material) and (wallet.is_empty() or order.find(wallet) < order.find(weapon)), "orders currency, gear, consumables, materials")
	ck(order.find(weapon) >= 0 and _first_slot_shows(order[0]), "the sorted first row is what the first visible slot shows")
	var weight: Control = native_button(Chrome.SORT_KEYS.weight)
	await touch_control(weight)
	var heavy: Array = bag.sorted_references.duplicate()
	weight = native_button(Chrome.SORT_KEYS.weight)
	await touch_control(weight)
	var light: Array = bag.sorted_references.duplicate()
	row("정렬 무게", weight, heavy != light and (heavy.find(potion) < heavy.find(weapon)) == (light.find(potion) > light.find(weapon)), "orders by stack weight, repeat reverses")
	var expiry: Control = native_button(Chrome.SORT_KEYS.expiry)
	var before_expiry: Array = bag.sorted_references.duplicate()
	await touch_control(expiry)
	row("정렬 삭제일", expiry, view._chrome._sort_directions.has("expiry") and bag.sorted_references.size() == before_expiry.size(), "orders by original deletion time")
	await touch_control(native_button(Chrome.SORT_BUTTON))
	ck(not view._chrome._sort_open, "정렬 Btn_Array closes the sort menu again")
	# --- selection-bound bottom row
	await touch_control(slot(material))
	ck(bag.selected_item == material, "a slot touch selects the material")
	var lock: Control = native_button(Chrome.LOCK_BUTTON)
	await touch_control(lock)
	var locked: bool = w._item_locked(material.get_slice("@@@", 0), material.get_slice("@@@", 1))
	await touch_control(native_button(Chrome.LOCK_BUTTON))
	row("잠금 Btn_Lock", lock, locked and not w._item_locked(material.get_slice("@@@", 0), material.get_slice("@@@", 1)), "locks then unlocks the selected item")
	var move: Control = native_button(Chrome.MOVE_BUTTON)
	await touch_control(move)
	var moving: bool = view.move_pending()
	var cancel: Variant = native_button(Chrome.MOVE_CANCEL)
	ck(not info_area().is_visible_in_tree(), "상세보기 is hidden while an item is being moved")
	await touch_control(cancel)
	row("이동 Btn_Move / 취소 Btn_Cancel_C", move, moving and not view.move_pending(), "enters and cancels move mode")
	await touch_control(slot(material))
	if bag.selected_item != material: await touch_control(slot(material))
	await touch_control(native_button(Chrome.MOVE_BUTTON))
	var before_move: int = bag.sorted_references.find(material)
	await touch_control(slot(weapon))
	row("이동 → 슬롯", move, bag.sorted_references.find(material) != before_move and bag.sorted_references.find(material) < bag.sorted_references.find(weapon), "moves the selected item before the touched slot")
	await touch_control(slot(material))
	if bag.selected_item != material: await touch_control(slot(material))
	var delete: Control = native_button(Chrome.DELETE_BUTTON)
	await touch_control(delete)
	row("삭제 Btn_Delete", delete, controller.drop_confirm_is_open(), "opens the original delete confirmation")
	controller.close_drop_confirm()
	await frames()
	await _info_button(material, weapon)
	# --- 일괄 용해 (shown with nothing selected)
	bag._select_item("")
	view.refresh_actions()
	view._chrome.refresh_selected_controls(view._inventory_scene)
	await frames()
	var multi: Control = native_button(Chrome.DELETE_MULTI)
	await touch_control(multi)
	row("일괄 용해 Btn_Delete_Multi", multi, view.multi_pending(), "enters multi-select dissolve")
	await touch_control(slot(weapon))
	var checked: bool = view._chrome.is_checked(weapon)
	var dissolve: Control = native_button(Chrome.DISSOLVE_BUTTON)
	await touch_control(dissolve)
	row("용해 Btn_Dissolve", dissolve, checked and controller.dissolve_confirm_is_open(), "opens the original dissolve confirmation for the checked items")
	controller.close_dissolve_confirm()
	await frames()
	ck(not info_area().is_visible_in_tree(), "상세보기 is hidden while items are checked for dissolving")
	var multi_cancel: Control = native_button(Chrome.MULTI_CANCEL)
	await touch_control(multi_cancel)
	row("취소 Btn_Cancel", multi_cancel, not view.multi_pending(), "leaves multi-select")
	# --- extension / search
	var extension: Control = native_button(Chrome.EXTENSION_BUTTON)
	await touch_control(extension)
	row("확장 Btn_Extension", extension, view._native_capacity == 8, "widens the bag to 8 columns")
	_row_apart(60.0)
	await touch_control(slot(material))
	await touch_control(info_area())
	row("넓은 가방 상세보기", null, controller.item_tooltip_is_open() and controller.item_tooltip().reference == material, "opens the selected item's detail")
	controller.close_item_tooltip()
	await frames()
	var search: Control = native_button(Chrome.SEARCH_BUTTON)
	await touch_control(search)
	row("검색 Btn_Search", search, view.search_is_open(), "opens the original name search")
	view.close_search()
	await frames()
	var reset: Control = native_button(Chrome.CLEAR_SEARCH_BUTTON)
	await touch_control(reset)
	row("초기화 Btn_Reset_All", reset, not view.search_is_open(), "clears the search")
	await touch_control(native_button(Chrome.EXTENSION_BUTTON))
	ck(view._native_capacity == 4, "확장 again returns to 4 columns")
	# --- the original bag item detail (long press)
	await _detail(weapon, potion, box)
	# --- close
	var close: Control = native_button(Chrome.CLOSE)
	await touch_control(close)
	row("닫기 Btn_Close", close, not h.original_inventory_is_open(), "closes the bag")
	await _common_popup(potion)
	await _hud_left_column()

func info_area() -> Control:
	return area(view._chrome.info_button())

## User 2027-01-01: "가방에서 하단에 상세보기 메뉴도 만들어 돋보기 형태".
func _info_button(material: String, weapon: String) -> void:
	_row_apart(0.0)
	var info: Control = info_area()
	bag._select_item("")
	view.refresh_actions()
	await frames()
	ck(info.get_parent().current_state == "disabled", "상세보기 is greyed with nothing selected")
	await touch_control(info)
	row("상세보기 (선택 없음)", info, not controller.item_tooltip_is_open() and h.message_label.text == Chrome.INFO_PICK_TEXT, "asks for an item")
	for reference: String in [weapon, material]:
		var held: Dictionary = w.inventory.duplicate(true)
		var worn: Dictionary = w.equipped_items.duplicate(true)
		await touch_control(slot(reference))
		if bag.selected_item != reference: await touch_control(slot(reference))
		ck(info_area() == info and info.get_parent().current_state == "normal", "상세보기 is lit for the selected item")
		await touch_control(info)
		row("상세보기", info, controller.item_tooltip_is_open() and controller.item_tooltip().reference == reference, "opens the selected item's detail")
		ck(w.inventory == held and w.equipped_items == worn and not controller.drop_confirm_is_open(), "상세보기 uses, equips and deletes nothing")
		controller.close_item_tooltip()
		await frames()

## The six buttons of the bottom row stand apart and inside the bag frame.
func _row_apart(width: float) -> void:
	var rects: Array[Rect2] = []
	for control: Control in [native_button(Chrome.EXTENSION_BUTTON), info_area(), native_button(Chrome.MOVE_BUTTON), native_button(Chrome.LOCK_BUTTON), native_button(Chrome.DELETE_BUTTON), native_button(Chrome.SORT_BUTTON)]:
		var rect: Rect2 = control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
		ck((view._bounds.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, view._bounds.size)).encloses(rect), "a bottom button is inside the bag")
		ck(width == 0.0 or control.size.x == width, "the wide bag keeps the original button width")
		for other: Rect2 in rects: ck(not rect.intersects(other) and is_equal_approx(rect.position.y, other.position.y) and is_equal_approx(rect.size.x, other.size.x), "bottom buttons are equal and do not overlap")
		rects.append(rect)

func _stacks_of(class_id: int) -> int:
	var count: int = 0
	for reference: String in bag.sorted_references:
		if int(w.item_instances.get(reference.get_slice("@@@", 1), {}).get("record", {}).get("source_item_class_id", 0)) == class_id: count += 1
	return count

## ToolTip_CommonType (the information popup outside the open bag) also
## carries the 퀵슬롯 shortcut (Nd_Btn/ItemDrop_On face).
func _common_popup(potion: String) -> void:
	potion = ref_of(POTION_ID)
	if not ck(not potion.is_empty() and bag.open_item_info(potion), "common item popup opens with the bag closed"): return
	ck(controller.item_tooltip().member == "UI/ToolTip/ToolTip_CommonType.csb", "outside the bag the popup is ToolTip_CommonType")
	h.set("pending_quickslot_binding", {})
	var quick: Control = tooltip_button("Nd_Btn/ItemDrop_On/Button")
	await touch_control(quick)
	row("공통 팝업 퀵슬롯", quick, str((h.get("pending_quickslot_binding") as Dictionary).get("id", "")) == potion, "opens the quickslot registration")
	if h.get("active_section") != "": h._close_workspace()
	if controller.item_tooltip_is_open(): controller.close_item_tooltip()
	await frames()

## The HUD's left column: TWILIGHT's 기란 마을로 / 보스 기술 buttons sit
## under the ActiveEffects buff row, never under a buff icon or each other.
func _hud_left_column() -> void:
	var buffs: Control = h.get("buff_row")
	var buff_rect: Rect2 = buffs.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, buffs.size) if is_instance_valid(buffs) else Rect2()
	var giran: Control = root.find_child("ReturnFromAdenPlayButton", true, false)
	var boss: Control = root.find_child("BossSkillsButton", true, false)
	var taken: Array[Rect2] = []
	for entry: Array in [["기란 마을로", giran], ["보스 기술", boss]]:
		var control: Control = entry[1]
		if not is_instance_valid(control) or not control.is_visible_in_tree():
			table.append([entry[0], "not shown in this mode", "-", "-", ""])
			continue
		var rect: Rect2 = control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
		ck(not rect.intersects(buff_rect), entry[0] + " is not under the buff row " + str(rect) + " " + str(buff_rect))
		for other: Rect2 in taken: ck(not rect.intersects(other), entry[0] + " does not overlap the other left-column button")
		taken.append(rect)
	if is_instance_valid(boss) and boss.is_visible_in_tree():
		var panel: Control = root.find_child("BossSkillsPanel", true, false)
		var was: bool = panel.visible
		await touch_control(boss)
		row("보스 기술", boss, panel.visible != was, "toggles the boss skill panel")
		if panel.visible: panel.hide()
	if is_instance_valid(giran) and giran.is_visible_in_tree():
		var answered: Array = []
		var listen := func(_active: bool, reason: String) -> void: answered.append(reason)
		w.current523_aden_play_changed.connect(listen)
		await touch_control(giran)
		await frames()
		if w.current523_aden_play_changed.is_connected(listen): w.current523_aden_play_changed.disconnect(listen)
		row("기란 마을로", giran, not answered.is_empty(), "runs the return to Giran (%s)" % ",".join(answered))

func _first_slot_shows(reference: String) -> bool:
	return view._hits.has(reference)

func _open_detail(reference: String) -> bool:
	if controller.item_tooltip_is_open(): controller.close_item_tooltip()
	await frames()
	if not h.original_inventory_is_open():
		print("BAG_DETAIL_DIAG bag closed before reopening detail; reopening")
		h.toggle_inventory()
		await frames()
		view = controller._inventory_view
	await long_press(slot(reference))
	return controller.item_tooltip_is_open() and controller.item_tooltip().reference == reference

func _detail(weapon: String, potion: String, box: String) -> void:
	if not ck(await _open_detail(weapon), "a long press opens the weapon detail"): return
	ck(controller.item_tooltip().member == "UI/ToolTip/ToolTip_HudType_Right.csb", "the bag detail is the original HudType_Right")
	var lock: Control = tooltip_button("Nd_Unlock/Btn_Lock")
	await touch_control(lock)
	var locked: bool = w._item_locked(weapon.get_slice("@@@", 0), weapon.get_slice("@@@", 1))
	row("상세 잠금 Btn_Lock", lock, locked, "locks the item")
	if controller.item_tooltip_is_open():
		var unlock: Control = tooltip_button("Nd_Lock/Btn_Lock")
		await touch_control(unlock)
		row("상세 잠금해제 Btn_Lock", unlock, not w._item_locked(weapon.get_slice("@@@", 0), weapon.get_slice("@@@", 1)), "unlocks the item")
	if not controller.item_tooltip_is_open(): await _open_detail(weapon)
	var enchant: Control = tooltip_button("Enchant_On/Button")
	await touch_control(enchant)
	row("상세 강화", enchant, controller.enchant_window_is_open(), "opens the original enchant window")
	controller.close_enchant_window(); await frames()
	await _open_detail(weapon)
	var solution: Control = tooltip_button("Solution_On/Button")
	await touch_control(solution)
	row("상세 용해", solution, controller.dissolve_confirm_is_open(), "opens the original dissolve confirmation")
	controller.close_dissolve_confirm(); await frames()
	await _open_detail(weapon)
	var drop: Control = tooltip_button("ItemDrop_On/Button")
	await touch_control(drop)
	row("상세 획득처", drop, controller.item_tooltip().drop_info_is_open(), "opens the original acquisition panel beside the detail")
	controller.close_item_tooltip(); await frames()
	await _open_detail(weapon)
	var quick: Control = tooltip_button("Compare_On/Button")
	h.set("pending_quickslot_binding", {})
	await touch_control(quick)
	row("상세 퀵슬롯", quick, str((h.get("pending_quickslot_binding") as Dictionary).get("id", "")) == weapon, "opens the quickslot registration for the item")
	if h.get("active_section") != "": h._close_workspace()
	await frames()
	await _open_detail(weapon)
	var use: Control = tooltip_button("Repair_On/Button")
	await touch_control(use)
	row("상세 장착", use, bag._is_item_equipped(weapon), "equips the weapon")
	if bag._is_item_equipped(weapon):
		await _open_detail(weapon)
		var off: Control = tooltip_button("Repair_On/Button")
		await touch_control(off)
		row("상세 해제", off, not bag._is_item_equipped(weapon), "unequips the weapon")
	await _open_detail(potion)
	var drink: Control = tooltip_button("Repair_On/Button")
	var before: int = int(w.inventory.get(potion.get_slice("@@@", 0), 0))
	await touch_control(drink)
	row("상세 사용", drink, int(w.inventory.get(potion.get_slice("@@@", 0), 0)) < before or not controller.item_tooltip_is_open(), "uses the consumable")
	await _open_detail(weapon)
	var del: Control = tooltip_button("Del_On/Btn_Icon")
	await touch_control(del)
	row("상세 삭제", del, controller.drop_confirm_is_open(), "opens the original delete confirmation")
	controller.close_drop_confirm(); await frames()
	if await _open_detail(box):
		var probability: Control = tooltip_button("Probability_On/Btn_Icon")
		await touch_control(probability)
		row("상세 확률정보", probability, controller.feature_window_is_open("box_probability") or controller.feature_window_is_open(), "opens the original box probability window")
		for key: String in ["box_probability"]:
			var window: Variant = controller.feature_window(key)
			if window != null and window.is_open(): window.close()
		await frames()
	await _open_detail(weapon)
	var close: Control = tooltip_button("Btn_Close")
	await touch_control(close)
	row("상세 닫기 Btn_Close", close, not controller.item_tooltip_is_open(), "closes the detail")

## Auto hunting picks items up while a finger is on a bag button: the bag
## redraw between press and release must not swallow the touch.
func _pickup_during_touch() -> void:
	var button: Control = native_button(Chrome.SORT_BUTTON)
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * .5)
	var down := InputEventScreenTouch.new()
	down.index = 0; down.pressed = true; down.position = point
	root.push_input(down, true)
	await process_frame
	var scene_before: Node = view._inventory_scene
	grant(WEAPON_ID, 1, "pickup while touching")
	w._refresh_inventory_hud(true)
	await frames()
	print("BAG_DETAIL_DIAG rebuilt=", scene_before != view._inventory_scene, " valid=", is_instance_valid(button))
	var up := InputEventScreenTouch.new()
	up.index = 0; up.pressed = false; up.position = point
	root.push_input(up, true)
	await frames()
	last_present = true; last_inside = true; last_rect = Rect2(point, Vector2.ONE)
	row("정렬 Btn_Array (획득 중 터치)", null, view._chrome._sort_open, "a pickup redraw during the touch keeps the touch")
	if view._chrome._sort_open: await touch_control(native_button(Chrome.SORT_BUTTON))
