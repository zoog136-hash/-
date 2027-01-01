extends Control
class_name TwilightInventoryUI

const EQUIPMENT_BLESSING = preload("res://scripts/equipment_blessing.gd")
const CATALOG_LOOKUP = preload("res://scripts/catalog_item_lookup.gd")
const QUEST_GEAR=preload("res://scripts/quests/quest_equipment523.gd")
const SOURCE_LEARNING=preload("res://scripts/quests/quest_reference_learning.gd")
const REWARD_STACKS=preload("res://scripts/ui/quest_reward_bag_stacks.gd")
const SYMBOL_UNITS = preload("res://scripts/ui/symbol_unit_bag_stacks.gd")
const AWAKENING_BOOKS=preload("res://scripts/cards/source_awakening_items.gd")
const BLESSED_ITEMS=preload("res://scripts/loot/patch523_monster_drops.gd")
var _grouped_reward_amounts: Dictionary = {}
var _grouped_bag_references: Dictionary = {}

static func instance_id_less(a: String,b: String) -> bool:
	# IDs are opaque ownership keys. Compare decimal legacy IDs without an
	# integer cast, then opaque IDs lexically; UUIDs and long digits stay intact.
	var numeric_a: bool = a.is_valid_int() and not a.begins_with("-") and not a.begins_with("+")
	var numeric_b: bool = b.is_valid_int() and not b.begins_with("-") and not b.begins_with("+")
	if numeric_a != numeric_b: return numeric_a
	if numeric_a:
		var digits_a: String = a.lstrip("0")
		var digits_b: String = b.lstrip("0")
		if digits_a.length() != digits_b.length(): return digits_a.length() < digits_b.length()
		if digits_a != digits_b: return digits_a < digits_b
	return a < b

signal item_activate_requested(item_name: String)
signal quickslot_requested(item_name: String)

const GOLD := Color(0.82, 0.68, 0.40, 1.0)
const GOLD_BRIGHT := Color(0.98, 0.81, 0.42, 1.0)
const GOLD_SOFT := Color(0.68, 0.55, 0.32, 1.0)
const TEXT := Color(0.94, 0.90, 0.82, 1.0)
const TEXT_DIM := Color(0.68, 0.66, 0.60, 1.0)
const PANEL := Color(0.023, 0.025, 0.028, 0.97)
const SLOT_BG := Color(0.045, 0.047, 0.048, 0.98)

var inventory_panel: PanelContainer
var item_grid: GridContainer
var detail_panel: PanelContainer
var detail_icon: TextureRect
var detail_name: Label
var detail_grade: Label
var detail_type: Label
var detail_text: RichTextLabel
var detail_action: Button
var quick_button: Button
var gold_label: Label
var capacity_label: Label
var search_line: LineEdit
var tab_buttons: Dictionary = {}
var slot_buttons: Dictionary = {}

var inventory: Dictionary = {}
var catalog_data: Dictionary = {}
var item_image_index: Dictionary = {}
var character_state: Dictionary = {}
var state_item_fingerprint: int = -1
var _state_publish_depth: int = 0
var _state_publish_dirty: bool = false
var legacy_scroll: ScrollContainer
var legacy_stack: VBoxContainer
var legacy_top_space: Control
var legacy_bottom_space: Control
var legacy_rows: Array[Dictionary] = []
var legacy_slots: Array[Button] = []
var legacy_empty: Label
var legacy_slot_nodes_created: int = 0
var legacy_bind_updates: int = 0
var legacy_window_refreshing: bool = false
const LEGACY_SLOT_PITCH: float = 93.0
const LEGACY_OVERSCAN_ROWS: int = 2
var selected_item: String = ""
var category_filter: String = "전체"
var max_slots: int = 104

## The bag's slot count readout (사용자 보고 523.1290 "127 / 104"). TWILIGHT
## never refuses a pickup for slots (only weight), and 104 was a fixed number
## of no original rule, so a full hunting bag read as over capacity. With the
## original 523 tables the readout uses their bag size: ConstantData
## MaxExtendableInventorySlotCount (#851, 312). TWILIGHT 근사: the original
## starts at DefaultInventorySlotCount (#55272, 112) and is extended with
## paid slots, which TWILIGHT has no shop for; every extension counts as
## opened. Without the tables the former 104 stays.
const SLOT_CAPACITY_CONSTANT: int = 851
static var _slot_capacity_memo: int = 0

func _slot_capacity() -> int:
	if _slot_capacity_memo == 0:
		_slot_capacity_memo = -1
		var source: Script = preload("res://scripts/resources/current523_definition_rows.gd")
		if not source.not_installed():
			var row: Dictionary = source.row("ConstantData", SLOT_CAPACITY_CONSTANT)
			var value: String = str(row.get("Value", ""))
			if str(row.get("Name", "")) == "MaxExtendableInventorySlotCount" and value.is_valid_int() and int(value) > 0: _slot_capacity_memo = int(value)
	return _slot_capacity_memo if _slot_capacity_memo > 0 else max_slots

const CATEGORIES := ["전체", "장비", "소모품", "기타"]
const GRADE_COLORS := {
	"일반": Color(0.62, 0.64, 0.66, 1.0),
	"고급": Color(0.30, 0.78, 0.38, 1.0),
	"희귀": Color(0.25, 0.56, 0.98, 1.0),
	"영웅": Color(0.92, 0.20, 0.20, 1.0),
	"전설": Color(0.66, 0.28, 0.96, 1.0),
	"신화": Color(1.0, 0.76, 0.20, 1.0),
	"유일": Color(0.16, 1.0, 0.68, 1.0)
}

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 190
	_build_inventory()
	inventory_panel.visible = false

