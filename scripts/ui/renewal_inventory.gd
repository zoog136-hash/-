extends "res://scripts/ui/lineage_inventory_ui.gd"
const BagUnits=preload("res://scripts/loot/carried_weight523.gd")
const CATALOG_STACK = preload("res://scripts/loot/current523_catalog_stack.gd")
const ENHANCE_STOCK = preload("res://scripts/crafting/patch523_enhance_stock.gd")
const EMPTY_ITEM_ROWS: Array = []
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const RETIRED_ITEMS = preload("res://scripts/loot/retired_runtime_items523.gd")
const SOURCE_ITEMS = preload("res://scripts/loot/patch523_monster_drops.gd")

const UI = preload("res://scripts/ui/renewal_theme.gd")
const NATIVE_BUTTON = preload("res://scripts/ui/native_touch_button.gd")
## One tap shows the item's name over its slot for about three seconds
## (user list 2026-11-21 #20) and arms its 사용/장착/해제 marker for as long.
const ITEM_NAME_DURATION_MS: int = 3000
const ORIGINAL_NAME_FONT: String = "Font/font_B.ttf"
const ITEM_NAME_GAP: float = 4.0
const ITEM_NAME_NATIVE_Z: int = 400
var item_name_hint: Label
var _line_desc:=preload("res://scripts/ui/original_ui/source_line_desc.gd").new()
## The original item information popup is showing the selected item. It is
## opened only by a long press on the slot (the original detail gesture), never
## by a single tap, and it is independent of the timed name.
var item_tooltip_open: bool = false
var item_name_reference: String = ""
var item_name_until: int = 0
var _solvent_reference: String = ""
var _solvent_method: int = 0
var controller: Node
var search_row: HBoxContainer
var lock_button: Button
var acquisition_button: Button
## 확률: the original 523 획득 가능 아이템 window for a lucky bag (its rows).
var probability_button: Button
## The last 획득처 request: {item_class_id, native (original popup result) or summary lines}.
var last_acquisition: Dictionary = {}
var sort_mode: int = 0
signal new_items_notice_changed
signal received_items(receipts: Array[Dictionary])
signal weight_display_changed
var _weight_step := Vector2i(-1, -1)
var new_items_pending: bool = false
var item_notice_revision: int = 0
var _inventory_notice_seeded: bool = false
var _item_notice_pending_update: bool = false
var _observed_inventory: Dictionary = {}
var _observed_physical_amounts: Dictionary = {}
var _bag_return_counts: Dictionary[String, int] = {}
var _bag_return_ids: Dictionary[String, int] = {}
var _bag_acquired_classes: Dictionary[String, Dictionary] = {}
var _pending_bag_returns: Array[Array] = []
var _pending_bag_acquisitions: Dictionary[String, Dictionary] = {}
var _unread_items: Dictionary = {}
var _unread_grouped_rows: Dictionary = {}
var inventory_fingerprint: int = -1
var inventory_list_rebuilds: int = 0
var inventory_grid_dirty: bool = true
var native_quantity_revision: int = 0
var native_quantity_reference: String = ""
var _published_ownership_revision: int = -1
var _published_instance_sync_key: int = 0
## Digest of the physical items at the last state publish.
var _bag_digest: int = 0
var _bag_digest_held: bool = false
var _prepared_inventory_order: Array = []
var _prepared_inventory_search: String = ""
var _prepared_inventory_category: String = ""
var _prepared_inventory_catalog: Array = []
var _prepared_inventory_catalog_size: int = -1
var native_inventory_asset_revision: int = 0
var weight_readout: Label
var weight_gauge: ProgressBar
var compact_tabs: HBoxContainer
var detail_active: bool = false
var source_detail_type: Dictionary = {}
var source_detail_safe_enhancement: Dictionary = {}
var source_detail_classes: Dictionary = {}
var detail_layout_queued: bool = false
var category_tabs: Control
var inventory_left: Control
var grid_scroll: ScrollContainer
var grid_stack: VBoxContainer
var grid_top_space: Control
var grid_bottom_space: Control
var sorted_references: Array[String] = []
var reusable_slots: Array[Button] = []
var reusable_empty_slots: Array[Panel] = []
var visible_first_row: int = -1
var slot_nodes_created: int = 0
var slot_visual_updates: int = 0
# base508 Common_Slot: Sp_SlotBg 76×76, Sp_IconSample 64×64.
# Inventory_Slot_Set: adjacent normal slot centers are 76 pixels apart.
const SLOT_PITCH: float = 76.0
const WINDOW_OVERSCAN_ROWS: int = 2
var gesture_index: int = -1
var gesture_mouse: bool = false
var gesture_distance: float = 0
var gesture_dragged: bool = false
var gesture_reference: String = ""
var gesture_button: Control
var gesture_origin: Vector2 = Vector2.ZERO
var gesture_last: Vector2 = Vector2.ZERO
var gesture_horizontal: float = 0.0
var gesture_equipping: bool = false

func _ready() -> void:
	theme = UI.make_theme()
	super._ready()
	item_grid.draw.connect(_draw_slot_recesses)
	item_grid.sort_children.connect(item_grid.queue_redraw)
	z_index = 1
	inventory_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inventory_panel.add_theme_stylebox_override("panel",UI.box(Color("17140f"),Color("514131"),2))
	var layout: VBoxContainer = inventory_panel.get_child(0)
	layout.add_theme_constant_override("separation",3)
	var header: HBoxContainer = layout.get_child(0)
	var body: HBoxContainer = layout.get_child(3)
	inventory_left = body.get_child(0)
	grid_scroll = item_grid.get_parent()
	grid_stack = VBoxContainer.new()
	grid_stack.add_theme_constant_override("separation",0)
	grid_scroll.add_child(grid_stack)
	item_grid.reparent(grid_stack)
	grid_top_space = Control.new()
	grid_top_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid_stack.add_child(grid_top_space)
	grid_stack.move_child(grid_top_space,0)
	grid_bottom_space = Control.new()
	grid_bottom_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid_stack.add_child(grid_bottom_space)
	grid_scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: _refresh_visible_window())
	grid_scroll.resized.connect(_refresh_visible_window)
	(inventory_left.get_child(1) as Control).custom_minimum_size.y = 22
	gold_label.add_theme_font_size_override("font_size",12)
	capacity_label.add_theme_font_size_override("font_size",11)
	grid_scroll.name = "InventoryGridScroll"
	grid_scroll.add_theme_stylebox_override("panel",UI.box(Color("15120f"),Color("4b3d2e"),5))
	item_grid.add_theme_constant_override("h_separation",0)
	item_grid.add_theme_constant_override("v_separation",0)
	item_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	search_row = HBoxContainer.new()
	layout.add_child(search_row)
	layout.move_child(search_row,2)
	search_line.reparent(search_row)
	search_line.custom_minimum_size = Vector2(130,32)
	search_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var clear_search := UI.button("초기화", clear_inventory_search, Vector2(56, 40))
	clear_search.name = "InventoryClearSearch"
	clear_search.set_script(NATIVE_BUTTON)
	search_row.add_child(clear_search)
	search_row.hide()
	header.hide()
	for button: Button in tab_buttons.values():
		button.custom_minimum_size = Vector2(0,32)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	category_tabs=(tab_buttons.values()[0] as Control).get_parent()
	category_tabs.add_theme_constant_override("separation",0)
	detail_panel.reparent(self)
	detail_panel.z_index = 10
	detail_panel.custom_minimum_size = Vector2(300,0)
	var detail_frame: StyleBoxFlat=UI.screen_frame()
	for side: int in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:detail_frame.set_content_margin(side,12)
	detail_panel.add_theme_stylebox_override("panel",detail_frame)
	detail_panel.minimum_size_changed.connect(_queue_detail_layout)
	detail_grade.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	detail_type.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	detail_text.set_script(UI.NATIVE_TEXT)
	detail_text.call("bind_gestures")
	var detail_stack: VBoxContainer = detail_panel.get_child(0)
	var close_row := HBoxContainer.new()
	close_row.add_child(UI.label("아이템 정보",15,UI.GOLD))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_row.add_child(spacer)
	var detail_close: Button = UI.button("닫기",close_detail,Vector2(52,44))
	detail_close.set_script(NATIVE_BUTTON)
	detail_close.name = "InventoryDetailClose"
	close_row.add_child(detail_close)
	detail_stack.add_child(close_row)
	detail_stack.move_child(close_row,0)
	UI.primary_button(detail_action)
	lock_button = UI.button("잠금",_toggle_lock,Vector2(0,44))
	lock_button.name = "InventoryLock"
	detail_stack.add_child(lock_button)
	acquisition_button = UI.button("획득처",_open_acquisition,Vector2(0,44))
	acquisition_button.name = "InventoryAcquisition523"
	acquisition_button.hide()
	detail_stack.add_child(acquisition_button)
	probability_button = UI.button("확률",_open_box_probability,Vector2(0,44))
	probability_button.name = "InventoryBoxProbability523"
	probability_button.hide()
	detail_stack.add_child(probability_button)
	weight_readout = UI.label("",11,UI.MUTED)
	layout.add_child(weight_readout)
	weight_readout.show()
	weight_gauge = ProgressBar.new()
	weight_gauge.name = "InventoryWeight"
	weight_gauge.show_percentage = false
	weight_gauge.custom_minimum_size.y = 4
	layout.add_child(weight_gauge)
	var actions := HBoxContainer.new()
	layout.add_child(actions)
	var search_button := UI.button("검색",func() -> void: search_row.visible=not search_row.visible,Vector2(64,44))
	search_button.name = "InventorySearch"
	search_button.set_script(NATIVE_BUTTON)
	actions.add_child(search_button)
	# The bag stacks items in acquisition order and never re-sorts on its own.
	# This button sorts once (grade, then name) and keeps that as the new order.
	var sort_button: Button = UI.button("정렬",sort_inventory_now,Vector2(56,44))
	sort_button.name = "InventorySort"
	sort_button.tooltip_text = "재화, 장비, 소모품, 기타 순으로 품목 번호를 정렬합니다."
	actions.add_child(sort_button)
	var detail_button: Button = UI.button("상세정보",open_selected_info,Vector2(86,44))
	var delete_button: Button=UI.button("삭제",func() -> void: request_selected_delete(),Vector2(56,44))
	delete_button.set_script(NATIVE_BUTTON)
	delete_button.name="InventoryDelete"
	actions.add_child(delete_button)
	UI.primary_button(detail_button)
	detail_button.set_script(NATIVE_BUTTON)
	detail_button.name = "InventoryDetail"
	actions.add_child(detail_button)
	actions.add_child(UI.button("장비",func() -> void: controller.show_companion_equipment(),Vector2(64,44)))
	compact_tabs = HBoxContainer.new()
	compact_tabs.hide()
	layout.add_child(compact_tabs)
	# A sibling of the scroll container: the name is not clipped by its top row.
	item_name_hint = UI.label("",14,UI.TEXT)
	item_name_hint.name = "InventoryItemName"
	item_name_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_name_hint.focus_mode = Control.FOCUS_NONE
	item_name_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item_name_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item_name_hint.add_theme_color_override("font_outline_color",Color.BLACK)
	item_name_hint.add_theme_constant_override("outline_size",4)
	item_name_hint.z_index = 20
	add_child(item_name_hint)
	_hide_item_name()
	visibility_changed.connect(_inventory_visibility_changed)
	inventory_panel.visibility_changed.connect(_inventory_visibility_changed)
	resized.connect(_reflow)
	inventory_panel.resized.connect(_reflow)
	_reflow()

## The window whose "expanded" mark sets 4 or 8 columns: the one this bag is
## mounted in. Another window taking the workspace parks this bag under Root
## while the original bag stays open; the mark is then still the workspace's.
func expand_window() -> Control:
	var window: Node = self
	for index: int in 3: window = window.get_parent() if window != null else null
	if window is Control and window.has_method("fit_viewport"): return window
	var workspace: Variant = controller.get("workspace") if is_instance_valid(controller) else null
	return workspace if is_instance_valid(workspace) and workspace is Control and workspace.has_method("fit_viewport") else null

## No button calls it: the bag always opens in 4 columns (user 2027-01-01).
## The mark is never saved.
func _toggle_expanded() -> void:
	var window: Control = expand_window()
	if window == null: return
	var expanded: bool = not window.get_meta("expanded",false)
	window.set_meta("expanded",expanded)
	window.fit_viewport()
	_reflow()

func clear_inventory_search() -> void:
	if search_line.text.is_empty():
		return
	search_line.text = ""
	search_line.text_changed.emit("")

func _reflow() -> void:
	if grid_scroll == null: return
	var width: float = inventory_panel.size.x
	# Do not infer columns from a stale container minimum after reparenting.
	var window: Node = expand_window() if is_inside_tree() else null
	item_grid.columns = 8 if window != null and window.get_meta("expanded",false) else 4
	inventory_left.show()
	var small: bool = get_window().size.x < 760
	detail_panel.position = Vector2(0 if small else -318,0 if small else -54)
	detail_panel.size = Vector2(width if small else 310,minf(508,maxf(260,inventory_panel.size.y+(0 if small else 54))))
	detail_panel.visible = detail_active and not selected_item.is_empty()
	compact_tabs.hide()
	if is_instance_valid(controller) and str(controller.get("active_section"))=="inventory":
		var host: Control=gesture_bounds()
		if host==controller.get("workspace"):
			var memory: RefCounted=controller.get("navigation_memory")
			host.call("set_back_available",detail_active or (memory!=null and memory.has_history()))
	if grid_stack != null: call_deferred("_refresh_visible_window")

func _input(_event: InputEvent) -> void:
	# PointerTransfer owns clicks, long presses, scrolling and drops together.
	pass

func _select_item(reference: String) -> void:
	gesture_dragged = false
	_acknowledge_item_notice(reference)
	var previous: String=selected_item
	super._select_item(reference)
	_refresh_slot_states([previous,reference])
	# A selection never opens details, including when changing the selected item.
	detail_active = false
	close_item_info()
	_reflow()
	_show_item_name(reference)

func _show_item_name(reference: String) -> void:
	var native: Dictionary=_native_item_name_context(reference)
	if item_name_hint == null or (not native.get("ok",false) and not slot_buttons.has(reference)):
		_hide_item_name()
		return
	var record: Dictionary = _find_item_record(reference)
	item_name_reference = reference
	item_name_hint.text = _enhanced_display_name(record,reference)
	# Original Grade.ColorID -> ColorTable of the entry's ItemClass when known.
	var original_color: Dictionary = preload("res://scripts/loot/current523_item_grade.gd").color_info({"source_grade_id":preload("res://scripts/ui/source523_item_identity.gd").grade_id(record,reference)})
	item_name_hint.add_theme_color_override("font_color",original_color.color if original_color.get("ok",false) else _grade_color(str(record.get("grade","일반"))))
	# One deadline, replaced on each click; old callbacks cannot hide a new name.
	item_name_until = Time.get_ticks_msec()+ITEM_NAME_DURATION_MS
	# Over the original bag the name uses the original slot font.
	var original_font: Variant = controller.call("original_ui_font",ORIGINAL_NAME_FONT) if native.get("ok",false) and is_instance_valid(controller) and controller.has_method("original_ui_font") else null
	if original_font is Font: item_name_hint.add_theme_font_override("font",original_font)
	else: item_name_hint.remove_theme_font_override("font")
	var source: Variant=controller.get("original_main_ui_controller") if native.get("ok",false) else null
	var tint: Color=item_name_hint.get_theme_color("font_color")
	_line_desc.present(item_name_hint,source,[tint.r8,tint.g8,tint.b8])
	set_process(true)
	_update_item_name()
	_refresh_native_actions()

## 사용 (consumables and other usable items), 장착 (equipment, ammunition)
## or 해제 (worn) while the tapped item's name is shown; "" otherwise.
func item_action_label(reference: String) -> String:
	if reference.is_empty() or reference != item_name_reference or reference != selected_item or Time.get_ticks_msec() >= item_name_until: return ""
	return item_action_kind(reference)

## A 지배석 worn in slot 2 or 3 is kept by its physical ID outside
## equipped_items; the world's own mark knows it.
func _is_item_equipped(reference: String) -> bool:
	if super._is_item_equipped(reference): return true
	var uid: String = _ref_instance_id(reference)
	var world: Node = controller.get_parent() if not uid.is_empty() and is_instance_valid(controller) else null
	if world == null or not world.has_method("_is_instance_equipped"): return false
	return world.item_instances.get(uid,{}).get("name") == _base_item_name(reference) and world._is_instance_equipped(uid)

## The 지배석 IDs of slots 2 and 3: what equipped_items does not tell a cached
## bag about its worn marks.
func extra_worn() -> Variant:
	var world: Node = controller.get_parent() if is_instance_valid(controller) else null
	var stones: Variant = world.get("domination_stones") if world != null else null
	return stones.state.get("slots") if stones is Object else null

func item_action_kind(reference: String) -> String:
	var uid: String = _ref_instance_id(reference)
	var host: Node = controller.get_parent() if is_instance_valid(controller) else null
	if not _solvent_reference.is_empty():
		if host==null or uid.is_empty() or host.item_instances.get(uid,{}).get("name")!=_base_item_name(reference):return ""
		return "용해" if SOURCE_DISSOLVE.dissolve_quote(host,[uid],_solvent_method).get("ok",false) else ""
	if _is_item_equipped(reference): return "해제"
	var record: Dictionary = _find_item_record(reference)
	if record.get("type") == "문양 재료" and is_instance_valid(host) and host.has_method("source_symbol_reward_record"):
		var entry: Dictionary = host.item_instances.get(_ref_instance_id(reference), {})
		if entry.get("name") == _base_item_name(reference) and host.growth.source523.material(entry):
			return "사용"
	if uid.is_empty() and is_instance_valid(host) and host.has_method("source_symbol_reward_record"):
		if record.get("type") == "문양 재료" and not host.growth.source523.plain_recharge(host,record).is_empty(): return "사용"
		if not CATALOG_STACK.action_record(host,record).is_empty() and CATALOG_STACK.holds_plain(host,reference): return "사용"
	elif not uid.is_empty() and is_instance_valid(host) and host.has_method("source_item_record"):
		var entry: Dictionary=host.item_instances.get(uid,{})
		if not ENHANCE_STOCK.legacy_unit(host,entry,_base_item_name(reference)).is_empty(): return "사용"
	return action_for_record(record,_base_item_name(reference),host)

## The current bag button on a resolved, unworn record (both the stock and
## original bag use this). The audit may supply an equipment slot resolver
## or use the source canonical slot, without simulating a mouse tap.
static func action_for_record(record: Dictionary, item_name: String, host: Node=null) -> String:
	if record.is_empty() or RETIRED_ITEMS.record(record) or RETIRED_ITEMS.retired_reference(item_name) or RETIRED_ITEMS.QUEST_ONLY.matches_reference(record,item_name): return ""
	var is_ammo: bool = item_name in ["화살", "총알"] or not preload("res://scripts/loot/patch523_ammo.gd").profile(record).is_empty() or not preload("res://scripts/shop/source523_ammo.gd").definition(record).is_empty()
	var equip_slot: bool
	if is_instance_valid(host) and host.has_method("_equipment_slot_for_record"):
		equip_slot=not str(host.call("_equipment_slot_for_record",record)).is_empty()
	else:
		equip_slot=str(NATIVE_FIELDS.field(record,"source_equipment_status"))=="mapped"
	if is_ammo or equip_slot: return "장착"
	# A 탐험 reward is registered in the materials slot whatever it is; its own
	# owner opens the box or says why not (expedition inventory_activation).
	if str(record.get("sourceId","")).begins_with("m523:expedition:"): return "사용"
	# The materials slot also holds original items with a direct-use owner.
	if str(record.get("slot","")) == "material" or str(record.get("type","")).ends_with("재료"):
		if material_direct_use(record):return "사용"
		return ""
	return "사용"

static func material_direct_use(record: Dictionary) -> bool:
	var smelt=preload("res://scripts/equipment523/native_smelt_input.gd")
	if smelt.known(int(record.get("source_item_class_id",0))) and not smelt.kind(record).is_empty():return true
	var category: String = str(NATIVE_FIELDS.field(record,"source_category_name"))
	if category == "ScrollEnchant":return preload("res://scripts/crafting/patch523_enhance_source_book.gd").declares_scroll(record)
	if category not in ["TeleportAmulet","Solvent"]:return false
	return preload("res://scripts/loot/current523_native_stack.gd").profile(record).get("kind") in ["teleport_location","solvent_refine"]

## The second tap on the same slot while its marker shows uses/equips it.
func item_action_armed(reference: String) -> bool:
	return not item_action_label(reference).is_empty()

## The tapped item's name is still on screen (any item, also one without a
## 사용 / 장착 action).
func item_name_is_shown() -> bool:
	return not item_name_reference.is_empty() and item_name_reference == selected_item and Time.get_ticks_msec() < item_name_until

## A second tap on an item its ItemCategory lets the player use
## (IsActivatable: 지룡의 마안 ...) while its use has no owner here: the
## client's refusal (UIErrorTextData_Korean 27138) instead of silence.
func answer_unusable_tap(reference: String) -> bool:
	if not _solvent_reference.is_empty() or reference != item_name_reference or not item_name_is_shown() or not item_action_kind(reference).is_empty(): return false
	if NATIVE_FIELDS.field(_find_item_record(reference),"source_category_is_activatable",false) != true: return false
	controller.show_message("사용할 수 없는 아이템 입니다")
	return true

func disarm_item_action() -> void:
	_hide_item_name()

func begin_solvent_target(reference: String, method: int) -> void:
	_solvent_reference=reference
	_solvent_method=method
	close_item_info()
	_hide_item_name()
	controller.show_message("용해할 아이템을 선택하시오.")

func cancel_solvent_target() -> void:
	if _solvent_reference.is_empty():return
	_solvent_reference=""
	_solvent_method=0
	_hide_item_name()

## A slot tapped while a 용해제 waits for its target. An item it cannot
## dissolve showed no marker and no message, and the 용해제 itself could not be
## put back, so every slot looked dead until the bag was closed. Say why (the
## client's UIErrorTextData_Korean 17374 / UITextData_Korean 21292); the
## 용해제 tapped again ends the choice.
func answer_solvent_tap(reference: String) -> void:
	if _solvent_reference.is_empty() or reference != selected_item: return
	if reference == _solvent_reference:
		cancel_solvent_target()
		_show_item_name(reference)
		controller.show_message("용해를 취소했습니다.")
	elif item_action_kind(reference).is_empty():
		var why: String = "장착 중인 아이템은 용해할 수 없습니다." if _is_item_equipped(reference) else "용해할 수 없는 아이템입니다."
		controller.show_message(why + " 용해제를 다시 누르면 취소합니다.")

func _source_info_record(record: Dictionary) -> Dictionary:
	if not is_instance_valid(controller): return record
	var native: Dictionary = CATALOG_STACK.native_record(controller.get_parent(),record)
	return record if native.is_empty() else native

const SOURCE_DISSOLVE = preload("res://scripts/refine523/bless_refine523_service.gd")
const SOURCE_DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
const ITEM_BOOK_SOURCE = preload("res://scripts/collections/item_book523_source.gd")
const PERIOD_ITEMS = preload("res://scripts/loot/item_period_aliases523.gd")
const INVENTORY_DELETE = preload("res://scripts/loot/inventory_item_delete.gd")