func _style(bg: Color, border: Color = Color(0.28, 0.24, 0.17, 1.0), radius: int = 3, width: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.border_width_left = width
	s.border_width_top = width
	s.border_width_right = width
	s.border_width_bottom = width
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.content_margin_left = 7.0
	s.content_margin_right = 7.0
	s.content_margin_top = 5.0
	s.content_margin_bottom = 5.0
	return s

func _label(value: String, size: int = 14, color: Color = TEXT) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

func _build_inventory() -> void:
	inventory_panel = PanelContainer.new()
	inventory_panel.name = "LineageInventoryPanel"
	inventory_panel.anchor_left = 0.16
	inventory_panel.anchor_top = 0.06
	inventory_panel.anchor_right = 0.98
	inventory_panel.anchor_bottom = 0.95
	inventory_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	inventory_panel.add_theme_stylebox_override("panel", _style(PANEL, Color(0.48,0.39,0.23,1), 4, 1))

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 7)
	inventory_panel.add_child(root)

	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 48.0
	header.add_theme_constant_override("separation", 7)
	root.add_child(header)

	var title := _label("인벤토리", 22, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)

	search_line = preload("res://scripts/ui/native_touch_line_edit.gd").new()
	search_line.placeholder_text = "아이템 검색"
	search_line.custom_minimum_size = Vector2(210, 38)
	search_line.text_changed.connect(_on_search_changed)
	header.add_child(search_line)

	var close := Button.new()
	close.text = "×"
	close.custom_minimum_size = Vector2(46, 38)
	close.add_theme_font_size_override("font_size", 23)
	close.add_theme_stylebox_override("normal", _style(Color(0.09,0.04,0.035,1), Color(0.42,0.22,0.16,1)))
	close.pressed.connect(func() -> void: inventory_panel.visible = false)
	header.add_child(close)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	root.add_child(tabs)
	for category: String in CATEGORIES:
		var button := Button.new()
		button.text = category
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(110, 34)
		button.add_theme_font_size_override("font_size", 13)
		button.add_theme_stylebox_override("normal", _style(Color(0.045,0.045,0.042,1)))
		button.add_theme_stylebox_override("pressed", _style(Color(0.13,0.10,0.055,1), GOLD, 3, 1))
		button.pressed.connect(_set_category.bind(category))
		tabs.add_child(button)
		tab_buttons[category] = button
	_refresh_tabs()

	var divider := HSeparator.new()
	root.add_child(divider)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	root.add_child(body)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.scroll_deadzone = 8
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	left.add_child(scroll)

	item_grid = GridContainer.new()
	item_grid.columns = 5
	item_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item_grid.add_theme_constant_override("h_separation", 5)
	item_grid.add_theme_constant_override("v_separation", 5)
	item_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(item_grid)

	var footer := HBoxContainer.new()
	footer.custom_minimum_size.y = 38.0
	left.add_child(footer)
	gold_label = _label("● 0", 15, Color(0.96,0.80,0.37,1))
	gold_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(gold_label)
	capacity_label = _label("0 / %d" % _slot_capacity(), 14, TEXT_DIM)
	capacity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	footer.add_child(capacity_label)

	detail_panel = PanelContainer.new()
	detail_panel.custom_minimum_size = Vector2(315, 0)
	detail_panel.add_theme_stylebox_override("panel", _style(Color(0.032,0.034,0.036,0.98), Color(0.34,0.29,0.19,1), 3, 1))
	body.add_child(detail_panel)

	var detail := VBoxContainer.new()
	detail.add_theme_constant_override("separation", 7)
	detail_panel.add_child(detail)

	var detail_header := HBoxContainer.new()
	detail_header.custom_minimum_size.y = 84.0
	detail_header.add_theme_constant_override("separation", 8)
	detail.add_child(detail_header)
	var icon_frame := PanelContainer.new()
	icon_frame.custom_minimum_size = Vector2(78,78)
	icon_frame.add_theme_stylebox_override("panel", _style(Color(0.02,0.02,0.02,1), Color(0.38,0.32,0.20,1)))
	detail_header.add_child(icon_frame)
	detail_icon = TextureRect.new()
	detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_frame.add_child(detail_icon)

	var name_box := VBoxContainer.new()
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.add_theme_constant_override("separation", 2)
	detail_header.add_child(name_box)
	detail_name = _label("아이템을 선택하세요", 18, TEXT)
	detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_box.add_child(detail_name)
	detail_grade = _label("-", 13, GOLD)
	name_box.add_child(detail_grade)
	detail_type = _label("-", 12, TEXT_DIM)
	name_box.add_child(detail_type)

	var detail_sep := HSeparator.new()
	detail.add_child(detail_sep)
	detail_text = RichTextLabel.new()
	detail_text.bbcode_enabled = true
	detail_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_text.scroll_active = true
	detail_text.add_theme_font_size_override("normal_font_size", 14)
	detail_text.add_theme_color_override("default_color", TEXT)
	detail_text.text = "아이템을 누르면 상세 정보가 표시됩니다."
	detail.add_child(detail_text)

	var detail_buttons := HBoxContainer.new()
	detail_buttons.add_theme_constant_override("separation", 5)
	detail.add_child(detail_buttons)
	detail_action = Button.new()
	detail_action.set_script(preload("res://scripts/ui/native_touch_button.gd"))
	detail_action.text = "사용 / 장착"
	detail_action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_action.custom_minimum_size.y = 44
	detail_action.disabled = true
	detail_action.add_theme_stylebox_override("normal", _style(Color(0.10,0.075,0.04,1), GOLD))
	detail_action.pressed.connect(_activate_selected)
	detail_buttons.add_child(detail_action)
	quick_button = Button.new()
	quick_button.text = "Q등록"
	quick_button.custom_minimum_size = Vector2(78,42)
	quick_button.disabled = true
	quick_button.add_theme_stylebox_override("normal", _style(Color(0.055,0.06,0.065,1), Color(0.30,0.32,0.34,1)))
	quick_button.pressed.connect(_quickslot_selected)
	detail_buttons.add_child(quick_button)
	inventory_panel.hide()
	add_child(inventory_panel)

func set_catalog_data(data: Dictionary, images: Dictionary) -> void:
	catalog_data = data
	item_image_index = images
	_refresh_inventory_grid()