## Long press or the selected original detail button.
func open_item_info(reference: String) -> bool:
	if reference.is_empty() or not is_instance_valid(controller): return false
	if selected_item != reference: _select_item(reference)
	var original_hud: Variant = controller.get("original_main_ui_controller")
	if not is_instance_valid(original_hud) or not original_hud.has_method("try_open_item_tooltip"):
		if controller.has_method("requires_original_inventory_ui") and controller.requires_original_inventory_ui():
			controller.show_message("아이템 상세 원본 UI를 확인할 수 없습니다.")
			return false
		open_detail()
		return detail_active
	var record: Dictionary = _find_item_record(reference)
	var identity: Script = preload("res://scripts/ui/source523_item_identity.gd")
	var physical_record: Dictionary=_item_visual_record(reference,record)
	var actions: Dictionary={}
	var world: Node=controller.get_parent()
	var uid: String = _ref_instance_id(reference)
	var owned: bool = _owns_bag_reference(world,reference)
	if owned: _acknowledge_item_notice(reference)
	var locked: bool = owned and world._item_locked(_base_item_name(reference),uid)
	var restricted: bool = locked or (owned and world._item_locked(_base_item_name(reference)))
	if selected_can_delete_native():
		actions["delete"]=Callable(self,"_tooltip_delete").bind(reference)
	if owned:
		actions["locked"] = locked
		actions["lock"] = Callable(self, "_tooltip_set_lock").bind(reference, not locked)
		# Every held item can go on a quick slot; its touch then does what
		# the bag's own use does (or answers why it cannot).
		if world._quickslot_registration_error("item", reference).is_empty():
			actions["quickslot"] = Callable(self, "_tooltip_quickslot").bind(reference)
		# 사용 / 장착 / 해제: the same action the slot's second tap runs.
		var use_kind: String = item_action_kind(reference)
		if not use_kind.is_empty():
			actions["use"] = Callable(self, "_tooltip_use").bind(reference)
			actions["use_kind"] = use_kind
	var physical: Dictionary=world.item_instances.get(uid,{}) if owned else {}
	var held_record: Dictionary=physical.get("record",{})
	var held_kind: String = world._enhancement_kind_for_record(held_record)
	if not held_kind.is_empty():
		# Match the worn instance, including its actual blessing variant.
		# ItemBlessBonus is separate from the blessed rank's ItemEnchantBonus.
		var prepared: Dictionary = world._physical_enhancement_record({"instance_id":uid})
		var rank: int = int(physical.get("level", 0))
		if world.EQUIPMENT_BLESSING.is_blessed(physical,held_record):
			var blessed: Dictionary=world.PATCH523_ENHANCE.prepare(world.patch523_equipment,held_record,2)
			actions["blessing_bonus"]=world.EQUIPMENT_BLESSING.bonus_for(str(held_record.get("grade","")),held_kind,blessed)
		if prepared.get("patch523_effect_basis", {}).get("selection") == "source_exact_level":
			var effects: Dictionary=world.ENCHANT.stat_values(held_kind, rank, prepared)
			actions["accessory_enhancement" if held_kind=="accessory" else "equipment_enhancement"]=effects
			actions["accessory_invoke_text"] = world.PATCH523_EQUIPMENT_COMBAT.summary(prepared, rank)
		var rule: Dictionary=world._source_enhancement_rule(held_record,0,"normal","",physical)
		var confirmed_rule: bool=rule.get("source_rule",false) and rule.has("group") and rule.has("safe_level")
		if confirmed_rule:
			actions["safe_level"]=int(rule.safe_level)
		if not restricted and (confirmed_rule or held_record.get("source_m_native_item",false)):
			actions["enhance"]=Callable(self,"_tooltip_enhance").bind(reference)
	elif not physical.is_empty() and int(physical.get("level", 0)) > 0 and world._enhancement_kind_for_record(record) == "accessory":
		# Catalog (name-stacked) accessories keep no stored record; show the
		# same enchant rows the stat sheet applies when this unit is worn.
		var catalog_worn: Dictionary = record.duplicate()
		catalog_worn["instance_id"] = uid
		var enchant_rows: Dictionary = world.ENCHANT.stat_values("accessory", int(physical.level), world._physical_enhancement_record(catalog_worn))
		if not enchant_rows.is_empty(): actions["accessory_enhancement"] = enchant_rows
	var method: int=14 if _solvent_reference.is_empty() else _solvent_method
	if not uid.is_empty() and original_hud.has_method("dissolve_confirm_available") and original_hud.dissolve_confirm_available() and SOURCE_DISSOLVE.dissolve_quote(world,[uid],method).get("ok",false):
		actions["dissolve"]=Callable(self,"_tooltip_dissolve").bind(reference,uid)
	var information: Dictionary = _source_info_record(physical_record)
	var item_id: int=_item_class_id(information)
	if item_id>0:
		actions["acquisition"]=Callable(self,"_tooltip_acquisition").bind(reference)
		if owned and not ACQUISITION523.connected_crafts(item_id,world.crafting.recipes).is_empty():
			actions["craft"]=Callable(self,"_tooltip_craft").bind(reference,item_id)
	var held_class_id: int=_item_class_id(held_record)
	if held_class_id>0 and held_record.get("source_m_native_item",false) and original_hud.has_method("feature_window_available"):
		var book: RefCounted=world.item_book523
		var requirements: Array=[]
		for id: int in PERIOD_ITEMS.source_ids(held_class_id):
			requirements.append_array(SOURCE_DEFINITIONS.related("ItemBookItem","ItemClassID",id).filter(func(row: Dictionary) -> bool:return ITEM_BOOK_SOURCE.takes(int(row.ID))))
		if not requirements.is_empty() and original_hud.feature_window_available("item_book"):
			var register: bool=not restricted and book.can_offer_bag_registration(held_class_id,uid,requirements)
			var access: String="registration" if register else "collection"
			actions[access]=Callable(self,"_tooltip_registration").bind(reference,held_class_id,uid,register)
	if BOX_PROBABILITY.has_probability(information) and original_hud.has_method("feature_window_available") and original_hud.feature_window_available("box_probability"):
		var host: Node=controller.get_parent()
		if BOX_PROBABILITY.disclosed(information,int(host.BASE508.source_class_id(str(host.job_class)))):
			actions["probability"]=Callable(self,"_tooltip_probability").bind(reference,_item_class_id(information))
	var opened: Variant = original_hud.call("try_open_item_tooltip",reference,_enhanced_display_name(record,reference),identity.item_class_id(information,reference),identity.grade_id(information,reference),information,actions)
	item_tooltip_open = opened is Dictionary and opened.get("ok",false)
	if item_tooltip_open: _hide_item_name()
	elif controller.has_method("requires_original_inventory_ui") and controller.requires_original_inventory_ui():
		controller.show_message("아이템 상세 원본 UI를 확인할 수 없습니다.")
	return item_tooltip_open

func _tooltip_delete(reference: String) -> Dictionary:
	return request_selected_delete() if _owns_open_item_tooltip(reference) else {"ok":false}

func _tooltip_set_lock(reference: String, locked: bool) -> Dictionary:
	if not _owns_open_item_tooltip(reference):
		return {"ok":false}
	return {"ok":_set_selected_lock(reference, locked)}

func _tooltip_quickslot(reference: String) -> Dictionary:
	if not _owns_open_item_tooltip(reference) or not _owns_bag_reference(controller.get_parent(), reference): return {"ok":false}
	close_item_info()
	quickslot_requested.emit(reference)
	return {"ok":true}

func _tooltip_use(reference: String) -> Dictionary:
	if not _owns_open_item_tooltip(reference) or not _owns_bag_reference(controller.get_parent(), reference): return {"ok":false}
	if item_action_kind(reference).is_empty(): return {"ok":false}
	close_item_info()
	_activate_selected()
	return {"ok":true}

func _tooltip_dissolve(reference: String, uid: String) -> Dictionary:
	if not _owns_open_item_tooltip(reference): return {"ok":false}
	return _open_dissolve_confirmation(uid)

func _open_dissolve_confirmation(uid: String) -> Dictionary:
	var world: Node = controller.get_parent()
	var finished := func(result: Dictionary) -> void:
		if is_instance_valid(controller):
			controller.show_message(preload("res://scripts/ui/original_ui/source_main_dissolve_popup.gd").result_text(result))
	var native: Dictionary = controller.original_main_ui_controller.try_open_dissolve_confirm(world,[uid],finished,_solvent_reference)
	if native.get("handled",false):
		close_item_info()
		cancel_solvent_target()
	else:
		controller.show_message(str(native.get("reason","원본 용해 확인창을 열 수 없습니다.")))
	return native

func _tooltip_enhance(reference: String) -> Dictionary:
	if not _owns_open_item_tooltip(reference) or not _owns_bag_reference(controller.get_parent(),reference): return {"ok":false}
	return controller.open_bag_item_enhancement(reference)

func _tooltip_registration(reference: String, item_class_id: int, uid: String, register: bool) -> Dictionary:
	if not _owns_open_item_tooltip(reference) or not _owns_bag_reference(controller.get_parent(),reference):return {"ok":false}
	var native: Dictionary=controller.open_bag_item_collection(item_class_id,uid,register)
	if native.get("handled",false):close_item_info()
	return native

func _owns_bag_reference(world: Node, reference: String) -> bool:
	var name_value := _base_item_name(reference)
	var uid := _ref_instance_id(reference)
	return int(world.inventory.get(name_value, 0)) > 0 and (uid.is_empty() or world.item_instances.get(uid, {}).get("name") == name_value)

func _owns_open_item_tooltip(reference: String) -> bool:
	if not item_tooltip_open or reference != selected_item or not is_instance_valid(controller):
		return false
	var original_hud: Variant = controller.get("original_main_ui_controller")
	return is_instance_valid(original_hud) and original_hud.item_tooltip_is_open() and original_hud.item_tooltip().reference == reference

func _tooltip_acquisition(reference: String) -> Dictionary:
	if reference!=selected_item:return {"ok":false}
	# The original panel stands beside the open detail. A blessing recipe or
	# an item that is only crafted opens the list with the recipes.
	var ui: Variant=controller.get("original_main_ui_controller")
	if _owns_open_item_tooltip(reference) and controller.get_parent().accessory_blessing_recipe(reference).is_empty():
		var id: int=_item_class_id(_source_info_record(_item_visual_record(reference,_find_item_record(reference))))
		var shown: Dictionary=ui.item_tooltip().toggle_drop_info(id,controller)
		if shown.get("handled",false):
			last_acquisition={"item_class_id":id,"native":shown}
			return shown
	close_item_info()
	_open_acquisition()
	return {"ok":true}

func _tooltip_craft(reference: String, item_class_id: int) -> Dictionary:
	if not _owns_open_item_tooltip(reference):return {"ok":false}
	var world: Node=controller.get_parent()
	var item: Dictionary=_source_info_record(_item_visual_record(reference,_find_item_record(reference)))
	if not _owns_bag_reference(world,reference) or _item_class_id(item)!=item_class_id:return {"ok":false}
	var links: Array[Dictionary]=ACQUISITION523.connected_crafts(item_class_id,world.crafting.recipes)
	if links.is_empty():
		controller.show_message("현재 열 수 있는 제작식이 없습니다.")
		return {"ok":false}
	var opened: Dictionary=controller.open_item_acquisition523(item_class_id,_enhanced_display_name(item,reference),"",links)
	if opened.get("handled",false):close_item_info()
	else:controller.show_message("제작식 목록을 열 수 없습니다.")
	return opened

func _tooltip_probability(reference: String, item_class_id: int) -> Dictionary:
	if not item_tooltip_open or selected_item!=reference:return {"ok":false}
	var host: Node=controller.get_parent()
	var name_value: String=_base_item_name(reference)
	var uid: String=_ref_instance_id(reference)
	if int(host.inventory.get(name_value,0))<=0:return {"ok":false}
	var physical: Dictionary=host.item_instances.get(uid,{})
	if not uid.is_empty() and physical.get("name")!=name_value:return {"ok":false}
	var item: Dictionary=_source_info_record(_find_item_record(reference) if uid.is_empty() else physical.get("record",{}))
	var class_id: int=int(host.BASE508.source_class_id(str(host.job_class)))
	if _item_class_id(item)!=item_class_id or not BOX_PROBABILITY.disclosed(item,class_id):return {"ok":false}
	var native: Dictionary=controller.original_main_ui_controller.try_open_overlay_window("box_probability",[item,class_id])
	if native.get("handled",false):close_item_info()
	return native

func request_selected_delete() -> Dictionary:
	if not is_instance_valid(controller) or controller.get_parent()==null:return {"ok":false}
	_hide_item_name()
	close_item_info()
	return controller.get_parent().request_inventory_delete(selected_item)

func selected_can_delete_native() -> bool:
	if selected_item.is_empty() or not is_instance_valid(controller):return false
	var world: Node=controller.get_parent()
	return is_instance_valid(world) and world.has_method("request_inventory_delete") and INVENTORY_DELETE.quote(world,selected_item).get("ok",false)

func close_item_info() -> void:
	if not item_tooltip_open: return
	item_tooltip_open = false
	var original_hud: Variant = controller.get("original_main_ui_controller") if is_instance_valid(controller) else null
	if is_instance_valid(original_hud) and original_hud.has_method("close_item_tooltip"): original_hud.call("close_item_tooltip")

func _refresh_native_actions() -> void:
	if is_instance_valid(controller) and controller.has_method("original_inventory_refresh_actions"): controller.call("original_inventory_refresh_actions")

func _hide_item_name() -> void:
	var was_armed: bool = not item_name_reference.is_empty()
	item_name_reference = ""
	item_name_until = 0
	if item_name_hint != null: item_name_hint.hide()
	set_process(false)
	if was_armed: _refresh_native_actions()
	# Deliberately do not clear selected_item or its highlighted item border.

func _inventory_visibility_changed() -> void:
	var native_open: bool=is_instance_valid(controller) and controller.has_method("original_inventory_is_open") and controller.call("original_inventory_is_open")
	if (not is_visible_in_tree() or not inventory_panel.is_visible_in_tree()) and not native_open:
		_hide_item_name()
		close_item_info()
		detail_active = false
		detail_panel.hide()
	elif inventory_grid_dirty or _fallback_model_inputs_changed():
		# show_inventory also refreshes synchronously. Defer this fallback so
		# revealing an ancestor flushes pending data without a double build.
		_flush_pending_inventory_grid.call_deferred()

func _flush_pending_inventory_grid() -> void:
	if inventory_panel.is_visible_in_tree() and (inventory_grid_dirty or _fallback_model_inputs_changed()):
		_paint_inventory_grid()

func _process(_delta: float) -> void:
	_update_item_name()