func set_character_state(state: Dictionary) -> void:
	# The world publishes a fresh state on each update. Keep that snapshot
	# rather than copying every item instance again for a vitals change.
	character_state = state
	gold_label.text = "● %s" % _format_number(int(character_state.get("gold", 0)))
	var fingerprint: int = hash([state.get("equipped_items",{}),state.get("enhancement_levels",{}),preload("res://scripts/loot/bag_digest.gd").of(state.get("item_instances",{})),state.get("item_locks",{})])
	if fingerprint == state_item_fingerprint:return
	state_item_fingerprint = fingerprint
	_grouped_reward_amounts.clear()
	_request_state_view_refresh()

func set_inventory(value: Dictionary) -> void:
	if inventory == value:return
	inventory = value.duplicate(true)
	_grouped_reward_amounts.clear()
	if selected_item != "" and int(inventory.get(_base_item_name(selected_item), 0)) <= 0:
		selected_item = ""
	_request_state_view_refresh()

## The committed ticket updates physical instances and stack counts during
## the same HUD publication. Keep both inputs current but rebuild rows once
## from the final pair, never from the intermediate mismatched pair.
func begin_state_publish() -> void:
	_state_publish_depth += 1

func end_state_publish() -> void:
	assert(_state_publish_depth > 0)
	_state_publish_depth -= 1
	if _state_publish_depth == 0 and _state_publish_dirty:
		_state_publish_dirty = false
		_request_state_view_refresh()

func _request_state_view_refresh() -> void:
	if _state_publish_depth > 0:
		_state_publish_dirty = true
		return
	_refresh_inventory_grid()
	if selected_item != "":
		_refresh_detail(selected_item)

func toggle_inventory() -> void:
	inventory_panel.visible = not inventory_panel.visible
	if inventory_panel.visible:
		_refresh_inventory_grid()

func show_inventory() -> void:
	inventory_panel.visible = true
	_refresh_inventory_grid()

func hide_inventory() -> void:
	inventory_panel.visible = false

## A category tab also lets go of the selected item: nothing else did, and
## 일괄 용해 (shown only with no selection) stayed out of reach.
func _set_category(category: String) -> void:
	selected_item = ""
	category_filter = category
	_refresh_tabs()
	_refresh_inventory_grid()

func _refresh_tabs() -> void:
	for key: Variant in tab_buttons.keys():
		var button := tab_buttons[key] as Button
		button.button_pressed = str(key) == category_filter

func _on_search_changed(_value: String) -> void:
	_refresh_inventory_grid()