func _update_item_name() -> void:
	if item_name_reference.is_empty(): return
	var native: Dictionary=_native_item_name_context(item_name_reference)
	var native_active: bool=native.get("ok",false)
	if Time.get_ticks_msec() >= item_name_until or (not native_active and not inventory_panel.is_visible_in_tree()) or selected_item != item_name_reference or (not native_active and not slot_buttons.has(item_name_reference)):
		_hide_item_name()
		return
	# Resolve the current button by physical reference after sort/equip/redraw.
	var button: Control = native.control if native_active else slot_buttons[item_name_reference] as Control
	if not is_instance_valid(button) or not button.is_visible_in_tree():
		_hide_item_name()
		return
	var slot_rect: Rect2 = button.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,button.size)
	var scroll: Control=native.scroll if native_active else grid_scroll
	var scroll_rect: Rect2 = scroll.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,scroll.size)
	# A scrolled-out/clipped slot must not leave a floating name over another row.
	if not scroll_rect.grow(1.0).encloses(slot_rect):
		item_name_hint.hide()
		return
	# The original bag hides this bag's workspace, so the same label is drawn
	# from the HUD canvas over the tapped original slot (TWILIGHT's single-tap
	# name, not the original ToolTip header); it returns here otherwise.
	if item_tooltip_open:
		item_name_hint.hide()
		return
	_host_item_name(native.get("host") as Control if native_active else self)
	var inverse: Transform2D = (item_name_hint.get_parent() as CanvasItem).get_global_transform_with_canvas().affine_inverse()
	var local_slot: Rect2 = inverse*slot_rect
	var viewport_bounds: Rect2 = inverse*get_viewport_rect()
	var font: Font = item_name_hint.get_theme_font("font")
	var font_size: int = item_name_hint.get_theme_font_size("font_size")
	var natural_width: float = font.get_string_size(item_name_hint.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x+12.0
	var label_width: float = minf(natural_width,maxf(1.0,viewport_bounds.size.x-16.0))
	item_name_hint.size = Vector2(label_width,0)
	item_name_hint.size.y = item_name_hint.get_minimum_size().y
	item_name_hint.position = Vector2(
		clampf(local_slot.get_center().x-label_width*0.5,viewport_bounds.position.x+8.0,viewport_bounds.end.x-label_width-8.0),
		local_slot.position.y-item_name_hint.size.y-ITEM_NAME_GAP)
	item_name_hint.visible = item_name_hint.position.y >= viewport_bounds.position.y
	if native_active:
		_line_desc.position_at(item_name_hint,controller.original_main_ui_controller,local_slot,viewport_bounds,ITEM_NAME_GAP)
	else:
		_line_desc.reset(item_name_hint)

func _host_item_name(host: Control) -> void:
	if not is_instance_valid(host):host=self
	if item_name_hint.get_parent()!=host:item_name_hint.reparent(host,false)
	var native_host: bool=host!=self
	# Above every original window (their coordinates root draws at z 35 + 150).
	item_name_hint.z_as_relative=not native_host
	item_name_hint.z_index=ITEM_NAME_NATIVE_Z if native_host else 20

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE and item_name_hint!=null and is_instance_valid(item_name_hint) and item_name_hint.get_parent()!=self:
		item_name_hint.queue_free()

func _native_item_name_context(reference: String) -> Dictionary:
	if not is_instance_valid(controller) or not controller.has_method("original_inventory_name_hint_context"):return {}
	var context: Variant=controller.call("original_inventory_name_hint_context",reference)
	if not context is Dictionary or not context.get("ok",false):return {}
	if not context.get("control") is Control or not is_instance_valid(context.control) or not context.get("scroll") is Control or not is_instance_valid(context.scroll):return {}
	return context

func close_detail() -> void:
	# Shared existing close behavior; selection/query/locks and saves stay intact.
	detail_active=false
	_reflow()

func open_selected_info() -> void:
	open_item_info(selected_item)

func open_detail() -> void:
	if selected_item.is_empty(): return
	if is_instance_valid(controller) and controller.has_method("requires_original_inventory_ui") and controller.requires_original_inventory_ui():
		open_item_info(selected_item)
		return
	_hide_item_name()
	detail_active = true
	_refresh_detail(selected_item)
	_reflow()
	_queue_detail_layout()

## For a native open, establish the same host width and gesture state without
## building the discarded legacy slots. The failure path calls show_inventory.
func prepare_native_inventory() -> void:
	cancel_solvent_target()
	gesture_dragged = false
	inventory_panel.hide()
	_reflow()

func show_inventory() -> void:
	gesture_dragged = false
	inventory_panel.visible = true
	# Showing the existing fallback window does not itself mutate ownership.
	# Still repaint the current viewport (ancestor, size or scroll may change).
	if inventory_panel.is_visible_in_tree(): _paint_inventory_grid()
	else: _reflow()

func _toggle_lock() -> void:
	_set_selected_lock(selected_item, not bool(character_state.get("item_locks", {}).get(selected_item, false)))

func _set_selected_lock(reference: String, locked: bool) -> bool:
	if not is_instance_valid(controller) or reference.is_empty() or reference != selected_item:
		return false
	var world := controller.get_parent()
	if not _owns_bag_reference(world, reference):
		return false
	# An explicit lock operation is not the second tap that activates the
	# selected item. Keep the selection border, but clear Use/Equip arming.
	disarm_item_action()
	world._set_item_locked(reference, locked)
	if not _owns_bag_reference(world, reference):
		# The existing stack merge can absorb a receipt after its lock changes.
		close_item_info()
		if selected_item == reference: selected_item = ""
		if detail_active: close_detail()
		return true
	_refresh_detail(reference)
	if _owns_open_item_tooltip(reference): open_item_info(reference)
	return true

func _slot_style_for_grade(grade: String, selected: bool) -> StyleBoxFlat:
	var style: StyleBoxFlat = UI.item_frame(grade,selected)
	if selected:
		style.set_border_width_all(2)
		style.border_color = _grade_color(grade).lightened(0.25)
		style.bg_color = style.bg_color.lightened(0.08)
	# Keep the existing flat grade/selection border above the grid's batched
	# inset texture. Hover/press tint it without covering the slot relief.
	style.bg_color.a = .12 if selected else .035
	return style

func _find_item_record(item_name: String) -> Dictionary:
	var instance_id: String = _ref_instance_id(item_name)
	if instance_id != "":
		var all_instances: Variant = character_state.get("item_instances", {})
		if all_instances is Dictionary:
			var item_data: Variant = (all_instances as Dictionary).get(instance_id, {})
			if item_data is Dictionary:
				var identified: Variant = (item_data as Dictionary).get("record", {})
				if identified is Dictionary and not (identified as Dictionary).is_empty() and str((identified as Dictionary).get("name", "")) == _base_item_name(item_name):
					return identified as Dictionary
	return super._find_item_record(item_name)

func _icon_for_reference(record: Dictionary, name_value: String, item_reference: String) -> Texture2D:
	return UI.item_icon(record, name_value, item_image_index.get("아이템", {}))

func _grade_color(value: String) -> Color:
	return UI.grade(value)

func set_catalog_data(data: Dictionary, images: Dictionary) -> void:
	native_inventory_asset_revision += 1
	super.set_catalog_data(data,images)

func set_inventory(value: Dictionary) -> void:
	var has_acquisition_event: bool = _publish_bag_notice_events()
	if not _inventory_notice_seeded or inventory != value or has_acquisition_event:
		_queue_item_notice_update()
	var shown: String = selected_item if item_tooltip_open and _owns_open_item_tooltip(selected_item) else ""
	super.set_inventory(value)
	var host: Node = controller.get_parent() if is_instance_valid(controller) else null
	_published_ownership_revision = -1
	_published_instance_sync_key = 0
	if is_instance_valid(host) and host.has_method("_commit_native_play_use_items") and is_same(value, host.inventory) \
			and is_same(character_state.get("item_instances"), host.item_instances):
		_published_ownership_revision = host.ownership_revision
		_published_instance_sync_key = host._instance_sync_key
	# The last one of the shown item was used or taken from behind its detail
	# (AUTO 물약): the detail goes with it.
	if shown.is_empty() or _owns_bag_reference(host, shown): return
	close_item_info()
	if selected_item == shown: selected_item = ""

## A repeat-skill shot debited only a counted arrow stack: `before` is the
## owner's revision right before that debit. When this bag was published at
## that revision, the physical items are the published ones and their digest
## (a walk over the whole bag per shot) is kept for the coming publish.
## Every other edit moves the revision, and the digest is taken again.
func hold_bag_digest(before: int) -> void:
	var host: Node = controller.get_parent() if is_instance_valid(controller) else null
	_bag_digest_held = is_instance_valid(host) and before >= 0 and _published_ownership_revision == before \
		and _published_instance_sync_key == host._instance_sync_key and is_same(character_state.get("item_instances"), host.item_instances)

## The same debit without a publish of the bag: only its count moves. An open
## bag draws its rows, so it takes the ordinary way.
func take_counted_arrows(ammo: String, before: int) -> bool:
	hold_bag_digest(before)
	var held: bool = _bag_digest_held
	_bag_digest_held = false
	var host: Node = controller.get_parent() if is_instance_valid(controller) else null
	if not held or inventory_panel.is_visible_in_tree() or not inventory.has(ammo): return false
	inventory[ammo] = int(host.inventory.get(ammo, 0))
	_published_ownership_revision = host.ownership_revision
	_request_state_view_refresh()
	return true

## The owner proved that the bag published under `before` is as good as walked
## under `after` (world._adopt_untouched_sync), or that its revision moved
## without the bag (world.keep_published_bag).
func carry_sync_key(before: int, after: int) -> void:
	if _published_instance_sync_key == before and before != 0: _published_instance_sync_key = after

func carry_revision(before: int, after: int) -> void:
	if _published_ownership_revision == before and before >= 0: _published_ownership_revision = after

func release_bag_digest() -> void:
	_bag_digest_held = false

## The native owner just debited one unit from a retained, ungrouped row.
## Reuse the current order and notice inputs only from the preceding publish.
func publish_counted_debit(state: Dictionary, updates: Dictionary, committed: Dictionary, change: Dictionary) -> bool:
	if _published_ownership_revision != change.before or _published_instance_sync_key != change.before_sync \
			or _item_notice_pending_update or not _inventory_notice_seeded \
			or not _pending_bag_acquisitions.is_empty() or not _pending_bag_returns.is_empty() \
			or not is_same(character_state, state) or not is_same(state.get("item_instances"), change.before_instances) \
			or not is_same(_observed_inventory, inventory):
		return false
	var visible_bag: bool = inventory_panel.is_visible_in_tree()
	if visible_bag and (inventory_grid_dirty or _fallback_model_inputs_changed()): return false
	var name_value: String = change.name
	var uid: String = change.id
	var reference: String = name_value + "@@@" + uid
	if _grouped_bag_references.has(reference) or _grouped_reward_amounts.has(reference): return false
	var before: Dictionary = change.before_instances.get(uid, {})
	var row: Dictionary = updates.item_instances.get(uid, {})
	var count: int = int(committed.get(name_value, 0))
	var amount: int = _owned_slot_amount(row)
	if count <= 0 or inventory.get(name_value, 0) != change.before_count or count != int(change.before_count) - 1 \
			or row.get("name") != name_value or before.get("name") != name_value \
			or _observed_physical_amounts.get(reference, 0) != _owned_slot_amount(before) \
			or amount < 1 or amount != _owned_slot_amount(before) - 1:
		return false
	inventory[name_value] = count
	_observed_physical_amounts[reference] = amount
	state.merge(updates, true)
	_refresh_weight()
	inventory_fingerprint = -1 # Next ordinary publish must check the full layout.
	_published_ownership_revision = change.after
	_published_instance_sync_key = change.after_sync
	native_quantity_reference = reference
	native_quantity_revision += 1
	if visible_bag:
		var button: Button = slot_buttons.get(reference)
		if is_instance_valid(button): _bind_reusable_slot(button, reference)
		if selected_item == reference: _refresh_detail(reference)
	return true

func _queue_item_notice_update() -> void:
	if _item_notice_pending_update: return
	_item_notice_pending_update = true
	_update_item_notices.call_deferred()

## A committed withdrawal or the player's own drop returns goods they
## already acquired. Subtract only those units from the next bag publish.
func note_bag_return(item_name: String, quantity: int, physical_id: String) -> void:
	if _inventory_notice_seeded and quantity > 0:
		_pending_bag_returns.append([item_name,quantity,physical_id])

## Called after the original reward or floor owner commits to the bag.
func note_bag_acquisition(item_name: String, source_class: int) -> void:
	if not _inventory_notice_seeded or source_class<=0 or WALLET_ONLY.has(item_name): return
	(_pending_bag_acquisitions.get_or_add(item_name,{}) as Dictionary)[source_class] = true

## Pickup schedules the next bag publication. An old deferred redraw may
## still run first, so it must only consume events from its own publication.
func _publish_bag_notice_events() -> bool:
	if _pending_bag_returns.is_empty() and _pending_bag_acquisitions.is_empty(): return false
	for entry: Array in _pending_bag_returns:
		var item_name: String = entry[0]
		var amount: int = entry[1]
		var physical_id: String = entry[2]
		_bag_return_counts[item_name] = _bag_return_counts.get(item_name,0) + amount
		if not physical_id.is_empty(): _bag_return_ids[physical_id] = _bag_return_ids.get(physical_id,0) + amount
	for item_name: String in _pending_bag_acquisitions:
		var received: Dictionary = _bag_acquired_classes.get_or_add(item_name,{})
		received.merge(_pending_bag_acquisitions[item_name],true)
	_pending_bag_returns.clear()
	_pending_bag_acquisitions.clear()
	return true

func _update_item_notices() -> void:
	if not _item_notice_pending_update: return
	_item_notice_pending_update = false
	# Live physical rows may already contain the pickup, while the bag counts
	# still describe the previous frame. Wait for their common publication.
	if not _pending_bag_acquisitions.is_empty() or not _pending_bag_returns.is_empty(): return
	# A committed transaction can publish counts before its full HUD state and
	# fold native stacks in that same transaction. Compare the final inputs once.
	var gains: Dictionary = {}
	var notices: Array[Dictionary] = []
	var grouped: Dictionary = {}
	if _inventory_notice_seeded:
		for name: String in inventory:
			if WALLET_ONLY.has(name): continue
			var net := int(inventory[name]) - int(_observed_inventory.get(name,0)) - int(_bag_return_counts.get(name,0))
			if net > 0: gains[name] = net
	var host: Node = controller.get_parent() if is_instance_valid(controller) else null
	var instances: Dictionary = host.item_instances if is_instance_valid(host) and host.has_method("_sync_item_instances") else character_state.get("item_instances",{})
	var physical_amounts: Dictionary = {}
	var physical_names: Dictionary = {}
	var changed: bool = false
	var exact_gain: bool = false
	# Only a stack the bag did not hold before is new (user rule 2026-12-08):
	# more of an existing stack (pickup, purchase, craft, reward) is not.
	var candidates: Array[String] = []
	for id: String in instances:
		var physical: Dictionary = instances[id]
		var name: String = str(physical.get("name",""))
		if int(inventory.get(name,0)) <= 0 or WALLET_ONLY.has(name): continue
		var reference: String = name+"@@@"+id
		var amount: int = _owned_slot_amount(physical)
		physical_amounts[reference] = amount
		physical_names[name] = true
		var before: int = int(_observed_physical_amounts.get(reference,0))
		var delta: int = amount - before - _bag_return_ids.get(id,0)
		if delta <= 0: continue
		var acquired: bool = gains.has(name)
		if _bag_acquired_classes.has(name):
			var source_class: int = int(physical.get("record",{}).get("source_item_class_id",0))
			acquired = _bag_acquired_classes[name].has(source_class)
		# This is the same post-commit publication that already knows the
		# exact UID, old amount and returns. Include additions to existing
		# piles, but never turn a lock change or receipt fold into loot.
		if acquired and physical.get("record") is Dictionary:
			var record: Dictionary = physical.get("record",{})
			var item_id := int(record.get("source_item_class_id",0))
			# An exact committed class may replace a different class with
			# the same label and unchanged name total. Never infer that
			# replacement from a receipt-ID change alone.
			var units := int(gains.get(name, delta if _bag_acquired_classes.has(name) else 0))
			if item_id > 0 and units > 0:
				var count := mini(delta, units)
				gains[name] = units - count
				const NativeStack = preload("res://scripts/loot/current523_native_stack.gd")
				var source: Dictionary = physical.get(NativeStack.RECEIPT,{})
				var bless := int(source.get("bless_raw",record.get("source_bless_raw",1)))
				match physical.get("bless_state",""):
					"blessed": bless=2
					"cursed": bless=3
					"normal": bless=1
				var enchant := int(physical.get("level",0))
				var key := [item_id, name, enchant, bless]
				if not grouped.has(key):
					grouped[key] = {"id":item_id,"name":name,"record":record,"amount":0,
						"enchant":enchant,"bless_raw":bless}
					notices.append(grouped[key])
				grouped[key].amount += count
		if before == 0 and acquired: candidates.append(reference)
	if not candidates.is_empty():
		# A new receipt shown inside a row the bag already held (a grouped
		# reward stack, or a book stack shown by name) is more of that row.
		_inventory_entries()
		for reference: String in candidates:
			var row: String = str(_grouped_bag_references.get(reference,reference))
			if row != reference and (int(_observed_physical_amounts.get(row,0)) > 0 or int(_observed_inventory.get(row,0)) > 0): continue
			exact_gain = true
			if not _unread_items.has(reference):
				_unread_items[reference] = true
				changed = true
	for name: String in gains:
		if physical_names.has(name) or int(_observed_inventory.get(name,0)) > 0: continue
		exact_gain = true
		if not _unread_items.has(name):
			_unread_items[name] = true
			changed = true
	for reference: String in _unread_items.keys():
		var retained: bool = int(inventory.get(reference,0)) > 0 and not physical_names.has(reference)
		if not retained and int(physical_amounts.get(reference,0)) <= 0:
			_unread_items.erase(reference)
			changed = true
	_bag_return_counts.clear()
	_bag_return_ids.clear()
	_bag_acquired_classes.clear()
	_observed_inventory = inventory
	_observed_physical_amounts = physical_amounts
	_inventory_notice_seeded = true
	if not notices.is_empty(): received_items.emit(notices)
	if changed:
		_project_grouped_item_notices()
		item_notice_revision += 1
	if exact_gain and not new_items_pending:
		new_items_pending = true
		new_items_notice_changed.emit()

func _project_grouped_item_notices() -> void:
	_unread_grouped_rows.clear()
	for reference: String in _unread_items:
		if _grouped_bag_references.has(reference):
			_unread_grouped_rows[_grouped_bag_references[reference]] = true

func is_bag_item_new(reference: String) -> bool:
	return _unread_items.has(reference) or _unread_grouped_rows.has(reference)

func _acknowledge_item_notice(reference: String) -> void:
	_update_item_notices()
	if not is_bag_item_new(reference): return
	for unread: String in _unread_items.keys():
		if unread == reference or _grouped_bag_references.get(unread) == reference:
			_unread_items.erase(unread)
	_project_grouped_item_notices()
	item_notice_revision += 1

func acknowledge_new_items() -> void:
	_update_item_notices()
	if not new_items_pending:return
	new_items_pending=false
	new_items_notice_changed.emit()

func reset_new_items_notice() -> void:
	# Save restore can replace the manual order without changing any count
	# or physical receipt. Invalidate once here, including a parked 523 bag.
	inventory_grid_dirty = true
	_item_notice_pending_update = false
	_inventory_notice_seeded=false
	_observed_inventory = {}
	_observed_physical_amounts.clear()
	_bag_return_counts.clear()
	_bag_return_ids.clear()
	_bag_acquired_classes.clear()
	_pending_bag_returns.clear()
	_pending_bag_acquisitions.clear()
	if not _unread_items.is_empty(): item_notice_revision += 1
	_unread_items.clear()
	_unread_grouped_rows.clear()
	acknowledge_new_items()

func set_character_state(value: Dictionary) -> void:
	if not (_bag_digest_held and is_same(value.get("item_instances"), character_state.get("item_instances"))):
		_bag_digest = preload("res://scripts/loot/bag_digest.gd").of(value.get("item_instances",{}))
	var fingerprint: int = hash([value.get("equipped_items",{}),value.get("equipped_ammo",""),value.get("enhancement_levels",{}),_bag_digest,value.get("item_locks",{}),extra_worn()])
	character_state = value
	gold_label.text = "아데나  "+_format_number(int(value.get("gold",0)))
	_refresh_weight()
	if fingerprint == inventory_fingerprint:
		return
	inventory_fingerprint = fingerprint
	_queue_item_notice_update()
	_grouped_reward_amounts.clear()
	_request_state_view_refresh()

func _fallback_model_inputs_changed() -> bool:
	# Save loads or tools can replace stored order or change these controls
	# without a bag event. Use exact comparison, never a hash-only verdict.
	var current_order: Variant = _order_store().get("inventory_order", [])
	var current_catalog: Array = catalog_data.get("아이템", EMPTY_ITEM_ROWS)
	return sort_mode != 0 or _prepared_inventory_order != current_order or _prepared_inventory_category != category_filter \
		or not is_same(_prepared_inventory_catalog, current_catalog) or _prepared_inventory_catalog_size != current_catalog.size() \
		or _prepared_inventory_search != _inventory_search()

func _inventory_search() -> String:
	return search_line.text.strip_edges().to_lower() if search_line != null else ""

func _refresh_inventory_grid() -> void:
	inventory_grid_dirty = true
	_paint_inventory_grid()

## Navigation has written its filter, sort and selection controls. Revalidate
## those model inputs, but don't scan the full bag just to restore selection.
func repaint_restored_inventory_view() -> void:
	_paint_inventory_grid()

func _paint_inventory_grid() -> void:
	# Gameplay and the shop still receive fresh inventory/state while hidden;
	# only the expensive slot controls and item visuals wait for an open bag.
	if item_grid == null or inventory_panel == null or not inventory_panel.is_visible_in_tree():
		return
	var old_scroll: int = grid_scroll.scroll_vertical if grid_scroll != null else 0
	if not inventory_grid_dirty and _fallback_model_inputs_changed(): inventory_grid_dirty = true
	prepare_source_inventory_model()
	visible_first_row = -1
	_refresh_visible_window()
	_refresh_weight()
	_reflow()
	if grid_scroll != null: grid_scroll.set_deferred("scroll_vertical",old_scroll)

## Use the rows just produced while preparing the owner model. If already
## prepared, rebuild the ownership read exactly as before: no persistent
## transaction/selection cache can admit a stale physical reference.
func source_inventory_entries_for_view() -> Array[Dictionary]:
	_update_item_notices()
	var prepared: Variant=prepare_source_inventory_model(true)
	return prepared if prepared is Array else _inventory_entries()

func _inventory_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = super._inventory_entries()
	_project_grouped_item_notices()
	return entries

func prepare_source_inventory_model(native_view: bool = false) -> Variant:
	# The same owner reference/filter/order producer can serve a native CSB
	# while these older controls are hidden. Keep its existing UI preference
	# normalization; do not duplicate filters/order or rebuild another grid.
	if not inventory_grid_dirty:return null
	inventory_grid_dirty = false
	inventory_list_rebuilds += 1
	var search: String = _inventory_search()
	sorted_references.clear()
	var entries: Array[Dictionary] = _inventory_entries()
	if sort_mode != 0:
		# Older capture tests set sort_mode directly; apply it once as the stored order.
		_store_sorted_order(entries, sort_mode)
		sort_mode = 0
	var ordered: Array[String] = _acquisition_order(entries)
	if native_view and category_filter == "전체" and search.is_empty():
		# Every row passes the default filter without reading its item record.
		# A cold 523 catalog lookup per *offscreen* row adds no information;
		# visible slots still resolve their exact records and original icons.
		sorted_references.append_array(ordered)
	else:
		for reference: String in ordered:
			var name: String = _base_item_name(reference)
			var record: Dictionary = _find_item_record(reference)
			if _matches_category(record,name) and (search.is_empty() or _display_item_name(record,reference).to_lower().contains(search)):
				sorted_references.append(reference)
	# Acquisition order can normalize the saved array while preparing rows.
	# Keep a detached snapshot so an in-place external edit is also detected.
	var kept_order: Variant = _order_store().get("inventory_order", [])
	_prepared_inventory_order = kept_order.duplicate() if kept_order is Array else []
	_prepared_inventory_search = search
	_prepared_inventory_category = category_filter
	_prepared_inventory_catalog = catalog_data.get("아이템", EMPTY_ITEM_ROWS)
	_prepared_inventory_catalog_size = _prepared_inventory_catalog.size()
	capacity_label.text = "%d / %d" % [entries.size(),_slot_capacity()]
	return entries

func _new_reusable_slot() -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(76,76)
	button.text = ""
	button.tooltip_text = ""
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.pressed.connect(func() -> void: _select_item(str(button.get_meta("reference",""))))
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(6,6)
	icon.size = Vector2(64,64)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(icon)
	var badge := UI.label("",12,UI.GOLD)
	badge.name = "Level"
	badge.position = Vector2(5,2)
	button.add_child(badge)
	var count := UI.label("",12,UI.TEXT)
	count.name = "Count"
	count.position = Vector2(33,49)
	count.size = Vector2(36,20)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.add_child(count)
	var lock := TextureRect.new()
	lock.name = "InventoryLocked"
	lock.texture = UI.icon("lock")
	lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock.size = Vector2(18,18)
	lock.position = Vector2(4,48)
	button.add_child(lock)
	slot_nodes_created += 1
	return button

func _exit_tree() -> void:
	# Offscreen pooled controls have no parent; release them with the inventory.
	for button: Button in reusable_slots:
		if is_instance_valid(button) and button.get_parent()==null:button.free()
	for empty: Panel in reusable_empty_slots:
		if is_instance_valid(empty) and empty.get_parent()==null:empty.free()

func _bind_reusable_slot(button: Button,reference: String) -> void:
	var item_name: String = _base_item_name(reference)
	var record: Dictionary = _find_item_record(reference)
	var grade: String = str(record.get("grade","일반"))
	var level: int = _enhance_level(reference)
	var equipped: bool = _is_item_equipped(reference)
	var amount: int = _bag_display_amount(reference)
	var locked: bool = bool(character_state.get("item_locks",{}).get(reference,false))
	var signature: int = hash([reference,record,level,equipped,amount,locked,reference==selected_item])
	if int(button.get_meta("signature",-1)) == signature:return
	slot_visual_updates += 1
	button.set_meta("reference",reference)
	button.set_meta("signature",signature)
	button.tooltip_text = _enhanced_display_name(record,reference) + (" · 장착 중" if equipped else "") + _status_tooltip(record,reference)
	button.set_meta("tooltip_reference",reference)
	button.add_theme_stylebox_override("normal",_slot_style_for_grade(grade,reference==selected_item))
	for state: String in ["hover","pressed"]:
		var style: StyleBoxFlat=_slot_style_for_grade(grade,reference==selected_item)
		style.bg_color=style.bg_color.lightened(.035) if state=="hover" else style.bg_color.darkened(.08)
		style.bg_color.a=.16 if state=="hover" else .22
		button.add_theme_stylebox_override(state,style)
	(button.get_node("Icon") as TextureRect).texture = null
	UI.apply_item_visual(button.get_node("Icon") as TextureRect,record,item_name,item_image_index.get("아이템",{}),"inventory")
	(button.get_node("Level") as Label).text = "+%d" % level if level>0 else ""
	var count: Label = button.get_node("Count") as Label
	var currency: bool=preload("res://scripts/ui/korean_amount.gd").is_currency_name(item_name)
	count.text = "E" if equipped else (preload("res://scripts/ui/korean_amount.gd").compact(amount) if currency else UI.number_text(amount)) if amount>1 or _ref_instance_id(reference).is_empty() else ""
	if equipped and item_name in ["화살", "총알"]:
		# Worn ammo keeps showing how many are left (gold = worn).
		count.text = "E " + UI.number_text(amount)
	count.position=Vector2(27 if locked else 7,50)
	count.size=Vector2(42 if locked else 62,20)
	count.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	count.tooltip_text="보유 "+(UI.money_text(amount) if currency else UI.number_text(amount)+"개")
	count.add_theme_color_override("font_outline_color",Color.BLACK)
	count.add_theme_constant_override("outline_size",2)
	count.add_theme_color_override("font_color",UI.GOLD if equipped else UI.TEXT)
	(button.get_node("InventoryLocked") as TextureRect).visible = locked
	preload("res://scripts/ui/source_inventory_skin.gd").apply(button,reference==selected_item)

func _refresh_visible_window() -> void:
	if grid_scroll == null or grid_stack == null or not inventory_panel.is_visible_in_tree():return
	# A legacy panel rebuild can queue old children for deletion while this
	# inventory still owns its reusable arrays. Never bind a freed control.
	for index: int in range(reusable_slots.size()-1,-1,-1):
		if not is_instance_valid(reusable_slots[index]):reusable_slots.remove_at(index)
	for index: int in range(reusable_empty_slots.size()-1,-1,-1):
		if not is_instance_valid(reusable_empty_slots[index]):reusable_empty_slots.remove_at(index)
	var columns: int = maxi(1,item_grid.columns)
	var total_cells: int = maxi(sorted_references.size(),20)
	var total_rows: int = ceili(float(total_cells)/float(columns))
	var first_row: int = clampi(int(floor(float(grid_scroll.scroll_vertical)/SLOT_PITCH))-WINDOW_OVERSCAN_ROWS,0,maxi(0,total_rows-1))
	var window_rows: int = maxi(1,ceili(maxf(1.0,grid_scroll.size.y)/SLOT_PITCH)+2*WINDOW_OVERSCAN_ROWS)
	var last_row: int = mini(total_rows,first_row+window_rows)
	grid_top_space.custom_minimum_size.y = float(first_row)*SLOT_PITCH
	grid_bottom_space.custom_minimum_size.y = float(total_rows-last_row)*SLOT_PITCH
	var desired: int = mini(total_cells,last_row*columns)-first_row*columns
	while reusable_slots.size() < mini(desired,sorted_references.size()):reusable_slots.append(_new_reusable_slot())
	slot_buttons.clear()
	var used_buttons: int = 0
	var used_empty: int = 0
	for index: int in range(first_row*columns,first_row*columns+desired):
		var node: Control
		if index < sorted_references.size():
			var button: Button = reusable_slots[used_buttons]
			used_buttons += 1
			var reference: String = sorted_references[index]
			_bind_reusable_slot(button,reference)
			slot_buttons[reference] = button
			node = button
		else:
			if used_empty >= reusable_empty_slots.size():
				var empty := Panel.new()
				empty.custom_minimum_size = Vector2(76,76)
				empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var style: StyleBoxFlat=UI.slot_frame()
				style.bg_color.a=0
				empty.add_theme_stylebox_override("panel",style)
				var original: StyleBoxTexture=preload("res://scripts/ui/source_inventory_skin.gd").style()
				if original!=null:empty.add_theme_stylebox_override("panel",original)
				reusable_empty_slots.append(empty)
			node = reusable_empty_slots[used_empty]
			used_empty += 1
		if node.get_parent()!=item_grid:
			if node.get_parent()!=null:node.get_parent().remove_child(node)
			item_grid.add_child(node)
		item_grid.move_child(node,index-first_row*columns)
	for button: Button in reusable_slots:
		if used_buttons <= 0:
			if button.get_parent()==item_grid:item_grid.remove_child(button)
		else:used_buttons-=1
	for empty: Panel in reusable_empty_slots:
		if used_empty <= 0:
			if empty.get_parent()==item_grid:item_grid.remove_child(empty)
		else:used_empty-=1
	visible_first_row=first_row
	item_grid.queue_redraw()

func reorder(source: String, target: String) -> void:
	if source == target or not sorted_references.has(source) or not sorted_references.has(target): return
	# Swap inside the full stored order, so a search/category filter does not
	# drop the hidden items' positions.
	var order: Array = _acquisition_order(_inventory_entries()).duplicate()
	var a: int = order.find(source)
	var b: int = order.find(target)
	if a < 0 or b < 0: return
	order[a] = target
	order[b] = source
	_order_store()["inventory_order"] = order
	_refresh_inventory_grid()
	_request_order_save()

## Original inventory movement inserts the exact selected item before the
## destination. Both references must still be present in this filtered view.
func move_inventory_before(source: String, target: String) -> bool:
	if source == target or not sorted_references.has(source) or not sorted_references.has(target):return false
	var order: Array[String]=_acquisition_order(_inventory_entries())
	var from: int=order.find(source)
	var to: int=order.find(target)
	if from<0 or to<0 or from+1==to:return false
	order.remove_at(from)
	order.insert(order.find(target),source)
	_order_store()["inventory_order"]=Array(order)
	disarm_item_action()
	_refresh_inventory_grid()
	_request_order_save()
	return true

## Player-facing default sort. Later pickups append to the saved order.
func sort_inventory_now() -> void:
	sort_inventory_source("category",false)

## One-shot original criteria. Keep unknown/undated items after verified
## values. Every criterion then falls back to the original category order
## (분류) and old acquisition order, so 기간/무게 still produce a complete,
## visible order when most items have no lifetime or the same weight (523.1260
## "인벤토리 정렬키 동작 안함": 기간 on an undated bag moved nothing). Return
## whether any slots actually moved.
func sort_inventory_source(field: String, descending: bool) -> bool:
	if field not in ["expiry","weight","category"]:return false
	disarm_item_action()
	# 정렬 also stacks what can stack (user 2026-12-07 "가방 정렬도안되고"):
	# the world's own validated bag stacking pass, then the bag's new rows.
	var folded: int = _fold_stacks_for_sort()
	var order: Array[String]=_acquisition_order(_inventory_entries())
	var keys: Dictionary={}
	var groups: Dictionary={}
	var positions: Dictionary={}
	var priorities: Dictionary={}
	var source_clock: int=int(_order_store().get("patch523_source_clock_offset_minutes",540))
	for reference: String in order:
		positions[reference]=positions.size()
		var held: Dictionary=_item_visual_record(reference,_find_item_record(reference))
		var record: Dictionary=_source_info_record(held)
		var key: Variant
		match field:
			"expiry":
				var raw: Variant=NATIVE_FIELDS.field(held,"source_delete_time_raw",NATIVE_FIELDS.field(record,"source_delete_time_raw",null))
				if (raw is int or raw is float) and is_finite(float(raw)) and raw==floorf(float(raw)):
					key=SOURCE_ITEMS.source_deadline_unix(int(raw),source_clock)
			"weight":
				var units: Variant=NATIVE_FIELDS.field(held,"source_weight",NATIVE_FIELDS.field(record,"source_weight",record.get("source_weight_raw")))
				if (units is int or units is float) and is_finite(float(units)) and units>=0:
					# Sort the weight of each displayed slot, including the
					# current amount of a merged stack or a separate receipt.
					var half: bool=preload("res://scripts/loot/carried_weight523.gd").is_ammunition(record)
					key=float(units)*_bag_display_amount(reference)*(0.5 if half else 1.0)
		var group: Vector2i=_catalog_sort_key(record,reference,priorities)
		groups[reference]=group
		if field=="category":key=group
		if key is Vector2i or ((key is int or key is float) and is_finite(float(key)) and float(key)>=0.0):keys[reference]=key
	order.sort_custom(func(a: String,b: String) -> bool:
		if keys.has(a)!=keys.has(b):return keys.has(a)
		if keys.has(a) and keys[a]!=keys[b]:return keys[a]>keys[b] if descending else keys[a]<keys[b]
		if groups[a]!=groups[b]:return groups[a]<groups[b]
		# Equal ItemClass IDs keep their physical acquisition order even
		# after a weight sort moved separate stacks of different sizes.
		if groups[a].y<2147483647:
			var uid_a: String=_ref_instance_id(a)
			var uid_b: String=_ref_instance_id(b)
			if uid_a!=uid_b:return _instance_before(uid_a,uid_b)
		return int(positions[a])<int(positions[b]))
	var store: Dictionary = _order_store()
	if order == store.get("inventory_order", []): return folded > 0
	store["inventory_order"] = Array(order)
	if grid_scroll != null: grid_scroll.scroll_vertical = 0
	_refresh_inventory_grid()
	_request_order_save()
	return true

## Runs the world's bag stacking (native_stack_merge via
## world._merge_native_stacks) and republishes the bag when slots folded.
func _fold_stacks_for_sort() -> int:
	var world: Node = controller.get_parent() if is_instance_valid(controller) else null
	if world == null or not world.has_method("_merge_native_stacks"): return 0
	var folded: int = int(world.call("_merge_native_stacks"))
	if folded > 0 and world.has_method("_refresh_inventory_hud"): world.call("_refresh_inventory_hud", true)
	return folded

## 분류: the original ItemCategory.DisplayPriority of the item's category
## (화폐 1, 무기 2, 방어구 3, 장신구 4, 화살 5 … 물약 12, 주문서 13 …), then
## ItemClass ID. Categories the original leaves at 0 follow the ranked ones;
## records with no original category use the bag's own coarse kind at the
## nearest original rank (재화 1, 장비 2, 소모품 12, 기타 last).
const SORT_UNRANKED_CATEGORY: int=900
const SORT_UNKNOWN_CATEGORY: int=1000
func _catalog_sort_key(record: Dictionary, reference: String, priorities: Dictionary={}) -> Vector2i:
	var slot: String=str(record.get("slot","")).to_lower()
	var kind: String=str(record.get("type",""))
	var category: int=SORT_UNKNOWN_CATEGORY
	var category_id: Variant=NATIVE_FIELDS.field(record,"source_category_id",null)
	if (category_id is int or category_id is float) and is_finite(float(category_id)) and float(category_id)>=0.0:
		var id_value: int=int(category_id)
		if not priorities.has(id_value):
			var row: Dictionary=SOURCE_DEFINITIONS.row("ItemCategory",id_value) if not SOURCE_DEFINITIONS.not_installed() else {}
			var rank: Variant=row.get("DisplayPriority")
			priorities[id_value]=(int(rank) if int(rank)>0 else SORT_UNRANKED_CATEGORY) if (rank is int or rank is float) and is_finite(float(rank)) else -1
		category=int(priorities[id_value])
	if category<0 or category==SORT_UNKNOWN_CATEGORY:
		category=SORT_UNKNOWN_CATEGORY
		if slot=="currency" or kind=="재화" or category_id==122:
			category=1
		elif slot in BAG_EQUIPMENT_SLOTS:
			category=2
		elif slot=="consumable" or kind=="소모품" or NATIVE_FIELDS.field(record,"source_is_consumable",false)==true:
			category=12
	var item_id: int=_item_class_id(record)
	if item_id<1:
		var source_key: String=str(record.get("sourceId",""))
		if source_key.begins_with("m523:item:"):source_key=source_key.trim_prefix("m523:item:")
		if source_key.is_valid_int() and source_key.length()<10 and source_key.to_int()>0:
			item_id=source_key.to_int()
	if item_id<1 and not _ref_instance_id(reference).is_empty():
		# Older quest-held physical rows may carry the ItemClass ID only in
		# their original receipt. Read it for display ordering only.
		var physical: Dictionary=character_state.get("item_instances",{}).get(_ref_instance_id(reference),{})
		item_id=int(physical.get("quest_reward_receipt",{}).get("item_class_id",0))
	return Vector2i(category,item_id if item_id>0 else 2147483647)

var local_order_store: Dictionary = {}

func _order_store() -> Dictionary:
	var world: Node = controller.get_parent() if controller != null else null
	if world != null and world.get("ui_preferences") is Dictionary: return world.get("ui_preferences")
	return local_order_store

func _request_order_save() -> void:
	var world: Node = controller.get_parent() if controller != null else null
	if world == null: return
	# Display order is cosmetic; it rides along with the next deferred save.
	if world.has_method("_request_deferred_save"): world.call("_request_deferred_save")
	elif world.has_method("_save_game"): world.call("_save_game", true)

## Stored order with vanished references removed and new ones stacked at the end
## in acquisition order (inventory keeps item names in insertion order; a newer
## physical item has a larger ID). Writes the result back only when it changed.
func _acquisition_order(entries: Array[Dictionary]) -> Array[String]:
	var present: Dictionary = {}
	for entry: Dictionary in entries: present[str(entry.reference)] = true
	var store: Dictionary = _order_store()
	var stored: Array = store.get("inventory_order", []) if store.get("inventory_order", []) is Array else []
	var ordered: Array[String] = []
	var placed: Dictionary = {}
	for raw: Variant in stored:
		var reference: String = str(raw)
		if present.has(reference) and not placed.has(reference):
			ordered.append(reference)
			placed[reference] = true
	var name_rank: Dictionary = {}
	for key: Variant in inventory.keys(): name_rank[str(key)] = name_rank.size()
	var fresh: Array[String] = []
	for entry: Dictionary in entries:
		var reference: String = str(entry.reference)
		if not placed.has(reference): fresh.append(reference)
	fresh.sort_custom(func(a: String, b: String) -> bool:
		var rank_a: int = int(name_rank.get(_base_item_name(a), 0))
		var rank_b: int = int(name_rank.get(_base_item_name(b), 0))
		if rank_a != rank_b: return rank_a < rank_b
		return _instance_before(_ref_instance_id(a), _ref_instance_id(b)))
	ordered.append_array(fresh)
	if Array(ordered) != stored:
		store["inventory_order"] = Array(ordered)
	return ordered

## Instance ids are numeric in old saves and 32-hex digests in current ones;
## int() on a digest reports an engine error for every comparison of a sort
## (2026-11-17 523.602: ustring.cpp:2281 on each bag/shop refresh). Numeric
## ids keep their numeric order, others compare as text (same length first).
static func _instance_before(a: String, b: String) -> bool:
	# An empty id (stackable item) counts as 0, as int("") did before.
	var a_int: bool = a.is_empty() or (a.is_valid_int() and a.length() < 19)
	var b_int: bool = b.is_empty() or (b.is_valid_int() and b.length() < 19)
	if a_int and b_int: return a.to_int() < b.to_int()
	if a_int != b_int: return a_int
	if a.length() != b.length(): return a.length() < b.length()
	return a < b

func _store_sorted_order(entries: Array[Dictionary], mode: int) -> void:
	var references: Array[String] = []
	var keys: Dictionary = {}
	for entry: Dictionary in entries:
		var reference: String = str(entry.reference)
		references.append(reference)
		match mode:
			2: keys[reference] = 1 if _ref_instance_id(reference) != "" else int(inventory.get(_base_item_name(reference), 0))
			3: keys[reference] = 0
			_: keys[reference] = UI.GRADES.keys().find(str(_find_item_record(reference).get("grade", "일반")))
	references.sort_custom(func(a: String, b: String) -> bool:
		if int(keys[a]) != int(keys[b]): return int(keys[a]) > int(keys[b])
		var name_a: String = _base_item_name(a)
		var name_b: String = _base_item_name(b)
		if name_a != name_b: return name_a < name_b
		return _instance_before(_ref_instance_id(a), _ref_instance_id(b)))
	_order_store()["inventory_order"] = Array(references)

func _refresh_weight() -> void:
	if weight_readout != null:
		var current_weight: float = float(character_state.get("carried_points",character_state.get("current_weight", 0)))
		var max_weight: float = float(character_state.get("max_weight", character_state.get("carrying_capacity", 0)))
		var ratio: float = 100*current_weight/maxf(1,max_weight)
		weight_readout.text = "무게  %s / %.0f  (%.1f%%)" % [String.num(current_weight,3),max_weight,BagUnits.displayed_percent(current_weight,max_weight,10)]
		weight_gauge.value = minf(100,ratio)
		weight_gauge.tooltip_text = weight_readout.text
		var percent := int(BagUnits.displayed_percent(current_weight,max_weight))
		capacity_label.text = "%d%% · %s" % [percent,capacity_label.text.get_slice(" · ",capacity_label.text.get_slice_count(" · ")-1)]
		# Counted debits and ammunition can bypass a full sheet publish.
		# A penalty threshold can change even if the rounded label did not.
		var step := Vector2i(percent, floori(ratio)) if max_weight > 0 and current_weight >= 0 else Vector2i(-1, -1)
		if _weight_step != step:
			_weight_step = step
			weight_display_changed.emit()

func _refresh_detail(item_reference: String) -> void:
	super._refresh_detail(item_reference)
	var verified_source_text: String = detail_text.text
	var item_name: String = _base_item_name(item_reference)
	var selected_id: String = _ref_instance_id(item_reference)
	var item: Dictionary = _find_item_record(item_reference)
	# Pass through the selected owner's type only; the old mixed detail label
	# also carries selection/lock/engraving text and is not a source type field.
	source_detail_type = {"reference":item_reference,"text":item.type} if item.get("type") is String and not item.type.is_empty() else {}
	source_detail_safe_enhancement={}
	source_detail_classes={}
	var source_classes: Variant=NATIVE_FIELDS.full(item).get("source_class_names")
	if source_classes is Array and not source_classes.is_empty():
		var class_names: PackedStringArray=[]
		for source_class: Variant in source_classes:
			if not source_class is String or source_class.is_empty():
				class_names.clear()
				break
			class_names.append(source_class)
		if not class_names.is_empty():source_detail_classes={"reference":item_reference,"text":"/".join(class_names)}
	var safe_host: Node=controller.get_parent() if is_instance_valid(controller) else null
	if is_instance_valid(safe_host) and safe_host.has_method("_enhancement_kind_for_record") and safe_host.has_method("_safe_enhancement_level"):
		var source_enhance_kind: Variant=safe_host.call("_enhancement_kind_for_record",item)
		if source_enhance_kind is String and not source_enhance_kind.is_empty():
			var source_safe_value: Variant=safe_host.call("_safe_enhancement_level",source_enhance_kind,item)
			if typeof(source_safe_value)==TYPE_INT and source_safe_value>=0:source_detail_safe_enhancement={"reference":item_reference,"value":source_safe_value,"basis":"existing world._safe_enhancement_level(kind,selected record)"}
	UI.apply_item_visual(detail_icon,item,item_name,item_image_index.get("아이템",{}),"detail")
	var lines := PackedStringArray()
	for raw: Variant in item.get("sourceOptions",[]):
		var option: String = str(raw)
		if item.get("source", "") != "lineagem_base508" and (option.contains("PVP") or option.contains("PvP") or option.contains("손상") or option.contains("저주")): continue
		lines.append(UI.safe(option))
	if lines.is_empty():
		for spec: Array in [["atk","공격력"],["def","방어력"],["hit","명중"],["hpFlat","최대 HP"],["mpFlat","최대 MP"],["heal","HP 회복"]]:
			if item.has(spec[0]) and float(item[spec[0]]) != 0:
				lines.append("%s  %s" % [spec[1],str(item[spec[0]])])
		var description: String = str(item.get("desc",item.get("description","")))
		if not description.is_empty(): lines.append(UI.safe(description))
	var source_use: String = preload("res://scripts/crafting/patch523_item_use.gd").summary(controller.get_parent()._patch523_use_record(item_reference) if controller!=null else item)
	if not source_use.is_empty(): lines.append(UI.safe(source_use))
	var enchant_line: String = ""
	if not selected_id.is_empty():
		var enhance_level: int = _enhance_level(item_reference)
		lines.append("강화  +%d" % enhance_level)
		var enchant_host: Node = controller.get_parent() if is_instance_valid(controller) else null
		if enhance_level > 0 and is_instance_valid(enchant_host) and enchant_host.has_method("_physical_enhancement_record") and str(enchant_host.call("_enhancement_kind_for_record", item)) == "accessory":
			# Catalog (name-stacked) units carry no stored record: the worn
			# record fallback must be the catalog record, as when equipped.
			var enchant_worn: Dictionary = item.duplicate()
			enchant_worn["instance_id"] = selected_id
			var enchant_record: Dictionary = enchant_host.call("_physical_enhancement_record", enchant_worn)
			if not enchant_host.ENCHANT.stat_values("accessory", enhance_level, enchant_record).is_empty():
				enchant_line = "강화 효과  " + UI.safe(enchant_host.ENCHANT.summary("accessory", enhance_level, enchant_record))
				lines.append(enchant_line)
	if preload("res://scripts/shop/source523_inventory_tickets.gd").claims(item):
		lines.append(preload("res://scripts/shop/source523_inventory_tickets.gd").UI_POLICY_TEXT)
	# Original items keep the verified source text; the applied enchant effect
	# of the selected physical rank is added to it, as for other items.
	detail_text.text = (verified_source_text + ("\n" + enchant_line if not enchant_line.is_empty() else "")) if item.get("source_m_native_item",false) else "\n".join(lines) if not lines.is_empty() else "표시할 추가 효과가 없습니다."
	if QUEST_GEAR.REGEN_GEAR.has(int(item.get("source_item_class_id",0))):detail_text.text+="\n\n원본 재생량 / TWILIGHT 장비 회복 주기 30초 (원본 주기 미확인)"
	if int(item.get("source_item_class_id",0)) in [376,385]:
		var cadence: float=preload("res://scripts/quests/quest_regen523.gd").interval(controller.get_parent()) if controller!=null else 30.0
		detail_text.text+="\n\n원본 MP 회복량·300초 유지 / TWILIGHT 회복 주기 %s초 (원본 주기 미확인)" % str(cadence)
	if controller != null:
		var reason: String = controller.get_parent()._quickslot_registration_error("item",item_reference)
		quick_button.disabled = not reason.is_empty()
		quick_button.tooltip_text = reason if not reason.is_empty() else "퀵슬롯을 선택해 등록합니다"
	var slot: String = str(item.get("slot", ""))
	var worn: Dictionary = character_state.get("equipped_items", {})
	var current: Variant = worn.get(slot, {})
	if current is Dictionary and not (current as Dictionary).is_empty() and str((current as Dictionary).get("name", "")) != item_name:
		detail_text.text += "\n\n[color=#d8b878]착용 장비와 비교[/color]\n" + UI.safe((current as Dictionary).get("name", ""))
		for pair: Array in [["atk", "공격력"], ["def", "방어력"], ["hit", "명중"], ["hpFlat", "최대 HP"]]:
			var delta: int = int(item.get(pair[0], 0)) - int((current as Dictionary).get(pair[0], 0))
			if delta != 0:
				detail_text.text += "\n%s  %s%d" % [pair[1], "+" if delta > 0 else "", delta]
	var information: Dictionary = _source_info_record(item)
	if acquisition_button != null:
		acquisition_button.visible = _item_class_id(information) > 0 and ACQUISITION523.available()
	if probability_button != null:
		var world: Node=controller.get_parent() if is_instance_valid(controller) else null
		probability_button.visible = is_instance_valid(world) and BOX_PROBABILITY.has_probability(information) and BOX_PROBABILITY.available_for(information,int(world.BASE508.source_class_id(str(world.job_class))))
	if lock_button != null:
		lock_button.text = "잠금 해제" if bool(character_state.get("item_locks",{}).get(item_reference,false)) else "잠금"
	if controller!=null and not _is_item_equipped(item_reference):
		var host: Node=controller.get_parent()
		var use_reason: String=host.PATCH523_ITEM_USE.reason(host._patch523_use_record(item_reference),int(host.level),host.BASE508.source_class_id(str(host.job_class)))
		if not use_reason.is_empty():
			detail_action.disabled=true
			detail_action.tooltip_text=use_reason
	if _is_item_equipped(item_reference):
		detail_action.text = "해제"
		detail_action.disabled = false
		detail_action.tooltip_text = "선택한 장비의 장착을 해제합니다"
	detail_type.text = str(item.get("type","")) + (" · 각인" if _is_engraved(item,item_name) else "")

	if not detail_type.text.contains("선택됨"):detail_type.text+=" · 선택됨"
	var selection_locked: bool=bool(character_state.get("item_locks",{}).get(item_reference,false))
	if lock_button!=null:lock_button.icon=UI.icon("lock") if selection_locked else null
	if selection_locked and not detail_type.text.contains("잠금"):detail_type.text+=" · 잠금"
	# Release and playtest builds: no provenance wording (TWILIGHT 설정, 원본
	# 주기 미확인) in the item detail (2026-11-29).
	if not preload("res://scripts/boot/build_flags.gd").developer_ui():
		detail_text.text = preload("res://scripts/ui/release_text.gd").body(detail_text.text)

const ACQUISITION523 = preload("res://scripts/acquisition523/item_acquisition523.gd")

static func _item_class_id(item: Dictionary) -> int:
	var value: Variant = item.get("source_item_class_id")
	return int(value) if typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value)==floorf(float(value)) and float(value)>0 else -1

## The original 523 재료 아이템 출처 popup for the selected item; without the
## original UI pack the same rows are listed in the detail text.
func _open_acquisition() -> void:
	if selected_item.is_empty() or controller == null: return
	var item: Dictionary = _source_info_record(_item_visual_record(selected_item,_find_item_record(selected_item)))
	var id: int = _item_class_id(item)
	if id <= 0: return
	var item_name: String = _base_item_name(selected_item)
	last_acquisition = {"item_class_id":id}
	if controller.has_method("open_item_acquisition523"):
		var world: Node = controller.get_parent()
		var blessing: String = world.accessory_blessing_recipe(selected_item)
		var native: Dictionary = controller.open_item_acquisition523(id,item_name,blessing)
		last_acquisition["native"] = native
		if native.get("handled",false): return
		if controller.has_method("requires_original_inventory_ui") and controller.requires_original_inventory_ui():
			controller.show_message("원본 획득처를 열 수 없습니다.")
			return
		if not blessing.is_empty():
			controller.open_crafting(blessing)
			return
	var data: Dictionary = ACQUISITION523.sources(id,controller.has_method("open_trial_dungeon"))
	var lines: PackedStringArray = ACQUISITION523.summary_lines(data)
	if lines.is_empty(): lines.append(str(data.get("problem","원본 표에 획득처 행이 없습니다")))
	last_acquisition["lines"] = lines
	detail_text.text += "\n\n[color=#d8b878]획득처 (원본 523)[/color]\n" + UI.safe("\n".join(lines))