func _clear(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _base_item_name(reference: String) -> String:
	var pieces: PackedStringArray = reference.split("@@@", false, 1)
	return pieces[0] if not pieces.is_empty() else ""

func _ref_instance_id(reference: String) -> String:
	var pieces: PackedStringArray = reference.split("@@@", false, 1)
	return pieces[1] if pieces.size() > 1 else ""

## Wallet values without an original ItemClass row or picture: the
## intangible currencies (source523_shop_runtime.INTANGIBLE_BINDINGS 다이아/
## 마일리지, shown in the HUD/currency window) and 수호석 points (shown in the
## guardian window, opened from original 수호석 상자). Like the original they
## are not bag slots (phone 2026-11-20: empty "10000", "400", "2400" slots).
const WALLET_ONLY: Array[String] = ["다이아", "마일리지", "수호석"]
const QUEST_ONLY_PRESENTATION=preload("res://scripts/quests/retired_quest_items523.gd")

func _inventory_entries() -> Array[Dictionary]:
	_grouped_reward_amounts.clear()
	_grouped_bag_references.clear()
	return _project_entries(inventory,character_state.get("item_instances",{}),character_state.get("item_locks",{}),_grouped_reward_amounts,_grouped_bag_references)

## Count a staged purchase without changing the open bag's reference maps.
## At most one row per plain stack plus one per physical ID. Only near the
## boundary do we need actual grouping (books, rewards and locked stacks).
func purchase_fits_slots(counts: Dictionary, instances: Dictionary, locks: Dictionary) -> bool:
	var limit: int=_slot_capacity()
	if counts.size()+instances.size()<=limit:return true
	return _project_entries(counts,instances,locks,{},{}).size()<=limit

## The room for a staged purchase, as the bag holds it afterwards: new units of
## an original stack are their own physical receipt until the next fold
## (world._merge_native_stacks) puts them on the stack already held. A bag past
## the limit (pickups are not refused for slots) still takes what needs no
## further slot.
func purchase_fits_folded(counts: Dictionary, instances: Dictionary, locks: Dictionary, held_counts: Dictionary, held: Dictionary) -> bool:
	if purchase_fits_slots(counts,instances,locks):return true
	var names: Dictionary={}
	for uid: String in instances:
		if not held.has(uid):names[str(instances[uid].get("name",""))]=true
	var plan: Dictionary=preload("res://scripts/loot/native_stack_merge.gd").plan(instances,{},locks,{},names)
	var rows: int=_project_entries(counts,plan.item_instances,plan.item_locks,{},{}).size() if plan.changed else _project_entries(counts,instances,locks,{},{}).size()
	return rows<=_slot_capacity() or rows<=_project_entries(held_counts,held,locks,{},{}).size()

func _project_entries(counts: Dictionary, instances: Dictionary, locks: Dictionary, amounts: Dictionary, references: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var reward_caps: Dictionary = {}
	var names: Array = counts.keys()
	names.sort()
	# Group physical IDs by name in one pass instead of rescanning every
	# instance for every bag entry.
	var ids_by_name: Dictionary = {}
	for instance_key: Variant in instances.keys():
		var physical: Variant = instances[instance_key]
		if physical is Dictionary:
			var owner_name: String = str((physical as Dictionary).get("name", ""))
			if not ids_by_name.has(owner_name): ids_by_name[owner_name] = [] as Array[String]
			(ids_by_name[owner_name] as Array[String]).append(str(instance_key))
	var books: Dictionary=_physical_awakening_books(ids_by_name,counts)
	for raw_name: Variant in names:
		var item_name: String = str(raw_name)
		if int(counts.get(item_name, 0)) <= 0 or WALLET_ONLY.has(item_name):
			continue
		var instance_ids: Array[String] = ids_by_name.get(item_name, [] as Array[String])
		instance_ids.sort_custom(instance_id_less)
		# Verified book instances keep provenance for transactions, while the
		# inventory still presents their source 10,000-capacity stack as one row.
		if instance_ids.is_empty() or books.get(item_name,false):
			if QUEST_ONLY_PRESENTATION.matches_reference({},item_name):continue
			entries.append({"name":item_name, "reference":item_name, "amount":int(counts[item_name])})
			for id: String in instance_ids:
				references[item_name+"@@@"+id] = item_name
		else:
			var reward_bins: Dictionary = {}
			for id: String in instance_ids:
				var physical: Dictionary = instances[id]
				var data: Variant=physical.get("record")
				if QUEST_ONLY_PRESENTATION.matches_reference(data if data is Dictionary else {},item_name):continue
				var entry: Dictionary = {"name":item_name, "reference":item_name+"@@@"+id, "amount":_owned_slot_amount(physical)}
				var grouped: Dictionary = SYMBOL_UNITS.grouped_row(entry,physical,locks,reward_caps,reward_bins) if SYMBOL_UNITS.unit(entry,physical) \
					else REWARD_STACKS.grouped_row(entry,physical,locks,reward_caps,reward_bins)
				if grouped.is_empty(): entries.append(entry)
				else:
					amounts[grouped.reference] = grouped.amount
					references[entry.reference] = grouped.reference
	return entries

## This is a single synchronous read of the bag's own catalogue. Only
## physical rows need book classification. The first same-name catalogue
## record (not a chosen physical clone) still decides stack presentation.
func _physical_awakening_books(ids_by_name: Dictionary, counts: Dictionary) -> Dictionary:
	var requests: Dictionary={}
	var exact_names: Dictionary={}
	var books: Dictionary={}
	for name: String in ids_by_name:
		if name.is_empty() or int(counts.get(name,0))<=0 or WALLET_ONLY.has(name):continue
		# Preserve the existing selected-reference parser for unusual legacy
		# keys rather than interpreting them as an ordinary catalogue key.
		if name.contains("@@@"):
			if AWAKENING_BOOKS.stackable_book(_find_item_record(name)):books[name]=true
			continue
		exact_names[name]=true
		requests[name]=true
		for suffix: String in BLESSED_ITEMS.BLESS_STACK_SUFFIXES:
			if name.ends_with(suffix):requests[name.trim_suffix(suffix)]=true;break
	if exact_names.size()<2:
		for name: String in exact_names:
			if AWAKENING_BOOKS.stackable_book(_find_item_record(name)):books[name]=true
		return books
	var source: Array=catalog_data.get("아이템",[])
	var found: Dictionary=CATALOG_LOOKUP.first_by_names(source,requests)
	var find_base: Callable=func(base: String) -> Dictionary:return found.get(base,{})
	for name: String in exact_names:
		var record: Dictionary=found.get(name,{})
		if record.is_empty():record=BLESSED_ITEMS.bless_stack_record(name,find_base)
		if AWAKENING_BOOKS.stackable_book(record):books[name]=true
	return books

static func _owned_slot_amount(physical: Dictionary) -> int:
	for field: String in ["source_native_stack_quantity", "source_reward_quantity", "source_awakening_quantity", "source_card_currency_quantity"]:
		if physical.has(field): return maxi(0, int(physical[field]))
	return 1

func _bag_display_amount(reference: String) -> int:
	if _grouped_reward_amounts.has(reference): return int(_grouped_reward_amounts[reference])
	var id: String = _ref_instance_id(reference)
	if id.is_empty(): return int(inventory.get(_base_item_name(reference),0))
	var physical: Dictionary = character_state.get("item_instances",{}).get(id,{})
	return _owned_slot_amount(physical) if not physical.is_empty() else 0

func _refresh_inventory_grid() -> void:
	if item_grid == null:return
	_prepare_legacy_window()
	var old_scroll: int=legacy_scroll.scroll_vertical
	legacy_rows.clear()
	var search: String = search_line.text.strip_edges().to_lower() if search_line != null else ""
	var entries: Array[Dictionary] = _inventory_entries()
	for entry: Dictionary in entries:
		var item_name: String = str(entry["name"])
		var reference: String = str(entry["reference"])
		var record: Dictionary = _find_item_record(reference)
		var shown_name: String = _display_item_name(record, reference)
		if not _matches_category(record, item_name) or (search != "" and shown_name.to_lower().find(search) < 0):
			continue
		legacy_rows.append({"reference":reference,"name":item_name,"record":record,"shown_name":shown_name,"amount":int(entry["amount"])})
	capacity_label.text = "%d / %d" % [entries.size(), _slot_capacity()]
	_refresh_legacy_visible_window()
	legacy_scroll.scroll_vertical=old_scroll
	_refresh_legacy_visible_window()

func _prepare_legacy_window() -> void:
	if legacy_stack!=null:return
	legacy_scroll=item_grid.get_parent() as ScrollContainer
	legacy_stack=VBoxContainer.new()
	legacy_stack.add_theme_constant_override("separation",0)
	legacy_scroll.add_child(legacy_stack)
	item_grid.reparent(legacy_stack)
	legacy_top_space=Control.new()
	legacy_top_space.mouse_filter=Control.MOUSE_FILTER_IGNORE
	legacy_stack.add_child(legacy_top_space)
	legacy_stack.move_child(legacy_top_space,0)
	legacy_bottom_space=Control.new()
	legacy_bottom_space.mouse_filter=Control.MOUSE_FILTER_IGNORE
	legacy_stack.add_child(legacy_bottom_space)
	legacy_scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void:_refresh_legacy_visible_window())
	legacy_scroll.resized.connect(_refresh_legacy_visible_window)
	legacy_empty=_label("표시할 아이템이 없습니다.",14,TEXT_DIM)
	legacy_empty.custom_minimum_size=Vector2(350,80)
	legacy_empty.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	legacy_empty.vertical_alignment=VERTICAL_ALIGNMENT_CENTER

func _new_legacy_slot() -> Button:
	var button:=Button.new()
	button.custom_minimum_size=Vector2(96,88)
	button.add_theme_font_size_override("font_size",11)
	button.add_theme_color_override("font_color",TEXT)
	button.add_theme_color_override("font_hover_color",Color.WHITE)
	button.expand_icon=true
	button.add_theme_constant_override("icon_max_width",42)
	button.mouse_filter=Control.MOUSE_FILTER_PASS
	button.pressed.connect(func() -> void:_select_item(str(button.get_meta("reference",""))))
	legacy_slot_nodes_created+=1
	return button

func _bind_legacy_slot(button: Button, entry: Dictionary) -> void:
	var reference: String=str(entry.reference)
	var record: Dictionary=entry.record
	var visual_record: Dictionary=_item_visual_record(reference,record)
	var grade: String=str(record.get("grade","일반"))
	var equipped: bool=_is_item_equipped(reference)
	var level: int=_enhance_level(reference)
	var badges: String=_status_badges(record,reference)
	var locked: bool=bool(character_state.get("item_locks",{}).get(reference,false))
	var signature: int=hash([reference,record,visual_record,int(entry.amount),level,equipped,badges,locked,reference==selected_item])
	if int(button.get_meta("signature",-1))==signature:return
	button.set_meta("reference",reference)
	button.set_meta("signature",signature)
	legacy_bind_updates+=1
	button.text="%s%s%s%s\nx%d" % ["E " if equipped else "","+%d " % level if level>0 else "",badges+" " if badges!="" else "",_short_name(str(entry.shown_name)),int(entry.amount)]
	button.tooltip_text="%s%s%s" % [_enhanced_display_name(record,reference)," · 장착 중" if equipped else "",_status_tooltip(record,reference)]
	button.add_theme_stylebox_override("normal",_slot_style_for_grade(grade,reference==selected_item))
	button.add_theme_stylebox_override("hover",_slot_hover_style(grade))
	button.add_theme_stylebox_override("pressed",_slot_pressed_style(grade))
	button.icon=preload("res://scripts/ui/item_visual_resolver.gd").texture(visual_record,str(entry.name),item_image_index.get("아이템",{}) as Dictionary)

func _refresh_legacy_visible_window() -> void:
	if legacy_stack==null or legacy_window_refreshing:return
	legacy_window_refreshing=true
	for index: int in range(legacy_slots.size()-1,-1,-1):
		if not is_instance_valid(legacy_slots[index]):legacy_slots.remove_at(index)
	var columns: int=maxi(1,item_grid.columns)
	var total_rows: int=ceili(float(legacy_rows.size())/float(columns))
	var first_row: int=clampi(int(floor(float(legacy_scroll.scroll_vertical)/LEGACY_SLOT_PITCH))-LEGACY_OVERSCAN_ROWS,0,maxi(0,total_rows-1))
	var window_rows: int=maxi(1,ceili(maxf(1.0,legacy_scroll.size.y)/LEGACY_SLOT_PITCH)+2*LEGACY_OVERSCAN_ROWS)
	var last_row: int=mini(total_rows,first_row+window_rows)
	legacy_top_space.custom_minimum_size.y=float(first_row)*LEGACY_SLOT_PITCH
	legacy_bottom_space.custom_minimum_size.y=float(total_rows-last_row)*LEGACY_SLOT_PITCH
	var start: int=first_row*columns
	var end: int=mini(legacy_rows.size(),last_row*columns)
	while legacy_slots.size()<end-start:legacy_slots.append(_new_legacy_slot())
	slot_buttons.clear()
	for index: int in range(start,end):
		var button: Button=legacy_slots[index-start]
		var entry: Dictionary=legacy_rows[index]
		_bind_legacy_slot(button,entry)
		slot_buttons[str(entry.reference)]=button
		if button.get_parent()!=item_grid:
			if button.get_parent()!=null:button.get_parent().remove_child(button)
			item_grid.add_child(button)
		item_grid.move_child(button,index-start)
	for index: int in range(end-start,legacy_slots.size()):
		var button: Button=legacy_slots[index]
		if button.get_parent()==item_grid:item_grid.remove_child(button)
	if legacy_rows.is_empty():
		if legacy_empty.get_parent()!=item_grid:item_grid.add_child(legacy_empty)
	elif legacy_empty.get_parent()==item_grid:item_grid.remove_child(legacy_empty)
	legacy_window_refreshing=false

func _exit_tree() -> void:
	for button: Button in legacy_slots:
		if is_instance_valid(button) and button.get_parent()==null:button.free()
	if is_instance_valid(legacy_empty) and legacy_empty.get_parent()==null:legacy_empty.free()

func _enhancement_copy_labels(item_name: String) -> PackedStringArray:
	var labels: PackedStringArray = PackedStringArray()
	var instances: Dictionary = character_state.get("item_instances", {}) as Dictionary
	var levels: Array[int] = []
	for raw: Variant in instances.values():
		if raw is Dictionary and str((raw as Dictionary).get("name", "")) == item_name:
			levels.append(int((raw as Dictionary).get("source_native_event_enhance_rank",(raw as Dictionary).get("level",0))))
	levels.sort()
	for rank: int in levels:
		labels.append("+%d" % rank)
	return labels

func _enhance_level(item_reference: String) -> int:
	var id: String = _ref_instance_id(item_reference)
	var instances: Dictionary = character_state.get("item_instances", {}) as Dictionary
	if id != "" and instances.has(id):
		var row: Dictionary=instances[id]
		return maxi(0,int(row.get("source_native_event_enhance_rank",row.get("level",0))))
	var legacy: Dictionary = character_state.get("enhancement_levels", {}) as Dictionary
	return maxi(0, int(legacy.get(_base_item_name(item_reference), 0))) if id == "" else 0

func _bless_state(record: Dictionary, item_reference: String) -> String:
	var instance_id: String = _ref_instance_id(item_reference)
	var instances: Dictionary = character_state.get("item_instances", {}) as Dictionary
	if instance_id != "" and instances.has(instance_id):
		var physical: Dictionary = instances[instance_id] as Dictionary
		return "blessed" if EQUIPMENT_BLESSING.is_blessed(physical, record) else "normal"
	return "blessed" if EQUIPMENT_BLESSING.is_blessed({}, record) else "normal"

func _is_engraved(record: Dictionary, item_name: String) -> bool:
	return bool(record.get("engraved", false)) or item_name.find("(각인)") >= 0 or item_name.find("각인") >= 0

func _status_badges(record: Dictionary, item_name: String) -> String:
	# Blessing is indicated by its name prefix only; engraving is part of the
	# original item name ("(각인)"). The old TWILIGHT "◆" mark read as a card
	# suit on the phone (2026-11-20) and is not an original marker.
	return ""

func _display_item_name(record: Dictionary, item_reference: String) -> String:
	if record.has("growth96_item_id"): return str(record.get("display_name",record.get("name",item_reference)))
	var base: String = _base_item_name(item_reference)
	# A current 523 item shows its original per-ID name (IdentifiedDescID/DescID),
	# not the internal " · 원본#ID" identity suffix of its inventory key.
	if record.get("source_m_native_item") == true:
		var original: String = str(preload("res://scripts/loot/current523_native_fields.gd").field(record,"source_display_name",""))
		if not original.is_empty(): base = original
	# Any other entry with an original identity (held "[원본 보상]" keys,
	# legacy rows) shows the original DescData name, never an internal key.
	var identity: Script = preload("res://scripts/ui/source523_item_identity.gd")
	if record.get("source_m_native_item") != true or base.contains(" · 원본#") or base.contains("\n"): base = identity.display_name(record, base)
	if base.ends_with(" · 저주") or _base_item_name(item_reference).ends_with(" · 저주"):
		base = base.trim_suffix(" · 저주")
		return base if base.begins_with("저주받은 ") else "저주받은 " + base
	base = base.trim_suffix(" · 축복")
	if (_bless_state(record, item_reference) == "blessed" or _base_item_name(item_reference).ends_with(" · 축복")) and not base.begins_with("축복받은 "):
		return "축복받은 " + base
	return base

func _enhanced_display_name(record: Dictionary, item_reference: String) -> String:
	var level: int = _enhance_level(item_reference)
	var prefix: String = "+%d " % level if level > 0 else ""
	var badge: String = _status_badges(record, item_reference)
	return "%s%s%s" % [prefix, badge + " " if badge != "" else "", _display_item_name(record, item_reference)]

func _status_tooltip(record: Dictionary, item_reference: String) -> String:
	# Do not repeat the blessing state after the blessed item name.
	return " · 각인" if _is_engraved(record, item_reference) else ""

func _grade_color(grade: String) -> Color:
	# Original 523 Grade.ColorID -> ColorTable first; TWILIGHT palette only without the tables.
	return preload("res://scripts/loot/current523_item_grade.gd").color(grade, GRADE_COLORS.get(grade, GRADE_COLORS["일반"]) as Color)

func _grade_background(grade: String, selected: bool = false) -> Color:
	var color := _grade_color(grade)
	var strength := 0.22 if selected else 0.13
	return Color(
		lerpf(SLOT_BG.r, color.r, strength),
		lerpf(SLOT_BG.g, color.g, strength),
		lerpf(SLOT_BG.b, color.b, strength),
		0.99
	)

func _apply_grade_glow(style: StyleBoxFlat, grade: String, selected: bool = false) -> StyleBoxFlat:
	var color := _grade_color(grade)
	var is_high_grade := grade in ["영웅", "전설", "신화", "유일"]
	if is_high_grade:
		style.shadow_color = Color(color.r, color.g, color.b, 0.48 if selected else 0.28)
		style.shadow_size = 7 if selected else 4
		style.shadow_offset = Vector2.ZERO
	if grade == "유일":
		style.shadow_color = Color(0.16, 1.0, 0.68, 0.70 if selected else 0.46)
		style.shadow_size = 10 if selected else 7
	return style

func _slot_style_for_grade(grade: String, selected: bool) -> StyleBoxFlat:
	var color := _grade_color(grade)
	var style := _style(_grade_background(grade, selected), color.lightened(0.14) if selected else color, 2, 3 if selected else 2)
	return _apply_grade_glow(style, grade, selected)

func _slot_hover_style(grade: String) -> StyleBoxFlat:
	var color := _grade_color(grade)
	var style := _style(_grade_background(grade, true), color.lightened(0.14), 2, 3)
	return _apply_grade_glow(style, grade, true)

func _slot_pressed_style(grade: String) -> StyleBoxFlat:
	var color := _grade_color(grade)
	var style := _style(_grade_background(grade, true), color.lightened(0.20), 2, 3)
	return _apply_grade_glow(style, grade, true)

func _is_item_equipped(item_reference: String) -> bool:
	var item_name: String = _base_item_name(item_reference)
	var instance_id: String = _ref_instance_id(item_reference)
	# Worn arrows/bullets live in their own ammo slot, not equipped_items.
	if instance_id == "" and item_name != "" and str(character_state.get("equipped_ammo", "")) == item_name:
		return true
	var equipped: Dictionary = character_state.get("equipped_items", {}) as Dictionary
	for value: Variant in equipped.values():
		if not (value is Dictionary):
			continue
		var record: Dictionary = value as Dictionary
		if instance_id != "":
			if str(record.get("instance_id", "")) == instance_id and str(record.get("name", "")) == item_name:
				return true
		elif str(record.get("name", "")) == item_name:
			return true
	return false

func _short_name(item_name: String) -> String:
	if item_name.length() <= 8:
		return item_name
	return item_name.left(7) + "…"

func _select_item(item_name: String) -> void:
	var previous: String=selected_item
	selected_item = item_name
	if previous==item_name:
		_refresh_detail(item_name)
		return
	for reference: String in [previous,item_name]:
		if not slot_buttons.has(reference):continue
		var button: Button=slot_buttons[reference] as Button
		var record: Dictionary=_find_item_record(reference)
		button.add_theme_stylebox_override("normal",_slot_style_for_grade(str(record.get("grade","일반")),reference==selected_item))
	_refresh_detail(item_name)

func _find_item_record(item_name: String) -> Dictionary:
	var selected_id: String=_ref_instance_id(item_name)
	item_name = _base_item_name(item_name)
	if not selected_id.is_empty():
		var selected: Variant=character_state.get("item_instances",{}).get(selected_id)
		if selected is Dictionary and selected.get("name")==item_name and selected.get("record") is Dictionary:
			var receipt: Variant = selected.get("source_native_stack_receipt")
			if receipt is Dictionary and receipt.get("issued_physical_id")==selected_id \
					and int(receipt.get("item_class_id",0))>0 and receipt.get("item_class_id")==selected.record.get("source_item_class_id") \
					and int(receipt.get("bless_raw",0)) in [1,2,3] and receipt.get("bless_raw")==selected.record.get("source_bless_raw"):
				return selected.record
			if selected.record.get("source_pending_use",false) or preload("res://scripts/cards/source_awakening_items.gd").recognized(selected.record): return selected.record
	var records: Array = catalog_data.get("아이템", []) as Array
	# Same first match as the old linear scan; the bag redraw and grade sort call
	# this per entry/comparison, which made sorting a large bag take seconds.
	var record: Dictionary = CATALOG_LOOKUP.first_by_name(records, item_name)
	if not record.is_empty():
		return record
	var variant: Dictionary = _bless_variant_record(records, item_name)
	if not variant.is_empty(): return variant
	return {"name":item_name, "grade":"일반", "type":"기타", "slot":"other"}

## Blessed/cursed stacks of an original 523 item ("<name> · 축복"/" · 저주",
## from monster drops) are not rows of the bag's item catalog, so they fell to
## the bare fallback record and every bag/quickslot slot showed no picture.
## They are the same ItemClass row (same IconID): rebuild the exact record the
## drop owner made from the base row.
func _bless_variant_record(records: Array, item_name: String) -> Dictionary:
	return preload("res://scripts/loot/patch523_monster_drops.gd").bless_stack_record(item_name,
		func(base_name: String) -> Dictionary: return CATALOG_LOOKUP.first_by_name(records, base_name))

func _item_visual_record(reference: String, fallback: Dictionary) -> Dictionary:
	# Presentation keeps the selected physical instance's existing native source
	# record; catalog lookup and every gameplay/ownership decision stay separate.
	var instance_id: String = _ref_instance_id(reference)
	if instance_id.is_empty(): return fallback
	var instances: Variant = character_state.get("item_instances",{})
	if not instances is Dictionary: return fallback
	var physical: Variant = instances.get(instance_id,{})
	if not physical is Dictionary or physical.get("name") != _base_item_name(reference): return fallback
	var original: Variant = physical.get("record",{})
	var images = preload("res://scripts/ui/source523_image_assets.gd")
	if original is Dictionary:
		if images.recognized_item(original): return original
		# A compact older held quest copy can retain the immutable grant
		# receipt without the full presentation row. Use receipt proof before
		# any name-based inference; only this image lookup sees the DTO.
		if not original.has("source_original_item") and physical.has("quest_reward_receipt") and images.selected():
			var recovered: Dictionary = preload("res://scripts/ui/quest_reward_card_icon.gd").resolve(physical,original)
			if not recovered.is_empty(): return recovered
		if images.handles_item(original): return original
	return fallback

const BAG_EQUIPMENT_SLOTS: Array[String] = ["weapon","offhand","helmet","tshirt","body","pants","cloak","shoulder","gaiters","gloves","boots","earring","ring","belt","bracelet","badge","seal","crystal","catalyst","rune","domination_stone","relic_item","fishing_rod","necklace","armor"]

func _matches_category(record: Dictionary, item_name: String) -> bool:
	if category_filter == "전체":
		return true
	var slot := str(record.get("slot", "")).to_lower()
	var item_type := str(record.get("type", ""))
	if category_filter == "장비":
		return slot in BAG_EQUIPMENT_SLOTS
	if category_filter == "소모품":
		return slot == "consumable" or item_type == "소모품" or item_name.find("물약") >= 0 or item_name.find("주문서") >= 0
	return slot not in BAG_EQUIPMENT_SLOTS and slot != "consumable"

func _refresh_detail(item_name: String) -> void:
	var selected_reference: String = item_name
	var selected_id: String = _ref_instance_id(item_name)
	item_name = _base_item_name(item_name)
	var record := _find_item_record(selected_reference)
	var amount: int = _bag_display_amount(selected_reference)
	var grade := str(record.get("grade", "일반"))
	var item_type := str(record.get("type", "기타"))
	var slot := str(record.get("slot", ""))
	var equipped := _is_item_equipped(selected_reference)
	var enhance_level := _enhance_level(selected_reference)
	var bless_state := _bless_state(record, selected_reference)
	var engraved := _is_engraved(record, item_name)
	detail_name.text = _enhanced_display_name(record, selected_reference)
	detail_grade.text = "%s%s · 보유 %d" % [grade, " · 장착중" if equipped else "", amount]
	detail_grade.add_theme_color_override("font_color", _grade_color(grade))
	detail_name.add_theme_color_override("font_color", _grade_color(grade))
	detail_type.text = "%s%s%s%s" % [item_type, (" · " + slot) if slot != "" else "", " · E" if equipped else "", " · ID:"+selected_id if selected_id != "" else ""]

	var images: Dictionary = item_image_index.get("아이템", {}) as Dictionary
	var visual_record: Dictionary = _item_visual_record(selected_reference,record)
	preload("res://scripts/ui/item_visual.gd").apply(detail_icon,visual_record,item_name,images,"detail")

	var lines := PackedStringArray()
	if selected_id != "":
		var instances: Dictionary = character_state.get("item_instances", {}) as Dictionary
		var physical: Dictionary = instances.get(selected_id, {}) as Dictionary
		var elemental_level: int = int(physical.get("element_level", 0))
		if elemental_level > 0:
			var elemental_name: String = str({"fire":"화령","water":"수령","earth":"지령","wind":"풍령"}.get(str(physical.get("element", "")), ""))
			lines.append("[color=#f1d47a]속성 강화 %s %d단계[/color]" % [elemental_name, elemental_level])
	if enhance_level > 0:
		lines.append("[color=#ffd36a][b]강화 +%d[/b][/color]" % enhance_level)
	if bless_state == "blessed":
		var kind: String = "weapon" if slot == "weapon" else "armor"
		var bless_option: String = EQUIPMENT_BLESSING.effect_text(grade, kind)
		if bless_option != "" and (slot == "weapon" or slot in ["offhand","helmet","tshirt","body","pants","cloak","shoulder","gaiters","boots","gloves"]):
			lines.append("[color=#f3d586]축복 효과 · %s[/color]" % bless_option)
	elif bless_state == "cursed":
		lines.append("[color=#d76cff]☠ 저주 아이템[/color]")
	if engraved:
		lines.append("[color=#86d7ff]각인 아이템[/color]")
	if enhance_level > 0 or bless_state != "normal" or engraved:
		lines.append("")
	var desc := str(record.get("desc", "")).strip_edges()
	if desc != "":
		lines.append("[color=#d8c9aa]%s[/color]" % desc)
		lines.append("")
	if record.has("atk"):
		lines.append("공격력  [color=#f0cc74]+%d[/color]" % int(record.get("atk", 0)))
	if record.has("def"):
		lines.append("방어력  [color=#9fd4ff]+%d[/color]" % int(record.get("def", 0)))
	if record.has("hit"):
		lines.append("명중    [color=#f0cc74]+%d[/color]" % int(record.get("hit", 0)))
	if record.has("hpFlat"):
		lines.append("최대 HP [color=#8fd58f]+%d[/color]" % int(record.get("hpFlat", 0)))
	if record.has("heal"):
		lines.append("HP 회복 [color=#8fd58f]%d[/color]" % int(record.get("heal", 0)))
	if record.has("xp"):
		lines.append("경험치  [color=#dfb5ff]+%.0f%%[/color]" % (float(record.get("xp", 0.0)) * 100.0))
	if record.has("weight"):
		lines.append("")
		lines.append("무게    %d" % int(record.get("weight", 0)))
	var source_details: String = preload("res://scripts/cards/mystery_card523.gd").described(preload("res://scripts/loot/patch523_monster_drops.gd").item_details(record) + preload("res://scripts/loot/box_original_chance523.gd").text(record), record)
	if not source_details.is_empty():
		lines.append("")
		lines.append(source_details)
	if lines.is_empty():
		lines.append("등록된 상세 옵션이 없습니다.")
	var is_source_ticket: bool = preload("res://scripts/shop/source523_inventory_tickets.gd").claims(record)
	if is_source_ticket:
		lines.append(preload("res://scripts/shop/source523_inventory_tickets.gd").UI_POLICY_TEXT)
	detail_text.text = "\n".join(lines)

	var is_consumable := slot == "consumable" or item_type == "소모품" or item_name.find("물약") >= 0 or item_name.find("주문서") >= 0
	var is_ammo: bool = item_name in ["화살", "총알"] or not preload("res://scripts/loot/patch523_ammo.gd").profile(record).is_empty() or not preload("res://scripts/shop/source523_ammo.gd").definition(record).is_empty()
	if is_ammo:
		detail_action.text = "해제" if equipped else "착용"
	elif is_source_ticket:
		detail_action.text = "사용"
	elif is_consumable:
		detail_action.text = "사용"
	elif equipped:
		detail_action.text = "장착 중"
	else:
		detail_action.text = "장착 / 사용"
	detail_action.disabled = amount <= 0 or (equipped and not is_consumable)
	if is_ammo:
		detail_action.disabled = amount <= 0 and not equipped
	quick_button.disabled = is_source_ticket or amount <= 0 or not is_consumable
	var source_record: Dictionary=record
	if selected_id!="":source_record=character_state.get("item_instances",{}).get(selected_id,{}).get("record",record)
	if int(source_record.get("source_item_class_id",0)) in [376,385]:
		detail_text.text+="\n\n원본 MP 회복량·300초 유지 / 회복 주기: TWILIGHT 설정(기본 30초)"
		detail_action.tooltip_text="원본 직업·사용 조건 유지. 회복 주기는 게임 설정이며 원작 확정값이 아닙니다."
	if not SOURCE_LEARNING.EXECUTION_CONNECTED and SOURCE_LEARNING.MAP.has(int(source_record.get("source_item_class_id",0))):
		detail_action.text="학습 기록"
		detail_action.tooltip_text="책을 사용해 원본 학습을 기록합니다. 시전 조건·효과 연결 전까지 실행은 보류됩니다."
		quick_button.disabled=true
		detail_text.text+="\n\n원본 학습 기록용 · 실행 연결 대기"
	elif QUEST_GEAR.IDS.has(int(source_record.get("source_item_class_id",0))) or selected_id!="" and character_state.get("item_instances",{}).get(selected_id,{}).has("quest_source_input_receipt"):
		if QUEST_GEAR.REGEN_GEAR.has(int(source_record.get("source_item_class_id",0))):detail_text.text+="\n\n원본 재생량 / TWILIGHT 장비 회복 주기 30초 (원본 주기 미확인)"
		detail_action.text="선택 개체 장착"
		detail_action.tooltip_text="선택한 실제 보상 한 개의 검증된 +0 능력·경험치를 연결합니다. 미지원 효과는 보존합니다."
		quick_button.disabled=true
	else:detail_action.tooltip_text=""
	# Release and playtest builds: no provenance wording (TWILIGHT 설정, 원본
	# 주기 미확인) in the item detail (2026-11-29).
	if not preload("res://scripts/boot/build_flags.gd").developer_ui():
		detail_text.text = preload("res://scripts/ui/release_text.gd").body(detail_text.text)
		detail_action.tooltip_text = preload("res://scripts/ui/release_text.gd").body(detail_action.tooltip_text)

func _activate_selected() -> void:
	if selected_item == "":
		return
	item_activate_requested.emit(selected_item)

func _quickslot_selected() -> void:
	if selected_item == "":
		return
	quickslot_requested.emit(selected_item)

## Adena/diamond/coin balances in 만 units ("123만4567"), as the original
## client writes currency amounts. Item counts keep their own digits.
func _format_number(value: int) -> String:
	return preload("res://scripts/ui/korean_amount.gd").full(value)