const BOX_PROBABILITY = preload("res://scripts/ui/original_ui/source_main_box_probability_window.gd")

## 확률: the original Probability_All window over the bag's own rows; without
## the original UI pack the same rows are listed in the detail text.
func _open_box_probability() -> void:
	if selected_item.is_empty() or controller == null: return
	var item: Dictionary = _source_info_record(_find_item_record(selected_item))
	var host: Node = controller.get_parent()
	var class_id: int = int(host.BASE508.source_class_id(str(host.job_class)))
	if not BOX_PROBABILITY.available_for(item,class_id):return
	var native: Variant = controller.original_main_ui_controller.try_open_feature_window("box_probability",[item,class_id]) if is_instance_valid(controller.get("original_main_ui_controller")) else {}
	if native is Dictionary and (native as Dictionary).get("handled",false): return
	var lines: PackedStringArray = []
	for row: Dictionary in BOX_PROBABILITY.bag_rows(item,class_id):
		lines.append("%s ×%d · %s" % [str(row.name),int(row.amount),BOX_PROBABILITY.percent_text(float(row.percent))])
	detail_text.text += "\n\n[color=#d8b878]획득 가능 아이템 (원본 523)[/color]\n" + UI.safe("\n".join(lines))

func _activate_selected() -> void:
	if selected_item.is_empty(): return
	if not _solvent_reference.is_empty():
		if item_action_kind(selected_item)=="용해":_open_dissolve_confirmation(_ref_instance_id(selected_item))
		return
	if _is_item_equipped(selected_item): controller.get_parent()._unequip_item_reference(selected_item)
	else: item_activate_requested.emit(selected_item)
func mount_window_header(window: Control) -> void:
	window.mount_header_filters(category_tabs)
	_reflow()

func gesture_bounds() -> Control:
	# Keep fast swipes inside the window owned by inventory scrolling,
	# including gestures that leave the slot grid and reach its header.
	var parent: Node=get_parent()
	while parent!=null:
		if parent is Control and parent.has_method("mount_header_filters"):return parent
		parent=parent.get_parent()
	return inventory_panel

func _queue_detail_layout() -> void:
	if detail_layout_queued or not detail_active: return
	detail_layout_queued = true
	call_deferred("_settle_detail_layout")

func _settle_detail_layout() -> void:
	detail_layout_queued = false
	if is_inside_tree() and detail_active:
		# Wrapped labels can temporarily enlarge the popup while their width
		# settles. Shrink it back to the viewport budget once that minimum changes.
		_reflow()

func _draw_slot_recesses() -> void:
	if preload("res://scripts/ui/source_inventory_skin.gd").style()!=null:return
	var style: StyleBoxFlat = UI.slot_recess()
	for child: Node in item_grid.get_children():
		if child is Control and child.visible:
			item_grid.draw_style_box(style,Rect2(child.position+Vector2(3,3),child.size-Vector2(6,6)))

func _refresh_slot_states(references: Array = []) -> void:
	# Hover/press must not erase the persistent selected-item border.
	for reference: String in (slot_buttons.keys() if references.is_empty() else references):
		if not slot_buttons.has(reference): continue
		var button: Button = slot_buttons[reference]
		var selected: bool = reference == selected_item
		var grade_name: String = str(_find_item_record(reference).get("grade","일반"))
		for state: String in ["hover","pressed"]:
			var style: StyleBoxFlat = _slot_style_for_grade(grade_name,selected)
			if state == "hover":
				style.bg_color = style.bg_color.lightened(.035)
				style.bg_color.a = .16
			if state == "pressed":
				style.bg_color = style.bg_color.darkened(.08)
				style.bg_color.a = .22
			button.add_theme_stylebox_override(state,style)
		preload("res://scripts/ui/source_inventory_skin.gd").apply(button,selected)
	item_grid.queue_redraw()
